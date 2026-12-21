#!/usr/bin/env bash
set -u
f=/home/candidate/exam/10/cp-join.sh
[ -s "$f" ] || { echo "$f is missing or empty" >&2; exit 1; }
line=$(sed -e ':a' -e '/\$/N; s/\\n/ /; ta' "$f" | tr -d "\r\"'" | grep -v '^[[:space:]]*#' | grep -E 'kubeadm[[:space:]]+join' | head -n 1 | sed -E 's/(--[a-z-]+)=/\1 /g')
read -r -a w <<<"$line"
tok='' hash='' key=''
for ((i = 0; i < ${#w[@]}; i++)); do
  case "${w[i]}" in
    --token) tok=${w[i+1]:-} ;;
    --discovery-token-ca-cert-hash) hash=${w[i+1]:-} ;;
    --certificate-key) key=${w[i+1]:-} ;;
  esac
done
# Strict formats: these values are passed to a remote shell below.
[[ $tok =~ ^[a-z0-9]{6}\.[a-z0-9]{16}$ ]] || { echo 'token has an invalid format' >&2; exit 1; }
[[ $hash =~ ^sha256:[a-f0-9]{64}$ ]] || { echo 'CA hash has an invalid format' >&2; exit 1; }
[[ $key =~ ^[a-f0-9]{64}$ ]] || { echo 'certificate key is not 64 hex characters' >&2; exit 1; }
# Decrypt the uploaded kubeadm-certs Secret with the key, from a throw-away kindest/node container on the kind network.
image='kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5'
name="ckx-v-10-$$-$RANDOM"
ssh_opts=(-n -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR)
rm_cmd="docker rm -f $name"
run_cmd="docker run --rm --name $name --network kind --entrypoint kubeadm $image join phase control-plane-prepare download-certs cka-c2-control-plane:6443 --token $tok --discovery-token-ca-cert-hash $hash --control-plane --certificate-key $key"
# shellcheck disable=SC2029,SC2317 # values were validated above and are meant to expand locally; cleanup runs from trap
cleanup() { ssh "${ssh_opts[@]}" candidate@k8s-api-server "$rm_cmd" >/dev/null 2>&1; }
trap cleanup EXIT
# shellcheck disable=SC2029
if ! timeout 90 ssh "${ssh_opts[@]}" candidate@k8s-api-server "$run_cmd" >/dev/null 2>&1; then
  echo 'the certificate key does not decrypt kube-system/kubeadm-certs' >&2
  exit 1
fi
exit 0
