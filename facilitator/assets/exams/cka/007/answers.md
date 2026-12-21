# CKA Mock Exam 3 (HA and upgrade, KIND) - Solutions

Each question lists its cluster and host. Connect with `ssh cka-cX` for kubectl work (or `kubectl config use-context cka-cX`) and `ssh <node>` for node work (`ssh cka-c3-control-plane2` and `ssh cka-c3-control-plane3` reach the extra control planes of the HA cluster). On KIND nodes you are already root, so `sudo -i` is not needed there.

## Question 1: Repair the kubelet API endpoint on cka-c3-worker

Domain: Troubleshooting; cluster: cka-c3 (node: cka-c3-worker).

1. Confirm the symptom and read the kubelet log on the node:

   ```bash
   ssh cka-c3
   kubectl get nodes
   exit
   ssh cka-c3-worker
   systemctl status kubelet --no-pager
   journalctl -u kubelet --no-pager | tail -n 20
   ```

   The kubelet is running but every request fails with `dial tcp ...:16443: connect: connection refused`: it talks to `https://cka-c3-external-load-balancer:16443`, a port the load balancer does not serve.

2. Find the correct endpoint. kubeadm stores it as `controlPlaneEndpoint` (`kubectl -n kube-system get cm kubeadm-config -o yaml` on `ssh cka-c3`); on the control planes it is also the `server:` of `/etc/kubernetes/admin.conf`. It is `cka-c3-external-load-balancer:6443`. Do not use the IP of one control plane: the worker must keep working if that node fails.

   ```bash
   grep -n 'server:' /etc/kubernetes/kubelet.conf
   ```

3. Fix only the `server:` line (keep the client certificate lines: no re-join, no new certificate) and restart the kubelet:

   ```bash
   sed -i 's#server: https://cka-c3-external-load-balancer:16443#server: https://cka-c3-external-load-balancer:6443#' /etc/kubernetes/kubelet.conf
   systemctl restart kubelet
   systemctl is-active kubelet
   exit
   ```

4. From the jumphost, wait for the node:

   ```bash
   kubectl --context cka-c3 get node cka-c3-worker -w
   ```

Why it works: the kubelet's kubeconfig (`/etc/kubernetes/kubelet.conf`) decides which API server it reports to. With a wrong port it cannot renew its node lease, so the node controller marks the node NotReady after about 40 s. The client certificate (`/var/lib/kubelet/pki/kubelet-client-current.pem`) is still valid, so only the endpoint needs fixing.

Common issue: `kubeadm reset` + `kubeadm join` would also make the node Ready but issues a new kubelet certificate, which the task forbids; pointing the kubelet at one control plane's IP removes the high availability.

## Question 2: Repair one kube-apiserver of the HA control plane

Domain: Troubleshooting; cluster: cka-c3 (node: cka-c3-control-plane2).

1. Find the affected node. kubectl works through the load balancer; one control plane is NotReady because its kubelet talks to its own local API server:

   ```bash
   ssh cka-c3
   kubectl get nodes
   kubectl -n kube-system get pods -l component=kube-apiserver -o wide
   kubectl -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' | grep controlPlaneEndpoint
   mkdir -p /home/candidate/exam/2
   echo cka-c3-external-load-balancer:6443 > /home/candidate/exam/2/endpoint.txt
   exit
   ```

   `cka-c3-control-plane2` is NotReady. Its mirror Pod `kube-apiserver-cka-c3-control-plane2` may still show `1/1`: that status is stale (the kubelet cannot update it), so check the node itself.

2. On the node, no kube-apiserver container exists, so `crictl logs` has nothing to show. The kubelet journal explains why:

   ```bash
   ssh cka-c3-control-plane2
   crictl ps -a --name kube-apiserver
   curl -sk https://127.0.0.1:6443/readyz; echo
   journalctl -u kubelet --no-pager | grep kube-apiserver.yaml | tail -n 3
   ```

   The kubelet reports `couldn't parse as pod(yaml: line 12: found character that cannot start any token)`: line 12 of the manifest starts with a TAB (YAML allows only spaces for indentation):

   ```bash
   grep -nP '\t' /etc/kubernetes/manifests/kube-apiserver.yaml
   ```

3. Replace the TAB with the two spaces used by the other keys (or edit with `vi` and `:set list`), then let the kubelet pick the manifest up:

   ```bash
   sed -i 's/^\tcontainers:/  containers:/' /etc/kubernetes/manifests/kube-apiserver.yaml
   systemctl restart kubelet
   crictl ps --name kube-apiserver
   curl -sk https://127.0.0.1:6443/readyz; echo
   exit
   ```

4. From the jumphost, check the node and the mirror Pod:

   ```bash
   kubectl --context cka-c3 get node cka-c3-control-plane2
   kubectl --context cka-c3 -n kube-system get pod kube-apiserver-cka-c3-control-plane2
   ```

Why it works: a static Pod manifest that does not parse is ignored by the kubelet; after a kubelet restart the old container is stopped and nothing replaces it. The load balancer removes the dead backend, so the cluster API stays available through the other two API servers. `controlPlaneEndpoint` in the `kubeadm-config` ConfigMap is the shared HA endpoint that kubeadm puts in admin.conf and the workers' kubelet.conf.

Common issue: looking only at `kubectl get pods` (the stale mirror Pod looks fine) or at `crictl logs` (no container exists). Regenerating the manifest with `kubeadm init phase control-plane apiserver` is also accepted if the main flags (advertise address, etcd servers, service CIDR, certificates, secure port) stay the same.

## Question 3: Make a broken HPA scale (requests, memory metric, scale-up policy)

Domain: Troubleshooting; cluster: cka-c1 (no node access needed).

1. Find why the HPA does not work:

   ```bash
   ssh cka-c1
   kubectl -n hpa-lab get hpa search                 # TARGETS cpu: <unknown>/50%
   kubectl -n hpa-lab describe hpa search            # ScalingActive False, FailedGetResourceMetric: missing request for cpu
   kubectl -n hpa-lab get deploy search -o jsonpath='{.spec.template.spec.containers[0].resources}{"\n"}'   # {}
   kubectl top pods -n hpa-lab                       # metrics-server works
   ```

   A `Utilization` target is a percentage of the container's **request**. The Pods have no CPU request, so the HPA cannot compute a utilization even though metrics-server has the usage.

