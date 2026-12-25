#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c4 29
cp=cka-c4-control-plane
readyz=$(k --request-timeout=5s get --raw=/readyz 2>/dev/null || true)
[ "$readyz" = "ok" ] || { echo "API server /readyz is '${readyz:-unreachable}', not ok" >&2; exit 1; }
cid1=$(ckx-node "$cp" crictl ps --name kube-apiserver -o json 2>/dev/null | jq -r '[.containers[] | select(.state=="CONTAINER_RUNNING")][0].id // empty' || true)
[[ -n $cid1 ]] || { echo "no running kube-apiserver container found via crictl on $cp" >&2; exit 1; }
k -n kube-system get pod "kube-apiserver-$cp" -o json | jq -e '
  any(.status.conditions[]?; .type == "Ready" and .status == "True")
' >/dev/null || { echo "kube-apiserver-$cp static Pod is not Ready" >&2; exit 1; }
sleep 10
readyz2=$(k --request-timeout=5s get --raw=/readyz 2>/dev/null || true)
[ "$readyz2" = "ok" ] || { echo "API server /readyz did not stay ok" >&2; exit 1; }
cid2=$(ckx-node "$cp" crictl ps --name kube-apiserver -o json 2>/dev/null | jq -r '[.containers[] | select(.state=="CONTAINER_RUNNING")][0].id // empty' || true)
[ "$cid2" = "$cid1" ] || { echo "kube-apiserver container restarted during stability check ($cid1 -> $cid2)" >&2; exit 1; }
