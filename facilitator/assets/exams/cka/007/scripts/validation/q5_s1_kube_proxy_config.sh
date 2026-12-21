#!/usr/bin/env bash
# shellcheck disable=SC2015 # "A && B || { fail; }" is the intended guard pattern
set -u
ctx=cka-c3
ns='svc-lab'
k() { kubectl --context "$ctx" --request-timeout=15s "$@"; }
# The orders Service and Deployment must be the ones created by the setup (not deleted/recreated or reshaped).
duid=$(k -n kube-system get configmap ckx-q5 -o jsonpath='{.data.deployment}' 2>/dev/null)
suid=$(k -n kube-system get configmap ckx-q5 -o jsonpath='{.data.service}' 2>/dev/null)
[ -n "$duid" ] && [ -n "$suid" ] || { echo 'reference data kube-system/ckx-q5 is missing' >&2; exit 1; }
[ "$(k -n "$ns" get deployment orders -o jsonpath='{.metadata.uid}' 2>/dev/null)" = "$duid" ] || { echo 'Deployment svc-lab/orders was deleted or recreated' >&2; exit 1; }
[ "$(k -n "$ns" get service orders -o jsonpath='{.metadata.uid}' 2>/dev/null)" = "$suid" ] || { echo 'Service svc-lab/orders was deleted or recreated' >&2; exit 1; }
svc=$(k -n "$ns" get service orders -o jsonpath='{.spec.type} {.spec.selector.app} {.spec.ports[0].port} {.spec.ports[0].nodePort}' 2>/dev/null)
[ "$svc" = 'NodePort orders 80 30090' ] || { echo "Service svc-lab/orders was changed: $svc" >&2; exit 1; }
# Cheap: the --config argument of the DaemonSet must name a file that the kube-proxy ConfigMap provides.
cfgs=$(k -n kube-system get ds kube-proxy -o jsonpath='{range .spec.template.spec.containers[0].command[*]}{@}{"\n"}{end}{range .spec.template.spec.containers[0].args[*]}{@}{"\n"}{end}' 2>/dev/null | grep -- '^--config=')
[ "$(printf '%s\n' "$cfgs" | grep -c .)" = 1 ] || { echo "expected exactly one --config argument, got: $cfgs" >&2; exit 1; }
cfg=${cfgs#--config=}
vol=$(k -n kube-system get ds kube-proxy -o jsonpath='{.spec.template.spec.volumes[?(@.configMap.name=="kube-proxy")].name}' 2>/dev/null)
[ -n "$vol" ] || { echo 'the kube-proxy ConfigMap is not mounted by the DaemonSet' >&2; exit 1; }
mnt=$(k -n kube-system get ds kube-proxy -o jsonpath="{.spec.template.spec.containers[0].volumeMounts[?(@.name==\"$vol\")].mountPath}" 2>/dev/null)
mnt=${mnt%/}
[ -n "$mnt" ] && [ "${cfg%/*}" = "$mnt" ] || { echo "--config=$cfg is not in the ConfigMap mount $mnt" >&2; exit 1; }
# shellcheck disable=SC2016 # go-template, not shell
keys=$(k -n kube-system get configmap kube-proxy -o go-template='{{range $k, $v := .data}}{{$k}}{{"\n"}}{{end}}' 2>/dev/null)
printf '%s\n' "$keys" | grep -qxF -- "${cfg##*/}" || { echo "ConfigMap kube-proxy has no key ${cfg##*/}" >&2; exit 1; }
# Behaviour: kube-proxy pods with this argument are Ready on cka-c3-control-plane and cka-c3-control-plane3
# (control-plane2 and the worker may be broken by other questions).
ready_on() {
  k -n kube-system get pods -l k8s-app=kube-proxy --field-selector "spec.nodeName=$1" \
    -o jsonpath='{range .items[*]}{.metadata.deletionTimestamp} {.spec.containers[0].command}{.spec.containers[0].args} {.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null \
    | grep -v '^20[0-9][0-9]-' | grep -F -- "\"--config=$cfg\"" | grep -q ' True$'
}
for _ in $(seq 1 30); do
  ready_on cka-c3-control-plane && ready_on cka-c3-control-plane3 && exit 0
  sleep 3
done
echo 'kube-proxy is not Ready with the fixed configuration on cka-c3-control-plane and cka-c3-control-plane3' >&2
exit 1
