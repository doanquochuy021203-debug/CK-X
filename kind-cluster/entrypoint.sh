#!/bin/sh

# ===============================================================================
#   KIND Cluster Setup Entrypoint Script
#   Purpose: Initialize Docker and create Kind cluster
# ===============================================================================

echo "$(date '+%Y-%m-%d %H:%M:%S') | ===== INITIALIZATION STARTED ====="
echo "$(date '+%Y-%m-%d %H:%M:%S') | Executing container startup script..."

# Clear any stale readiness marker from a previous container run so Docker
# healthcheck does not report healthy before dockerd and sshd are ready.
rm -f /ready

# Set inotify limits for KIND; some Docker hosts do not allow changing sysctls.
sysctl -w fs.inotify.max_user_watches=524288 || true
sysctl -w fs.inotify.max_user_instances=512 || true

# Execute current entrypoint script
if [ -f /usr/local/bin/startup.sh ]; then
    sh /usr/local/bin/startup.sh &
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Default startup script not found at /usr/local/bin/startup.sh"
fi

# ===============================================================================
#   Docker Readiness Check
# ===============================================================================

echo "$(date '+%Y-%m-%d %H:%M:%S') | Checking Docker service status..."
DOCKER_CHECK_COUNT=0

# Wait for docker to be ready
while ! docker ps; do   
    DOCKER_CHECK_COUNT=$((DOCKER_CHECK_COUNT+1))
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [WAITING] Docker service not ready yet... (attempt $DOCKER_CHECK_COUNT)"
    sleep 5
done

echo "$(date '+%Y-%m-%d %H:%M:%S') | [SUCCESS] Docker service is ready and operational"

#pull kindest/node image
# docker pull kindest/node:$KIND_DEFAULT_VERSION
# Pull the pinned KIND node image without delaying readiness for k3d exams.
(docker pull "$KIND_DEFAULT_VERSION" > /tmp/kindest-node-pull.log 2>&1 || cat /tmp/kindest-node-pull.log) &
# Older node image for upgrade labs (version v1.36.4) and kind's HA load balancer image (controlPlanes 3).
# dockerd pulls these, not containerd, so the registry mirrors do not help. kind v0.33.0 checks the LB image
# with `docker inspect docker.io/envoyproxy/envoy:v1.36.2` (pkg/cluster/internal/loadbalancer/const.go), so tag the digest pull.
(docker pull "kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed" > /tmp/kindest-node-v1.36.4-pull.log 2>&1 || cat /tmp/kindest-node-v1.36.4-pull.log) &
(docker pull "envoyproxy/envoy:v1.36.2@sha256:4972515dd9a069b44beb43cebba7851596e72a8c61cd7a7c33d8f48efc5280ba" > /tmp/envoy-lb-pull.log 2>&1 \
    && docker tag "envoyproxy/envoy@sha256:4972515dd9a069b44beb43cebba7851596e72a8c61cd7a7c33d8f48efc5280ba" docker.io/envoyproxy/envoy:v1.36.2 >> /tmp/envoy-lb-pull.log 2>&1 \
    || cat /tmp/envoy-lb-pull.log) &

# Start SSH service immediately once Docker is ready so jumphost can connect
# without waiting on background image pulls or registry mirrors.
id sshd >/dev/null 2>&1 || adduser -S -D -H -s /sbin/nologin -G sshd sshd
/usr/sbin/sshd -D &

# Install k3d only if missing (normally pre-installed at image build time).
if ! command -v k3d >/dev/null 2>&1; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] k3d missing; installing k3d"
    TAG=v5.8.3 bash /usr/local/bin/k3d-install.sh || echo "$(date '+%Y-%m-%d %H:%M:%S') | [WARNING] k3d install failed"
fi

# Registry pull-through mirrors for kind nodes (run in background so mirror
# startup never blocks sshd or container readiness).
(
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Starting registry mirrors in background"
    if bash /opt/ckx/addons/registry-mirror/start-registry-mirror.sh; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Prefetching images through mirrors in background (log: /var/log/ckx-prefetch.log)"
        bash /opt/ckx/addons/registry-mirror/prefetch-images.sh 2>&1 | tee /var/log/ckx-prefetch.log
    else
        echo "$(date '+%Y-%m-%d %H:%M:%S') | [WARNING] Registry mirrors failed to start; kind nodes will pull directly from upstream registries"
    fi
) &

# Wait briefly for sshd to start listening before marking container ready.
for attempt in 1 2 3 4 5 6 7 8 9 10; do
    if nc -z 127.0.0.1 22 >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

touch /ready
echo "$(date '+%Y-%m-%d %H:%M:%S') | [SUCCESS] kind-cluster is ready (dockerd + sshd)"

# Keep container running
tail -f /dev/null
