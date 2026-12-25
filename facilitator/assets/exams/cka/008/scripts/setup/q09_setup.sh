#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 09
reset_work
cp=cka-c2-control-plane
worker=cka-c2-worker

version=$(k -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' 2>/dev/null | sed -n 's/^[[:space:]]*kubernetesVersion:[[:space:]]*//p' | head -n 1 | tr -d "\"' \r" || true)
if [ "$version" = "v1.36.4" ]; then
  reset_ns exercise-09
fi

k create namespace exercise-09 --dry-run=client -o yaml | k apply -f - >/dev/null
k apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: upgrade-web
  namespace: exercise-09
  labels:
    app: upgrade-web
spec:
  replicas: 2
  selector:
    matchLabels:
      app: upgrade-web
  template:
    metadata:
      labels:
        app: upgrade-web
    spec:
      terminationGracePeriodSeconds: 5
      containers:
      - name: web
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: 10m
            memory: 16Mi
YAML
k -n exercise-09 scale deployment upgrade-web --replicas=2 >/dev/null
k -n exercise-09 rollout status deployment/upgrade-web --timeout=120s >/dev/null 2>&1 || echo "warning: deployment upgrade-web not rolled out" >&2

if [ "$version" != "v1.36.4" ]; then
  echo "warning: cka-c2 control plane is at '${version:-unknown}', not v1.36.4; it cannot be downgraded, create a new exam to retry Q09" >&2
  exit 0
fi

for node in "$cp" "$worker"; do
  ckx-node "$node" <<'NODE' || echo "warning: could not reset binaries on node" >&2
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
    echo "warning: /opt/k8s-v1.37.0/$f is missing on $(hostname)" >&2
  fi
done
restart=0
for f in kubeadm kubelet kubectl; do
  if [ -f "$b/$f" ] && ! cmp -s "$b/$f" "/usr/bin/$f"; then
    install -m 0755 "$b/$f" "/usr/bin/$f"
    if [ "$f" = "kubelet" ]; then restart=1; fi
  fi
done
if [ "$restart" = "1" ]; then
  systemctl daemon-reload
  systemctl restart kubelet
fi
exit 0
NODE
done

k uncordon "$cp" >/dev/null 2>&1 || true
k uncordon "$worker" >/dev/null 2>&1 || true
exit 0
