# CKA Mock Exam 01 — Solutions

Run each block independently from the jumphost. The `k` function selects the cluster for that question. Use `ckx-node` for commands on a KIND node. Files under `/tmp/exam` belong on the jumphost.

## Question 1 — Recover the payments API

The previous container log names the missing file. Mount the ConfigMap as a directory so its key becomes a filename. Changing the Pod template triggers a rollout.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n prod get pods -l app=payments-api
k -n prod logs deployment/payments-api -c app --previous
k -n prod create configmap payments-api-config --from-literal=app.env=DB_HOST=postgres.prod.svc.cluster.local
k -n prod patch deployment payments-api --type=strategic -p '{"spec":{"template":{"spec":{
  "volumes":[{"name":"config","configMap":{"name":"payments-api-config"}}],
  "containers":[{"name":"app","volumeMounts":[{"name":"config","mountPath":"/etc/app","readOnly":true}]}]
}}}}'
k -n prod rollout status deployment/payments-api --timeout=120s
k -n prod exec deploy/payments-api -- cat /etc/app/app.env
```

## Question 2 — Restore the web Service

Compare the labels with the Service selector. The endpoint controller updates the EndpointSlice after the selector changes.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n dev get pods --show-labels
k -n dev describe svc web
k -n dev patch svc web --type=merge -p '{"spec":{"selector":{"app":"web"}}}'
k -n dev get endpointslices -l kubernetes.io/service-name=web
for i in {1..15}; do
  if k -n dev exec web-check -- wget -qO- -T 5 http://web.dev.svc.cluster.local/; then break; fi
  sleep 1
done
k -n dev exec web-check -- wget -qO- -T 5 http://web.dev.svc.cluster.local/
```

## Question 3 — Grant namespace-scoped read access

A RoleBinding grants the permissions only in its namespace. The `list` verb does not include `get` or `watch`.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n staging create role staging-reader --verb=list --resource=pods,deployments.apps
k -n staging create rolebinding staging-reader --role=staging-reader --user=dev-user
for resource in pods deployments.apps; do
  k auth can-i list "$resource" -n staging --as=dev-user
  [[ $(k auth can-i list "$resource" -n default --as=dev-user) == no ]]
done
```

## Question 4 — Prepare a worker for maintenance

The drain selector excludes the standalone database and all system Pods. Redis remains live, but a node shutdown would still interrupt it. Back up or migrate its data and obtain downtime approval first.

```bash
k() { kubectl --context cka-c2 "$@"; }
k get pods -A -o wide --field-selector spec.nodeName=cka-c2-worker2 --show-labels
k -n maintenance describe pod database
k cordon cka-c2-worker2
k drain cka-c2-worker2 --ignore-daemonsets --pod-selector=app=reports --timeout=120s
k -n maintenance wait --for=condition=Ready pod -l app=reports --timeout=120s
k -n maintenance get pods -o wide
cat >/tmp/exam/maintenance.txt <<'EOF'
shutdown=no
data=backup-or-migrate
downtime=owner-approval
EOF
```

## Question 5 — Share persistent storage between Pods

The class uses static provisioning and waits for a consumer. A Pod mount triggers binding. The PV node affinity places both replicas on the same worker. This local setup demonstrates shared writes within a node only.

```bash
k() { kubectl --context cka-c1 "$@"; }
k get storageclass fast-rwx -o yaml
k get pv db-share -o yaml
k apply -f - <<'YAML'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: db-storage, namespace: data}
spec:
  accessModes: [ReadWriteMany]
  storageClassName: fast-rwx
  resources: {requests: {storage: 5Gi}}
YAML
k -n data patch deployment db-app --type=strategic -p '{"spec":{"template":{"spec":{
  "volumes":[{"name":"shared","persistentVolumeClaim":{"claimName":"db-storage"}}],
  "containers":[{"name":"app","volumeMounts":[{"name":"shared","mountPath":"/data"}]}]
}}}}'
k -n data rollout status deployment/db-app --timeout=120s
k -n data get pvc db-storage
pods=$(k -n data get pods -l app=db-app -o json | jq -r '.items[] | select(.metadata.deletionTimestamp==null) | .metadata.name')
first=$(head -1 <<< "$pods")
last=$(tail -1 <<< "$pods")
k -n data exec "$first" -- sh -c 'echo shared > /data/check'
k -n data exec "$last" -- cat /data/check
```

## Question 6 — Enforce three-tier ingress policy

Ingress rules are additive. A selector for all Pods with no ingress rules establishes default deny. A source `podSelector` without a namespace selector is local to the policy namespace. Each additional policy opens one TCP port.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: default-deny-ingress, namespace: shop}
spec:
  podSelector: {}
  policyTypes: [Ingress]
  ingress: []
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: frontend-ingress, namespace: shop}
spec:
  podSelector: {matchLabels: {app: frontend}}
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector: {}
    ports:
    - {protocol: TCP, port: 80}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: backend-ingress, namespace: shop}
spec:
  podSelector: {matchLabels: {app: backend}}
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector: {matchLabels: {app: frontend}}
    ports:
    - {protocol: TCP, port: 8080}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: database-ingress, namespace: shop}
spec:
  podSelector: {matchLabels: {app: database}}
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector: {matchLabels: {app: backend}}
    ports:
    - {protocol: TCP, port: 5432}
YAML
k -n shop get networkpolicy
# Exercise all three paths and repeat each probe from a forbidden source.
sleep 3
test_path() {
  local ip
  ip=$(k -n shop get pod "$2" -o jsonpath='{.status.podIP}')
  k -n shop exec "$1" -- wget -qO- -T 4 "http://$ip:$3/"
  k -n "$4" exec "$5" -- sh -c '! wget -qO- -T 3 "$1"' sh "http://$ip:$3/"
}
test_path probe frontend 80 default outside-shop
test_path frontend backend 8080 shop probe
test_path backend database 5432 default outside-backend
```

