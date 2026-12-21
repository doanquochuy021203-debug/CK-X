#!/usr/bin/env bash

script_dir=$(dirname "$(readlink -f "$0")")
source "$script_dir/lib.sh"
ctx="${1:-}"
range="${2:-${CKX_METALLB_RANGE:-}}"
version=v0.16.1
started=$(date +%s)
if [[ -z "$ctx" ]]; then echo "Usage: install-metallb.sh <context> [<ip-range>]" >&2; exit 2; fi
ckx_context_check "$ctx" || exit 2
timeout=$(ckx_timeout) || exit 2
manifest="$script_dir/metallb/$version/metallb-native.yaml"
if [[ ! -r "$manifest" ]]; then echo "Missing vendored manifest: $manifest" >&2; exit 2; fi

calculate_range() {
  local ipam range
  if ! command -v docker >/dev/null 2>&1; then
    echo "IP range is required: pass <ip-range> or set CKX_METALLB_RANGE; this host has no docker CLI/daemon" >&2
    return 1
  fi
  ipam=$(docker network inspect kind -f '{{json .IPAM.Config}}') || { echo "docker network inspect kind failed" >&2; return 1; }
  if range=$(ckx_metallb_range_from_ipam_json "$ipam"); then
    printf '%s' "$range"
    return 0
  fi
  echo "No usable IPv4 subnet of at least /26 found in Docker network kind: $ipam" >&2
  return 1
}

if [[ -z "$range" ]]; then range=$(calculate_range) || exit 2; fi
if [[ ! "$range" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}-[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
  echo "Invalid IPv4 range '$range'; expected start-end" >&2; exit 2
fi
if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f "$manifest"; then echo "Failed to apply MetalLB manifest" >&2; exit 1; fi
metallb_ready() {
  kubectl --context "$1" -n metallb-system rollout status deployment/controller --timeout=5s >/dev/null 2>&1 &&
    kubectl --context "$1" -n metallb-system rollout status daemonset/speaker --timeout=5s >/dev/null 2>&1 &&
    kubectl --context "$1" get validatingwebhookconfigurations.admissionregistration.k8s.io metallb-webhook-configuration >/dev/null 2>&1
}
if ! ckx_wait "$ctx" MetalLB-controller-webhook "$timeout" metallb_ready; then exit 1; fi

applied=0
for ((attempt=1; attempt<=12; attempt++)); do
  if kubectl --context "$ctx" apply --server-side --force-conflicts -f - <<YAML
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: ckx-pool
  namespace: metallb-system
spec:
  addresses:
  - $range
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: ckx-pool
  namespace: metallb-system
spec:
  ipAddressPools:
  - ckx-pool
YAML
  then applied=1; break; fi
  echo "MetalLB webhook not ready; retry $attempt/12"
  sleep 5
done
if (( applied == 0 )); then echo "MetalLB CR apply failed after 12 attempts" >&2; kubectl --context "$ctx" get pods -n metallb-system -o wide >&2 || true; kubectl --context "$ctx" get events -n metallb-system --sort-by=.lastTimestamp >&2 || true; exit 1; fi
echo "OK metallb $version $ctx $(ckx_elapsed "$started")"
