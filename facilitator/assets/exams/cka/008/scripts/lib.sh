# Sourced with the target context and a two-digit question number.
set -euo pipefail
context=$1
work=/tmp/exam/$2
k() { kubectl --context "$context" "$@"; }
reset_work() {
  mkdir -p "$work"
  find "$work" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
}
reset_ns() { k delete namespace "$@" --ignore-not-found --timeout=120s; }
ready() { k -n "$1" wait --for=condition=Ready "pod/$2" --timeout="${3:-15s}"; }
