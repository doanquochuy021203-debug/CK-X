# CKA Mock Exam 1 (multi-cluster) - Solutions

Each question lists its cluster and host. On KIND nodes you are already root, so `sudo` is not needed there.

## Question 1: Restore kubelet on cka-c2-worker

Domain: Troubleshooting; cluster: cka-c2 (node: cka-c2-worker).

1. Connect to the cluster and then the worker node:

   ```bash
   ssh cka-c2
   ssh cka-c2-worker
   ```

2. The KIND node shell is already root, so no `sudo` is needed. Enable and start kubelet:

   ```bash
   systemctl enable --now kubelet
   ```

3. Return to the jumphost shell and check the node and service:

   ```bash
   exit
   kubectl --context cka-c2 get node cka-c2-worker
   ckx-node cka-c2-worker systemctl is-enabled kubelet
   ckx-node cka-c2-worker systemctl is-active kubelet
   ```

Common issue: starting kubelet without enabling it leaves the node vulnerable to the same failure after reboot.

## Question 2: Repair kube-scheduler on cka-c2

Domain: Troubleshooting; cluster: cka-c2 (node: cka-c2-control-plane).

1. Diagnose on the control plane node. The static Pod's containers keep exiting, so look at all containers (`-a`), read the logs of the last failed one, and check the kubelet journal:

   ```bash
   ssh cka-c2-control-plane
   crictl ps -a --name kube-scheduler
   crictl logs <scheduler-container-id>          # the newest Exited container
   journalctl -u kubelet --no-pager | grep -i scheduler | tail -n 20
   grep -n -- '--' /etc/kubernetes/manifests/kube-scheduler.yaml
   ```

   The log reports that `/etc/kubernetes/ckx-missing-scheduler.conf` does not exist. The manifest passes `--kubeconfig=/etc/kubernetes/ckx-missing-scheduler.conf`, while the real file is `/etc/kubernetes/scheduler.conf` (`ls /etc/kubernetes/*.conf`).

2. The KIND node shell is already root. Correct the path in the manifest in place, so the flag reads `--kubeconfig=/etc/kubernetes/scheduler.conf`:

   ```bash
   vi /etc/kubernetes/manifests/kube-scheduler.yaml
   # or: sed -i 's#/etc/kubernetes/ckx-missing-scheduler.conf#/etc/kubernetes/scheduler.conf#' /etc/kubernetes/manifests/kube-scheduler.yaml
   ```

   Kubelet will recreate the static Pod from the corrected file.

3. From the jumphost, wait for the scheduler and confirm both the existing and a new Pod get node assignments:

   ```bash
   exit
   kubectl --context cka-c2 -n kube-system get pods -l component=kube-scheduler -o wide
   kubectl --context cka-c2 -n scheduling-repair get pod unscheduled -o wide
   ```

Common issue: a Pod can have a node assignment while its phase is Pending if the chosen node is NotReady. For this task, the required scheduling evidence is a non-empty `spec.nodeName`.

## Question 3: Repair kube-controller-manager on cka-c2

Domain: Troubleshooting; cluster: cka-c2 (node: cka-c2-control-plane).

1. Diagnose on the control plane node: list all controller-manager containers, read the logs of the newest one, check the kubelet journal, and read the manifest flags:

   ```bash
   ssh cka-c2-control-plane
   crictl ps -a --name kube-controller-manager
   crictl logs <controller-manager-container-id>  # the newest Exited container
   journalctl -u kubelet --no-pager | grep -i controller-manager | tail -n 20
   grep -n -- '--' /etc/kubernetes/manifests/kube-controller-manager.yaml
   ```

   The log reports that `/etc/kubernetes/pki/ckx-missing-ca.crt` cannot be read. The manifest passes `--root-ca-file=/etc/kubernetes/pki/ckx-missing-ca.crt`, while the cluster CA is `/etc/kubernetes/pki/ca.crt` (`ls /etc/kubernetes/pki/`).

2. The KIND node shell is already root. Correct the flag in place so it reads `--root-ca-file=/etc/kubernetes/pki/ca.crt`:

   ```bash
   vi /etc/kubernetes/manifests/kube-controller-manager.yaml
   # or: sed -i 's#/etc/kubernetes/pki/ckx-missing-ca.crt#/etc/kubernetes/pki/ca.crt#' /etc/kubernetes/manifests/kube-controller-manager.yaml
   ```

