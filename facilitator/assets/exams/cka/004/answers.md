# CKA Practice Lab - Security & Networking (cka-004) — Lời giải

## Q1: ClusterRole + ClusterRoleBinding (node/namespace/pod viewer)

```bash
# Tạo ClusterRole resource-viewer
kubectl create clusterrole resource-viewer \
  --verb=get,list,watch \
  --resource=nodes,namespaces,pods

# Tạo ClusterRoleBinding
kubectl create clusterrolebinding resource-viewer-binding \
  --clusterrole=resource-viewer \
  --user=cluster-viewer

# Kiểm tra
kubectl auth can-i list nodes --as=cluster-viewer
```

---

## Q2: ClusterRole Aggregation

```yaml
# combined-reader-clusterrole.yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: combined-reader
aggregationRule:
  clusterRoleSelectors:
  - matchLabels:
      rbac.example.com/aggregate-to-combined: "true"
rules: []
```

```bash
kubectl apply -f combined-reader-clusterrole.yaml

# Kiểm tra quyền được merge
kubectl get clusterrole combined-reader -o yaml
```

---

## Q3: TLS Secret từ openssl

```bash
# Tạo thư mục
mkdir -p /tmp/exam

# Tạo self-signed cert
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/exam/tls.key \
  -out /tmp/exam/tls.crt \
  -subj "/CN=exam.local/O=exam"

# Tạo namespace nếu chưa có
kubectl create namespace tls-ns --dry-run=client -o yaml | kubectl apply -f -

# Tạo TLS Secret
kubectl create secret tls exam-tls \
  --cert=/tmp/exam/tls.crt \
  --key=/tmp/exam/tls.key \
  -n tls-ns

# Kiểm tra
kubectl get secret exam-tls -n tls-ns
```

---

## Q4: Mount TLS Secret vào Pod

Secret `pod-tls` đã được tạo sẵn trong `tls-ns` bởi setup.

```yaml
# tls-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: tls-pod
  namespace: tls-ns
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    volumeMounts:
    - name: tls-certs
      mountPath: /etc/tls
      readOnly: true
  volumes:
  - name: tls-certs
    secret:
      secretName: pod-tls
```

```bash
kubectl apply -f tls-pod.yaml
kubectl get pod tls-pod -n tls-ns
```

---

## Q5: ServiceAccount + Role + RoleBinding + Pod

```bash
# Tạo namespace
kubectl create namespace sa-rbac-ns --dry-run=client -o yaml | kubectl apply -f -

# Tạo ServiceAccount
kubectl create serviceaccount app-reader-sa -n sa-rbac-ns

# Tạo Role
kubectl create role configmap-reader \
  --verb=get,list,watch \
  --resource=configmaps \
  -n sa-rbac-ns

# Tạo RoleBinding
kubectl create rolebinding app-reader-binding \
  --role=configmap-reader \
  --serviceaccount=sa-rbac-ns:app-reader-sa \
  -n sa-rbac-ns
```

```yaml
# sa-test-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: sa-test-pod
  namespace: sa-rbac-ns
spec:
  serviceAccountName: app-reader-sa
  containers:
  - name: nginx
    image: nginx:1.25
```

```bash
kubectl apply -f sa-test-pod.yaml
```

---

## Q6: Ingress với TLS Termination (Traefik)

```yaml
# secure-ingress.yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: secure-ingress
  namespace: ingress-tls-ns
spec:
  ingressClassName: traefik
  tls:
  - hosts:
    - secure.exam.local
    secretName: ingress-tls-secret
  rules:
  - host: secure.exam.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: secure-app-svc
            port:
              number: 80
```

```bash
kubectl apply -f secure-ingress.yaml
kubectl get ingress secure-ingress -n ingress-tls-ns
```

---

## Q7: NetworkPolicy Namespace Isolation

```yaml
# ns-isolation-policy.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: ns-isolation-policy
  namespace: netpol-isolation-ns
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: netpol-isolation-ns
```

```bash
kubectl apply -f ns-isolation-policy.yaml
```

---

## Q8: ExternalName Service

```yaml
# external-db-svc.yaml
apiVersion: v1
kind: Service
metadata:
  name: external-db-svc
  namespace: external-ns
spec:
  type: ExternalName
  externalName: db.example.com
  ports:
  - port: 5432
    protocol: TCP
```

```bash
kubectl apply -f external-db-svc.yaml
kubectl get svc external-db-svc -n external-ns
```

---

## Q9: Pod-to-pod Connectivity Test

Service `backend-svc` đang là headless (`clusterIP: None`). Xóa và tạo lại thành ClusterIP thường (`clusterIP` là immutable nên phải xóa trước):

```bash
kubectl delete service backend-svc -n connectivity-ns
```

