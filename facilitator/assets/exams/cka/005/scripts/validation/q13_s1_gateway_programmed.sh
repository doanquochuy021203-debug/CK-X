#!/usr/bin/env bash
set -u
# Fail fast: nothing to wait for until Gateway main-gw exists.
kubectl --context cka-c1 -n gw-lab get gateway main-gw >/dev/null 2>&1 || { echo 'Gateway gw-lab/main-gw does not exist' >&2; exit 1; }
i=0; status=
while [ "$i" -lt 30 ]; do
  status=$(kubectl --context cka-c1 -n gw-lab get gateway main-gw -o jsonpath='{range .status.conditions[*]}{.type}={.status} {end}' 2>/dev/null) || status=
  case " $status " in *' Programmed=True '*) exit 0 ;; esac
  sleep 2
  i=$((i + 1))
done
echo "Gateway main-gw is not Programmed: $status" >&2
exit 1