2. Add the requests (the image stays nginx:1.27):

   ```bash
   kubectl -n hpa-lab set resources deployment search -c search --requests=cpu=100m,memory=64Mi
   kubectl -n hpa-lab rollout status deployment/search
   ```

3. Edit the HPA: add the memory metric and the scale-up behavior, keep the CPU metric and the bounds:

   ```bash
   kubectl -n hpa-lab edit hpa search
   ```

   ```yaml
   spec:
     behavior:
       scaleUp:
         policies:
         - type: Pods
           value: 2
           periodSeconds: 60
     maxReplicas: 5
     metrics:
     - type: Resource
       resource:
         name: cpu
         target:
           type: Utilization
           averageUtilization: 50
     - type: Resource
       resource:
         name: memory
         target:
           type: AverageValue
           averageValue: 100Mi
     minReplicas: 2
   ```

   or non-interactively:

   ```bash
   kubectl -n hpa-lab patch hpa search --type=merge -p '{"spec":{"metrics":[{"type":"Resource","resource":{"name":"cpu","target":{"type":"Utilization","averageUtilization":50}}},{"type":"Resource","resource":{"name":"memory","target":{"type":"AverageValue","averageValue":"100Mi"}}}],"behavior":{"scaleUp":{"policies":[{"type":"Pods","value":2,"periodSeconds":60}]}}}}'
   ```

   `AverageValue` is an absolute amount per Pod (no request needed); a `Pods` policy limits how many Pods may be added within `periodSeconds`. The API server fills in the defaults of the other behavior fields (scaleDown, stabilization window, `selectPolicy: Max`); with a single policy `Max` and `Min` are the same.

4. Wait for the metrics of the new Pods (up to about a minute) and check:

   ```bash
   kubectl -n hpa-lab get hpa search                 # cpu: 0%/50%, memory: 4Mi/100Mi (example)
   kubectl -n hpa-lab describe hpa search | grep -A1 ScalingActive   # True ValidMetricFound
   ```

Common issue: adding only the memory metric (it works without requests, so ScalingActive can turn True while the CPU metric still fails), replacing the metrics list without the CPU metric, or using `Percent` instead of a `Pods` policy.

## Question 4: Logs of a crashed instance and prefixed logs of many Pods

Domain: Troubleshooting; cluster: cka-c1 (no node access needed).

1. Find the restarting container:

   ```bash
   ssh cka-c1
   kubectl -n ingest-lab get pods                     # ingest-b: 1/2 CrashLoopBackOff, RESTARTS > 0
   kubectl -n ingest-lab get pod ingest-b -o jsonpath='{range .status.containerStatuses[*]}{.name} {.restartCount}{"\n"}{end}'
   # parser 0, uploader N  -> the restarting container is uploader in ingest-b
   ```

2. Save the log of the previous instance. `--previous` (`-p`) reads the log of the last terminated instance of the container; without it you get the current instance:

   ```bash
   mkdir -p /home/candidate/exam/4
   kubectl -n ingest-lab logs ingest-b -c uploader --previous > /home/candidate/exam/4/uploader-previous.log
   cat /home/candidate/exam/4/uploader-previous.log   # ... ingest-b upload failed: token expired (attempt N)
   ```

3. Collect the ERROR lines of all parser containers of the last 5 minutes with the pod/container prefix:

   ```bash
   kubectl -n ingest-lab logs -l app=ingest -c parser --since=5m --tail=-1 --prefix | grep ERROR > /home/candidate/exam/4/parser-errors.txt
   head -n 3 /home/candidate/exam/4/parser-errors.txt   # [pod/ingest-a/parser] 2026-...Z ingest-a ERROR seq=8 batch rejected: schema mismatch
   cut -d' ' -f1 /home/candidate/exam/4/parser-errors.txt | sort | uniq -c   # all three pods
   ```

   `-l` selects every Pod with the label, `--prefix` adds `[pod/<name>/<container>]` to each line, `--since=5m` keeps only lines of the last 5 minutes. With a selector kubectl shows only the last 10 lines per Pod unless `--tail` is given, so `--tail=-1` returns all lines inside the 5 minutes.

Common issue: `kubectl logs ingest-b -c uploader` without `--previous` (gives the current instance), forgetting `-c` (ingest-b has two containers), `--timestamps` (adds a second timestamp, so the line is no longer the original), or collecting the parser lines without `--since=5m` (includes older lines).

## Question 5: Repair kube-proxy so Service orders works

Domain: Troubleshooting; cluster: cka-c3.

1. The Pods and endpoints of `orders` are fine, so look at the component that programs Service rules on every node:

   ```bash
   ssh cka-c3
   kubectl -n svc-lab get deploy,svc,endpointslices
   kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide
   kubectl -n kube-system logs <kube-proxy-pod-on-cka-c3-control-plane>
   ```

   kube-proxy fails with `failed to read config file "/var/lib/kube-proxy/kube-proxy.conf": open ...: no such file or directory`. Older Services still work only because their iptables rules were written before kube-proxy failed.

2. Compare the argument with the ConfigMap that is mounted at `/var/lib/kube-proxy`:

   ```bash
   kubectl -n kube-system get ds kube-proxy -o jsonpath='{.spec.template.spec.containers[0].command}'; echo
   kubectl -n kube-system get cm kube-proxy -o jsonpath='{.data}' | head -c 300; echo
   ```

   The ConfigMap provides `config.conf` (and `kubeconfig.conf`), not `kube-proxy.conf`.

