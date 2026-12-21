#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=lb-lab
pod="ckx-v-12-$$-$RANDOM"
ipfile=/home/candidate/exam/12/backend-ip.txt
# Cheap checks first.
[ -s "$ipfile" ] || { echo "$ipfile is missing (re-run the question setup)" >&2; exit 1; }
backend_ip=$(tr -d '[:space:]' < "$ipfile")
kubectl --context "$ctx" -n "$ns" get service legacy-api >/dev/null 2>&1 || { echo 'Service lb-lab/legacy-api does not exist' >&2; exit 1; }
selector=$(kubectl --context "$ctx" -n "$ns" get service legacy-api -o jsonpath='{.spec.selector}' 2>/dev/null)
case "$selector" in ''|'{}'|'map[]') ;; *) echo "Service legacy-api must not have a selector: $selector" >&2; exit 1 ;; esac
ports=$(kubectl --context "$ctx" -n "$ns" get service legacy-api -o jsonpath='{range .spec.ports[*]}{.port}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$ports" | grep -qx 80 || { echo 'Service legacy-api does not expose port 80' >&2; exit 1; }
kubectl --context "$ctx" -n "$ns" get endpointslice legacy-api-1 >/dev/null 2>&1 || { echo 'EndpointSlice lb-lab/legacy-api-1 does not exist' >&2; exit 1; }
svcname=$(kubectl --context "$ctx" -n "$ns" get endpointslice legacy-api-1 -o jsonpath='{.metadata.labels.kubernetes\.io/service-name}' 2>/dev/null)
[ "$svcname" = legacy-api ] || { echo "EndpointSlice legacy-api-1 label kubernetes.io/service-name is '$svcname'" >&2; exit 1; }
atype=$(kubectl --context "$ctx" -n "$ns" get endpointslice legacy-api-1 -o jsonpath='{.addressType}' 2>/dev/null)
[ "$atype" = IPv4 ] || { echo "EndpointSlice legacy-api-1 addressType is '$atype'" >&2; exit 1; }
addrs=$(kubectl --context "$ctx" -n "$ns" get endpointslice legacy-api-1 -o jsonpath='{range .endpoints[*]}{range .addresses[*]}{@}{"\n"}{end}{end}' 2>/dev/null)
printf '%s\n' "$addrs" | grep -qxF "$backend_ip" || { echo "EndpointSlice legacy-api-1 has no endpoint $backend_ip" >&2; exit 1; }
eports=$(kubectl --context "$ctx" -n "$ns" get endpointslice legacy-api-1 -o jsonpath='{range .ports[*]}{.port}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$eports" | grep -qx 8080 || { echo 'EndpointSlice legacy-api-1 has no port 8080' >&2; exit 1; }
# Behaviour: the Service name answers with the legacy backend's page from inside the cluster.
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
i=0; body=
while [ "$i" -lt 10 ]; do
  body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 5 -qO- http://legacy-api.lb-lab.svc.cluster.local/ 2>/dev/null) || body=
  [ "$body" = legacy ] && exit 0
  sleep 3
  i=$((i + 1))
done
echo "http://legacy-api.lb-lab.svc.cluster.local/ returned '$body', expected 'legacy'" >&2
exit 1