## Question 7 — Configure CPU autoscaling

The Deployment already includes CPU requests. The autoscaler needs those requests to turn the observed CPU usage into a percentage. It may take a few metrics intervals to report the first value.

```bash
k() { kubectl --context cka-c1 "$@"; }
k -n prod top pods -l app=web-app
k apply -f - <<'YAML'
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: web-app-hpa, namespace: prod}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: web-app}
  minReplicas: 2
  maxReplicas: 8
  metrics:
  - type: Resource
    resource:
      name: cpu
      target: {type: Utilization, averageUtilization: 60}
YAML
k -n prod wait --for=condition=ScalingActive hpa/web-app-hpa --timeout=120s
k -n prod describe hpa web-app-hpa
```

## Question 8 — Expose the API over TLS

The controller uses SNI to choose the certificate and the HTTP host to select the rule. Resolve the host to the controller Service IP inside the cluster while preserving both values.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata: {name: api-server, namespace: apps}
spec:
  ingressClassName: nginx
  tls:
  - hosts: [api.example.com]
    secretName: api-tls-cert
  rules:
  - host: api.example.com
    http:
      paths:
      - path: /api
        pathType: Prefix
        backend: {service: {name: api-server, port: {number: 80}}}
      - path: /health
        pathType: Exact
        backend: {service: {name: api-server, port: {number: 80}}}
YAML
ip=$(k -n ingress-nginx get svc ingress-nginx-controller -o jsonpath='{.spec.clusterIP}')
request() {
  k -n apps exec tls-client -- curl --fail --silent --show-error --max-time 5 \
    --cacert /certs/tls.crt --resolve "api.example.com:443:$ip" "https://api.example.com/$1"
}
for i in {1..15}; do
  if request api/version; then break; fi
  sleep 2
done
request api/version
request health
```

## Question 9 — Give Redis stable identities and storage

The governing headless Service provides DNS for each ordinal. The claim template creates a separate persistent volume per replica, even when the Pods share a node.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: v1
kind: Service
metadata: {name: redis-cluster, namespace: db}
spec:
  clusterIP: None
  selector: {app: redis-cluster}
  ports: [{name: redis, port: 6379, targetPort: 6379}]
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: redis-cluster, namespace: db}
spec:
  serviceName: redis-cluster
  replicas: 3
  selector: {matchLabels: {app: redis-cluster}}
  template:
    metadata: {labels: {app: redis-cluster}}
    spec:
      containers:
      - name: redis
        image: redis:7.4-alpine
        ports: [{name: redis, containerPort: 6379}]
        volumeMounts: [{name: data, mountPath: /data}]
  volumeClaimTemplates:
  - metadata: {name: data}
    spec:
      storageClassName: standard
      accessModes: [ReadWriteOnce]
      resources: {requests: {storage: 10Gi}}
YAML
k -n db rollout status sts/redis-cluster --timeout=240s
k -n db get pods,pvc
for i in 0 1 2; do
  host=redis-cluster-$i.redis-cluster.db.svc.cluster.local
  for j in {1..20}; do
    if k -n db exec redis-cluster-0 -- redis-cli -h "$host" ping | grep -Fx PONG; then break; fi
    sleep 2
  done
  k -n db exec redis-cluster-0 -- redis-cli -h "$host" ping
done
```

## Question 10 — Apply resource quotas and minimum requests

The quota accounts for summed requests across the namespace. LimitRange checks each container separately. Send dry-run creates to the API so both admission controllers evaluate them.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: v1
kind: ResourceQuota
metadata: {name: team-a-quota, namespace: team-a}
spec:
  hard: {requests.cpu: '4', requests.memory: 8Gi}
---
apiVersion: v1
kind: LimitRange
metadata: {name: team-a-minimums, namespace: team-a}
spec:
  limits:
  - type: Container
    min: {cpu: 100m, memory: 128Mi}
