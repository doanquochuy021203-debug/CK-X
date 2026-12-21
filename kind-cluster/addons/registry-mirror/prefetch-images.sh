#!/usr/bin/env bash
# Warm the pull-through cache: fetch the manifest and every blob of each image in images.txt through the
# matching mirror, so the cache holds complete images (containerd skips layers it already has from other
# images, which leaves holes in the cache). Usage: prefetch-images.sh [images.txt]
DIR=$(cd "$(dirname "$0")" && pwd)
LIST=${1:-$DIR/../images.txt}
PREFIX=${CKX_MIRROR_PREFIX:-ckx-mirror}
NETWORK=${CKX_MIRROR_NETWORK:-kind}
case "$(uname -m)" in x86_64) ARCH=amd64 ;; aarch64|arm64) ARCH=arm64 ;; *) ARCH=$(uname -m) ;; esac
ACCEPT='application/vnd.oci.image.index.v1+json,application/vnd.docker.distribution.manifest.list.v2+json,application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json'
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') | [prefetch] $*"; }
[ -r "$LIST" ] || { log "ERROR: image list $LIST not readable"; exit 2; }
declare -A ip
for suffix in docker k8s quay; do
  ip[$suffix]=$(docker inspect -f "{{(index .NetworkSettings.Networks \"$NETWORK\").IPAddress}}" "$PREFIX-$suffix" 2>/dev/null)
  [ -n "${ip[$suffix]}" ] || { log "ERROR: mirror $PREFIX-$suffix not found on network $NETWORK"; exit 1; }
done
fetch_manifest() { curl -fsS --retry 3 --retry-delay 2 -m 120 -H "Accept: $ACCEPT" "$1"; }
started=$(date +%s); ok=0; failed=0
while read -r ref; do
  ref=${ref%%#*}; ref=$(echo "$ref" | tr -d '[:space:]'); [ -n "$ref" ] || continue
  registry=${ref%%/*}; path=${ref#*/}
  case "$registry" in docker.io) suffix=docker ;; registry.k8s.io) suffix=k8s ;; quay.io) suffix=quay ;; *) log "SKIP $ref (no mirror for $registry)"; continue ;; esac
  if [[ "$path" == *@* ]]; then repo=${path%%@*}; reference=${path#*@}; repo=${repo%:*}; else repo=${path%:*}; reference=${path##*:}; fi
  base="http://${ip[$suffix]}:5000/v2/$repo"
  t0=$(date +%s)
  if ! manifest=$(fetch_manifest "$base/manifests/$reference"); then log "FAIL $ref (manifest)"; failed=$((failed + 1)); continue; fi
  if echo "$manifest" | jq -e '.manifests' >/dev/null 2>&1; then
    digest=$(echo "$manifest" | jq -r --arg a "$ARCH" '[.manifests[] | select(.platform.os == "linux" and .platform.architecture == $a)][0].digest // empty')
    [ -n "$digest" ] || { log "FAIL $ref (no linux/$ARCH manifest)"; failed=$((failed + 1)); continue; }
    if ! manifest=$(fetch_manifest "$base/manifests/$digest"); then log "FAIL $ref (platform manifest)"; failed=$((failed + 1)); continue; fi
  fi
  blobs=$(echo "$manifest" | jq -r '.config.digest, .layers[].digest' 2>/dev/null)
  [ -n "$blobs" ] || { log "FAIL $ref (no blobs in manifest)"; failed=$((failed + 1)); continue; }
  bytes=0; bad=0
  for b in $blobs; do
    n=$(curl -fsS --retry 3 --retry-delay 2 -m 900 -o /dev/null -w '%{size_download}' "$base/blobs/$b") || { bad=1; break; }
    bytes=$((bytes + n))
  done
  if [ "$bad" = 0 ]; then ok=$((ok + 1)); log "OK $ref blobs=$(echo "$blobs" | wc -w) bytes=$bytes t=$(( $(date +%s) - t0 ))s"; else failed=$((failed + 1)); log "FAIL $ref (blob $b)"; fi
done < "$LIST"
log "DONE ok=$ok failed=$failed total=$(( $(date +%s) - started ))s"
[ "$failed" = 0 ]
