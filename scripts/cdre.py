#!/usr/bin/env python3
"""Campus Dynasty RE toolkit: inspect a Flutter iOS App.framework built with Dart 2.4 (AOT).

Usage:
  python3 -I scripts/cdre.py dump    [--app PATH] [--out DIR] [--prefix PKG]
  python3 -I scripts/cdre.py pool    [--app PATH] [--out DIR]
  python3 -I scripts/cdre.py disasm  [--app PATH] NAME_SUBSTRING...

dump    writes DIR/app_dump.txt (classes/fields/functions of PKG) and DIR/symbols.json (all functions + stubs)
pool    writes DIR/pool.txt: every global object pool entry as `[pp+0xOFF] description`
disasm  prints arm64 disassembly of matching functions, annotated with pool entries, call targets
        and field offsets. Needs `objdump` (Xcode command line tools).
"""
import argparse
import bisect
import collections
import json
import os
import re
import subprocess
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
sys.path.insert(0, os.path.join(ROOT, 'darter24'))
from darter.constants import kStubCodeList, kClassId  # noqa: E402
from darter.file import parse_macho_snapshot  # noqa: E402

DEFAULT_APP = os.path.join(ROOT, 'target', 'Payload', 'Runner.app', 'Frameworks', 'App.framework', 'App')

# Dart 2.4 runtime/vm/raw_object.h RawFunction::Kind
FUNCTION_KINDS = [
    'regular', 'closure', 'implicit_closure', 'signature', 'getter', 'setter',
    'constructor', 'implicit_getter', 'implicit_setter', 'implicit_static_getter',
    'static_field_initializer', 'method_extractor', 'nsm_dispatcher',
    'invoke_field_dispatcher', 'irregexp', 'dyn_invocation_forwarder', 'ffi_trampoline',
]
FUNC_STATIC_BIT = 16          # object.h Function::KindTagBits (kind 0..4, recognized 5..13, modifier 14..15)
FIELD_CONST, FIELD_STATIC, FIELD_FINAL = 0, 1, 2   # object.h Field kind bits
POOL_DATA_OFFSET = 0x10       # x27-relative offset of global pool entry 0 (verified against code)
# Instance calls enter after the 7-instruction receiver class check (verified in code)
UNCHECKED_ENTRY_OFFSET = 0x1c
POOL_ENTRY_TYPES = {0: 'object', 1: 'immediate', 2: 'native_function', 3: 'native_function_wrapper', 4: 'native_entry_data'}


def has_x(o):
    return hasattr(o, 'x')


def str_of(ref):
    v = ref.x.get('value') if has_x(ref) else None
    return v if isinstance(v, str) else str(ref)


def owner_class(ref):
    o = ref.x['owner']
    while has_x(o) and o.is_cid('PatchClass'):
        o = o.x['patched_class']
    return o


def type_name(t):
    text = str(t)
    if 'dynamic type' in text:
        return 'dynamic'
    if 'void type' in text:
        return 'void'
    m = re.search(r"Class\((?:'[^']*', )?'([^']*)'\)", text)
    return m.group(1) if m else text.split('->')[0]


def func_kind(f):
    k = f.x['kind_tag'] & 0x1f
    return FUNCTION_KINDS[k] if k < len(FUNCTION_KINDS) else '?{}'.format(k)


def func_name(f, depth=0):
    name = str_of(f.x['name'])
    if func_kind(f) in ('closure', 'implicit_closure') and depth < 8:
        data = f.x.get('data')
        parent = data.x.get('parent_function') if has_x(data) and data.is_own() else None
        if has_x(parent) and parent.is_cid('Function'):
            return '{}.<closure:{}>'.format(func_name(parent, depth + 1), name)
    cls = owner_class(f)
    cname = str_of(cls.x['name']) if has_x(cls) and cls.is_cid('Class') else '?'
    return name if cname == '::' else '{}.{}'.format(cname, name)


def library_url(cls):
    lib = cls.x.get('library') if has_x(cls) else None
    return str_of(lib.x['url']) if has_x(lib) and lib.is_cid('Library') else '?'


