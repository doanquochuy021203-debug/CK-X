#!/bin/sh

# ===============================================================================
#   KIND Cluster Setup Entrypoint Script
#   Purpose: Initialize Docker and create Kind cluster
# ===============================================================================

echo "$(date '+%Y-%m-%d %H:%M:%S') | ===== INITIALIZATION STARTED ====="
echo "$(date '+%Y-%m-%d %H:%M:%S') | Executing container startup script..."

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

# Registry pull-through mirrors for kind nodes (cache volume lives in /var/lib/docker, which is persisted).
echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Starting registry mirrors"
if bash /opt/ckx/addons/registry-mirror/start-registry-mirror.sh; then
    # Warm the cache with every pinned image in the background; does not delay readiness.
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Prefetching images through mirrors in background (log: /var/log/ckx-prefetch.log)"
    (bash /opt/ckx/addons/registry-mirror/prefetch-images.sh 2>&1 | tee /var/log/ckx-prefetch.log) &
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') | [WARNING] Registry mirrors failed to start; kind nodes will pull directly from upstream registries"
fi

#add user for ssh access
adduser -S -D -H -s /sbin/nologin -G sshd sshd

#start ssh service
/usr/sbin/sshd -D &

#install k3d
echo "$(date '+%Y-%m-%d %H:%M:%S') | [INFO] Installing k3d"
TAG=v5.8.3 bash /usr/local/bin/k3d-install.sh

sleep 10
touch /ready

# Keep container running
tail -f /dev/null