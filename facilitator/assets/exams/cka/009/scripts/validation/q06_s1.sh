#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n shop get networkpolicy default-deny-ingress -o json | check '.spec.podSelector=={} and .spec.policyTypes==["Ingress"] and (.spec.ingress // [] | length)==0'
k -n shop get networkpolicy -o json | check 'all(.items[]; .spec.policyTypes==["Ingress"] and
  (.metadata.name | IN("default-deny-ingress","frontend-ingress","backend-ingress","database-ingress")))'
ip=$(k -n shop get pod probe -o jsonpath='{.status.podIP}')
k -n shop exec probe -- wget -qO- -T 2 http://127.0.0.1/ | grep -Fx probe
k -n shop exec frontend -- sh -c '! wget -qO- -T 2 "$1"' sh "http://$ip/"
