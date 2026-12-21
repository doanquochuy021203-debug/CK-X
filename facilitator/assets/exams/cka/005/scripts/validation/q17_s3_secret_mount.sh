#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
kubectl --context "$context" -n "$namespace" get secret app-secret -o jsonpath='{.data.token}' 2>/dev/null | grep -qx 'Y2t4LXNlY3JldC12YWx1ZQ==' || exit 1
kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{range .spec.template.spec.containers[*]}{range .volumeMounts[*]}{.name}:{.mountPath}:{.readOnly}{"\n"}{end}{end}' 2>/dev/null | grep -qx 'app-secret:/etc/secret:true' || exit 1
kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{range .spec.template.spec.volumes[*]}{.name}:{.secret.secretName}{"\n"}{end}' 2>/dev/null | grep -qx 'app-secret:app-secret' || exit 1
pod=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{.items[0].metadata.name}' 2>/dev/null) || exit 1
[ -n "$pod" ] || exit 1
value=$(kubectl --context "$context" -n "$namespace" exec "$pod" -- cat /etc/secret/token 2>/dev/null) || exit 1
[ "$value" = ckx-secret-value ]
