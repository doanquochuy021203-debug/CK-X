#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get ingress api-server -o json | check '
  .spec.ingressClassName=="nginx" and any(.spec.tls[]?; .secretName=="api-tls-cert" and any(.hosts[]; .=="api.example.com")) and
  ([.spec.rules[] | select(.host=="api.example.com") | .http.paths[] | select(.backend.service.name=="api-server" and .backend.service.port.number==80)] |
  any(.[]; .path=="/api" and .pathType=="Prefix") and any(.[]; .path=="/health" and .pathType=="Exact"))'
