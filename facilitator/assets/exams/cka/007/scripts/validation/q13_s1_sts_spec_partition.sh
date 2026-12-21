#!/usr/bin/env bash
set -u
# Q13 s1: same StatefulSet object (uid), template image nginx:1.27, RollingUpdate with partition 2, 4 replicas.
k() { kubectl --context cka-c1 -n sts-lab "$@"; }
want_uid=$(k get configmap ckx-q13 -o jsonpath='{.data.uid}' 2>/dev/null)
[ -n "$want_uid" ] || { echo 'ConfigMap sts-lab/ckx-q13 missing (re-run the question setup)' >&2; exit 1; }
s=$(k get statefulset kv -o jsonpath='{.metadata.uid}|{.spec.template.spec.containers[?(@.name=="nginx")].image}|{.spec.updateStrategy.type}|{.spec.updateStrategy.rollingUpdate.partition}|{.spec.replicas}' 2>/dev/null) \
  || { echo 'StatefulSet sts-lab/kv not found' >&2; exit 1; }
IFS='|' read -r uid image type part rep <<<"$s"
[ "$uid" = "$want_uid" ] || { echo "StatefulSet kv was deleted/recreated (uid $uid, expected $want_uid)" >&2; exit 1; }
[ "$image" = nginx:1.27 ] || { echo "template image is '$image', expected nginx:1.27" >&2; exit 1; }
[ "$type" = RollingUpdate ] || { echo "updateStrategy.type is '$type'" >&2; exit 1; }
[ "$part" = 2 ] || { echo "rollingUpdate.partition is '$part', expected 2" >&2; exit 1; }
[ "$rep" = 4 ] || { echo "spec.replicas is '$rep', expected 4" >&2; exit 1; }
exit 0
