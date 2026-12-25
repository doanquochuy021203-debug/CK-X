#!/bin/bash
# Check each target's secondary listener locally before treating a timeout as policy enforcement.
policy() {
  k -n shop get networkpolicy "$1-ingress" -o json | check --arg app "$1" --argjson port "$2" '
    .spec.podSelector.matchLabels.app==$app and .spec.policyTypes==["Ingress"] and
    (.spec.ingress|length)==1 and (.spec.ingress[0].ports|length)==1 and
    .spec.ingress[0].ports[0].port==$port and .spec.ingress[0].ports[0].protocol=="TCP" and
    .spec.ingress[0].ports[0].endPort==null'
  ip=$(k -n shop get pod "$1" -o jsonpath='{.status.podIP}')
  [[ -n $ip ]]
  k -n shop exec "$1" -- wget -qO- -T 3 http://127.0.0.1:9090/ | grep -Fx "$1"
}
allow() { retry 3 k -n shop exec "$1" -- wget -qO- -T 3 "http://$ip:$3/" | grep -Fx "$2"; }
deny() {
  # Only invert wget inside the source Pod. An exec failure must fail the check.
  k -n "$1" exec "$2" -- sh -c '! wget -qO- -T 2 "$1"' sh "http://$ip:$4/"
}