3. Check the controller-manager and the Deployment's created replicas:

   ```bash
   exit
   kubectl --context cka-c2 -n kube-system get pods -l component=kube-controller-manager
   kubectl --context cka-c2 -n controller-repair get deployment web-ctl
   kubectl --context cka-c2 -n controller-repair get replicasets -l app=web-ctl
   ```

Common issue: the scheduler is a separate control-plane component. The Deployment and ReplicaSet should show three created replicas even if some application Pods cannot run on the NotReady worker.

## Question 4: Find the highest-CPU pod and highest-memory worker node (Troubleshooting, cka-c1)

Host: `cka-c1`

1. Open the cluster shell and confirm that metrics are available:
   ```bash
   ssh cka-c1
   kubectl -n monitoring-lab top pod -l tier=backend
   ```
   Why: `kubectl top` reads metrics-server data. Right after a Deployment is created, metrics can take up to about a minute to appear. If you see "metrics not available", wait and retry.

2. Sort the matching pods by CPU and take the first row:
   ```bash
   kubectl -n monitoring-lab top pod -l tier=backend --sort-by=cpu
   ```
   The first line is the pod that uses the most CPU. The busy-loop pod belongs to the `cpu-burner` Deployment and shows about 1000m. The `backend-idle` pods show only a few millicores.

3. Write the pod name (the full name with the ReplicaSet hash, not the Deployment name) to the answer file:
   ```bash
   mkdir -p /home/candidate/exam/4
   echo cpu-burner-<hash>-<id> > /home/candidate/exam/4/pod.txt
   ```
   Replace the placeholder with the exact name from step 2. Run `kubectl -n monitoring-lab get pods -l tier=backend` to copy it.

4. Sort the worker nodes by memory and take the first row. The label selector excludes the control-plane node, because the task asks for a worker node:
   ```bash
   kubectl top node -l '!node-role.kubernetes.io/control-plane' --sort-by=memory
   ```
   `--sort-by=memory` sorts by the absolute `MEMORY(bytes)` column, so the first line is the worker node that uses the most memory. The `cache-filler` Pod on `cka-c1-worker` keeps 512Mi in a memory-backed `emptyDir` (tmpfs), which counts toward the node's memory usage.

5. Write the worker node name to the answer file:
   ```bash
   echo cka-c1-worker > /home/candidate/exam/4/node.txt
   ```
   Replace `cka-c1-worker` with the name from step 4 if it differs.

6. Self-check:
   ```bash
   cat /home/candidate/exam/4/pod.txt /home/candidate/exam/4/node.txt
   kubectl -n monitoring-lab get pod "$(tr -d '[:space:]' < /home/candidate/exam/4/pod.txt)"
   ```

Common mistakes:
- Writing the Deployment name (`cpu-burner`) instead of the pod name.
- Forgetting `-n monitoring-lab`, which makes `kubectl top` look at the wrong namespace.
- Using the `CPU(cores)` column to choose the node. The task asks for memory.
- Choosing the control-plane node. The task asks for a worker node, so exclude it with the label selector in step 4.

## Question 5: Fix the crashing `orders` Deployment (Troubleshooting, cka-c1)

Host: `cka-c1`

1. Look at the pods and their states:
   ```bash
   ssh cka-c1
   kubectl -n orders-lab get pods -l app=orders
   kubectl -n orders-lab describe pod <pod-name>
   ```
   The `app` container is in `CrashLoopBackOff` with a non-zero exit code. The `sidecar` container keeps running.

2. Read the logs of the previous instance of the failing container:
   ```bash
   kubectl -n orders-lab logs <pod-name> -c app --previous
   ```
   The output shows: `ERROR: required /etc/orders/app.conf is missing or empty`. The application checks for the file `/etc/orders/app.conf` and exits when that file is missing.

3. Find out which file the Deployment actually mounts:
   ```bash
   kubectl -n orders-lab get deployment orders -o yaml
   kubectl -n orders-lab get configmap orders-config -o yaml
   ```
   In the `config` volume, the ConfigMap item `application.conf` is mapped to the path `settings.conf`. The `app` container mounts that volume at `/etc/orders`, so the file it sees is `/etc/orders/settings.conf`, not `/etc/orders/app.conf`. This is the configuration error.

