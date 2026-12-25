# Contributing Labs to CK-X Simulator

This guide explains how to create and contribute your own practice labs for the CK-X Simulator. By following these steps, you can create custom assessment scenarios for Kubernetes certification preparation (CKAD, CKA, CKS) or other container-related topics.

> **CKA labs:** design them with [`cka-exam-blueprint.md`](cka-exam-blueprint.md) (exam format, domain weights, competency IDs, coverage of existing labs).

## Lab Structure Overview

Each lab in CK-X Simulator consists of:

1. **Lab Entry** in the main labs registry
2. **Configuration File** for lab settings
3. **Assessment File** containing questions and verification steps
4. **Setup and Verification Scripts** to prepare environments and validate student solutions
5. **Answers File** with solution documentation

# Considerations Before Creating a Lab

Every lab runs on one of two cluster engines, chosen in `config.json`:

- **k3d** (default, no `engine` field): one k3s cluster named `cluster` with one server node and `workerNodes` agent nodes. SSH access to the nodes is not provided, and k3s has no kubelet systemd unit, no static pod manifests and no etcd (it uses SQLite), so tasks that need node or control-plane internals cannot be built on k3d.
- **KIND** (`"engine": "kind"`): one or more kubeadm clusters with real nodes that the candidate can SSH into. Use it for node, control-plane, etcd and CNI tasks. See [KIND multi-cluster labs](#kind-multi-cluster-labs).

For both engines:

1. By default the jumphost runs `scripts/setup/q*_setup.sh` in shell glob order. If a lab supplies `scripts/setup.sh`, the jumphost runs that file instead. It must run the question setup scripts and exit nonzero on failure. See `cka/008/scripts/setup.sh` for an example with shared prerequisites and parallel groups.
2. On k3d, limit the setup to a maximum of two worker nodes to reduce resource use during the exam.
3. When creating files in the cluster, use the /tmp/exam directory. This directory will be created during setup and removed during cleanup.

## Step 1: Create Lab Directory Structure

First, create a directory structure for your lab using this pattern:

```
facilitator/
└── assets/
    └── exams/
        └── [category]/
            └── [id]/
                ├── config.json
                ├── assessment.json
                ├── answers.md
                └── scripts/
                    ├── setup/
                    │   └── [setup scripts]
                    └── validation/
                        └── [verification scripts]
```

Where:
- `[category]` is the certification type (e.g., `ckad`, `cka`, `cks`, `other`)
- `[id]` is a numeric identifier (e.g., `001`, `002`)

For example, to create a new CKAD lab with ID 003:
```
facilitator/assets/exams/ckad/003/
```

## Step 2: Create Configuration File

Create a `config.json` file in your lab directory with the following structure:

```json
{
  "lab": "ckad-003",
  "workerNodes": 1,
  "answers": "assets/exams/ckad/003/answers.md",
  "questions": "assessment.json",
  "totalMarks": 100,
  "lowScore": 40,
  "mediumScore": 60,
  "highScore": 90
}
```

Parameters:
- `lab`: Unique identifier for the lab (should match directory structure)
- `workerNodes`: Number of worker nodes required for this lab
- `answers`: Path to answers markdown file
- `questions`: Assessment JSON filename
- For an untimed practice set such as `cka-008`, set `"untimed": true` in both `config.json` and its `labs.json` entry and omit `examDurationInMinutes`. The catalog controls the label. The lab config disables the timer and Redis expiry. Use **End Exam** to grade and **Terminate Session** to release the clusters and clear the session.
- `engine` *(optional)*: `k3d` (default) or `kind`. KIND labs also need `clusters`; see [KIND multi-cluster labs](#kind-multi-cluster-labs)
- `totalMarks`: Maximum possible score
- `lowScore`, `mediumScore`, `highScore`: Score thresholds for result categorization

## Step 3: Create Assessment File

Create an `assessment.json` file that defines questions, namespaces, and verification steps:

```json
{
  "questions": [
    {
      "id": "1",
      "namespace": "default",
      "machineHostname": "node01",
      "question": "Create a deployment named `nginx-deploy` with 3 replicas using the nginx:1.19 image.\n\nEnsure the deployment is created in the `default` namespace.",
      "concepts": ["deployments", "replication"],
      "verification": [
        {
          "id": "1",
          "description": "Deployment exists",
          "verificationScriptFile": "q1_s1_validate_deployment.sh",
          "expectedOutput": "0",
          "weightage": 2
        },
        {
          "id": "2",
          "description": "Deployment has 3 replicas",
          "verificationScriptFile": "q1_s2_validate_replicas.sh",
          "expectedOutput": "0",
          "weightage": 1
        },
        {
          "id": "3",
          "description": "Deployment uses correct image",
          "verificationScriptFile": "q1_s3_validate_image.sh",
          "expectedOutput": "0",
          "weightage": 1
        }
      ]
    }
    // Add more questions...
  ]
}
```

Each question should include:
- `id`: Unique question identifier
- `namespace`: Kubernetes namespace for the question
- `machineHostname`: The hostname to display for SSH connection
- `context` *(optional, KIND labs)*: kube context of the cluster the question targets; see [KIND multi-cluster labs](#kind-multi-cluster-labs)
- `question`: The actual task description with formatting:
  - Use `\n` for line breaks to improve readability
  - Put code references, commands, or file paths in backtick (e.g., `nginx:1.19`) which will be highlighted in the UI
  - Structure your question with clear paragraphs separated by blank lines
- `concepts`: Array of concepts/topics covered
- `verification`: Array of verification steps

Each verification step includes:
- `id`: Unique step identifier
- `description`: Human-readable description of what's being checked
- `verificationScriptFile`: Script file path to validate the step (present in /scripts/validation directory)
- `expectedOutput`: Expected return code (usually "0" for success)
- `weightage`: Point value for this verification step

## Step 4: Create Setup and Verification Scripts

The CK-X Simulator uses two types of scripts:

### Setup Scripts

Create setup scripts in the `scripts/setup/` directory to prepare the environment for each question. These scripts run before the student starts the exam to ensure the necessary resources are available.

Example setup script (`scripts/setup/q1_setup.sh`):

```bash
#!/bin/bash
# Setup environment for Question 1

# Create namespace if it doesn't exist
kubectl create namespace default --dry-run=client -o yaml | kubectl apply -f -

# Create any prerequisite resources
kubectl apply -f - <<EOF
apiVersion: v1
kind: ConfigMap
metadata:
  name: nginx-config
  namespace: default
data:
  nginx.conf: |
    server {
      listen 80;
      server_name localhost;
      location / {
        root /usr/share/nginx/html;
        index index.html;
      }
    }
EOF

echo "Environment setup complete for Question 1"
exit 0
```

### Verification Scripts

Create verification scripts in the `scripts/validation/` directory to validate student solutions. Each script should:

1. Check a specific aspect of the solution
2. Return exit code 0 for success, non-zero for failure
3. Output useful information for student feedback

Example verification script (`scripts/validation/q1_s1_validate_deployment.sh`):

```bash
#!/bin/bash
# Check if deployment exists

DEPLOYMENT_NAME="nginx-deploy"
NAMESPACE="default"

kubectl get deployment $DEPLOYMENT_NAME -n $NAMESPACE &> /dev/null
if [ $? -eq 0 ]; then
  echo "✅ Deployment '$DEPLOYMENT_NAME' exists in namespace '$NAMESPACE'"
  exit 0
else
  echo "❌ Deployment '$DEPLOYMENT_NAME' not found in namespace '$NAMESPACE'"
  exit 1
fi
```

## Step 5: Create Answers File

Create an `answers.md` file containing solutions to your questions. This file will be displayed directly to students when they view the exam answers.

Focus on providing clear, educational solutions with detailed explanations. The file is rendered as standard Markdown, so you can use all Markdown formatting features. Include complete solution commands, explanations of why certain approaches work, and any relevant tips or best practices.

For each question, provide the question text as a heading followed by a comprehensive solution that would help someone understand not just what to do but why that approach is correct.

## Step 6: Register Your Lab

Finally, add your lab to the main `labs.json` file:

```json
{
  "labs": [
    // ... existing labs ...
    {
      "id": "ckad-003",
      "assetPath": "assets/exams/ckad/003",
      "name": "CKAD Practice Lab - Advanced Deployments",
      "category": "CKAD",
      "description": "Practice advanced deployment patterns and strategies",
      "warmUpTimeInSeconds": 60,
      "difficulty": "medium"
    }
  ]
}
```

Parameters:
- `id`: Unique identifier (should match directory structure)
- `assetPath`: Path to lab resources
- `name`: Display name for the lab
- `category`: Lab category (CKAD, CKA, CKS, etc.)
- `description`: Brief description of the lab content
- `warmUpTimeInSeconds`: Preparation time before exam starts
- `difficulty`: Difficulty level (easy, medium, hard)

## Best Practices

1. **Realistic Scenarios**: Design questions that mimic real certification exam tasks
2. **Clear Instructions**: Write concise, unambiguous question descriptions
3. **Thorough Verification**: Create scripts that verify all aspects of the solution
4. **Comprehensive Answers**: Provide complete, educational solutions
5. **Progressive Difficulty**: Arrange questions from simple to complex
6. **Namespaces**: Use separate namespaces for different questions to avoid conflicts
7. **Resource Requirements**: Keep resource requirements reasonable

## Testing Your Lab

Static checks (`bash -n`, ShellCheck, valid JSON) are not enough: run the lab live through the facilitator API (`POST /facilitator/api/v1/exams`, then `/evaluate` and `/terminate`) or the UI.

1. Build and deploy the simulator with your new lab (`docker compose up --build`)
2. For every question, follow the [verification checklist](#verification-checklist) (it applies to k3d labs too)
3. Grade the untouched exam: it must score 0
4. Solve every question as described in `answers.md` and grade again: it must score full marks
5. Terminate the exam and check that the clusters are gone (`docker exec kind-cluster kind get clusters`, `docker exec kind-cluster k3d cluster list`)

## KIND multi-cluster labs

Set `"engine": "kind"` to run a lab on one or more kubeadm clusters created with KIND inside the `k8s-api-server` container. Clusters default to the pinned `kindest/node:v1.37.0` image; a cluster may instead start at v1.36.4 for an offline upgrade task. Labs without `engine` keep running on k3d.

### `config.json`

```json
{
  "lab": "cka-005",
  "engine": "kind",
  "workerNodes": 2,
  "clusters": [
    { "name": "cka-c1", "workers": 2, "cni": "calico", "addons": ["metrics-server", "ingress-nginx", "gateway-api", "metallb"] },
    { "name": "cka-c2", "workers": 1, "cni": "calico", "addons": ["metrics-server"] },
    { "name": "cka-c3", "workers": 0, "cni": "none" }
  ],
  "answers": "assets/exams/cka/005/answers.md",
  "questions": "assessment.json",
  "totalMarks": 100,
  "lowScore": 50,
  "mediumScore": 66,
  "highScore": 85
}
```

`clusters[]` fields (checked by the facilitator when the exam is created and again by `env-setup-kind`):

- `name` (required): unique, lowercase letters, digits and `-`. It becomes the kind cluster name, the kube context, the kubeconfig file name and the node name prefix.
- `workers` (required): integer >= 0. `0` gives a single control-plane node.
- Set `cni` to `calico` to install Calico v3.33.1 with the cluster's pod subnet, or `kindnet` to use KIND's built-in network plugin. Both wait up to 300 s for all nodes to become Ready. Use `none` to leave nodes `NotReady` for a CNI installation task.
- With one control-plane node, `"audit": true` enables the selected events in `kind-cluster/templates/audit-policy.yaml`. Read them on the control plane at `/var/log/kubernetes/audit.log`.
- `addons` (optional): any of `metrics-server`, `metallb`, `ingress-nginx`, `gateway-api`. They are installed in that order whatever the array order is. Unknown names are logged as a warning and skipped. All clusters share the Docker network `kind`, so `metallb` may be requested on one cluster only; setup fails otherwise.
- `podSubnet` (optional): defaults to `10.(244+index).0.0/16`.
- `version` (optional): `v1.37.0` by default; `v1.36.4` is also supported. The pinned node image is selected for every node in the cluster.
- `controlPlanes` (optional): `1` by default; `3` creates an HA control plane. KIND names its nodes `<cluster>-control-plane`, `<cluster>-control-plane2` and `<cluster>-control-plane3`; the three API servers use the Envoy load balancer.
- `upgradeTarget` (optional): only supported as `v1.37.0` when `version` is `v1.36.4`. Setup places offline `kubeadm`, `kubelet` and `kubectl` binaries in `/opt/k8s-v1.37.0/` on every node in that cluster.

`workerNodes` is still read by the facilitator, but the KIND topology comes only from `clusters`. Cluster `i` (0-based) serves its API at `https://k8s-api-server:<6443+i>`.

Resource profiles (peak memory of the `kind-cluster` container; its compose limit is 12 GB):

| Profile | Layout | Nodes | Peak memory |
| --- | --- | --- | --- |
| Full (default, `cka-005`) | as in the example above | 6 | 5.72 GiB (empty image cache), 5.62 GiB (warm cache) |
| `kind-smoke` | `cka-c1` 2 workers with all four addons, `cka-c2` 1 worker with metrics-server | 5 | 5.15 GiB |
| `cka-006` | 3 clusters; 1 CP + 2 workers + 4 addons, 1 CP + 2 workers + metrics-server, 1 CP | 7 | 7.92 GiB warm-up; 8.54 GiB solved |
| `cka-007` | 3 clusters; 1 CP + 2 workers + 4 addons, 1 CP + 1 worker (v1.36.4 upgrade), 3 CP + 1 worker + Envoy LB | 9 nodes + 1 LB | 9.12–9.22 GiB during upgrade; 9.50 GiB full solved (Run 1) |
| `cka-008` | 5 clusters with one control plane each and 2, 1, 1, 0 and 2 workers respectively | 11 | 11.21 GiB peak sampled working set during grading |
| Lite | Full without `cka-c3`, `cka-c1` with 1 worker | 4 | not measured |

Plan the Docker memory as described in [Development Setup](development-setup.md#memory-requirements-for-kind-labs).

### `assessment.json`: `context`

Add `"context": "<cluster>"` to every question of a KIND lab and set `machineHostname` to the same cluster name:

```json
{ "id": "2", "namespace": "default", "machineHostname": "cka-c2", "context": "cka-c2", "question": "..." }
```

The question panel then shows two lines: `ssh cka-c2` ("Solve this question on instance") and `kubectl config use-context cka-c2` ("Kubernetes context"). Without `context`, only the `ssh` line is shown.

### Names and built-in resources

| Item | Value |
| --- | --- |
| Kube context | `<cluster>` in the merged `/home/candidate/.kube/kubeconfig` (current context = first cluster); one file per cluster at `/home/candidate/.kube/<cluster>.kubeconfig` |
| Node names | `<cluster>-control-plane{,2,3}` (as configured), `<cluster>-worker`, `<cluster>-worker2`, ... |
| Pod subnet | `cka-c1` `10.244.0.0/16`, `cka-c2` `10.245.0.0/16`, `cka-c3` `10.246.0.0/16` (by index) |
| IngressClass | `nginx` (ingress-nginx controller-v1.14.2, not the default class; controller on the control-plane node, Service type `NodePort`) |
| GatewayClass | `envoy` (Envoy Gateway v1.10.1, Gateway API v1.6.1 standard CRDs); Gateway Services get an IP from MetalLB when `metallb` is on the same cluster |
| MetalLB | pool and advertisement `ckx-pool`, the last 31 addresses of the `kind` network |
| StorageClass | `standard` (kind default, `rancher.io/local-path`) |
| etcd tools | `etcdctl` and `etcdutl` v3.7.3 in `/usr/local/bin` of every control-plane node |

`standard` does not resize volumes. With `allowVolumeExpansion: true` the API accepts a larger `spec.resources.requests.storage`, but `status.capacity` and the PV keep the old size. Grade PVC resize tasks at API level only (PVC `Bound`, `allowVolumeExpansion: true`, requested size).

### Access to clusters and nodes

On the jumphost:

- `ssh cka-c1` opens a shell with `KUBECONFIG` set to that cluster. The prompt shows `candidate@cka-c1`.
- `ssh <cluster>-control-plane`, `ssh <cluster>-control-plane2`, `ssh <cluster>-control-plane3` (when present), or `ssh <cluster>-worker[N]` opens `bash -l` inside the node container, with `systemctl`, `journalctl`, `crictl` and `/etc/kubernetes/manifests`.

`jumphost/Dockerfile` defines cluster aliases from `cka-c1` through `cka-c5`. Node aliases match `cka-*-control-plane*` and `cka-*-worker*`, including HA control-plane suffixes. Extend the SSH config for other cluster names if candidates must SSH. Both alias types use `RemoteCommand` for interactive sessions only. Use `kubectl --context` and `ckx-node` in scripts.

### `ckx-node`

Setup and validation scripts reach a node with `ckx-node <node> ...` (installed on the jumphost). It runs `bash -l` inside the node through `ssh k8s-api-server docker exec -i <node>`, keeps the exit code and rejects invalid node names.

```bash
# 1 argument: the string is interpreted by the node's shell (; | && $VAR work)
ckx-node cka-c2-worker 'systemctl is-active kubelet && echo ok'
# 2+ arguments: each argument is kept exactly, like docker exec argv
ckx-node cka-c2-worker systemctl is-enabled kubelet
# no command: stdin is the script
ckx-node cka-c2-control-plane <<'EOF'
mkdir -p /etc/kubernetes/.ckx-orig
[ -f /etc/kubernetes/.ckx-orig/kube-scheduler.yaml ] || cp /etc/kubernetes/manifests/kube-scheduler.yaml /etc/kubernetes/.ckx-orig/
EOF
```

### Script conventions

- **Always pass `--context <cluster>`** to `kubectl` (and `helm --kube-context`). The candidate may have changed the current context.
- **Idempotent setup**: running a setup script twice must leave the question in the same unsolved state. Reset state the candidate may have changed instead of assuming a fresh cluster.
- **Fail fast**: check cheap preconditions (object exists, file fixed, flag changed) before any long wait, and exit non-zero as soon as one fails. Wait only with bounded loops or `kubectl wait --timeout`; do not combine `set -e` with short waits. On `cka-005` this cut grading of an untouched exam from about 12.5 minutes to 62 s.
- **Grade behaviour, not strings**: use condition `Ready` (`kubectl wait --for=condition=Ready`, or the `Ready` condition via jsonpath), real HTTP requests, `kubectl auth can-i`, actual scheduling, `etcdutl snapshot status`. Do not use `status.phase == Running` as "running": a pod can be `Running` and not ready. `Succeeded`/`Failed` of one-shot pods and PVC `Bound` are fine.
- **Pin images** (`nginx:1.27`, `busybox:1.36`, never `latest`) and add every image used by setup, validation or answers to `kind-cluster/addons/images.txt`, so the registry mirror prefetches it.
- **Curl from a pod**: the jumphost cannot reach addresses on the Docker network `kind` (node IPs, hostPorts, MetalLB IPs). Send HTTP requests from a pod in the cluster (for example `kubectl --context cka-c1 run tmp --rm -i --restart=Never --image=busybox:1.36 -- wget -qO- -T 5 http://...`) or with `ckx-node`.
- Keep questions independent. Put tasks that break a cluster (kubelet, static pods, etcd, CNI) on a dedicated cluster such as `cka-c2` or `cka-c3`.

### Verification checklist

For every question, live on the real engine:

1. Every validation step FAILs on the freshly prepared exam.
2. Run the question's setup script a second time: every step still FAILs.
3. Solve it exactly as `answers.md` says: every step PASSes.

Then for the whole exam: the untouched exam grades 0/100 and the fully solved exam grades 100/100 through the facilitator API.

Traps found during the live runs of `cka-003` through `cka-007`:

- **Default state passes by accident.** Checks that only test for absence or a default value pass before solving: on `cka-005` the Q7 markers, Q8 RBAC denials and the Q12 NetworkPolicy allow check all passed on the untouched cluster, and the untouched `cka-004` scored 9/100 because Q4's setup created the secret Q3 asks the candidate to create. Pair every negative check with a positive one that needs the fix.
- **Transient Ready.** A broken `kube-controller-manager` (cka-005 Q3) is Ready until it tries to become leader, then restarts. Require readiness to hold for a period (Q3 checks that the container ID and restart count stay the same for 45 s).
- **Unsupported jsonpath.** kubectl jsonpath has no functions: `{.items | length}` never returns a count, so the check can never pass. Print one line per item with `{range .items[*]}...{"\n"}{end}` and count lines.
- **`kubectl get pod <name> -l <selector>`** cannot be combined: a name plus a selector makes the command fail, so the check never passes. Read the label with jsonpath (`-o jsonpath='{.metadata.labels.tier}'`).
- `kubectl auth can-i` exits 1 when it prints `no`, so `$(kubectl auth can-i ... || echo no)` yields `no no`.
- A brand-new pod can probe a NetworkPolicy before the CNI applies it; retry with a bounded wait.
- `nslookup` output differs between busybox versions (`Address 1: <ip>` vs `Address: <ip>`); accept both.
- etcd v3.7's member table uses the box-drawing vertical separator `│`; parsers must handle it rather than assuming ASCII `|`.
- A stale mirror Pod can stay Ready after the kube-apiserver on an HA control-plane node is broken. Check the running container and API stability over a window instead of trusting mirror-Pod status alone.
- GNU `timeout` cannot invoke a shell function directly; run an executable such as `kubectl` or invoke a shell explicitly.
- Applying the large Calico manifest can hit transient API timeouts; retry recognized transient failures with a small bounded retry count.

## Contribution Process

1. Fork the CK-X Simulator repository
2. Add your lab following these guidelines
3. Test thoroughly
4. Submit a pull request with a description of your lab

Thank you for contributing to the CK-X community!
