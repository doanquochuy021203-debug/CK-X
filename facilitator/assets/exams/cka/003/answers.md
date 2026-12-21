# CKA-003: Troubleshooting & Cluster Ops — Answer Guide

> All commands assume `KUBECONFIG=/home/candidate/.kube/kubeconfig` on the k3d cluster (`--context k3d-cluster`, created by `env-setup` with default `CLUSTER_NAME=cluster`).

## Question 1: Fix pod CrashLoopBackOff (wrong command)

**Namespace:** `troubleshoot-crash`

### Root Cause
Pod `crash-pod` runs `command: ["/bin/sh", "-c", "exit 1"]` and enters `CrashLoopBackOff`. Delete and recreate it with `nginx:1.25` and no command override.

### Solution

```bash
kubectl delete pod crash-pod -n troubleshoot-crash
kubectl run crash-pod --image=nginx:1.25 -n troubleshoot-crash
kubectl get pod crash-pod -n troubleshoot-crash
```

---

## Question 2: Fix pod ImagePullBackOff (wrong image tag)

**Namespace:** `troubleshoot-image`

### Root Cause
Deployment `broken-deploy` references a non-existent tag (`nginx:99.99`).

### Solution

```bash
kubectl set image deployment/broken-deploy nginx=nginx:1.25 -n troubleshoot-image
kubectl rollout status deployment/broken-deploy -n troubleshoot-image
kubectl get pods -n troubleshoot-image
```

---

## Question 3: Fix Service selector

**Namespace:** `troubleshoot-svc`

### Root Cause
Service `web-svc` selects `app: wrong-label`, while `web-deploy` pods have label `app: web-backend`.

### Solution

```bash
kubectl patch service web-svc -n troubleshoot-svc --type merge \
  -p '{"spec":{"selector":{"app":"web-backend"}}}'

# Verify endpoints and connectivity
kubectl get endpoints web-svc -n troubleshoot-svc
SVC_IP=$(kubectl get svc web-svc -n troubleshoot-svc -o jsonpath='{.spec.clusterIP}')
kubectl run q3-verify -n troubleshoot-svc --rm -i --restart=Never \
  --image=curlimages/curl:8.12.1 --command -- \
  curl --fail --silent --max-time 5 http://$SVC_IP/
```

Validation checks non-empty endpoints (`q3_s1`) and curls the `web-svc` ClusterIP (read from the Service) from a temporary pod (`q3_s2`), then cleans up the pod. The ClusterIP is used instead of the DNS name so this check does not depend on CoreDNS (Q5).

---

## Question 4: Fix ResourceQuota

**Namespace:** `troubleshoot-quota`

### Root Cause
`tight-quota` caps `pods: 1`, `requests.cpu: 100m`, `requests.memory: 100Mi`, `limits.cpu: 200m`, and `limits.memory: 200Mi`, while each `quota-deploy` pod requests `200m` CPU / `200Mi` memory and limits `500m` CPU / `500Mi` memory. Both requests AND limits must be raised so pods can be admitted.

### Solution

```bash
kubectl patch resourcequota tight-quota -n troubleshoot-quota --type merge -p '{
  "spec": {
    "hard": {
      "pods": "4",
      "requests.cpu": "2",
      "requests.memory": "4Gi",
      "limits.cpu": "2",
      "limits.memory": "2Gi"
    }
  }
}'

# Wait for quota-deploy pods to start (recreate rollout if needed)
kubectl rollout restart deployment/quota-deploy -n troubleshoot-quota
kubectl get pods -n troubleshoot-quota
kubectl get resourcequota tight-quota -n troubleshoot-quota
```

Validation checks at least 1 `Running` pod (`q4_s1`) and `pods >= 4`, `requests.cpu >= 2 (2000m)`, `requests.memory >= 4Gi (4096Mi)` (`q4_s2`).

---

## Question 5: Restore CoreDNS

**Namespace:** `kube-system`