class App:
    def __init__(self, path):
        self.path = path
        self.s = s = parse_macho_snapshot(path, print_level=0)
        self.classes_by_cid = {c.x['cid']: c for c in s.getrefs('Class') if 'cid' in c.x}

        self.funcs_by_class = collections.defaultdict(list)
        for f in s.getrefs('Function'):
            self.funcs_by_class[owner_class(f).ref].append(f)
        self.fields_by_class = collections.defaultdict(list)
        for fl in s.getrefs('Field'):
            self.fields_by_class[owner_class(fl).ref].append(fl)

        # Stubs come from the VM snapshot root; their refs are shared with the isolate snapshot.
        self.stub_names = {}
        for name, ref in zip(kStubCodeList, s.base.refs['root'].x.get('_stubs', [])):
            self.stub_names[ref.ref] = 'stub:' + name

        self.code_names = {}
        for f in s.getrefs('Function'):
            code = f.x.get('code')
            if has_x(code) and code.is_cid('Code'):
                self.code_names.setdefault(code.ref, func_name(f))
        for c in s.getrefs('Class'):
            stub = c.x.get('allocation_stub')
            if has_x(stub) and stub.is_cid('Code'):
                self.code_names.setdefault(stub.ref, 'alloc:' + str_of(c.x['name']))
        for field, ref in s.refs['root'].x.items():
            if has_x(ref) and ref.is_cid('Code'):
                self.code_names[ref.ref] = 'stub:' + field
        self.code_names.update(self.stub_names)

        self.symbols = []
        seen = set()
        for code in s.getrefs('Code'):
            ins = code.x.get('instructions')
            if not isinstance(ins, dict) or 'data_addr' not in ins or ins['data_addr'] in seen:
                continue
            seen.add(ins['data_addr'])
            owner = code.x.get('owner')
            entry = {'addr': ins['data_addr'], 'size': len(ins['data']),
                     'name': self.code_names.get(code.ref, 'code_{:x}'.format(ins['data_addr'])),
                     'library': '?', 'kind': 'code', 'static': False}
            if has_x(owner) and owner.is_cid('Function'):
                cls = owner_class(owner)
                entry.update(library=library_url(cls), kind=func_kind(owner),
                             static=bool(owner.x['kind_tag'] >> FUNC_STATIC_BIT & 1))
            self.symbols.append(entry)
        self.symbols.sort(key=lambda e: e['addr'])
        self.sym_by_addr = {e['addr']: e for e in self.symbols}
        self.sym_addrs = [e['addr'] for e in self.symbols]

        self.func_by_addr = {}
        for f in s.getrefs('Function'):
            code = f.x.get('code')
            if has_x(code) and code.is_own() and isinstance(code.x.get('instructions'), dict):
                self.func_by_addr.setdefault(code.x['instructions']['data_addr'], f)

        self.pool = s.refs['root'].x['global_object_pool'].x['entries']
        self.json_fields = None
        self.framework_fields = {}
        ff = os.path.join(ROOT, 'out', 'framework_fields.json')
        if os.path.exists(ff):
            with open(ff) as fp:
                self.framework_fields = {k: {int(w): tuple(v) for w, v in d.items()} for k, d in json.load(fp).items()}
        self.field_candidates = {}

    # ---- descriptions ----

    def describe(self, o):
        if not has_x(o):
            return repr(o)
        if o.ref in self.stub_names:
            return self.stub_names[o.ref]
        cid = o.cluster.get('cid')
        if cid == 'BaseObject':
            return '{} {}'.format(o.x.get('type'), o.x.get('value'))
        if o.is_cid('OneByteString', 'TwoByteString'):
            return repr(o.x.get('value'))
        if o.is_cid('Mint'):
            return 'int {}'.format(o.x['value'])
        if o.is_cid('Double'):
            return 'double {!r}'.format(o.x['value'])
        if o.is_cid('Function'):
            code = o.x.get('code')
            ins = code.x.get('instructions') if has_x(code) and code.is_cid('Code') else None
            at = ' @ 0x{:x}'.format(ins['data_addr']) if isinstance(ins, dict) and 'data_addr' in ins else ''
            return 'Function {}{}'.format(func_name(o), at)
        if o.is_cid('Code'):
            return 'Code {}'.format(self.code_names.get(o.ref, '?'))
        if o.is_cid('Field'):
            cls = owner_class(o)
            return 'Field {}.{}'.format(str_of(cls.x['name']) if has_x(cls) else '?', str_of(o.x['name']))
        if o.is_cid('Class'):
            return 'Class {}'.format(str_of(o.x['name']))
        if o.is_cid('Type'):
            return 'Type {}'.format(type_name(o))
        if o.is_cid('UnlinkedCall', 'ICData', 'MegamorphicCache'):
            return 'call {!r}'.format(str_of(o.x.get('target_name')))
        if o.is_cid('SubtypeTestCache'):
            return 'SubtypeTestCache'
        if o.is_cid('Closure'):
            fn = o.x.get('function')
            return 'Closure {}'.format(func_name(fn) if has_x(fn) and fn.is_cid('Function') else '?')
        if o.is_cid('Array', 'ImmutableArray'):
            v = o.x.get('value')
            if isinstance(v, list) and len(v) <= 8:
                return '{}[{}]'.format(kClassId[cid] if isinstance(cid, int) and cid < len(kClassId) else 'Array',
                                       ', '.join(self.describe(e) for e in v))
        if isinstance(cid, int) and cid >= len(kClassId) and cid in self.classes_by_cid:
            return 'Instance of {}'.format(str_of(self.classes_by_cid[cid].x['name']))
        return str(o).split('->')[0]

    def class_field_names(self):
        """{class name: {word: field name}} from real Field objects plus toJson recovery."""
        if getattr(self, '_class_fields', None) is not None:
            return self._class_fields
        out = collections.defaultdict(dict)
        self.field_types = {}
        for cref, fields in self.fields_by_class.items():
            cls = self.s.refs[cref]
            if not (has_x(cls) and cls.is_cid('Class')):
                continue
            cname = str_of(cls.x['name'])
            for fl in fields:
                v = fl.x.get('value')
                if fl.x['kind_bits'] >> FIELD_STATIC & 1 or not (has_x(v) and isinstance(v.x.get('value'), int)):
                    continue
                out[cname][v.x['value']] = str_of(fl.x['name'])
                t = type_name(fl.x['type'])
                if t not in ('dynamic',) and not t.startswith('<'):
                    self.field_types[(cname, str_of(fl.x['name']))] = t
        for cref, fields in (self.json_fields or {}).items():
            cname = str_of(self.s.refs[cref].x['name'])
            for word, key in fields.items():
                out[cname].setdefault(word, key)
        self._class_fields = dict(out)
        return self._class_fields

    def symbolize(self, addr):
        i = bisect.bisect_right(self.sym_addrs, addr) - 1
        if i < 0:
            return None
        e = self.symbols[i]
        if addr == e['addr']:
            return e['name']
        if addr - e['addr'] == UNCHECKED_ENTRY_OFFSET:
            return e['name']
        if addr < e['addr'] + e['size']:
            return '{}+0x{:x}'.format(e['name'], addr - e['addr'])
        return None

    def describe_pool(self, i):
        e = self.pool[i]
        t = int(e['type'])
        if t == 0 or t == 4:
            return self.describe(e['raw_obj'])
        if t == 1:
            return 'imm 0x{:x}'.format(e['raw_value'])
        return POOL_ENTRY_TYPES.get(t, '?')


