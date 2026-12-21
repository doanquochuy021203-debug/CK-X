#!/usr/bin/env bash
set -u
ctx=cka-c1
[ "$(kubectl --context "$ctx" -n apps get gadgets.ops.ckx.io g1 -o jsonpath='{.spec.size}' 2>/dev/null)" = 2 ]
