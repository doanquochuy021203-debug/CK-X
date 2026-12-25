# Sourced by setup and validation scripts on the jumphost.
set -euo pipefail
context=$1
k() { kubectl --context "$context" "$@"; }
namespace() { k create namespace "$1" --dry-run=client -o yaml | k apply -f -; }
remove() { k delete "$@" --ignore-not-found --timeout=120s; }
rollout() { k -n "$1" rollout status "$2" --timeout=150s; }
ready() { k -n "$1" wait --for=condition=Ready "pod/$2" --timeout=15s; }
audit() {
  ckx-node cka-c1-control-plane cat /var/log/kubernetes/audit.log |
    jq -Rc 'fromjson? | select(.stage=="ResponseComplete" and (.requestURI | contains("dryRun") | not))'
}
