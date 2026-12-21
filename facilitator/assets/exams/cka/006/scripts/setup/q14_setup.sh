#!/usr/bin/env bash
set -u
# Q14: Deployment profile with a 4-revision history (rev4 = broken image), no ConfigMap/Secret yet.
ctx=cka-c1
ns=config-lab
dir=/home/candidate/exam/14
src=/tmp/exam-assets/scripts/q14/app.properties
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

manifest() {
  # $1 change-cause, $2 image, $3 "yes" adds env DEBUG=true
  cat <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: profile
  namespace: ${ns}
  labels:
    app: profile
  annotations:
    kubernetes.io/change-cause: "$1"
spec:
  replicas: 3
  revisionHistoryLimit: 10
  selector:
    matchLabels:
      app: profile
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  template:
    metadata:
      labels:
        app: profile
    spec:
      containers:
        - name: nginx
          image: $2
          ports:
            - containerPort: 80
YAML
  if [ "$3" = yes ]; then
    cat <<YAML
          env:
            - name: DEBUG
              value: "true"
YAML
  fi
}

mkdir -p "$dir" || exit 1
cp "$src" "$dir/app.properties" || exit 1
kubectl --context "$ctx" create namespace "$ns" --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1

# Reset: remove the Deployment (with its ReplicaSets and Pods) and the objects the candidate creates.
k delete deployment profile --ignore-not-found=true --cascade=foreground --timeout=120s || exit 1
k delete configmap profile-config --ignore-not-found=true || exit 1
k delete secret profile-db --ignore-not-found=true || exit 1
end=$((SECONDS + 120))
while [ -n "$(k get rs,pods -l app=profile -o name 2>/dev/null)" ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'old profile ReplicaSets/Pods still present' >&2; exit 1; }
  sleep 3
done

# Build the history one revision at a time; the change-cause annotation is set together with the
# template change, so the deployment controller copies it to the new ReplicaSet of that revision.
manifest 'v1 initial' nginx:1.25 no | k apply -f - || exit 1
k rollout status deployment/profile --timeout=180s || exit 1
manifest 'v2 stable' nginx:1.27 no | k apply -f - || exit 1
k rollout status deployment/profile --timeout=180s || exit 1
manifest 'v3 debug' nginx:1.27 yes | k apply -f - || exit 1
k rollout status deployment/profile --timeout=180s || exit 1
manifest 'v4 hotfix' nginx:1.27-ckx-missing yes | k apply -f - || exit 1

# Wait (bounded, non-fatal) until the new Pod of revision 4 fails to pull its image.
end=$((SECONDS + 90))
until k get pods -l app=profile -o jsonpath='{range .items[*]}{.status.containerStatuses[0].state.waiting.reason}{"\n"}{end}' 2>/dev/null | grep -Eq '^(ErrImagePull|ImagePullBackOff)$'; do
  [ "$SECONDS" -lt "$end" ] || { echo 'warning: revision 4 Pod not in ImagePullBackOff yet' >&2; break; }
  sleep 3
done
k rollout history deployment/profile
exit 0
