#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
mkdir -p /tmp/exam
rm -f /tmp/exam/configmap-audit.json
k -n default delete rolebinding/config-auditor role/config-auditor sa/config-auditor cm/release-settings --ignore-not-found --timeout=60s
k -n default create configmap release-settings --from-literal=channel=stable
k -n default create sa config-auditor
k -n default create role config-auditor --verb=get --resource=configmaps --resource-name=release-settings
k -n default create rolebinding config-auditor --role=config-auditor --serviceaccount=default:config-auditor
# Use a short-lived identity so audit.user is the actual ServiceAccount.
ca=$(mktemp)
trap 'rm -f "$ca"' EXIT
k config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$ca"
server=$(k config view --minify -o jsonpath='{.clusters[0].cluster.server}')
token=$(k -n default create token config-auditor --duration=10m)
headers=$(printf 'header = "Authorization: Bearer %s"\n' "$token" |
  curl --config - -fsS --max-time 10 --retry 2 --retry-all-errors --cacert "$ca" -D - -o /dev/null \
  "$server/api/v1/namespaces/default/configmaps/release-settings")
audit_id=$(awk 'tolower($1)=="audit-id:" {print $2}' <<< "$headers" | tr -d '\r')
[[ -n $audit_id ]]
logged() {
  ckx-node cka-c1-control-plane grep -F "$audit_id" /var/log/kubernetes/audit.log | check -s '
    any(.[]; .stage=="ResponseComplete" and .user.username=="system:serviceaccount:default:config-auditor" and
      .objectRef.name=="release-settings" and .responseStatus.code==200)'
}
retry 10 logged
