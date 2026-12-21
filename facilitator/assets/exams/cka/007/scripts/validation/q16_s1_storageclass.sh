#!/usr/bin/env bash
set -u
# Q16 s1: StorageClass single-writer uses rancher.io/local-path, WaitForFirstConsumer and reclaim policy Delete.
sc=$(kubectl --context cka-c1 get storageclass single-writer -o jsonpath='{.provisioner}|{.volumeBindingMode}|{.reclaimPolicy}' 2>/dev/null) || { echo 'StorageClass single-writer not found' >&2; exit 1; }
[ "$sc" = 'rancher.io/local-path|WaitForFirstConsumer|Delete' ] || { echo "StorageClass is '$sc'" >&2; exit 1; }
def=$(kubectl --context cka-c1 get storageclass single-writer -o jsonpath='{.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}')
[ "$def" = true ] && { echo 'single-writer must not be the default StorageClass' >&2; exit 1; }
exit 0
