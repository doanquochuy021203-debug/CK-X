#!/usr/bin/env bash
set -u
# Ingress shop is gone; Gateway shop-gw (class envoy) has an HTTP listener on 80 and an HTTPS listener on 443 for
# shop.ckx.local terminating TLS with shop-tls, and is Programmed.
ctx=cka-c1
ns=web-migrate
json=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o json 2>/dev/null) || { echo 'Gateway web-migrate/shop-gw does not exist' >&2; exit 1; }
if kubectl --context "$ctx" -n "$ns" get ingress shop >/dev/null 2>&1; then echo 'Ingress web-migrate/shop still exists' >&2; exit 1; fi
printf '%s' "$json" | jq -e '.spec.gatewayClassName == "envoy"
  and any(.spec.listeners[]; .protocol == "HTTP" and .port == 80)
  and any(.spec.listeners[]; .protocol == "HTTPS" and .port == 443 and .hostname == "shop.ckx.local"
      and ((.tls.mode // "Terminate") == "Terminate")
      and any((.tls.certificateRefs // [])[]; .name == "shop-tls" and ((.kind // "Secret") == "Secret") and ((.namespace // "web-migrate") == "web-migrate")))' >/dev/null 2>&1 \
  || { echo 'shop-gw listeners/class do not match the task' >&2; exit 1; }
i=0
while [ "$i" -lt 30 ]; do
  st=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o jsonpath='{range .status.conditions[*]}{.type}={.status} {end}' 2>/dev/null) || st=
  case " $st " in *' Programmed=True '*) exit 0 ;; esac
  sleep 3
  i=$((i + 1))
done
echo "Gateway shop-gw not Programmed: $st" >&2
exit 1