4. Fix the path in the Deployment. Keep the image and both containers unchanged:
   ```bash
   kubectl -n orders-lab patch deployment orders --type=json \
     -p '[{"op":"replace","path":"/spec/template/spec/volumes/0/configMap/items/0/path","value":"app.conf"}]'
   ```
   Or run `kubectl -n orders-lab edit deployment orders` and change `path: settings.conf` to `path: app.conf`. Both approaches change the same field.

   Why not change the ConfigMap key? The volume projects only the key listed in `items`. If you rename the key, you must also change `items`, so the Deployment still needs to change. Editing the Deployment is the single change needed.

5. Wait for the new pods to become Ready:
   ```bash
   kubectl -n orders-lab rollout status deployment/orders --timeout=120s
   kubectl -n orders-lab get pods -l app=orders
   ```
   If an old pod is still in `CrashLoopBackOff`, do not wait for its backoff timer. The kubelet waits up to five minutes between restarts of a crashing container. Delete the crashing pod, or restart the whole Deployment, so that a new pod starts at once from the fixed spec:
   ```bash
   kubectl -n orders-lab delete pod <crashing-pod-name>
   # or
   kubectl -n orders-lab rollout restart deployment orders
   ```
   Both commands are allowed by the task. Deleting a pod does not change the Deployment spec, so the ReplicaSet creates a replacement that uses the fixed configuration.

6. Verify the application log and the restart counts:
   ```bash
   kubectl -n orders-lab logs deployment/orders -c app
   kubectl -n orders-lab get pods -l app=orders
   ```
   The log shows `orders app started`. Both pods show `2/2` Ready, and the restart count does not increase.

Common mistakes:
- Deleting the `sidecar` container. The task forbids it.
- Changing the image to a different tag.
- Changing only the ConfigMap key, which leaves the mount unchanged.

## Question 6: Repair the `catalog` Service (Troubleshooting, cka-c1)

Host: `cka-c1`

1. Confirm that the Deployment is healthy and find the pod labels and port:
   ```bash
   ssh cka-c1
   kubectl -n catalog-lab get pods --show-labels
   kubectl -n catalog-lab get deployment catalog -o jsonpath='{.spec.template.spec.containers[0].ports[0].containerPort}{"\n"}'
   ```
   The pods carry `app=catalog`, and the nginx container listens on port `80`.

2. Compare the Service with the pods:
   ```bash
   kubectl -n catalog-lab get service catalog -o yaml
   kubectl -n catalog-lab get endpointslices -l kubernetes.io/service-name=catalog
   ```
   The Service has two errors:
   - `spec.selector` is `app: catalog-backend`, which matches no pods. That is why there are no endpoints.
   - `targetPort` is `8080`, but the container listens on `80`.

3. Fix the Service. Do not change the Deployment:
   ```bash
   kubectl -n catalog-lab patch service catalog -p '{"spec":{"selector":{"app":"catalog"},"ports":[{"name":"http","port":80,"targetPort":80}]}}'
   ```
   Or run `kubectl -n catalog-lab edit service catalog` and change the selector to `app: catalog` and `targetPort` to `80`.

4. Check that the Service has endpoints:
   ```bash
   kubectl -n catalog-lab get endpointslices -l kubernetes.io/service-name=catalog
   ```

5. Test from inside the cluster with a temporary pod:
   ```bash
   kubectl -n catalog-lab run curl-test --rm -i --restart=Never --image=busybox:1.36 -- \
     wget -S -O /dev/null http://catalog.catalog-lab.svc.cluster.local:80/
   ```
   The output includes `HTTP/1.1 200 OK`.

Common mistakes:
- Editing the Deployment to match the Service. The task forbids it.
- Changing `port` instead of `targetPort`. Clients keep using port 80, so only `targetPort` needs to change.
- Testing with `curl` from the jumphost. Test from inside the cluster, through the Service DNS name.

## Question 7: Restore etcd from a snapshot on cka-c2-control-plane

Domain: Cluster Architecture; cluster: cka-c2 (node: cka-c2-control-plane).

1. Connect directly to the node. KIND node shells are already root, so omit `sudo`:

   ```bash
   ssh cka-c2-control-plane
   mkdir -p /opt/backup
   ETCDCTL_API=3 etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key snapshot save /opt/backup/etcd-snapshot.db
   etcdutl snapshot status /opt/backup/etcd-snapshot.db
   ```

