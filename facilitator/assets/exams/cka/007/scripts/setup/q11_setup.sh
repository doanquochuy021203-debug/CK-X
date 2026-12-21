#!/usr/bin/env bash
set -u
# Q11: NetworkPolicies in payments. api listens on 8080, 8085, 9090; frontend has role=web and role=admin;
# db has app=postgres on 5432. No NetworkPolicy exists after this setup.
ctx=cka-c1
k() { kubectl --context "$ctx" "$@"; }
for n in payments frontend db; do
  k create namespace "$n" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
done
# Reset: no NetworkPolicy may remain in the namespaces of this question.
for n in payments frontend db; do
  k -n "$n" delete networkpolicy --all --ignore-not-found=true >/dev/null || exit 1
done
# The Services select component=server in addition to the app/role label, so the temporary probe pods of the
# validators (labelled only app=api or role=web) never become endpoints.
k apply -f - >/dev/null <<'YAML' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: payments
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
      - name: api
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command:
        - sh
        - -c
        - |
          for p in 8080 8085 9090; do mkdir -p /w/$p && echo "api-$p" > /w/$p/index.html; done
          httpd -p 8080 -h /w/8080
          httpd -p 8085 -h /w/8085
          exec httpd -f -p 9090 -h /w/9090
        ports:
        - {containerPort: 8080, name: http}
        - {containerPort: 8085, name: metrics}
        - {containerPort: 9090, name: admin}
        readinessProbe:
          exec:
            command: ["sh", "-c", "wget -qO- -T 2 http://127.0.0.1:8080/ && wget -qO- -T 2 http://127.0.0.1:8085/ && wget -qO- -T 2 http://127.0.0.1:9090/"]
          periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: payments
spec:
  selector: {app: api, component: server}
  ports:
  - {name: http, port: 8080, targetPort: 8080}
  - {name: metrics, port: 8085, targetPort: 8085}
  - {name: admin, port: 9090, targetPort: 9090}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: frontend
  labels: {role: web}
spec:
  replicas: 1
  selector:
    matchLabels: {role: web, component: server}
  template:
    metadata:
      labels: {role: web, component: server}
    spec:
      containers:
      - name: web
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command: ["sh", "-c", "mkdir -p /w && echo web > /w/index.html && exec httpd -f -p 80 -h /w"]
        ports: [{containerPort: 80, name: http}]
        readinessProbe:
          tcpSocket: {port: 80}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: web
  namespace: frontend
spec:
  selector: {role: web, component: server}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: admin
  namespace: frontend
  labels: {role: admin}
spec:
  replicas: 1
  selector:
    matchLabels: {role: admin, component: server}
  template:
    metadata:
      labels: {role: admin, component: server}
    spec:
      containers:
      - name: admin
        image: busybox:1.36
        imagePullPolicy: IfNotPresent
        command: ["sh", "-c", "mkdir -p /w && echo admin > /w/index.html && exec httpd -f -p 80 -h /w"]
        ports: [{containerPort: 80, name: http}]
        readinessProbe:
          tcpSocket: {port: 80}
          periodSeconds: 2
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
        imagePullPolicy: IfNotPresent
        command: ["sh", "-c", "mkdir -p /w && echo pg > /w/index.html && exec httpd -f -p 5432 -h /w"]
        ports: [{containerPort: 5432, name: pg}]
        readinessProbe:
          tcpSocket: {port: 5432}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: postgres
  namespace: db
spec:
  selector: {app: postgres}
  ports: [{name: pg, port: 5432, targetPort: 5432}]
YAML
k -n payments rollout status deployment/api --timeout=120s || exit 1
k -n frontend rollout status deployment/web --timeout=120s || exit 1
k -n frontend rollout status deployment/admin --timeout=120s || exit 1
k -n db rollout status deployment/postgres --timeout=120s || exit 1
exit 0
