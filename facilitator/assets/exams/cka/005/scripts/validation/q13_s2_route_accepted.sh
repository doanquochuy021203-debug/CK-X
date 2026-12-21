#!/usr/bin/env bash
set -u
i=0; status=
while [ "$i" -lt 30 ]; do
  status=$(kubectl --context cka-c1 -n gw-lab get httproute app-route -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status} {end}' 2>/dev/null) || status=
  case " $status " in *' Accepted=True '*) exit 0 ;; esac
  sleep 2
  i=$((i + 1))
done
exit 1
