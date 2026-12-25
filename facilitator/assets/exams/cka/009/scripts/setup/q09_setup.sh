#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
fresh db
k get sc standard -o json | check '.provisioner=="rancher.io/local-path"'
k -n local-path-storage rollout status deployment/local-path-provisioner --timeout=120s
