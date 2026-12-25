#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 19

ing_addr=$(k -n exercise-19 get ingress app-ingress -o json | jq -er '
  .status.loadBalancer.ingress[0].ip // .status.loadBalancer.ingress[0].hostname')

# If controller advertises loopback, reach the ingress-nginx controller Service ClusterIP inside the cluster.
if [[ "$ing_addr" == "localhost" || "$ing_addr" == "127.0.0.1" ]]; then
  ing_addr=$(k get svc -A -l app.kubernetes.io/component=controller -o json | jq -er '
    [.items[] | select((.metadata.name | test("ingress")) and .spec.clusterIP != "None")] | .[0].spec.clusterIP')
fi

probe="q19-probe-$$"
cleanup() {
  k -n exercise-19 delete pod "$probe" --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

k -n exercise-19 run "$probe" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sleep 90 >/dev/null
ready exercise-19 "$probe" 60s >/dev/null

if [[ "$ing_addr" == *:* ]]; then
  base_url="http://[${ing_addr}]"
else
  base_url="http://${ing_addr}"
fi

check_200() {
  local path=$1 out
  for _ in $(seq 1 10); do
    out=$(k -n exercise-19 exec "$probe" -- wget -S -T 5 -O- "${base_url}${path}" 2>&1 || true)
    if grep -Eq 'HTTP/[0-9.]+ 200' <<<"$out"; then
      return 0
    fi
    sleep 2
  done
  return 1
}

check_200 "/"
check_200 "/api"
check_200 "/api/v1/users"
