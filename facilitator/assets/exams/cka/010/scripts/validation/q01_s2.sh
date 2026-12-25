#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n frontend get svc web-ui -o json | jq -e '.spec.selector.app=="web-ui" and any(.spec.ports[]; .port==3000 and .targetPort==3000)' >/dev/null
k -n frontend get endpointslices -l kubernetes.io/service-name=web-ui -o json | jq -e 'any(.items[].endpoints[]?; .conditions.ready)' >/dev/null
for host in web-ui.frontend.svc.cluster.local web-ui.frontend; do
  [[ $(k -n backend exec network-check -- wget -qO- -T 5 "http://$host:3000/") == 'web ui online' ]]
done
