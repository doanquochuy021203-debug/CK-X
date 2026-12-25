#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 21
cj_json=$(k -n exercise-21 get cronjob hourly-backup -o json)
jq -e '
  def cmd_str: ((.command // []) + (.args // [])) | map(tostring) | join(" ");
  .spec.schedule == "0 * * * *" and
  .spec.successfulJobsHistoryLimit == 3 and
  ((.spec.suspend // false) == false) and
  ([.spec.jobTemplate.spec.template.spec.volumes[]? | select(has("configMap")) | .configMap.name] | length > 0) and
  any(.spec.jobTemplate.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]37$")) and
    (cmd_str | test("backup-script[.]sh")) and
    ((.volumeMounts // []) | length > 0))' <<< "$cj_json"
cj_uid=$(jq -r '.metadata.uid // empty' <<< "$cj_json")
cm_names=$(jq -r '[.spec.jobTemplate.spec.template.spec.volumes[]? | select(has("configMap")) | .configMap.name] | unique | .[]' <<< "$cj_json")
has_script_cm=false
for cm in $cm_names; do
  if k -n exercise-21 get configmap "$cm" -o json 2>/dev/null | jq -e '(.data["backup-script.sh"] // "") | contains("Backup complete")' >/dev/null; then
    has_script_cm=true
    break
  fi
done
[[ "$has_script_cm" == "true" ]]
manual_job=$(k -n exercise-21 get jobs -o json | jq -r --arg uid "$cj_uid" '
  [.items[] | select(
    any(.metadata.ownerReferences[]?; .kind == "CronJob" and .name == "hourly-backup" and .uid == $uid) and
    (.status.succeeded // 0) >= 1 and
    any(.status.conditions[]?; .type == "Complete" and .status == "True")
  )][0].metadata.name // empty')
[[ -n "$manual_job" ]]
manual_logs=$(k -n exercise-21 logs "job/${manual_job}" --all-pods=true)
grep -Fq 'Backup started at ' <<< "$manual_logs"
grep -Fq 'Backup complete' <<< "$manual_logs"
