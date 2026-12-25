#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ $(cat /tmp/exam/dns.txt) == $'fqdn=web-ui.frontend.svc.cluster.local\nshort=web-ui.frontend\ncause=selector' ]]
ip=$(k -n frontend get svc web-ui -o jsonpath='{.spec.clusterIP}')
[[ -n $ip ]]
# BusyBox nslookup can omit search domains for dotted short names.
k -n backend exec network-check -- nslookup web-ui.frontend.svc.cluster.local | grep -F "$ip" >/dev/null
