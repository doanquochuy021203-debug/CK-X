#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=secure-app
pod="ckx-v-13-$$-$RANDOM"
# Cheap checks: default-allow also passes the probes below, so require the egress policy first.
kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress >/dev/null 2>&1 || { echo 'NetworkPolicy secure-app/api-egress does not exist' >&2; exit 1; }
sel=$(kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress -o jsonpath='{.spec.podSelector.matchLabels.app}' 2>/dev/null)
[ "$sel" = api ] || { echo "api-egress does not select app=api (matchLabels.app='$sel')" >&2; exit 1; }
types=$(kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress -o jsonpath='{.spec.policyTypes[*]}' 2>/dev/null)
case " $types " in *' Egress '*) ;; *) echo "api-egress policyTypes '$types' does not include Egress" >&2; exit 1 ;; esac
pg_ip=$(kubectl --context "$ctx" -n db get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[ -n "$pg_ip" ] || { echo 'Service db/postgres not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --labels=app=api --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
# Give Calico a moment to program the policy for the new endpoint, then retry (bounded).
sleep 5
i=0; body=; dns=
while [ "$i" -lt 10 ]; do
  # DNS (UDP/TCP 53 to kube-dns) must resolve the Service name to its ClusterIP; accept both busybox formats.
  dns=$(timeout 20 kubectl --context "$ctx" -n "$ns" exec "$pod" -- nslookup postgres.db.svc.cluster.local. 2>/dev/null) || true
  # By name: needs DNS and TCP 5432 to app=postgres.
  body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 5 -qO- http://postgres.db.svc.cluster.local:5432/ 2>/dev/null) || body=
  # "Address: <ip>" (new busybox) or "Address 1: <ip> <name>" (old); the server line ends with ":53" and never matches.
  if printf '%s\n' "$dns" | sed -n 's/^Address[ 0-9]*:[[:space:]]*//p' | awk '{print $1}' | grep -qxF "$pg_ip" && [ "$body" = pg ]; then
    exit 0
  fi
  sleep 3
  i=$((i + 1))
done
echo "from an app=api pod: DNS for postgres.db ok? (expected $pg_ip) / TCP 5432 body='$body'" >&2
printf '%s\n' "$dns" >&2
exit 1
