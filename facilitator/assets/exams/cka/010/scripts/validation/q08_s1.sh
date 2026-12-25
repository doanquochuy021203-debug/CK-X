#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n legacy get service legacy-app -o json | jq -e '.spec.type=="NodePort" and .spec.selector.app=="legacy" and
  any(.spec.ports[]; .protocol=="TCP" and .port==3000 and .targetPort==3000 and .nodePort==30080)' >/dev/null
k -n legacy get endpointslices -l kubernetes.io/service-name=legacy-app -o json | jq -e 'any(.items[].endpoints[]?; .conditions.ready and (.targetRef.name|startswith("legacy-app-")))' >/dev/null
