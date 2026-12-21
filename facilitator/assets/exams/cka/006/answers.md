# CKA Mock Exam 2 (multi-cluster, KIND) - Solutions

Each question lists its cluster and host. Connect with `ssh cka-cX` for kubectl work (or `kubectl config use-context cka-cX`) and `ssh <node>` for node work. On KIND nodes you are already root, so `sudo -i` is not needed there.

## Question 1: Fix the kubelet container runtime endpoint on cka-c2-worker

Domain: Troubleshooting; cluster: cka-c2 (node: cka-c2-worker).

1. Connect to the node and look at kubelet. It is not stopped: it keeps restarting (`activating`). The journal shows why:

   ```bash
   ssh cka-c2-worker
   systemctl status kubelet --no-pager
   journalctl -u kubelet --no-pager -n 30
   ```

   The log says kubelet cannot validate the CRI v1 runtime API for endpoint `unix:///run/containerd/containerd-ckx.sock` (`no such file or directory`). containerd listens on `/run/containerd/containerd.sock` (`ls /run/containerd/`, `systemctl is-active containerd`).

2. Find where the endpoint is set. `/var/lib/kubelet/kubeadm-flags.env` only has node flags; the setting is `containerRuntimeEndpoint` in the kubelet config file:

   ```bash
   cat /var/lib/kubelet/kubeadm-flags.env
   grep -n containerRuntimeEndpoint /var/lib/kubelet/config.yaml
   ```

3. Correct only that line (the node shell is root), then restart kubelet and make sure it is enabled:

   ```bash
   sed -i 's#^containerRuntimeEndpoint:.*#containerRuntimeEndpoint: unix:///run/containerd/containerd.sock#' /var/lib/kubelet/config.yaml
   systemctl restart kubelet
   systemctl enable kubelet
   systemctl is-active kubelet; systemctl is-enabled kubelet
   ```

4. Back on the jumphost, wait for the node:

   ```bash
   exit
   kubectl --context cka-c2 get node cka-c2-worker -w
   ```

Why it works: kubelet talks to the container runtime only through the CRI socket given by `containerRuntimeEndpoint`. With a socket that does not exist, kubelet exits at start-up, stops posting node status, and after the grace period (about 40 s) the node becomes NotReady.

Common issue: adding `--container-runtime-endpoint` to `kubeadm-flags.env` or rewriting the whole config file changes other kubelet settings; the task allows changing only the broken line.

## Question 2: Repair kube-apiserver on cka-c3

Domain: Troubleshooting; cluster: cka-c3 (node: cka-c3-control-plane).

1. `kubectl --context cka-c3 get nodes` fails (connection refused), so diagnose on the node with `crictl`:

   ```bash
   ssh cka-c3-control-plane
   crictl ps -a --name kube-apiserver
   crictl logs <kube-apiserver-container-id>     # the newest Exited container
   ```

   The log shows `addrConn.createTransport failed to connect to {Addr: "127.0.0.1:2380" ...}` and `error creating storage factory: etcd grpc connection not ready`. Port 2380 is the etcd **peer** port; clients (the API server) must use the client port 2379:

   ```bash
   grep -n -- '--etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
   grep -n -- 'listen-client-urls\|listen-peer-urls' /etc/kubernetes/manifests/etcd.yaml
   ```

2. Fix the flag in the static Pod manifest (do not touch `etcd.yaml`):

   ```bash
   sed -i 's#--etcd-servers=https://127.0.0.1:2380#--etcd-servers=https://127.0.0.1:2379#' /etc/kubernetes/manifests/kube-apiserver.yaml
   ```

   kubelet recreates the static Pod; the API answers again after about 20 s (`crictl ps --name kube-apiserver`).

3. From the jumphost, check the API and create the ConfigMap:

   ```bash
   exit
   kubectl --context cka-c3 get --raw /readyz; echo
   kubectl --context cka-c3 -n kube-system get pods -l component=kube-apiserver
   kubectl --context cka-c3 -n default create configmap api-restored --from-literal=status=ok
   ```

Why it works: etcd serves clients on 2379 and only talks to other members on 2380; with 2380 the API server cannot build its storage backend and exits, so the whole cluster API is down.

Common issue: `kubectl` cannot help while the API server is down; use `crictl ps -a`/`crictl logs` and `journalctl -u kubelet` on the node instead.

## Question 3: Find the top memory container and top CPU pod of team=analytics

Domain: Troubleshooting; cluster: cka-c1 (no node access needed).

1. Open the cluster shell and check that metrics are available for the labelled pods in every namespace:

   ```bash
   ssh cka-c1
   kubectl top pod -A -l team=analytics
   ```

   Why: `kubectl top` reads metrics-server. New containers can take up to about a minute to show up; if you see "metrics not available", wait and retry.

2. Show one row per container (`--containers`) and sort by memory:

   ```bash
   kubectl top pod -A -l team=analytics --containers --sort-by=memory
   ```

   `--sort-by` orders the pods by their total and then the containers inside each pod, so read the whole list if pod totals are close. Here the first row is `metrics-b  etl-2  cruncher  ...  ~180Mi`: the `cruncher` container filled a memory-backed `emptyDir` (tmpfs), and tmpfs pages count in the working set of the container that wrote them. The pod `metrics-b/cache-warmer` uses more memory, but it is labelled `team=platform`, so the selector excludes it. Every other analytics container is below 40Mi.

