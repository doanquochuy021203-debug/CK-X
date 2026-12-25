#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 31
k -n argocd get application my-app >/dev/null 2>&1 || { echo "Application argocd/my-app not found" >&2; exit 1; }
k get namespace exercise-31 >/dev/null 2>&1 || { echo "namespace exercise-31 does not exist" >&2; exit 1; }
deadline=$((SECONDS + 180))
until k -n argocd get application my-app -o json 2>/dev/null | jq -e '.status.sync.status == "Synced" and .status.health.status == "Healthy"' >/dev/null &&
      k -n exercise-31 get deployment guestbook-ui -o json 2>/dev/null | jq -e '(.spec.replicas >= 1) and (.status.readyReplicas == .spec.replicas) and any(.status.conditions[]?; .type=="Available" and .status=="True")' >/dev/null &&
      k -n exercise-31 get service guestbook-ui >/dev/null 2>&1 &&
      [ "$(k -n exercise-31 get endpointslices -l kubernetes.io/service-name=guestbook-ui -o json 2>/dev/null | jq '[.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]] | length' 2>/dev/null || echo 0)" -ge 1 ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "guestbook-ui Deployment/Service or Application argocd/my-app did not become Healthy and Ready in exercise-31" >&2
    exit 1
  fi
  sleep 5
done
