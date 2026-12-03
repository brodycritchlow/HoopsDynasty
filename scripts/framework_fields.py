#!/usr/bin/env python3
"""Recover instance-field names for package classes from their Dart source.

The Dart VM lays out instance fields in declaration order after the superclass's fields
(a new type-arguments slot first, if the class introduces one). For every snapshot class
whose library we have source for, we take the declared instance fields of that class (or of
the mixin, for a mixin application `A&M`) and assign them words starting at the superclass's
next_field_offset. A class is accepted only if the count lands exactly on the snapshot's own
next_field_offset_in_words, so a wrong parse is rejected rather than mislabelled.

Usage: python3 -I scripts/framework_fields.py [--src package:flutter/=tools/flutter/packages/flutter/lib/]...
Writes out/framework_fields.json: {class name: {word: [field, type]}}.
"""
import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cdre  # noqa: E402

DEFAULT_SRC = ['package:flutter/=' + os.path.join(cdre.ROOT, 'tools', 'flutter', 'packages', 'flutter', 'lib') + '/']


# ---------------------------------------------------------------------------------------------
# minimal Dart source scanning
# ---------------------------------------------------------------------------------------------
def strip_comments_and_strings(src):
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if src.startswith('//', i):
            j = src.find('\n', i)
            i = n if j < 0 else j
            continue
        if src.startswith('/*', i):
            depth, i = 1, i + 2
            while i < n and depth:
                if src.startswith('/*', i):
                    depth, i = depth + 1, i + 2
                elif src.startswith('*/', i):
                    depth, i = depth - 1, i + 2
                else:
                    i += 1
            continue
        if c in ('"', "'") or (c == 'r' and i + 1 < n and src[i + 1] in ('"', "'")):
            raw = c == 'r'
            if raw:
                i += 1
                c = src[i]
            triple = src.startswith(c * 3, i)
            q = c * 3 if triple else c
            i += len(q)
            while i < n and not src.startswith(q, i):
                if src[i] == '\\' and not raw:
                    i += 2
                    continue
                if src.startswith('${', i) and not raw:
                    depth, i = 1, i + 2
                    while i < n and depth:
                        depth += {'{': 1, '}': -1}.get(src[i], 0)
                        i += 1
                    continue
                i += 1
            i += len(q)
            out.append('""')
            continue
        out.append(c)
        i += 1
    return ''.join(out)


RE_DECL = re.compile(r'\b(?:abstract\s+)?(class|mixin)\s+(\w+)(\s*<[^{]*?>)?([^{;]*)\{')


def split_top(s, sep):
    out, depth, cur = [], 0, ''
    for ch in s:
        if ch in '<([{':
            depth += 1
        elif ch in '>)]}':
            depth -= 1
        if ch == sep and depth == 0:
            out.append(cur)
            cur = ''
        else:
            cur += ch
    out.append(cur)
    return out


def class_members(body):
    """split a class body into top-level member texts"""
    members, depth, cur = [], 0, ''
    for ch in body:
        cur += ch
        if ch in '({[':
            depth += 1
        elif ch in ')]':
            depth -= 1
        elif ch == '}':
            depth -= 1
            if depth == 0:
                members.append(cur.strip())
                cur = ''
        elif ch == ';' and depth == 0:
            members.append(cur.strip())
            cur = ''
    return members


RE_ANNOT = re.compile(r'^(@\w+(\.\w+)*(\([^)]*\))?\s*)+')


def instance_fields(member):
    m = member.strip()
    if not m.endswith(';'):
        return []
    m = RE_ANNOT.sub('', m[:-1]).strip()
    head = split_top(m, '=')[0]
    words = head.split()
    if not words or words[0] in ('static', 'external', 'factory', 'typedef', 'import', 'export', 'part') \
            or '(' in head or re.search(r'\b(get|set|operator)\b', head) or '=>' in m:
        return []
    out = []
    for k, part in enumerate(split_top(m, ',')):
        decl = split_top(part, '=')[0].strip()
        toks = re.findall(r'[\w$]+|<[^;]*?>|\S', decl)
        idents = [t for t in re.findall(r'[A-Za-z_$][\w$]*', decl)]
        if not idents:
            continue
        name = idents[-1]
        typ = None
        if k == 0:
            rest = [t for t in idents[:-1] if t not in ('final', 'const', 'var', 'covariant', 'late')]
            typ = rest[0] if rest else None
            first_type = typ
        else:
            typ = first_type if 'first_type' in dir() else None
        if name in ('final', 'var', 'const'):
            continue
        out.append((name, typ))
    if words[0] == 'const':
        return []
    return out


