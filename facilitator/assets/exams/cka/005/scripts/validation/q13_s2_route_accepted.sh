#!/usr/bin/env bash
set -u
# Fail fast: nothing to wait for until HTTPRoute app-route exists.
kubectl --context cka-c1 -n gw-lab get httproute app-route >/dev/null 2>&1 || { echo 'HTTPRoute gw-lab/app-route does not exist' >&2; exit 1; }
i=0; status=
while [ "$i" -lt 30 ]; do
  status=$(kubectl --context cka-c1 -n gw-lab get httproute app-route -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status} {end}' 2>/dev/null) || status=
  case " $status " in *' Accepted=True '*) exit 0 ;; esac
  sleep 2
  i=$((i + 1))
done
echo "HTTPRoute app-route is not Accepted: $status" >&2
exit 1
