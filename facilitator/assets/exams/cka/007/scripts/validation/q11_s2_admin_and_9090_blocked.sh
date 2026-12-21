#!/usr/bin/env bash
set -u
# Q11 s2: policy specs (default-deny, api-ingress with port 8080 + endPort 8089); positive web -> api 8080,
# negatives admin -> api 8080 and web -> api 9090 blocked.
ctx=cka-c1
web="ckx-v-11w-$$-$RANDOM"
adm="ckx-v-11a-$$-$RANDOM"
dd=$(kubectl --context "$ctx" -n payments get networkpolicy default-deny -o json 2>/dev/null) || { echo 'NetworkPolicy payments/default-deny does not exist' >&2; exit 1; }
ai=$(kubectl --context "$ctx" -n payments get networkpolicy api-ingress -o json 2>/dev/null) || { echo 'NetworkPolicy payments/api-ingress does not exist' >&2; exit 1; }
printf '%s' "$dd" | jq -e '
  ((.spec.podSelector.matchLabels // {}) | length) == 0 and
  ((.spec.podSelector.matchExpressions // []) | length) == 0 and
  any(.spec.policyTypes[]?; . == "Ingress") and any(.spec.policyTypes[]?; . == "Egress") and
  ((.spec.ingress // []) | length) == 0 and ((.spec.egress // []) | length) == 0' >/dev/null 2>&1 \
  || { echo 'default-deny must select all pods (podSelector {}), have policyTypes Ingress and Egress and no rules' >&2; exit 1; }
printf '%s' "$ai" | jq -e '
  .spec.podSelector.matchLabels.app == "api" and any(.spec.policyTypes[]?; . == "Ingress") and
  ([.spec.ingress[]? | .ports[]? | select((.protocol // "TCP") == "TCP" and (.port | tostring) == "8080" and .endPort == 8089)] | length) > 0' >/dev/null 2>&1 \
  || { echo 'api-ingress must select app=api and allow TCP port 8080 with endPort 8089 in one port entry' >&2; exit 1; }
api_ip=$(kubectl --context "$ctx" -n payments get service api -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[ -n "$api_ip" ] || { echo 'Service payments/api not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n frontend delete pod "$web" "$adm" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n frontend run "$web" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --labels=role=web --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n frontend run "$adm" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --labels=role=admin --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n frontend wait --for=condition=Ready pod/"$web" pod/"$adm" --timeout=120s >/dev/null 2>&1 || exit 1
# Positive control: web -> api 8080 works (the network and the probe pods are fine).
i=0; ok=0
while [ "$i" -lt 15 ]; do
  b=$(timeout 15 kubectl --context "$ctx" -n frontend exec "$web" -- wget -T 4 -qO- "http://$api_ip:8080/" 2>/dev/null) || b=
  [ "$b" = api-8080 ] && { ok=1; break; }
  sleep 3
  i=$((i + 1))
done
[ "$ok" -eq 1 ] || { echo "positive control failed: role=web pod cannot reach api $api_ip:8080" >&2; exit 1; }
# Negatives: two consecutive blocked attempts each, bounded.
blocked() {  # $1 pod, $2 url
  local n=0 j=0
  while [ "$j" -lt 10 ]; do
    if timeout 15 kubectl --context "$ctx" -n frontend exec "$1" -- wget -T 3 -qO- "$2" >/dev/null 2>&1; then
      n=0
    else
      n=$((n + 1))
      [ "$n" -ge 2 ] && return 0
    fi
    sleep 2
    j=$((j + 1))
  done
  return 1
}
blocked "$adm" "http://$api_ip:8080/" || { echo "role=admin pod in frontend can still reach api $api_ip:8080" >&2; exit 1; }
blocked "$web" "http://$api_ip:9090/" || { echo "role=web pod in frontend can still reach api $api_ip:9090" >&2; exit 1; }
exit 0
