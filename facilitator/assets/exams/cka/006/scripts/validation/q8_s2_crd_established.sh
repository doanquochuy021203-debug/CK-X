#!/usr/bin/env bash
set -u
ctx=cka-c1
crd=gadgets.ops.ckx.io
[ "$(kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.metadata.labels.app\.kubernetes\.io/part-of}' 2>/dev/null)" = widget-operator ] || exit 1
[ "$(kubectl --context "$ctx" get crd "$crd" -o jsonpath='{.spec.group}/{.spec.names.kind}/{.spec.scope}' 2>/dev/null)" = ops.ckx.io/Gadget/Namespaced ] || exit 1
kubectl --context "$ctx" wait --for=condition=Established crd/"$crd" --timeout=30s >/dev/null 2>&1
