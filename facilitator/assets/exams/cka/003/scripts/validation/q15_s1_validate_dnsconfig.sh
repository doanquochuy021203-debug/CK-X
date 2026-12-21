#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }

# Q15 S1: Pod dns-client Ready, dnsPolicy None, resolv.conf dung kube-dns ClusterIP/search/ndots,
# va nslookup web-svc tra ve dung ClusterIP cua Service web-svc (chi DOC kube-system)
NS=dns-config-ns
POD=dns-client

KDNS=$(kubectl get service kube-dns -n kube-system -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[[ -n "$KDNS" ]] || { echo "Cannot read ClusterIP of kube-dns in kube-system" >&2; exit 1; }

READY=$(kubectl get pod "$POD" -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
[[ "$READY" == "True" ]] || { echo "Pod $POD is not Ready (Ready condition: '$READY')" >&2; exit 1; }

POLICY=$(kubectl get pod "$POD" -n "$NS" -o jsonpath='{.spec.dnsPolicy}' 2>/dev/null)
[[ "$POLICY" == "None" ]] || { echo "Pod $POD dnsPolicy is '$POLICY', expected 'None'" >&2; exit 1; }

RESOLV=$(kubectl exec -n "$NS" "$POD" -- cat /etc/resolv.conf 2>/dev/null) || { echo "Cannot read /etc/resolv.conf in $POD" >&2; exit 1; }
printf '%s\n' "$RESOLV" | grep -qx "nameserver $KDNS" || { echo "resolv.conf does not list nameserver $KDNS" >&2; exit 1; }
printf '%s\n' "$RESOLV" | grep -qx "search dns-config-ns.svc.cluster.local svc.cluster.local cluster.local" || { echo "resolv.conf search line is wrong" >&2; exit 1; }
printf '%s\n' "$RESOLV" | grep -qx "options ndots:2" || { echo "resolv.conf does not contain 'options ndots:2'" >&2; exit 1; }

SVC_IP=$(kubectl get service web-svc -n "$NS" -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[[ -n "$SVC_IP" ]] || { echo "Service web-svc not found in namespace $NS" >&2; exit 1; }

OUT=$(kubectl exec -n "$NS" "$POD" -- nslookup web-svc 2>&1 || true)
printf '%s\n' "$OUT" | awk -v ip="$SVC_IP" '/^Name:/{f=1} f && /^Address/ && ($2==ip || $3==ip) {ok=1} END{exit !ok}' \
  || { echo "nslookup web-svc did not return ClusterIP $SVC_IP" >&2; printf '%s\n' "$OUT" >&2; exit 1; }

echo "dns-client uses kube-dns $KDNS with the correct dnsConfig and resolves web-svc to $SVC_IP - validation successful"
exit 0
