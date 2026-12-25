#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get ingress api-server -o name
ip=$(k -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.spec.clusterIP}')
request() {
  k -n apps exec tls-client -- curl --fail --silent --show-error --max-time 5 \
    --cacert /certs/tls.crt --resolve "api.example.com:443:$ip" "https://api.example.com/$1"
}
served() { [[ $(request api/version) == v1 && $(request health) == healthy ]]; }
retry 8 served
