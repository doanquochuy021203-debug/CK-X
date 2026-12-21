#!/usr/bin/env bash
set -u
# Q17 s1: StorageClass local-fast with the requested fields is the one and only default StorageClass.
kc() { kubectl --context cka-c1 "$@"; }
sc=$(kc get storageclass local-fast -o jsonpath='{.provisioner}|{.volumeBindingMode}|{.reclaimPolicy}|{.allowVolumeExpansion}' 2>/dev/null) || { echo 'StorageClass local-fast not found' >&2; exit 1; }
[ "$sc" = 'rancher.io/local-path|WaitForFirstConsumer|Delete|true' ] || { echo "local-fast is '$sc'" >&2; exit 1; }
# One line per StorageClass: name|GA annotation|beta annotation; the admission plugin honours both.
defaults=$(kc get storageclass -o jsonpath='{range .items[*]}{.metadata.name}|{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}|{.metadata.annotations.storageclass\.beta\.kubernetes\.io/is-default-class}{"\n"}{end}' | awk -F'|' '$2 == "true" || $3 == "true" {print $1}')
[ "$defaults" = local-fast ] || { echo "default StorageClasses: $(printf '%s' "$defaults" | tr '\n' ' ')" >&2; exit 1; }
exit 0