### Root Cause
`q5_setup.sh` overwrites `Corefile` in ConfigMap `coredns` with `INVALID_PLUGIN_SYNTAX_HERE` and removes the `kubernetes cluster.local in-addr.arpa ip6.arpa` plugin.

### Solution

```bash
kubectl patch configmap coredns -n kube-system --type merge -p '{
  "data": {
    "Corefile": ".:53 {\n    errors\n    health\n    ready\n    kubernetes cluster.local in-addr.arpa ip6.arpa {\n      pods insecure\n      fallthrough in-addr.arpa ip6.arpa\n    }\n    hosts /etc/coredns/NodeHosts {\n      ttl 60\n      reload 15s\n      fallthrough\n    }\n    prometheus :9153\n    forward . /etc/resolv.conf\n    cache 30\n    loop\n    reload\n    loadbalance\n}\n"
  }
}'

kubectl rollout restart deployment/coredns -n kube-system

# Wait for CoreDNS readiness (bounded loop)
for i in $(seq 1 45); do
  READY=$(kubectl get deployment coredns -n kube-system -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
  DESIRED=$(kubectl get deployment coredns -n kube-system -o jsonpath='{.spec.replicas}' 2>/dev/null)
  [ -n "$READY" ] && [ "$READY" = "$DESIRED" ] && break
  sleep 2
done

# Verify real DNS resolution
kubectl run q5-verify -n default --rm -i --restart=Never \
  --image=busybox:1.36 --command -- nslookup kubernetes.default.svc.cluster.local
```

Validation checks CoreDNS has at least 1 `Ready` pod (`q5_s1`) and runs `nslookup kubernetes.default.svc.cluster.local` from a temporary pod (`q5_s2`).

---

## Question 6: Fix pod OOMKilled (memory limit too low)

**Namespace:** `troubleshoot-oom`

### Root Cause
Pod `oom-pod` has a `2Mi` memory limit and gets `OOMKilled`. Delete and recreate it with `64Mi` request and `128Mi` limit.

### Solution

```bash
kubectl delete pod oom-pod -n troubleshoot-oom

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: oom-pod
  namespace: troubleshoot-oom
spec:
  containers:
  - name: oom-container
    image: nginx:1.25
    resources:
      requests:
        memory: "64Mi"
      limits:
        memory: "128Mi"
EOF

kubectl get pod oom-pod -n troubleshoot-oom
```

---

## Question 7: Fix CreateContainerConfigError (wrong ConfigMap key + missing Secret)

**Namespace:** `troubleshoot-cm`

### Root Cause
Deployment `cfg-app` reads env `APP_MODE` from ConfigMap `app-config` key `app-mode`, but the ConfigMap only has the key `app.mode`. It also reads `API_TOKEN` from Secret `app-secret`, which does not exist. Either missing reference puts the container in `CreateContainerConfigError`.

### Solution

```bash
# 1. Create the missing Secret
kubectl create secret generic app-secret -n troubleshoot-cm --from-literal=API_TOKEN=ckx-token-ok

# 2. Fix the wrong ConfigMap key reference (app-mode -> app.mode)
kubectl patch deployment cfg-app -n troubleshoot-cm --type json \
  -p '[{"op":"replace","path":"/spec/template/spec/containers/0/env/0/valueFrom/configMapKeyRef/key","value":"app.mode"}]'

# 3. Wait for the pod to become Ready
kubectl rollout status deployment/cfg-app -n troubleshoot-cm --timeout=90s
kubectl get pods -n troubleshoot-cm -l app=cfg-app

# 4. Verify the HTTP response from the Service ClusterIP
SVC_IP=$(kubectl get svc cfg-svc -n troubleshoot-cm -o jsonpath='{.spec.clusterIP}')
kubectl run q7-verify -n troubleshoot-cm --rm -i --restart=Never \
  --image=busybox:1.35 --command -- sh -c "wget -T 5 -qO- http://$SVC_IP/"
```

