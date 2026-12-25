#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 34

# Confirm the initial CRD API is still installed and served via discovery.
k get crd databases.platform.example -o json | jq -e '
  any(.status.conditions[]?; .type == "Established" and .status == "True") and
  any(.spec.versions[]?; .name == "v1" and .served == true)' >/dev/null

api_res=$(k api-resources --api-group=platform.example --no-headers)
grep -Eq '^databases[[:space:]]+db[[:space:]]+platform\.example/v1' <<<"$api_res"

# Validate live Kubernetes API JSON captured before deletion.
ns_ts=$(k get namespace exercise-34 -o jsonpath='{.metadata.creationTimestamp}')
[[ -n "$ns_ts" ]]
[[ -s "$work/main-db.json" ]]

jq -e --arg ns_ts "$ns_ts" '
  def ts: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
  .apiVersion == "platform.example/v1" and
  .kind == "Database" and
  .metadata.name == "main-db" and
  .metadata.namespace == "exercise-34" and
  ((.metadata.uid // "") | test("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")) and
  ((.metadata.resourceVersion // "") | test("^[0-9]+$")) and
  (.metadata.generation // 0) >= 1 and
  ((.metadata.creationTimestamp // "1970-01-01T00:00:00Z") | ts) >= ($ns_ts | ts) and
  .spec.engine == "postgres" and
  .spec.replicas == 2 and
  .spec.storage == "10Gi"' "$work/main-db.json" >/dev/null

# Confirm main-db was deleted from exercise-34.
set +e
err=$(k -n exercise-34 get database.platform.example main-db 2>&1)
rc=$?
set -e
[[ "$rc" -ne 0 ]]
grep -Eqi 'not found|NotFound' <<<"$err"
