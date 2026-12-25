# CKA Mock Exam 02 — Solutions

Run each Bash block from the jumphost. The local helper in each block selects the target context. Only Question 10 changes the control plane of `cka-c2`. Write all answer files under `/tmp/exam` on the jumphost.

## Question 1 — Cross-namespace service discovery

CoreDNS resolves the Service even when its selector matches no Pods. Compare the selector with the Deployment labels before changing it.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n backend exec network-check -- nslookup web-ui.frontend.svc.cluster.local
k -n frontend get service web-ui -o yaml
k -n frontend get pod --show-labels
k -n frontend get endpointslices -l kubernetes.io/service-name=web-ui
k -n frontend patch service web-ui --type=merge -p '{"spec":{"selector":{"app":"web-ui"}}}'
cat > /tmp/exam/dns.txt <<'EOF'
fqdn=web-ui.frontend.svc.cluster.local
short=web-ui.frontend
cause=selector
EOF
for host in web-ui.frontend web-ui.frontend.svc.cluster.local; do
  for attempt in {1..10}; do
    if body=$(k -n backend exec network-check -- wget -T 3 -qO- "http://$host:3000/") && [[ $body == 'web ui online' ]]; then break; fi
    sleep 1
  done
  [[ $body == 'web ui online' ]] || exit 1
done
```

## Question 2 — Roll back a faulty image

The failed ReplicaSet uses a container image without nginx. A previous Pod may still serve requests while the rollout stalls. Inspect both revisions, then restore the previous template.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n prod rollout history deployment/payment-service
bad=$(k -n prod get pods -l app=payment-service -o json | jq -r '.items[] | select(.spec.containers[0].image=="busybox:1.36") | .metadata.name')
k -n prod logs "$bad" --previous
k -n prod rollout history deployment/payment-service --revision=1
k -n prod rollout undo deployment/payment-service
k -n prod rollout status deployment/payment-service --timeout=120s
k -n prod get deployment payment-service -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
k -n prod exec deployment/payment-service -- curl -fsS http://localhost/
```

## Question 3 — Map Secret keys into the application

Use the Secret key names to generate the environment variables with a prefix. The check inside the container exits successfully only if all three values are present.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n apps create secret generic db-creds --from-literal=username=dbuser --from-literal=password=secret123 --from-literal=database=appdb
k -n apps set env deployment/app-deploy --from=secret/db-creds --prefix=DB_
k -n apps rollout status deployment/app-deploy --timeout=120s
k -n apps exec deployment/app-deploy -c app -- sh -c 'test -n "$DB_USERNAME" && test -n "$DB_PASSWORD" && test -n "$DB_DATABASE"'
```

## Question 4 — Restore DaemonSet coverage

The control-plane taint excludes the agent. Tolerate that specific taint in the Pod template and confirm the container is running on the control plane.

```bash
k() { kubectl --context cka-c1 "$@"; }
ckx-node cka-c1-control-plane crictl ps --name agent
k get node cka-c1-control-plane -o jsonpath='{.spec.taints}{"\n"}'
k -n monitoring get daemonset monitoring-agent -o yaml
k -n monitoring patch daemonset monitoring-agent --type=merge -p '{"spec":{"template":{"spec":{"tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}}}'
k -n monitoring rollout status daemonset/monitoring-agent --timeout=120s
k -n monitoring get pods -o wide
ckx-node cka-c1-control-plane crictl ps --name agent
```

## Question 5 — Investigate the API server

The server is healthy at inspection time. The audit trail distinguishes a forbidden read from an authorized read of a missing object. A burst of requests alone does not prove the cause of latency.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n kube-system get pods -o wide
k -n kube-system logs kube-apiserver-cka-c1-control-plane --tail=15
k -n kube-system logs etcd-cka-c1-control-plane --tail=15
k top node cka-c1-control-plane
ckx-node cka-c1-control-plane journalctl -u kubelet -n 10 --no-pager
k get --raw='/readyz?verbose'
ckx-node cka-c1-control-plane cat /var/log/kubernetes/audit.log |
  jq -r 'select(.stage=="ResponseComplete" and .objectRef.resource=="configmaps" and .objectRef.namespace=="default" and .responseStatus.code>=400) | [.user.username,.responseStatus.code,.objectRef.name]|@tsv' | sort | uniq -c
cat > /tmp/exam/api.txt <<EOF
user=system:serviceaccount:default:report-poller
codes=403,404
first=private-report
second=retired-report
readyz=$(k get --raw=/readyz)
livez=$(k get --raw=/livez)
EOF
```

## Question 6 — Reload a mounted ConfigMap

