#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=dnslab
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
if ! kubectl --context "$ctx" -n "$ns" get configmap coredns-orig >/dev/null 2>&1; then
  original=$(kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}') || exit 1
  kubectl --context "$ctx" -n "$ns" create configmap coredns-orig --from-literal=Corefile="$original" || exit 1
fi
original=$(kubectl --context "$ctx" -n "$ns" get configmap coredns-orig -o jsonpath='{.data.Corefile}') || exit 1
image=$(kubectl --context "$ctx" -n kube-system get deployment coredns -o jsonpath='{.spec.template.spec.containers[0].image}') || exit 1
cat <<'YAML' | sed "s|@COREDNS_IMAGE@|$image|" | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: v1
kind: ConfigMap
metadata: {name: corp-zone, namespace: dnslab}
data:
  Corefile: |
    corp.example:53 {
      errors
      file /etc/coredns/corp.example.db
      cache 30
    }
  corp.example.db: |
    $ORIGIN corp.example.
    @ 60 IN SOA ns.corp.example. hostmaster.corp.example. 1 60 60 60 60
    @ 60 IN NS ns.corp.example.
    ns 60 IN A 10.96.0.250
    app 60 IN A 10.96.0.250
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: corp-dns, namespace: dnslab}
spec:
  replicas: 1
  selector: {matchLabels: {app: corp-dns}}
  template:
    metadata: {labels: {app: corp-dns}}
    spec:
      containers:
      - name: coredns
        image: @COREDNS_IMAGE@
        imagePullPolicy: IfNotPresent
        args: [-conf, /etc/coredns/Corefile]
        ports:
        - {name: dns-udp, containerPort: 53, protocol: UDP}
        - {name: dns-tcp, containerPort: 53, protocol: TCP}
        volumeMounts: [{name: config, mountPath: /etc/coredns, readOnly: true}]
      volumes:
      - name: config
        configMap:
          name: corp-zone
          items:
          - {key: Corefile, path: Corefile}
          - {key: corp.example.db, path: corp.example.db}
---
apiVersion: v1
kind: Service
metadata: {name: corp-dns, namespace: dnslab}
spec:
  clusterIP: 10.96.0.250
  selector: {app: corp-dns}
  ports:
  - {name: dns-udp, port: 53, targetPort: 53, protocol: UDP}
  - {name: dns-tcp, port: 53, targetPort: 53, protocol: TCP}
YAML
broken=$(printf '%s\n' "$original"; printf '\ncorp.example:53 {\n  errors\n  forward . 10.96.0.251\n  cache 30\n}\n')
tmp=$(mktemp) || exit 1
printf '%s\n' "$broken" > "$tmp"
kubectl --context "$ctx" -n kube-system create configmap coredns --from-file=Corefile="$tmp" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - >/dev/null || { rm -f "$tmp"; exit 1; }
rm -f "$tmp"
kubectl --context "$ctx" -n "$ns" rollout status deployment/corp-dns --timeout=120s >/dev/null 2>&1 || true
mkdir -p /home/candidate/exam/15 && rm -f /home/candidate/exam/15/lookup.txt
