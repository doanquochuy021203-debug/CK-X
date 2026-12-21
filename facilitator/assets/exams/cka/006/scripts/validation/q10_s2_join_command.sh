#!/usr/bin/env bash
set -u
ctx=cka-c2
f=/home/candidate/exam/10/cp-join.sh
[ -s "$f" ] || { echo "$f is missing or empty" >&2; exit 1; }
# Join continuation lines, drop comments, keep the kubeadm join command, turn --flag=value into --flag value.
line=$(sed -e ':a' -e '/\$/N; s/\\n/ /; ta' "$f" | tr -d "\r\"'" | grep -v '^[[:space:]]*#' | grep -E 'kubeadm[[:space:]]+join' | head -n 1 | sed -E 's/(--[a-z-]+)=/\1 /g')
read -r -a w <<<"$line"
endpoint='' tok='' hash='' key='' cp=0
for ((i = 0; i < ${#w[@]}; i++)); do
  case "${w[i]}" in
    join) [ "$i" -gt 0 ] && [ "${w[i-1]}" = kubeadm ] && endpoint=${w[i+1]:-} ;;
    --token) tok=${w[i+1]:-} ;;
    --discovery-token-ca-cert-hash) hash=${w[i+1]:-} ;;
    --certificate-key) key=${w[i+1]:-} ;;
    --control-plane) cp=1 ;;
  esac
done
[ "$endpoint" = cka-c2-control-plane:6443 ] || { echo "join endpoint is '$endpoint'" >&2; exit 1; }
[ "$cp" = 1 ] || { echo 'missing --control-plane' >&2; exit 1; }
[[ $key =~ ^[a-f0-9]{64}$ ]] || { echo 'certificate key is not 64 hex characters' >&2; exit 1; }
[[ $tok =~ ^([a-z0-9]{6})\.([a-z0-9]{16})$ ]] || { echo 'token has an invalid format' >&2; exit 1; }
tid=${BASH_REMATCH[1]}
tsec=${BASH_REMATCH[2]}
[[ $hash =~ ^sha256:[a-f0-9]{64}$ ]] || { echo 'CA hash has an invalid format' >&2; exit 1; }
# The token must exist, match, allow authentication and not be expired.
row=$(kubectl --context "$ctx" -n kube-system get secret "bootstrap-token-$tid" -o json 2>/dev/null \
  | jq -r '[(.data["token-secret"] // "" | @base64d), (.data["usage-bootstrap-authentication"] // "" | @base64d), (.data.expiration // "" | @base64d)] | @tsv' 2>/dev/null)
IFS=$'\t' read -r sec auth exp <<<"$row"
[ "${sec:-}" = "$tsec" ] || { echo "token $tid does not exist in cka-c2" >&2; exit 1; }
[ "${auth:-}" = true ] || { echo "token $tid cannot be used for authentication" >&2; exit 1; }
if [ -n "${exp:-}" ]; then
  e=$(date -d "$exp" +%s 2>/dev/null) || exit 1
  [ "$e" -gt "$(date +%s)" ] || { echo "token $tid is expired" >&2; exit 1; }
fi
# The discovery hash must be the sha256 of the public key of the cka-c2 cluster CA.
real=$(ckx-node cka-c2-control-plane 'openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | openssl rsa -pubin -outform der 2>/dev/null | openssl dgst -sha256 -hex | sed "s/^.* //"' 2>/dev/null | tr -d '\r[:space:]')
[[ $real =~ ^[a-f0-9]{64}$ ]] || { echo 'cannot compute the CA hash on cka-c2-control-plane' >&2; exit 1; }
[ "$hash" = "sha256:$real" ] || { echo 'discovery-token-ca-cert-hash does not match the cka-c2 CA' >&2; exit 1; }
exit 0