Kubelet can refresh projected files while the process keeps its initial settings. Compare the startup logs with the mounted file after replacing both Pods.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n apps logs -l app=catalog --prefix
k -n apps get configmap catalog-config -o yaml
k -n apps rollout restart deployment/catalog
k -n apps rollout status deployment/catalog --timeout=120s
k -n apps logs -l app=catalog --prefix
k -n apps exec deployment/catalog -- cat /etc/catalog/catalog.conf
```

## Question 7 — Assign scheduling priorities

Higher priority orders pending Pods ahead of lower priority ones and permits preemption when necessary. Kubelet pressure eviction also depends on requests and usage.

```bash
k() { kubectl --context cka-c1 "$@"; }
k create priorityclass critical-workload --value=1000
k create priorityclass standard-workload --value=100
for pod in critical-1 critical-2 standard-1; do
  class=$(echo "$pod" | cut -d- -f1)-workload
  k -n default run "$pod" --image=registry.k8s.io/pause:3.10 --restart=Never \
    --overrides="{\"spec\":{\"priorityClassName\":\"$class\"}}"
done
k -n default wait --for=condition=Ready pod/critical-1 pod/critical-2 pod/standard-1 --timeout=120s
k -n default get pods -o custom-columns=NAME:.metadata.name,CLASS:.spec.priorityClassName,PRIORITY:.spec.priority
printf 'first=critical-workload\npreempts=standard-workload\n' > /tmp/exam/priority.txt
```

## Question 8 — Expose the legacy application

The Service port is used inside the cluster. Each node also proxies the NodePort into the ready backend set. Use the supplied test Pod to reach KIND node addresses.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n legacy apply -f - <<'YAML'
apiVersion: v1
kind: Service
metadata: {name: legacy-app}
spec:
  type: NodePort
  selector: {app: legacy}
  ports: [{port: 3000, targetPort: 3000, nodePort: 30080, protocol: TCP}]
YAML
k -n legacy get endpointslices -l kubernetes.io/service-name=legacy-app
for host in legacy-app:3000 $(k get nodes -l '!node-role.kubernetes.io/control-plane' -o json | jq -r '.items[].status.addresses[] | select(.type=="InternalIP") | .address+":30080"'); do
  for attempt in {1..10}; do
    if body=$(k -n legacy exec nodeport-check -- wget -qO- -T 3 "http://$host/") && [[ $body == 'legacy service ok' ]]; then break; fi
    sleep 1
  done
  [[ $body == 'legacy service ok' ]] || exit 1
done
```

## Question 9 — Suspend and resume a backup schedule

Start suspended so no scheduled runs occur during inspection. Resume the same object, then test its template immediately with a manual Job.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n ops apply -f - <<'YAML'
apiVersion: batch/v1
kind: CronJob
metadata: {name: daily-backup}
spec:
  schedule: '0 2 * * *'
  timeZone: Etc/UTC
  suspend: true
  successfulJobsHistoryLimit: 3
  jobTemplate:
    spec:
      template:
        spec:
          restartPolicy: OnFailure
          containers:
          - {name: backup, image: 'busybox:1.36', command: [echo, 'backup started']}
