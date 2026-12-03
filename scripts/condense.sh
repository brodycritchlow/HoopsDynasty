#!/bin/sh
# Strip Dart AOT boilerplate (write barriers, stack/null checks) from `cdre.py disasm` output.
grep -vE 'ldurb w1[67]|and x16, x17, x16, lsr #2|tst x16, x28|write_barrier|null_error|stack_overflow|ldr x16, \[x26, #0x48\]|cmp x15, x16|^\s*$' "$@" \
  | sed -E 's/(; field @ word [0-9]+) .*/\1/'
