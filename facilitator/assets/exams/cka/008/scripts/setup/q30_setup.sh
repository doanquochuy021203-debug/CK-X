#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 30
reset_work
reset_ns exercise-30

k create namespace exercise-30

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$work/tls.key" \
  -out "$work/tls.crt" \
  -days 30 \
  -subj "/CN=tls-app.exercise-30.svc.cluster.local" \
  -addext "subjectAltName=DNS:tls-app.exercise-30.svc.cluster.local,DNS:tls-app" >/dev/null 2>&1

k -n exercise-30 create secret tls tls-cert --cert="$work/tls.crt" --key="$work/tls.key"
rm -f "$work/tls.crt" "$work/tls.key"

k apply -f - <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: tls-config
  namespace: exercise-30
data:
  default.conf: |
    server {
      listen 443 ssl;
      server_name _;

      ssl_certificate /etc/nginx/tls/tls.crt;
      ssl_certificate_key /etc/nginx/tls/tls.key;
      ssl_protocols TLSv1.3;

      location / {
        default_type text/plain;
        return 200 "tls-ok\n";
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: tls-app
  namespace: exercise-30
spec:
  replicas: 1
  selector:
    matchLabels:
      app: tls-app
  template:
    metadata:
      labels:
        app: tls-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
        ports:
        - containerPort: 443
        volumeMounts:
        - name: config
          mountPath: /etc/nginx/conf.d/default.conf
          subPath: default.conf
          readOnly: true
        - name: cert
          mountPath: /etc/nginx/tls
          readOnly: true
      volumes:
      - name: config
        configMap:
          name: tls-config
      - name: cert
        secret:
          secretName: tls-cert
---
apiVersion: v1
kind: Service
metadata:
  name: tls-app
  namespace: exercise-30
spec:
  type: ClusterIP
  selector:
    app: tls-app
  ports:
  - name: https
    port: 443
    targetPort: 443
YAML

k -n exercise-30 rollout status deployment/tls-app --timeout=120s
