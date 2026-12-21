#!/usr/bin/env bash
set -u
# Q10: migrate Ingress shop (ingress-nginx, TLS, 2 paths) to Gateway API. Setup: backends app/api, TLS Secret shop-tls
# signed by a private CA (ca.crt for the candidate), Ingress shop. No Gateway or HTTPRoute.
ctx=cka-c1
ns=web-migrate
dir=/home/candidate/exam/10
mkdir -p "$dir" || exit 1
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
# Reset: remove every Gateway API object the candidate may have created in the namespace.
kubectl --context "$ctx" -n "$ns" delete httproute --all --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" delete gateway --all --ignore-not-found=true >/dev/null 2>&1 || true

# New CA and server certificate (SAN DNS:shop.ckx.local) on every run; the CA key is discarded after signing.
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/ca.cnf" <<'EOF'
[req]
distinguished_name = dn
prompt = no
[dn]
CN = ckx-web-migrate-ca
[v3_ca]
basicConstraints = critical,CA:TRUE
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
EOF
cat >"$tmp/srv.ext" <<'EOF'
basicConstraints = CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = DNS:shop.ckx.local
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer
EOF
openssl req -x509 -new -nodes -newkey rsa:2048 -sha256 -days 3650 -keyout "$tmp/ca.key" -out "$tmp/ca.crt" \
  -config "$tmp/ca.cnf" -extensions v3_ca >/dev/null 2>&1 || { echo 'CA generation failed' >&2; exit 1; }
openssl req -new -nodes -newkey rsa:2048 -sha256 -keyout "$tmp/tls.key" -out "$tmp/tls.csr" -subj '/CN=shop.ckx.local' >/dev/null 2>&1 || { echo 'CSR generation failed' >&2; exit 1; }
openssl x509 -req -in "$tmp/tls.csr" -CA "$tmp/ca.crt" -CAkey "$tmp/ca.key" -set_serial "0x$(openssl rand -hex 8)" -sha256 -days 825 \
  -extfile "$tmp/srv.ext" -out "$tmp/tls.crt" >/dev/null 2>&1 || { echo 'certificate signing failed' >&2; exit 1; }
openssl verify -CAfile "$tmp/ca.crt" "$tmp/tls.crt" >/dev/null 2>&1 || { echo 'generated certificate does not verify' >&2; exit 1; }
cp "$tmp/ca.crt" "$dir/ca.crt" || exit 1
kubectl --context "$ctx" -n "$ns" create secret tls shop-tls --cert="$tmp/tls.crt" --key="$tmp/tls.key" --dry-run=client -o yaml \
  | kubectl --context "$ctx" apply -f - || exit 1

kubectl --context "$ctx" apply -f - <<'EOF' || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
  namespace: web-migrate
  labels: {app: app}
spec:
  replicas: 1
  selector:
    matchLabels: {app: app}
  template:
    metadata:
      labels: {app: app}
    spec:
      containers:
      - name: httpd
        image: busybox:1.36
        command: ["sh", "-c", "mkdir -p /w && echo app > /w/index.html && exec httpd -f -p 8080 -h /w"]
        ports: [{containerPort: 8080}]
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: app
  namespace: web-migrate
spec:
  selector: {app: app}
  ports: [{name: http, port: 80, targetPort: 8080}]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: web-migrate
  labels: {app: api}
spec:
  replicas: 1
  selector:
    matchLabels: {app: api}
  template:
    metadata:
      labels: {app: api}
    spec:
      containers:
      - name: httpd
        image: busybox:1.36
        # The Ingress forwards the path unchanged: /api is served from the file /w/api.
        command: ["sh", "-c", "mkdir -p /w && echo api > /w/api && echo api > /w/index.html && exec httpd -f -p 8080 -h /w"]
        ports: [{containerPort: 8080}]
        readinessProbe:
          tcpSocket: {port: 8080}
          periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: api
  namespace: web-migrate
spec:
  selector: {app: api}
  ports: [{name: http, port: 80, targetPort: 8080}]
EOF

# Ingress shop (the ingress-nginx admission webhook may need a moment: bounded retry).
i=0
until kubectl --context "$ctx" apply -f - >/dev/null 2>&1 <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: shop
  namespace: web-migrate
spec:
  ingressClassName: nginx
  tls:
  - hosts: [shop.ckx.local]
    secretName: shop-tls
  rules:
  - host: shop.ckx.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: app
            port: {number: 80}
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api
            port: {number: 80}
EOF
do
  i=$((i + 1))
  [ "$i" -lt 20 ] || { echo 'cannot create Ingress web-migrate/shop' >&2; exit 1; }
  sleep 3
done
kubectl --context "$ctx" -n "$ns" rollout status deployment/app --timeout=120s >/dev/null 2>&1 || echo 'warning: deployment app not ready' >&2
kubectl --context "$ctx" -n "$ns" rollout status deployment/api --timeout=120s >/dev/null 2>&1 || echo 'warning: deployment api not ready' >&2
exit 0
