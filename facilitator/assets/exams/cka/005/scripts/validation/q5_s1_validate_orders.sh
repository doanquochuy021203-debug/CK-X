#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=orders-lab
ready_pods() {
  kubectl --context "$ctx" -n "$ns" get pods -l app=orders -o jsonpath='{range .items[*]}{.metadata.name}|{.metadata.deletionTimestamp}|{range .status.containerStatuses[*]}{.name}={.ready}/{.restartCount} {end}{"\n"}{end}' 2>/dev/null | awk -F'|' '$2 == "" && index($3, "app=true/") && index($3, "sidecar=true/")'
}
want=$(kubectl --context "$ctx" -n "$ns" get deployment orders -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
containers=$(kubectl --context "$ctx" -n "$ns" get deployment orders -o jsonpath='{range .spec.template.spec.containers[*]}{.name}={.image};{end}' 2>/dev/null) || exit 1
[ "$containers" = 'app=busybox:1.36;sidecar=busybox:1.36;' ] || exit 1
mounts=$(kubectl --context "$ctx" -n "$ns" get deployment orders -o jsonpath='{range .spec.template.spec.containers[?(@.name=="app")]}{range .volumeMounts[*]}{.mountPath}={.name};{end}{end}' 2>/dev/null) || exit 1
printf '%s' "$mounts" | grep -qF '/etc/orders=config;' || exit 1
volumes=$(kubectl --context "$ctx" -n "$ns" get deployment orders -o jsonpath='{range .spec.template.spec.volumes[*]}{.name}={.configMap.name};{end}' 2>/dev/null) || exit 1
printf '%s' "$volumes" | grep -qF 'config=orders-config;' || exit 1
deadline=$((SECONDS + 35))
until [ "$(ready_pods | wc -l)" -ge "$want" ]; do
  [ "$SECONDS" -lt "$deadline" ] || { echo "orders: fewer than $want pods with all containers Ready within 35s" >&2; exit 1; }
  sleep 3
done
before=$(ready_pods)
sleep 20
[ "$before" = "$(ready_pods)" ] || exit 1
for pod in $(ready_pods | cut -d'|' -f1); do
  kubectl --context "$ctx" -n "$ns" logs "$pod" -c app --tail=100 2>/dev/null | grep -q 'ERROR:' && exit 1
done
exit 0
