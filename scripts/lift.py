#!/usr/bin/env python3
"""Lift Dart 2.4 AOT arm64 code (Flutter iOS App.framework) to pseudo-Dart.

Usage:
  python3 -I scripts/lift.py NAME_SUBSTRING... [--exact] [--asm] [--labels FILE]

Pipeline:
  1. disassemble (objdump) + pool/call annotation from cdre
  2. drop deferred slow paths (everything after the last `ret`) and branches into them
  3. collapse compiler idioms (write barriers, Smi tag/untag, Mint/Double boxing, class-id
     loads, type tests) into pseudo-instructions
  4. symbolic execution over the CFG: registers, Dart stack (x15), frame slots (x29),
     closure context, THR constants; calls take their arguments from the pushes they pop
  5. temps used once are inlined, simple if/else diamonds are structured
This is a reading aid: output is pseudo-Dart, not compilable source.
"""
import argparse
import json
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cdre  # noqa: E402

# ----------------------------------------------------------------------------------------------
# Dart 2.4 arm64 constants
# ----------------------------------------------------------------------------------------------
THR_CONST = {0xb8: 'null', 0xc0: 'true', 0xc8: 'false'}
CTX_VAR_BASE_WORD = 3            # Context: tags, num_variables, parent, vars...
CLOSURE_FUNCTION_WORD = 4        # Closure: tags, inst_ta, func_ta, delayed_ta, function, context
CLOSURE_CONTEXT_WORD = 5
FIELD_STATIC_VALUE_WORD = 4      # Field object word holding a static field's value
ARRAY_DATA_OFFSET = 0x17         # Array: tags, type_args, length, data... (tagged ptr offset)
PF_NAMED_OPT = 1
PF_FIXED_SHIFT, PF_FIXED_BITS = 3, 15
PF_OPT_SHIFT, PF_OPT_BITS = 18, 14

COND = {'eq': '==', 'ne': '!=', 'lt': '<', 'le': '<=', 'gt': '>', 'ge': '>=',
        'lo': '<', 'cc': '<', 'ls': '<=', 'hi': '>', 'hs': '>=', 'cs': '>=',
        'mi': '<', 'pl': '>='}
NEG = {'==': '!=', '!=': '==', '<': '>=', '<=': '>', '>': '<=', '>=': '<'}
BINOPS = {'+', '-', '*', '/', '~/', '%', '<', '>', '<=', '>=', '==', '&', '|', '^', '<<', '>>'}


def clean_name(n):
    n = re.sub(r'@\d+', '', n)
    if '&' in n:                       # mixin application chains
        head, _, tail = n.rpartition('.')
        n = head.split('&')[0] + '.' + tail
    return n.lstrip('_') if n.startswith('__') else n


# ----------------------------------------------------------------------------------------------
# Expressions
# ----------------------------------------------------------------------------------------------
class E:
    dom = 't'        # 't' tagged object, 'u' untagged int, 'd' unboxed double, '?' ambiguous literal
    prec = 100
    pure = True
    type = None

    def r(self, prec=0):
        s = self.render()
        return '({})'.format(s) if self.prec < prec else s

    def __str__(self):
        return self.render()


class Sym(E):
    def __init__(self, name, type_=None, dom='t'):
        self.name, self.type, self.dom = name, type_, dom

    def render(self):
        return self.name


class Lit(E):
    """Raw immediate from `mov`; Smi-ness is resolved at the use site."""
    def __init__(self, v, dom='?'):
        self.v, self.dom = v, dom

    def render(self):
        if self.dom == 'd':
            return repr(float(self.v))
        if self.dom == 't' and isinstance(self.v, int):
            return str(self.v >> 1)
        return str(self.v)


class Const(E):
    def __init__(self, text, type_=None, ref=None):
        self.text, self.type, self.ref = text, type_, ref

    def render(self):
        return self.text


class PoolVal(E):
    def __init__(self, app, idx):
        e = app.pool[idx]
        self.raw = e
        self.ref = e.get('raw_obj')
        self.desc = app.describe_pool(idx)
        self.type = None
        t = int(e['type'])
        self.kind = 'obj'
        d = self.desc
        if t == 1:
            self.kind, self.text, self.dom = 'imm', str(e['raw_value'] >> 1), 't'
        elif d.startswith("'") or d.startswith('"'):
            self.kind, self.text, self.type = 'str', d, 'String'
        elif d.startswith('int '):
            self.kind, self.text, self.type = 'int', d[4:], 'int'
        elif d.startswith('double '):
            self.kind, self.text, self.type = 'double', d[7:], 'double'
        elif d.startswith('Null null'):
            self.kind, self.text = 'null', 'null'
        elif d.startswith('bool '):
            self.kind, self.text = 'bool', d[5:]
        elif d.startswith('call '):
            self.kind, self.text = 'call', d[6:-1]
        elif d.startswith('Field '):
            self.kind, self.text = 'field', clean_name(d[6:].replace('::.', ''))
        elif d.startswith('Function '):
            self.kind, self.text = 'func', clean_name(d[9:])
        elif d.startswith('Closure '):
            self.kind, self.text = 'closure', clean_name(d[8:])
        elif d.startswith('Type '):
            self.kind, self.text = 'type', clean_name(d[5:])
        elif d.startswith('Class '):
            self.kind, self.text = 'class', clean_name(d[6:])
        elif d.startswith('stub:') or d.startswith('Code '):
            self.kind, self.text = 'code', clean_name(d.replace('Code ', ''))
        else:
            self.text = '<{}>'.format(clean_name(d))

    def render(self):
        return self.text


class Field(E):
    def __init__(self, obj, word, name=None, type_=None):
        self.obj, self.word, self.name, self.type = obj, word, name, type_

    def render(self):
        return '{}.{}'.format(self.obj.r(100), self.name or 'f{}'.format(self.word))


class Index(E):
    def __init__(self, obj, key):
        self.obj, self.key = obj, key

    def render(self):
        return '{}[{}]'.format(self.obj.r(100), self.key.render())


class Bin(E):
    PREC = {'||': 3, '&&': 4, '==': 6, '!=': 6, '<': 7, '>': 7, '<=': 7, '>=': 7,
            '|': 8, '^': 9, '&': 10, '<<': 11, '>>': 11, '+': 12, '-': 12, '*': 13, '/': 13, '~/': 13, '%': 13}

    def __init__(self, op, a, b, dom='t'):
        self.op, self.a, self.b, self.dom = op, a, b, dom
        self.prec = self.PREC.get(op, 5)

    def render(self):
        return '{} {} {}'.format(self.a.r(self.prec), self.op, self.b.r(self.prec + 1))


class Un(E):
    prec = 14

    def __init__(self, op, a, dom='t'):
        self.op, self.a, self.dom = op, a, dom

    def render(self):
        if self.op == '!' and isinstance(self.a, Bin) and self.a.op in NEG:
            return Bin(NEG[self.a.op], self.a.a, self.a.b).render()
        return '{}{}'.format(self.op, self.a.r(self.prec))


class Cond(E):
    prec = 2

    def __init__(self, c, a, b):
        self.c, self.a, self.b = c, a, b

    def render(self):
        return '{} ? {} : {}'.format(self.c.r(3), self.a.r(3), self.b.r(3))


class Call(E):
    pure = False

    def __init__(self, fn, args, recv=None, kind='call', type_=None):
        self.fn, self.args, self.recv, self.kind, self.type = fn, args, recv, kind, type_
        self.named = []

    def render(self):
        if self.fn == 'toInt' and isinstance(self.recv, Call) and self.recv.fn == 'roundToDouble' and not self.args:
            return '{}.round()'.format(self.recv.recv.r(100))
        a = ', '.join([x.render() for x in self.args] + ['{}: {}'.format(k, v.render()) for k, v in self.named])
        if self.kind == 'new':
            return '{}({})'.format(self.fn, a)
        if self.recv is not None:
            return '{}.{}({})'.format(self.recv.r(100), self.fn, a)
        return '{}({})'.format(self.fn, a)


class NamedArg(E):
    def __init__(self, name, value):
        self.name, self.value = name, value
        self.dom = getattr(value, 'dom', 't')
        self.type = getattr(value, 'type', None)

    def render(self):
        return '{}: {}'.format(self.name, self.value.render())


class ListLit(E):
    def __init__(self, n):
        self.items = [None] * max(0, n)

    def render(self):
        return '[{}]'.format(', '.join('?' if x is None else x.render() for x in self.items))


class Interp(E):
    def __init__(self, items):
        self.items = items

    def render(self):
        out = ''
        for x in items_or_empty(self.items):
            if isinstance(x, PoolVal) and x.kind == 'str':
                out += x.text[1:-1]
            else:
                out += '${' + x.render() + '}'
        return "'" + out + "'"


def items_or_empty(items):
    return [x for x in items if x is not None]


class MapLit(E):
    def __init__(self, items):
        self.items = items

    def render(self):
        it = items_or_empty(self.items)
        pairs = ['{}: {}'.format(it[i].render(), it[i + 1].render()) for i in range(0, len(it) - 1, 2)]
        return '{' + ', '.join(pairs) + '}'


class CtxRef(E):
    def __init__(self, ctx, word, label=None, type_=None):
        self.obj, self.word, self.label, self.type = ctx, word, label, type_

    def render(self):
        if self.label:
            return self.label
        return '{}[{}]'.format(self.obj.r(100), self.word)


class Addr(E):
    """base + byte offset (address arithmetic, not a Dart value)"""
    def __init__(self, base, off):
        self.base, self.off = base, off

    def render(self):
        return '&{}+0x{:x}'.format(self.base.render(), self.off)


class FpVar(E):
    """x29 + 4*argc-derived register: base for optional-parameter frames"""
    def render(self):
        return '<fp>'


class Unknown(E):
    def __init__(self, what):
        self.what = what

    def render(self):
        return '<{}>'.format(self.what)


PP = Sym('PP')
NULL = Const('null')
TRUE = Const('true', 'bool')
FALSE = Const('false', 'bool')


def as_tagged(v):
    if isinstance(v, Lit) and v.dom == '?':
        return Lit(v.v, 't')
    return v


def as_untagged(v):
    if isinstance(v, Lit) and v.dom == '?':
        return Lit(v.v, 'u')
    return v


def same(a, b):
    return a is b or (type(a) is type(b) and a.render() == b.render() and not isinstance(a, Call))


# ----------------------------------------------------------------------------------------------
# Statements
# ----------------------------------------------------------------------------------------------
class St:
    def __init__(self, kind, **kw):
        self.kind = kind
        self.__dict__.update(kw)


def stmt_assign(target, value):
    return St('assign', target=target, value=value)