3. Fix the DaemonSet (edit the `--config` line to `--config=/var/lib/kube-proxy/config.conf`):

   ```bash
   kubectl -n kube-system edit ds kube-proxy
   kubectl -n kube-system get pods -l k8s-app=kube-proxy -o wide -w
   ```

   `kubectl rollout status` may not finish while other nodes of cka-c3 are NotReady (other questions); the kube-proxy Pods on `cka-c3-control-plane` and `cka-c3-control-plane3` must be Running and Ready.

4. Test the Service (do not touch Service/Deployment `orders`):

   ```bash
   kubectl -n svc-lab run tmp --rm -i --restart=Never --image=busybox:1.36 \
     --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c3-control-plane"},"tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}' \
     -- wget -qO- -T 5 http://orders.svc-lab
   exit
   ssh cka-c3-control-plane3
   curl -s -o /dev/null -w '%{http_code}\n' localhost:30090
   exit
   ```

Why it works: ClusterIP and NodePort traffic is translated by rules that kube-proxy writes on each node. A Service created while kube-proxy is down gets no rules, so it is unreachable although its endpoints are Ready; once kube-proxy runs with a valid config it syncs all Services.

Common issue: recreating the Service or restarting the orders Pods does not help (and is forbidden); deleting the kube-proxy Pods only recreates them with the same broken argument.

## Question 6: Upgrade the control plane of cka-c2 from v1.36.4 to v1.37.0

Domain: Cluster Architecture, Installation & Configuration; cluster: cka-c2 (node: cka-c2-control-plane).

1. Look at the cluster and drain the control plane node (from the cka-c2 shell, which has the kubeconfig):

   ```bash
   ssh cka-c2
   kubectl get nodes                                  # both v1.36.4
   kubectl get deploy web                             # 2/2
   kubectl drain cka-c2-control-plane --ignore-daemonsets --delete-emptydir-data
   exit
   ```

   DaemonSet Pods (calico-node, kube-proxy) cannot be evicted, `--ignore-daemonsets` leaves them in place. The `web` Pods run on the worker (the control plane is tainted), so they are not touched.

2. On the control plane node, install the new kubeadm first and plan the upgrade:

   ```bash
   ssh cka-c2-control-plane
   ls -l /opt/k8s-v1.37.0/
   install -m 0755 /opt/k8s-v1.37.0/kubeadm /usr/bin/kubeadm
   kubeadm version -o short                          # v1.37.0
   kubeadm upgrade plan v1.37.0
   ```

   Pass the target version explicitly: without it `kubeadm upgrade plan` tries to look up the latest stable version on the Internet. kubeadm must be upgraded before `upgrade apply`, because a kubeadm binary can only upgrade to its own version.

3. Apply the upgrade (takes about 3-4 minutes: kubeadm replaces the static Pod manifests of etcd 3.6.8 -> 3.7.0, kube-apiserver, kube-controller-manager and kube-scheduler one by one and waits for each, then updates CoreDNS, kube-proxy and the `kubeadm-config` ConfigMap):

   ```bash
   kubeadm upgrade apply v1.37.0 -y
   # [upgrade] SUCCESS! A control plane node of your cluster was upgraded to "v1.37.0".
   ```

4. Upgrade the kubelet and kubectl on the same node and restart the kubelet:

   ```bash
   install -m 0755 /opt/k8s-v1.37.0/kubelet /usr/bin/kubelet
   install -m 0755 /opt/k8s-v1.37.0/kubectl /usr/bin/kubectl
   systemctl daemon-reload
   systemctl restart kubelet
   systemctl is-active kubelet
   kubelet --version; kubectl version --client       # v1.37.0
   exit
   ```

   `kubeadm upgrade apply` does not touch the kubelet binary; the node keeps reporting v1.36.4 until the new kubelet runs.

5. Make the node schedulable again and verify:

   ```bash
   ssh cka-c2
   kubectl uncordon cka-c2-control-plane
   kubectl get nodes                                  # control-plane v1.37.0 Ready, worker v1.36.4 Ready
   kubectl -n kube-system get pods -o wide | grep cka-c2-control-plane
   kubectl get deploy web                             # 2/2
   ```

   The worker stays at v1.36.4: a kubelet one minor version older than the API server is supported. kubeadm also rolls the kube-proxy DaemonSet to v1.37.0 on every node; that is expected and does not count as upgrading the worker.

Common issue: running `kubeadm upgrade apply` with the old kubeadm binary (it refuses a version newer than itself), running `kubeadm upgrade plan` without a version (tries to reach the Internet), forgetting to restart the kubelet or to uncordon the node, or also replacing the binaries on cka-c2-worker.

## Question 7: Remove a stray etcd member from the HA cluster

Domain: Cluster Architecture; cluster: cka-c3 (node: cka-c3-control-plane).

1. On the first control plane, list the members (node shells are root):

   ```bash
   ssh cka-c3-control-plane
   export ETCDCTL_API=3
   alias e='etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key'
   e member list -w table
   ```

   Four members are listed. The extra one is `unstarted`, has an empty name, `IS LEARNER true` and the peer URL `https://172.31.255.254:2380`, which belongs to no node. (A member only gets its name after it has started once.)

2. Remove it by its ID and check the cluster:

   ```bash
   e member remove <ID-of-the-unstarted-member>
   e member list -w table
   e endpoint health --cluster
   e endpoint status --cluster -w table
   ```

   Three started members remain (`cka-c3-control-plane`, `cka-c3-control-plane2`, `cka-c3-control-plane3`) and all three endpoints are healthy. The row with `IS LEADER true` in `endpoint status` gives the leader's member ID; map it to the name with `member list`.

3. Print the lines for `members.txt`, then write both files on the jumphost:

   ```bash
   e member list | awk -F', ' '{print $1 "," $3}'     # copy this output
   exit
   mkdir -p /home/candidate/exam/7
   vi /home/candidate/exam/7/members.txt   # 3 lines: <id>,<name>
   echo <leader-name> > /home/candidate/exam/7/leader.txt
   ```

Why it works: `member add --learner` registers a non-voting member that never started, so it does not affect quorum and `endpoint health --cluster` silently skips it (it has no client URL). It must be removed by ID because it has no name.

