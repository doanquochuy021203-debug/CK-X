#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
fresh dev
k -n dev create deployment web --image=nginx:1.27
k -n dev expose deployment web --port=80 --target-port=80 --selector=app=web-old
k -n dev get svc web -o jsonpath='{.spec.clusterIP}' > /tmp/exam/.web-ip
k -n dev run web-check --image=busybox:1.36 --command -- sleep 86400
k -n dev rollout status deployment/web --timeout=120s
ready dev web-check 120s
