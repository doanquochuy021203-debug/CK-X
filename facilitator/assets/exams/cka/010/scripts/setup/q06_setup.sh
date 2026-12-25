#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace apps
remove -n apps deployment catalog --cascade=foreground
k -n apps apply -f - <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata: {name: catalog-config}
data: {catalog.conf: 'version=1'}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: catalog}
spec:
  replicas: 2
  selector: {matchLabels: {app: catalog}}
  template:
    metadata: {labels: {app: catalog}}
    spec:
      containers:
      - name: app
        image: busybox:1.36
        command: [sh, -c, 'cat /etc/catalog/catalog.conf && echo && exec sleep 86400']
        volumeMounts: [{name: config, mountPath: /etc/catalog, readOnly: true}]
      volumes:
      - name: config
        configMap: {name: catalog-config}
YAML
rollout apps deployment/catalog
k -n apps get deployment catalog -o jsonpath='{.metadata.uid}' > /tmp/exam/.catalog-uid
k -n apps get pods -l app=catalog -o json | jq -r '.items[].metadata.uid' > /tmp/exam/.catalog-pods
k -n apps patch configmap catalog-config --type=merge -p '{"data":{"catalog.conf":"version=2"}}'
