#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace apps
remove -n apps deployment app-deploy --cascade=foreground
remove -n apps secret db-creds
k -n apps create deployment app-deploy --image=busybox:1.36 -- sleep 86400
k -n apps patch deployment app-deploy --type=json -p '[{"op":"replace","path":"/spec/template/spec/containers/0/name","value":"app"}]'
rollout apps deployment/app-deploy
