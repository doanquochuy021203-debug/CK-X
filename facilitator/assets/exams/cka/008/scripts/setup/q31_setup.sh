#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 31
reset_work

# Clear Argo CD Application finalizers before deleting namespaces so re-runs never hang.
if k get crd applications.argoproj.io >/dev/null 2>&1; then
  apps=$(k -n argocd get applications.argoproj.io -o name 2>/dev/null || true)
  for a in $apps; do
    k -n argocd patch "$a" --type=merge -p '{"metadata":{"finalizers":[]}}' >/dev/null 2>&1 || true
    k -n argocd delete "$a" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
  done
fi

reset_ns exercise-31
reset_ns argocd

k delete clusterrole,clusterrolebinding -l app.kubernetes.io/part-of=argocd --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
k delete crd applications.argoproj.io applicationsets.argoproj.io appprojects.argoproj.io --ignore-not-found --timeout=60s >/dev/null 2>&1 || true

if [ ! -f /tmp/exam-assets/scripts/vendor/install.yaml ]; then
  echo "Argo CD installation manifest is missing" >&2
  exit 1
fi
exit 0
