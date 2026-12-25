#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 17
[[ -s $work/pod-ps.txt ]] || { echo "missing $work/pod-ps.txt" >&2; exit 1; }
[[ -s $work/pod-http.txt ]] || { echo "missing $work/pod-http.txt" >&2; exit 1; }
grep -qi 'nginx' "$work/pod-ps.txt" || { echo "pod-ps.txt does not show nginx processes" >&2; exit 1; }
grep -qi 'Welcome to nginx!' "$work/pod-http.txt" || { echo "pod-http.txt does not contain the nginx response body" >&2; exit 1; }
k -n exercise-17 get pod broken-app -o json | jq -e '
  any(.spec.ephemeralContainers[]?; .targetContainerName == "broken-app" and (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")))
' >/dev/null || { echo "broken-app is missing the targeted busybox:1.36 ephemeral container" >&2; exit 1; }
