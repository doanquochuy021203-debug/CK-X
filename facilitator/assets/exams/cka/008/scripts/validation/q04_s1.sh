#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 04
k -n exercise-04 get serviceaccount dev-sa >/dev/null
k -n exercise-04 get role pod-manager -o json | jq -e '
  def expand:
    [.rules[]? as $r | ($r.apiGroups // [])[] as $g | ($r.resources // [])[] as $res | ($r.verbs // [])[] as $v | "\($g)|\($res)|\($v)"] | unique | sort;
  expand == [
    "|pods|create",
    "|pods|delete",
    "|pods|get",
    "|pods|list",
    "|pods|watch",
    "|services|get",
    "|services|list"
  ]'
k -n exercise-04 get rolebinding dev-pod-access -o json | jq -e '
  .roleRef.apiGroup == "rbac.authorization.k8s.io" and
  .roleRef.kind == "Role" and
  .roleRef.name == "pod-manager" and
  any(.subjects[]?; .kind == "ServiceAccount" and .name == "dev-sa" and (.namespace // "exercise-04") == "exercise-04")'
