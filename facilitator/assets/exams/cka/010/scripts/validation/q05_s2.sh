#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ -s /tmp/exam/api.txt && $(awk 'END{print NR}' /tmp/exam/api.txt) == 6 ]]
readyz=$(k get --raw=/readyz)
livez=$(k get --raw=/livez)
[[ $readyz == ok && $livez == ok && $(tail -n 2 /tmp/exam/api.txt) == "readyz=$readyz"$'\n'"livez=$livez" ]]
k -n kube-system wait --for=condition=Ready pod/kube-apiserver-cka-c1-control-plane pod/etcd-cka-c1-control-plane --timeout=10s