2. Return to the jumphost and create the post-snapshot marker, then delete the pre-snapshot marker to simulate the incident:

   ```bash
   exit
   kubectl --context cka-c2 -n etcd-restore create configmap after-snapshot --from-literal=marker=after
   kubectl --context cka-c2 -n etcd-restore delete configmap before-snapshot
   ```

3. Back on the control-plane node, read the member name, initial cluster and peer URL from the existing etcd manifest:

   ```bash
   ssh cka-c2-control-plane
   grep -E 'name=|initial-cluster|initial-advertise-peer-urls' /etc/kubernetes/manifests/etcd.yaml
   ```

   kubeadm advertises the node IP for peer traffic, not `127.0.0.1`. Restore into the new directory with those values (`<peer-url>` is the `https://<node-ip>:2380` value from the manifest):

   ```bash
   etcdutl snapshot restore /opt/backup/etcd-snapshot.db --name=cka-c2-control-plane --initial-cluster=cka-c2-control-plane=<peer-url> --initial-advertise-peer-urls=<peer-url> --initial-cluster-token=etcd-cluster --data-dir=/var/lib/etcd-restore
   ```

   If the manifest sets a different `--initial-cluster-token`, use that value instead of `etcd-cluster`.

4. Update the etcd static Pod manifest so that:
   - `--data-dir=/var/lib/etcd-restore`
   - the hostPath `path` of the etcd data volume is `/var/lib/etcd-restore`
   - the matching volumeMount `mountPath` is `/var/lib/etcd-restore`

   Keep the certificates and the other arguments unchanged. Kubelet restarts etcd from the restored data:

   ```bash
   vi /etc/kubernetes/manifests/etcd.yaml
   ```

5. After the API server returns, check that `before-snapshot` is present and `after-snapshot` is absent:

   ```bash
   exit
   kubectl --context cka-c2 -n etcd-restore get configmap before-snapshot
   kubectl --context cka-c2 -n etcd-restore get configmap after-snapshot
   ```

Common issues: restore must use the original etcd member name and peer URL; the hostPath, the volumeMount and the `--data-dir` flag must all point to the same directory. If the mountPath is left at `/var/lib/etcd`, etcd starts with an empty directory and the marker is missing. Allow time for etcd and the API server to restart before checking the marker state.

## Question 8: Bind a service account to namespaced and cluster roles

Domain: Cluster Architecture / RBAC. Cluster: cka-c1.

1. SSH to cka-c1 and check the current context with kubectl config current-context. The node shell is root, so do not use sudo. Keep every command scoped to cka-c1.
2. Create the service account and its namespaced permissions:

       kubectl --context cka-c1 -n rbac-lab create serviceaccount deploy-bot
       kubectl --context cka-c1 -n rbac-lab create role deploy-bot-role --verb=get,list,watch,create,update,patch --resource=deployments
       kubectl --context cka-c1 -n rbac-lab create rolebinding deploy-bot-binding --role=deploy-bot-role --serviceaccount=rbac-lab:deploy-bot
       kubectl --context cka-c1 -n rbac-lab create role deploy-bot-pods --verb=get,list --resource=pods
       kubectl --context cka-c1 -n rbac-lab create rolebinding deploy-bot-pods-binding --role=deploy-bot-pods --serviceaccount=rbac-lab:deploy-bot

3. Add the cluster-scoped node permissions:

       kubectl --context cka-c1 create clusterrole node-viewer --verb=get,list,watch --resource=nodes
       kubectl --context cka-c1 create clusterrolebinding deploy-bot-node-viewer --clusterrole=node-viewer --serviceaccount=rbac-lab:deploy-bot

4. Check a granted namespaced permission, a granted cluster permission, and a denied permission:

       kubectl --context cka-c1 auth can-i create deployments -n rbac-lab --as=system:serviceaccount:rbac-lab:deploy-bot
       kubectl --context cka-c1 auth can-i list nodes --as=system:serviceaccount:rbac-lab:deploy-bot
       kubectl --context cka-c1 auth can-i delete deployments -n rbac-lab --as=system:serviceaccount:rbac-lab:deploy-bot

   The first two should say yes and the last should say no. Common mistakes are omitting the namespace on a RoleBinding, using a RoleBinding for nodes, or granting delete through a wildcard verb.

## Question 9: Install an offline Helm chart and apply a Kustomize overlay

Domain: Cluster Architecture. Cluster: cka-c1.

