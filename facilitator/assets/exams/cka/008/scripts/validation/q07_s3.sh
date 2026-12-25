#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 07
[[ -s "$work/sts-3.json" && -s "$work/sts-4.json" && -s "$work/sts-2.json" ]]
sts_uid=$(jq -r '.metadata.uid // empty' "$work/sts-3.json")
[[ -n "$sts_uid" ]]
[[ "$(jq -r '.metadata.uid // empty' "$work/sts-4.json")" == "$sts_uid" ]]
[[ "$(jq -r '.metadata.uid // empty' "$work/sts-2.json")" == "$sts_uid" ]]
k get namespace exercise-07 >/dev/null
k -n exercise-07 get svc mysql -o json | jq -e '
  .spec.clusterIP == "None" and
  .spec.selector.app == "mysql" and
  any(.spec.ports[]?; .port == 3306)'
err=$(k -n exercise-07 get statefulset mysql 2>&1 || true)
grep -qi 'not found' <<< "$err"
k -n exercise-07 get pods -l app=mysql -o json | jq -e '(.items | length) == 0'
for i in 0 1 2 3; do
  k -n exercise-07 get pvc "data-mysql-${i}" -o json | jq -e '
    def bytes:
      if endswith("Ki") then rtrimstr("Ki") | tonumber * 1024
      elif endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576
      elif endswith("Gi") then rtrimstr("Gi") | tonumber * 1073741824
      elif endswith("Ti") then rtrimstr("Ti") | tonumber * 1099511627776
      elif endswith("K") or endswith("k") then .[:-1] | tonumber * 1000
      elif endswith("M") then rtrimstr("M") | tonumber * 1000000
      elif endswith("G") then rtrimstr("G") | tonumber * 1000000000
      else tonumber end;
    .status.phase == "Bound" and
    (.spec.accessModes | index("ReadWriteOnce") != null) and
    (.spec.resources.requests.storage | bytes) == 1073741824'
done
