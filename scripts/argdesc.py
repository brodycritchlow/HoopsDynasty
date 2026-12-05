#!/usr/bin/env python3
"""Decode an ArgumentsDescriptor pool entry into its named-argument order.

Usage: python3 -I scripts/argdesc.py 0x4ce88 [--app PATH]

Prints `position: name` for each named argument, in stack-push order (position 0 = receiver/first
positional). Use it to label the arguments pushed before a call to a constructor with named params.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cdre  # noqa: E402


def decode(app, off):
    o = app.pool[(off - cdre.POOL_DATA_OFFSET) // 8]['raw_obj']
    vals = []
    for it in o.x['value']:
        if cdre.has_x(it) and it.is_cid('OneByteString', 'TwoByteString'):
            vals.append(cdre.str_of(it))
        elif cdre.has_x(it):
            vals.append(it.x.get('value'))
        else:
            vals.append(it)
    # Dart 2.4 layout: [type_args_len, count, positional_count, (name, position)*, null]
    count, positional = vals[1] >> 1 if isinstance(vals[1], int) and vals[1] > 1000 else vals[1], vals[2]
    named = vals[3:-1]
    return vals[:3], sorted(((named[k + 1], named[k]) for k in range(0, len(named), 2)), key=lambda p: p[0])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('offset')
    ap.add_argument('--app', default=cdre.DEFAULT_APP)
    a = ap.parse_args()
    head, pairs = decode(cdre.App(a.app), int(a.offset, 16))
    print('header', head)
    for pos, name in pairs:
        print('{}: {}'.format(pos, name))


if __name__ == '__main__':
    main()
