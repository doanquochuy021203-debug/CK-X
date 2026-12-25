#!/usr/bin/env bash
PREFIX=${CKX_MIRROR_PREFIX:-ckx-mirror}
VOLUME=${CKX_MIRROR_VOLUME:-ckx-registry-cache}
NETWORK=${CKX_MIRROR_NETWORK:-kind}
IMAGE=${CKX_REGISTRY_IMAGE:-registry:3.1.3@sha256:0048f150f897f13caeb4874e7a9c581792c6a7a101f60b024ddec7d81835cf89}
DIR=$(cd "$(dirname "$0")" && pwd)
if ! docker network inspect "$NETWORK" >/dev/null 2>&1; then docker network create "$NETWORK" || { echo "ERROR: cannot create network $NETWORK" >&2; exit 1; }; fi
if ! docker volume inspect "$VOLUME" >/dev/null 2>&1; then docker volume create "$VOLUME" || { echo "ERROR: cannot create volume $VOLUME" >&2; exit 1; }; fi
for name in docker.io registry.k8s.io quay.io; do
  case $name in docker.io) suffix=docker ;; registry.k8s.io) suffix=k8s ;; quay.io) suffix=quay ;; esac
  container="$PREFIX-$suffix"
  # A stopped mirror can still reference the old ID of a recreated kind network.
  # Recreate only that stopped container. Its cache lives in the named volume.
  if [ "$(docker inspect -f '{{.State.Status}}' "$container" 2>/dev/null)" = exited ]; then
    previous=$(docker inspect -f "{{with index .NetworkSettings.Networks \"$NETWORK\"}}{{.NetworkID}}{{end}}" "$container") || exit 1
    if [ -n "$previous" ] && [ "$previous" != "$(docker network inspect -f '{{.Id}}' "$NETWORK")" ]; then
      docker rm "$container" || exit 1
    fi
  fi
  if ! docker container inspect "$container" >/dev/null 2>&1; then
    args=(run -d --name "$container" --network "$NETWORK" --network-alias "$container" --restart unless-stopped -v "$VOLUME:/var/lib/registry" -v "$DIR/config-$name.yml:/etc/distribution/config.yml:ro")
    if [ "$name" = docker.io ]; then [ -z "${DOCKERHUB_USERNAME:-}" ] || args+=(-e REGISTRY_PROXY_USERNAME="$DOCKERHUB_USERNAME"); [ -z "${DOCKERHUB_PASSWORD:-}" ] || args+=(-e REGISTRY_PROXY_PASSWORD="$DOCKERHUB_PASSWORD"); fi
    docker "${args[@]}" "$IMAGE" || { echo "ERROR: failed to start $container" >&2; exit 1; }
  elif [ "$(docker inspect -f '{{.State.Running}}' "$container" 2>/dev/null)" != true ]; then docker start "$container" || { echo "ERROR: failed to start existing $container" >&2; exit 1; }; fi
done
ready=0
for attempt in $(seq 1 60); do
  ready=0
  for name in docker.io registry.k8s.io quay.io; do case $name in docker.io) suffix=docker ;; registry.k8s.io) suffix=k8s ;; quay.io) suffix=quay ;; esac; docker exec "$PREFIX-$suffix" sh -c 'wget -q -O /dev/null http://127.0.0.1:5000/v2/' >/dev/null 2>&1 && ready=$((ready + 1)); done
  printf 'registry mirrors ready: %s/3 (attempt %s/60)\n' "$ready" "$attempt"
  [ "$ready" -eq 3 ] && break
  sleep 2
done
if [ "$ready" -ne 3 ]; then echo "ERROR: mirrors not ready within 120 seconds" >&2; for name in docker.io registry.k8s.io quay.io; do case $name in docker.io) suffix=docker ;; registry.k8s.io) suffix=k8s ;; quay.io) suffix=quay ;; esac; docker logs --tail 30 "$PREFIX-$suffix"; done; exit 1; fi
for suffix in docker k8s quay; do docker inspect -f '{{.Name}} {{.State.Status}} {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$PREFIX-$suffix"; done
