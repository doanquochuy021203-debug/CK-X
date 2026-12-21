#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }

# Q7 Setup: Deployment cfg-app loi CreateContainerConfigError (sai key ConfigMap app-config, thieu Secret app-secret)
NS=troubleshoot-cm

kubectl delete namespace "$NS" --ignore-not-found=true --wait=true --timeout=90s >/dev/null 2>&1

for ((attempt=0; attempt<45; attempt++)); do
  kubectl get namespace "$NS" >/dev/null 2>&1 || break
  sleep 2
done

kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Namespace
metadata:
  name: troubleshoot-cm
---
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-config
  namespace: troubleshoot-cm
data:
  app.mode: "serving"
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: cfg-app
  namespace: troubleshoot-cm
  labels:
    app: cfg-app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: cfg-app
  template:
    metadata:
      labels:
        app: cfg-app
    spec:
      containers:
      - name: web
        image: busybox:1.35
        command: ["/bin/sh", "-c"]
        args: ["mkdir -p /www && echo \"mode=$APP_MODE token=$API_TOKEN\" > /www/index.html && exec httpd -f -p 80 -h /www"]
        env:
        - name: APP_MODE
          valueFrom:
            configMapKeyRef:
              name: app-config
              key: app-mode
        - name: API_TOKEN
          valueFrom:
            secretKeyRef:
              name: app-secret
              key: API_TOKEN
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: cfg-svc
  namespace: troubleshoot-cm
spec:
  selector:
    app: cfg-app
  ports:
  - port: 80
    targetPort: 80
EOF

echo "Setup completed for Question 7"
exit 0
