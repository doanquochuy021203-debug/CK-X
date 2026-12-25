#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 25
ready exercise-25 app-pod
k -n exercise-25 get pod app-pod -o json | jq -e '
  ([.spec.volumes[]? | select(.persistentVolumeClaim.claimName == "local-pvc") | .name]) as $vols |
  .spec.nodeName == "cka-c1-worker2" and
  any(.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")) and
    any(.volumeMounts[]?; (.name as $n | $vols | index($n) != null) and (.mountPath | rtrimstr("/")) == "/data"))'
pod_data=$(k -n exercise-25 exec app-pod -- cat /data/test.txt | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
[[ "$pod_data" == "test data" ]]
node_data=$(ckx-node cka-c1-worker2 'cat /tmp/k8s-pv/test.txt' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
[[ "$node_data" == "test data" ]]