Common issue: removing a real member by mistake (identify the stray member by `unstarted` / its peer URL, never by guessing a name); writing the IDs in decimal (`-w json` prints decimal IDs) instead of hex; the leader can change after a member change, so read it last.

## Question 8: Token kubeconfig for a CI ServiceAccount

Domain: Cluster Architecture; cluster: cka-c1 (namespace: ci, no node access needed).

1. Create the ServiceAccount, the Role limited to one ConfigMap with `resourceNames`, and the RoleBinding:

   ```bash
   ssh cka-c1
   kubectl -n ci create serviceaccount deployer
   kubectl -n ci create role config-updater --verb=get,update,patch --resource=configmaps --resource-name=app-config
   kubectl -n ci create rolebinding deployer-config-updater --role=config-updater --serviceaccount=ci:deployer
   kubectl -n ci auth can-i patch configmap/app-config --as=system:serviceaccount:ci:deployer    # yes
   kubectl -n ci auth can-i get configmap/other-config --as=system:serviceaccount:ci:deployer   # no
   ```

2. Since Kubernetes 1.24 no token Secret is created automatically. Create one; the token controller fills `data.token` (and `ca.crt`):

   ```bash
   cat <<'EOF2' | kubectl apply -f -
   apiVersion: v1
   kind: Secret
   metadata:
     name: deployer-token
     namespace: ci
     annotations:
       kubernetes.io/service-account.name: deployer
   type: kubernetes.io/service-account-token
   EOF2
   kubectl -n ci describe secret deployer-token      # token: eyJ...
   ```

3. Build the kubeconfig with the embedded CA and the token from the Secret:

   ```bash
   cd /home/candidate/exam/8
   kubectl -n ci get secret deployer-token -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt
   TOKEN=$(kubectl -n ci get secret deployer-token -o jsonpath='{.data.token}' | base64 -d)
   kubectl config --kubeconfig deployer.kubeconfig set-cluster cka-c1 --server=https://k8s-api-server:6443 --certificate-authority=ca.crt --embed-certs=true
   kubectl config --kubeconfig deployer.kubeconfig set-credentials deployer --token="$TOKEN"
   kubectl config --kubeconfig deployer.kubeconfig set-context deployer@cka-c1 --cluster=cka-c1 --user=deployer --namespace=ci
   kubectl config --kubeconfig deployer.kubeconfig use-context deployer@cka-c1
   ```

4. Self-check with the new file only:

   ```bash
   kubectl --kubeconfig deployer.kubeconfig auth whoami                               # system:serviceaccount:ci:deployer
   kubectl --kubeconfig deployer.kubeconfig -n ci annotate configmap app-config example=1 --overwrite
   kubectl --kubeconfig deployer.kubeconfig -n ci get configmap other-config         # Forbidden
   kubectl --kubeconfig deployer.kubeconfig -n ci auth can-i delete configmap/app-config   # no
   ```

Why it works: a Role rule with `resourceNames` only matches requests that name that object, so get/update/patch work on app-config while other ConfigMaps (and list, which has no name) are denied. A Secret of type `kubernetes.io/service-account-token` with the `kubernetes.io/service-account.name` annotation gets a non-expiring token for that ServiceAccount; the API server maps it to `system:serviceaccount:ci:deployer`.

Common issue: using `kubectl create token deployer` gives a short-lived token that is not the one in Secret deployer-token. Forgetting the annotation leaves the Secret without a token. `--resource-name` without `--resource=configmaps`, or adding `list`, breaks the scope check; `--certificate-authority` without `--embed-certs=true` stores a path instead of the CA.

## Question 9: Install a Helm chart with a CRD and create a custom resource

Domain: Cluster Architecture; cluster: cka-c1 (namespaces: backup-system, apps; no node access needed).

1. Look at the chart and the production values:

   ```bash
   ssh cka-c1
   cd /home/candidate/exam/9
   helm show chart backup-operator-1.2.0.tgz
   helm show values backup-operator-1.2.0.tgz
   cat values-prod.yaml
   helm show crds backup-operator-1.2.0.tgz | head -40
   ```

2. Install the release. `--set` always wins over `-f`, so `replicaCount: 1` from the file becomes 2:

   ```bash
   helm install backup backup-operator-1.2.0.tgz -n backup-system --create-namespace \
     -f values-prod.yaml --set replicaCount=2 --wait --timeout 3m
   helm -n backup-system list
   helm -n backup-system get values backup        # logLevel, storage.*, replicaCount: 2
   kubectl -n backup-system get deploy backup-backup-operator   # 2/2
   ```

3. Check the CRD that Helm installed from the chart's `crds/` directory:

   ```bash
   kubectl get crd backuppolicies.backup.ckx.io
   kubectl wait --for=condition=Established crd/backuppolicies.backup.ckx.io --timeout=60s
   ```

4. Find the field names with `kubectl explain`, then create the BackupPolicy:

   ```bash
   kubectl explain backuppolicy.spec --recursive
   kubectl explain backuppolicy.spec.retention.days
   cat <<'EOF2' | kubectl apply -f -
   apiVersion: backup.ckx.io/v1
   kind: BackupPolicy
   metadata:
     name: nightly
     namespace: apps
   spec:
     schedule: "0 2 * * *"
     retention:
       days: 7
   EOF2
   kubectl -n apps get backuppolicy nightly      # SCHEDULE 0 2 * * *, RETENTION-DAYS 7
   ```

Why it works: on `helm install`, Helm creates every CRD from the chart's `crds/` directory before rendering the templates, so the BackupPolicy API exists right after the install (Helm never upgrades or deletes those CRDs later). `helm get values` shows the user-supplied values: the keys from `values-prod.yaml` plus the `--set` override. The CRD's openAPI schema documents the fields for `kubectl explain` and rejects wrong types or out-of-range values.

Common issue: an unquoted cron expression starting with `*` breaks YAML, and `retention: 7` or `days: "7"` is rejected by the schema (retention is an object, days an integer between 1 and 30). Installing with `--skip-crds`, editing the CRD, forgetting `-f values-prod.yaml`, or installing into another namespace fails the checks.

