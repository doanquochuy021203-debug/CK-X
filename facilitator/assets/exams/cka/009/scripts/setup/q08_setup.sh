#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
fresh apps
tmp=$(mktemp -d)
trap 'rm -f "$tmp/tls.key" "$tmp/tls.crt"; rmdir "$tmp"' EXIT
openssl req -x509 -nodes -newkey rsa:2048 -days 3 -subj /CN=api.example.com \
  -addext 'subjectAltName=DNS:api.example.com' -keyout "$tmp/tls.key" -out "$tmp/tls.crt"
k -n apps create secret tls api-tls-cert --cert="$tmp/tls.crt" --key="$tmp/tls.key"
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: api-server, namespace: apps, labels: {app: api-server}}
spec:
  terminationGracePeriodSeconds: 1
  containers:
  - name: api
    image: busybox:1.36
    command: [sh, -c, 'mkdir -p /www/api && echo v1 >/www/api/version && echo healthy >/www/health && exec httpd -f -p 80 -h /www']
    readinessProbe:
      httpGet: {port: 80, path: /health}
      periodSeconds: 2
---
apiVersion: v1
kind: Pod
metadata: {name: tls-client, namespace: apps}
spec:
  terminationGracePeriodSeconds: 1
  containers:
  - name: curl
    image: docker.io/curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c
    command: [sleep, '86400']
    volumeMounts: [{name: cert, mountPath: /certs, readOnly: true}]
  volumes:
  - name: cert
    secret:
      secretName: api-tls-cert
      items: [{key: tls.crt, path: tls.crt}]
YAML
k -n apps expose pod api-server --port=80 --target-port=80
k -n apps wait --for=condition=Ready pod --all --timeout=150s
