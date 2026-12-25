#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace monitoring
remove -n monitoring daemonset monitoring-agent --cascade=foreground
k taint node cka-c1-control-plane node-role.kubernetes.io/control-plane:NoSchedule --overwrite
k -n monitoring apply -f - <<'YAML'
apiVersion: apps/v1
kind: DaemonSet
metadata: {name: monitoring-agent}
spec:
  selector: {matchLabels: {app: monitoring-agent}}
  template:
    metadata: {labels: {app: monitoring-agent}}
    spec:
      nodeSelector: {kubernetes.io/os: linux}
      containers:
      - {name: agent, image: 'busybox:1.36', command: [sleep, '86400']}
YAML
rollout monitoring daemonset/monitoring-agent