```yaml
# backend-svc.yaml
apiVersion: v1
kind: Service
metadata:
  name: backend-svc
  namespace: connectivity-ns
spec:
  selector:
    app: backend-app
  ports:
  - port: 8080
    targetPort: 80
```

```bash
kubectl apply -f backend-svc.yaml
```

```yaml
# connectivity-test.yaml
apiVersion: v1
kind: Pod
metadata:
  name: connectivity-test
  namespace: connectivity-ns
spec:
  containers:
  - name: tester
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "wget -qO- http://backend-svc:8080 && sleep 3600"
```

```bash
kubectl apply -f connectivity-test.yaml

# Kiểm tra ClusterIP không phải None
kubectl get svc backend-svc -n connectivity-ns
```

---

## Q10: Secret Opaque + Env + Volume Mount

```bash
# Tạo Secret
kubectl create secret generic app-credentials \
  --from-literal=username=admin \
  --from-literal=password='S3cur3P@ss' \
  --from-literal=api-key=abc123xyz \
  -n secret-ns
```

```yaml
# secret-consumer.yaml
apiVersion: v1
kind: Pod
metadata:
  name: secret-consumer
  namespace: secret-ns
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    env:
    - name: APP_USER
      valueFrom:
        secretKeyRef:
          name: app-credentials
          key: username
    - name: APP_PASS
      valueFrom:
        secretKeyRef:
          name: app-credentials
          key: password
    volumeMounts:
    - name: credentials-vol
      mountPath: /etc/credentials
  volumes:
  - name: credentials-vol
    secret:
      secretName: app-credentials
```

```bash
kubectl apply -f secret-consumer.yaml
```

---

## Q11: Init Container + emptyDir

```yaml
# init-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: init-pod
  namespace: init-ns
spec:
  initContainers:
  - name: init-writer
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "echo 'initialized' > /init-data/status.txt"
    volumeMounts:
    - name: shared-data
      mountPath: /init-data
  containers:
  - name: app
    image: nginx:1.25
    volumeMounts:
    - name: shared-data
      mountPath: /app-data
  volumes:
  - name: shared-data
    emptyDir: {}
```

```bash
kubectl apply -f init-pod.yaml
kubectl get pod init-pod -n init-ns
```

---

## Q12: Sidecar Log Collector

```yaml
# sidecar-pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: sidecar-pod
  namespace: sidecar-ns
spec:
  containers:
  - name: app
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "while true; do echo \"$(date) app log\" >> /var/log/app.log; sleep 5; done"
    volumeMounts:
    - name: log-vol
      mountPath: /var/log
  - name: log-collector
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "tail -f /var/log/app.log"
    volumeMounts:
    - name: log-vol
      mountPath: /var/log
  volumes:
  - name: log-vol
    emptyDir: {}
```

```bash
kubectl apply -f sidecar-pod.yaml
kubectl get pod sidecar-pod -n sidecar-ns
```

---

## Q13: Fix RBAC 403 - Pod không thể list ConfigMap

```bash
# Tạo Role
kubectl create role configmap-list-role \
  --verb=get,list,watch \
  --resource=configmaps \
  -n rbac-fix-ns

# Tạo RoleBinding
kubectl create rolebinding configmap-list-binding \
  --role=configmap-list-role \
  --serviceaccount=rbac-fix-ns:limited-sa \
  -n rbac-fix-ns

# Kiểm tra
kubectl auth can-i list configmaps \
  --as=system:serviceaccount:rbac-fix-ns:limited-sa \
  -n rbac-fix-ns
```

---

## Q14: Fix OOMKilled - Tăng Memory Limit

```bash
# Xóa pod cũ
kubectl delete pod memory-hog -n oom-fix-ns
```

```yaml
# memory-hog-fixed.yaml
apiVersion: v1
kind: Pod
metadata:
  name: memory-hog
  namespace: oom-fix-ns
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    resources:
      requests:
        memory: "128Mi"
      limits:
        memory: "256Mi"
```

```bash
kubectl apply -f memory-hog-fixed.yaml
kubectl get pod memory-hog -n oom-fix-ns
```

---

## Q15: Fix Ingress 404 - Sai serviceName và port

```bash
# Xem ingress hiện tại
kubectl get ingress broken-ingress -n ingress-fix-ns -o yaml

# Sửa backend service name và port
kubectl edit ingress broken-ingress -n ingress-fix-ns
# Tìm tên service sai, đổi thành: correct-app-svc
# Tìm port sai (8080), đổi thành: 80
```

Hoặc dùng patch (thay cả name và port):

```bash
kubectl patch ingress broken-ingress -n ingress-fix-ns \
  --type='json' \
  -p='[{"op": "replace", "path": "/spec/rules/0/http/paths/0/backend/service/name", "value": "correct-app-svc"}, {"op": "replace", "path": "/spec/rules/0/http/paths/0/backend/service/port/number", "value": 80}]'
```

