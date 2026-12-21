#!/usr/bin/env bash
set -u
# Q14 s1: template is revision "v2 stable" (nginx:1.27 and no DEBUG env) and the rollout is complete.
k() { kubectl --context cka-c1 -n config-lab "$@"; }
image=$(k get deployment profile -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) || exit 1
[ "$image" = nginx:1.27 ] || { echo "image is $image" >&2; exit 1; }
# Negative check (rev3 also uses nginx:1.27) paired with the positive image check above.
k get deployment profile -o jsonpath='{range .spec.template.spec.containers[*]}{range .env[*]}{.name}{"\n"}{end}{end}' | grep -qx DEBUG && { echo 'env DEBUG still present (revision v3)' >&2; exit 1; }
[ "$(k get deployment profile -o jsonpath='{.spec.replicas}')" = 3 ] || { echo 'spec.replicas is not 3' >&2; exit 1; }
end=$((SECONDS + 90))
while :; do
  s=$(k get deployment profile -o jsonpath='{.metadata.generation}|{.status.observedGeneration}|{.status.replicas}|{.status.updatedReplicas}|{.status.readyReplicas}|{.status.availableReplicas}' 2>/dev/null)
  IFS='|' read -r gen obs rep upd rdy avl <<<"$s"
  [ -n "$gen" ] && [ "$gen" = "$obs" ] && [ "$rep" = 3 ] && [ "$upd" = 3 ] && [ "$rdy" = 3 ] && [ "$avl" = 3 ] && exit 0
  [ "$SECONDS" -lt "$end" ] || { echo "rollout not complete: $s" >&2; exit 1; }
  sleep 3
done
