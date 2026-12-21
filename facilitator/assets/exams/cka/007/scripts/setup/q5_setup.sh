#!/usr/bin/env bash
set -u
ctx=cka-c3
ns=svc-lab
good=/var/lib/kube-proxy/config.conf
bad=/var/lib/kube-proxy/kube-proxy.conf
nodes='cka-c3-control-plane cka-c3-control-plane3'
k() { kubectl --context "$ctx" --request-timeout=15s "$@"; }
# Index of the --config argument in the kube-proxy container command.
cfg_index() { k -n kube-system get ds kube-proxy -o jsonpath='{range .spec.template.spec.containers[0].command[*]}{@}{"\n"}{end}' | grep -n -- '^--config=' | head -n 1 | cut -d: -f1; }
set_config() {
  local i
  i=$(cfg_index)
  [ -n "$i" ] || { echo 'kube-proxy DaemonSet has no --config argument' >&2; return 1; }
  i=$((i - 1))
  [ "$(k -n kube-system get ds kube-proxy -o jsonpath="{.spec.template.spec.containers[0].command[$i]}")" = "--config=$1" ] && return 0
  k -n kube-system patch ds kube-proxy --type=json -p "[{\"op\":\"replace\",\"path\":\"/spec/template/spec/containers/0/command/$i\",\"value\":\"--config=$1\"}]" >/dev/null
}
# One line per kube-proxy pod on a node: "<name> <--config arg> <Ready status>" (terminating pods are skipped).
pods_on() {
  k -n kube-system get pods -l k8s-app=kube-proxy --field-selector "spec.nodeName=$1" \
    -o jsonpath='{range .items[*]}{.metadata.name} {.metadata.deletionTimestamp} {.spec.containers[0].command} {.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | awk 'NF {name=$1; cfg="none"; for (i=2;i<=NF;i++) if (match($i, /--config=[^",]*/)) cfg=substr($i, RSTART+9, RLENGTH-9); ready=$NF; if ($2 ~ /^20[0-9][0-9]-/) next; print name, cfg, ready}'
}
# 1) Restore kube-proxy and wait until it is Ready on cka-c3-control-plane and cka-c3-control-plane3.
set_config "$good" || exit 1
for _ in $(seq 1 40); do
  ok=1
  for n in $nodes; do
    p=$(pods_on "$n")
    if ! printf '%s\n' "$p" | grep -q " $good True$"; then
      ok=0
      printf '%s\n' "$p" | awk -v g="$good" 'NF && $2 != g {print $1}' | while read -r name; do
        k -n kube-system delete pod "$name" --wait=false >/dev/null 2>&1
      done
    fi
  done
  [ "$ok" = 1 ] && break
  sleep 3
done
[ "$ok" = 1 ] || { echo 'kube-proxy did not become Ready on the control planes' >&2; exit 1; }
# 2) Remove the workload and let the healthy kube-proxy delete its rules.
k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
kubectl --context "$ctx" -n "$ns" delete service orders --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1
kubectl --context "$ctx" -n "$ns" delete deployment orders --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1
sleep 5
# 3) Break kube-proxy: point --config at a file that is not in the ConfigMap; replace the pods on the two control planes.
set_config "$bad" || exit 1
for _ in $(seq 1 40); do
  ok=1
  for n in $nodes; do
    p=$(pods_on "$n")
    if printf '%s\n' "$p" | grep -q ' True$' || ! printf '%s\n' "$p" | grep -q " $bad "; then
      ok=0
      printf '%s\n' "$p" | awk -v b="$bad" 'NF && $2 != b {print $1}' | while read -r name; do
        k -n kube-system delete pod "$name" --wait=false >/dev/null 2>&1
      done
    fi
  done
  [ "$ok" = 1 ] && break
  sleep 3
done
[ "$ok" = 1 ] || { echo 'kube-proxy pods on the control planes did not fail' >&2; exit 1; }
# 4) Only now create the workload, so no node has rules for it.
k apply -f - >/dev/null <<'YAML' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: orders
  namespace: svc-lab
  labels:
    app: orders
spec:
  replicas: 2
  selector:
    matchLabels:
      app: orders
  template:
    metadata:
      labels:
        app: orders
    spec:
      affinity:
        nodeAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
            nodeSelectorTerms:
            - matchExpressions:
              - key: kubernetes.io/hostname
                operator: In
                values: ["cka-c3-control-plane", "cka-c3-control-plane3"]
      tolerations:
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
      containers:
      - name: nginx
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
---
apiVersion: v1
kind: Service
metadata:
  name: orders
  namespace: svc-lab
spec:
  type: NodePort
  selector:
    app: orders
  ports:
  - name: http
    port: 80
    targetPort: 80
    nodePort: 30090
YAML
kubectl --context "$ctx" -n "$ns" rollout status deployment/orders --timeout=150s >/dev/null 2>&1 || { echo 'Deployment svc-lab/orders is not available' >&2; exit 1; }
duid=$(k -n "$ns" get deployment orders -o jsonpath='{.metadata.uid}')
suid=$(k -n "$ns" get service orders -o jsonpath='{.metadata.uid}')
[ -n "$duid" ] && [ -n "$suid" ] || exit 1
k -n kube-system create configmap ckx-q5 --from-literal=deployment="$duid" --from-literal=service="$suid" --dry-run=client -o yaml \
  | k apply -f - >/dev/null || exit 1
exit 0
