#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c3 27
reset_work

for f in operator-crds.yaml tigera-operator.yaml custom-resources.yaml; do
  test -f "/tmp/exam-assets/scripts/vendor/${f}"
done

# Clean up any leftover test namespaces.
for ns in $(k get namespaces -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null | grep -E '^q27-(nettest|smoke|check)-' || true); do
  k delete namespace "$ns" --ignore-not-found --timeout=60s || true
done

# Idempotently remove any previous Tigera / Calico installation so cka-c3 returns to no-CNI state.
if k get installation.operator.tigera.io default >/dev/null 2>&1; then
  k delete installation.operator.tigera.io default --ignore-not-found --timeout=90s || \
    k patch installation.operator.tigera.io default --type=merge -p '{"metadata":{"finalizers":[]}}' || true
  k delete installation.operator.tigera.io default --ignore-not-found --timeout=30s || true
fi

if k get apiserver.operator.tigera.io default >/dev/null 2>&1; then
  k delete apiserver.operator.tigera.io default --ignore-not-found --timeout=60s || \
    k patch apiserver.operator.tigera.io default --type=merge -p '{"metadata":{"finalizers":[]}}' || true
  k delete apiserver.operator.tigera.io default --ignore-not-found --timeout=30s || true
fi

k delete --ignore-not-found --timeout=60s -f /tmp/exam-assets/scripts/vendor/custom-resources.yaml || true
k delete --ignore-not-found --timeout=90s -f /tmp/exam-assets/scripts/vendor/tigera-operator.yaml || true
reset_ns calico-apiserver calico-system tigera-operator || true

calico_crds=$(k get crd -o name 2>/dev/null | grep -E '(tigera\.io|projectcalico\.org)$' || true)
if [[ -n "$calico_crds" ]]; then
  for crd in $calico_crds; do
    res=${crd#customresourcedefinition.apiextensions.k8s.io/}
    if ! k delete "$crd" --ignore-not-found --timeout=30s >/dev/null 2>&1; then
      for obj in $(k get "$res" -A -o jsonpath='{range .items[*]}{.metadata.namespace}{":"}{.metadata.name}{"\n"}{end}' 2>/dev/null || true); do
        ns=${obj%%:*}
        name=${obj#*:}
        if [[ -n "$ns" ]]; then
          k -n "$ns" patch "$res" "$name" --type=merge -p '{"metadata":{"finalizers":[]}}' >/dev/null 2>&1 || true
        else
          k patch "$res" "$name" --type=merge -p '{"metadata":{"finalizers":[]}}' >/dev/null 2>&1 || true
        fi
      done
      k delete "$crd" --ignore-not-found --timeout=30s || true
    fi
  done
fi

for node in cka-c3-control-plane cka-c3-worker; do
  ckx-node "$node" '
    changed=0
    if ls /etc/cni/net.d/*calico* >/dev/null 2>&1; then
      rm -f /etc/cni/net.d/*calico*
      changed=1
    fi
    if ls /opt/cni/bin/calico* >/dev/null 2>&1; then
      rm -f /opt/cni/bin/calico*
      changed=1
    fi
    if [ -d /var/lib/calico ]; then
      rm -rf /var/lib/calico
      changed=1
    fi
    ip link del vxlan.calico 2>/dev/null || true
    ip link del tunl0 2>/dev/null || true
    if [ "$changed" -eq 1 ]; then
      systemctl restart kubelet
    fi
  '
done
