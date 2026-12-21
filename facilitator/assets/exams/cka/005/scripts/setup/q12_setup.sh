#!/usr/bin/env bash
set -u
mkdir -p /home/candidate/exam/12
kubectl --context cka-c1 create namespace np-db --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 create namespace trusted-client --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 label namespace trusted-client team=trusted --overwrite
kubectl --context cka-c1 create namespace untrusted-client --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n np-db delete networkpolicy allow-db-ingress --ignore-not-found=true
kubectl --context cka-c1 -n np-db delete service db --ignore-not-found=true
kubectl --context cka-c1 -n np-db delete deployment db --ignore-not-found=true
kubectl --context cka-c1 -n np-db create deployment db --image=nginx:1.27 --replicas=1
kubectl --context cka-c1 -n np-db label deployment db app=db --overwrite
kubectl --context cka-c1 -n np-db expose deployment db --name=db --port=80 --target-port=80
kubectl --context cka-c1 -n trusted-client delete pod frontend plain --ignore-not-found=true
kubectl --context cka-c1 -n trusted-client run frontend --image=busybox:1.36 --labels=role=frontend --restart=Never --command -- sh -c 'sleep 3600'
kubectl --context cka-c1 -n trusted-client run plain --image=busybox:1.36 --labels=role=client --restart=Never --command -- sh -c 'sleep 3600'
kubectl --context cka-c1 -n untrusted-client delete pod frontend --ignore-not-found=true
kubectl --context cka-c1 -n untrusted-client run frontend --image=busybox:1.36 --labels=role=frontend --restart=Never --command -- sh -c 'sleep 3600'
exit 0
