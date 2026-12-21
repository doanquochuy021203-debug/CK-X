#!/usr/bin/env bash
set -u
context=cka-c1
actual=$(kubectl --context "$context" get storageclass retain-wait -o jsonpath='{.provisioner}|{.volumeBindingMode}|{.reclaimPolicy}|{.allowVolumeExpansion}' 2>/dev/null) || exit 1
[ "$actual" = 'rancher.io/local-path|WaitForFirstConsumer|Retain|true' ]
