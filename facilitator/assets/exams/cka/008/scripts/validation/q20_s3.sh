#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 20

k get namespace exercise-20-audit -o json | jq -e '
  .metadata.labels["pod-security.kubernetes.io/audit"] == "restricted" and
  ((.metadata.labels["pod-security.kubernetes.io/enforce"] // "privileged") == "privileged")' >/dev/null

pod_info=$(k -n exercise-20-audit get pods -o json | jq -er '
  [.items[] | select(
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[]; (.securityContext.privileged // false) == true))] |
  sort_by(.metadata.creationTimestamp) | last |
  [.metadata.name, .metadata.creationTimestamp] | @tsv')

IFS=$'\t' read -r pod_name pod_ts <<<"$pod_info"
[[ -n "$pod_name" && -n "$pod_ts" ]]

audit_lines=$(ckx-node cka-c1-control-plane 'grep -F "exercise-20-audit" /var/log/kubernetes/audit.log | grep -F "audit-violations" || true')
[[ -n "$audit_lines" ]]

ann=$(jq -R -r -s --arg pod "$pod_name" --arg pts "$pod_ts" '
  def ts: sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601;
  (($pts | ts) - 5) as $cutoff |
  split("\n") | map(select(length > 0) | fromjson? // empty) |
  map(select(
    .objectRef.namespace == "exercise-20-audit" and
    .objectRef.resource == "pods" and
    .objectRef.name == $pod and
    .verb == "create" and
    ((.responseStatus.code // 0) >= 200 and (.responseStatus.code // 0) < 300) and
    ((.annotations["pod-security.kubernetes.io/audit-violations"] // "") | length > 0) and
    (((.stageTimestamp // .requestReceivedTimestamp // "1970-01-01T00:00:00Z") | ts) >= $cutoff))) |
  last | .annotations["pod-security.kubernetes.io/audit-violations"] // empty' <<<"$audit_lines")

[[ -n "$ann" ]]
[[ -s "$work/audit-violations.txt" ]]

# Accept either the exact annotation value or the raw audit JSON line containing it.
saved_ann=$(jq -R -r -s '
  (try (fromjson | .annotations["pod-security.kubernetes.io/audit-violations"]) catch null) // .
' "$work/audit-violations.txt")
grep -Fq "$ann" <<<"$saved_ann"
