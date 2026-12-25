#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 31
app_json=$(k -n argocd get application my-app -o json 2>/dev/null) || { echo "Application argocd/my-app not found" >&2; exit 1; }
printf '%s' "$app_json" | jq -e '
  .spec.project == "default" and
  (.spec.source.repoURL | test("^https://github[.]com/argoproj/argocd-example-apps([.]git)?/?$")) and
  .spec.source.path == "guestbook" and
  .spec.destination.server == "https://kubernetes.default.svc" and
  .spec.destination.namespace == "exercise-31"
' >/dev/null || { echo "Application argocd/my-app spec does not match required source/destination" >&2; exit 1; }
deadline=$((SECONDS + 180))
until [ "$(k -n argocd get application my-app -o jsonpath='{.status.sync.status}' 2>/dev/null || true)" = "Synced" ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "Application argocd/my-app did not reach Synced status" >&2
    exit 1
  fi
  sleep 5
done
