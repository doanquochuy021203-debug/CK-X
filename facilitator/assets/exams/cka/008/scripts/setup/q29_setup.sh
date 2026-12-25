#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c4 29
reset_work
cp=cka-c4-control-plane
ckx-node "$cp" <<'NODE' || { echo "failed to inject broken etcd endpoint on $cp" >&2; exit 1; }
set -euo pipefail
mkdir -p /etc/kubernetes/.ckx-orig
orig=/etc/kubernetes/.ckx-orig/kube-apiserver.yaml
manifest=/etc/kubernetes/manifests/kube-apiserver.yaml
if [ ! -f "$orig" ]; then
  if grep -q -- '--etcd-servers=.*:2384' "$manifest"; then
    echo "error: kube-apiserver.yaml already points to :2384 and backup is missing" >&2
    exit 1
  fi
  cp -p "$manifest" "$orig"
fi
sed "s|--etcd-servers=[^\"'[:space:]]*|--etcd-servers=https://127.0.0.1:2384|" "$orig" > "$manifest.tmp"
grep -q -- '--etcd-servers=https://127\.0\.0\.1:2384' "$manifest.tmp"
mv -f "$manifest.tmp" "$manifest"
NODE

down=0
for i in $(seq 1 30); do
  if [ "$(k --request-timeout=5s get --raw=/readyz 2>/dev/null || true)" != "ok" ]; then
    down=1
    break
  fi
  if [ "$i" -eq 10 ]; then
    ckx-node "$cp" systemctl restart kubelet >/dev/null 2>&1 || true
  fi
  sleep 2
done
[ "$down" = "1" ] || echo "warning: kube-apiserver still responded ok to /readyz after injecting :2384" >&2
exit 0
