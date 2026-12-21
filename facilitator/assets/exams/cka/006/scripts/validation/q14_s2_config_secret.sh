#!/usr/bin/env bash
set -u
# Q14 s2: ConfigMap file mounted read-only at /etc/profile-config, DB_PASSWORD from secretKeyRef, checked inside a Ready Pod.
k() { kubectl --context cka-c1 -n config-lab "$@"; }
expected=$(cat /tmp/exam-assets/scripts/q14/app.properties) || exit 1
cm=$(k get configmap profile-config -o jsonpath='{.data.app\.properties}' 2>/dev/null) || exit 1
[ "$cm" = "$expected" ] || { echo 'ConfigMap key app.properties does not match the file' >&2; exit 1; }
pw=$(k get secret profile-db -o jsonpath='{.data.DB_PASSWORD}' 2>/dev/null | base64 -d 2>/dev/null)
[ "$pw" = 'S3cr3t!' ] || { echo 'Secret profile-db key DB_PASSWORD is wrong' >&2; exit 1; }
ref=$(k get deployment profile -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="DB_PASSWORD")].valueFrom.secretKeyRef.name}/{.spec.template.spec.containers[0].env[?(@.name=="DB_PASSWORD")].valueFrom.secretKeyRef.key}') || exit 1
[ "$ref" = profile-db/DB_PASSWORD ] || { echo "DB_PASSWORD secretKeyRef is '$ref'" >&2; exit 1; }
vol=$(k get deployment profile -o jsonpath='{.spec.template.spec.volumes[?(@.configMap.name=="profile-config")].name}' | awk '{print $1}')
[ -n "$vol" ] || { echo 'no configMap volume for profile-config' >&2; exit 1; }
mount=$(k get deployment profile -o jsonpath="{.spec.template.spec.containers[0].volumeMounts[?(@.name==\"$vol\")].mountPath}|{.spec.template.spec.containers[0].volumeMounts[?(@.name==\"$vol\")].readOnly}")
[ "$mount" = '/etc/profile-config|true' ] || { echo "volume mount is '$mount'" >&2; exit 1; }

# Wait (bounded) for the rollout, then check inside a Ready Pod of the newest ReplicaSet.
end=$((SECONDS + 90))
while :; do
  s=$(k get deployment profile -o jsonpath='{.metadata.generation}|{.status.observedGeneration}|{.status.replicas}|{.status.updatedReplicas}|{.status.readyReplicas}' 2>/dev/null)
  IFS='|' read -r gen obs rep upd rdy <<<"$s"
  [ -n "$gen" ] && [ "$gen" = "$obs" ] && [ "$rep" = 3 ] && [ "$upd" = 3 ] && [ "$rdy" = 3 ] && break
  [ "$SECONDS" -lt "$end" ] || { echo "rollout not complete: $s" >&2; exit 1; }
  sleep 3
done
rev=$(k get deployment profile -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}')
hash=$(k get rs -l app=profile -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.metadata.labels.pod-template-hash}{"\n"}{end}' | awk -F= -v r="$rev" '$1 == r {print $2; exit}')
[ -n "$hash" ] || { echo 'newest ReplicaSet not found' >&2; exit 1; }
pod=$(k get pods -l "app=profile,pod-template-hash=$hash" -o jsonpath='{range .items[*]}{.metadata.name}|{.metadata.deletionTimestamp}|{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' | awk -F'|' '$2 == "" && $3 == "True" {print $1; exit}')
[ -n "$pod" ] || { echo 'no Ready Pod in the newest ReplicaSet' >&2; exit 1; }
content=$(timeout 20 kubectl --context cka-c1 -n config-lab exec "$pod" -- cat /etc/profile-config/app.properties 2>/dev/null) || { echo "cannot read /etc/profile-config/app.properties in $pod" >&2; exit 1; }
[ "$content" = "$expected" ] || { echo 'mounted app.properties differs' >&2; exit 1; }
envpw=$(timeout 20 kubectl --context cka-c1 -n config-lab exec "$pod" -- printenv DB_PASSWORD 2>/dev/null)
[ "$envpw" = 'S3cr3t!' ] || { echo 'DB_PASSWORD env in the Pod is wrong' >&2; exit 1; }
exit 0
