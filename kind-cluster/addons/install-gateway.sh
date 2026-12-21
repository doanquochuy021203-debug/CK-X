#!/usr/bin/env bash

script_dir=$(dirname "$(readlink -f "$0")")
source "$script_dir/lib.sh"
ctx="${1:-}"
api_version=v1.6.1
version=v1.10.1
started=$(date +%s)
if [[ -z "$ctx" ]]; then echo "Usage: install-gateway.sh <context>" >&2; exit 2; fi
ckx_context_check "$ctx" || exit 2
timeout=$(ckx_timeout) || exit 2
api_manifest="$script_dir/gateway-api/$api_version/standard-install.yaml"
eg_manifest="$script_dir/envoy-gateway/$version/install.yaml"
eg_crds="$script_dir/envoy-gateway/$version/envoy-gateway-crds.yaml"
for manifest in "$api_manifest" "$eg_manifest" "$eg_crds"; do
  if [[ ! -r "$manifest" ]]; then echo "Missing vendored manifest: $manifest" >&2; exit 2; fi
done

if ! kubectl --context "$ctx" -n metallb-system get deployment controller >/dev/null 2>&1; then
  echo "WARNING: MetalLB is not installed in context '$ctx'; Gateway data-plane Services of type LoadBalancer will stay without EXTERNAL-IP. Run install-metallb.sh first." >&2
fi
if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f "$api_manifest"; then
  echo "Failed to apply Gateway API standard CRDs" >&2; exit 1
fi
if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f "$eg_crds"; then
  echo "Failed to apply Envoy Gateway CRDs" >&2; exit 1
fi
crds_established() {
  kubectl --context "$1" wait --for=condition=Established --timeout=5s \
    crd/gatewayclasses.gateway.networking.k8s.io crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io \
    crd/envoyproxies.gateway.envoyproxy.io crd/securitypolicies.gateway.envoyproxy.io >/dev/null 2>&1
}
if ! ckx_wait "$ctx" 'Gateway-API-and-Envoy-CRDs-Established' "$timeout" crds_established; then exit 1; fi

runtime_manifest=$(mktemp)
# install.yaml bundles experimental Gateway API CRDs; the vendored file stays untouched and CRD documents are dropped here.
awk '
  function flush() { if (doc != "" && !crd) printf "%s", doc; doc = ""; crd = 0 }
  /^---[[:space:]]*$/ { flush(); doc = "---\n"; next }
  /^kind:[[:space:]]*CustomResourceDefinition[[:space:]]*$/ { crd = 1 }
  { doc = doc $0 "\n" }
  END { flush() }
' "$eg_manifest" > "$runtime_manifest"
if [[ ! -s "$runtime_manifest" ]]; then
  rm -f "$runtime_manifest"
  echo "Filtered Envoy Gateway manifest is empty" >&2; exit 1
fi
if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f "$runtime_manifest"; then
  rm -f "$runtime_manifest"
  echo "Failed to apply Envoy Gateway resources" >&2; exit 1
fi
rm -f "$runtime_manifest"
envoy_ready() { kubectl --context "$1" -n envoy-gateway-system rollout status deployment/envoy-gateway --timeout=5s >/dev/null 2>&1; }
if ! ckx_wait "$ctx" envoy-gateway-controller "$timeout" envoy_ready; then exit 1; fi

if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata:
  name: envoy
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
YAML
then echo "Failed to apply GatewayClass envoy" >&2; exit 1; fi
gatewayclass_accepted() {
  status=$(kubectl --context "$1" get gatewayclass envoy -o 'jsonpath={.status.conditions[?(@.type=="Accepted")].status}' 2>/dev/null) || return 1
  [[ "$status" == True ]]
}
if ! ckx_wait "$ctx" 'GatewayClass-envoy-Accepted=True' "$timeout" gatewayclass_accepted; then exit 1; fi
echo "OK gateway $version $ctx $(ckx_elapsed "$started")"
