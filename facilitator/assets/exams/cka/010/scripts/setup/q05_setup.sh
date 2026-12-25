#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
rm -f /tmp/exam/api.txt
k -n default apply -f - <<'YAML'
apiVersion: v1
kind: ServiceAccount
metadata: {name: report-poller}
---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata: {name: report-poller}
rules:
- apiGroups: [""]
  resources: [configmaps]
  resourceNames: [retired-report]
  verbs: [get]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata: {name: report-poller}
subjects:
- {kind: ServiceAccount, name: report-poller, namespace: default}
roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: report-poller}
YAML
# Only the missing retired report is readable. Use the actual SA identity.
remove -n default configmap retired-report
ca=$(mktemp)
trap 'rm -f "$ca"' EXIT
k config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$ca"
server=$(k config view --minify -o jsonpath='{.clusters[0].cluster.server}')
token=$(k -n default create token report-poller --duration=10m)
fetch() {
  printf 'header = "Authorization: Bearer %s"\n' "$token" |
    curl --config - --max-time 8 --cacert "$ca" -sS -o /dev/null -w '%{http_code}' "$server/api/v1/namespaces/default/configmaps/$1"
}
for attempt in {1..10}; do
  [[ $(fetch retired-report) == 404 ]] && break
  sleep 1
done
for i in {1..5}; do
  [[ $(fetch private-report) == 403 && $(fetch retired-report) == 404 ]]
done
for attempt in {1..10}; do
  if audit | jq -se '[.[] | select(.user.username=="system:serviceaccount:default:report-poller") | .responseStatus.code] | (map(select(.==403))|length)>=5 and (map(select(.==404))|length)>=5' >/dev/null; then
    exit 0
  fi
  sleep 1
done
exit 1
