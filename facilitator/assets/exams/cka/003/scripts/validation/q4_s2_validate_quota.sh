#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q4 S2: Verify ResourceQuota tight-quota allows at least 4 pods, 2 CPU, and 4Gi memory requests
cpu_to_millicores() {
  local val="$1"
  if [[ "$val" =~ ^([0-9]+)m$ ]]; then
    echo "${BASH_REMATCH[1]}"
  elif [[ "$val" =~ ^([0-9]+)(\.([0-9]+))?$ ]]; then
    local whole="${BASH_REMATCH[1]}"
    local frac="${BASH_REMATCH[3]}"
    frac="${frac}000"
    frac="${frac:0:3}"
    echo $(( 10#$whole * 1000 + 10#$frac ))
  else
    echo "-1"
  fi
}

mem_to_mib() {
  local val="$1"
  if [[ "$val" =~ ^([0-9]+)Ti$ ]]; then
    echo $(( ${BASH_REMATCH[1]} * 1048576 ))
  elif [[ "$val" =~ ^([0-9]+)Gi$ ]]; then
    echo $(( ${BASH_REMATCH[1]} * 1024 ))
  elif [[ "$val" =~ ^([0-9]+)Mi$ ]]; then
    echo "${BASH_REMATCH[1]}"
  elif [[ "$val" =~ ^([0-9]+)Ki$ ]]; then
    echo $(( ${BASH_REMATCH[1]} / 1024 ))
  elif [[ "$val" =~ ^([0-9]+)G$ ]]; then
    echo $(( ${BASH_REMATCH[1]} * 1000000000 / 1048576 ))
  elif [[ "$val" =~ ^([0-9]+)M$ ]]; then
    echo $(( ${BASH_REMATCH[1]} * 1000000 / 1048576 ))
  elif [[ "$val" =~ ^([0-9]+)$ ]]; then
    echo $(( ${BASH_REMATCH[1]} / 1048576 ))
  else
    echo "-1"
  fi
}

Q=$(kubectl get resourcequota tight-quota -n troubleshoot-quota -o jsonpath='{.spec.hard.pods}')
C=$(kubectl get resourcequota tight-quota -n troubleshoot-quota -o jsonpath='{.spec.hard.requests\.cpu}')
M=$(kubectl get resourcequota tight-quota -n troubleshoot-quota -o jsonpath='{.spec.hard.requests\.memory}')

[[ "$Q" =~ ^[0-9]+$ && "$Q" -ge 4 ]] || { echo "Expected pods >= 4, got '$Q'" >&2; exit 1; }

C_M=$(cpu_to_millicores "$C")
[[ "$C_M" -ge 2000 ]] || { echo "Expected requests.cpu >= 2 (2000m), got '$C'" >&2; exit 1; }

M_MI=$(mem_to_mib "$M")
[[ "$M_MI" -ge 4096 ]] || { echo "Expected requests.memory >= 4Gi (4096Mi), got '$M'" >&2; exit 1; }

echo "ResourceQuota tight-quota validated: pods=$Q, requests.cpu=$C, requests.memory=$M"
exit 0
