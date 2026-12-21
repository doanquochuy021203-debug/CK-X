#!/usr/bin/env bash
set -u
ns=calico-repair
probe=ckx-v-11-$$-$RANDOM
# Fail fast: without the Calico DaemonSet and the 10.246.0.0/16 pool the probe pod can never get an address.
kubectl --context cka-c3 -n kube-system get daemonset calico-node >/dev/null 2>&1 || { echo 'calico-node DaemonSet is not installed' >&2; exit 1; }
cidrs=$(kubectl --context cka-c3 get ippools.crd.projectcalico.org -o jsonpath='{.items[*].spec.cidr}' 2>/dev/null || true)
case " $cidrs " in *" 10.246.0.0/16 "*) ;; *) echo 'no Calico IPPool with cidr 10.246.0.0/16' >&2; exit 1 ;; esac
trap 'kubectl --context cka-c3 -n "$ns" delete pod "$probe" --ignore-not-found --wait=false >/dev/null 2>&1 || true' EXIT
kubectl --context cka-c3 -n "$ns" create -f - <<EOF >/dev/null || exit 1
apiVersion: v1
kind: Pod
metadata:
  name: $probe
  namespace: $ns
spec:
  tolerations:
  - key: node-role.kubernetes.io/control-plane
    operator: Exists
    effect: NoSchedule
  containers:
  - name: probe
    image: busybox:1.36
    command: ["sh", "-c", "sleep 300"]
EOF
for _ in $(seq 1 60); do
  ip=$(kubectl --context cka-c3 -n "$ns" get pod "$probe" -o jsonpath='{.status.podIP}' 2>/dev/null || true)
  case "$ip" in 10.246.*) exit 0 ;; esac
  sleep 2
done
echo 'temporary pod did not receive an address in 10.246.0.0/16' >&2
exit 1
