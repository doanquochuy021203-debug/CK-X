#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c4 29
ckx-node cka-c4-control-plane <<'NODE'
set -u
api_urls=$(sed -n "s/.*--etcd-servers=\\([^\"'[:space:]]*\\).*/\\1/p" /etc/kubernetes/manifests/kube-apiserver.yaml | head -n 1)
etcd_urls=$(sed -n "s/.*--listen-client-urls=\\([^\"'[:space:]]*\\).*/\\1/p" /etc/kubernetes/manifests/etcd.yaml | head -n 1)
[ -n "$api_urls" ] || { echo "missing --etcd-servers in kube-apiserver.yaml" >&2; exit 1; }
[ -n "$etcd_urls" ] || { echo "missing --listen-client-urls in etcd.yaml" >&2; exit 1; }
matched=0
IFS=',' read -r -a a_list <<< "$api_urls"
IFS=',' read -r -a e_list <<< "$etcd_urls"
for a in "${a_list[@]}"; do
  [ -n "$a" ] || continue
  ok_one=0
  for e in "${e_list[@]}"; do
    if [ "$a" = "$e" ]; then
      ok_one=1
      break
    fi
  done
  if [ "$ok_one" = "1" ]; then
    matched=1
  else
    echo "--etcd-servers entry '$a' does not match any --listen-client-urls entry in etcd.yaml ('$etcd_urls')" >&2
    exit 1
  fi
done
[ "$matched" = "1" ] || { echo "no valid --etcd-servers entry matched etcd.yaml" >&2; exit 1; }
exit 0
NODE