1. SSH to cka-c1; the node shell is root, so omit sudo. Inspect the archive with tar -tzf /home/candidate/exam/9/webapp-0.1.0.tgz and inspect its defaults with helm show values /home/candidate/exam/9/webapp-0.1.0.tgz.
2. Install the chart with the requested overrides and wait for readiness:

       helm --kube-context cka-c1 -n helm-lab install web /home/candidate/exam/9/webapp-0.1.0.tgz --set replicaCount=3 --set image.tag=1.27
       kubectl --context cka-c1 -n helm-lab rollout status deployment/web
       helm --kube-context cka-c1 -n helm-lab get values web

3. Create kustomization.yaml in /home/candidate/exam/9/kustomize/overlays/prod with resource ../../base, namePrefix prod-, namespace kustomize-lab, a replicas entry for webapp with count 2, and env=prod labels. The labels block uses includeSelectors: false so the Deployment selector stays unchanged (selectors are immutable), and includeTemplates: true so the pods also get env=prod:

       cat > /home/candidate/exam/9/kustomize/overlays/prod/kustomization.yaml <<'EOF'
       resources:
         - ../../base
       namePrefix: prod-
       namespace: kustomize-lab
       labels:
         - pairs:
             env: prod
           includeSelectors: false
           includeTemplates: true
       replicas:
         - name: webapp
           count: 2
       EOF

   Then render and apply it:

       cd /home/candidate/exam/9/kustomize/overlays/prod
       kubectl --context cka-c1 kustomize .
       kubectl --context cka-c1 apply -k .
       kubectl --context cka-c1 -n kustomize-lab rollout status deployment/prod-webapp

   Confirm Deployment and Service prod-webapp exist in kustomize-lab. The Deployment should have two Ready replicas and env=prod on its resource and pod template. Common mistakes are putting the overlay file in base or including the prefix in the replicas target name.

## Question 10: Create a custom resource and enumerate operator CRDs

Domain: Cluster Architecture. Cluster: cka-c1.

1. SSH to cka-c1; the node shell is root, so omit sudo. Apply the provided CRD and wait for establishment:

       kubectl --context cka-c1 apply -f /home/candidate/exam/10/widget-crd.yaml
       kubectl --context cka-c1 wait --for=condition=Established crd/widgets.demo.ckx.io --timeout=60s

2. Create and inspect the custom resource:

       kubectl --context cka-c1 -n crd-lab apply -f - <<'EOF'
       apiVersion: demo.ckx.io/v1
       kind: Widget
       metadata:
         name: w1
       spec:
         size: 3
       EOF
       kubectl --context cka-c1 -n crd-lab get widget w1 -o yaml

3. List the labeled operator CRDs, sorted one name per line, into the requested file:

       kubectl --context cka-c1 get crd -l app.kubernetes.io/part-of=widget-operator -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' | sort > /home/candidate/exam/10/operator-crds.txt
       cat /home/candidate/exam/10/operator-crds.txt

   Common mistakes are creating the Widget before the CRD is Established, writing the kind instead of metadata.name, or listing unrelated CRDs.

## Question 11: Install Calico on cka-c3

Domain: Cluster Architecture; cluster: cka-c3 (node: cka-c3-control-plane).

1. Confirm the target cluster and inspect the Pod CIDR from its kubeadm configuration:

   ```bash
   kubectl --context cka-c3 -n kube-system get configmap kubeadm-config -o yaml
   ```

2. Edit the supplied manifest so that `CALICO_IPV4POOL_CIDR` is active with the value `10.246.0.0/16`, then apply it:

   ```bash
   vi /home/candidate/exam/11/calico.yaml
   kubectl --context cka-c3 apply -f /home/candidate/exam/11/calico.yaml
   ```

3. Wait for the node, Calico DaemonSet, and CoreDNS to become ready:

   ```bash
   kubectl --context cka-c3 get nodes
   kubectl --context cka-c3 -n kube-system rollout status daemonset/calico-node --timeout=180s
   kubectl --context cka-c3 -n kube-system get pods -l k8s-app=kube-dns
   kubectl --context cka-c3 get ippools.crd.projectcalico.org -o yaml
   ```

Common issue: editing only the commented example value does not configure the pool. Uncomment the `CALICO_IPV4POOL_CIDR` entry and set its value before applying the manifest.

## Question 12: Restrict database ingress with a NetworkPolicy

Domain: Networking; cluster: cka-c1; namespace: np-db.

