#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 04
k -n exercise-04 get serviceaccount dev-sa >/dev/null
k -n exercise-04 get role pod-manager >/dev/null
k -n exercise-04 get rolebinding dev-pod-access >/dev/null
expect_can() {
  local want=$1; shift
  local got
  got=$(k auth can-i "$@" --as=system:serviceaccount:exercise-04:dev-sa 2>/dev/null || true)
  if [[ "$got" != "$want" ]]; then
    echo "FAIL: can-i $* -> '$got' (expected '$want')"
    exit 1
  fi
}
for v in get list watch create delete; do
  expect_can yes "$v" pods -n exercise-04
done
expect_can yes get services -n exercise-04
expect_can yes list services -n exercise-04
expect_can no delete services -n exercise-04
expect_can no create services -n exercise-04
expect_can no watch services -n exercise-04
expect_can no list pods -n default
expect_can no delete pods -n default
expect_can no delete deployments.apps -n exercise-04
expect_can no get pods --subresource=log -n exercise-04
