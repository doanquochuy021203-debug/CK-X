#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 15

k -n exercise-15 get httproute web-route -o json | jq -e '
  any(.spec.parentRefs[]?;
    .name == "web-gateway" and
    ((.namespace // "exercise-15") == "exercise-15")) and
  any(.spec.rules[]?;
    ((.matches // [{path: {type: "PathPrefix", value: "/"}}]) |
      any((.path // {type: "PathPrefix", value: "/"}) | .type == "PathPrefix" and .value == "/")) and
    any(.backendRefs[]?;
      ((.group // "") == "") and
      ((.kind // "Service") == "Service") and
      .name == "web-svc" and
      ((.namespace // "exercise-15") == "exercise-15") and
      .port == 80)) and
  any(.status.parents[]?;
    .parentRef.name == "web-gateway" and
    ((.parentRef.namespace // "exercise-15") == "exercise-15") and
    any(.conditions[]?; .type == "Accepted" and .status == "True") and
    any(.conditions[]?; .type == "ResolvedRefs" and .status == "True"))' >/dev/null

gw_addr=$(k -n exercise-15 get gateway web-gateway -o jsonpath='{.status.addresses[0].value}')
[[ -n "$gw_addr" ]]
if [[ "$gw_addr" == *:* ]]; then
  url="http://[${gw_addr}]/"
else
  url="http://${gw_addr}/"
fi

probe="q15-probe-$$"
cleanup() {
  k -n exercise-15 delete pod "$probe" --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

k -n exercise-15 run "$probe" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sleep 90 >/dev/null
ready exercise-15 "$probe" 60s >/dev/null

ok=0
for _ in $(seq 1 10); do
  body=$(k -n exercise-15 exec "$probe" -- wget -qO- -T 5 "$url" 2>/dev/null || true)
  if grep -q "Welcome to nginx!" <<<"$body"; then
    ok=1
    break
  fi
  sleep 2
done
[[ "$ok" -eq 1 ]]
