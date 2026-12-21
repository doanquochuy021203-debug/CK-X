#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=payments
node=cka-c1-worker2
k() { kubectl --context "$ctx" "$@"; }
mkdir -p /home/candidate/exam/9
# worker2 is reserved for payments: the NoExecute taint evicts every pod that does not tolerate it
# (DaemonSets such as calico-node and kube-proxy tolerate everything). No other cka-006 question uses worker2.
k uncordon "$node" || exit 1
k taint node "$node" dedicated=payments:NoExecute --overwrite || exit 1
k create namespace "$ns" --dry-run=client -o yaml | k apply -f - || exit 1
# Recreate the Deployment so every candidate change (replicas, affinity, ...) is reset.
k -n "$ns" delete deployment payments --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
cat <<'YAML' | k apply -f - || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: payments
  namespace: payments
  labels: {app: payments}
spec:
  replicas: 2
  selector:
    matchLabels: {app: payments}
  template:
    metadata:
      labels: {app: payments}
    spec:
      terminationGracePeriodSeconds: 5
      tolerations:
      - key: dedicated
        operator: Equal
        value: payments
        effect: NoExecute
      affinity:
        nodeAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
          - weight: 100
            preference:
              matchExpressions:
              - key: kubernetes.io/hostname
                operator: In
                values: [cka-c1-worker2]
      containers:
      - name: api
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet: {path: /, port: 80}
          periodSeconds: 3
        resources:
          requests: {cpu: 10m, memory: 16Mi}
YAML
# PDB: keep it (and its uid) if it is the one setup created and unchanged; otherwise recreate it and store the new uid.
stored=$(k -n kube-system get configmap ckx-q9 -o jsonpath='{.data.pdbUid}' 2>/dev/null)
cur=$(k -n "$ns" get pdb payments-pdb -o json 2>/dev/null | jq -r 'select(.spec.minAvailable == 2 and .spec.maxUnavailable == null
  and .spec.selector == {"matchLabels": {"app": "payments"}}) | .metadata.uid' 2>/dev/null)
if [ -z "$cur" ] || [ -z "$stored" ] || [ "$cur" != "$stored" ]; then
  k -n "$ns" delete pdb payments-pdb --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
  cat <<'YAML' | k apply -f - || exit 1
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: payments-pdb
  namespace: payments
spec:
  minAvailable: 2
  selector:
    matchLabels: {app: payments}
YAML
  uid=$(k -n "$ns" get pdb payments-pdb -o jsonpath='{.metadata.uid}') || exit 1
  [ -n "$uid" ] || exit 1
  k -n kube-system create configmap ckx-q9 --from-literal=pdbUid="$uid" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
fi
# The drain must be blocked: at least one payments pod has to run on worker2 (preferred affinity is only a preference).
on_node() {
  k -n "$ns" get pods -l app=payments -o jsonpath='{range .items[*]}{.metadata.name} {.spec.nodeName} {.metadata.deletionTimestamp}{"\n"}{end}' 2>/dev/null
}
for _ in 1 2 3 4 5; do
  k -n "$ns" rollout status deployment/payments --timeout=90s >/dev/null 2>&1 || true
  if on_node | awk -v n="$node" '$2 == n && NF == 2' | grep -q .; then break; fi
  on_node | awk -v n="$node" '$2 != n && NF == 2 {print $1}' | head -n1 | while read -r p; do
    k -n "$ns" delete pod "$p" --wait=true >/dev/null 2>&1
  done
done
k -n "$ns" rollout status deployment/payments --timeout=90s >/dev/null 2>&1 || echo "warning: payments not rolled out" >&2
on_node | awk -v n="$node" '$2 == n && NF == 2' | grep -q . || echo "warning: no payments pod on $node, drain is not blocked" >&2
exit 0
