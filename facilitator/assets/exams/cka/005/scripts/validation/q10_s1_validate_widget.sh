#!/usr/bin/env bash
set -u
kubectl --context cka-c1 get crd widgets.demo.ckx.io >/dev/null 2>&1 || exit 1
size=$(kubectl --context cka-c1 -n crd-lab get widget w1 -o jsonpath='{.spec.size}' 2>/dev/null) || exit 1
[ "$size" = "3" ]