The container writes `mode=serving token=ckx-token-ok` to `/www/index.html` and serves it with `httpd`. An alternative fix for step 2 is adding the key `app-mode` to ConfigMap `app-config` (`kubectl patch configmap app-config -n troubleshoot-cm --type merge -p '{"data":{"app-mode":"serving"}}'`).

Validation checks that all `cfg-app` pods are Ready within about 60s (`q7_s1`), then that Secret `app-secret` has `API_TOKEN=ckx-token-ok` and a temporary `busybox:1.35` pod gets a body containing `ckx-token-ok` from the `cfg-svc` ClusterIP (`q7_s2`). The ClusterIP is used instead of a DNS name so this check does not depend on CoreDNS (Q5).

---

## Question 8: Create kubeconfig for dev-user

**Output file:** `/tmp/exam/dev-user.kubeconfig`

### Solution
`env-setup` defaults `CLUSTER_NAME=cluster`, so k3d creates context and cluster entry `k3d-cluster` in `/home/candidate/.kube/kubeconfig`. Preserve its server and CA data, create user `dev-user`, set context `dev-user-context`, and select it as `current-context`:

```bash
SOURCE=/home/candidate/.kube/kubeconfig
CLUSTER_SERVER=$(kubectl --context k3d-cluster config view --raw --kubeconfig="$SOURCE" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.server}')
CA_DATA=$(kubectl --context k3d-cluster config view --raw --kubeconfig="$SOURCE" -o jsonpath='{.clusters[?(@.name=="k3d-cluster")].cluster.certificate-authority-data}')
CLIENT_CERT=$(kubectl --context k3d-cluster config view --raw --kubeconfig="$SOURCE" -o jsonpath='{.users[0].user.client-certificate-data}')
CLIENT_KEY=$(kubectl --context k3d-cluster config view --raw --kubeconfig="$SOURCE" -o jsonpath='{.users[0].user.client-key-data}')

mkdir -p /tmp/exam
cat > /tmp/exam/dev-user.kubeconfig <<EOF
apiVersion: v1
kind: Config
clusters:
- name: k3d-cluster
  cluster:
    server: ${CLUSTER_SERVER}
    certificate-authority-data: ${CA_DATA}
contexts:
- name: dev-user-context
  context:
    cluster: k3d-cluster
    user: dev-user
current-context: dev-user-context
users:
- name: dev-user
  user:
    client-certificate-data: ${CLIENT_CERT}
    client-key-data: ${CLIENT_KEY}
EOF

# Verify
kubectl config view --kubeconfig=/tmp/exam/dev-user.kubeconfig
```

Validation checks that `/tmp/exam/dev-user.kubeconfig` exists (`q8_s1`), matches source `k3d-cluster` name/server/CA, has `current-context: dev-user-context`, and contains `client-certificate-data` and `client-key-data` for `dev-user` (`q8_s2`).

---

## Question 9: ClusterRole + ClusterRoleBinding for node viewer

**Scope:** Cluster-scoped

### Solution

```bash
kubectl create clusterrole node-viewer \
  --verb=get,list,watch \
  --resource=nodes

kubectl create clusterrolebinding node-viewer-binding \
  --clusterrole=node-viewer \
  --user=node-reader

kubectl auth can-i list nodes --as=node-reader
```

---

## Question 10: ServiceAccount bound to sa-node-viewer

**Namespace:** `rbac-sa`

### Root Cause / Setup Note
The built-in `view` ClusterRole cannot read `nodes`. Setup creates a dedicated ClusterRole `sa-node-viewer` (`get`, `list`, `watch` on `nodes`) so it does not collide with Q9's `node-viewer`.

### Solution

