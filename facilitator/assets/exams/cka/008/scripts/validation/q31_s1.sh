#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 31
k get namespace argocd >/dev/null 2>&1 || { echo "namespace argocd does not exist" >&2; exit 1; }
for crd in applications.argoproj.io appprojects.argoproj.io applicationsets.argoproj.io; do
  k get crd "$crd" >/dev/null 2>&1 || { echo "missing CRD $crd" >&2; exit 1; }
done
k -n argocd get deployment argocd-server -o json 2>/dev/null | jq -e '
  any(.spec.template.spec.containers[]; .image | endswith("/argocd:v3.2.6") or . == "argocd:v3.2.6")
' >/dev/null || { echo "deployment argocd-server is missing or not on v3.2.6" >&2; exit 1; }
k -n argocd get deployment argocd-repo-server >/dev/null 2>&1 || { echo "deployment argocd-repo-server missing" >&2; exit 1; }
k -n argocd get statefulset argocd-application-controller >/dev/null 2>&1 || { echo "statefulset argocd-application-controller missing" >&2; exit 1; }

deadline=$((SECONDS + 180))
until k -n argocd get deployment argocd-server -o json 2>/dev/null | jq -e '(.spec.replicas >= 1) and (.status.readyReplicas == .spec.replicas) and any(.status.conditions[]?; .type=="Available" and .status=="True")' >/dev/null &&
      k -n argocd get deployment argocd-repo-server -o json 2>/dev/null | jq -e '(.spec.replicas >= 1) and (.status.readyReplicas == .spec.replicas) and any(.status.conditions[]?; .type=="Available" and .status=="True")' >/dev/null &&
      k -n argocd get statefulset argocd-application-controller -o json 2>/dev/null | jq -e '(.spec.replicas >= 1) and (.status.readyReplicas == .spec.replicas)' >/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "Argo CD core workloads are not Ready in namespace argocd" >&2
    exit 1
  fi
  sleep 5
done
