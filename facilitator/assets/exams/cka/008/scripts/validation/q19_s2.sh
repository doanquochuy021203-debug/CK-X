#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 19

k -n exercise-19 get ingress app-ingress -o json | jq -e '
  (.spec.ingressClassName == "nginx" or .metadata.annotations["kubernetes.io/ingress.class"] == "nginx") and
  .spec.defaultBackend.service.name == "web-service" and
  .spec.defaultBackend.service.port.number == 80 and
  any(.spec.rules[]?;
    ((.host // "") == "") and
    any(.http.paths[]?;
      .path == "/" and
      .pathType == "Prefix" and
      .backend.service.name == "web-service" and
      .backend.service.port.number == 80) and
    any(.http.paths[]?;
      (.path == "/api" or .path == "/api/") and
      .pathType == "Prefix" and
      .backend.service.name == "api-service" and
      .backend.service.port.number == 8080)) and
  ((.status.loadBalancer.ingress[0].ip // .status.loadBalancer.ingress[0].hostname // "") | length > 0)' >/dev/null
