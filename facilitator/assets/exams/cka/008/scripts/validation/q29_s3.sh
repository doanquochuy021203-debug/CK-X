#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c4 29
cp=cka-c4-control-plane
readyz=$(k --request-timeout=5s get --raw=/readyz 2>/dev/null || true)
[ "$readyz" = "ok" ] || { echo "API server /readyz is '${readyz:-unreachable}', not ok" >&2; exit 1; }
ckx-node "$cp" <<'NODE'
set -u
api_urls=$(sed -n "s/.*--etcd-servers=\\([^\"'[:space:]]*\\).*/\\1/p" /etc/kubernetes/manifests/kube-apiserver.yaml | head -n 1)
etcd_urls=$(sed -n "s/.*--listen-client-urls=\\([^\"'[:space:]]*\\).*/\\1/p" /etc/kubernetes/manifests/etcd.yaml | head -n 1)
[ -n "$api_urls" ] && [ -n "$etcd_urls" ] || { echo "missing etcd flags in manifests" >&2; exit 1; }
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
    echo "--etcd-servers entry '$a' does not match etcd.yaml '$etcd_urls'" >&2
    exit 1
  fi
done
[ "$matched" = "1" ] || { echo "no valid --etcd-servers entry matched etcd.yaml" >&2; exit 1; }
exit 0
NODE
k get node "$cp" -o json | jq -e '
  any(.status.conditions[]?; .type == "Ready" and .status == "True")
' >/dev/null || { echo "$cp is not Ready" >&2; exit 1; }
k get pods -A -o json | jq -e --arg cp "$cp" '
  (.items | length > 0) and
  any(.items[];
    .metadata.namespace == "kube-system" and
    .spec.nodeName == $cp and
    (.metadata.name | startswith("kindnet")) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True"))
' >/dev/null || { echo "pods -A check failed or kindnet is not Ready on $cp" >&2; exit 1; }