1. Connect to the cluster shell and confirm the context: 
   `ssh cka-c1` then `kubectl config current-context`. The expected context is cka-c1.
2. Create an ingress-only policy selecting the database pods. Kubernetes NetworkPolicy ingress isolation blocks traffic unless a rule allows it. The namespace selector and pod selector in one peer are ANDed, which enforces both labels together.

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-db-ingress
  namespace: np-db
spec:
  podSelector:
    matchLabels:
      app: db
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          team: trusted
      podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
```

Save as `/home/candidate/exam/12/network-policy.yaml`, then apply and inspect it:

```sh
kubectl --context cka-c1 -n np-db apply -f /home/candidate/exam/12/network-policy.yaml
kubectl --context cka-c1 -n np-db describe networkpolicy allow-db-ingress
```

3. Check that the trusted frontend succeeds and the other three source combinations time out. The database Deployment remains unchanged.

Common mistakes: putting namespaceSelector and podSelector in separate list entries (OR instead of AND), using the namespace label on the pod selector, or omitting policyTypes: Ingress.

## Question 13: Route paths with Gateway API

Domain: Networking; cluster: cka-c1; namespace: gw-lab.

1. Connect using `ssh cka-c1`. The Gateway API CRDs and Envoy Gateway controller are preinstalled.
2. Save the following manifest as `/home/candidate/exam/13/gateway-route.yaml`. The URLRewrite filters remove the matching prefix so the backend nginx index page is served for either public path.

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: main-gw
  namespace: gw-lab
spec:
  gatewayClassName: envoy
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: Same
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: app-route
  namespace: gw-lab
spec:
  parentRefs:
  - name: main-gw
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /v1
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    backendRefs:
    - name: app-v1
      port: 80
  - matches:
    - path:
        type: PathPrefix
        value: /v2
    filters:
    - type: URLRewrite
      urlRewrite:
        path:
          type: ReplacePrefixMatch
          replacePrefixMatch: /
    backendRefs:
    - name: app-v2
      port: 80
```

Apply and wait for status:

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/13/gateway-route.yaml
kubectl --context cka-c1 -n gw-lab get gateway main-gw httproute app-route
kubectl --context cka-c1 -n gw-lab get gateway main-gw -o yaml
```

Confirm Programmed=True and Accepted=True. Then curl the Gateway address for /v1 and /v2; the bodies should be v1 and v2. If the Gateway has no address, inspect its Envoy service in envoy-gateway-system.

Common mistakes: using an API version other than gateway.networking.k8s.io/v1, forgetting parentRefs, using the wrong backend port, or omitting URLRewrite so nginx returns 404 for /v1 and /v2.

## Question 14: Publish shop and blog with Ingress

Domain: Networking; cluster: cka-c1; namespace: ing-lab.

1. Connect with `ssh cka-c1` and inspect the existing Services and IngressClass. The nginx ingress controller is already installed.
2. Patch shop to NodePort 30080:

```sh
kubectl --context cka-c1 -n ing-lab patch service shop --type merge -p '{"spec":{"type":"NodePort","ports":[{"port":80,"targetPort":80,"protocol":"TCP","nodePort":30080}]}}'
```

3. Save this Ingress as `/home/candidate/exam/14/store-ingress.yaml` and apply it:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: store
  namespace: ing-lab
spec:
  ingressClassName: nginx
  rules:
  - host: store.ckx.local
    http:
      paths:
      - path: /shop
        pathType: Prefix
        backend:
          service:
            name: shop
            port:
              number: 80
      - path: /blog
        pathType: Prefix
        backend:
          service:
            name: blog
            port:
              number: 80
```

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/14/store-ingress.yaml
kubectl --context cka-c1 -n ing-lab get ingress store
```

4. Verify NodePort 30080 and send requests with Host: store.ckx.local to /shop and /blog. The respective bodies should be shop and blog.

Common mistakes: using the legacy kubernetes.io/ingress.class annotation instead of ingressClassName, routing to the wrong Service, or omitting the fixed nodePort.

## Question 15: Forward `corp.example` through CoreDNS (Networking, cka-c1)

Host: `cka-c1`

1. Read the current Corefile and find the existing `corp.example` block:
   ```bash
   ssh cka-c1
   kubectl -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}'
   ```
   The Corefile already has a block for `corp.example:53` whose `forward` line points to the wrong upstream, `10.96.0.251`. The `.:53` block for the cluster domain must stay as it is.

2. Confirm the internal DNS Service address:
   ```bash
   kubectl -n dnslab get service corp-dns
   ```
   The ClusterIP is `10.96.0.250`.

3. Edit the existing `corp.example` block so that it forwards to `10.96.0.250`:
   ```bash
   kubectl -n kube-system edit configmap coredns
   ```
   Change `forward . 10.96.0.251` to `forward . 10.96.0.250` in the `corp.example:53` block. Keep `errors` and `cache 30`.

   Do not add a second `corp.example:53` block. CoreDNS refuses to start when two server blocks define the same zone, with the error `cannot serve dns://corp.example.:53 - it is already defined`. Edit the existing block instead.

