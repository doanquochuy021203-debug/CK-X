# CK-X addons

Layout: `<addon>/<version>/` holds the vendored upstream manifests and a `SOURCE.txt` (URL, download date, sha256). Vendored files are never edited; the installers adjust things at apply time. Installers read only local files, so no network is needed to install.

| Addon | Directory | Files |
| --- | --- | --- |
| MetalLB v0.16.1 | `metallb/v0.16.1/` | `metallb-native.yaml` |
| ingress-nginx controller-v1.14.2 (kind provider) | `ingress-nginx/controller-v1.14.2/` | `deploy.yaml` |
| Gateway API CRDs v1.6.1 (standard channel) | `gateway-api/v1.6.1/` | `standard-install.yaml` |
| Envoy Gateway v1.10.1 | `envoy-gateway/v1.10.1/` | `install.yaml`, `envoy-gateway-crds.yaml` |

`images.txt` lists every image the manifests (and Envoy Gateway's built-in defaults) reference, along with the images needed by exam workloads and validators. Besides addon images, it includes the seven v1.37.0 control-plane images that the v1.36.4-to-v1.37.0 offline kubeadm upgrade pulls through containerd, plus pinned workload and validator images such as nginx, busybox, pause and curlimages/curl. All listed images are on docker.io, registry.k8s.io or quay.io and are prefetched through the registry mirrors.

Recommended order: Calico, metrics-server, MetalLB, ingress-nginx, Gateway. Install MetalLB before Gateway: Envoy Gateway creates a LoadBalancer Service per Gateway, which needs MetalLB for an EXTERNAL-IP. Without MetalLB, GatewayClass `envoy` still becomes Accepted but Gateway Services stay `<pending>`; install-gateway.sh prints a warning in that case.

Usage (any working directory, every script takes the kube context as first argument):

    install-metallb.sh <context> [<start-ip>-<end-ip>]
    install-ingress-nginx.sh <context>
    install-gateway.sh <context>

Exit codes: 0 success (last line `OK <addon> <version> <context> <seconds>`), 1 failure or timeout, 2 bad usage, unknown context, API not answering, missing manifest or invalid range. Scripts are idempotent (server-side apply with `--force-conflicts`) and do not use `set -e`.

Environment:
- `CKX_ADDON_TIMEOUT`: readiness timeout in seconds per wait (default 300).
- `CKX_METALLB_RANGE`: IP range for MetalLB, same as the second argument.

MetalLB range: if no range is given the script runs `docker network inspect kind -f '{{json .IPAM.Config}}'` and takes the last 31 addresses below the broadcast address of the first IPv4 subnet of at least /26 (172.18.0.0/16 gives 172.18.255.224-172.18.255.254, 10.89.0.0/24 gives 10.89.0.224-10.89.0.254). IPv6 subnets are ignored. No jq is needed. The jumphost has no Docker daemon, so the range should be computed where Docker exists (k8s-api-server, e.g. in env-setup-kind) and passed as argument or `CKX_METALLB_RANGE`. Pool and advertisement are named `ckx-pool`.

ingress-nginx: the kind manifest tolerates control-plane taints and uses hostPort 80/443, but kind nodes carry no `ingress-ready` label. The script labels control-plane nodes `ingress-ready=true` and applies a runtime copy of the manifest in which the controller Deployment nodeSelector includes `ingress-ready: "true"` (fixed node, stable hostPort) and the controller Service is `NodePort` instead of `LoadBalancer` (no post-apply patch: nodeSelector is an atomic map, so a patch would be reverted and the pod rolled on every re-run). IngressClass `nginx` is not made default.

Gateway: Envoy Gateway v1.10.1 bundles Gateway API v1.6.1 (its compatibility matrix lists no other version), so Gateway API CRDs v1.6.1 are pinned. The `install.yaml` bundle contains experimental Gateway API CRDs, which the safe-upgrades admission policy would refuse on top of standard ones, so the script applies the standard CRDs and `envoy-gateway-crds.yaml` first, waits for them to be Established, then applies `install.yaml` with every CustomResourceDefinition document filtered out, and finally creates GatewayClass `envoy` (controllerName `gateway.envoyproxy.io/gatewayclass-controller`) and waits for Accepted=True.
