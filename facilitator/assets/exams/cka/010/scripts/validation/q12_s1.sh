#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
object=/tmp/exam/database.json
[[ -s $object ]]
jq -e '.apiVersion=="example.com/v1alpha1" and .kind=="Database" and .metadata.name=="sample-db" and .metadata.namespace=="default" and
  .spec=={"engine":"PostgreSQL","version":"16"} and (.metadata.uid|length)>0 and (.metadata.resourceVersion|length)>0' "$object" >/dev/null
audit | jq -se --slurpfile saved "$object" '
  $saved[0] as $db | any(.[]; .objectRef.resource=="databases" and .objectRef.namespace=="default" and
    (.responseStatus.code==201 or .responseStatus.code==200) and .responseObject.metadata.uid==$db.metadata.uid and
    .responseObject.metadata.creationTimestamp==$db.metadata.creationTimestamp and
    .responseObject.metadata.resourceVersion==$db.metadata.resourceVersion and .responseObject.spec==$db.spec)' >/dev/null
