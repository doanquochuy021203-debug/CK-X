#!/usr/bin/env bash
set -u
ctx=cka-c2
ns=dns-lab
k() { kubectl --context "$ctx" "$@"; }
# Remember the uid of the original kube-dns Service once, so a re-run still compares with the original object.
if ! k -n kube-system get configmap ckx-q5 >/dev/null 2>&1; then
  uid=$(k -n kube-system get service kube-dns -o jsonpath='{.metadata.uid}') || exit 1
  [ -n "$uid" ] || exit 1
  k -n kube-system create configmap ckx-q5 --from-literal=kubeDnsUid="$uid" >/dev/null || exit 1
fi
k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
# Workloads are pinned to the control plane: cka-c2-worker (Q1) and cka-c2-worker2 (Q6) may be NotReady or absent.
k apply -f - >/dev/null <<'YAML' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: dns-lab}
spec:
  replicas: 1
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      nodeSelector: {kubernetes.io/hostname: cka-c2-control-plane}
      tolerations:
      - {key: node-role.kubernetes.io/control-plane, operator: Exists, effect: NoSchedule}
      containers:
      - name: nginx
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: web, namespace: dns-lab}
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: dns-client, namespace: dns-lab}
spec:
  replicas: 1
  selector: {matchLabels: {app: dns-client}}
  template:
    metadata: {labels: {app: dns-client}}
    spec:
      nodeSelector: {kubernetes.io/hostname: cka-c2-control-plane}
      tolerations:
      - {key: node-role.kubernetes.io/control-plane, operator: Exists, effect: NoSchedule}
      containers:
      - name: client
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command:
        - sh
        - -c
        - 'while true; do date; nslookup web.dns-lab.svc.cluster.local || echo "ERROR: lookup of web.dns-lab.svc.cluster.local failed"; sleep 10; done'
YAML
# Break DNS: no CoreDNS pods, and the kube-dns Service selects a label no pod has.
k -n kube-system scale deployment coredns --replicas=0 >/dev/null || exit 1
k -n kube-system patch service kube-dns --type=json -p '[{"op":"replace","path":"/spec/selector","value":{"k8s-app":"core-dns"}}]' >/dev/null || exit 1
for _ in $(seq 1 30); do
  left=$(k -n kube-system get pods -l k8s-app=kube-dns -o name 2>/dev/null | grep -c .)
  [ "$left" = 0 ] && break
  sleep 2
done
k -n "$ns" rollout status deployment/web --timeout=90s >/dev/null 2>&1 || true
exit 0
