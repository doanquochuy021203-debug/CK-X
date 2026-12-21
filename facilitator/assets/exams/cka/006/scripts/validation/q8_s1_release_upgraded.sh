#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=operators
h() { helm --kube-context "$ctx" -n "$ns" "$@"; }
# Same release upgraded in place: current revision >= 2 runs chart 0.2.0 and the history still holds the 0.1.0 revision.
h list --filter '^widgets$' -o json 2>/dev/null | jq -e 'any(.[]; .name == "widgets" and .chart == "widget-operator-0.2.0" and .status == "deployed" and ((.revision | tonumber) >= 2))' >/dev/null 2>&1 || exit 1
h history widgets -o json 2>/dev/null | jq -e 'any(.[]; .chart == "widget-operator-0.1.0")' >/dev/null 2>&1 || exit 1
h get values widgets -o json 2>/dev/null | jq -e '.logLevel == "debug" and .watchNamespace == "apps"' >/dev/null 2>&1 || exit 1
# The rendered operator configuration carries both values.
[ "$(kubectl --context "$ctx" -n "$ns" get configmap widgets-operator-config -o jsonpath='{.data.WATCH_NAMESPACE}' 2>/dev/null)" = apps ] || exit 1
[ "$(kubectl --context "$ctx" -n "$ns" get configmap widgets-operator-config -o jsonpath='{.data.LOG_LEVEL}' 2>/dev/null)" = debug ] || exit 1
[ "$(kubectl --context "$ctx" -n "$ns" get deployment widgets-operator -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)" = nginx:1.27 ] || exit 1
kubectl --context "$ctx" -n "$ns" rollout status deployment/widgets-operator --timeout=60s >/dev/null 2>&1 || exit 1
ready=$(kubectl --context "$ctx" -n "$ns" get deployment widgets-operator -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
[ "${ready:-0}" -ge 1 ]
