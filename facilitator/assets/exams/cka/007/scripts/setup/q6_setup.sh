#!/usr/bin/env bash
set -u
ctx=cka-c2
cp=cka-c2-control-plane
k() { kubectl --context "$ctx" "$@"; }
# Workload that must survive the control plane upgrade (its Pods run on the worker: the control plane is tainted).
cat <<'YAML' | k apply -f - >/dev/null || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: default
  labels: {app: web}
spec:
  replicas: 2
  selector:
    matchLabels: {app: web}
  template:
    metadata:
      labels: {app: web}
    spec:
      terminationGracePeriodSeconds: 5
      containers:
      - name: web
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
        resources:
          requests: {cpu: 10m, memory: 16Mi}
YAML
k -n default scale deployment web --replicas=2 >/dev/null || exit 1
k -n default rollout status deployment/web --timeout=120s >/dev/null 2>&1 || echo "warning: deployment web not rolled out" >&2
# An upgrade cannot be undone: if the control plane is already v1.37.0, leave the cluster as it is.
version=$(k -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' 2>/dev/null | sed -n 's/^kubernetesVersion: *//p')
if [ "$version" != v1.36.4 ]; then
  echo "warning: cka-c2 control plane is at '${version:-unknown}', not v1.36.4; it cannot be downgraded, create a new exam to retry Q6" >&2
  exit 0
fi
# Not upgraded yet (re-run before solving): back up the v1.36.4 binaries once, restore any binary the candidate
# already replaced, and make the control plane schedulable again.
ckx-node "$cp" <<'NODE' || echo "warning: could not check the binaries on cka-c2-control-plane" >&2
set -u
b=/etc/kubernetes/.ckx-orig/bin
mkdir -p "$b"
ver() {
  case "$1" in
    kubeadm) /usr/bin/kubeadm version -o short ;;
    kubelet) /usr/bin/kubelet --version ;;
    kubectl) /usr/bin/kubectl version --client ;;
  esac 2>/dev/null
}
for f in kubeadm kubelet kubectl; do
  if [ ! -f "$b/$f" ] && ver "$f" | grep -q 'v1\.36\.4'; then
    cp -p "/usr/bin/$f" "$b/$f"
  fi
  if [ ! -x "/opt/k8s-v1.37.0/$f" ]; then
    echo "warning: /opt/k8s-v1.37.0/$f is missing" >&2
  fi
done
restart=0
for f in kubeadm kubelet kubectl; do
  if [ -f "$b/$f" ] && ! cmp -s "$b/$f" "/usr/bin/$f"; then
    install -m 0755 "$b/$f" "/usr/bin/$f"
    if [ "$f" = kubelet ]; then restart=1; fi
  fi
done
if [ "$restart" = 1 ]; then
  systemctl daemon-reload
  systemctl restart kubelet
fi
exit 0
NODE
k uncordon "$cp" >/dev/null 2>&1 || true
exit 0
