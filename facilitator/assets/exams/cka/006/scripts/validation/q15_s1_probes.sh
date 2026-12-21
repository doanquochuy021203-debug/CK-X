#!/usr/bin/env bash
set -u
# Q15 s1: startupProbe, original livenessProbe and readinessProbe on container ledger with the exact values.
k() { kubectl --context cka-c1 -n ha-app "$@"; }
c='.spec.template.spec.containers[?(@.name=="ledger")]'
startup=$(k get deployment ledger -o jsonpath="{$c.startupProbe.httpGet.path}|{$c.startupProbe.httpGet.port}|{$c.startupProbe.periodSeconds}|{$c.startupProbe.failureThreshold}" 2>/dev/null) || exit 1
[ "$startup" = '/healthz|8080|5|12' ] || { echo "startupProbe is '$startup'" >&2; exit 1; }
liveness=$(k get deployment ledger -o jsonpath="{$c.livenessProbe.httpGet.path}|{$c.livenessProbe.httpGet.port}|{$c.livenessProbe.initialDelaySeconds}|{$c.livenessProbe.failureThreshold}") || exit 1
[ "$liveness" = '/healthz|8080|5|2' ] || { echo "livenessProbe is '$liveness'" >&2; exit 1; }
readiness=$(k get deployment ledger -o jsonpath="{$c.readinessProbe.httpGet.path}|{$c.readinessProbe.httpGet.port}") || exit 1
[ "$readiness" = '/healthz|8080' ] || { echo "readinessProbe is '$readiness'" >&2; exit 1; }
exit 0