# ----------------------------------------------------------------------------------------------
# Instruction parsing
# ----------------------------------------------------------------------------------------------
RE_MEMOP = re.compile(r'^\[(\w+)(?:, #(-?0x[0-9a-f]+))?\](!?)$')


def split_ops(s):
    out, depth, cur = [], 0, ''
    for ch in s:
        if ch == '[':
            depth += 1
        elif ch == ']':
            depth -= 1
        if ch == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


class Ins:
    def __init__(self, addr, text, note):
        self.addr, self.text, self.note = addr, text, note
        t = re.sub(r'\s*;\s*=.*$', '', text)
        parts = t.split(None, 1)
        self.mn = parts[0]
        self.ops = split_ops(parts[1]) if len(parts) > 1 else []
        self.pseudo = None

    def __repr__(self):
        return '{:x}: {}'.format(self.addr, self.text)


def reg(o):
    o = o.strip()
    if re.fullmatch(r'[wx]\d+', o):
        return 'x' + o[1:]
    return {'xzr': 'xzr', 'wzr': 'xzr', 'sp': 'sp'}.get(o, o)


def imm(o):
    o = o.strip().lstrip('#')
    try:
        return int(o, 0)
    except ValueError:
        return float(o)


def is_reg(o):
    return bool(re.fullmatch(r'[wx]\d+|xzr|wzr|sp', o.strip()))


def branch_target(i):
    for o in reversed(i.ops):
        if o.startswith('0x'):
            return int(o, 16)
    return None


