#!/usr/bin/env bash
set -u
# Real HTTPS through Gateway shop-gw from a curl pod, verified with the exam CA:
#   https://shop.ckx.local/ -> body "app", https://shop.ckx.local/api -> body "api".
ctx=cka-c1
ns=web-migrate
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
ca=/home/candidate/exam/10/ca.crt
name="ckx-v-10-$$-$RANDOM"
[ -s "$ca" ] || { echo "$ca missing" >&2; exit 1; }
# Fail fast: nothing can answer before the Gateway and at least one HTTPRoute exist.
kubectl --context "$ctx" -n "$ns" get gateway shop-gw >/dev/null 2>&1 || { echo 'Gateway web-migrate/shop-gw does not exist' >&2; exit 1; }
[ -n "$(kubectl --context "$ctx" -n "$ns" get httproute -o name 2>/dev/null)" ] || { echo 'no HTTPRoute in web-migrate' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() {
  kubectl --context "$ctx" -n "$ns" delete pod "$name" --ignore-not-found=true --wait=false >/dev/null 2>&1
  kubectl --context "$ctx" -n "$ns" delete configmap "$name" --ignore-not-found=true --wait=false >/dev/null 2>&1
}
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" create configmap "$name" --from-file=ca.crt="$ca" >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" apply -f - >/dev/null 2>&1 <<EOF || exit 1
apiVersion: v1
kind: Pod
metadata:
  name: $name
  namespace: $ns
  labels: {app.kubernetes.io/name: ckx-validator}
spec:
  restartPolicy: Never
  terminationGracePeriodSeconds: 0
  containers:
  - name: curl
    image: $img
    command: ["sleep", "300"]
    volumeMounts:
    - {name: ca, mountPath: /ca, readOnly: true}
  volumes:
  - name: ca
    configMap: {name: $name}
EOF
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$name" --timeout=120s >/dev/null 2>&1 || exit 1
gw_addr() {
  local a
  a=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o jsonpath='{.status.addresses[0].value}' 2>/dev/null) || a=
  [ -n "$a" ] || a=$(kubectl --context "$ctx" -n envoy-gateway-system get service -l "gateway.envoyproxy.io/owning-gateway-name=shop-gw,gateway.envoyproxy.io/owning-gateway-namespace=$ns" -o jsonpath='{.items[0].spec.clusterIP}' 2>/dev/null) || a=
  printf '%s' "$a"
}
get() {
  timeout 15 kubectl --context "$ctx" -n "$ns" exec "$name" -- curl -sS -m 5 --cacert /ca/ca.crt \
    --resolve "shop.ckx.local:443:$1" "https://shop.ckx.local$2" 2>/dev/null
}
# Bounded wait: routes may need a few seconds to be programmed in Envoy.
addr=; root=; api=; i=0
while [ "$i" -lt 20 ]; do
  addr=$(gw_addr)
  if [ -n "$addr" ]; then
    root=$(get "$addr" /) || root=
    api=$(get "$addr" /api) || api=
    if [ "$root" = app ] && [ "$api" = api ]; then exit 0; fi
  fi
  sleep 3
  i=$((i + 1))
done
echo "HTTPS via gateway '$addr': / -> '$root' (want app), /api -> '$api' (want api)" >&2
exit 1
