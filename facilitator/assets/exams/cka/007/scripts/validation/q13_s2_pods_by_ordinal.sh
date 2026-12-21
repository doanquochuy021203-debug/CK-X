#!/usr/bin/env bash
set -u
# Q13 s2: kv-2 and kv-3 run nginx:1.27 at the update revision and are Ready; kv-0 and kv-1 run nginx:1.25
# (not the update revision) and are Ready; status.updatedReplicas = 2.
k() { kubectl --context cka-c1 -n sts-lab "$@"; }
# Cheap check: the template must already be nginx:1.27, otherwise there is nothing to wait for.
image=$(k get statefulset kv -o jsonpath='{.spec.template.spec.containers[?(@.name=="nginx")].image}' 2>/dev/null)
[ "$image" = nginx:1.27 ] || { echo "StatefulSet kv template image is '$image', expected nginx:1.27" >&2; exit 1; }
pod_state() {  # prints "<image>|<revision-hash>|<Ready status>"
  k get pod "$1" -o jsonpath='{.spec.containers[?(@.name=="nginx")].image}|{.metadata.labels.controller-revision-hash}|{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null
}
end=$((SECONDS + 120))
while :; do
  ok=1; msg=
  st=$(k get statefulset kv -o jsonpath='{.status.updateRevision}|{.status.updatedReplicas}' 2>/dev/null)
  IFS='|' read -r urev upd <<<"$st"
  if ! { [ -n "$urev" ] && [ "$upd" = 2 ]; }; then ok=0; msg="updateRevision='$urev' updatedReplicas='$upd' (want 2)"; fi
  # Fail fast: a low ordinal already on nginx:1.27 never goes back (wrong order: image changed before partition).
  for o in 0 1; do
    if [ "$(k get pod "kv-$o" -o jsonpath='{.spec.containers[?(@.name=="nginx")].image}' 2>/dev/null)" = nginx:1.27 ]; then
      echo "kv-$o runs nginx:1.27 (it must keep nginx:1.25)" >&2; exit 1
    fi
  done
  for o in 0 1 2 3; do
    [ "$ok" -eq 1 ] || break
    IFS='|' read -r img rev rdy <<<"$(pod_state "kv-$o")"
    if [ "$o" -ge 2 ]; then
      { [ "$img" = nginx:1.27 ] && [ "$rev" = "$urev" ] && [ "$rdy" = True ]; } || { ok=0; msg="kv-$o: image '$img' revision '$rev' Ready '$rdy' (want nginx:1.27, $urev, True)"; }
    else
      { [ "$img" = nginx:1.25 ] && [ -n "$rev" ] && [ "$rev" != "$urev" ] && [ "$rdy" = True ]; } || { ok=0; msg="kv-$o: image '$img' revision '$rev' Ready '$rdy' (want nginx:1.25, old revision, True)"; }
    fi
  done
  [ "$ok" -eq 1 ] && exit 0
  [ "$SECONDS" -lt "$end" ] || { echo "$msg" >&2; exit 1; }
  sleep 3
done
