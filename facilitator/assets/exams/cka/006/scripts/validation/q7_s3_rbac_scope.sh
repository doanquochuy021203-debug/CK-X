#!/usr/bin/env bash
set -u
ctx=cka-c1
can() { kubectl --context "$ctx" auth can-i "$@" --as=anna 2>/dev/null; }
# Positive checks first (they need the Role and RoleBinding), then the denials.
can list pods -n dev-team | grep -qx yes || exit 1
can watch pods -n dev-team | grep -qx yes || exit 1
can get pods --subresource=log -n dev-team | grep -qx yes || exit 1
can delete pods -n dev-team | grep -qx no || exit 1
can list secrets -n dev-team | grep -qx no || exit 1
can list pods -n default | grep -qx no