---

## Q16: Fix Pod Scheduling - Missing Toleration

The setup script selects a k3d agent worker dynamically and labels it `cka004-taint-target=true` (with taint `env=production:NoSchedule`). Recreate the pod with that `nodeSelector` and exact toleration:

```yaml
# tainted-pod-fixed.yaml
apiVersion: v1
kind: Pod
metadata:
  name: tainted-pod
  namespace: taint-ns
spec:
  nodeSelector:
    cka004-taint-target: "true"
  tolerations:
  - key: "env"
    operator: "Equal"
    value: "production"
    effect: "NoSchedule"
  containers:
  - name: nginx
    image: nginx:1.25
```

```bash
kubectl --context k3d-cluster delete pod tainted-pod -n taint-ns
kubectl --context k3d-cluster apply -f tainted-pod-fixed.yaml
kubectl --context k3d-cluster get pod tainted-pod -n taint-ns -o wide
```

---

## Q17: Fix Headless Service DNS cho StatefulSet `web`

```yaml
# web-headless-fixed.yaml
apiVersion: v1
kind: Service
metadata:
  name: web-headless
  namespace: dns-local-ns
spec:
  clusterIP: None
  selector:
    app: web
  ports:
  - port: 80
    targetPort: 80
```

```bash
# clusterIP không đổi được tại chỗ: xoá rồi tạo lại
kubectl delete service web-headless -n dns-local-ns
kubectl apply -f web-headless-fixed.yaml

# Kiểm tra
kubectl get service web-headless -n dns-local-ns
kubectl get endpoints web-headless -n dns-local-ns
kubectl run dns-check --rm -it --restart=Never --image=busybox:1.35 -n dns-local-ns -- \
  nslookup web-0.web-headless.dns-local-ns.svc.cluster.local
kubectl get pod web-0 -n dns-local-ns -o jsonpath='{.status.podIP}{"\n"}'
```

---

## Q18: Fix NetworkPolicy Egress Sai

```yaml
# broken-egress-policy-fixed.yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: broken-egress-policy
  namespace: egress-fix-ns
spec:
  podSelector:
    matchLabels:
      app: web-app
  policyTypes:
  - Egress
  egress:
  - ports:
    - port: 53
      protocol: TCP
    - port: 53
      protocol: UDP
  - ports:
    - port: 80
      protocol: TCP
    - port: 443
      protocol: TCP
```

```bash
kubectl apply -f broken-egress-policy-fixed.yaml
```

---

## Q19: Secret từ Literals + envFrom

```bash
# Tạo namespace nếu chưa có
kubectl create namespace secret-env-ns --dry-run=client -o yaml | kubectl apply -f -

# Tạo Secret
kubectl create secret generic db-config \
  --from-literal=DB_HOST=mysql.internal \
  --from-literal=DB_PORT=3306 \
  --from-literal=DB_NAME=appdb \
  --from-literal=DB_USER=appuser \
  --from-literal=DB_PASS=dbpassword123 \
  -n secret-env-ns
```

```yaml
# db-app.yaml
apiVersion: v1
kind: Pod
metadata:
  name: db-app
  namespace: secret-env-ns
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    envFrom:
    - secretRef:
        name: db-config
```

```bash
kubectl apply -f db-app.yaml
```

---

## Q20: PV + PVC + 2 Pods (writer + reader)

```yaml
# shared-pv.yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: shared-pv
spec:
  capacity:
    storage: 1Gi
  accessModes:
  - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath:
    path: /tmp/shared-pv-data
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: shared-pvc
  namespace: rwx-ns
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
  name: writer-pod
  namespace: rwx-ns
  labels:
    app: writer
spec:
  containers:
  - name: writer
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "while true; do echo written > /data/output.txt; sleep 10; done"
    volumeMounts:
    - name: shared-vol
      mountPath: /data
  volumes:
  - name: shared-vol
    persistentVolumeClaim:
      claimName: shared-pvc
---
apiVersion: v1
kind: Pod
metadata:
  name: reader-pod
  namespace: rwx-ns
spec:
  affinity:
    podAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
      - labelSelector:
          matchLabels:
            app: writer
        topologyKey: kubernetes.io/hostname
  containers:
  - name: reader
    image: busybox:1.35
    command:
    - /bin/sh
    - -c
    - "while true; do cat /data/output.txt; sleep 10; done"
    volumeMounts:
    - name: shared-vol
      mountPath: /data
  volumes:
  - name: shared-vol
    persistentVolumeClaim:
      claimName: shared-pvc
```

```bash
kubectl apply -f shared-pv.yaml
kubectl get pvc shared-pvc -n rwx-ns
kubectl get pods -n rwx-ns
```