def parse_file(path):
    src = strip_comments_and_strings(open(path, encoding='utf-8').read())
    classes = {}
    for m in RE_DECL.finditer(src):
        kind, name = m.group(1), m.group(2)
        start = m.end()
        depth, i = 1, start
        while i < len(src) and depth:
            depth += {'{': 1, '}': -1}.get(src[i], 0)
            i += 1
        body = src[start:i - 1]
        clause = m.group(4) or ''
        ext = re.search(r'\bextends\s+(\w+)', clause)
        mix = re.search(r'\bwith\s+(.+?)(?:\bimplements\b|$)', clause)
        on = re.search(r'\bon\s+(.+?)(?:\bimplements\b|$)', clause)
        fields = []
        for mem in class_members(body):
            fields += instance_fields(mem)
        classes[name] = {
            'kind': kind,
            'extends': ext.group(1) if ext else None,
            'with': [re.sub(r'<.*', '', x).strip() for x in split_top(mix.group(1), ',')] if mix else [],
            'fields': fields,
        }
    return classes


# ---------------------------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--app', default=cdre.DEFAULT_APP)
    ap.add_argument('--src', action='append', help='URI_PREFIX=DIR (package URI prefix to source dir)')
    ap.add_argument('--out', default=os.path.join(cdre.ROOT, 'out', 'framework_fields.json'))
    args = ap.parse_args()
    mapping = [x.split('=', 1) for x in (args.src or DEFAULT_SRC)]

    app = cdre.App(args.app)
    parsed = {}

    def source_for(lib):
        for prefix, d in mapping:
            if lib.startswith(prefix):
                path = os.path.join(d, lib[len(prefix):])
                if path not in parsed:
                    parsed[path] = parse_file(path) if os.path.exists(path) else {}
                return parsed[path]
        return None

    by_ref = {c.ref: c for c in app.s.getrefs('Class')}
    result, stats = {}, {'accepted': 0, 'rejected': 0, 'nosource': 0}
    rejected = []
    for c in app.s.getrefs('Class'):
        lib = cdre.library_url(c)
        src = source_for(lib)
        if src is None:
            continue
        raw = cdre.str_of(c.x['name'])
        name = cdre.clean_name if hasattr(cdre, 'clean_name') else None
        cname = re.sub(r'@\d+', '', raw)
        st = c.x['super_type']
        sup = st.x.get('_class') if cdre.has_x(st) else None
        if not (cdre.has_x(sup) and sup.is_cid('Class')):
            continue
        parts = cname.split('&')
        decl = src.get(parts[-1])
        if decl is None:
            # mixin declared in another file of the same package: search everything parsed so far lazily
            decl = next((d[parts[-1]] for d in parsed.values() if parts[-1] in d), None)
        if decl is None:
            stats['nosource'] += 1
            continue
        own = decl['fields']
        start = sup.x['next_field_offset_in_words']
        ta = c.x['type_arguments_field_offset_in_words']
        if ta == start and sup.x['type_arguments_field_offset_in_words'] != ta:
            start += 1
        if start + len(own) != c.x['next_field_offset_in_words']:
            stats['rejected'] += 1
            rejected.append((cname, lib, start, len(own), c.x['next_field_offset_in_words']))
            continue
        stats['accepted'] += 1
        layout = {}
        # inherit the superclass's accepted names
        sname = re.sub(r'@\d+', '', cdre.str_of(sup.x['name']))
        for w, v in result.get(sname, {}).items():
            layout[w] = v
        for k, (fname, ftype) in enumerate(own):
            layout[start + k] = [fname, ftype]
        result[cname] = layout
    # second pass: propagate inherited names down chains processed out of order
    for _ in range(6):
        for c in app.s.getrefs('Class'):
            cname = re.sub(r'@\d+', '', cdre.str_of(c.x['name']))
            st = c.x['super_type']
            sup = st.x.get('_class') if cdre.has_x(st) else None
            if not cdre.has_x(sup) or cname not in result:
                continue
            sname = re.sub(r'@\d+', '', cdre.str_of(sup.x['name']))
            for w, v in result.get(sname, {}).items():
                result[cname].setdefault(w, v)
    # also give subclasses without source (app classes) their framework superclass fields
    for c in app.s.getrefs('Class'):
        cname = re.sub(r'@\d+', '', cdre.str_of(c.x['name']))
        if cname in result:
            continue
        chain, cur = [], c
        while cdre.has_x(cur) and cur.is_cid('Class'):
            n = re.sub(r'@\d+', '', cdre.str_of(cur.x['name']))
            if n in result:
                result[cname] = dict(result[n])
                break
            st = cur.x['super_type']
            cur = st.x.get('_class') if cdre.has_x(st) else None
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    json.dump({k: {str(w): v for w, v in sorted(d.items())} for k, d in result.items()}, open(args.out, 'w'), indent=0)
    print('classes accepted {accepted}, rejected {rejected}, no source {nosource}'.format(**stats))
    print('wrote {} ({} classes incl. inherited)'.format(args.out, len(result)))
    for r in rejected[:15]:
        print('  rejected {} [{}]: start {} + {} own != {}'.format(*r))


if __name__ == '__main__':
    main()
