#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n db get svc redis-cluster -o json | check '.spec.clusterIP=="None" and .spec.selector.app=="redis-cluster" and any(.spec.ports[]; .port==6379 and .protocol=="TCP")'
k -n db get sts redis-cluster -o json | check '.spec.serviceName=="redis-cluster" and .spec.replicas==3 and .spec.podManagementPolicy=="OrderedReady" and any(.spec.template.spec.containers[]; .image=="redis:7.4-alpine")'
k -n db rollout status sts/redis-cluster --timeout=60s
for i in 0 1 2; do
  host=redis-cluster-$i.redis-cluster.db.svc.cluster.local
  retry 5 k -n db exec redis-cluster-0 -- redis-cli -h "$host" ping | grep -Fx PONG
done
