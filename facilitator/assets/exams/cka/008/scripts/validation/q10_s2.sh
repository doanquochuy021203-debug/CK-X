#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 10
[[ -s $work/created.json ]] || { echo "missing $work/created.json" >&2; exit 1; }
[[ -s $work/recreated.json ]] || { echo "missing $work/recreated.json" >&2; exit 1; }
[[ -s $work/deleted.json ]] || { echo "missing $work/deleted.json" >&2; exit 1; }
node_uid=$(k get node cka-c1-worker -o jsonpath='{.metadata.uid}')
[[ -n $node_uid ]] || { echo "could not read cka-c1-worker UID" >&2; exit 1; }
for f in "$work/created.json" "$work/recreated.json"; do
  jq -e --arg nuid "$node_uid" '
    .kind == "Pod" and
    .metadata.name == "static-web-cka-c1-worker" and
    .metadata.namespace == "default" and
    .spec.nodeName == "cka-c1-worker" and
    .metadata.annotations["kubernetes.io/config.source"] == "file" and
    ((.metadata.annotations["kubernetes.io/config.mirror"] // "") | length > 0) and
    any(.metadata.ownerReferences[]?; .kind == "Node" and .name == "cka-c1-worker" and .uid == $nuid) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True")
  ' "$f" >/dev/null || { echo "$f is not a valid Ready static-web-cka-c1-worker snapshot" >&2; exit 1; }
done
jq -en --slurpfile c "$work/created.json" --slurpfile r "$work/recreated.json" '
  ($c[0].metadata.uid != $r[0].metadata.uid) and
  ($c[0].metadata.annotations["kubernetes.io/config.mirror"] == $r[0].metadata.annotations["kubernetes.io/config.mirror"])
' >/dev/null || { echo "recreated.json does not show kubelet recreation of the same static manifest with a new UID" >&2; exit 1; }
jq -e '
  .kind == "List" and
  (.items | type == "array") and
  (.items | length == 0)
' "$work/deleted.json" >/dev/null || { echo "deleted.json does not show an empty PodList" >&2; exit 1; }
if ! ckx-node cka-c1-worker <<'NODE'
set -u
spath=$(grep -v '^[[:space:]]*#' /var/lib/kubelet/config.yaml 2>/dev/null | sed -n 's/^[[:space:]]*staticPodPath:[[:space:]]*\([^#]*\).*/\1/p' | head -n 1 | tr -d '"'\'' \r')
[ -n "$spath" ] || exit 1
[ ! -e "$spath/static-web.yaml" ] && [ ! -e "$spath/static-web.yml" ] || exit 1
for f in "$spath"/*.yaml "$spath"/*.yml; do
  [ -f "$f" ] || continue
  if grep -Eq "^[[:space:]]*name:[[:space:]]*[\"']?static-web[\"']?[[:space:]]*$" "$f"; then
    exit 1
  fi
done
exit 0
NODE
then
  echo "static-web manifest still exists on cka-c1-worker" >&2
  exit 1
fi
deadline=$((SECONDS + 30))
while k -n default get pod static-web-cka-c1-worker >/dev/null 2>&1; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "mirror pod static-web-cka-c1-worker still exists in namespace default" >&2
    exit 1
  fi
  sleep 2
done
