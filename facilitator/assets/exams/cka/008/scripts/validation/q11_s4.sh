#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 11
cp=cka-c5-control-plane
[[ -s $work/audit-log-path ]] || { echo "missing $work/audit-log-path" >&2; exit 1; }
[[ -s $work/audit-policy-file ]] || { echo "missing $work/audit-policy-file" >&2; exit 1; }
[[ -s $work/denied-audit-event.json ]] || { echo "missing $work/denied-audit-event.json" >&2; exit 1; }
manifest=$(ckx-node "$cp" cat /etc/kubernetes/manifests/kube-apiserver.yaml 2>/dev/null | tr -d '\r' || true)
real_log=$(printf '%s\n' "$manifest" | sed -n "s/.*--audit-log-path=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1 || true)
real_policy=$(printf '%s\n' "$manifest" | sed -n "s/.*--audit-policy-file=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1 || true)
[[ -n $real_log && -n $real_policy ]] || { echo "audit flags missing from kube-apiserver.yaml on $cp" >&2; exit 1; }
got_log=$(tr -d '\r' < "$work/audit-log-path" | xargs)
got_policy=$(tr -d '\r' < "$work/audit-policy-file" | xargs)
[ "$got_log" = "$real_log" ] || { echo "audit-log-path '$got_log' does not match '$real_log'" >&2; exit 1; }
[ "$got_policy" = "$real_policy" ] || { echo "audit-policy-file '$got_policy' does not match '$real_policy'" >&2; exit 1; }
jq -e '
  type == "object" and
  ((.auditID // "") | length > 0) and
  .stage == "ResponseComplete" and
  .responseStatus.code == 403 and
  .user.username == "system:serviceaccount:exercise-11:audit-reader" and
  .objectRef.resource == "secrets" and
  .objectRef.namespace == "exercise-11" and
  (.verb == "list" or .verb == "get")
' "$work/denied-audit-event.json" >/dev/null || { echo "denied-audit-event.json is not a valid 403 RBAC-denied audit event for audit-reader" >&2; exit 1; }
audit_id=$(jq -r '.auditID' "$work/denied-audit-event.json")
[[ $audit_id =~ ^[A-Za-z0-9._:-]+$ ]] || { echo "invalid auditID format" >&2; exit 1; }
ckx-node "$cp" grep -F -- "$audit_id" "$real_log" 2>/dev/null \
  | tr -d '\r' \
  | jq -R 'fromjson? // empty' \
  | jq -es --arg id "$audit_id" 'any(.[]; .auditID == $id and .stage == "ResponseComplete" and .responseStatus.code == 403 and .user.username == "system:serviceaccount:exercise-11:audit-reader" and .objectRef.resource == "secrets" and .objectRef.namespace == "exercise-11")' >/dev/null \
  || { echo "auditID $audit_id not verified as a live 403 event in $real_log on $cp" >&2; exit 1; }
