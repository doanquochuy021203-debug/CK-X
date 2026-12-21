#!/usr/bin/env bash
set -u
ctx=cka-c2
ns=dns-lab
pod="ckx-v-5-$$-$RANDOM"
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
# Fail fast: without a ready kube-dns endpoint no lookup can succeed.
ready=$(kubectl --context "$ctx" -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o json 2>/dev/null \
  | jq -r '.items[] | .endpoints[]? | select(.conditions.ready == true) | .addresses[0]' 2>/dev/null | grep -c .)
[ "${ready:-0}" -ge 1 ] || { echo 'kube-dns has no ready endpoints' >&2; exit 1; }
kip=$(kubectl --context "$ctx" -n default get service kubernetes -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
wip=$(kubectl --context "$ctx" -n "$ns" get service web -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
ipre='^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'
[[ $kip =~ $ipre && $wip =~ $ipre ]] || { echo 'cannot read ClusterIPs of kubernetes / dns-lab/web' >&2; exit 1; }
# The probe pod runs on the control plane (workers may be NotReady because of other questions).
overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c2-control-plane"},"tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}'
# shellcheck disable=SC2016 # expanded by the shell inside the probe pod
script='for i in $(seq 1 20); do
  nslookup kubernetes.default.svc.cluster.local 2>/dev/null | grep -Eq "^Address( 1)?: $KIP( |\$)" &&
  nslookup web.dns-lab.svc.cluster.local 2>/dev/null | grep -Eq "^Address( 1)?: $WIP( |\$)" && { echo resolved-both; exit 0; }
  sleep 3
done
exit 1'
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --env="KIP=$kip" --env="WIP=$wip" --overrides="$overrides" --command -- sh -c "$script" >/dev/null 2>&1 || exit 1
phase=
for _ in $(seq 1 50); do
  phase=$(kubectl --context "$ctx" -n "$ns" get pod "$pod" -o jsonpath='{.status.phase}' 2>/dev/null)
  case "$phase" in Succeeded|Failed) break ;; esac
  sleep 2
done
[ "$phase" = Succeeded ] || { echo "DNS probe pod ended with phase '$phase'" >&2; exit 1; }
kubectl --context "$ctx" -n "$ns" logs "$pod" 2>/dev/null | grep -qx resolved-both