## Question 10: Migrate a TLS Ingress to the Gateway API

Domain: Services & Networking; cluster: cka-c1 (namespace: web-migrate).

1. Look at the Ingress you are replacing:

   ```bash
   ssh cka-c1
   kubectl -n web-migrate get ingress shop -o yaml
   kubectl -n web-migrate get svc app api
   kubectl -n web-migrate get secret shop-tls
   kubectl get gatewayclass envoy
   ```

2. Save this manifest as `/home/candidate/exam/10/shop-gw.yaml`. The Gateway terminates TLS with the existing Secret; one HTTPRoute is attached only to the HTTPS listener and carries the two paths, the other is attached only to the HTTP listener and redirects:

   ```yaml
   apiVersion: gateway.networking.k8s.io/v1
   kind: Gateway
   metadata:
     name: shop-gw
     namespace: web-migrate
   spec:
     gatewayClassName: envoy
     listeners:
     - name: http
       protocol: HTTP
       port: 80
     - name: https
       protocol: HTTPS
       port: 443
       hostname: shop.ckx.local
       tls:
         mode: Terminate
         certificateRefs:
         - kind: Secret
           name: shop-tls
   ---
   apiVersion: gateway.networking.k8s.io/v1
   kind: HTTPRoute
   metadata:
     name: shop
     namespace: web-migrate
   spec:
     parentRefs:
     - name: shop-gw
       sectionName: https
     hostnames:
     - shop.ckx.local
     rules:
     - matches:
       - path:
           type: PathPrefix
           value: /api
       backendRefs:
       - name: api
         port: 80
     - matches:
       - path:
           type: PathPrefix
           value: /
       backendRefs:
       - name: app
         port: 80
   ---
   apiVersion: gateway.networking.k8s.io/v1
   kind: HTTPRoute
   metadata:
     name: shop-http-redirect
     namespace: web-migrate
   spec:
     parentRefs:
     - name: shop-gw
       sectionName: http
     hostnames:
     - shop.ckx.local
     rules:
     - filters:
       - type: RequestRedirect
         requestRedirect:
           scheme: https
           statusCode: 301
   ```

3. Apply it, check the status, then delete the Ingress:

   ```bash
   kubectl apply -f /home/candidate/exam/10/shop-gw.yaml
   kubectl -n web-migrate get gateway shop-gw        # PROGRAMMED True, ADDRESS from MetalLB
   kubectl -n web-migrate get httproute shop shop-http-redirect -o jsonpath='{range .items[*]}{.metadata.name}: {range .status.parents[*].conditions[*]}{.type}={.status} {end}{"\n"}{end}'
   kubectl -n web-migrate delete ingress shop
   ```

4. Test from a pod (the jumphost cannot reach MetalLB addresses). The pod gets the CA from a ConfigMap:

   ```bash
   kubectl -n web-migrate create configmap shop-ca --from-file=ca.crt=/home/candidate/exam/10/ca.crt
   cat <<'EOF2' | kubectl apply -f -
   apiVersion: v1
   kind: Pod
   metadata:
     name: t
     namespace: web-migrate
   spec:
     containers:
     - name: curl
       image: curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c
       command: ["sleep", "3600"]
       volumeMounts: [{name: ca, mountPath: /ca}]
     volumes:
     - name: ca
       configMap: {name: shop-ca}
   EOF2
   kubectl -n web-migrate wait --for=condition=Ready pod/t --timeout=60s
   GW=$(kubectl -n web-migrate get gateway shop-gw -o jsonpath='{.status.addresses[0].value}')
   kubectl -n web-migrate exec t -- curl -s --cacert /ca/ca.crt --resolve shop.ckx.local:443:$GW https://shop.ckx.local/
   kubectl -n web-migrate exec t -- curl -s --cacert /ca/ca.crt --resolve shop.ckx.local:443:$GW https://shop.ckx.local/api
   kubectl -n web-migrate exec t -- curl -sI -H 'Host: shop.ckx.local' http://$GW/
   kubectl -n web-migrate delete pod t --wait=false; kubectl -n web-migrate delete configmap shop-ca
   ```

   Expected: `app`, `api`, then `HTTP/1.1 301 Moved Permanently` with `location: https://shop.ckx.local/`.

Why it works: the HTTPS listener presents the certificate from `shop-tls` (SAN shop.ckx.local, signed by the exam CA, so `--cacert ca.crt` verifies it) and passes decrypted requests to routes attached with `sectionName: https`. Path matching uses the longest prefix, so `/api` wins over `/` regardless of rule order, and the path is forwarded unchanged, like the Ingress. The redirect route is attached only to the HTTP listener; `RequestRedirect` with `scheme: https` keeps host and path and uses the default port 443, so `Location` is `https://shop.ckx.local/`.

Common issue: attaching the content route without `sectionName` also binds it to the HTTP listener, where it competes with the redirect route and plain HTTP may serve content instead of 301. `certificateRefs` must name the Secret in the same namespace. Forgetting to delete the Ingress, or using statusCode 302 (the default), fails the checks.

## Question 11: Default deny with a port-range ingress rule and an egress allow-list

Domain: Services & Networking; cluster: cka-c1 (namespaces: payments, frontend, db).

1. Connect and check the labels you will select on:

   ```bash
   ssh cka-c1
   kubectl -n payments get pods --show-labels
   kubectl -n frontend get pods --show-labels
   kubectl -n db get pods --show-labels
   kubectl get ns frontend db kube-system --show-labels   # kubernetes.io/metadata.name=<name> is set automatically
   kubectl -n kube-system get pods -l k8s-app=kube-dns
   ```