YAML
k -n team-a wait --for=jsonpath='{.status.hard}' quota/team-a-quota --timeout=60s
probe() {
  k -n team-a create --dry-run=server -f - <<YAML
apiVersion: v1
kind: Pod
metadata: {name: quota-check}
spec:
  containers:
  - name: check
    image: busybox:1.36
    resources: {requests: {cpu: '$1', memory: $2}}
YAML
}
probe 5 9Gi 2>&1 || echo 'Expected quota rejection'
probe 50m 128Mi 2>&1 || echo 'Expected CPU rejection'
probe 100m 64Mi 2>&1 || echo 'Expected memory rejection'
probe 100m 128Mi
```

## Question 11 — Configure Pod Security Admission

The enforcement label can block admission. The audit label records policy violations. Use a server-side dry run to exercise admission without persisting test Pods.

```bash
k() { kubectl --context cka-c1 "$@"; }
k label namespace restricted pod-security.kubernetes.io/enforce=restricted pod-security.kubernetes.io/audit=baseline --overwrite
if k -n restricted create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: privileged-test}
spec:
  containers:
  - name: test
    image: busybox:1.36
    securityContext: {privileged: true}
YAML
then
  echo 'Privileged test unexpectedly passed' >&2
  exit 1
fi
k -n restricted create --dry-run=server -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: safe-test}
spec:
  securityContext:
    runAsNonRoot: true
    seccompProfile: {type: RuntimeDefault}
  containers:
  - name: test
    image: busybox:1.36
    securityContext:
      allowPrivilegeEscalation: false
      capabilities: {drop: [ALL]}
YAML
```

## Question 12 — Schedule and test a cleanup task

Place the retry limit in the Job template. A manual Job exercises the template immediately, independently of the next scheduled time.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: batch/v1
kind: CronJob
metadata: {name: db-cleanup, namespace: ops}
spec:
  schedule: '*/5 * * * *'
  concurrencyPolicy: Forbid
  jobTemplate:
    spec:
      backoffLimit: 2
      template:
        spec:
          restartPolicy: Never
          containers:
          - name: cleanup
            image: busybox:1.36
            command: [sh, -c, 'echo cleanup; date']
YAML
k -n ops create job db-cleanup-manual --from=cronjob/db-cleanup
k -n ops wait --for=condition=Complete job/db-cleanup-manual --timeout=120s
k -n ops logs job/db-cleanup-manual
```

## Question 13 — Restore worker readiness

After kubelet stops renewing its lease, the node controller reports Ready as Unknown. Restart the service and wait for a fresh heartbeat. The cordon state of the second worker belongs to the separate maintenance task.

```bash
k() { kubectl --context cka-c2 "$@"; }
k get nodes
k describe node cka-c2-worker
ckx-node cka-c2-worker systemctl status kubelet --no-pager || true
ckx-node cka-c2-worker journalctl -u kubelet -n 30 --no-pager
ckx-node cka-c2-worker systemctl start kubelet
ckx-node cka-c2-worker systemctl is-active kubelet
k wait --for=condition=Ready node/cka-c2-worker --timeout=120s
```

## Question 14 — Investigate ConfigMap access in the API audit log

Read the static Pod arguments on the node and parse the log on the jumphost, where `jq` is installed. The response code distinguishes successful reads from denials. The request timestamp preserves the precise time of the event.

```bash
k() { kubectl --context cka-c1 "$@"; }
ckx-node cka-c1-control-plane grep -E -- '--audit-(policy-file|log-path)' /etc/kubernetes/manifests/kube-apiserver.yaml
ckx-node cka-c1-control-plane cat /var/log/kubernetes/audit.log | jq -es '
  [.[] | select(.stage=="ResponseComplete" and .verb=="get" and
    .objectRef.resource=="configmaps" and .objectRef.namespace=="default" and
    (.user.username | startswith("system:serviceaccount:default:")))] |
  max_by(.requestReceivedTimestamp) | select(.!=null) |
  {user:.user.username, configMap:.objectRef.name, code:.responseStatus.code, time:.requestReceivedTimestamp}' > /tmp/exam/configmap-audit.json
cat /tmp/exam/configmap-audit.json
```

## Question 15 — Run three serial batch tasks

Completions count successful Pods. Parallelism limits how many may run at once. Inspect each completed Pod because the Job log command alone can display a single Pod.

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: batch/v1
kind: Job
metadata: {name: date-report, namespace: batch}
spec:
  completions: 3
  parallelism: 1
  template:
    spec:
      restartPolicy: Never
      containers:
      - name: report
        image: busybox:1.36
        command: [sh, -c, 'sleep 5; date']
YAML
k -n batch wait --for=condition=Complete job/date-report --timeout=180s
k -n batch get pods -l batch.kubernetes.io/job-name=date-report
k -n batch logs -l batch.kubernetes.io/job-name=date-report --prefix
```

---

## Source and license

Adapted from *CKA Certified Kubernetes Administrator*, Mock Exam 01 and its solutions by TECH WITH MOHAMED.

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
