#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ -s /tmp/exam/database.json ]]
uid=$(jq -er 'select(.metadata.name=="sample-db" and .metadata.namespace=="default")|.metadata.uid' /tmp/exam/database.json)
audit | jq -se --arg uid "$uid" 'any(.[]; .objectRef.resource=="databases" and .responseObject.metadata.uid==$uid)' >/dev/null
k get crd databases.example.com -o json | jq -e 'any(.spec.versions[]; .name=="v1alpha1" and .served) and any(.status.conditions[]; .type=="Established" and .status=="True")' >/dev/null
left=$(k -n default get databases.example.com sample-db --ignore-not-found -o name)
[[ -z $left ]]
