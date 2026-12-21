# KIND Multicluster Smoke Lab

## 1. Create the deployment on cka-c1

```sh
kubectl --context cka-c1 create namespace smoke-app --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n smoke-app create deployment web --image=nginx:1.27 --replicas=2
kubectl --context cka-c1 -n smoke-app rollout status deployment/web
```

## 2. Restore kubelet on cka-c2-worker

```sh
ssh cka-c2-worker
systemctl enable kubelet
systemctl start kubelet
systemctl is-enabled kubelet
systemctl is-active kubelet
```

Then check `kubectl --context cka-c2 get nodes` until `cka-c2-worker` is Ready.

## 3. Select cka-c2 and create the ConfigMap

```sh
kubectl config use-context cka-c2
kubectl create namespace context-check
kubectl -n context-check create configmap location --from-literal=cluster=cka-c2
kubectl --context cka-c2 -n context-check get configmap location
kubectl --context cka-c1 -n context-check get configmap location
```

The last command should report NotFound because the object was created only in cka-c2.
