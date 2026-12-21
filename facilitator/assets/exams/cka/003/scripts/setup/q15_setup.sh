#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }

# Q15 Setup: Pod dns-client co dnsPolicy/dnsConfig sai, Service web-svc de phan giai
NS=dns-config-ns

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - >/dev/null 2>&1
kubectl delete pod dns-client -n "$NS" --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: web-svc
  namespace: dns-config-ns
spec:
  selector:
    app: web-dns
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: dns-client
  namespace: dns-config-ns
spec:
  dnsPolicy: "None"
  dnsConfig:
    nameservers:
    - 10.255.255.10
    searches:
    - wrong.example
  containers:
  - name: client
    image: busybox:1.35
    command: ["sleep", "3600"]
EOF

echo "Setup completed for Question 15"
exit 0
