#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
mkdir -p /tmp/exam
rm -f /tmp/exam/maintenance.txt
k uncordon cka-c2-worker2
fresh maintenance
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: database, namespace: maintenance, labels: {app: database}}
spec:
  nodeName: cka-c2-worker2
  terminationGracePeriodSeconds: 2
  containers:
  - name: redis
    image: redis:7.4-alpine
    readinessProbe:
      exec: {command: [redis-cli, ping]}
      periodSeconds: 2
    volumeMounts: [{name: data, mountPath: /data}]
  volumes: [{name: data, emptyDir: {}}]
YAML
# Let a ReplicaSet adopt these initial Pods. Its replacements are free to move.
for i in 1 2; do
  k apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata: {name: reports-$i, namespace: maintenance, labels: {app: reports}}
spec:
  nodeName: cka-c2-worker2
  terminationGracePeriodSeconds: 1
  containers: [{name: reports, image: 'busybox:1.36', command: [sleep, '86400']}]
YAML
done
k apply -f - <<'YAML'
apiVersion: apps/v1
kind: ReplicaSet
metadata: {name: reports, namespace: maintenance}
spec:
  replicas: 2
  selector: {matchLabels: {app: reports}}
  template:
    metadata: {labels: {app: reports}}
    spec:
      terminationGracePeriodSeconds: 1
      tolerations:
      - {key: node-role.kubernetes.io/control-plane, operator: Exists, effect: NoSchedule}
      # The control plane stays available throughout the separate kubelet exercise.
      nodeSelector: {kubernetes.io/hostname: cka-c2-control-plane}
      containers: [{name: reports, image: 'busybox:1.36', command: [sleep, '86400']}]
YAML
k -n maintenance wait --for=condition=Ready pods --all --timeout=150s
k -n maintenance wait --for=jsonpath='{.status.readyReplicas}'=2 rs/reports --timeout=45s
k -n maintenance get pods -l app=reports -o json | check '(.items|length)==2 and all(.items[]; .spec.nodeName=="cka-c2-worker2" and .metadata.ownerReferences[0].name=="reports")'
k -n maintenance get pod database -o jsonpath='{.status.containerStatuses[0].containerID}' > /tmp/exam/.database-id
k -n maintenance exec database -- redis-cli set inventory 217 | grep -Fx OK
k -n maintenance exec database -- redis-cli save | grep -Fx OK
