#!/bin/bash
set -e

# Q17 setup: StatefulSet web trong namespace dns-local-ns, Service web-headless tạo sai
# (ClusterIP thường với selector sai) nên Pod DNS của web-0/web-1 không phân giải được.

CTX="k3d-cluster"
NS="dns-local-ns"

kubectl --context "$CTX" create namespace "$NS" --dry-run=client -o yaml | kubectl --context "$CTX" apply -f -

kubectl --context "$CTX" apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: web-headless
  namespace: dns-local-ns
spec:
  type: ClusterIP
  selector:
    app: web-legacy
  ports:
  - port: 80
    targetPort: 80
EOF

kubectl --context "$CTX" apply -f - <<EOF
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: web
  namespace: dns-local-ns
spec:
  serviceName: web-headless
  replicas: 2
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
        readinessProbe:
          httpGet:
            path: /
            port: 80
          periodSeconds: 3
EOF

# Chờ 2 Pod web-0 và web-1 Ready (giới hạn 60 lần x 3s)
READY=""
for _ in $(seq 1 60); do
  READY=$(kubectl --context "$CTX" get statefulset web -n "$NS" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)
  if [[ "$READY" == "2" ]]; then
    break
  fi
  sleep 3
done
if [[ "$READY" != "2" ]]; then
  echo "WARNING: StatefulSet web chưa đủ 2 replica Ready (readyReplicas='$READY')"
fi

echo "Setup completed for Question 17"
exit 0
