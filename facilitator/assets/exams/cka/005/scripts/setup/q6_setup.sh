#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=catalog-lab
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
kubectl --context "$ctx" -n "$ns" delete deployment catalog --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" delete service catalog --ignore-not-found=true >/dev/null 2>&1 || true
kubectl --context "$ctx" -n "$ns" create deployment catalog --image=nginx:1.27 --replicas=2 || exit 1
kubectl --context "$ctx" -n "$ns" patch deployment catalog -p '{"spec":{"template":{"spec":{"containers":[{"name":"nginx","ports":[{"containerPort":80}]}]}}}}' || exit 1
cat <<'YAML' | kubectl --context "$ctx" apply -f - || exit 1
apiVersion: v1
kind: Service
metadata: {name: catalog, namespace: catalog-lab}
spec:
  selector: {app: catalog-backend}
  ports: [{name: http, port: 80, targetPort: 8080}]
YAML
mkdir -p /home/candidate/exam/6
