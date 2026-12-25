#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 07
[[ -s "$work/sts-3.json" && -s "$work/pods-3.json" && -s "$work/dns.txt" ]]
k -n exercise-07 get svc mysql -o json | jq -e '
  .spec.clusterIP == "None" and
  .spec.selector.app == "mysql" and
  any(.spec.ports[]?; .port == 3306)'
sts_uid=$(jq -r '.metadata.uid // empty' "$work/sts-3.json")
[[ -n "$sts_uid" ]]
jq -e '
  def bytes:
    if endswith("Ki") then rtrimstr("Ki") | tonumber * 1024
    elif endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576
    elif endswith("Gi") then rtrimstr("Gi") | tonumber * 1073741824
    elif endswith("Ti") then rtrimstr("Ti") | tonumber * 1099511627776
    elif endswith("K") or endswith("k") then .[:-1] | tonumber * 1000
    elif endswith("M") then rtrimstr("M") | tonumber * 1000000
    elif endswith("G") then rtrimstr("G") | tonumber * 1000000000
    else tonumber end;
  .kind == "StatefulSet" and
  .metadata.name == "mysql" and
  .metadata.namespace == "exercise-07" and
  .spec.serviceName == "mysql" and
  .spec.replicas == 3 and
  (.status.readyReplicas // 0) == 3 and
  any(.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$")) and
    any(.ports[]?; .containerPort == 3306) and
    any(.volumeMounts[]?; .name == "data" and (.mountPath | rtrimstr("/")) == "/data")) and
  any(.spec.volumeClaimTemplates[]?;
    .metadata.name == "data" and
    (.spec.accessModes | index("ReadWriteOnce") != null) and
    (.spec.resources.requests.storage | bytes) == 1073741824)' "$work/sts-3.json"
jq -e --arg uid "$sts_uid" '
  def pod($n): [.items[] | select(.metadata.name == $n and .metadata.namespace == "exercise-07")][0];
  def ok_pod($p; $claim):
    $p != null and
    any($p.metadata.ownerReferences[]?; .kind == "StatefulSet" and .name == "mysql" and .uid == $uid) and
    any($p.status.conditions[]?; .type == "Ready" and .status == "True") and
    any($p.spec.volumes[]?; .persistentVolumeClaim.claimName == $claim);
  (pod("mysql-0")) as $p0 | (pod("mysql-1")) as $p1 | (pod("mysql-2")) as $p2 |
  ok_pod($p0; "data-mysql-0") and
  ok_pod($p1; "data-mysql-1") and
  ok_pod($p2; "data-mysql-2") and
  (($p0.metadata.creationTimestamp | fromdateiso8601) <= ($p1.metadata.creationTimestamp | fromdateiso8601)) and
  (($p1.metadata.creationTimestamp | fromdateiso8601) <= ($p2.metadata.creationTimestamp | fromdateiso8601))' "$work/pods-3.json"
pod0_ip=$(jq -r '.items[] | select(.metadata.name == "mysql-0") | .status.podIP // empty' "$work/pods-3.json")
[[ -n "$pod0_ip" ]]
pod0_ip_re=${pod0_ip//./\\.}
dns_out=$(cat "$work/dns.txt")
grep -Fq 'mysql-0.mysql.exercise-07.svc.cluster.local' <<< "$dns_out"
grep -Eq "(^|[^0-9.])${pod0_ip_re}([^0-9.]|$)" <<< "$dns_out"
