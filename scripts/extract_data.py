#!/usr/bin/env python3
"""Extract the constant data tables (static initializers of files/*.dart and friends) into JSON.

Usage:
  python3 -I scripts/extract_data.py [--out DIR]

Lifts each `init:<name>` static initializer listed in TABLES with scripts/lift.py, parses the
returned Dart literal and writes DIR/<name>.json. Fails loudly if a literal still contains
unresolved slots ('?') so incomplete tables never reach the app.
"""
import argparse
import ast
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cdre  # noqa: E402
import lift  # noqa: E402

TABLES = [
    'schoolsList', 'highSchoolList', 'states',
    'firstNames1', 'firstNames2', 'firstNames3', 'firstNames4',
    'lightFirstNames', 'mediumFirstNames', 'darkFirstNames',
    'lastNames1', 'lastNames2', 'lastNames3',
    'lightLastNames', 'mediumLastNames', 'darkLastNames',
    'inConferenceArchRivals', 'outConferenceRivals',
    'stateLocations', 'nbaDraftOrder',
    'positionMap', 'gradeMap', 'awardAbbreviations',
    'offensiveSchemes', 'defensiveSchemes',
    'offensiveSchemesDescriptions', 'defensiveSchemesDescriptions',
    'positionArchetypes', 'upgradeDistribution',
]


def dart_literal_to_py(src):
    """Dart const literal (lists/maps/strings/numbers/bools/null) -> Python object."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c in '\'"':
            j = i + 1
            while src[j] != c:
                j += 2 if src[j] == '\\' else 1
            body = src[i + 1:j].replace('\\$', '$')
            out.append(repr(ast.literal_eval(c + body + c)))
            i = j + 1
            continue
        m = re.match(r'[A-Za-z_]\w*', src[i:])
        if m:
            w = m.group(0)
            out.append({'null': 'None', 'true': 'True', 'false': 'False'}.get(w, w))
            i += len(w)
            continue
        out.append(c)
        i += 1
    return ast.literal_eval(''.join(out))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--out', default=os.path.join(cdre.ROOT, 'app', 'assets', 'data'))
    ap.add_argument('--app', default=cdre.DEFAULT_APP)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    app = cdre.App(args.app)
    cdre.recover_json_fields(app)
    by_name = {e['name']: e for e in app.symbols if e['library'].startswith('package:campus_dynasty/')}
    bad = []
    for t in TABLES:
        e = by_name.get('init:' + t)
        if e is None:
            bad.append((t, 'not found'))
            continue
        text = lift.lift(app, e, {}, False)
        m = re.search(r'return (.*);\n}', text, re.S)
        if not m:
            bad.append((t, 'no return literal'))
            continue
        lit = m.group(1)
        try:
            val = dart_literal_to_py(lit)
        except Exception as ex:  # noqa: BLE001
            bad.append((t, 'parse: {} :: {}'.format(ex, lit[:200])))
            continue
        with open(os.path.join(args.out, t + '.json'), 'w') as fp:
            json.dump(val, fp, ensure_ascii=False, separators=(',', ':'))
        print('{:32s} {:6d} entries'.format(t, len(val)))
    for t, why in bad:
        print('FAILED {}: {}'.format(t, why), file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