```bash
kubectl create namespace rbac-sa --dry-run=client -o yaml | kubectl apply -f -
kubectl create serviceaccount cluster-reader-sa -n rbac-sa
kubectl create clusterrolebinding cluster-reader-sa-binding \
  --clusterrole=sa-node-viewer \
  --serviceaccount=rbac-sa:cluster-reader-sa

# Verify effective permission
kubectl auth can-i list nodes --as=system:serviceaccount:rbac-sa:cluster-reader-sa
```

Validation checks the ServiceAccount (`q10_s1`), verifies `roleRef.name == sa-node-viewer` and subject `ServiceAccount/cluster-reader-sa/rbac-sa`, and checks `kubectl auth can-i list nodes --as=system:serviceaccount:rbac-sa:cluster-reader-sa` returns `yes` (`q10_s2`).

---

## Question 11: Pod Security Admission

**Namespace:** `secure-ns`

### Solution

```bash
kubectl create namespace secure-ns --dry-run=client -o yaml | kubectl apply -f -
kubectl label namespace secure-ns \
  pod-security.kubernetes.io/enforce=baseline \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted \
  --overwrite

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: security-pod
  namespace: secure-ns
spec:
  hostNetwork: false
  hostPID: false
  containers:
  - name: nginx
    image: nginx:1.25
    securityContext:
      privileged: false
EOF

kubectl get pod security-pod -n secure-ns
```

Validation verifies all three PSA labels (`q11_s1`), and checks `security-pod` is `Running` with `privileged != true`, `hostNetwork != true`, and `hostPID != true` (`q11_s2`).

---

## Question 12: Path-based Ingress routing (Traefik)

**Namespace:** `ingress-ns`

### Solution
Setup provisions `app1-deploy`/`app1-svc` (serving `app1-ok` at `/app1/`) and `app2-deploy`/`app2-svc` (serving `app2-ok` at `/app2/`).

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: multi-path-ingress
  namespace: ingress-ns
spec:
  ingressClassName: traefik
  rules:
  - host: exam.local
    http:
      paths:
      - path: /app1
        pathType: Prefix
        backend:
          service:
            name: app1-svc
            port:
              number: 80
      - path: /app2
        pathType: Prefix
        backend:
          service:
            name: app2-svc
            port:
              number: 80
EOF

# Verify via Traefik Service ClusterIP (read from kube-system)
TRAEFIK_IP=$(kubectl get svc traefik -n kube-system -o jsonpath='{.spec.clusterIP}')
kubectl run q12-verify -n ingress-ns --rm -i --restart=Never \
  --image=curlimages/curl:8.12.1 --command -- \
  sh -c "curl -fsS -H 'Host: exam.local' http://$TRAEFIK_IP/app1/ && curl -fsS -H 'Host: exam.local' http://$TRAEFIK_IP/app2/"
```

Validation checks the Ingress exists with `ingressClassName: traefik` (`q12_s1`) and sends real HTTP requests to the Traefik Service ClusterIP with `Host: exam.local` verifying `app1-ok` and `app2-ok` responses (`q12_s2`). The ClusterIP is used instead of a DNS name so this check does not depend on CoreDNS (Q5).

---

## Question 13: Fix NetworkPolicy

**Namespace:** `netpol-ns`

### Root Cause
`broken-netpol` has `ingress: []`, blocking all ingress traffic to `app: frontend` pods. Update it in place to allow ingress only from pods labeled `app: backend` in the same namespace.

### Solution

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: broken-netpol
  namespace: netpol-ns
spec:
  podSelector:
    matchLabels:
      app: frontend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: backend
EOF

kubectl describe networkpolicy broken-netpol -n netpol-ns
```

Validation checks `broken-netpol` has non-empty ingress `from` rules (`q13_s1`), then runs live HTTP probes (`q13_s2`): a temporary pod labeled `app=backend` MUST reach `frontend`, and a temporary pod labeled `app=other` MUST be blocked.

---

## Question 14: Expose LoadBalancer service

**Namespace:** `lb-ns`

### Solution

