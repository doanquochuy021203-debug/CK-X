#!/usr/bin/env bash
set -u
ctx=cka-c1
dir=/home/candidate/exam/7
mkdir -p "$dir" || exit 1
rm -f "$dir/anna.crt" "$dir/anna.kubeconfig"
kubectl --context "$ctx" create namespace dev-team --dry-run=client -o yaml | kubectl --context "$ctx" apply -f - || exit 1
kubectl --context "$ctx" delete csr anna --ignore-not-found=true || exit 1
kubectl --context "$ctx" -n dev-team delete role pod-reader --ignore-not-found=true || exit 1
# Remove every binding the candidate may have created for user anna (or to Role pod-reader).
kubectl --context "$ctx" get rolebindings -A -o json 2>/dev/null | jq -r '.items[]
  | select(any((.subjects // [])[]; .kind == "User" and .name == "anna") or (.metadata.namespace == "dev-team" and .roleRef.name == "pod-reader"))
  | "\(.metadata.namespace) \(.metadata.name)"' | while read -r bns bname; do
  kubectl --context "$ctx" -n "$bns" delete rolebinding "$bname" --ignore-not-found=true
done
kubectl --context "$ctx" get clusterrolebindings -o json 2>/dev/null | jq -r '.items[]
  | select(any((.subjects // [])[]; .kind == "User" and .name == "anna")) | .metadata.name' | while read -r bname; do
  kubectl --context "$ctx" delete clusterrolebinding "$bname" --ignore-not-found=true
done
# A small workload so "get pods" has something to show (controller-managed, never pinned to worker2).
kubectl --context "$ctx" -n dev-team get deployment web >/dev/null 2>&1 || kubectl --context "$ctx" -n dev-team create deployment web --image=nginx:1.27 --replicas=1 || exit 1
# Private key and CSR for CN=anna, O=dev: keep them if they are valid, otherwise (re)create them.
key=$dir/anna.key
csr=$dir/anna.csr
valid_pair() {
  [ -s "$key" ] && [ -s "$csr" ] || return 1
  openssl pkey -in "$key" -noout 2>/dev/null || return 1
  openssl req -in "$csr" -noout -verify >/dev/null 2>&1 || return 1
  subj=$(openssl req -in "$csr" -noout -subject -nameopt RFC2253 2>/dev/null) || return 1
  printf '%s' "$subj" | grep -Eq '(^|[=,])CN=anna(,|$)' || return 1
  printf '%s' "$subj" | grep -Eq '(^|[=,])O=dev(,|$)' || return 1
  [ "$(openssl req -in "$csr" -noout -pubkey 2>/dev/null)" = "$(openssl pkey -in "$key" -pubout 2>/dev/null)" ]
}
if ! valid_pair; then
  rm -f "$key" "$csr"
  openssl genrsa -out "$key" 2048 >/dev/null 2>&1 || exit 1
  openssl req -new -key "$key" -subj "/CN=anna/O=dev" -out "$csr" >/dev/null 2>&1 || exit 1
fi
chmod 600 "$key"
valid_pair || exit 1
exit 0
