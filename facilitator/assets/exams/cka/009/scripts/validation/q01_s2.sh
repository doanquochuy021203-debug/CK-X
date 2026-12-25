#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n prod get deployment payments-api -o json | check '
  .spec.replicas==1 and (.spec.template.spec as $s |
    any($s.volumes[]?; .configMap.name=="payments-api-config" and
      (.name as $v | any($s.containers[]; .name=="app" and .image=="busybox:1.36" and
        .readinessProbe.tcpSocket.port==8080 and any(.volumeMounts[]?; .name==$v)))))'
k -n prod rollout status deployment/payments-api --timeout=30s
k -n prod exec deploy/payments-api -c app -- grep -Fx 'DB_HOST=postgres.prod.svc.cluster.local' /etc/app/app.env
k -n prod exec deploy/payments-api -c app -- sh -c 'pidof httpd'