2. Save the three policies as `/home/candidate/exam/11/payments-policies.yaml`:

   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: default-deny
     namespace: payments
   spec:
     podSelector: {}
     policyTypes:
     - Ingress
     - Egress
   ---
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: api-ingress
     namespace: payments
   spec:
     podSelector:
       matchLabels:
         app: api
     policyTypes:
     - Ingress
     ingress:
     - from:
       - namespaceSelector:
           matchLabels:
             kubernetes.io/metadata.name: frontend
         podSelector:
           matchLabels:
             role: web
       ports:
       - protocol: TCP
         port: 8080
         endPort: 8089
   ---
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: api-egress
     namespace: payments
   spec:
     podSelector:
       matchLabels:
         app: api
     policyTypes:
     - Egress
     egress:
     - to:
       - namespaceSelector:
           matchLabels:
             kubernetes.io/metadata.name: db
         podSelector:
           matchLabels:
             app: postgres
       ports:
       - protocol: TCP
         port: 5432
     - to:
       - namespaceSelector:
           matchLabels:
             kubernetes.io/metadata.name: kube-system
         podSelector:
           matchLabels:
             k8s-app: kube-dns
       ports:
       - protocol: UDP
         port: 53
       - protocol: TCP
         port: 53
   ```

3. Apply and test:

   ```bash
   kubectl --context cka-c1 apply -f /home/candidate/exam/11/payments-policies.yaml
   kubectl --context cka-c1 -n frontend run tw --rm -i --restart=Never --image=busybox:1.36 --labels=role=web -- \
     sh -c 'wget -qO- -T 3 http://api.payments:8080/; wget -qO- -T 3 http://api.payments:8085/; wget -qO- -T 3 http://api.payments:9090/ || echo blocked-9090'
   kubectl --context cka-c1 -n frontend run ta --rm -i --restart=Never --image=busybox:1.36 --labels=role=admin -- \
     sh -c 'wget -qO- -T 3 http://api.payments:8080/ || echo blocked-admin'
   kubectl --context cka-c1 -n payments run te --rm -i --restart=Never --image=busybox:1.36 --labels=app=api -- \
     sh -c 'nslookup postgres.db.svc.cluster.local; wget -qO- -T 3 http://postgres.db:5432/; wget -qO- -T 3 http://web.frontend/ || echo blocked-frontend'
   ```

   Expected: `api-8080`, `api-8085`, `blocked-9090`; `blocked-admin`; the name resolves, port 5432 answers `pg`, then `blocked-frontend`. (The frontend test pods have no egress policy, so they can resolve `api.payments` by name.)

Why it works: NetworkPolicies are additive allow-lists. `default-deny` isolates every pod in `payments` in both directions; `api-ingress` and `api-egress` add the only allowed paths for `app=api`. `endPort` turns the single port entry into the range 8080-8089, so 8085 is allowed and 9090 is not. In each `from`/`to` item, `namespaceSelector` and `podSelector` are in the same list entry, so both must match (AND). Traffic to a Service ClusterIP is checked after DNAT against the destination pod and port.

Common issue: putting `namespaceSelector` and `podSelector` in separate list items (`- namespaceSelector` / `- podSelector`) turns the AND into an OR (all of frontend, including role=admin, is allowed). Forgetting the DNS rule in `api-egress` breaks every request by name, because `default-deny` also blocks egress to CoreDNS. Listing ports 8080 and 8085 separately instead of `port: 8080` + `endPort: 8089` loses the s2 points.

## Question 12: Rewrite and static host entries in CoreDNS

Domain: Services & Networking; cluster: cka-c1 (namespaces: kube-system, dns-rw).

1. Connect and read the current Corefile and the target Service:

   ```bash
   ssh cka-c1
   kubectl -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}'
   kubectl -n dns-rw get service postgres          # note the ClusterIP
   ```

2. Edit the ConfigMap and add two plugins inside the existing `.:53 { ... }` block (for example right after the `.:53 {` line). Keep every other line as it is:

   ```bash
   kubectl -n kube-system edit configmap coredns
   ```

   ```
   .:53 {
       rewrite name db.prod.internal postgres.dns-rw.svc.cluster.local
       hosts {
          172.30.0.50 mirror.internal
          fallthrough
       }
       errors
       ...
       kubernetes cluster.local in-addr.arpa ip6.arpa {
       ...
   }
   ```

3. Activate the change (the `reload` plugin also picks it up, but only after the kubelet synced the ConfigMap volume, which can take over a minute):

   ```bash
   kubectl -n kube-system rollout restart deployment coredns
   kubectl -n kube-system rollout status deployment coredns --timeout=120s
   ```

   If the new pods crash, the Corefile has a syntax error: `kubectl -n kube-system logs deployment/coredns`.

4. Verify from a pod:

   ```bash
   kubectl run dns-test --rm -i --restart=Never --image=busybox:1.36 -- \
     sh -c 'nslookup db.prod.internal; nslookup mirror.internal; nslookup kubernetes.default.svc.cluster.local'
   ```

   Expected: `db.prod.internal` returns the ClusterIP of `dns-rw/postgres`, `mirror.internal` returns `172.30.0.50`, `kubernetes.default` returns `10.96.0.1`.

Why it works: CoreDNS runs plugins in a fixed order (compiled in), not in Corefile order: `rewrite` changes the question `db.prod.internal` to `postgres.dns-rw.svc.cluster.local` before the `kubernetes` plugin answers it. For an `exact` name rule (the default) the answer name is rewritten back to `db.prod.internal` automatically, so clients accept the reply. `hosts` answers `mirror.internal` from the inline entry; its zone is the whole server block (`.`), so without `fallthrough` it would answer NXDOMAIN for every other name, including cluster Services.

Common issue: forgetting `fallthrough` breaks all cluster DNS (the `hosts` plugin runs before `kubernetes`). Putting the new plugins in a separate server block (for example `prod.internal:53 { rewrite ... }`) does not work because that block has no `kubernetes` plugin to answer the rewritten name. Hard-coding the ClusterIP in `hosts` instead of using `rewrite` loses the s1 points.

## Question 13: Staged StatefulSet rollout with a partition

Domain: Workloads & Scheduling; cluster: cka-c1 (namespace: sts-lab).

1. Connect and look at the StatefulSet and its pods:

   ```bash
   ssh cka-c1
   kubectl -n sts-lab get statefulset kv -o jsonpath='{.spec.updateStrategy}{"\n"}'
   kubectl -n sts-lab get pods -l app=kv -o custom-columns=NAME:.metadata.name,IMAGE:.spec.containers[0].image
   ```

2. Set the partition to 2 FIRST, then change the image:

   ```bash
   kubectl -n sts-lab patch statefulset kv --type=merge \
     -p '{"spec":{"updateStrategy":{"type":"RollingUpdate","rollingUpdate":{"partition":2}}}}'
   kubectl -n sts-lab set image statefulset/kv nginx=nginx:1.27
   ```

   (`kubectl -n sts-lab edit statefulset kv` and changing both fields in one save is also fine.)

3. Wait for the partitioned rollout and check the result:

   ```bash
   kubectl -n sts-lab rollout status statefulset/kv --timeout=180s
   kubectl -n sts-lab get pods -l app=kv -L controller-revision-hash \
     -o custom-columns=NAME:.metadata.name,IMAGE:.spec.containers[0].image
   ```

   Expected: `partitioned roll out complete: 2 new pods have been updated...`; kv-2 and kv-3 run `nginx:1.27`, kv-0 and kv-1 `nginx:1.25`.

Why it works: with `RollingUpdate` and `partition: N`, the controller updates only pods with an ordinal >= N to the new revision (`status.updateRevision`); pods below N stay on (and are even recreated with) the current revision. Later, lowering the partition to 0 finishes the rollout.

Common issue: changing the image while the partition is still 0 starts rolling all pods (kv-3 first, down to kv-0); setting the partition afterwards does not roll back the pods that were already updated. If that happened, set the image back to nginx:1.25 with partition 0, wait for all pods to return, and redo step 2 in the right order. Deleting and recreating the StatefulSet changes its uid and loses the s1 points.

## Question 14: Spread a Deployment over the workers with a projected volume

Domain: Workloads & Scheduling; cluster: cka-c1 (workers `cka-c1-worker`, `cka-c1-worker2`).

1. Look at the inputs and the node labels:

       ssh cka-c1
       kubectl -n edge-lab get configmap edge-config secret edge-tls
       kubectl get nodes -L node-role.kubernetes.io/control-plane

   Only `cka-c1-control-plane` has the label `node-role.kubernetes.io/control-plane`.

2. Create the Deployment:

       cat <<'EOF' | kubectl apply -f -
       apiVersion: apps/v1
       kind: Deployment
       metadata:
         name: edge
         namespace: edge-lab
       spec:
         replicas: 4
         selector:
           matchLabels:
             app: edge
         template:
           metadata:
             labels:
               app: edge
           spec:
             topologySpreadConstraints:
               - maxSkew: 1
                 topologyKey: kubernetes.io/hostname
                 whenUnsatisfiable: DoNotSchedule
                 labelSelector:
                   matchLabels:
                     app: edge
             affinity:
               nodeAffinity:
                 requiredDuringSchedulingIgnoredDuringExecution:
                   nodeSelectorTerms:
                     - matchExpressions:
                         - key: node-role.kubernetes.io/control-plane
                           operator: DoesNotExist
             containers:
               - name: nginx
                 image: nginx:1.27
                 ports:
                   - containerPort: 80
                 volumeMounts:
                   - name: edge-conf
                     mountPath: /etc/edge
                     readOnly: true
             volumes:
               - name: edge-conf
                 projected:
                   sources:
                     - configMap:
                         name: edge-config
                     - secret:
                         name: edge-tls
       EOF

   The node affinity removes the control plane from the candidate nodes, so only the two workers count for the spread constraint (node affinity also limits which nodes the skew is computed over). With maxSkew 1 and `DoNotSchedule`, 4 Pods on 2 nodes must end up 2/2. The projected volume merges the ConfigMap and the Secret keys into one directory.

3. Verify:

       kubectl -n edge-lab rollout status deployment/edge
       kubectl -n edge-lab get pods -l app=edge -o wide
       kubectl -n edge-lab exec deploy/edge -- ls /etc/edge

   Two Pods run on each worker, and `/etc/edge` lists `edge.conf` and `tls.crt`.

Common issue: without the node affinity the spread constraint still counts the tainted control plane as a domain with 0 Pods (default `nodeTaintsPolicy: Ignore`), so only 1 Pod per worker can be placed and 2 Pods stay Pending; relying on the taint also fails the spec check; `ScheduleAnyway` or a labelSelector that does not match the Pod labels fails it too (with a wrong selector the constraint counts no Pods and gives no real spread); two separate volumes on `/etc/edge` cannot be mounted at the same path, use one `projected` volume.

## Question 15: Fix a failing CronJob and trigger a manual run

Domain: Workloads & Scheduling; cluster: cka-c1.

1. Find out why the run failed:

       ssh cka-c1
       kubectl -n batch-lab get cronjob,job,pod
       kubectl -n batch-lab describe job db-migrate-run1
       kubectl -n batch-lab logs job/db-migrate-run1

   The log shows `migration attempt 1` and the Job is `Failed` with reason `BackoffLimitExceeded`. The script needs 3 attempts and keeps its counter on an emptyDir, which only survives container restarts inside the same Pod. With `restartPolicy: Never` a failed container is never restarted (a retry would be a new Pod with an empty counter), and `backoffLimit: 0` allows no retry at all.

2. Fix the CronJob (the six fields live at different levels: CronJob spec, Job spec, Pod spec):

       kubectl -n batch-lab patch cronjob db-migrate --type=merge -p '{"spec":{"concurrencyPolicy":"Forbid","successfulJobsHistoryLimit":2,"failedJobsHistoryLimit":1,"jobTemplate":{"spec":{"backoffLimit":4,"activeDeadlineSeconds":120,"template":{"spec":{"restartPolicy":"OnFailure"}}}}}}'

   (`kubectl -n batch-lab edit cronjob db-migrate` works too.) Check:

       kubectl -n batch-lab get cronjob db-migrate -o yaml | grep -E 'concurrencyPolicy|HistoryLimit|backoffLimit|activeDeadlineSeconds|restartPolicy'

3. Create the Job from the fixed CronJob and wait for it:

       kubectl -n batch-lab create job db-migrate-manual --from=cronjob/db-migrate
       kubectl -n batch-lab wait --for=condition=Complete job/db-migrate-manual --timeout=150s
       kubectl -n batch-lab get pods -l batch.kubernetes.io/job-name=db-migrate-manual

   `--from=cronjob/` copies the CronJob's current `jobTemplate` and adds the annotation `cronjob.kubernetes.io/instantiate: manual`. The Pod shows `RESTARTS 2` and `Completed`: the container failed twice and succeeded on the third attempt in the same Pod.

Common issue: a Job created before the CronJob was fixed copies the old template (`Never`, backoffLimit 0) and fails; delete it and create it again after the fix. Writing the Job by hand without `--from=cronjob/` misses the `instantiate: manual` annotation.

## Question 16: StorageClass and a ReadWriteOncePod claim

Domain: Storage; cluster: cka-c1.

1. Create the StorageClass (no default annotation):

       ssh cka-c1
       cat <<'EOF' | kubectl apply -f -
       apiVersion: storage.k8s.io/v1
       kind: StorageClass
       metadata:
         name: single-writer
       provisioner: rancher.io/local-path
       reclaimPolicy: Delete
       volumeBindingMode: WaitForFirstConsumer
       EOF

2. Create the claim and the Pod. `ReadWriteOncePod` is the access mode that allows a single Pod cluster-wide (`ReadWriteOnce` only restricts to a single node, so several Pods on that node could share it):

       cat <<'EOF' | kubectl apply -f -
       apiVersion: v1
       kind: PersistentVolumeClaim
       metadata:
         name: ledger-data
         namespace: rwop-lab
       spec:
         storageClassName: single-writer
         accessModes:
           - ReadWriteOncePod
         resources:
           requests:
             storage: 256Mi
       ---
       apiVersion: v1
       kind: Pod
       metadata:
         name: writer
         namespace: rwop-lab
       spec:
         containers:
           - name: writer
             image: busybox:1.36
             command: ["sh", "-c", "date >> /data/ledger.log; sleep 86400"]
             volumeMounts:
               - name: ledger
                 mountPath: /data
         volumes:
           - name: ledger
             persistentVolumeClaim:
               claimName: ledger-data
       EOF

   With `WaitForFirstConsumer` the claim stays `Pending` until the Pod is scheduled; then local-path provisions the volume on that node and the claim becomes `Bound`.

3. Verify:

       kubectl -n rwop-lab wait --for=condition=Ready pod/writer --timeout=120s
       kubectl -n rwop-lab get pvc ledger-data
       kubectl get storageclass single-writer

   Optional check: a second Pod with the same claim stays `Pending`, and `kubectl describe pod` shows `FailedScheduling ... PersistentVolumeClaim with ReadWriteOncePod access mode already in-use by another pod`. Delete it afterwards.

Common issue: `ReadWriteOnce` lets a second Pod on the same node mount the volume, so the grader's second Pod starts and the check fails; a claim without `storageClassName` uses the default class `standard`. StorageClass and claim fields are immutable: delete and recreate them (claim first) to change them.

## Question 17: Bind a Pending claim to an existing PersistentVolume

Domain: Storage; cluster: cka-c1 (PV `reports-pv` is a hostPath volume on node `cka-c1-worker`).

1. Compare the PV and the claim:

       ssh cka-c1
       kubectl get pv reports-pv --show-labels
       kubectl -n reports-lab get pvc reports-claim -o yaml
       kubectl -n reports-lab describe pvc reports-claim

   The PV offers 1Gi, `ReadWriteOnce`, class `manual`, label `tier=reports`. The claim asks for 2Gi (more than the PV), `ReadWriteMany` (not offered by the PV) and selects `tier=report` (wrong label value), so no PV matches and the claim stays `Pending`.

2. A bound or pending claim's spec is immutable except for a larger request, so delete the Pod (it holds the claim through `pvc-protection`) and the claim, keeping their manifests:

       kubectl -n reports-lab get pod report-viewer -o yaml > /tmp/report-viewer.yaml
       kubectl -n reports-lab delete pod report-viewer
       kubectl -n reports-lab delete pvc reports-claim

3. Recreate the claim with matching values (or use `volumeName: reports-pv` instead of the selector):

       cat <<'EOF' | kubectl apply -f -
       apiVersion: v1
       kind: PersistentVolumeClaim
       metadata:
         name: reports-claim
         namespace: reports-lab
       spec:
         storageClassName: manual
         accessModes:
           - ReadWriteOnce
         resources:
           requests:
             storage: 1Gi
         selector:
           matchLabels:
             tier: reports
       EOF
       kubectl -n reports-lab get pvc reports-claim

   It becomes `Bound` to `reports-pv` right away (no StorageClass object `manual` exists, so binding is immediate).

4. Recreate the Pod (remove `status`, `nodeName` and other server fields from the saved file, or write it again):

       cat <<'EOF' | kubectl apply -f -
       apiVersion: v1
       kind: Pod
       metadata:
         name: report-viewer
         namespace: reports-lab
       spec:
         containers:
           - name: viewer
             image: busybox:1.36
             command: ["sleep", "86400"]
             volumeMounts:
               - name: reports
                 mountPath: /reports
         volumes:
           - name: reports
             persistentVolumeClaim:
               claimName: reports-claim
       EOF
       kubectl -n reports-lab wait --for=condition=Ready pod/report-viewer --timeout=120s
       kubectl -n reports-lab exec report-viewer -- cat /reports/summary.txt

   The PV's node affinity places the Pod on `cka-c1-worker`, where `/mnt/reports/summary.txt` lives.

Common issue: `kubectl edit pvc` cannot change access modes or the selector (immutable); changing the PV (label, capacity, access mode) or recreating it fails the grader, which compares the PV uid and a hash of its spec with the values recorded at setup. Fixing only one or two of the three mismatches still leaves the claim `Pending`.
