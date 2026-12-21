#!/usr/bin/env bash
set -u
node=cka-c2-worker
# A crash-looping kubelet is briefly "active" between restarts, so require the same main PID to stay active for 15 s.
state() { ckx-node "$node" systemctl show kubelet -p ActiveState -p UnitFileState -p ExecMainPID 2>/dev/null | sort | tr '\n' ' '; }
first=$(state)
case "$first" in
  *ActiveState=active*) ;;
  *) echo "kubelet is not active: $first" >&2; exit 1 ;;
esac
case "$first" in
  *UnitFileState=enabled*) ;;
  *) echo "kubelet is not enabled: $first" >&2; exit 1 ;;
esac
case "$first" in
  *ExecMainPID=0\ *|*ExecMainPID=\ *) echo "kubelet has no main process: $first" >&2; exit 1 ;;
esac
sleep 15
second=$(state)
[ "$first" = "$second" ] || { echo "kubelet restarted or changed state: $first -> $second" >&2; exit 1; }
exit 0
