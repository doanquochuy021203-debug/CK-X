#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get pdb web-pdb -o json | jq -e '
  .spec.minAvailable==8 and .spec.selector=={"matchLabels":{"app":"web"}} and
  .status.observedGeneration==.metadata.generation and .status.expectedPods==10 and
  .status.currentHealthy==10 and .status.disruptionsAllowed==2' >/dev/null
k -n apps get deployment web -o json | jq -e '.spec.replicas==10 and .status.readyReplicas==10 and
  .spec.template.spec.nodeSelector["kubernetes.io/hostname"]=="cka-c1-worker2"' >/dev/null
