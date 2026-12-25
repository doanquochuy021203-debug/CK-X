#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 05
k -n exercise-05 get netpol backend-policy -o json | jq -e '(.spec.policyTypes // []) | index("Egress") != null'
ready exercise-05 backend
k -n exercise-05 exec backend -- getent ahosts kubernetes.default.svc.cluster.local >/dev/null
dns_ip=$(k -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}')
[[ -n "$dns_ip" ]]
k -n exercise-05 exec backend -- timeout 3 bash -c "exec 3<>/dev/tcp/${dns_ip}/53"
api_ip=$(k -n default get svc kubernetes -o jsonpath='{.spec.clusterIP}')
[[ -n "$api_ip" ]]
denied=0
for _ in $(seq 1 6); do
  if ! k -n exercise-05 exec backend -- timeout 3 bash -c "exec 3<>/dev/tcp/${api_ip}/443" >/dev/null 2>&1; then
    denied=1
    break
  fi
  sleep 2
done
if [[ "$denied" -ne 1 ]]; then
  echo "FAIL: backend reached non-DNS egress ${api_ip}:443"
  exit 1
fi
