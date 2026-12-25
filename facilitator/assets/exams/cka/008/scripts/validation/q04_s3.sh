#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 04
k -n exercise-04 get serviceaccount dev-sa >/dev/null
k get clusterrole node-viewer -o json | jq -e '
  def expand:
    [.rules[]? as $r | ($r.apiGroups // [])[] as $g | ($r.resources // [])[] as $res | ($r.verbs // [])[] as $v | "\($g)|\($res)|\($v)"] | unique | sort;
  expand == [
    "|nodes|get",
    "|nodes|list"
  ]'
k get clusterrolebinding dev-node-access -o json | jq -e '
  .roleRef.apiGroup == "rbac.authorization.k8s.io" and
  .roleRef.kind == "ClusterRole" and
  .roleRef.name == "node-viewer" and
  any(.subjects[]?; .kind == "ServiceAccount" and .name == "dev-sa" and .namespace == "exercise-04")'
expect_can() {
  local want=$1; shift
  local got
  got=$(k auth can-i "$@" --as=system:serviceaccount:exercise-04:dev-sa 2>/dev/null || true)
  if [[ "$got" != "$want" ]]; then
    echo "FAIL: can-i $* -> '$got' (expected '$want')"
    exit 1
  fi
}
expect_can yes get nodes
expect_can yes list nodes
expect_can no delete nodes
expect_can no create nodes
expect_can no patch nodes
expect_can no watch nodes