# ----------------------------------------------------------------------------------------------
# Lifter
# ----------------------------------------------------------------------------------------------
class Lifter:
    def __init__(self, app, entry, labels=None):
        self.app, self.entry = app, entry
        self.labels = labels or {}
        self.func = app.func_by_addr.get(entry['addr'])
        self.tmp = 0
        self.class_fields = app.class_field_names()
        self.ctx_types = {}

    # ---------------- disassembly & idioms ----------------
    def load(self):
        ins = [Ins(int(a, 16), t, n) for a, t, n in cdre.disasm_lines(self.app, self.entry)]
        rets = [i.addr for i in ins if i.mn == 'ret']
        self.main_end = (max(rets) + 4) if rets else self.entry['addr'] + self.entry['size']
        ins = [i for i in ins if i.addr < self.main_end]
        # instance methods: [ldr x16, [x26, #0x1b8]; br x16] monomorphic-miss + receiver class check,
        # body starts at the unchecked entry point
        if len(ins) > 2 and ins[0].text.startswith('ldr x16, [x26, #0x1b8]') and ins[1].mn == 'br':
            ins = [i for i in ins if i.addr >= self.entry['addr'] + cdre.UNCHECKED_ENTRY_OFFSET]
        self.ins = self.collapse(ins)

    def collapse(self, ins):
        out, i, n = [], 0, len(ins)
        by_addr = {x.addr: k for k, x in enumerate(ins)}

        def upto(k, target):
            return by_addr.get(target, None)

        while i < n:
            x = ins[i]
            # write barrier: [tbz wV,#0,L] ldurb.. ldurb.. and.. tst.. b.eq L ; bl *write_barrier* ; L:
            if x.mn in ('tbz', 'ldurb'):
                j = next((k for k in range(i + 1, min(n, i + 9))
                          if ins[k].mn == 'bl' and 'write_barrier' in ins[k].note), None)
                if j is not None and all(ins[k].mn in ('ldurb', 'and', 'tst', 'b.eq', 'tbz', 'ldr') for k in range(i, j)):
                    i = j + 1
                    continue
            # Smi untag / Mint unbox: add xA, xzr, xB, asr #1 ; tbz wB,#0,L ; ldur xA,[xB,#0x7] ; L:
            if x.mn == 'add' and len(x.ops) == 4 and x.ops[1] == 'xzr' and x.ops[3] == 'asr #1':
                a, b = reg(x.ops[0]), reg(x.ops[2])
                if i + 2 < n and ins[i + 1].mn == 'tbz' and reg(ins[i + 1].ops[0]) == b and ins[i + 2].mn == 'ldur' \
                        and reg(ins[i + 2].ops[0]) == a and ins[i + 2].ops[1] == '[{}, #0x7]'.format(b.replace('x', 'x')):
                    x.pseudo = ('untag', a, b)
                    out.append(x)
                    i += 3
                    continue
                x.pseudo = ('untag', a, b)
                out.append(x)
                i += 1
                continue
            # class id: mov xA,#0x30 ; tbz wB,#0,L ; ldurh wA,[xB,#0x1] ; L:
            if x.mn == 'mov' and i + 2 < n and ins[i + 1].mn == 'tbz' and ins[i + 2].mn == 'ldurh':
                a, b = reg(x.ops[0]), reg(ins[i + 1].ops[0])
                x.pseudo = ('cid', a, b)
                out.append(x)
                i += 3
                continue
            # Mint box: add xD, xzr, xS, lsl #1 ; cmp xS, xD, asr #1 ; b.eq L ; <alloc> ; L:
            if x.mn == 'add' and len(x.ops) == 4 and x.ops[1] == 'xzr' and x.ops[3] == 'lsl #1':
                d, s = reg(x.ops[0]), reg(x.ops[2])
                if i + 2 < n and ins[i + 1].mn == 'cmp' and ins[i + 2].mn == 'b.eq':
                    k = upto(i, branch_target(ins[i + 2]))
                    if k is not None and k > i:
                        x.pseudo = ('tag', d, s)
                        out.append(x)
                        i = k
                        continue
                x.pseudo = ('tag', d, s)
                out.append(x)
                i += 1
                continue
            # inline allocation of a box: ldp xD, x16, [x26, #0x70] ... stur {x|d}V, [xD', #0x7]
            if x.mn == 'ldp' and len(x.ops) == 3 and x.ops[2] == '[x26, #0x70]':
                d = reg(x.ops[0])
                k = next((k for k in range(i + 1, min(n, i + 12)) if ins[k].mn == 'stur'
                          and ins[k].ops[1] == '[{}, #0x7]'.format(d)), None)
                if k is not None:
                    v = ins[k].ops[0]
                    x.pseudo = ('box', d, v if v.startswith('d') else reg(v))
                    out.append(x)
                    i = k + 1
                    continue
            # type test: ... ldr x8, Type ; ldur x9,[x8,#7] ; ... blr x9 ; L:  (guarded by a forward branch)
            if x.mn.startswith('b.') and x.mn != 'b.al':
                t = branch_target(x)
                k = upto(i, t)
                if k is not None and i < k <= i + 8 and any(ins[m].mn == 'blr' and ins[m].ops == ['x9'] for m in range(i + 1, k)):
                    ty = next((ins[m].note.split(': ', 1)[-1] for m in range(i + 1, k) if 'Type ' in ins[m].note), '?')
                    x.pseudo = ('typecheck', ty)
                    out.append(x)
                    i = k
                    continue
            out.append(x)
            i += 1
        return out

    # ---------------- CFG ----------------
    def build_blocks(self):
        ins = self.ins
        addrs = [i.addr for i in ins]
        aset = set(addrs)
        leaders = {addrs[0]}
        for k, i in enumerate(ins):
            if i.pseudo:
                continue
            if i.mn.startswith('b') and i.mn not in ('bl', 'blr', 'br', 'brk', 'bic') or i.mn in ('cbz', 'cbnz', 'tbz', 'tbnz'):
                t = branch_target(i)
                if t not in aset and i.mn not in ('b', 'b.al'):
                    continue              # conditional branch into deferred slow-path code: not a split
                if t in aset:
                    leaders.add(t)
                if k + 1 < len(ins):
                    leaders.add(ins[k + 1].addr)
            if i.mn in ('ret', 'br', 'brk') and k + 1 < len(ins):
                leaders.add(ins[k + 1].addr)
        self.blocks, cur = [], None
        for i in ins:
            if i.addr in leaders:
                cur = {'addr': i.addr, 'ins': [], 'preds': [], 'stmts': [], 'term': None, 'out': None}
                self.blocks.append(cur)
            cur['ins'].append(i)
        self.block_at = {b['addr']: b for b in self.blocks}
        for k, b in enumerate(self.blocks):
            last = b['ins'][-1]
            succ = []
            t = branch_target(last) if not last.pseudo else None
            cond_branch = (last.mn.startswith('b.') and last.mn != 'b.al') or last.mn in ('cbz', 'cbnz', 'tbz', 'tbnz')
            if last.mn in ('b', 'b.al') and t in self.block_at:
                succ = [t]
            elif cond_branch and not last.pseudo:
                if t in self.block_at:
                    succ.append(t)
                if k + 1 < len(self.blocks):
                    succ.append(self.blocks[k + 1]['addr'])
            elif last.mn in ('ret', 'br', 'brk'):
                succ = []
            elif k + 1 < len(self.blocks):
                succ = [self.blocks[k + 1]['addr']]
            b['succ'] = succ
            for s in succ:
                self.block_at[s]['preds'].append(b['addr'])

    # ---------------- helpers ----------------
    def new_tmp(self, type_=None):
        self.tmp += 1
        return Sym('t{}'.format(self.tmp), type_)

    def param_info(self):
        f = self.func
        names, types, nfixed, nopt, named = [], [], 0, 0, False
        if f is not None:
            pn = f.x.get('parameter_names')
            pt = f.x.get('parameter_types')
            if cdre.has_x(pn) and isinstance(pn.x.get('value'), list):
                names = [cdre.str_of(x) for x in pn.x['value']]
            if cdre.has_x(pt) and isinstance(pt.x.get('value'), list):
                types = [cdre.type_name(x) for x in pt.x['value']]
            pf = f.x['packed_fields']
            nfixed = (pf >> PF_FIXED_SHIFT) & ((1 << PF_FIXED_BITS) - 1)
            nopt = (pf >> PF_OPT_SHIFT) & ((1 << PF_OPT_BITS) - 1)
            named = bool(pf & PF_NAMED_OPT)
        kind = cdre.func_kind(f) if f is not None else 'regular'
        static = f is not None and bool(f.x['kind_tag'] >> cdre.FUNC_STATIC_BIT & 1)
        is_closure = kind in ('closure', 'implicit_closure')
        params, seen = [], set()
        for k in range(nfixed + nopt):
            nm = names[k] if k < len(names) else None
            ty = types[k] if k < len(types) else None
            if ty in ('dynamic', None) or ty.startswith('<'):
                ty = None
            if k == 0 and is_closure:
                nm, ty = ':closure', '<closure>'
            elif k == 0 and not static:
                cls = cdre.owner_class(f) if f is not None else None
                nm, ty = 'this', (cdre.str_of(cls.x['name']) if cdre.has_x(cls) else None)
            elif nm is None or nm.startswith('<') or nm == ':closure':
                builtin = {'int': 'n', 'double': 'x', 'num': 'x', 'String': 's', 'bool': 'flag',
                           'List': 'list', 'Map': 'map'}
                base = builtin.get(ty) or ((ty[0].lower() + ty[1:]) if ty else 'arg')
                base = re.sub(r'\W', '', base) or 'arg'
                nm = base if base not in seen else '{}{}'.format(base, k)
            seen.add(nm)
            params.append((nm, ty))
        self.params, self.nfixed, self.nopt, self.named = params, nfixed, nopt, named

    def param_sym(self, i):
        nm, ty = self.params[i]
        if nm == ':closure':
            return Sym('closure', '<closure>')
        return Sym(nm, ty)

    def param_at(self, off, var=False):
        """[x29, #off]: positional parameter i sits at 0x10 + 8*(n-1-i), n = positional count."""
        n = self.nfixed if (var or self.named) else self.nfixed + self.nopt
        i = n - 1 - (off - 0x10) // 8
        if self.params and 0 <= i < len(self.params) and (off - 0x10) % 8 == 0:
            return self.param_sym(i)
        return Sym('arg_{:x}'.format(off))

    def named_param(self):
        opt = self.params[self.nfixed:]
        if len(opt) == 1:
            return Sym(opt[0][0], opt[0][1])
        return Sym('<named param>')

    def field(self, obj, word):
        if isinstance(obj, PoolVal) and obj.kind == 'field' and word == FIELD_STATIC_VALUE_WORD:
            return Sym(obj.text, None)
        if isinstance(obj, Sym) and obj.type == '<closure>':
            if word == CLOSURE_CONTEXT_WORD:
                return Sym('ctx', '<ctx>')
            if word == CLOSURE_FUNCTION_WORD:
                return Sym('<closure>.function', '<fn>')
        if obj.type == '<ctx>':
            if word == 2:
                return CtxRef(obj, 2, None, '<ctx>')
            depth = _ctx_depth(obj)
            owner = self.ctx_owner(depth)
            name = self.labels.get('{} ctx[{}]'.format(owner, word)) if owner else None
            return CtxRef(obj, word, name, self.ctx_types.get((depth, word)))
        if obj.type == '<fn>' and word == 1:
            return Sym('<entry>', '<entry>')
        if isinstance(obj, PoolVal) and obj.kind == 'code' and word == 1:
            return Sym('<stub:{}>'.format(obj.text), '<stubentry>')
        if isinstance(obj, (Call, Sym, Field, Index, PoolVal, CtxRef)) and obj.type in self.class_fields:
            nm = self.class_fields[obj.type].get(word)
            if nm:
                return Field(obj, word, nm, self.app.field_types.get((obj.type, nm)))
        if obj.type in self.app.framework_fields:
            nm = self.app.framework_fields[obj.type].get(word)
            if nm:
                fname, ftype = nm
                if fname == '_widget':              # State<T>.widget: FooState -> Foo
                    fname, w = 'widget', re.sub(r'State$', '', obj.type)
                    ftype = w if w in self.class_fields or w in self.app.framework_fields else None
                return Field(obj, word, fname, ftype)
        return Field(obj, word)

    def ctx_owner(self, depth=0):
        """Function that allocated the context `depth` levels up from this function's context."""
        parts = self.entry['name'].split('.<closure')
        if len(parts) == 1:
            return parts[0] if depth == 0 else None
        k = len(parts) - 1 - depth
        if k < 1:
            return None
        return '.<closure'.join(parts[:k])

    # ---------------- symbolic execution ----------------
    def run(self):
        self.load()
        self.param_info()
        self.build_blocks()
        # loop headers: registers written inside [h, s] become phis at h
        self.loop_regs = {}
        for b in self.blocks:
            for s in b['succ']:
                if s <= b['addr']:
                    regs = set()
                    for bb in self.blocks:
                        if s <= bb['addr'] <= b['addr']:
                            for i in bb['ins']:
                                if i.ops and is_reg(i.ops[0]) and not i.mn.startswith(('st', 'cmp', 'tst', 'b', 'cb', 'tb')):
                                    regs.add(reg(i.ops[0]))
                                m = re.match(r'\[x29, #(-0x[0-9a-f]+)\]', i.ops[1]) if i.mn in ('stur', 'str') and len(i.ops) > 1 else None
                                if m:
                                    regs.add(('slot', int(m.group(1), 16)))
                    self.loop_regs.setdefault(s, set()).update(regs)
        self.states = {}
        self.phis = {}
        self.header_phis = {}
        for k, b in enumerate(self.blocks):
            st = self.entry_state(b, k)
            self.cur = b
            self.exec_block(b, st)
            for h in b['succ']:
                if h <= b['addr'] and h in self.header_phis:
                    for key, phi in self.header_phis[h].items():
                        v = st['r'].get(key)
                        if phi is not None and v is not None and not same(v, phi):
                            b['stmts'].append(stmt_assign(phi, v))
        return self

    def entry_state(self, b, k):
        if k == 0:
            return {'r': {'x4': Sym('argdesc', '<argdesc>')}, 'stack': [], 'flags': None}
        preds = [p for p in b['preds'] if p in self.states]
        if not preds:
            return {'r': {}, 'stack': [], 'flags': None}
        sts = [self.states[p] for p in preds]
        if len(sts) == 1 and b['addr'] not in self.loop_regs:
            return {'r': dict(sts[0]['r']), 'stack': list(sts[0]['stack']), 'flags': None}
        r = {}
        keys = set().union(*[s['r'].keys() for s in sts])
        loopr = self.loop_regs.get(b['addr'], set())
        for key in keys:
            vals = [s['r'].get(key) for s in sts]
            r[key] = self.merge(b, preds, vals, key, force=key in loopr)
        depth = min(len(s['stack']) for s in sts)
        stack = [self.merge(b, preds, [s['stack'][i] for s in sts], 'stk{}'.format(i)) for i in range(depth)]
        return {'r': r, 'stack': stack, 'flags': None}

    def merge(self, b, preds, vals, key, force=False):
        if any(v is None for v in vals):
            return None
        if not force:
            if all(same(v, vals[0]) for v in vals):
                return vals[0]
            nonnull = [v for v in vals if not (isinstance(v, Const) and v.text == 'null')
                       and not (isinstance(v, PoolVal) and v.kind == 'null')]
            if nonnull and all(same(v, nonnull[0]) for v in nonnull):
                return nonnull[0]      # `map[key]` (lookup result vs null on miss)
            if all(isinstance(v, (Addr, FpVar)) for v in vals):
                return vals[0]
        kname = 'slot{:x}'.format(-key[1]) if isinstance(key, tuple) else str(key)
        name = 'phi_{:x}_{}'.format(b['addr'], kname)
        phi = Sym(name, vals[0].type if all(v.type == vals[0].type for v in vals) else None,
                  vals[0].dom if all(v.dom == vals[0].dom for v in vals) else 't')
        for p, v in zip(preds, vals):
            pb = self.block_at[p]
            pb['stmts'].append(stmt_assign(phi, v))
        self.phis[name] = phi
        if force:
            self.header_phis.setdefault(b['addr'], {})[key] = phi
        return phi

    def get(self, st, r):
        if r == 'xzr':
            return Lit(0, 'u')
        v = st['r'].get(r)
        if v is None and r == 'x4' and self.cur is self.blocks[0]:
            return Sym('argdesc', '<argdesc>')
        if v is None:
            v = Sym('{}_in'.format(r)) if r not in ('x29', 'x15', 'x26', 'x27') else Sym(r)
        return v

    def set(self, st, r, v):
        if r in ('xzr', 'sp', 'x15', 'x29'):
            return
        st['r'][r] = v

    def emit(self, s):
        self.cur['stmts'].append(s)

    def call_result(self, call, st):
        t = self.new_tmp(call.type)
        self.emit(stmt_assign(t, call))
        st['r']['x0'] = t
        return t

    def popn(self, st, n):
        """Arguments of a call: the top n pushes. The `add x15, x15, #8n` that follows pops them."""
        args = st['stack'][-n:] if n else []
        return [a if a is not None else Unknown('arg') for a in args]

    def pop_count(self, b, idx):
        nxt = b['ins'][idx + 1] if idx + 1 < len(b['ins']) else None
        if nxt is not None and nxt.mn == 'add' and nxt.ops[:2] == ['x15', 'x15']:
            return imm(nxt.ops[2]) // 8
        return 0

    def mem(self, st, op):
        """-> (base_value, offset, writeback)"""
        m = RE_MEMOP.match(op)
        if not m:
            return None
        base = reg(m.group(1))
        off = int(m.group(2), 16) if m.group(2) else 0
        bv = st['r'].get(base) if base not in ('x29', 'x15', 'x26', 'x27') else Sym(base)
        if bv is None:
            bv = Sym('{}_in'.format(base))
        if isinstance(bv, Addr):
            return bv.base, bv.off + off, m.group(3) == '!'
        return bv, off, m.group(3) == '!'

    def load_mem(self, st, base, off):
        if isinstance(base, Sym) and base.name == 'x27':
            base, off = PP, off
        if base is PP:
            idx = (off - cdre.POOL_DATA_OFFSET) // 8
            if 0 <= idx < len(self.app.pool):
                return PoolVal(self.app, idx)
            return Unknown('pp+0x{:x}'.format(off))
        if isinstance(base, Sym) and base.name == 'x26':
            return THR_CONST.get(off) and Const(THR_CONST[off], 'bool' if off != 0xb8 else None) or Sym('THR[0x{:x}]'.format(off))
        if isinstance(base, Sym) and base.name == 'x29':
            if off > 0:
                return self.param_at(off)
            return st['r'].get(('slot', off)) or Sym('v{:x}'.format(-off))
        if isinstance(base, Sym) and base.name == 'x15':
            k = off // 8
            return st['stack'][-1 - k] if k < len(st['stack']) else Unknown('stack+{}'.format(k))
        if isinstance(base, FpVar):
            return self.param_at(off, var=True) if off >= 0x10 else self.named_param()
        if isinstance(base, ListLit) and (off - ARRAY_DATA_OFFSET) % 8 == 0:
            i = (off - ARRAY_DATA_OFFSET) // 8
            if 0 <= i < len(base.items) and base.items[i] is not None:
                return base.items[i]
        if (off + 1) % 8 == 0 and off > 0:
            return self.field(base, (off + 1) // 8)
        if off == 0x7:
            return base
        return Unknown('[{}+0x{:x}]'.format(base.render(), off))

    def store_mem(self, st, base, off, val):
        if isinstance(base, Sym) and base.name == 'x29':
            if off < 0:
                if _spill_alias_ok(val):
                    st['r'][('slot', off)] = val          # spill of an existing name: alias
                    return
                name = 'v{:x}'.format(-off)
                tgt = Sym(name, val.type, val.dom)
                self.emit(stmt_assign(tgt, val))
                st['r'][('slot', off)] = tgt
            return
        if isinstance(base, Sym) and base.name in ('x15', 'x26'):
            return
        val = as_tagged(val)
        if isinstance(base, ListLit) and (off - ARRAY_DATA_OFFSET) % 8 == 0:
            i = (off - ARRAY_DATA_OFFSET) // 8
            if 0 <= i < len(base.items):
                base.items[i] = val
                return
        if (off + 1) % 8 == 0 and isinstance(base, Sym) and base.type == '_Closure' and getattr(base, 'alloc_stmt', None):
            word = (off + 1) // 8
            a = base.alloc_stmt
            if word == CLOSURE_FUNCTION_WORD and isinstance(val, PoolVal) and val.kind == 'func':
                a.value = Const(closure_text(val.text))
            elif isinstance(val, Field) and isinstance(val.obj, PoolVal) and val.obj.kind == 'closure':
                a.value = Const(val.obj.text)
            return
        if (off + 1) % 8 == 0:
            tgt = self.field(base, (off + 1) // 8)
            if isinstance(tgt, CtxRef) and tgt.word == 2 and _is_null(val):
                return
            if isinstance(tgt, CtxRef) and val.type and tgt.word > 2:
                self.ctx_types[(_ctx_depth(base), tgt.word)] = val.type
            self.emit(St('store', target=tgt, value=val))
            return
        self.emit(St('store', target=Unknown('[{}+0x{:x}]'.format(base.render(), off)), value=val))

    def operand(self, st, o):
        o = o.strip()
        if o.startswith('#'):
            return Lit(imm(o))
        if is_reg(o):
            return self.get(st, reg(o))
        if re.fullmatch(r'd\d+', o):
            return st['r'].get(o) or Sym(o + '_in', dom='d')
        return Unknown(o)

    def shifted(self, st, ops):
        """second operand possibly with shift: 'x1', 'lsl #1' -> value"""
        v = self.operand(st, ops[0])
        if len(ops) > 1:
            m = re.match(r'(lsl|asr|lsr) #(\d+)', ops[1])
            if m:
                k = int(m.group(2))
                if m.group(1) == 'lsl' and k == 1 and v.dom == 'u':
                    return Sym(v.render(), v.type, 't') if isinstance(v, Sym) else v
                if m.group(1) == 'asr' and k == 1:
                    return self.untag(v)
                if m.group(1) == 'lsl':
                    return Bin('<<', v, Lit(k, 'u'), v.dom)
                return Bin('>>', v, Lit(k, 'u'), v.dom)
        return v

    def untag(self, v):
        if isinstance(v, Lit):
            return Lit(v.v >> 1 if v.dom == 't' else v.v, 'u')
        c = _clone_dom(v, 'u')
        return c

    def tag(self, v):
        if isinstance(v, Lit):
            return Lit(v.v << 1 if v.dom == 'u' else v.v, 't') if v.dom == 'u' else Lit(v.v, 't')
        return _clone_dom(v, 't')

    def arith(self, op, a, b):
        if a.dom == 'd' or b.dom == 'd':
            dom = 'd'
        elif a.dom == 't' or b.dom == 't':
            a, b, dom = as_tagged(a), as_tagged(b), 't'
        else:
            a, b, dom = as_untagged(a), as_untagged(b), 'u'
        if isinstance(a, Lit) and isinstance(b, Lit) and a.dom == b.dom and dom != 'd':
            va = a.v >> 1 if a.dom == 't' else a.v
            vb = b.v >> 1 if b.dom == 't' else b.v
            r = {'+': va + vb, '-': va - vb, '*': va * vb}.get(op)
            if r is not None:
                return Lit(r << 1 if dom == 't' else r, dom)
        if op == '+' and isinstance(b, Lit) and b.v < 0:
            op, b = '-', Lit(-b.v, b.dom)
        e = Bin(op, a, b, dom)
        e.type = 'int' if dom != 'd' else 'double'
        return e

    def cond_expr(self, st, cc):
        f = st.get('flags')
        if f is None:
            return Unknown('flags')
        if f[0] == 'cmp':
            a, b = f[1], f[2]
            if a.dom == 't' or b.dom == 't':
                a, b = as_tagged(a), as_tagged(b)
            else:
                a, b = as_untagged(a), as_untagged(b)
            op = COND.get(cc)
            if op is None:
                return Unknown(cc)
            for x, y in ((a, b), (b, a)):
                if isinstance(y, Const) and y.text in ('true', 'false') and op in ('==', '!='):
                    pos = (y.text == 'true') == (op == '==')
                    return x if pos else Un('!', x)
            if cc in ('eq', 'ne') and isinstance(b, (Const, PoolVal)) and b.render() == 'null':
                return Bin(op, a, NULL)
            return Bin(op, a, b)
        if f[0] == 'tst':
            v = Bin('&', f[1], f[2], 'u')
            return Bin('==' if cc == 'eq' else '!=', v, Lit(0, 'u'))
        return Unknown(cc)

    def terminate(self, b, cond, target):
        b['term'] = ('if', cond, target) if cond is not None else ('goto', target)

    def exec_block(self, b, st):
        ins = b['ins']
        for idx, i in enumerate(ins):
            try:
                self.step(b, st, i, idx)
            except Exception as e:  # keep going; surface the problem inline
                self.emit(St('comment', text='lift error at 0x{:x} `{}`: {}'.format(i.addr, i.text, e)))
        self.states[b['addr']] = st

    def step(self, b, st, i, idx):
        mn, ops = i.mn, i.ops
        if i.pseudo:
            p = i.pseudo
            if p[0] == 'untag':
                self.set(st, p[1], self.untag(self.get(st, p[2])))
            elif p[0] == 'tag':
                self.set(st, p[1], self.tag(self.get(st, p[2])))
            elif p[0] == 'box':
                v = st['r'].get(p[2]) if p[2].startswith('d') else self.get(st, p[2])
                v = v or Sym(p[2])
                self.set(st, p[1], _clone_dom(v, 't'))
            elif p[0] == 'cid':
                self.set(st, p[1], Call('classId', [self.get(st, p[2])], kind='call'))
                st['r'][p[1]].pure = True
            elif p[0] == 'typecheck':
                pass
            return
        # ---- prologue / epilogue noise
        if mn in ('stp', 'ldp') and ops[:2] == ['x29', 'x30']:
            return
        if mn == 'and' and ops[0] == 'sp':
            return
        if mn in ('sub', 'add') and ops[0] == 'x15':
            if mn == 'add' and ops[1] == 'x15':
                n = imm(ops[2]) // 8
                del st['stack'][max(0, len(st['stack']) - n):]
            return
        if mn == 'mov' and ops[0] == 'x15':
            return
        if mn == 'sub' and ops[0] == 'x16' and ops[1] == 'x15':
            return
        # ---- moves
        if mn in ('mov', 'movz'):
            if ops[1].startswith('#'):
                self.set(st, reg(ops[0]), Lit(imm(ops[1])))
            else:
                self.set(st, reg(ops[0]), self.operand(st, ops[1]))
            return
        if mn == 'movk':
            v = self.get(st, reg(ops[0]))
            sh = int(re.search(r'lsl #(\d+)', ops[2]).group(1)) if len(ops) > 2 else 0
            if isinstance(v, Lit):
                self.set(st, reg(ops[0]), Lit(v.v | (imm(ops[1]) << sh)))
            return
        if mn == 'fmov':
            if ops[1].startswith('#'):
                st['r'][ops[0]] = Lit(float(ops[1][1:]), 'd')
            else:
                v = self.operand(st, ops[1])
                if re.fullmatch(r'd\d+', ops[0]) and isinstance(v, PoolVal) and v.kind == 'imm':
                    # unboxed double constant: pool holds the raw IEEE-754 bits
                    v = Lit(struct.unpack('<d', struct.pack('<Q', v.raw['raw_value'] & (2**64 - 1)))[0], 'd')
                st['r'][ops[0] if not is_reg(ops[0]) else reg(ops[0])] = v
            return
        # ---- loads
        if mn in ('ldr', 'ldur', 'ldurh', 'ldurb', 'ldrb', 'ldrh', 'ldursw'):
            m = self.mem(st, ops[1])
            if m is None:
                return
            base, off, wb = m
            if len(ops) > 2 and isinstance(base, Sym) and base.name == 'x15':   # post-index pop
                v = st['stack'].pop() if st['stack'] else Unknown('stack')
                self.set(st, reg(ops[0]), v)
                return
            v = self.load_mem(st, base, off)
            if ops[0].startswith('d'):
                st['r'][ops[0]] = _clone_dom(v, 'd')
            else:
                self.set(st, reg(ops[0]), v)
            return
        if mn == 'ldp':
            m = self.mem(st, ops[2])
            if m is None:
                return
            base, off, _ = m
            if base is PP or (isinstance(base, Sym) and base.name == 'x27'):
                self.set(st, reg(ops[0]), self.load_mem(st, PP, off))
                self.set(st, reg(ops[1]), Sym('<icentry>'))
            return
        # ---- stores
        if mn in ('str', 'stur', 'strb', 'sturb', 'strh'):
            m = self.mem(st, ops[1])
            if m is None:
                return
            base, off, wb = m
            val = self.operand(st, ops[0]) if not ops[0].startswith('d') else (st['r'].get(ops[0]) or Sym(ops[0]))
            if isinstance(base, Sym) and base.name == 'x15' and wb:
                st['stack'].append(as_tagged(val))
                return
            if isinstance(base, Sym) and base.name == 'x26':
                return
            self.store_mem(st, base, off, val)
            return
        if mn == 'stp':
            m = self.mem(st, ops[2])
            if m and isinstance(m[0], Sym) and m[0].name == 'x15' and m[2]:
                st['stack'].append(as_tagged(self.operand(st, ops[1])))
                st['stack'].append(as_tagged(self.operand(st, ops[0])))
            return
        # ---- arithmetic
        if mn in ('add', 'adds', 'sub', 'subs'):
            d, a = reg(ops[0]), self.operand(st, ops[1])
            if ops[1] == 'x29' and len(ops) > 3:
                self.set(st, d, FpVar())
                return
            if ops[1] == 'x29' and len(ops) == 3 and ops[2].startswith('#'):
                k = imm(ops[2])
                self.set(st, d, Addr(Sym('x29'), k if mn.startswith('add') else -k))
                return
            if len(ops) > 3 and ops[2].startswith('#') and 'lsl #12' in ops[3]:
                bv = imm(ops[2]) << 12
            else:
                bv = None
            if (ops[1] == 'x27' or isinstance(a, Addr) or (a is PP)) and (ops[2].startswith('#')):
                k = bv if bv is not None else imm(ops[2])
                base = PP if ops[1] == 'x27' else (a.base if isinstance(a, Addr) else a)
                off0 = a.off if isinstance(a, Addr) else 0
                self.set(st, d, Addr(base, off0 + (k if mn.startswith('add') else -k)))
                return
            if mn == 'add' and isinstance(a, ListLit) and len(ops) == 4 and is_reg(ops[2]):
                # large array literals index past imm range: add xD, xArr, xIdx(smi const), lsl #2
                iv = self.get(st, reg(ops[2]))
                sm = re.fullmatch(r'lsl #(\d+)', ops[3].strip())
                if isinstance(iv, Lit) and isinstance(iv.v, int) and sm:
                    self.set(st, d, Addr(a, iv.v << int(sm.group(1))))
                    return
            b2 = Lit(bv, 'u') if bv is not None else self.shifted(st, ops[2:])
            if mn.startswith('add') and ops[2].startswith('#') and a.dom == 't' and not isinstance(a, Lit):
                # address arithmetic on an object (array element / field address)
                k = imm(ops[2])
                if k % 8 == 7 or isinstance(a, ListLit):
                    self.set(st, d, Addr(a, k))
                    return
            op = '+' if mn.startswith('add') else '-'
            if mn == 'subs' and ops[0] == ops[1]:
                st['flags'] = ('cmp', a, b2)
            r = self.arith(op, a, b2)
            if mn == 'adds' or mn == 'subs':
                st['flags'] = st['flags'] if mn == 'subs' and ops[0] == ops[1] else ('cmp', r, Lit(0, r.dom))
            self.set(st, d, r)
            return
        if mn in ('mul', 'sdiv', 'udiv', 'lsl', 'asr', 'lsr', 'and', 'orr', 'eor', 'neg'):
            d = reg(ops[0])
            if mn == 'neg':
                self.set(st, d, Un('-', self.operand(st, ops[1]), self.operand(st, ops[1]).dom))
                return
            a, b2 = self.operand(st, ops[1]), self.shifted(st, ops[2:])
            if mn == 'asr' and isinstance(b2, Lit) and b2.v == 1:
                self.set(st, d, self.untag(a))
                return
            if mn == 'lsl' and isinstance(b2, Lit) and b2.v == 1 and a.dom == 'u':
                self.set(st, d, self.tag(a))
                return
            op = {'mul': '*', 'sdiv': '~/', 'udiv': '~/', 'lsl': '<<', 'asr': '>>', 'lsr': '>>',
                  'and': '&', 'orr': '|', 'eor': '^'}[mn]
            if op in ('<<', '>>', '&', '|', '^'):
                a, b2 = as_untagged(a), as_untagged(b2)
            self.set(st, d, self.arith(op, a, b2) if op in ('*', '~/') else Bin(op, a, b2, 'u'))
            return
        if mn in ('madd', 'msub'):
            a, b2, c = (self.operand(st, o) for o in ops[1:4])
            self.set(st, reg(ops[0]), self.arith('+' if mn == 'madd' else '-', c, self.arith('*', a, b2)))
            return
        # ---- floating point
        if mn in ('fadd', 'fsub', 'fmul', 'fdiv'):
            a, b2 = (st['r'].get(o) or Sym(o + '_in', dom='d') for o in ops[1:3])
            a, b2 = _as_double(a), _as_double(b2)
            e = Bin({'fadd': '+', 'fsub': '-', 'fmul': '*', 'fdiv': '/'}[mn], a, b2, 'd')
            e.type = 'double'
            st['r'][ops[0]] = e
            return
        if mn in ('fneg', 'fabs', 'fsqrt'):
            a = st['r'].get(ops[1]) or Sym(ops[1])
            if mn == 'fneg' and isinstance(a, Lit) and isinstance(a.v, float):
                st['r'][ops[0]] = Lit(-a.v, 'd')
            else:
                st['r'][ops[0]] = Un('-', a, 'd') if mn == 'fneg' else Call(mn[1:], [a])
            return
        if mn == 'scvtf':
            v = as_untagged(self.operand(st, ops[1]))
            st['r'][ops[0]] = _clone_dom(v, 'd') if not isinstance(v, Lit) else Lit(float(v.v), 'd')
            return
        if mn in ('fcvtzs', 'fcvtms', 'fcvtps', 'frintx', 'frintm', 'frintp', 'frintz', 'frinta'):
            a = st['r'].get(ops[1]) or Sym(ops[1])
            name = {'fcvtzs': 'toInt', 'fcvtms': 'floor', 'fcvtps': 'ceil', 'frintm': 'floorToDouble',
                    'frintp': 'ceilToDouble', 'frintz': 'truncateToDouble', 'frinta': 'roundToDouble',
                    'frintx': 'roundToDouble'}[mn]
            r = Call(name, [], recv=a)
            if is_reg(ops[0]):
                r.dom = 'u'
                self.set(st, reg(ops[0]), r)
            else:
                r.dom = 'd'
                st['r'][ops[0]] = r
            return
        if mn == 'fcmp':
            a = st['r'].get(ops[0]) or Sym(ops[0])
            b2 = Lit(0.0, 'd') if ops[1].startswith('#') else (st['r'].get(ops[1]) or Sym(ops[1]))
            st['flags'] = ('cmp', _as_double(a), _as_double(b2))
            return
        # ---- compare / branch
        if mn in ('cmp', 'cmn'):
            a, b2 = self.operand(st, ops[0]), self.shifted(st, ops[1:])
            if mn == 'cmn':
                b2 = Un('-', b2, b2.dom)
            st['flags'] = ('cmp', a, b2)
            return
        if mn == 'tst':
            st['flags'] = ('tst', self.operand(st, ops[0]), self.shifted(st, ops[1:]))
            return
        if mn in ('csel', 'csinc', 'cset', 'csetm', 'cinc'):
            if mn == 'cset':
                self.set(st, reg(ops[0]), self.cond_expr(st, ops[1]))
            elif mn == 'csel':
                c = self.cond_expr(st, ops[3])
                self.set(st, reg(ops[0]), Cond(c, self.operand(st, ops[1]), self.operand(st, ops[2])))
            return
        if mn.startswith('b.') or mn in ('b', 'cbz', 'cbnz', 'tbz', 'tbnz'):
            t = branch_target(i)
            if t is not None and t >= self.main_end:
                return                       # slow path: ignored
            if mn in ('b', 'b.al'):
                self.terminate(b, None, t)
                return
            if mn in ('cbz', 'cbnz'):
                v = self.operand(st, ops[0])
                c = Bin('==' if mn == 'cbz' else '!=', as_untagged(v), Lit(0, 'u'))
            elif mn in ('tbz', 'tbnz'):
                v = self.operand(st, ops[0])
                bit = imm(ops[1])
                if bit == 0:
                    c = Call('isSmi', [v]) if mn == 'tbz' else Un('!', Call('isSmi', [v]))
                else:
                    c = Bin('==' if mn == 'tbz' else '!=', Bin('&', as_untagged(v), Lit(1 << bit, 'u'), 'u'), Lit(0, 'u'))
            else:
                f = st.get('flags')
                if f and f[0] == 'cmp' and mn in ('b.ne', 'b.eq') and _is_lookup_check(f[1], f[2]):
                    if mn == 'b.ne':
                        self.terminate(b, None, t)      # key found (the miss path only yields null)
                    return
                if f and f[0] == 'cmp' and any(isinstance(x, PoolVal) and 'sentinel' in x.desc for x in f[1:]):
                    if mn == 'b.ne':
                        self.terminate(b, None, t)      # initialised: skip the lazy-init call
                    return
                c = self.cond_expr(st, mn[2:])
            self.terminate(b, c, t)
            return
        if mn == 'ret':
            v = st['r'].get('x0')
            self.emit(St('return', value=as_tagged(v) if v is not None else None))
            return
        if mn in ('brk', 'br'):
            return
        if mn == 'bl':
            self.do_bl(b, st, i, idx)
            return
        if mn == 'blr':
            self.do_blr(b, st, i, idx)
            return
        if mn in ('nop', 'dmb', 'prfm'):
            return
        self.emit(St('comment', text='asm: ' + i.text))

    # ---------------- calls ----------------
    def do_bl(self, b, st, i, idx):
        t = branch_target(i)
        sym = self.app.sym_by_addr.get(t) or self.app.sym_by_addr.get(t - cdre.UNCHECKED_ENTRY_OFFSET)
        name = sym['name'] if sym else (self.app.symbolize(t) or 'sub_{:x}'.format(t))
        n = self.pop_count(b, idx)
        args = self.popn(st, n)
        st['stack'] += [None] * 0
        args = self.label_named(st, args)
        self.call_named(st, name, args, sym)

    def label_named(self, st, args):
        """Wrap arguments in NamedArg using the ArgumentsDescriptor loaded into x4 for this call."""
        ad = st['r'].pop('x4', None)
        if not isinstance(ad, PoolVal) or ad.ref is None or not cdre.has_x(ad.ref):
            return args
        if not ad.ref.is_cid('ImmutableArray', 'Array'):
            return args
        vals = []
        for it in ad.ref.x.get('value') or []:
            if cdre.has_x(it) and it.is_cid('OneByteString', 'TwoByteString'):
                vals.append(cdre.str_of(it))
            elif cdre.has_x(it):
                vals.append(it.x.get('value'))
            else:
                vals.append(it)
        if len(vals) < 4 or not isinstance(vals[1], int) or vals[1] != len(args):
            return args
        names = vals[3:-1]
        out = list(args)
        for k in range(0, len(names) - 1, 2):
            nm, pos = names[k], names[k + 1]
            if isinstance(nm, str) and isinstance(pos, int) and 0 <= pos < len(out):
                out[pos] = NamedArg(nm, out[pos])
        return out

    def call_named(self, st, name, args, sym=None, dynamic=False):
        while args and isinstance(args[0], PoolVal) and args[0].desc.startswith('TypeArguments'):
            args = args[1:]
        cn = clean_name(name)
        short = cn.split('.')[-1]
        if cn.startswith('alloc:'):
            cls = clean_name(cn[6:])
            self.call_result(Call(cls, [], kind='new', type_=cls), st)
            st['r']['x0'].type = cls
            st['r']['x0'].fresh = True
            st['r']['x0'].alloc_stmt = self.cur['stmts'][-1]
            return
        if '_boundsCheckForPartialInstantiation' in cn:
            return
        if 'stub:' in cn:
            self.emit(St('comment', text='call {}'.format(cn)))
            return
        if short == '_getValueOrData' and len(args) == 2:
            st['r']['x0'] = Index(args[0], args[1])
            return
        if short in ('_fromLiteral', '_interpolate', '_interpolateSingle', 'withData') and args:
            arr = args[-1]
            items = arr.items if isinstance(arr, ListLit) else [arr]
            if 'Map' in cn:
                st['r']['x0'] = MapLit(items)
            elif short == '_interpolate':
                st['r']['x0'] = Interp(items)
            elif short == '_interpolateSingle':
                st['r']['x0'] = Interp([arr])
            else:
                lst = ListLit(0)
                lst.items = list(items)
                self.call_result(lst, st)
                st['r']['x0'].type = 'List'
            return
        if short in ('roundToDouble', 'toInt', 'round', 'floor', 'ceil', 'toDouble', 'abs', 'truncate') and len(args) == 1:
            a = args[0]
            if short == 'toInt' and isinstance(a, Call) and a.fn == 'roundToDouble':
                r = Call('round', [], recv=a.recv)
            else:
                r = Call(short, [], recv=a)
            r.type = 'int' if short in ('toInt', 'round', 'floor', 'ceil', 'truncate') else 'double'
            self.call_result(r, st)
            return
        op = short
        if op.startswith('get:') and len(args) == 1:
            r = Field(args[0], 0, op[4:])
            r.pure = False
            self.call_result(Call(op[4:], [], recv=args[0], kind='get'), st)
            return
        if op.startswith('set:') and len(args) == 2:
            self.emit(St('store', target=Field(args[0], 0, op[4:]), value=args[1]))
            return
        if op == '[]' and len(args) == 2:
            self.call_result(_mk_index_call(args[0], args[1]), st)
            return
        if op == '[]=' and len(args) == 3:
            self.emit(St('store', target=Index(args[0], args[1]), value=args[2]))
            return
        if op in BINOPS and len(args) == 2 and (dynamic or cn.startswith('_IntegerImplementation') or
                                                 cn.startswith('_Double') or cn.startswith('_OneByteString') or
                                                 cn.startswith('_StringBase') or cn.startswith('Object')):
            e = Bin(op, args[0], args[1])
            e.pure = False
            e.type = 'bool' if op in ('==', '<', '>', '<=', '>=') else None
            self.call_result(e, st)
            return
        if op in ('unary-',) and len(args) == 1:
            self.call_result(Un('-', args[0]), st)
            return
        # generic call
        func = self.app.func_by_addr.get(sym['addr']) if sym else None
        rtype = None
        if func is not None:
            rt = cdre.type_name(func.x['result_type'])
            rtype = None if rt in ('dynamic', 'void') or rt.startswith('<') else rt
        static = sym['static'] if sym else False
        kind = sym['kind'] if sym else 'regular'
        if kind == 'constructor':
            cls = cn.split('.')[0]
            ctor = cn.split('.', 1)[1] if '.' in cn else ''
            ctor = ctor[len(cls) + 1:] if ctor.startswith(cls + '.') else ctor
            recv, rest = (args[0], args[1:]) if args else (None, [])
            label = cls + ('.' + ctor if ctor and ctor != cls else '')
            if recv is not None and getattr(recv, 'fresh', False):
                for s in reversed(self.cur['stmts']):
                    if s.kind == 'assign' and s.target is recv:
                        s.value = Call(label, rest, kind='new', type_=cls)
                        break
                else:
                    a = getattr(recv, 'alloc_stmt', None)
                    if a is not None and a.kind == 'assign' and a.target is recv:
                        a.value = Call(label, rest, kind='new', type_=cls)
                    else:
                        self.emit(stmt_assign(recv, Call(label, rest, kind='new', type_=cls)))
                st['r']['x0'] = recv
                return
            self.call_result(Call(label, rest, kind='new', type_=cls), st)
            return
        if dynamic or (not static and kind not in ('closure',) and args and sym is not None and '.' in cn):
            if args:
                self.call_result(Call(short if dynamic else cn.split('.')[-1], args[1:], recv=args[0], type_=rtype), st)
                return
        self.call_result(Call(cn, args, type_=rtype), st)

    def do_blr(self, b, st, i, idx):
        r = reg(i.ops[0])
        tgt = self.get(st, r)
        n = self.pop_count(b, idx)
        if isinstance(tgt, Sym) and tgt.name == '<icentry>':
            ic = st['r'].get('x5')
            args = self.popn(st, n)
            name = ic.text if isinstance(ic, PoolVal) and ic.kind == 'call' else '<dyn>'
            self.call_named(st, name, args, dynamic=True)
            return
        if isinstance(tgt, Sym) and tgt.type == '<stubentry>':
            stub = tgt.name[6:-1]
            if 'AllocateArray' in stub:
                ln = as_tagged(self.get(st, 'x2'))
                arr = ListLit(ln.v >> 1 if isinstance(ln, Lit) else 0)
                st['r']['x0'] = arr
            elif 'AllocateContext' in stub:
                st['r']['x0'] = Sym('ctx', '<ctx>')
            else:
                self.popn(st, n)
                self.emit(St('comment', text='call {}'.format(stub)))
            return
        if isinstance(tgt, Sym) and tgt.name == '<entry>':
            args = self.popn(st, n)
            clos = args[0] if args else Unknown('closure')
            self.call_result(Call(clos.r(100), args[1:]), st)
            return
        if isinstance(tgt, Sym) and tgt.name.startswith('THR['):
            args = self.popn(st, n)
            ic = st['r'].get('x5')
            if isinstance(ic, PoolVal) and ic.kind == 'call':
                self.call_named(st, ic.text, args, dynamic=True)
            else:
                self.emit(St('comment', text='runtime call {} {}'.format(tgt.name, ', '.join(a.render() for a in args))))
            return
        if isinstance(tgt, Field) and tgt.word == 1 and isinstance(tgt.obj, Field) and tgt.obj.word == CLOSURE_FUNCTION_WORD:
            args = self.popn(st, n)
            self.call_result(Call(args[0].r(100) if args else tgt.obj.obj.r(100), args[1:]), st)
            return
        if r == 'x9':          # type test stub
            return
        args = self.popn(st, n)
        self.call_result(Call('(*{})'.format(tgt.render()), args), st)


def closure_text(name):
    m = re.search(r'<closure:([^<>]*)>$', name)
    if m and m.group(1) != '<anonymous closure>':
        return m.group(1)
    return '<{}>'.format(name.replace('gameEngine.', '').replace('<closure:<anonymous closure>>', 'λ'))


def _ctx_depth(c):
    d = 0
    while isinstance(c, CtxRef) and c.word == 2:
        d += 1
        c = c.obj
    return d


def _is_null(v):
    return (isinstance(v, Const) and v.text == 'null') or (isinstance(v, PoolVal) and v.kind == 'null')


def _spill_alias_ok(v):
    if isinstance(v, (Sym, Const, PoolVal, Lit, ListLit)):
        return True
    if isinstance(v, Field):
        return _spill_alias_ok(v.obj)
    return False


def _is_lookup_check(a, b):
    for x, y in ((a, b), (b, a)):
        if isinstance(x, Field) and x.word == 4 and isinstance(y, Index) and not getattr(y, 'pure', True) is False:
            return True
        if isinstance(x, Field) and x.word == 4 and isinstance(y, Index):
            return True
    return False


def _mk_index_call(obj, key):
    e = Index(obj, key)
    e.pure = False
    return e


def _clone_dom(v, dom):
    import copy
    if isinstance(v, Lit):
        return Lit(v.v, dom)
    c = copy.copy(v)
    c.dom = dom
    return c


def _as_double(v):
    if isinstance(v, Lit):
        return Lit(float(v.v), 'd')
    return v


# ----------------------------------------------------------------------------------------------
# Post-processing & printing
# ----------------------------------------------------------------------------------------------
def walk(e, fn):
    """yield every sub-expression"""
    if e is None:
        return
    fn(e)
    for attr in ('a', 'b', 'c', 'obj', 'key', 'recv', 'value', 'target'):
        sub = getattr(e, attr, None)
        if isinstance(sub, E):
            walk(sub, fn)
    for attr in ('args', 'items'):
        for sub in getattr(e, attr, None) or []:
            if isinstance(sub, E):
                walk(sub, fn)
    for _, sub in getattr(e, 'named', None) or []:
        walk(sub, fn)


def replace(e, name, new):
    if isinstance(e, Sym) and e.name == name:
        return new
    for attr in ('a', 'b', 'c', 'obj', 'key', 'recv'):
        sub = getattr(e, attr, None)
        if isinstance(sub, E):
            setattr(e, attr, replace(sub, name, new))
    for attr in ('args', 'items'):
        lst = getattr(e, attr, None)
        if lst:
            setattr(e, attr, [replace(x, name, new) if isinstance(x, E) else x for x in lst])
    if getattr(e, 'named', None):
        e.named = [(k, replace(v, name, new)) for k, v in e.named]
    return e


def stmt_exprs(s):
    out = []
    for attr in ('value', 'target', 'cond'):
        v = getattr(s, attr, None)
        if isinstance(v, E):
            out.append((attr, v))
    return out


def side_effecting(s):
    if s.kind in ('store', 'return'):
        return True
    if s.kind == 'assign':
        found = []
        walk(s.value, lambda x: found.append(x) if not x.pure else None)
        return bool(found)
    return False


def prune_unreachable(lifter):
    blocks = lifter.blocks
    pos = {b['addr']: k for k, b in enumerate(blocks)}
    seen, work = set(), [blocks[0]['addr']]
    while work:
        a = work.pop()
        if a in seen or a not in pos:
            continue
        seen.add(a)
        b = blocks[pos[a]]
        last = b['ins'][-1]
        nxt = blocks[pos[a] + 1]['addr'] if pos[a] + 1 < len(blocks) else None
        term = b['term']
        if term and term[0] == 'goto':
            work.append(term[1])
        elif term and term[0] == 'if':
            work += [term[2], nxt]
        elif last.mn not in ('ret', 'br', 'brk') and not any(st.kind == 'return' for st in b['stmts']):
            work.append(nxt)
    lifter.blocks = [b for b in blocks if b['addr'] in seen]


def block_succs(blocks, k):
    b = blocks[k]
    nxt = blocks[k + 1]['addr'] if k + 1 < len(blocks) else None
    term = b['term']
    if term and term[0] == 'goto':
        return [term[1]]
    if term and term[0] == 'if':
        return [term[2], nxt]
    if b['ins'][-1].mn in ('ret', 'br', 'brk') or any(st.kind == 'return' for st in b['stmts']):
        return []
    return [nxt] if nxt is not None else []


def merge_linear(lifter):
    """fuse A->B when B's only predecessor is A and A only goes to B (no control flow between them)"""
    blocks = lifter.blocks
    changed = True
    while changed:
        changed = False
        preds = {}
        for k, b in enumerate(blocks):
            for t in block_succs(blocks, k):
                preds.setdefault(t, []).append(b['addr'])
        for k, a in enumerate(blocks[:-1]):
            succ = block_succs(blocks, k)
            if len(succ) != 1:
                continue
            bk = next((j for j, x in enumerate(blocks) if x['addr'] == succ[0]), None)
            if bk is None or bk == 0 or preds.get(succ[0]) != [a['addr']]:
                continue
            b = blocks[bk]
            if bk != k + 1:
                continue                     # keep layout order simple: only fuse adjacent blocks
            a['stmts'] += b['stmts']
            a['term'] = b['term']
            a['ins'] = a['ins'] + b['ins']
            del blocks[bk]
            changed = True
            break


def simplify(lifter):
    prune_unreachable(lifter)
    merge_linear(lifter)
    blocks = lifter.blocks
    # terminators become statements so inlining sees their uses
    for b in blocks:
        if b['term'] and b['term'][0] == 'if':
            b['stmts'].append(St('if', cond=b['term'][1], target=b['term'][2]))
        elif b['term']:
            b['stmts'].append(St('goto', target=b['term'][1]))
    all_stmts = [s for b in blocks for s in b['stmts']]
    for b in blocks:
        b['stmts'] = [_compound(s) for s in b['stmts']]

    def uses(name):
        cnt = []
        for s in all_stmts:
            for attr, v in stmt_exprs(s):
                if attr == 'target' and s.kind == 'assign':
                    continue
                walk(v, lambda x: cnt.append(1) if isinstance(x, Sym) and x.name == name else None)
        return len(cnt)

    def defs(name):
        return [s for s in all_stmts if s.kind == 'assign' and isinstance(s.target, Sym) and s.target.name == name]

    def drop_dead():
        nonlocal all_stmts
        changed = True
        while changed:
            changed = False
            all_stmts = [s for b in blocks for s in b['stmts']]
            for b in blocks:
                out = []
                for s in b['stmts']:
                    if s.kind == 'assign' and isinstance(s.target, Sym) and \
                            re.fullmatch(r'phi_\w+|v[0-9a-f]+', s.target.name) and uses(s.target.name) == 0:
                        if side_effecting(s):
                            out.append(St('expr', value=s.value))
                        changed = True
                        continue
                    out.append(s)
                b['stmts'] = out
        all_stmts = [s for b in blocks for s in b['stmts']]

    drop_dead()
    fold_constructors(blocks)
    all_stmts = [s for b in blocks for s in b['stmts']]
    # 0. names whose every definition is the same plain value -> alias
    for name in {s.target.name for s in all_stmts if s.kind == 'assign' and isinstance(s.target, Sym)}:
        if not re.fullmatch(r'phi_\w+|v[0-9a-f]+', name):
            continue
        ds = defs(name)
        if len(ds) > 1 and all(isinstance(d.value, Sym) and d.value.render() == ds[0].value.render() for d in ds) \
                and ds[0].value.render() != name:
            val = ds[0].value
            for s2 in all_stmts:
                if s2 in ds:
                    continue
                for attr, v in stmt_exprs(s2):
                    if attr == 'target' and s2.kind == 'assign':
                        continue
                    setattr(s2, attr, replace(v, name, val))
            for b in blocks:
                b['stmts'] = [x for x in b['stmts'] if x not in ds]
            all_stmts = [s for b in blocks for s in b['stmts']]
    # 1. frame slots / phis assigned exactly once from a plain symbol or constant -> alias
    changed = True
    while changed:
        changed = False
        names = {s.target.name for s in all_stmts if s.kind == 'assign' and isinstance(s.target, Sym)}
        for name in names:
            ds = defs(name)
            if len(ds) == 1 and isinstance(ds[0].value, (Sym, PoolVal, Const)) and not name.startswith('t') \
                    and not (isinstance(ds[0].value, Sym) and ds[0].value.name == name):
                val = ds[0].value
                for s in all_stmts:
                    if s is ds[0]:
                        continue
                    for attr, v in stmt_exprs(s):
                        if attr == 'target' and s.kind == 'assign':
                            continue
                        setattr(s, attr, replace(v, name, val))
                all_stmts.remove(ds[0])
                for b in blocks:
                    if ds[0] in b['stmts']:
                        b['stmts'].remove(ds[0])
                changed = True
    # 2. inline single-use temps when no side effect sits between def and use (same block)
    for b in blocks:
        k = 0
        while k < len(b['stmts']):
            s = b['stmts'][k]
            if s.kind == 'assign' and isinstance(s.target, Sym) and re.fullmatch(r't\d+', s.target.name):
                name = s.target.name
                nuse = uses(name)
                if nuse == 0:
                    if side_effecting(s):
                        b['stmts'][k] = St('expr', value=s.value)
                    else:
                        b['stmts'].pop(k)
                        all_stmts.remove(s)
                        continue
                elif nuse == 1 or not side_effecting(s):
                    # find the user in this block
                    j = next((j for j in range(k + 1, len(b['stmts']))
                              if any(_mentions(v, name) for a, v in stmt_exprs(b['stmts'][j])
                                     if not (a == 'target' and b['stmts'][j].kind == 'assign'))), None)
                    if j is not None and (nuse == 1 or not side_effecting(s)) and \
                            (not side_effecting(s) or not any(side_effecting(b['stmts'][m]) for m in range(k + 1, j))):
                        if nuse == 1 or not side_effecting(s):
                            for m in range(k + 1, len(b['stmts'])):
                                for attr, v in stmt_exprs(b['stmts'][m]):
                                    if attr == 'target' and b['stmts'][m].kind == 'assign':
                                        continue
                                    setattr(b['stmts'][m], attr, replace(v, name, s.value))
                            if nuse == 1 or all(not _mentions_any(blk, name) for blk in blocks if blk is not b):
                                b['stmts'].pop(k)
                                all_stmts.remove(s)
                                continue
            k += 1
    drop_dead()
    # 3. single-definition locals holding a pure value used once: inline
    for name in sorted({s.target.name for s in all_stmts if s.kind == 'assign' and isinstance(s.target, Sym)}):
        if not re.fullmatch(r'phi_\w+|v[0-9a-f]+', name):
            continue
        ds = defs(name)
        if len(ds) == 1 and uses(name) == 1 and not side_effecting(ds[0]):
            for s2 in all_stmts:
                for attr, v in stmt_exprs(s2):
                    if attr == 'target' and s2.kind == 'assign':
                        continue
                    setattr(s2, attr, replace(v, name, ds[0].value))
            for b in blocks:
                if ds[0] in b['stmts']:
                    b['stmts'].remove(ds[0])
            all_stmts.remove(ds[0])
    # 4. retry temp inlining now that locals are gone
    for b in blocks:
        k = 0
        while k < len(b['stmts']):
            s = b['stmts'][k]
            if s.kind == 'assign' and isinstance(s.target, Sym) and re.fullmatch(r't\d+', s.target.name) and uses(s.target.name) == 1:
                name = s.target.name
                j = next((j for j in range(k + 1, len(b['stmts']))
                          if any(_mentions(v, name) for a, v in stmt_exprs(b['stmts'][j])
                                 if not (a == 'target' and b['stmts'][j].kind == 'assign'))), None)
                if j is not None and (not side_effecting(s) or not any(side_effecting(b['stmts'][m]) for m in range(k + 1, j))):
                    for attr, v in stmt_exprs(b['stmts'][j]):
                        if attr == 'target' and b['stmts'][j].kind == 'assign':
                            continue
                        setattr(b['stmts'][j], attr, replace(v, name, s.value))
                    b['stmts'][j] = _compound(b['stmts'][j])
                    b['stmts'].pop(k)
                    all_stmts.remove(s)
                    continue
            k += 1
    # 5. friendly names for remaining locals
    names, n = {}, 0
    for b in blocks:
        for s in b['stmts']:
            if s.kind == 'assign' and isinstance(s.target, Sym) and re.fullmatch(r'phi_\w+|v[0-9a-f]+', s.target.name) \
                    and s.target.name not in names:
                n += 1
                names[s.target.name] = 'local{}'.format(n)
    for b in blocks:
        for s in b['stmts']:
            for attr, v in stmt_exprs(s):
                for old, new in names.items():
                    v = replace(v, old, Sym(new))
                setattr(s, attr, v)


def fold_constructors(blocks):
    """t = Foo(); ...; t.a = x; t.b = y;  ->  t = Foo(a: x, b: y)  (inlined constructor bodies)"""
    for b in blocks:
        stmts = b['stmts']
        k = 0
        while k < len(stmts):
            s = stmts[k]
            if s.kind == 'assign' and isinstance(s.value, Call) and s.value.kind == 'new' and not s.value.args \
                    and isinstance(s.target, Sym) and re.fullmatch(r't\d+', s.target.name):
                name, stores, last = s.target.name, [], None
                for j in range(k + 1, len(stmts)):
                    x = stmts[j]
                    if x.kind == 'store' and isinstance(x.target, Field) and isinstance(x.target.obj, Sym) \
                            and x.target.obj.name == name and not _mentions(x.value, name) and not getattr(x, 'op', None):
                        stores.append(j)
                        last = j
                        continue
                    if any(_mentions(v, name) for a, v in stmt_exprs(x)):
                        break
                if stores:
                    call = s.value
                    for j in stores:
                        x = stmts[j]
                        if not _is_null(x.value):
                            call.named.append((x.target.name or 'f{}'.format(x.target.word), x.value))
                    keep = [x for j, x in enumerate(stmts) if j not in stores and j != k]
                    pos = last - len([j for j in stores if j < last]) - 1
                    keep.insert(pos + 1 if pos + 1 <= len(keep) else len(keep), s)
                    b['stmts'] = stmts = keep
            k += 1


def _compound(s):
    """x = x op v  ->  x op= v"""
    if s.kind in ('store', 'assign') and isinstance(s.value, Bin) and s.value.op in ('+', '-', '*', '/') \
            and s.value.a.render() == s.target.render() and not getattr(s, 'op', None):
        return St(s.kind, target=s.target, value=s.value.b, op=s.value.op)
    return s


def _mentions(e, name):
    hit = []
    walk(e, lambda x: hit.append(1) if isinstance(x, Sym) and x.name == name else None)
    return bool(hit)


def _mentions_any(b, name):
    return any(_mentions(v, name) for s in b['stmts'] for a, v in stmt_exprs(s))


def render_stmt(s):
    s = _compound(s)
    if s.kind == 'assign' and not getattr(s, 'op', None):
        return '{} = {};'.format(s.target.render(), s.value.render())
    if s.kind == 'store' or (s.kind == 'assign' and getattr(s, 'op', None)):
        op = getattr(s, 'op', None)
        if op == '+' and s.value.render() == '1':
            return '{}++;'.format(s.target.render())
        return '{} {}= {};'.format(s.target.render(), op or '', s.value.render())
    if s.kind == 'expr':
        return '{};'.format(s.value.render())
    if s.kind == 'return':
        return 'return{};'.format('' if s.value is None else ' ' + s.value.render())
    if s.kind == 'comment':
        return '// ' + s.text
    if s.kind == 'if':
        return 'if ({}) goto L_{:x};'.format(s.cond.render(), s.target)
    if s.kind == 'goto':
        return 'goto L_{:x};'.format(s.target)
    return '?'


def structure(lifter):
    """Turn forward if-goto diamonds into if/else; leave the rest as labelled gotos."""
    blocks = lifter.blocks
    order = [b['addr'] for b in blocks]
    pos = {a: k for k, a in enumerate(order)}
    refs = {}
    for b in blocks:
        for s in b['stmts']:
            if s.kind in ('if', 'goto'):
                refs[s.target] = refs.get(s.target, 0) + 1

    def region_entries_ok(lo, hi, allowed_from):
        """no jumps into (lo, hi) from outside [allowed_from, hi)"""
        for b in blocks:
            for s in b['stmts']:
                if s.kind in ('if', 'goto') and lo < pos.get(s.target, -1) < hi and not (allowed_from <= pos[b['addr']] < hi):
                    return False
        return True

    def emit_range(lo, hi, depth):
        out = []
        k = lo
        while k < hi:
            b = blocks[k]
            if refs.get(b['addr']) and k != lo or (refs.get(b['addr']) and k == lo and depth == 0 and k != 0):
                out.append((depth - 1 if depth else 0, 'L_{:x}:'.format(b['addr'])))
            stmts = b['stmts']
            body, last = (stmts[:-1], stmts[-1]) if stmts and stmts[-1].kind in ('if', 'goto') else (stmts, None)
            for s in body:
                out.append((depth, render_stmt(s)))
            if last is not None and last.kind == 'if' and last.target in pos and pos[last.target] > k:
                t = pos[last.target]
                # last block of then-region ends with forward goto -> else branch
                then_lo, then_hi = k + 1, t
                tail = blocks[t - 1]['stmts'][-1] if t - 1 >= then_lo and blocks[t - 1]['stmts'] else None
                if region_entries_ok(then_lo - 1, then_hi, then_lo) and t <= hi:
                    if tail is not None and tail.kind == 'goto' and tail.target in pos and pos[tail.target] > t \
                            and pos[tail.target] <= hi and region_entries_ok(t, pos[tail.target], t) \
                            and refs.get(last.target, 0) == 1:
                        m = pos[tail.target]
                        blocks[t - 1]['stmts'] = blocks[t - 1]['stmts'][:-1]
                        refs[tail.target] -= 1
                        refs[last.target] -= 1
                        then_body = emit_range(then_lo, then_hi, depth + 1)
                        else_body = emit_range(t, m, depth + 1)
                        out += _if_block(Un('!', last.cond), then_body, else_body, depth)
                        k = m
                        continue
                    refs[last.target] -= 1
                    then_body = emit_range(then_lo, then_hi, depth + 1)
                    out += _if_block(Un('!', last.cond), then_body, [], depth)
                    k = t
                    continue
            if last is not None:
                if last.kind == 'goto' and pos.get(last.target) == k + 1:
                    refs[last.target] -= 1
                else:
                    out.append((depth, render_stmt(last)))
            k += 1
        return out

    return emit_range(0, len(blocks), 0)


def _if_block(cond, then_body, else_body, depth):
    then_body = [x for x in then_body]
    if not then_body and not else_body:
        return []
    if not then_body:
        cond, then_body, else_body = Un('!', cond), else_body, []
    # if (c) { x = true; } else { x = false; }  ->  x = c;
    if len(then_body) == 1 and len(else_body) == 1:
        m1 = re.fullmatch(r'(\S+) = (true|false);', then_body[0][1])
        m2 = re.fullmatch(r'(\S+) = (true|false);', else_body[0][1])
        if m1 and m2 and m1.group(1) == m2.group(1) and m1.group(2) != m2.group(2):
            c = cond if m1.group(2) == 'true' else Un('!', cond)
            return [(depth, '{} = {};'.format(m1.group(1), _norm_not(c).render()))]
        m1 = re.fullmatch(r'(\w+) = (.+);', then_body[0][1])
        m2 = re.fullmatch(r'(\w+) = (.+);', else_body[0][1])
        if m1 and m2 and m1.group(1) == m2.group(1) and len(m1.group(2)) + len(m2.group(2)) < 100:
            return [(depth, '{} = {} ? {} : {};'.format(m1.group(1), _norm_not(cond).r(3), m1.group(2), m2.group(2)))]
    c = _norm_not(cond)
    out = [(depth, 'if ({}) {{'.format(c.render()))] + then_body
    if else_body and _single_if(else_body, depth + 1):
        first = else_body[0][1]
        out.append((depth, '} else ' + first))
        out += [(d - 1 if d > depth else d, t) for d, t in else_body[1:-1]]
        out = [(d, t) for d, t in out]
        out.append((depth, '}'))
        return out
    if else_body:
        out += [(depth, '} else {')] + else_body
    out.append((depth, '}'))
    return out


def _single_if(lines, d):
    """lines are exactly one if/else-if/else statement at depth d"""
    if not lines or lines[0][0] != d or not lines[0][1].startswith('if (') or lines[-1] != (d, '}'):
        return False
    return all(t.startswith('} else') for dd, t in lines[1:-1] if dd == d)


def _norm_not(c):
    while isinstance(c, Un) and c.op == '!' and isinstance(c.a, Un) and c.a.op == '!':
        c = c.a.a
    return c


RE_GROW = re.compile(r'if \((\w+)\.f2 == \1\.f3\.f2\) \{')


def fold_list_add(lines):
    """inlined _GrowableList.add:
        if (L.f2 == L.f3.f2) { L._grow(..); }  L.f2++;  (L.f3 + (L.f2 << 2)).f3 = V;   ->  L.add(V);"""
    out, k = [], 0
    while k < len(lines):
        d, t = lines[k]
        m = RE_GROW.fullmatch(t)
        if m and k + 4 < len(lines):
            L = m.group(1)
            ok = lines[k + 1][1].startswith(L + '._grow(') and lines[k + 2] == (d, '}') \
                and lines[k + 3] == (d, L + '.f2++;')
            m2 = re.fullmatch(r'\({0}\.f3 \+ \({0}\.f2 << 2\)\)\.f3 = (.+);'.format(re.escape(L)), lines[k + 4][1]) if ok else None
            if m2:
                out.append((d, '{}.add({});'.format(L, m2.group(1))))
                k += 5
                continue
        out.append((d, t))
        k += 1
    return out


def lift(app, entry, labels=None, show_asm=False):
    lf = Lifter(app, entry, labels).run()
    if show_asm:
        for b in lf.blocks:
            print('  ; block {:x}'.format(b['addr']))
            for i in b['ins']:
                print('  ;   {:x}  {}{}'.format(i.addr, i.text, ('   <' + str(i.pseudo) + '>') if i.pseudo else ''))
    simplify(lf)
    lines = fold_list_add(structure(lf))
    params = ', '.join('{}{}'.format(t + ' ' if t else '', n) for n, t in lf.params if n != ':closure')
    head = '{} {}({})'.format(entry['kind'], entry['name'], params)
    out = ['// {} @ 0x{:x} ({} bytes)  [{}]'.format(entry['name'], entry['addr'], entry['size'], entry['library']),
           head + ' {']
    out += ['  ' + '  ' * (d + 0) + text for d, text in lines]
    out.append('}')
    return '\n'.join(out)


def lift_to_files(app, entries, labels, out_dir):
    import collections
    import traceback
    by_lib = collections.defaultdict(list)
    errors, lift_errors = 0, 0
    for e in entries:
        try:
            text = lift(app, e, labels)
            lift_errors += text.count('// lift error')
        except Exception as ex:
            errors += 1
            text = '// {} @ 0x{:x}: LIFT FAILED: {}\n// {}'.format(
                e['name'], e['addr'], ex, traceback.format_exc().strip().splitlines()[-2].strip())
        by_lib[e['library']].append((e['addr'], text))
    os.makedirs(out_dir, exist_ok=True)
    for lib, items in by_lib.items():
        fn = re.sub(r'[^\w.-]+', '_', lib.replace('package:', '')).strip('_') + '.lifted.dart'
        with open(os.path.join(out_dir, fn), 'w') as fp:
            fp.write('// lifted from {} by scripts/lift.py (pseudo-Dart, not compilable)\n\n'.format(lib))
            fp.write('\n\n'.join(t for _, t in sorted(items)) + '\n')
    print('{} functions, {} libraries -> {} ; {} crashed, {} inline lift errors'.format(
        len(entries), len(by_lib), out_dir, errors, lift_errors))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('names', nargs='+')
    ap.add_argument('--app', default=cdre.DEFAULT_APP)
    ap.add_argument('--exact', action='store_true', help='match the full function name')
    ap.add_argument('--asm', action='store_true', help='also print the collapsed instruction stream')
    ap.add_argument('--labels', default=os.path.join(cdre.ROOT, 'recovered', 'labels.json'))
    ap.add_argument('--out-dir', help='write one .dart file per library into this directory')
    args = ap.parse_args()
    labels = json.load(open(args.labels)) if os.path.exists(args.labels) else {}
    app = cdre.App(args.app)
    cdre.recover_json_fields(app)
    def match(e):
        for n in args.names:
            if n.startswith('package:') or n.startswith('dart:'):
                if e['library'].startswith(n):
                    return True
            elif (e['name'] == n) if args.exact else (n in e['name']):
                return True
        return False
    entries = [e for e in app.symbols if match(e)]
    if not entries:
        sys.exit('no function matches')
    if args.out_dir:
        return lift_to_files(app, entries, labels, args.out_dir)
    for e in entries:
        try:
            print(lift(app, e, labels, args.asm))
        except BrokenPipeError:
            return
        print()


if __name__ == '__main__':
    main()
