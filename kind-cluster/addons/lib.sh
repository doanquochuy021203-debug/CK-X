#!/usr/bin/env bash

ckx_timeout() {
  case "${CKX_ADDON_TIMEOUT:-300}" in
    ''|*[!0-9]*) echo "CKX_ADDON_TIMEOUT must be a positive integer" >&2; return 2 ;;
    0) echo "CKX_ADDON_TIMEOUT must be greater than zero" >&2; return 2 ;;
  esac
  printf '%s' "${CKX_ADDON_TIMEOUT:-300}"
}

ckx_context_check() {
  local ctx="$1"
  if ! kubectl --context "$ctx" config view --minify >/dev/null 2>&1; then
    echo "Context '$ctx' does not exist or is not configured" >&2
    return 2
  fi
  if ! kubectl --context "$ctx" get --raw=/healthz >/dev/null 2>&1; then
    echo "Kubernetes API for context '$ctx' is not responding" >&2
    return 2
  fi
}

ckx_wait() {
  local ctx="$1" description="$2" timeout="$3" check_fn="$4" started now
  started=$(date +%s)
  while true; do
    if "$check_fn" "$ctx"; then return 0; fi
    now=$(date +%s)
    if (( now - started >= timeout )); then
      echo "Timed out waiting for $description in context '$ctx' after ${timeout}s" >&2
      kubectl --context "$ctx" get pods -A -o wide >&2 || true
      kubectl --context "$ctx" get events -A --sort-by=.lastTimestamp >&2 || true
      return 1
    fi
    echo "Waiting for $description ($((now-started))/${timeout}s)"
    sleep 5
  done
}

ckx_deployment_ready() {
  kubectl --context "$1" -n "$2" rollout status deployment/"$3" --timeout=5s >/dev/null 2>&1
}

ckx_elapsed() {
  local now
  now=$(date +%s)
  printf '%s' "$((now - $1))"
}

ckx_range_from_cidr() {
  local cidr="$1" ip prefix a b c d ipnum mask network broadcast first last
  [[ "$cidr" == */* ]] || return 1
  ip="${cidr%/*}"; prefix="${cidr#*/}"
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || return 1
  [[ "$prefix" =~ ^[0-9]{1,2}$ ]] || return 1
  IFS=. read -r a b c d <<< "$ip"
  (( 10#$a <= 255 && 10#$b <= 255 && 10#$c <= 255 && 10#$d <= 255 && 10#$prefix <= 32 )) || return 1
  ipnum=$(( (10#$a << 24) | (10#$b << 16) | (10#$c << 8) | 10#$d ))
  prefix=$((10#$prefix))
  if (( prefix == 0 )); then mask=0; else mask=$(( (0xffffffff << (32-prefix)) & 0xffffffff )); fi
  network=$(( ipnum & mask )); broadcast=$(( network | (0xffffffff ^ mask) ))
  (( broadcast - network >= 34 )) || return 1
  first=$(( broadcast - 31 )); last=$(( broadcast - 1 ))
  printf '%d.%d.%d.%d-%d.%d.%d.%d' $(((first >> 24)&255)) $(((first >> 16)&255)) $(((first >> 8)&255)) $((first&255)) $(((last >> 24)&255)) $(((last >> 16)&255)) $(((last >> 8)&255)) $((last&255))
}

ckx_ipv4_subnets_from_json() {
  grep -o '"Subnet"[[:space:]]*:[[:space:]]*"[^"]*"' | sed -e 's/^.*:[[:space:]]*"\(.*\)"$/\1/' | grep -v ':'
}

ckx_metallb_range_from_ipam_json() {
  local cidr range
  while IFS= read -r cidr; do
    if range=$(ckx_range_from_cidr "$cidr"); then
      printf '%s\n' "$range"
      return 0
    fi
  done < <(printf '%s' "$1" | ckx_ipv4_subnets_from_json)
  return 1
}
