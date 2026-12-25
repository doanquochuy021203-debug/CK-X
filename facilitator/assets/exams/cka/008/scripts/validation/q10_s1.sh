#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 10
[[ -s $work/static-pod-path ]] || { echo "missing $work/static-pod-path" >&2; exit 1; }
[[ -s $work/created.json ]] || { echo "missing $work/created.json" >&2; exit 1; }
got_path=$(tr -d '\r' < "$work/static-pod-path" | xargs)
real_path=$(ckx-node cka-c1-worker "grep -v '^[[:space:]]*#' /var/lib/kubelet/config.yaml | sed -n 's/^[[:space:]]*staticPodPath:[[:space:]]*\([^#]*\).*/\1/p' | head -n 1" 2>/dev/null | tr -d '"'\'' \r' || true)
[[ -n $real_path && $got_path == "$real_path" ]] || { echo "static-pod-path '$got_path' does not match active kubelet staticPodPath '${real_path:-missing}'" >&2; exit 1; }
node_uid=$(k get node cka-c1-worker -o jsonpath='{.metadata.uid}')
[[ -n $node_uid ]] || { echo "could not read cka-c1-worker UID" >&2; exit 1; }
jq -e --arg nuid "$node_uid" '
  .kind == "Pod" and
  .metadata.name == "static-web-cka-c1-worker" and
  .metadata.namespace == "default" and
  .spec.nodeName == "cka-c1-worker" and
  .metadata.labels.app == "static-web" and
  .metadata.annotations["kubernetes.io/config.source"] == "file" and
  ((.metadata.annotations["kubernetes.io/config.mirror"] // "") | length > 0) and
  any(.metadata.ownerReferences[]?; .kind == "Node" and .name == "cka-c1-worker" and .uid == $nuid) and
  any(.status.conditions[]?; .type == "Ready" and .status == "True") and
  any(.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")) and
    any(.ports[]?; .containerPort == 80)
  )
' "$work/created.json" >/dev/null || { echo "created.json is not a valid Ready static-web-cka-c1-worker static Pod" >&2; exit 1; }
