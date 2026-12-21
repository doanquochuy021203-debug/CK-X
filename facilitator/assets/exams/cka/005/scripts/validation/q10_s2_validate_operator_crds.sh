#!/usr/bin/env bash
set -u
file=/home/candidate/exam/10/operator-crds.txt
[ -f "$file" ] || exit 1
expected=$(kubectl --context cka-c1 get crd -l app.kubernetes.io/part-of=widget-operator -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' | sort) || exit 1
actual=$(sed '/^[[:space:]]*$/d' "$file" | sort)
[ -n "$expected" ] && [ "$actual" = "$expected" ]
