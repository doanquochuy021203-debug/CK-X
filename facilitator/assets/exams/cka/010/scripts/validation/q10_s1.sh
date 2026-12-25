#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
current=$(ckx-node cka-c2-control-plane < /tmp/exam-assets/scripts/cert-inventory.sh)
awk 'NR==FNR {original[$1]=$2; count++; next}
  {if (!($1 in original) || $2==original[$1] || $2!~/^serial=[0-9A-F]+$/) exit 1; delete original[$1]}
  END {if (count<10 || length(original)>0) exit 1}' /tmp/exam/.initial-certs - <<<"$current"
