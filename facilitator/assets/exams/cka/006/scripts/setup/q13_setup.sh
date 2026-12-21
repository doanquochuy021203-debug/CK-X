#!/usr/bin/env bash
set -u
# Q13: egress NetworkPolicy for app=api. db listens on 5432 and 8080, web-ext serves nginx on 80.
ctx=cka-c1
mkdir -p /home/candidate/exam/13
rm -f /home/candidate/exam/13/api-egress.yaml
for n in secure-app db web-ext; do
  kubectl --context "$ctx" create namespace "$n" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f -
done
# Reset: no NetworkPolicy may remain in the namespaces of this question.
kubectl --context "$ctx" -n secure-app delete networkpolicy --all --ignore-not-found=true
kubectl --context "$ctx" -n db delete networkpolicy --all --ignore-not-found=true
kubectl --context "$ctx" -n web-ext delete networkpolicy --all --ignore-not-found=true
# The api Service selects app=api AND component=server, so temporary probe pods labelled only app=api
# (created by the validators) never become endpoints of the Service.
kubectl --context "$ctx" apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: secure-app
  labels: {app: api}
spec:
  replicas: 1
  selector:
    matchLabels: {app: api, component: server}
  template:
    metadata:
      labels: {app: api, component: server}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: secure-app
spec:
  selector: {app: api, component: server}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgres
  namespace: db
  labels: {app: postgres}
spec:
  replicas: 1
  selector:
    matchLabels: {app: postgres}
  template:
    metadata:
      labels: {app: postgres}
    spec:
      containers:
      - name: pg
        image: busybox:1.36
        command: ["sh", "-c", "mkdir -p /w && echo pg > /w/index.html && exec httpd -f -p 5432 -h /w"]
        ports: [{containerPort: 5432, name: pg}]
        readinessProbe:
          tcpSocket: {port: 5432}
          periodSeconds: 2
      - name: admin
        image: busybox:1.36
        command: ["sh", "-c", "mkdir -p /w && echo admin > /w/index.html && exec httpd -f -p 8080 -h /w"]
        ports: [{containerPort: 8080, name: admin}]
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: db
spec:
  selector: {app: postgres}
  ports:
  - {name: pg, port: 5432, targetPort: 5432}
  - {name: admin, port: 8080, targetPort: 8080}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: web-ext
  labels: {app: web}
spec:
  replicas: 1
  selector:
    matchLabels: {app: web}
  template:
    metadata:
      labels: {app: web}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: web-ext
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
EOF
kubectl --context "$ctx" -n secure-app rollout status deployment/api --timeout=120s
kubectl --context "$ctx" -n db rollout status deployment/postgres --timeout=120s
kubectl --context "$ctx" -n web-ext rollout status deployment/web --timeout=120s
exit 0