```bash
kubectl expose deployment lb-deploy \
  --name=lb-service \
  --type=LoadBalancer \
  --port=80 \
  --target-port=80 \
  -n lb-ns

kubectl get svc lb-service -n lb-ns
```

`<pending>` for `EXTERNAL-IP` is accepted in this lab environment.

---

## Question 15: Pod dnsPolicy and dnsConfig for in-cluster DNS

**Namespace:** `dns-config-ns`

### Root Cause
Pod `dns-client` uses `dnsPolicy: None` with a wrong nameserver (`10.255.255.10`) and a wrong search domain, so `web-svc` cannot be resolved. `dnsPolicy` is immutable on a running Pod, so the Pod must be deleted and recreated. This question does not change CoreDNS or anything in `kube-system`; it only reads the `kube-dns` Service ClusterIP.

### Solution

```bash
# Read the kube-dns ClusterIP (read only)
KDNS=$(kubectl get svc kube-dns -n kube-system -o jsonpath='{.spec.clusterIP}')

# Recreate the Pod with the correct dnsPolicy/dnsConfig
kubectl delete pod dns-client -n dns-config-ns --ignore-not-found=true --wait=true
kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: dns-client
  namespace: dns-config-ns
spec:
  dnsPolicy: None
  dnsConfig:
    nameservers:
    - ${KDNS}
    searches:
    - dns-config-ns.svc.cluster.local
    - svc.cluster.local
    - cluster.local
    options:
    - name: ndots
      value: "2"
  containers:
  - name: client
    image: busybox:1.35
    command: ["sleep", "3600"]
EOF

# Verify
kubectl wait --for=condition=Ready pod/dns-client -n dns-config-ns --timeout=90s
kubectl exec -n dns-config-ns dns-client -- cat /etc/resolv.conf
kubectl exec -n dns-config-ns dns-client -- nslookup web-svc
```

Validation checks that `dns-client` is Ready, that `dnsPolicy` is `None`, that `/etc/resolv.conf` lists `nameserver <kube-dns ClusterIP>`, `search dns-config-ns.svc.cluster.local svc.cluster.local cluster.local`, and `options ndots:2`, and that `nslookup web-svc` returns the `web-svc` ClusterIP (`q15_s1`).

> Dependency note: `nslookup web-svc` goes through CoreDNS. If Q5 has not been fixed, this check fails for reasons outside Q15.

---

## Question 16: DaemonSet on all nodes (with agent taint)

**Namespace:** `default`

### Setup Note
`k3d` control-plane node (`k3d-cluster-server-0`) is not tainted by default. `q16_setup.sh` taints `k3d-cluster-agent-0` with `ckx-q16=monitoring:NoSchedule` so the DaemonSet must include the matching toleration to run on all nodes.

### Solution

```bash
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: monitoring-agent
  namespace: default
spec:
  selector:
    matchLabels:
      app: monitoring-agent
  template:
    metadata:
      labels:
        app: monitoring-agent
    spec:
      tolerations:
      - key: ckx-q16
        operator: Equal
        value: monitoring
        effect: NoSchedule
      containers:
      - name: monitor
        image: busybox:1.35
        command: ["/bin/sh", "-c", "while true; do echo monitoring; sleep 30; done"]
EOF

# Verify desired and ready counts equal total node count
kubectl get nodes
kubectl get ds monitoring-agent -n default
```

Validation checks existence and `busybox:1.35` image (`q16_s1`), `desiredNumberScheduled == numberReady == node count` (`q16_s2`), and the `ckx-q16=monitoring:NoSchedule` toleration (`q16_s3`).

---

## Question 17: PodDisruptionBudget for deployment

**Namespace:** `pdb-ns`

### Solution

```bash
kubectl apply -f - <<'EOF'
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: web-pdb
  namespace: pdb-ns
spec:
  minAvailable: 2
  selector:
    matchLabels:
      app: web-app
EOF

kubectl get pdb web-pdb -n pdb-ns
kubectl describe pdb web-pdb -n pdb-ns
```