YAML
k -n ops get cronjob daily-backup -o yaml
k -n ops patch cronjob daily-backup --type=merge -p '{"spec":{"suspend":false}}'
job=backup-check-$RANDOM
k -n ops create job "$job" --from=cronjob/daily-backup
k -n ops wait --for=condition=Complete "job/$job" --timeout=90s
k -n ops logs "job/$job"
k -n ops delete job "$job"
```

## Question 10 — Renew the control-plane certificates

Renewal writes new leaf certificates. In this disposable KIND cluster the kubelet supervises the static containers. Stop one container at a time and wait for its replacement and API readiness before touching the next component. The node remains available through `ckx-node` during the brief API interruption.

```bash
k() { kubectl --context cka-c2 "$@"; }
cp=cka-c2-control-plane
ckx-node "$cp" kubeadm certs check-expiration
ckx-node "$cp" kubeadm certs renew all
ckx-node "$cp" kubeadm certs check-expiration
restart_component() {
  local name=$1 old id ready attempt
  old=$(ckx-node "$cp" crictl ps --name "^$name$" -q) || return 1
  [[ $old =~ ^[a-f0-9]+$ ]] || return 1
  ckx-node "$cp" crictl stop --timeout 10 "$old" || return 1
  for attempt in {1..60}; do
    sleep 2
    if ! k --request-timeout=4s get --raw=/readyz >/dev/null 2>&1; then continue; fi
    id=$(k -n kube-system get pod "$name-$cp" -o jsonpath='{.status.containerStatuses[0].containerID}' 2>/dev/null || true)
    ready=$(k -n kube-system get pod "$name-$cp" -o jsonpath='{.status.containerStatuses[0].ready}' 2>/dev/null || true)
    if [[ $id == containerd://* && $id != "containerd://$old"* && $ready == true ]]; then return 0; fi
  done
  echo "Timed out waiting for $name" >&2
  return 1
}
for component in etcd kube-apiserver kube-controller-manager kube-scheduler; do
  restart_component "$component" || exit 1
done
k -n kube-system get pods -o wide
k get --raw='/readyz?verbose'
ckx-node "$cp" openssl x509 -in /etc/kubernetes/pki/apiserver.crt -noout -serial
openssl s_client -connect k8s-api-server:6444 </dev/null 2>/dev/null | openssl x509 -noout -serial
```

## Question 11 — Observe a blocked drain

At ten healthy replicas, two evictions are allowed. After those evictions the cordoned worker cannot run the pinned replacements. The PDB blocks further evictions with HTTP 429 until at least one replacement becomes Ready. Always uncordon the worker.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n apps create pdb web-pdb --selector=app=web --min-available=8
k -n apps wait --for=jsonpath='{.status.disruptionsAllowed}'=2 pdb/web-pdb --timeout=60s
k -n apps get pdb web-pdb
(
  trap 'k uncordon cka-c1-worker2' EXIT
  k drain cka-c1-worker2 --pod-selector=app=web --ignore-daemonsets --timeout=15s || k -n apps get pdb web-pdb
)
k -n apps rollout status deployment/web --timeout=120s
cat > /tmp/exam/pdb.txt <<'EOF'
allowed=2
minimum=8
blocked=pdb
resume=replacement-ready
EOF
```

## Question 12 — Inspect and exercise a custom resource

The CRD defines the schema and API group. The API server assigns a UID and resource version on creation. Save those fields before deleting only the instance.

```bash
k() { kubectl --context cka-c1 "$@"; }
k get crd databases.example.com -o json | jq '.spec.versions[] | select(.served) | .name'
k api-resources --api-group=example.com
k -n default apply -f /tmp/exam/database-sample.yaml
k -n default get databases.example.com sample-db -o json > /tmp/exam/database.json
jq '{apiVersion,kind,metadata,spec}' /tmp/exam/database.json
k -n default delete -f /tmp/exam/database-sample.yaml
```

## Question 13 — Enforce Pod Security Admission

Set the admission labels before creating the workload. Drop every capability, choose the runtime seccomp profile, require a non-root user and disable privilege escalation. Verify that a privileged request is rejected.

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace restricted
k label namespace restricted pod-security.kubernetes.io/enforce=restricted pod-security.kubernetes.io/warn=restricted
k -n restricted apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: restricted-pod}
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    seccompProfile: {type: RuntimeDefault}
  containers:
  - name: pause
    image: registry.k8s.io/pause:3.10
    securityContext:
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
YAML
k -n restricted wait --for=condition=Ready pod/restricted-pod --timeout=90s
if error=$(k -n restricted run blocked-pod --dry-run=server --image=busybox:1.36 --restart=Never --privileged 2>&1); then exit 1; fi
grep -F 'violates PodSecurity "restricted' <<<"$error"
```

## Question 14 — Provision and mount local storage

The local-path provisioner waits for a consumer to be scheduled before it creates the volume. The class simulates SSD-backed storage. It does not allocate 20 GiB up front or enforce a disk performance guarantee.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n default apply -f - <<'YAML'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: fast-ssd-claim}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: fast-ssd
  resources: {requests: {storage: 20Gi}}
---
apiVersion: v1
kind: Pod
metadata: {name: storage-check}
spec:
  containers:
  - name: web
    image: nginx:1.28
    volumeMounts: [{name: data, mountPath: /data}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: fast-ssd-claim}
YAML
k -n default wait --for=condition=Ready pod/storage-check --timeout=180s
k -n default get pvc fast-ssd-claim
k get pv
k -n default exec storage-check -- sh -c 'echo ready >/data/test && cat /data/test'
```

## Question 15 — Set aggregate and per-container limits

The oversized container exceeds the LimitRange while still fitting under the aggregate quota. Use dry runs to exercise admission without consuming cluster resources.

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace batch-jobs
k -n batch-jobs apply -f - <<'YAML'
apiVersion: v1
kind: ResourceQuota
metadata: {name: batch-jobs-quota}
spec:
  hard: {requests.cpu: '10', requests.memory: 20Gi}
---
apiVersion: v1
kind: LimitRange
metadata: {name: batch-jobs-limits}
spec:
  limits:
  - type: Container
    min: {cpu: 500m, memory: 256Mi}
    max: {cpu: '4', memory: 8Gi}
YAML
k -n batch-jobs wait --for=jsonpath='{.status.hard.requests\.cpu}'=10 resourcequota/batch-jobs-quota --timeout=60s
trial() {
  k -n batch-jobs create --dry-run=server -f - <<YAML
apiVersion: v1
kind: Pod
metadata: {name: batch-check}
spec:
  containers:
  - name: test
    image: busybox:1.36
    resources:
      requests: {cpu: '$1', memory: $2}
      limits: {cpu: '$1', memory: $2}
YAML
}
trial 1 1Gi
if error=$(trial 5 9Gi 2>&1); then exit 1; fi
grep -Ei 'maximum.*(cpu|memory)' <<<"$error"
```

---

## Source and license

Adapted from *CKA Certified Kubernetes Administrator*, Mock Exam 02 and its solutions by TECH WITH MOHAMED.

MIT License

Copyright (c) 2026 TECH WITH MOHAMED

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
