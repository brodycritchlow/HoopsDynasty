#!/bin/sh
# Show a lifted function next to the immediates its asm really uses, to catch Smi-tag mistakes.
# usage: scripts/port.sh NAME   (exact function name)
cd "$(dirname "$0")/.."
python3 -I scripts/lift.py --exact "$1" 2>/dev/null \
  | grep -v "runtime call THR\|write_barrier\|isSmi\|_grow" | grep -vE "^\s*(if \(.* == null\) \{)$" | cut -c1-900
echo "---- asm immediates (tagged Smi = value*2 when stored/compared as an object):"
python3 -I scripts/cdre.py disasm "$1" 2>/dev/null | sh scripts/condense.sh \
  | grep -oE "(mov|orr|movn) x[0-9]+, (xzr, )?#-?0x[0-9a-f]+|(add|sub|cmp|mul) x[0-9]+, (x[0-9]+, )?#0x[0-9a-f]+ *$|double [-0-9.e]+|fmov d[0-9]+, #[-0-9.]+" \
  | grep -vE "x(15|26|27|29),|#0x104|#0x0$|xzr, #0x0" | sort | uniq -c | sort -rn | awk '{$1=$1};1' | tr '\n' ';'
echo