4. Roll out the change:
   ```bash
   kubectl -n kube-system rollout restart deployment coredns
   kubectl -n kube-system rollout status deployment coredns --timeout=120s
   ```
   The CoreDNS pods must be Running and Ready. A crash-looping CoreDNS means the Corefile has a syntax or duplicate-zone error. Check the logs with `kubectl -n kube-system logs deployment/coredns`.

5. Verify from a pod:
   ```bash
   kubectl run dns-test --rm -i --restart=Never --image=busybox:1.36 -- nslookup app.corp.example
   kubectl run dns-test2 --rm -i --restart=Never --image=busybox:1.36 -- nslookup kubernetes.default.svc.cluster.local
   ```
   The first lookup returns `Address: 10.96.0.250`. The second still returns the cluster address for `kubernetes.default`.

6. Write the answer:
   ```bash
   mkdir -p /home/candidate/exam/15
   echo 10.96.0.250 > /home/candidate/exam/15/lookup.txt
   ```

Common mistakes:
- Adding a second `corp.example:53` block. CoreDNS then fails to start, and every cluster DNS lookup fails.
- Editing the `coredns` Deployment instead of the ConfigMap.
- Changing or removing the `.:53` block. The `kubernetes` plugin there provides service-name resolution.
- Forgetting the rollout. The `reload` plugin usually picks up the change within a minute, but the task asks for a rollout.

## Question 16: Roll back a bad release and configure an HPA

Domain: Workloads. Cluster: cka-c1.

1. SSH to cka-c1; the node shell is root, so omit sudo. Set the rolling update strategy:

       kubectl --context cka-c1 -n rollout-lab patch deployment api --type=strategic -p '{"spec":{"strategy":{"type":"RollingUpdate","rollingUpdate":{"maxSurge":1,"maxUnavailable":0}}}}'

2. Complete the valid release before recording the bad release:

       kubectl --context cka-c1 -n rollout-lab set image deployment/api nginx=nginx:1.27
       kubectl --context cka-c1 -n rollout-lab rollout status deployment/api
       kubectl --context cka-c1 -n rollout-lab set image deployment/api nginx=nginx:does-not-exist
       kubectl --context cka-c1 -n rollout-lab rollout history deployment/api

3. Undo the bad release and wait until the rollout completes. `rollout undo` re-activates the nginx:1.27 ReplicaSet as a new, highest revision, so the history keeps the bad revision below it:

       kubectl --context cka-c1 -n rollout-lab rollout undo deployment/api
       kubectl --context cka-c1 -n rollout-lab rollout status deployment/api
       kubectl --context cka-c1 -n rollout-lab get deployment api

4. Apply the autoscaler:

       cat <<'EOF' | kubectl --context cka-c1 -n rollout-lab apply -f -
       apiVersion: autoscaling/v2
       kind: HorizontalPodAutoscaler
       metadata:
         name: api
       spec:
         scaleTargetRef:
           apiVersion: apps/v1
           kind: Deployment
           name: api
         minReplicas: 2
         maxReplicas: 6
         metrics:
           - type: Resource
             resource:
               name: cpu
               target:
                 type: Utilization
                 averageUtilization: 60
         behavior:
           scaleDown:
             stabilizationWindowSeconds: 120
       EOF
       kubectl --context cka-c1 -n rollout-lab get hpa.v2.autoscaling api -o yaml

   Confirm the image, strategy, history, readiness, HPA limits, CPU target, behavior window, and ScalingActive=True. The idle nginx Pods use almost no CPU, so after the 120 s scale-down window the HPA reduces api from 4 to minReplicas=2 replicas; this is expected and is not graded as a failure. Common mistakes include rolling back before the valid revision is recorded, using the wrong container name in set image, or choosing an older HPA API version.

