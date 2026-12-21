#!/usr/bin/env bash
set -u
ctx=cka-c3
node=cka-c3-worker
# 1) Back up kubelet.conf once, restore it, print the SHA-256 fingerprint of the kubelet client certificate it uses.
fp=$(ckx-node "$node" <<'NODE'
set -u
orig=/etc/kubernetes/.ckx-orig/kubelet.conf
conf=/etc/kubernetes/kubelet.conf
mkdir -p /etc/kubernetes/.ckx-orig || exit 1
[ -f "$orig" ] || cp -p "$conf" "$orig" || exit 1
cmp -s "$orig" "$conf" || cp "$orig" "$conf" || exit 1
grep -Eq '^[[:space:]]*server:[[:space:]]*https://cka-c3-external-load-balancer:6443[[:space:]]*$' "$orig" \
  || { echo "backup $orig does not use https://cka-c3-external-load-balancer:6443" >&2; exit 1; }
cert=$(sed -n 's/^[[:space:]]*client-certificate:[[:space:]]*//p' "$orig" | head -n 1 | tr -d "\"' \r")
if [ -n "$cert" ]; then
  openssl x509 -in "$cert" -noout -fingerprint -sha256 2>/dev/null | sed 's/^.*=//'
else
  sed -n 's/^[[:space:]]*client-certificate-data:[[:space:]]*//p' "$orig" | head -n 1 | base64 -d 2>/dev/null \
    | openssl x509 -noout -fingerprint -sha256 2>/dev/null | sed 's/^.*=//'
fi
NODE
) || exit 1
fp=$(printf '%s\n' "$fp" | tail -n 1 | tr -d '\r[:space:]')
[ -n "$fp" ] || { echo 'could not read the kubelet client certificate fingerprint' >&2; exit 1; }
# 2) Remember the original fingerprint (only the first time: a re-run must not record a re-issued certificate).
if ! kubectl --context "$ctx" -n kube-system get configmap ckx-q1 >/dev/null 2>&1; then
  kubectl --context "$ctx" -n kube-system create configmap ckx-q1 --from-literal=fingerprint="$fp" >/dev/null || exit 1
fi
# 3) Point the kubelet at a port the load balancer does not serve and restart it.
ckx-node "$node" <<'NODE' || exit 1
set -u
conf=/etc/kubernetes/kubelet.conf
sed -i 's#^\([[:space:]]*server:[[:space:]]*\)https://cka-c3-external-load-balancer:6443[[:space:]]*$#\1https://cka-c3-external-load-balancer:16443#' "$conf" || exit 1
grep -Eq '^[[:space:]]*server:[[:space:]]*https://cka-c3-external-load-balancer:16443$' "$conf" || exit 1
systemctl enable kubelet >/dev/null 2>&1
systemctl restart kubelet
exit 0
NODE
# The node stays Ready for about 40-50 s after kubelet stops posting status; wait (bounded) for NotReady.
for _ in $(seq 1 50); do
  ready=$(kubectl --context "$ctx" get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [ "$ready" != True ]; then exit 0; fi
  sleep 3
done
echo "Timed out waiting for $node to become NotReady" >&2
exit 1
