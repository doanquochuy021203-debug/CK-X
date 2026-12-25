#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n dev get svc web -o json | check --arg ip "$(cat /tmp/exam/.web-ip)" '
  .spec.selector.app=="web" and .spec.type=="ClusterIP" and .spec.clusterIP==$ip and
  any(.spec.ports[]; .port==80 and .protocol=="TCP")'
k -n dev get endpointslices -l kubernetes.io/service-name=web -o json | check 'any(.items[].endpoints[]?; .conditions.ready and (.targetRef.name | startswith("web-")))'
