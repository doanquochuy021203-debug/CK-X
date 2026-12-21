#!/usr/bin/env bash
set -u
# Q11: canary routing with Gateway API. Backends shop-v1/shop-v2 and Gateway shop-gw exist; HTTPRoute is the task.
ctx=cka-c1
ns=canary-lab
mkdir -p /home/candidate/exam/11
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f -
# Reset: remove every HTTPRoute of the namespace (the candidate's shop-route and any extra attempt).
kubectl --context "$ctx" -n "$ns" delete httproute --all --ignore-not-found=true
kubectl --context "$ctx" apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-v1
  namespace: canary-lab
  labels: {app: shop, version: v1}
spec:
  replicas: 1
  selector:
    matchLabels: {app: shop, version: v1}
  template:
    metadata:
      labels: {app: shop, version: v1}
    spec:
      containers:
      - name: httpd
        image: busybox:1.36
        command: ["sh", "-c", "mkdir -p /w && echo v1 > /w/index.html && exec httpd -f -p 8080 -h /w"]
        ports: [{containerPort: 8080}]
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: shop-v1
  namespace: canary-lab
spec:
  selector: {app: shop, version: v1}
  ports: [{name: http, port: 80, targetPort: 8080}]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: shop-v2
  namespace: canary-lab
  labels: {app: shop, version: v2}
spec:
  replicas: 1
  selector:
    matchLabels: {app: shop, version: v2}
  template:
    metadata:
      labels: {app: shop, version: v2}
    spec:
      containers:
      - name: httpd
        image: busybox:1.36
        command: ["sh", "-c", "mkdir -p /w && echo v2 > /w/index.html && exec httpd -f -p 8080 -h /w"]
        ports: [{containerPort: 8080}]
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: shop-v2
  namespace: canary-lab
spec:
  selector: {app: shop, version: v2}
  ports: [{name: http, port: 80, targetPort: 8080}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: shop-gw
  namespace: canary-lab
spec:
  gatewayClassName: envoy
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: Same
EOF
kubectl --context "$ctx" -n "$ns" rollout status deployment/shop-v1 --timeout=120s
kubectl --context "$ctx" -n "$ns" rollout status deployment/shop-v2 --timeout=120s
# Bounded wait for the Gateway to be Programmed (Envoy proxy started, MetalLB address assigned).
i=0
while [ "$i" -lt 60 ]; do
  status=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o jsonpath='{range .status.conditions[*]}{.type}={.status} {end}' 2>/dev/null) || status=
  case " $status " in *' Programmed=True '*) break ;; esac
  sleep 3
  i=$((i + 1))
done
exit 0