---

## Question 18: Rollback stuck deployment

**Namespace:** `rollout-ns`

### Solution

```bash
kubectl rollout undo deployment/stuck-deploy -n rollout-ns

# Bounded wait loop (avoid set -e with short rollout status timeout)
ok=0
for i in $(seq 1 90); do
  READY=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
  AVAIL=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.availableReplicas}' 2>/dev/null)
  UPD=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.updatedReplicas}' 2>/dev/null)
  UNAVAIL=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.status.unavailableReplicas}' 2>/dev/null)
  if [ "$READY" = "2" ] && [ "$AVAIL" = "2" ] && [ "$UPD" = "2" ] && { [ -z "$UNAVAIL" ] || [ "$UNAVAIL" = "0" ]; }; then
    ok=1
    break
  fi
  sleep 2
done
[ "$ok" = "1" ] || { echo "Rollback has not completed cleanly"; exit 1; }

kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
```

Validation checks all 2 replicas are updated, ready, and available with no unavailable replicas (`q18_s1`), and that the image is back to `nginx:1.25` (`q18_s2`).

---

## Question 19: Retain PV, PVC, and Pod

**Namespace:** `storage-retain`

### Solution
Because `setup` runs on the jumphost rather than on the Kubernetes node, specify `hostPath.type: DirectoryOrCreate` so kubelet creates `/tmp/retain-pv-data` on the scheduled k3d node.

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolume
metadata:
  name: retain-pv
spec:
  capacity:
    storage: 500Mi
  accessModes:
  - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath:
    path: /tmp/retain-pv-data
    type: DirectoryOrCreate
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: retain-pvc
  namespace: storage-retain
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: manual
  resources:
    requests:
      storage: 500Mi
---
apiVersion: v1
kind: Pod
metadata:
  name: retain-pod
  namespace: storage-retain
spec:
  volumes:
  - name: retain-storage
    persistentVolumeClaim:
      claimName: retain-pvc
  containers:
  - name: nginx
    image: nginx:1.25
    volumeMounts:
    - name: retain-storage
      mountPath: /data
EOF

kubectl get pv retain-pv
kubectl get pvc retain-pvc -n storage-retain
kubectl get pod retain-pod -n storage-retain
```

Validation checks `retain-pv` has `Retain` reclaim policy (`q19_s1`), `retain-pvc` is `Bound` to `retain-pv` (`q19_s2`), and `retain-pod` is `Running` with `retain-pvc` mounted at `/data` (any volume name works) (`q19_s3`).

---

## Question 20: Resize bound PVC

**Namespace:** `storage-expand`

### Setup Note
`q20_setup.sh` creates StorageClass `expandable-sc` (`rancher.io/local-path`, `WaitForFirstConsumer`, `allowVolumeExpansion: false`), PVC `expand-pvc` (`1Gi`), and consumer pod `expand-consumer` so the PVC binds before resizing.

### Solution
Enable `allowVolumeExpansion` on the StorageClass **first**, then patch the PVC request to `2Gi`:

```bash
# 1. Enable volume expansion on StorageClass expandable-sc
kubectl patch storageclass expandable-sc -p '{"allowVolumeExpansion": true}'

# 2. Expand the bound PVC from 1Gi to 2Gi
kubectl patch pvc expand-pvc -n storage-expand \
  -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'

# 3. Verify at API level
kubectl get storageclass expandable-sc -o jsonpath='{.allowVolumeExpansion}'; echo
kubectl get pvc expand-pvc -n storage-expand -o jsonpath='{.status.phase} {.spec.resources.requests.storage}'; echo
```

Grading is API-level: `expandable-sc` has `allowVolumeExpansion: true` (`q20_s1`), and `expand-pvc` remains `Bound` with `spec.resources.requests.storage == 2Gi` (`q20_s2`). `rancher.io/local-path` does not guarantee physical disk resize.
