#!/usr/bin/env bash

script_dir=$(dirname "$(readlink -f "$0")")
source "$script_dir/lib.sh"
ctx="${1:-}"
version=controller-v1.14.2
started=$(date +%s)
if [[ -z "$ctx" ]]; then echo "Usage: install-ingress-nginx.sh <context>" >&2; exit 2; fi
ckx_context_check "$ctx" || exit 2
timeout=$(ckx_timeout) || exit 2
manifest="$script_dir/ingress-nginx/$version/deploy.yaml"
if [[ ! -r "$manifest" ]]; then echo "Missing vendored manifest: $manifest" >&2; exit 2; fi

if ! kubectl --context "$ctx" label nodes -l node-role.kubernetes.io/control-plane ingress-ready=true --overwrite; then
  echo "Could not label control-plane node(s) with ingress-ready=true" >&2; exit 1
fi
labeled=$(kubectl --context "$ctx" get nodes -l ingress-ready=true -o name 2>/dev/null | wc -l)
if (( labeled < 1 )); then echo "No node carries ingress-ready=true (no control-plane node found)" >&2; exit 1; fi

runtime_manifest=$(mktemp)
# Deployment.spec.template.spec.nodeSelector is an atomic map: a patch after apply would be dropped by the next apply and
# roll the pod. The vendored file stays untouched; the targeting and NodePort changes are made in the applied copy.
awk '
  /^---[[:space:]]*$/ { kind = ""; named = 0 }
  /^kind:[[:space:]]*Deployment[[:space:]]*$/ { kind = "Deployment" }
  /^kind:[[:space:]]*Service[[:space:]]*$/ { kind = "Service" }
  /^  name:[[:space:]]*ingress-nginx-controller[[:space:]]*$/ { named = 1 }
  kind == "Service" && named && /^  type:[[:space:]]*LoadBalancer[[:space:]]*$/ { print "  type: NodePort"; next }
  { print }
  kind == "Deployment" && named && /^      nodeSelector:[[:space:]]*$/ { print "        ingress-ready: \"true\"" }
' "$manifest" > "$runtime_manifest"
if ! grep -q 'ingress-ready: "true"' "$runtime_manifest" || ! grep -q '^  type: NodePort$' "$runtime_manifest"; then
  rm -f "$runtime_manifest"
  echo "Could not adapt the ingress-nginx manifest (nodeSelector/NodePort markers not found)" >&2; exit 1
fi
if ! kubectl --context "$ctx" apply --server-side --force-conflicts -f "$runtime_manifest"; then
  rm -f "$runtime_manifest"
  echo "Failed to apply ingress-nginx manifest" >&2; exit 1
fi
rm -f "$runtime_manifest"
ingress_ready() {
  kubectl --context "$1" -n ingress-nginx rollout status deployment/ingress-nginx-controller --timeout=5s >/dev/null 2>&1 &&
    kubectl --context "$1" get ingressclass nginx >/dev/null 2>&1
}
if ! ckx_wait "$ctx" ingress-nginx-controller "$timeout" ingress_ready; then exit 1; fi
echo "OK ingress-nginx $version $ctx $(ckx_elapsed "$started")"
