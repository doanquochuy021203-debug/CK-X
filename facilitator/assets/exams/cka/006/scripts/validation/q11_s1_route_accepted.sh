#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=canary-lab
# Fail fast: nothing to wait for until HTTPRoute shop-route exists.
kubectl --context "$ctx" -n "$ns" get httproute shop-route >/dev/null 2>&1 || { echo 'HTTPRoute canary-lab/shop-route does not exist' >&2; exit 1; }
i=0; line=
while [ "$i" -lt 30 ]; do
  line=$(kubectl --context "$ctx" -n "$ns" get httproute shop-route -o jsonpath='{range .status.parents[*]}{.parentRef.name}{": "}{range .conditions[*]}{.type}={.status}{" "}{end}{"\n"}{end}' 2>/dev/null | grep '^shop-gw: ' | head -n 1)
  case " $line " in
    *' Accepted=True '*)
      case " $line " in *' ResolvedRefs=True '*) exit 0 ;; esac ;;
  esac
  sleep 2
  i=$((i + 1))
done
echo "HTTPRoute shop-route is not Accepted+ResolvedRefs by parent shop-gw: $line" >&2
exit 1