3. Write the container in the requested format:

   ```bash
   mkdir -p /home/candidate/exam/3
   echo metrics-b/etl-2/cruncher > /home/candidate/exam/3/top-memory.txt
   ```

4. Sort the pods (pod total = sum of its containers) by CPU:

   ```bash
   kubectl top pod -A -l team=analytics --sort-by=cpu
   echo metrics-a/report-1 > /home/candidate/exam/3/top-cpu.txt
   ```

   `report-1` contains the `spinner` container, a busy loop limited to 400m; the others are idle.

5. Self-check:

   ```bash
   cat /home/candidate/exam/3/top-memory.txt /home/candidate/exam/3/top-cpu.txt
   ```

Common issue: forgetting `-A` (only the current namespace is listed) or `--containers` (the pod total of `etl-2` is shown instead of the container), or writing the name of the unlabelled `cache-warmer` pod. The grader compares the files with the live `kubectl top` output.

## Question 4: Ship a file log with a native sidecar

Domain: Troubleshooting; cluster: cka-c1 (no node access needed).

1. Inspect the Deployment and confirm that the app logs nothing to stdout:

   ```bash
   ssh cka-c1
   kubectl -n logging-lab get deployment ledger-app -o yaml
   kubectl -n logging-lab logs deployment/ledger-app -c app --tail=5     # empty
   ```

2. Add the native sidecar. A native sidecar is an entry in `initContainers` with `restartPolicy: Always`: kubelet starts it before the app containers and keeps it running (and restarts it) for the life of the Pod, instead of waiting for it to finish. Open the Deployment and add the block under `spec.template.spec` (same level as `containers`), without touching `containers`:

   ```bash
   kubectl -n logging-lab edit deployment ledger-app
   ```

   ```yaml
         initContainers:
         - name: log-shipper
           image: busybox:1.36
           restartPolicy: Always
           command: ["sh", "-c", "tail -n +1 -F /var/log/app/app.log"]
           volumeMounts:
           - name: logs
             mountPath: /var/log/app
   ```

   or non-interactively:

   ```bash
   kubectl -n logging-lab patch deployment ledger-app --type=strategic -p '{"spec":{"template":{"spec":{"initContainers":[{"name":"log-shipper","image":"busybox:1.36","restartPolicy":"Always","command":["sh","-c","tail -n +1 -F /var/log/app/app.log"],"volumeMounts":[{"name":"logs","mountPath":"/var/log/app"}]}]}}}}'
   ```

   `tail -F` follows the file by name and retries until it exists (the sidecar starts before the app creates it); `-n +1` prints the file from its first line.

3. Wait for the new Pod and read the sidecar output:

   ```bash
   kubectl -n logging-lab rollout status deployment/ledger-app
   kubectl -n logging-lab get pods -l app=ledger-app      # READY 2/2
   kubectl -n logging-lab logs deployment/ledger-app -c log-shipper --tail=5
   ```

4. Save the ERROR lines from the sidecar output (the Pod is new, so its log starts again at `seq=1`; wait until at least 15 s of log exist so there are 3 ERROR lines):

   ```bash
   mkdir -p /home/candidate/exam/4
   kubectl -n logging-lab logs deployment/ledger-app -c log-shipper | grep ERROR > /home/candidate/exam/4/errors.txt
   wc -l /home/candidate/exam/4/errors.txt
   ```

Common issue: adding `log-shipper` to `containers` (a classic sidecar) instead of `initContainers` with `restartPolicy: Always`, or an init container without `restartPolicy: Always` (the Pod then never starts, because `tail -F` never exits). Collecting the ERROR lines before the rollout gives lines of the old Pod, whose emptyDir is gone.

## Question 5: Restore cluster DNS on cka-c2

Domain: Troubleshooting; cluster: cka-c2.

1. Confirm the symptom and look at the DNS components:

   ```bash
   ssh cka-c2
   kubectl -n dns-lab logs deploy/dns-client --tail=5
   kubectl -n kube-system get deploy coredns
   kubectl -n kube-system get svc kube-dns -o wide
   kubectl -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns
   ```

   Two faults: Deployment `coredns` is scaled to 0, and Service `kube-dns` selects `k8s-app=core-dns`, a label that the CoreDNS Pods do not have (`kubectl -n kube-system get deploy coredns -o jsonpath='{.spec.template.metadata.labels}'` shows `k8s-app: kube-dns`), so the Service has no endpoints.