# ---- commands ----

def cmd_dump(app, out, prefix):
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, 'symbols.json'), 'w') as fp:
        json.dump(app.symbols, fp, indent=0)

    json_fields = recover_json_fields(app, prefix)
    classes = [c for c in app.s.getrefs('Class') if library_url(c).startswith(prefix)]
    classes.sort(key=lambda c: (library_url(c), str_of(c.x['name'])))
    lines, cur_lib = [], None
    for c in classes:
        lib = library_url(c)
        if lib != cur_lib:
            lines += ['', '=' * 100, '// ' + lib, '=' * 100]
            cur_lib = lib
        cname = str_of(c.x['name'])
        sup = type_name(c.x['super_type']) if has_x(c.x['super_type']) else None
        if cname == '::':
            header = 'top-level {'
        else:
            header = 'class {}{} {{  // instance size {} words'.format(
                cname, ' extends {}'.format(sup) if sup and sup != 'null' else '', c.x['instance_size_in_words'])
        lines += ['', header]
        for fl in sorted(app.fields_by_class[c.ref], key=lambda x: str_of(x.x['name'])):
            kb = fl.x['kind_bits']
            mods = [m for b, m in ((FIELD_STATIC, 'static'), (FIELD_CONST, 'const'), (FIELD_FINAL, 'final')) if kb >> b & 1]
            v = fl.x.get('value')
            extra = ''
            if not kb >> FIELD_STATIC & 1 and has_x(v) and isinstance(v.x.get('value'), int):
                extra = '  // offset {} words -> [obj, #0x{:x}]'.format(v.x['value'], v.x['value'] * 8 - 1)
            lines.append('    {}{} {};{}'.format(' '.join(mods) + ' ' if mods else '',
                                                 type_name(fl.x['type']), str_of(fl.x['name']), extra))
        named = {(fl.x['value'].x.get('value') if has_x(fl.x.get('value')) else None) for fl in app.fields_by_class[c.ref]}
        for word, key in sorted(json_fields.get(c.ref, {}).items()):
            if word not in named:
                lines.append('    var {};  // from toJson: word {} -> [obj, #0x{:x}]'.format(key, word, word * 8 - 1))
        for f in sorted(app.funcs_by_class[c.ref], key=func_name):
            static = 'static ' if f.x['kind_tag'] >> FUNC_STATIC_BIT & 1 else ''
            code = f.x.get('code')
            if has_x(code) and code.is_own():
                ins = code.x['instructions']
                loc = '0x{:x} ({} bytes)'.format(ins['data_addr'], len(ins['data']))
            else:
                loc = 'no own code'
            shown = func_name(f) if cname == '::' else func_name(f).split('.', 1)[-1]
            lines.append('    {}{} {}  // {} @ {}'.format(static, type_name(f.x['result_type']), shown, func_kind(f), loc))
        lines.append('}')
    with open(os.path.join(out, 'app_dump.txt'), 'w') as fp:
        fp.write('\n'.join(lines).lstrip() + '\n')

    n_app = sum(1 for e in app.symbols if e['library'].startswith(prefix))
    print('classes in {}: {}'.format(prefix, len(classes)))
    print('code objects: {} total, {} in app'.format(len(app.symbols), n_app))
    print('wrote {} and {}'.format(os.path.join(out, 'app_dump.txt'), os.path.join(out, 'symbols.json')))