## Question 17: Schedule batch pods, inject configuration, and expand a PVC

Domain: Workloads and Scheduling (7 points) plus Storage (10 points); cluster: cka-c1; namespace: stateful-lab.

1. Connect with `ssh cka-c1`. Node labels and taints are already set. Confirm them from the cluster shell; do not change them. No node-level command is needed, because labels and taints are managed through kubectl:

```sh
kubectl --context cka-c1 get nodes -L disk
kubectl --context cka-c1 describe node cka-c1-worker2 | grep Taints
kubectl --context cka-c1 -n stateful-lab get configmap app-config
kubectl --context cka-c1 -n stateful-lab get secret app-secret
```

2. Save this Deployment as `/home/candidate/exam/17/batch-job.yaml` and apply it. A taint only repels pods, so the toleration lets the pods onto worker2, and the required node affinity forces them onto disk=hdd. Together they pin both replicas to the tainted node. APP_MODE comes from the ConfigMap key and the Secret is mounted read-only:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: batch-job
  namespace: stateful-lab
spec:
  replicas: 2
  selector:
    matchLabels:
      app: batch-job
  template:
    metadata:
      labels:
        app: batch-job
    spec:
      tolerations:
      - key: dedicated
        operator: Equal
        value: batch
        effect: NoSchedule
      affinity:
        nodeAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
            nodeSelectorTerms:
            - matchExpressions:
              - key: disk
                operator: In
                values: ["hdd"]
      containers:
      - name: batch
        image: nginx:1.27
        env:
        - name: APP_MODE
          valueFrom:
            configMapKeyRef:
              name: app-config
              key: APP_MODE
        volumeMounts:
        - name: app-secret
          mountPath: /etc/secret
          readOnly: true
      volumes:
      - name: app-secret
        secret:
          secretName: app-secret
```

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/17/batch-job.yaml
kubectl --context cka-c1 -n stateful-lab get pods -l app=batch-job -o wide
```

Both pods should show the worker2 node. Then `kubectl exec` into one pod and check `printenv APP_MODE` and `cat /etc/secret/token`.

3. Save this StorageClass as `/home/candidate/exam/17/retain-wait.yaml`. WaitForFirstConsumer delays binding until a pod uses the claim, and allowVolumeExpansion is what permits the later resize:

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: retain-wait
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain
allowVolumeExpansion: true
```

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/17/retain-wait.yaml
```

4. Save this PVC as `/home/candidate/exam/17/data-claim.yaml` and apply it. It stays Pending until step 5 because of WaitForFirstConsumer; this is expected:

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: data-claim
  namespace: stateful-lab
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: retain-wait
  resources:
    requests:
      storage: 1Gi
```

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/17/data-claim.yaml
```

5. Save this Pod as `/home/candidate/exam/17/data-pod.yaml` and apply it. The Pod is what triggers binding. The volume is named `data` and is mounted at `/data`:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: data-pod
  namespace: stateful-lab
spec:
  containers:
  - name: app
    image: nginx:1.27
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: data-claim
```

```sh
kubectl --context cka-c1 apply -f /home/candidate/exam/17/data-pod.yaml
kubectl --context cka-c1 -n stateful-lab get pvc data-claim
kubectl --context cka-c1 -n stateful-lab get pod data-pod
```

Wait until data-claim shows `Bound` and data-pod shows `Running`.

6. Expand the claim to 2Gi. The API object's requested size is what changes. Note that the local-path provisioner used by this lab does not resize the underlying directory, so `status.capacity` may not change; the requested size in the spec is what to set:

```sh
kubectl --context cka-c1 -n stateful-lab patch pvc data-claim -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'
kubectl --context cka-c1 -n stateful-lab get pvc data-claim -o jsonpath='{.spec.resources.requests.storage}{"\n"}'
```

Common mistakes: forgetting the toleration (pods stay Pending on worker2), using only the toleration without nodeAffinity (pods may land on worker), using `preferred` instead of `required` affinity, mounting the Secret without `readOnly: true`, using a different volume name than `data` for the Pod, or trying to shrink the PVC (Kubernetes does not allow it). Do not re-apply `data-claim.yaml` (1Gi) after step 6: the API rejects it as a shrink; change the size only with `kubectl patch` or `kubectl edit`.
