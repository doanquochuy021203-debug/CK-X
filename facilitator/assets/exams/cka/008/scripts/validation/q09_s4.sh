#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 09
cp=cka-c2-control-plane
worker=cka-c2-worker
api_img=$(k -n kube-system get pod "kube-apiserver-$cp" -o jsonpath='{.spec.containers[?(@.name=="kube-apiserver")].image}' 2>/dev/null || true)
case "$api_img" in
  *:v1.37.0) ;;
  *) echo "kube-apiserver image is '${api_img:-missing}', not v1.37.0" >&2; exit 1 ;;
esac
for node in "$cp" "$worker"; do
  nver=$(k get node "$node" -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null || true)
  [ "$nver" = "v1.37.0" ] || { echo "node $node reports '${nver:-missing}', not v1.37.0" >&2; exit 1; }
  unsched=$(k get node "$node" -o jsonpath='{.spec.unschedulable}' 2>/dev/null || true)
  [ "$unsched" != "true" ] || { echo "node $node is still cordoned" >&2; exit 1; }
done
deadline=$((SECONDS + 60))
until [ "$(k get node "$cp" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)" = "True" ] &&
      [ "$(k get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)" = "True" ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "one or more cka-c2 nodes are not Ready" >&2
    exit 1
  fi
  sleep 5
done
until k -n exercise-09 get deployment upgrade-web -o json 2>/dev/null | jq -e '
  .status.readyReplicas == 2 and
  any(.status.conditions[]?; .type == "Available" and .status == "True")
' >/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "deployment exercise-09/upgrade-web is not Available with 2 ready replicas" >&2
    exit 1
  fi
  sleep 5
done
