#!/bin/bash
# Sourced by each setup and grading step with its own context.
set -euo pipefail
context=$1
k() { kubectl --context "$context" "$@"; }
check() { jq -e "$@" >/dev/null; }
namespace() { k create namespace "$1" --dry-run=client -o yaml | k apply -f -; }
fresh() {
  k delete namespace "$1" --ignore-not-found --timeout=120s
  k create namespace "$1"
}
retry() {
  local attempts=$1
  shift
  until "$@"; do
    attempts=$((attempts - 1))
    (( attempts > 0 )) || return 1
    sleep 2
  done
}
ready() { k -n "$1" wait --for=condition=Ready "pod/$2" --timeout="$3"; }
# A client error or an unavailable API is never evidence of admission rejection.
rejected() {
  local pattern=$1 output
  shift
  if output=$(k "$@" 2>&1); then return 1; fi
  grep -qiF "$pattern" <<< "$output"
}