def cmd_pool(app, out):
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, 'pool.txt')
    with open(path, 'w') as fp:
        for i in range(len(app.pool)):
            fp.write('[pp+0x{:x}] {}\n'.format(POOL_DATA_OFFSET + 8 * i, app.describe_pool(i)))
    print('wrote {} ({} entries)'.format(path, len(app.pool)))


RE_POOL_HI = re.compile(r'add\s+(x\d+), x27, #(0x[0-9a-f]+), lsl #12')
RE_MEM = re.compile(r'\[(x\d+|sp)(?:, #(-?0x[0-9a-f]+))?\]')
RE_POOL_ADD = re.compile(r'add\s+(x\d+), (x\d+), #(0x[0-9a-f]+)$')
RE_BRANCH = re.compile(r'\b(bl|b)\s+0x([0-9a-f]+)')


def annotate(app, line, state):
    m = RE_POOL_HI.search(line)
    if m:
        state[m.group(1)] = int(m.group(2), 16) << 12
        return ''
    m = RE_POOL_ADD.match(line)
    if m and m.group(2) in state:
        state[m.group(1)] = state.pop(m.group(2)) + int(m.group(3), 16)
        return ''
    m = RE_MEM.search(line)
    if m:
        reg, off = m.group(1), int(m.group(2) or '0', 16)
        base = 0x27 if reg == 'x27' else None
        if reg == 'x27' or reg in state:
            off += state.pop(reg, 0)
            if (off - POOL_DATA_OFFSET) % 8 == 0 and 0 <= (off - POOL_DATA_OFFSET) // 8 < len(app.pool):
                return 'pp+0x{:x}: {}'.format(off, app.describe_pool((off - POOL_DATA_OFFSET) // 8))
        if base is None and reg not in ('x15', 'x29', 'sp', 'x26') and off > 0 and (off + 1) % 8 == 0:
            return 'field @ word {}'.format((off + 1) // 8)
    m = RE_BRANCH.search(line)
    if m:
        sym = app.symbolize(int(m.group(2), 16))
        if sym:
            return sym
    return ''


def disasm_lines(app, entry):
    """Yield (address, instruction, annotation) for one symbol."""
    out = subprocess.run(['objdump', '-d', '--no-show-raw-insn', '--no-leading-headers',
                          '--start-address=0x{:x}'.format(entry['addr']),
                          '--stop-address=0x{:x}'.format(entry['addr'] + entry['size']), app.path],
                         capture_output=True, text=True, check=True).stdout
    state = {}
    for line in out.splitlines():
        m = re.match(r'\s*([0-9a-f]+):\s+(.*)', line)
        if not m:
            continue
        ins = re.sub(r'\s*<_kDart\w+\+0x[0-9a-f]+>', '', m.group(2).replace('\t', ' ').strip())
        yield m.group(1), ins, annotate(app, ins, state)


RE_KEY_NOTE = re.compile(r"^pp\+0x[0-9a-f]+: '(.*)'$")
RE_FIELD_NOTE = re.compile(r'^field @ word (\d+)')


def recover_json_fields(app, prefix='package:campus_dynasty/'):
    """Name stripped instance fields from toJson(): each `'key'` pool load is followed by
    a load of that key's field from `this`. Returns {class_ref: {word: key}}."""
    if app.json_fields is not None:
        return app.json_fields
    app.json_fields = {}
    for c in app.s.getrefs('Class'):
        if not library_url(c).startswith(prefix):
            continue
        for f in app.funcs_by_class[c.ref]:
            code = f.x.get('code')
            if str_of(f.x['name']) != 'toJson' or not (has_x(code) and code.is_own()):
                continue
            entry = app.sym_by_addr.get(code.x['instructions']['data_addr'])
            fields, key = {}, None
            for _, ins, note in disasm_lines(app, entry):
                m = RE_KEY_NOTE.match(note)
                if m:
                    key = m.group(1)
                    continue
                m = RE_FIELD_NOTE.match(note)
                if m and key is not None and ins.startswith('ldur'):
                    fields.setdefault(int(m.group(1)), key)
                    key = None
            if fields:
                app.json_fields[c.ref] = fields
    app.field_candidates = collections.defaultdict(list)
    for cref, fields in app.json_fields.items():
        cname = str_of(app.s.refs[cref].x['name'])
        for word, key in fields.items():
            app.field_candidates[word].append('{}.{}'.format(cname, key))
    return app.json_fields


def cmd_disasm(app, names):
    try:
        _cmd_disasm(app, names)
    except BrokenPipeError:
        sys.stdout = None


def _cmd_disasm(app, names):
    matches = [e for e in app.symbols if any(n in e['name'] for n in names)]
    if not matches:
        sys.exit('no function matches {}'.format(names))
    recover_json_fields(app)
    for e in matches:
        print('\n;; {}  [{}]  {} @ 0x{:x} ({} bytes)'.format(e['name'], e['library'], e['kind'], e['addr'], e['size']))
        for addr, ins, note in disasm_lines(app, e):
            m = RE_FIELD_NOTE.match(note)
            if m and app.field_candidates.get(int(m.group(1))):
                cands = app.field_candidates[int(m.group(1))]
                note += ' ' + ' | '.join(cands[:4]) + (' | ...' if len(cands) > 4 else '')
            print('  {}  {:<44}{}'.format(addr, ins, ('; ' + note) if note else ''))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--app', default=DEFAULT_APP)
    sub = ap.add_subparsers(dest='cmd', required=True)
    d = sub.add_parser('dump')
    d.add_argument('--out', default=os.path.join(ROOT, 'out'))
    d.add_argument('--prefix', default='package:campus_dynasty/')
    p = sub.add_parser('pool')
    p.add_argument('--out', default=os.path.join(ROOT, 'out'))
    x = sub.add_parser('disasm')
    x.add_argument('names', nargs='+')
    args = ap.parse_args()

    app = App(args.app)
    if args.cmd == 'dump':
        cmd_dump(app, args.out, args.prefix)
    elif args.cmd == 'pool':
        cmd_pool(app, args.out)
    else:
        cmd_disasm(app, args.names)


if __name__ == '__main__':
    main()
