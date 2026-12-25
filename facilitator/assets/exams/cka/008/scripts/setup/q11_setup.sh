#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 11
reset_work
cp=cka-c5-control-plane
worker=cka-c5-worker

# 1. Back up the clean CoreDNS Corefile once
if ! k -n kube-system get configmap ckx-q11 >/dev/null 2>&1; then
  orig_corefile=$(k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}')
  if printf '%s\n' "$orig_corefile" | grep -q 'kubernetes_broken'; then
    echo "warning: CoreDNS Corefile already contains kubernetes_broken and ckx-q11 backup is missing" >&2
    exit 1
  fi
  tmp_cf=$(mktemp)
  printf '%s' "$orig_corefile" > "$tmp_cf"
  k -n kube-system create configmap ckx-q11 --from-file=Corefile="$tmp_cf" >/dev/null
  rm -f "$tmp_cf"
fi

# 2. Pin CoreDNS to cka-c5-control-plane (tolerating control-plane NoSchedule taint)
cur_tols=$(k -n kube-system get deployment coredns -o json | jq -c '
  (.spec.template.spec.tolerations // []) as $t |
  if any($t[]; .key == "node-role.kubernetes.io/control-plane" and (.operator == "Exists" or .effect == "NoSchedule"))
  then $t
  else $t + [{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]
  end
')
cur_replicas=$(k -n kube-system get deployment coredns -o jsonpath='{.spec.replicas}')
[ -n "$cur_replicas" ] && [ "$cur_replicas" -ge 1 ] || cur_replicas=2
cdns_patch=$(jq -nc --argjson tols "$cur_tols" --argjson reps "$cur_replicas" --arg node "$cp" '{
  spec: {
    replicas: $reps,
    template: {
      spec: {
        nodeSelector: {"kubernetes.io/hostname": $node},
        tolerations: $tols
      }
    }
  }
}')
k -n kube-system patch deployment coredns --type=merge -p "$cdns_patch" >/dev/null

# 3. Create exercise-11 prerequisites pinned to cka-c5-control-plane
reset_ns exercise-11
k create namespace exercise-11 >/dev/null
k apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: audit-reader
  namespace: exercise-11
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: svc-target
  namespace: exercise-11
  labels:
    app: svc-target
spec:
  replicas: 1
  selector:
    matchLabels:
      app: svc-target
  template:
    metadata:
      labels:
        app: svc-target
    spec:
      nodeSelector:
        kubernetes.io/hostname: cka-c5-control-plane
      tolerations:
      - key: node-role.kubernetes.io/control-plane
        operator: Exists
        effect: NoSchedule
      containers:
      - name: web
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: svc-target
  namespace: exercise-11
spec:
  selector:
    app: svc-target
  ports:
  - name: http
    port: 80
    targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: dns-test
  namespace: exercise-11
  labels:
    app: dns-test
spec:
  nodeSelector:
    kubernetes.io/hostname: cka-c5-control-plane
  tolerations:
  - key: node-role.kubernetes.io/control-plane
    operator: Exists
    effect: NoSchedule
  containers:
  - name: tools
    image: busybox:1.36
    imagePullPolicy: IfNotPresent
    command: ["sh", "-c", "sleep 3600"]
YAML
k -n exercise-11 rollout status deployment/svc-target --timeout=120s >/dev/null
ready exercise-11 dns-test 120s >/dev/null

# 4. Break CoreDNS Corefile and replace all CoreDNS Pods so none remain Ready
broken_cf=$(k -n kube-system get configmap ckx-q11 -o jsonpath='{.data.Corefile}' \
  | sed 's/^\([[:space:]]*\)kubernetes\([[:space:]][[:space:]]*cluster\.local\)/\1kubernetes_broken\2/')
if ! printf '%s\n' "$broken_cf" | grep -q 'kubernetes_broken'; then
  echo "failed to inject kubernetes_broken into CoreDNS Corefile" >&2
  exit 1
fi
broken_patch=$(printf '%s' "$broken_cf" | jq -Rs '{data:{Corefile:.}}')
k -n kube-system patch configmap coredns --type=merge -p "$broken_patch" >/dev/null
k -n kube-system delete pods -l k8s-app=kube-dns --wait=false >/dev/null 2>&1 || true
cdns_broken=0
for _ in $(seq 1 30); do
  ready_eps=$(k -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o json 2>/dev/null \
    | jq '[.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]] | length' 2>/dev/null || echo 1)
  ready_reps=$(k -n kube-system get deployment coredns -o jsonpath='{.status.readyReplicas}' 2>/dev/null || echo 0)
  ready_reps=${ready_reps:-0}
  if [ "$ready_eps" = "0" ] && [ "$ready_reps" = "0" ]; then
    cdns_broken=1
    break
  fi
  sleep 2
done
[ "$cdns_broken" = "1" ] || { echo "error: CoreDNS still shows ready endpoints after fault injection" >&2; exit 1; }

# 5. Generate a real 403 RBAC-denied request from unprivileged ServiceAccount audit-reader
apiserver_manifest=$(ckx-node "$cp" cat /etc/kubernetes/manifests/kube-apiserver.yaml 2>/dev/null | tr -d '\r' || true)
audit_log=$(printf '%s\n' "$apiserver_manifest" | sed -n "s/.*--audit-log-path=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1 || true)
audit_policy=$(printf '%s\n' "$apiserver_manifest" | sed -n "s/.*--audit-policy-file=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1 || true)
[ -n "$audit_log" ] || { echo "error: --audit-log-path not found in kube-apiserver.yaml on $cp" >&2; exit 1; }
[ -n "$audit_policy" ] || { echo "error: --audit-policy-file not found in kube-apiserver.yaml on $cp" >&2; exit 1; }
ckx-node "$cp" test -r "$audit_policy" || { echo "error: audit policy file '$audit_policy' missing or unreadable on $cp" >&2; exit 1; }

count_403() {
  local lines
  lines=$(ckx-node "$cp" grep -F 'system:serviceaccount:exercise-11:audit-reader' "$audit_log" 2>/dev/null | tr -d '\r' || true)
  if [ -z "$lines" ]; then
    echo 0
    return
  fi
  printf '%s\n' "$lines" | jq -R 'fromjson? // empty' | jq -s '
    [.[] | select(
      .stage == "ResponseComplete" and
      .responseStatus.code == 403 and
      .user.username == "system:serviceaccount:exercise-11:audit-reader" and
      .objectRef.resource == "secrets" and
      .objectRef.namespace == "exercise-11"
    )] | length
  ' 2>/dev/null || echo 0
}
before_403=$(count_403)
ca_file=$(mktemp)
trap 'rm -f "$ca_file"' EXIT
cfg_json=$(k config view --raw --minify -o json)
server=$(printf '%s' "$cfg_json" | jq -r '.clusters[0].cluster.server // empty')
ca_b64=$(printf '%s' "$cfg_json" | jq -r '.clusters[0].cluster["certificate-authority-data"] // empty')
[ -n "$server" ] && [ -n "$ca_b64" ] || { echo "error: missing cluster server or certificate-authority-data in kubeconfig" >&2; exit 1; }
printf '%s' "$ca_b64" | base64 -d > "$ca_file"
tok=$(k -n exercise-11 create token audit-reader --duration=10m)
[ -n "$tok" ] || { echo "error: failed to create token for exercise-11/audit-reader" >&2; exit 1; }
http_code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 \
  --cacert "$ca_file" \
  -H "Authorization: Bearer $tok" \
  "$server/api/v1/namespaces/exercise-11/secrets" || true)
rm -f "$ca_file"
trap - EXIT
[ "$http_code" = "403" ] || { echo "error: expected HTTP 403 from audit-reader request, got '${http_code:-none}'" >&2; exit 1; }
found_audit=0
for _ in $(seq 1 15); do
  after_403=$(count_403)
  if [ "${after_403:-0}" -gt "${before_403:-0}" ]; then
    found_audit=1
    break
  fi
  sleep 1
done
[ "$found_audit" = "1" ] || { echo "error: new 403 audit event for audit-reader was not recorded in $audit_log on $cp" >&2; exit 1; }

# 6. Break kubelet on cka-c5-worker ONLY (never touch cka-c5-worker2)
ckx-node "$worker" 'systemctl stop kubelet && (systemctl disable kubelet || true)' >/dev/null 2>&1 || {
  echo "error: failed to stop kubelet on $worker" >&2
  exit 1
}
k_state=$(ckx-node "$worker" systemctl is-active kubelet 2>/dev/null | tr -d '\r' | tail -n 1 || true)
[ "$k_state" != "active" ] || { echo "error: kubelet on $worker is still active after stop" >&2; exit 1; }
worker_down=0
for _ in $(seq 1 45); do
  nready=$(k get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [ "$nready" != "True" ]; then
    worker_down=1
    break
  fi
  sleep 2
done
[ "$worker_down" = "1" ] || { echo "error: node $worker remained Ready after stopping kubelet" >&2; exit 1; }
exit 0
