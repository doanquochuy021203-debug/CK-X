#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 17
[[ -s $work/node-kubelet-status.txt ]] || { echo "missing $work/node-kubelet-status.txt" >&2; exit 1; }
[[ -s $work/node-kubelet-pid ]] || { echo "missing $work/node-kubelet-pid" >&2; exit 1; }
found_dbg=0
for ns in exercise-17 default; do
  if k -n "$ns" get pods -o json 2>/dev/null | jq -e '
    any(.items[];
      (.spec.containers // []) as $ctrs |
      .spec.nodeName == "cka-c1-worker" and
      any(.spec.volumes[]?; .hostPath.path == "/" and (.name as $vn |
        any($ctrs[];
          (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")) and
          any(.volumeMounts[]?; .name == $vn and .mountPath == "/host")
        )
      ))
    )
  ' >/dev/null; then
    found_dbg=1
    break
  fi
done
[ "$found_dbg" = "1" ] || { echo "no busybox:1.36 node debug Pod mounting / at /host found on cka-c1-worker" >&2; exit 1; }
grep -Eq '^[[:space:]]*active[[:space:]]*$' "$work/node-kubelet-status.txt" || { echo "node-kubelet-status.txt does not show active" >&2; exit 1; }
got_pid=$(tr -d '\r' < "$work/node-kubelet-pid" | xargs)
real_pid=$(ckx-node cka-c1-worker systemctl show -p MainPID --value kubelet 2>/dev/null | tr -d '\r' | tail -n 1 || true)
[[ $got_pid =~ ^[0-9]+$ && $got_pid -gt 0 && $got_pid == "$real_pid" ]] || { echo "node-kubelet-pid '$got_pid' does not match live kubelet MainPID '${real_pid:-missing}'" >&2; exit 1; }
