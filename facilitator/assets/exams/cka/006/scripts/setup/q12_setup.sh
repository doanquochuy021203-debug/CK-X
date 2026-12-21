#!/usr/bin/env bash
set -u
# Q12: Service without selector + manual EndpointSlice, and a LoadBalancer Service (MetalLB).
ctx=cka-c1
dir=/home/candidate/exam/12
mkdir -p "$dir"
rm -f "$dir/lb-ip.txt" "$dir/backend-ip.txt"
kubectl --context "$ctx" create namespace legacy-host --dry-run=client -o yaml | kubectl --context "$ctx" apply -f -
kubectl --context "$ctx" create namespace lb-lab --dry-run=client -o yaml | kubectl --context "$ctx" apply -f -
# Reset the candidate's objects.
kubectl --context "$ctx" -n lb-lab delete service legacy-api storefront-lb --ignore-not-found=true
kubectl --context "$ctx" -n lb-lab delete endpointslice legacy-api-1 --ignore-not-found=true
kubectl --context "$ctx" -n lb-lab delete endpointslice -l kubernetes.io/service-name=legacy-api --ignore-not-found=true
# Recreate the legacy backend (pinned to the control plane, never on cka-c1-worker2). Its IP changes on every run.
kubectl --context "$ctx" -n legacy-host delete pod legacy-backend --ignore-not-found=true --grace-period=1 --wait=true --timeout=90s
kubectl --context "$ctx" apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: legacy-backend
  namespace: legacy-host
  labels: {app: legacy-backend}
spec:
  nodeSelector:
    node-role.kubernetes.io/control-plane: ""
  tolerations:
  - key: node-role.kubernetes.io/control-plane
    operator: Exists
    effect: NoSchedule
  containers:
  - name: httpd
    image: busybox:1.36
    command: ["sh", "-c", "mkdir -p /w && echo legacy > /w/index.html && exec httpd -f -p 8080 -h /w"]
    ports: [{containerPort: 8080}]
    readinessProbe:
      tcpSocket: {port: 8080}
      periodSeconds: 2
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: storefront
  namespace: lb-lab
  labels: {app: storefront}
spec:
  replicas: 1
  selector:
    matchLabels: {app: storefront}
  template:
    metadata:
      labels: {app: storefront}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
EOF
kubectl --context "$ctx" -n legacy-host wait --for=condition=Ready pod/legacy-backend --timeout=120s
ip=$(kubectl --context "$ctx" -n legacy-host get pod legacy-backend -o jsonpath='{.status.podIP}' 2>/dev/null) || ip=
if [ -n "$ip" ]; then
  printf '%s\n' "$ip" > "$dir/backend-ip.txt"
fi
kubectl --context "$ctx" -n lb-lab rollout status deployment/storefront --timeout=120s
exit 0
