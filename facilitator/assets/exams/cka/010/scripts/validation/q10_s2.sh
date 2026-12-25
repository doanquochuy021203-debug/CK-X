#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
cp=cka-c2-control-plane
serial=$(ckx-node "$cp" openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -serial)
[[ -n $serial && $serial != "$(awk '$1=="apiserver" {print $2}' /tmp/exam/.initial-certs)" ]]
served=$(timeout 8 openssl s_client -connect k8s-api-server:6444 </dev/null 2>/dev/null | openssl x509 -noout -serial)
[[ $served == "$serial" ]]
containers=$(ckx-node "$cp" crictl ps -o json)
while read -r component old; do
  jq -e --arg name "$component" --arg old "$old" 'any(.containers[]; .metadata.name==$name and .state=="CONTAINER_RUNNING" and .id!=$old)' <<<"$containers" >/dev/null
done < /tmp/exam/.initial-components
k -n kube-system wait --for=condition=Ready "pod/etcd-$cp" "pod/kube-apiserver-$cp" "pod/kube-controller-manager-$cp" "pod/kube-scheduler-$cp" --timeout=25s
[[ $(k --request-timeout=8s get --raw=/readyz) == ok ]]
