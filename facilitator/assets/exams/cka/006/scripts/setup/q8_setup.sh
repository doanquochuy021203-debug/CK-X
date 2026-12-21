#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=operators
dir=/home/candidate/exam/8
mkdir -p "$dir" || exit 1
cp /tmp/exam-assets/scripts/q8/widget-operator-0.1.0.tgz /tmp/exam-assets/scripts/q8/widget-operator-0.2.0.tgz "$dir/" || exit 1
kubectl --context "$ctx" create namespace apps --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
# Reset: remove the release (and its history), leftovers, the CRD of chart 0.2.0 and every Gadget with it.
helm --kube-context "$ctx" -n "$ns" uninstall widgets --wait --timeout 120s >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" delete secret -l owner=helm,name=widgets --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" delete deployment,configmap -l app.kubernetes.io/instance=widgets --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" delete crd gadgets.ops.ckx.io --ignore-not-found=true --wait=true --timeout=90s >/dev/null 2>&1 || true
if kubectl --context "$ctx" get crd gadgets.ops.ckx.io >/dev/null 2>&1; then
  echo "warning: CRD gadgets.ops.ckx.io still present" >&2
fi
# Revision 1: chart 0.1.0 with a user-supplied value that the candidate must keep.
helm --kube-context "$ctx" -n "$ns" upgrade --install widgets "$dir/widget-operator-0.1.0.tgz" \
  --create-namespace --set logLevel=debug --wait --timeout 180s || exit 1
exit 0
