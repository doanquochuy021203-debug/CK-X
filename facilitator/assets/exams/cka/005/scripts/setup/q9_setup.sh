#!/usr/bin/env bash
set -u
kubectl --context cka-c1 create namespace helm-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
kubectl --context cka-c1 create namespace kustomize-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
helm --kube-context cka-c1 -n helm-lab uninstall web 2>/dev/null || true
kubectl --context cka-c1 -n kustomize-lab delete deployment,service -l app=webapp --ignore-not-found=true
mkdir -p /home/candidate/exam/9/kustomize/base /home/candidate/exam/9/kustomize/overlays/prod
cp /tmp/exam-assets/scripts/charts/webapp-0.1.0.tgz /home/candidate/exam/9/webapp-0.1.0.tgz || exit 1
rm -f /home/candidate/exam/9/kustomize/overlays/prod/kustomization.yaml
cat > /home/candidate/exam/9/kustomize/base/deployment.yaml <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  labels:
    app: webapp
spec:
  replicas: 1
  selector:
    matchLabels:
      app: webapp
  template:
    metadata:
      labels:
        app: webapp
    spec:
      containers:
        - name: nginx
          image: nginx:1.27
          ports:
            - containerPort: 80
EOF
cat > /home/candidate/exam/9/kustomize/base/service.yaml <<'EOF'
apiVersion: v1
kind: Service
metadata:
  name: webapp
  labels:
    app: webapp
spec:
  selector:
    app: webapp
  ports:
    - port: 80
      targetPort: 80
EOF
cat > /home/candidate/exam/9/kustomize/base/kustomization.yaml <<'EOF'
resources:
  - deployment.yaml
  - service.yaml
EOF
cat > /home/candidate/exam/9/kustomize/overlays/prod/README.txt <<'EOF'
Complete this directory with a Kustomize overlay that builds the base with namePrefix prod-, two Deployment replicas, the label env=prod, and namespace kustomize-lab.
EOF
exit 0
