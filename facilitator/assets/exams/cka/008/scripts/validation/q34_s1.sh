#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 34

k get crd databases.platform.example -o json | jq -e '
  any(.status.conditions[]?; .type == "Established" and .status == "True") and
  .spec.group == "platform.example" and
  .spec.scope == "Namespaced" and
  .spec.names.plural == "databases" and
  any(.spec.names.shortNames[]?; . == "db") and
  any(.spec.versions[]?; .name == "v1" and .served == true)' >/dev/null

[[ -s "$work/crd-info.txt" ]]
expected=$(k get crd databases.platform.example \
  -o jsonpath='{.spec.group}{"/"}{.spec.versions[?(@.served==true)].name}{" "}{.spec.scope}{" "}{.spec.names.plural}{" "}{.spec.names.shortNames[0]}')
actual=$(xargs < "$work/crd-info.txt")
[[ "$actual" == "$expected" ]]

[[ -s "$work/explain.txt" ]]
grep -Eq '^GROUP:[[:space:]]+platform\.example[[:space:]]*$' "$work/explain.txt"
grep -Eq '^KIND:[[:space:]]+Database[[:space:]]*$' "$work/explain.txt"
grep -Eq '^VERSION:[[:space:]]+v1[[:space:]]*$' "$work/explain.txt"
grep -Eq 'engine[[:space:]]+<string>' "$work/explain.txt"
grep -Eq 'replicas[[:space:]]+<integer>' "$work/explain.txt"
grep -Eq 'storage[[:space:]]+<string>' "$work/explain.txt"
grep -Eq '^FIELD:[[:space:]]+engine[[:space:]]+<string>' "$work/explain.txt"