2. Fix the selector of the existing Service in place (do not delete it: its ClusterIP is the nameserver written in every Pod's `/etc/resolv.conf`):

   ```bash
   kubectl -n kube-system patch service kube-dns --type=merge -p '{"spec":{"selector":{"k8s-app":"kube-dns"}}}'
   # or: kubectl -n kube-system edit service kube-dns
   ```

3. Scale CoreDNS back to 2 replicas and wait:

   ```bash
   kubectl -n kube-system scale deployment coredns --replicas=2
   kubectl -n kube-system rollout status deployment coredns
   kubectl -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns
   ```

4. Test from a Pod:

   ```bash
   kubectl -n dns-lab exec deploy/dns-client -- nslookup kubernetes.default.svc.cluster.local
   kubectl -n dns-lab exec deploy/dns-client -- nslookup web.dns-lab.svc.cluster.local
   ```

Why it works: Pods send DNS queries to the ClusterIP of `kube-dns`; the Service forwards them only to ready Pods matching its selector. Both a running CoreDNS and a matching selector are needed.

Common issue: deleting and recreating `kube-dns` gives it a different identity (and possibly another ClusterIP), which breaks DNS for existing Pods; the task forbids it.

## Question 6: Prepare and join cka-c2-worker2 with kubeadm

Domain: Cluster Architecture, Installation & Configuration; cluster: cka-c2 (nodes: cka-c2-worker2, cka-c2-control-plane).

1. Prepare the node. Persist the kernel parameters in `/etc/sysctl.d/k8s.conf` and load them now:

   ```bash
   ssh cka-c2-worker2
   cat > /etc/sysctl.d/k8s.conf <<'CONF'
   net.ipv4.ip_forward = 1
   net.bridge.bridge-nf-call-iptables = 1
   CONF
   sysctl --system
   sysctl net.ipv4.ip_forward net.bridge.bridge-nf-call-iptables
   exit
   ```

   On a real machine the other kubeadm prerequisites are: swap disabled (`swapoff -a` and remove it from `/etc/fstab`), the kernel modules `overlay` and `br_netfilter` loaded and persisted (`/etc/modules-load.d/k8s.conf`, `modprobe overlay br_netfilter`), and a running container runtime. On this KIND node they are already handled by the host (swap only gives a warning) and are not graded.

2. On the control plane, create a bootstrap token with a 2h TTL and print the join command:

   ```bash
   ssh cka-c2-control-plane
   kubeadm token create --ttl 2h --print-join-command
   kubeadm token list
   exit
   ```

3. Run the printed command on the worker (example values):

   ```bash
   ssh cka-c2-worker2
   kubeadm join cka-c2-control-plane:6443 --token abcdef.0123456789abcdef --discovery-token-ca-cert-hash sha256:<hash>
   exit
   ```

   Preflight prints `[WARNING Swap]` only; no `--ignore-preflight-errors` is needed.

4. Check from the jumphost:

   ```bash
   kubectl --context cka-c2 get node cka-c2-worker2 -o wide
   ```

Why it works: `kubeadm join` uses the bootstrap token to authenticate to the API server and the CA hash to verify the cluster, then kubelet gets its own client certificate through TLS bootstrapping and registers the node. `net.ipv4.ip_forward` lets the node route Pod traffic and `bridge-nf-call-iptables` makes bridged traffic go through the iptables rules of kube-proxy.

Common issue: `sysctl -w` alone is lost on reboot, and a value written only to the file is not active until `sysctl --system` (or `sysctl -p /etc/sysctl.d/k8s.conf`) runs; the task needs both.

## Question 7: Onboard user anna with a client certificate

Domain: Cluster Architecture; cluster: cka-c1 (no node access needed).

1. Check the key and CSR, then submit the CSR to the API. `spec.request` is the base64 of the PEM file on one line:

   ```bash
   ssh cka-c1
   cd /home/candidate/exam/7
   openssl req -in anna.csr -noout -subject
   cat <<EOF2 | kubectl apply -f -
   apiVersion: certificates.k8s.io/v1
   kind: CertificateSigningRequest
   metadata:
     name: anna
   spec:
     request: $(base64 -w0 anna.csr)
     signerName: kubernetes.io/kube-apiserver-client
     expirationSeconds: 86400
     usages:
     - client auth
   EOF2
   kubectl get csr anna          # Pending
   ```

2. Approve it and save the certificate that kube-controller-manager issues with the cluster CA:

   ```bash
   kubectl certificate approve anna
   kubectl get csr anna          # Approved,Issued
   kubectl get csr anna -o jsonpath='{.status.certificate}' | base64 -d > anna.crt
   openssl x509 -in anna.crt -noout -subject -dates
   ```

   Why: the API server maps the certificate subject to user `anna` (CN) in group `dev` (O). Issued CSRs are garbage-collected about one hour after approval, so save the certificate right away.

3. Create the Role and the RoleBinding:

   ```bash
   cat <<'EOF2' | kubectl apply -f -
   apiVersion: rbac.authorization.k8s.io/v1
   kind: Role
   metadata:
     name: pod-reader
     namespace: dev-team
   rules:
   - apiGroups: [""]
     resources: ["pods"]
     verbs: ["get", "list", "watch"]
   - apiGroups: [""]
     resources: ["pods/log"]
     verbs: ["get"]
   EOF2
   kubectl -n dev-team create rolebinding anna-pod-reader --role=pod-reader --user=anna
   kubectl auth can-i list pods -n dev-team --as anna       # yes
   kubectl auth can-i delete pods -n dev-team --as anna     # no
   ```

4. Build the kubeconfig with embedded data. The cluster CA comes from the current kubeconfig (or the `kube-root-ca.crt` ConfigMap):

   ```bash
   kubectl config view --raw --minify -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > ca.crt
   kubectl config --kubeconfig anna.kubeconfig set-cluster cka-c1 --server=https://k8s-api-server:6443 --certificate-authority=ca.crt --embed-certs=true
   kubectl config --kubeconfig anna.kubeconfig set-credentials anna --client-certificate=anna.crt --client-key=anna.key --embed-certs=true
   kubectl config --kubeconfig anna.kubeconfig set-context anna@cka-c1 --cluster=cka-c1 --user=anna --namespace=dev-team
   kubectl config --kubeconfig anna.kubeconfig use-context anna@cka-c1
   ```

5. Self-check with the new file only:

   ```bash
   kubectl --kubeconfig anna.kubeconfig auth whoami
   kubectl --kubeconfig anna.kubeconfig -n dev-team get pods
   kubectl --kubeconfig anna.kubeconfig -n dev-team get secrets     # Forbidden
   ```

Common issue: forgetting `--embed-certs=true` (the file then points to paths), leaving the current context unset, or binding the Role to group `dev` instead of user `anna`. Using signer `kubernetes.io/kubelet-serving` or usage `server auth` gives a certificate the API server does not accept for login.

## Question 8: Upgrade a Helm release and install the chart CRD

Domain: Cluster Architecture; cluster: cka-c1 (no node access needed).

1. Inspect the release and the new chart:

   ```bash
   ssh cka-c1
   cd /home/candidate/exam/8
   helm -n operators list
   helm -n operators get values widgets          # logLevel: debug (user-supplied)
   helm show values widget-operator-0.2.0.tgz
   tar -tzf widget-operator-0.2.0.tgz             # note widget-operator/crds/gadgets.ops.ckx.io.yaml
   ```

2. Upgrade in place, keeping the current values and adding the new one:

   ```bash
   helm -n operators upgrade widgets widget-operator-0.2.0.tgz --reuse-values --set watchNamespace=apps --wait
   # equivalent: helm -n operators upgrade widgets widget-operator-0.2.0.tgz --set logLevel=debug --set watchNamespace=apps --wait
   helm -n operators history widgets              # revision 2, widget-operator-0.2.0
   helm -n operators get values widgets           # logLevel: debug, watchNamespace: apps
   kubectl -n operators rollout status deployment/widgets-operator
   ```

   Why: without `--reuse-values` (or repeating `--set logLevel=debug`), `helm upgrade` renders only the chart defaults plus the new flags, so `logLevel` falls back to `info`.

3. Helm installs files in `crds/` only on `helm install`; `helm upgrade` never installs or upgrades them. Check and apply the CRD from the chart:

   ```bash
   kubectl get crd gadgets.ops.ckx.io             # NotFound
   helm show crds widget-operator-0.2.0.tgz | kubectl apply -f -
   kubectl wait --for=condition=Established crd/gadgets.ops.ckx.io
   kubectl get crd gadgets.ops.ckx.io --show-labels
   ```

4. Create the custom resource:

   ```bash
   cat <<'EOF2' | kubectl apply -f -
   apiVersion: ops.ckx.io/v1alpha1
   kind: Gadget
   metadata:
     name: g1
     namespace: apps
   spec:
     size: 2
   EOF2
   kubectl -n apps get gadgets
   ```

Common issue: uninstalling and installing 0.2.0 again would install the CRD, but it creates a new release at revision 1, which the task forbids. Running `helm upgrade` without the old values silently resets `logLevel`.

## Question 9: Drain cka-c1-worker2 without breaking the PodDisruptionBudget

Domain: Cluster Architecture; cluster: cka-c1 (node: cka-c1-worker2, no node shell needed).

1. Look at the node, the pods and the budget:

   ```bash
   ssh cka-c1
   kubectl get pods -A -o wide --field-selector spec.nodeName=cka-c1-worker2
   kubectl -n payments get deploy,pods -o wide
   kubectl -n payments get pdb payments-pdb       # MIN AVAILABLE 2, ALLOWED DISRUPTIONS 0
   ```

   With 2 replicas and `minAvailable: 2`, the eviction API refuses every eviction, so a plain drain retries forever ("Cannot evict pod as it would violate the pod's disruption budget").

2. Cordon the node first, so no new pod is placed on it, then add capacity: one more replica lets the budget allow one disruption at a time.

   ```bash
   kubectl cordon cka-c1-worker2
   kubectl -n payments scale deployment payments --replicas=3
   kubectl -n payments rollout status deployment/payments
   kubectl -n payments get pdb payments-pdb       # ALLOWED DISRUPTIONS 1
   ```

   The new pod goes to `cka-c1-worker` (worker2 is cordoned; the preferred affinity is only a preference).

3. Drain. kubectl evicts one payments pod, waits until its replacement is Ready elsewhere (the budget is back to 1 allowed disruption) and retries the next one:

   ```bash
   kubectl drain cka-c1-worker2 --ignore-daemonsets --delete-emptydir-data --timeout=300s
   ```

4. Verify and leave the node cordoned (do not run `kubectl uncordon`):

   ```bash
   kubectl get node cka-c1-worker2                # Ready,SchedulingDisabled
   kubectl get pods -A -o wide --field-selector spec.nodeName=cka-c1-worker2   # only DaemonSet pods
   kubectl -n payments get pods -o wide
   kubectl -n payments get pdb payments-pdb
   ```

Common issue: deleting or editing the PDB, or `kubectl drain --disable-eviction` (deletes pods and ignores the budget), breaks the "always 2 available" rule. Scaling up before cordoning works too, but the extra pod may land on worker2 because of the preferred affinity, which makes the drain slower.

## Question 10: Upload control plane certificates for a new control-plane node

Domain: Cluster Architecture, Installation & Configuration; cluster: cka-c2 (node: cka-c2-control-plane).

1. On the control plane, upload the certificates. kubeadm generates a new certificate key and prints it on the last line:

   ```bash
   ssh cka-c2-control-plane
   kubeadm init phase upload-certs --upload-certs
   ```

   The certificates are stored, encrypted with that key, in Secret `kube-system/kubeadm-certs` (deleted automatically after 2 hours).

2. Print a join command with a valid token and the CA hash:

   ```bash
   kubeadm token create --print-join-command
   exit
   ```

   The CA hash can also be computed by hand on the node:
   `openssl x509 -pubkey -in /etc/kubernetes/pki/ca.crt | openssl rsa -pubin -outform der 2>/dev/null | openssl dgst -sha256 -hex | sed 's/^.* //'`.

3. On the jumphost, write the full control-plane join command (one line; example values):

   ```bash
   mkdir -p /home/candidate/exam/10
   echo 'kubeadm join cka-c2-control-plane:6443 --token abcdef.0123456789abcdef --discovery-token-ca-cert-hash sha256:<hash> --control-plane --certificate-key <key-from-step-1>' > /home/candidate/exam/10/cp-join.sh
   kubectl --context cka-c2 -n kube-system get secret kubeadm-certs
   ```

Why it works: a new control-plane node needs the cluster CA, service-account and front-proxy keys. With `--control-plane --certificate-key`, `kubeadm join` downloads `kubeadm-certs` and decrypts it with the key, so the certificates do not have to be copied by hand.

Common issue: `kubeadm certs certificate-key` only generates a key. Without `upload-certs` using that key, the Secret does not exist or is encrypted with another key, and the join fails with `cipher: message authentication failed`.

## Question 11: Canary routing with an HTTPRoute

Domain: Services & Networking; cluster: cka-c1 (namespace: canary-lab).

1. Connect to the cluster and look at what already exists:

   ```bash
   ssh cka-c1
   kubectl -n canary-lab get gateway shop-gw
   kubectl -n canary-lab get svc shop-v1 shop-v2
   ```

   The Gateway shows `PROGRAMMED True` and an address from MetalLB.

2. Save this manifest as `/home/candidate/exam/11/shop-route.yaml`. The first rule matches the header and has a single backend. The second rule has no match, so it catches every other request for the hostname and splits it by weight.

   ```yaml
   apiVersion: gateway.networking.k8s.io/v1
   kind: HTTPRoute
   metadata:
     name: shop-route
     namespace: canary-lab
   spec:
     parentRefs:
     - name: shop-gw
       sectionName: http
     hostnames:
     - shop.ckx.local
     rules:
     - matches:
       - headers:
         - type: Exact
           name: x-canary
           value: "true"
       backendRefs:
       - name: shop-v2
         port: 80
     - backendRefs:
       - name: shop-v1
         port: 80
         weight: 80
       - name: shop-v2
         port: 80
         weight: 20
   ```

3. Apply it and check its status:

   ```bash
   kubectl --context cka-c1 apply -f /home/candidate/exam/11/shop-route.yaml
   kubectl --context cka-c1 -n canary-lab get httproute shop-route -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'
   ```

   `Accepted=True` and `ResolvedRefs=True` are expected.

4. Test from a pod. The jumphost cannot reach MetalLB addresses:

   ```bash
   GW=$(kubectl --context cka-c1 -n canary-lab get gateway shop-gw -o jsonpath='{.status.addresses[0].value}')
   kubectl --context cka-c1 -n canary-lab run t --rm -i --restart=Never --image=busybox:1.36 \
     --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' -- \
     sh -c "for i in 1 2 3 4 5 6 7 8 9 10; do wget -qO- --header 'Host: shop.ckx.local' http://$GW/; done; wget -qO- --header 'Host: shop.ckx.local' --header 'x-canary: true' http://$GW/"
   ```

   The first ten requests return mostly `v1` with an occasional `v2`. The last request always returns `v2`. A request with `Host: other.ckx.local` gets 404 because `hostnames` limits the route to shop.ckx.local.

Why it works: Gateway API gives a rule with more matches (here, a header match) precedence over a rule with no matches, whatever their order. `weight` values are relative, so 80/20 sends about 80% of the other requests to shop-v1.

Common issue: the header value must be quoted (`"true"`), because an unquoted `true` is a YAML boolean and the API rejects it. If you leave out `hostnames`, every host is routed and the 404 check fails. Putting both weighted backends into the header rule breaks the 100% canary routing.

## Question 12: Service without a selector and a LoadBalancer Service

Domain: Services & Networking; cluster: cka-c1 (namespaces: lb-lab, legacy-host).

1. Connect and read the backend IP:

   ```bash
   ssh cka-c1
   cat /home/candidate/exam/12/backend-ip.txt
   kubectl -n legacy-host get pod legacy-backend -o wide
   ```

2. Save the following manifest as `/home/candidate/exam/12/legacy-api.yaml`. Replace `10.244.0.10` with the IP from `backend-ip.txt`. Do not use `kubectl create service clusterip` here, because it always adds the selector `app=legacy-api`.

   ```yaml
   apiVersion: v1
   kind: Service
   metadata:
     name: legacy-api
     namespace: lb-lab
   spec:
     ports:
     - name: http
       protocol: TCP
       port: 80
       targetPort: 8080
   ---
   apiVersion: discovery.k8s.io/v1
   kind: EndpointSlice
   metadata:
     name: legacy-api-1
     namespace: lb-lab
     labels:
       kubernetes.io/service-name: legacy-api
   addressType: IPv4
   ports:
   - name: http
     protocol: TCP
     port: 8080
   endpoints:
   - addresses:
     - 10.244.0.10
   ```

   One way to fill in the IP: `sed -i "s/10.244.0.10/$(cat /home/candidate/exam/12/backend-ip.txt)/" /home/candidate/exam/12/legacy-api.yaml`.

3. Apply it and test from a pod:

   ```bash
   kubectl --context cka-c1 apply -f /home/candidate/exam/12/legacy-api.yaml
   kubectl --context cka-c1 -n lb-lab get endpointslice -l kubernetes.io/service-name=legacy-api
   kubectl --context cka-c1 -n lb-lab run t --rm -i --restart=Never --image=busybox:1.36 \
     --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' -- \
     wget -qO- -T 5 http://legacy-api.lb-lab.svc.cluster.local/
   ```

   The output is `legacy`.

4. Expose storefront as a LoadBalancer and save the IP that MetalLB assigns:

   ```bash
   kubectl --context cka-c1 -n lb-lab expose deployment storefront --name=storefront-lb --type=LoadBalancer --port=80 --target-port=80
   kubectl --context cka-c1 -n lb-lab get svc storefront-lb -w     # wait for EXTERNAL-IP, then Ctrl-C
   kubectl --context cka-c1 -n lb-lab get svc storefront-lb -o jsonpath='{.status.loadBalancer.ingress[0].ip}' > /home/candidate/exam/12/lb-ip.txt
   cat /home/candidate/exam/12/lb-ip.txt
   ```

   To test it, run `wget -qO- -T 5 http://<EXTERNAL-IP>/` from a pod as in step 3. The jumphost cannot reach MetalLB addresses.

Why it works: a Service without a selector gets no EndpointSlice from the controller. kube-proxy uses any EndpointSlice labelled `kubernetes.io/service-name=<service>`, and it pairs Service ports with EndpointSlice ports by **port name**. Port 80 (`http`) is therefore forwarded to 8080 on the endpoint. For a LoadBalancer Service, MetalLB (pool `ckx-pool`) fills `status.loadBalancer.ingress`.

Common issue: if the Service port and the EndpointSlice port have different names (or only one of them has a name), the Service has no usable endpoint and the request times out. A missing `kubernetes.io/service-name` label has the same effect. Re-running the question setup recreates legacy-backend with a new IP.

## Question 13: Restrict egress of the api pods with a NetworkPolicy

Domain: Services & Networking; cluster: cka-c1 (namespaces: secure-app, db, web-ext).

1. Connect and check the labels you will select on:

   ```bash
   ssh cka-c1
   kubectl -n secure-app get pods --show-labels
   kubectl -n db get pods --show-labels
   kubectl get ns db kube-system --show-labels          # kubernetes.io/metadata.name=<name> is set automatically
   kubectl -n kube-system get pods -l k8s-app=kube-dns
   ```

2. Save this manifest as `/home/candidate/exam/13/api-egress.yaml`. In each `to` entry, `namespaceSelector` and `podSelector` are in the same list item, so both must match (AND).

   ```yaml
   apiVersion: networking.k8s.io/v1
   kind: NetworkPolicy
   metadata:
     name: api-egress
     namespace: secure-app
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

3. Apply it and test from a pod that has the label `app=api`:

   ```bash
   kubectl --context cka-c1 apply -f /home/candidate/exam/13/api-egress.yaml
   kubectl --context cka-c1 -n secure-app run t --rm -i --restart=Never --image=busybox:1.36 --labels=app=api \
     --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' -- \
     sh -c 'nslookup postgres.db.svc.cluster.local; wget -qO- -T 3 http://postgres.db:5432/; wget -qO- -T 3 http://postgres.db:8080/ || echo blocked-8080; wget -qO- -T 3 http://web.web-ext/ || echo blocked-web'
   ```

   Expected output: the name resolves, port 5432 answers `pg`, and both other requests print `blocked-...`. A pod in web-ext can still open `http://api.secure-app/`.

Why it works: `policyTypes: [Egress]` isolates the selected pods for egress only, so ingress stays open. Traffic to a Service ClusterIP is checked after DNAT against the destination pod and port, so the rules use the pod labels and pod ports (5432, 53).

Common issue: forgetting the DNS rule breaks every request by name. Adding `Ingress` to `policyTypes` without ingress rules blocks web-ext. Putting `namespaceSelector` and `podSelector` in separate list items (`- namespaceSelector` / `- podSelector`) turns the AND into an OR and allows the whole db namespace.

## Question 14: Roll back to a named revision and add configuration

Domain: Workloads & Scheduling; cluster: cka-c1 (Deployment `profile` in namespace `config-lab`).

1. Open the cluster shell and look at the history. Every revision has a change-cause; `v2 stable` is revision 2 (revision 3 `v3 debug` adds `DEBUG=true`, revision 4 `v4 hotfix` uses an image that does not exist):

       ssh cka-c1
       kubectl -n config-lab rollout history deployment profile
       kubectl -n config-lab rollout history deployment profile --revision=2

2. Roll back to that revision (not just "the previous one", which would be `v3 debug` with `DEBUG=true`) and wait:

       kubectl -n config-lab rollout undo deployment profile --to-revision=2
       kubectl -n config-lab rollout status deployment profile

   The old revision 2 is re-activated as a new revision (5) and keeps its change-cause `v2 stable`.

3. Create the ConfigMap (key `app.properties`) and the Secret. Use single quotes around the password, otherwise an interactive bash treats `!` as history expansion:

       kubectl -n config-lab create configmap profile-config --from-file=app.properties=/home/candidate/exam/14/app.properties
       kubectl -n config-lab create secret generic profile-db --from-literal=DB_PASSWORD='S3cr3t!'

4. Change the Pod template and the change-cause in one update, so the new revision gets `v5 config`:

       cat > /tmp/q14-patch.yaml <<'EOF'
       metadata:
         annotations:
           kubernetes.io/change-cause: "v5 config"
       spec:
         template:
           spec:
             volumes:
               - name: profile-config
                 configMap:
                   name: profile-config
             containers:
               - name: nginx
                 env:
                   - name: DB_PASSWORD
                     valueFrom:
                       secretKeyRef:
                         name: profile-db
                         key: DB_PASSWORD
                 volumeMounts:
                   - name: profile-config
                     mountPath: /etc/profile-config
                     readOnly: true
       EOF
       kubectl -n config-lab patch deployment profile --type=strategic --patch-file=/tmp/q14-patch.yaml
       kubectl -n config-lab rollout status deployment profile

   (`kubectl edit deployment profile` with the same changes works too. If you change the template first, run `kubectl -n config-lab annotate deployment profile kubernetes.io/change-cause="v5 config" --overwrite` right after: the deployment controller copies the annotation to the current ReplicaSet.)

5. Verify:

       kubectl -n config-lab rollout history deployment profile
       kubectl -n config-lab exec deploy/profile -- cat /etc/profile-config/app.properties
       kubectl -n config-lab exec deploy/profile -- printenv DB_PASSWORD

   The newest revision shows `v5 config`, the file matches and the variable is `S3cr3t!`. Grading uses the final state: image `nginx:1.27`, no `DEBUG`, rollout complete, file and variable visible in a Ready Pod, and `v5 config` on the newest revision.

Common issue: `rollout undo` without `--to-revision` returns to `v3 debug` (still has `DEBUG=true`); annotating `v5 config` without making the template change only relabels the rollback revision (s3 also requires the newest revision to mount the ConfigMap); double quotes around `S3cr3t!` fail in an interactive shell.

## Question 15: Fix a slow-starting Deployment with probes, priority and resources

Domain: Workloads & Scheduling; cluster: cka-c1 (Deployment `ledger` in namespace `ha-app`).

1. Look at why the Pods restart:

       ssh cka-c1
       kubectl -n ha-app get pods -l app=ledger
       kubectl -n ha-app describe pod -l app=ledger | grep -A3 -i liveness

   The app sleeps 30 s before it starts `httpd` on 8080. The livenessProbe starts after 5 s and allows 2 failures 10 s apart, so the kubelet kills the container after about 15 s: CrashLoopBackOff. A startupProbe holds back the liveness and readiness probes until it succeeds once (here up to 12 x 5 s = 60 s).

2. Create the PriorityClass (`globalDefault: false`; `PreemptLowerPriority` is the default policy, set it explicitly):

       cat <<'EOF' | kubectl apply -f -
       apiVersion: scheduling.k8s.io/v1
       kind: PriorityClass
       metadata:
         name: ledger-critical
       value: 100000
       preemptionPolicy: PreemptLowerPriority
       globalDefault: false
       EOF

3. Patch the Deployment (or `kubectl -n ha-app edit deployment ledger`): add the startupProbe and readinessProbe, keep the livenessProbe, set `priorityClassName` and the resources. Create the PriorityClass first: Pods that name a missing PriorityClass are rejected at admission.

       cat > /tmp/q15-patch.yaml <<'EOF'
       spec:
         template:
           spec:
             priorityClassName: ledger-critical
             containers:
               - name: ledger
                 startupProbe:
                   httpGet:
                     path: /healthz
                     port: 8080
                   periodSeconds: 5
                   failureThreshold: 12
                 readinessProbe:
                   httpGet:
                     path: /healthz
                     port: 8080
                 resources:
                   requests:
                     cpu: 50m
                     memory: 32Mi
                   limits:
                     memory: 64Mi
       EOF
       kubectl -n ha-app patch deployment ledger --type=strategic --patch-file=/tmp/q15-patch.yaml
       kubectl -n ha-app rollout status deployment ledger

4. Verify (each new Pod needs about 35 s to become Ready, so the rollout takes a little over a minute):

       kubectl -n ha-app get pods -l app=ledger -o custom-columns=NAME:.metadata.name,READY:.status.containerStatuses[0].ready,RESTARTS:.status.containerStatuses[0].restartCount,PRIORITY:.spec.priority

   Both Pods are Ready with 0 restarts and priority 100000. The grader checks the probe values, the PriorityClass and Pod priority, the resources, and that the restart count and container ID of both Pods stay the same for 40 s.

Common issue: raising `initialDelaySeconds` of the livenessProbe instead of adding a startupProbe changes the probe that must stay unchanged; adding `priorityClassName` before the PriorityClass exists leaves the new ReplicaSet with no Pods (`FailedCreate`).

## Question 16: Re-use a Released PersistentVolume

Domain: Storage; cluster: cka-c1 (PV `archive-pv` is a local volume on node `cka-c1-worker`).

1. Inspect the PV:

       ssh cka-c1
       kubectl get pv archive-pv
       kubectl get pv archive-pv -o jsonpath='{.spec.claimRef}{"\n"}'

   It is `Released`: with `Retain` the data stays, but `spec.claimRef` still points to the deleted claim (`storage-lab/archive-old` and its uid), so no new claim can bind. A PVC that names it stays `Pending`.

2. Remove the stale claim reference (this keeps the PV object, its uid and its data); the PV becomes `Available`:

       kubectl patch pv archive-pv --type=json -p '[{"op":"remove","path":"/spec/claimRef"}]'
       kubectl get pv archive-pv

3. Create the claim and the Pod. `volumeName` pins the claim to this PV; class, access mode and size must match the PV:

       cat <<'EOF' | kubectl apply -f -
       apiVersion: v1
       kind: PersistentVolumeClaim
       metadata:
         name: archive-claim
         namespace: storage-lab
       spec:
         storageClassName: manual
         volumeName: archive-pv
         accessModes:
           - ReadWriteOnce
         resources:
           requests:
             storage: 1Gi
       ---
       apiVersion: v1
       kind: Pod
       metadata:
         name: archive-reader
         namespace: storage-lab
       spec:
         containers:
           - name: reader
             image: busybox:1.36
             command: ["sleep", "86400"]
             volumeMounts:
               - name: archive
                 mountPath: /archive
         volumes:
           - name: archive
             persistentVolumeClaim:
               claimName: archive-claim
       EOF

   The PV has a required node affinity to `cka-c1-worker`, so the scheduler places the Pod there without a nodeSelector.

4. Verify:

       kubectl -n storage-lab get pvc archive-claim
       kubectl -n storage-lab wait --for=condition=Ready pod/archive-reader --timeout=120s
       kubectl -n storage-lab exec archive-reader -- cat /archive/report.txt

   The claim is `Bound` to `archive-pv`, and the report from the old claim is visible. The grader compares the PV uid with the uid recorded at setup and reads the marker line of `report.txt` inside the Pod.

Common issue: deleting and recreating the PV (new uid) fails the check even if the data is still on the node; changing the reclaim policy also fails it; a claim with another class (or none: the default class would be filled in) or a size above 1Gi never binds to this PV.

## Question 17: Change the default StorageClass

Domain: Storage; cluster: cka-c1 (nodes `cka-c1-worker`, `cka-c1-worker2`).

1. Check the current default (marked `(default)`):

       ssh cka-c1
       kubectl get storageclass

   `standard` is the default. Two default classes are allowed by the API, but the task wants exactly one, so remove the mark from `standard` first:

       kubectl annotate storageclass standard storageclass.kubernetes.io/is-default-class=false --overwrite

2. Create `local-fast` with the default annotation:

       cat <<'EOF' | kubectl apply -f -
       apiVersion: storage.k8s.io/v1
       kind: StorageClass
       metadata:
         name: local-fast
         annotations:
           storageclass.kubernetes.io/is-default-class: "true"
       provisioner: rancher.io/local-path
       volumeBindingMode: WaitForFirstConsumer
       reclaimPolicy: Delete
       allowVolumeExpansion: true
       EOF
       kubectl get storageclass

   Only `local-fast` shows `(default)`.

3. Only now create the claim without `storageClassName` (the DefaultStorageClass admission plugin fills in the default when the claim is created) and the Pod. The Pod is pinned to `cka-c1-worker` (`cka-c1-worker2` is reserved for another task):

       cat <<'EOF' | kubectl apply -f -
       apiVersion: v1
       kind: PersistentVolumeClaim
       metadata:
         name: scratch
         namespace: sc-lab
       spec:
         accessModes:
           - ReadWriteOnce
         resources:
           requests:
             storage: 64Mi
       ---
       apiVersion: v1
       kind: Pod
       metadata:
         name: scratch-user
         namespace: sc-lab
       spec:
         nodeSelector:
           kubernetes.io/hostname: cka-c1-worker
         containers:
           - name: app
             image: busybox:1.36
             command: ["sleep", "86400"]
             volumeMounts:
               - name: scratch
                 mountPath: /scratch
         volumes:
           - name: scratch
             persistentVolumeClaim:
               claimName: scratch
       EOF

4. Verify. With `WaitForFirstConsumer` the claim stays `Pending` until the Pod is scheduled, then the provisioner creates the volume on that node:

       kubectl -n sc-lab get pvc scratch -o jsonpath='{.spec.storageClassName}{"\n"}'
       kubectl -n sc-lab get pvc scratch
       kubectl -n sc-lab wait --for=condition=Ready pod/scratch-user --timeout=120s

   The claim shows `local-fast` and `Bound`, the Pod is Ready.

Common issue: creating the claim while `standard` is still the default gives it `storageClassName: standard`, which cannot be changed: delete the Pod and the claim and create them again; leaving `standard` marked as default as well fails the "only one default" check.
