# CKA Exam Blueprint for Lab Authors

Use this file whenever you design or review a CKA lab (human or AI). Every CKA mock exam in CK-X must follow
the exam format, cover the domains with the official weights, and tag each question with the competency IDs below.

How to build and verify a lab technically: [`how-to-add-new-labs.md`](how-to-add-new-labs.md).

## 1. Real exam format

Source: Linux Foundation [CKA page](https://training.linuxfoundation.org/certifications/certified-kubernetes-administrator-cka/),
[Important Instructions: CKA and CKAD](https://docs.linuxfoundation.org/tc-docs/certification/tips-cka-and-ckad),
[CNCF CKA page](https://www.cncf.io/training/certification/cka/) (checked 2026-12-21). Re-check before relying on version numbers.

| Item | Real exam | CK-X mock exam rule |
|---|---|---|
| Format | Online, proctored, performance-based tasks on the command line | Same: every question is a hands-on task graded by scripts, no multiple choice |
| Duration | 2 hours | `examDurationInMinutes: 120` |
| Tasks | 15–20 | 15–20 questions |
| Passing score | 66% | `config.json`: `totalMarks: 100`, `lowScore: 50`, `mediumScore: 66` (pass mark), `highScore: 85`; total `weightage` = 100 |
| Kubernetes version | v1.37 (moves to the newest minor ~4–8 weeks after release) | KIND labs use the pinned `kindest/node` version (see `how-to-add-new-labs.md`) |
| Environment | Several clusters; each task names the host to `ssh` into, then `sudo -i` for root on nodes | KIND engine: `ssh cka-cX` per task (or `kubectl config use-context cka-cX`), `ssh <node>` for node work |

Average time per task is 6–8 minutes. Design tasks a prepared candidate can finish in 3–12 minutes; a few harder
multi-step tasks are fine, but no task should need more than ~15 minutes.

## 2. Domains, weights and competency IDs

| Domain | Weight | ID | Competency |
|---|---|---|---|
| Storage | 10% | STO-1 | Implement storage classes and dynamic volume provisioning |
| | | STO-2 | Configure volume types, access modes and reclaim policies |
| | | STO-3 | Manage persistent volumes and persistent volume claims |
| Troubleshooting | 30% | TS-1 | Troubleshoot clusters and nodes |
| | | TS-2 | Troubleshoot cluster components |
| | | TS-3 | Monitor cluster and application resource usage |
| | | TS-4 | Manage and evaluate container output streams |
| | | TS-5 | Troubleshoot services and networking |
| Workloads & Scheduling | 15% | WL-1 | Understand application deployments and how to perform rolling update and rollbacks |
| | | WL-2 | Use ConfigMaps and Secrets to configure applications |
| | | WL-3 | Configure workload autoscaling |
| | | WL-4 | Understand the primitives used to create robust, self-healing, application deployments |
| | | WL-5 | Configure Pod admission and scheduling (limits, node affinity, etc.) |
| Cluster Architecture, Installation & Configuration | 25% | CA-1 | Manage role based access control (RBAC) |
| | | CA-2 | Prepare underlying infrastructure for installing a Kubernetes cluster |
| | | CA-3 | Create and manage Kubernetes clusters using kubeadm |
| | | CA-4 | Manage the lifecycle of Kubernetes clusters |
| | | CA-5 | Implement and configure a highly-available control plane |
| | | CA-6 | Use Helm and Kustomize to install cluster components |
| | | CA-7 | Understand extension interfaces (CNI, CSI, CRI, etc.) |
| | | CA-8 | Understand CRDs, install and configure operators |
| Services & Networking | 20% | SN-1 | Understand connectivity between Pods |
| | | SN-2 | Define and enforce Network Policies |
| | | SN-3 | Use ClusterIP, NodePort, LoadBalancer service types and endpoints |
| | | SN-4 | Use the Gateway API to manage Ingress traffic |
| | | SN-5 | Know how to use Ingress controllers and Ingress resources |
| | | SN-6 | Understand and use CoreDNS |

## 3. Rules for a CKA mock exam

### Points per domain (total = 100)

The sum of `weightage` of the questions in a domain must be within ±3 points of the official weight:

| Domain | Target points | Allowed range |
|---|---|---|
| Troubleshooting | 30 | 27–33 |
| Cluster Architecture, Installation & Configuration | 25 | 22–28 |
| Services & Networking | 20 | 17–23 |
| Workloads & Scheduling | 15 | 12–18 |
| Storage | 10 | 7–13 |

A question that spans two domains counts its points in its primary domain; state the split in the plan if it is mixed.
Keep one question at roughly 4–8 points; split anything bigger into separate questions.

### Coverage

- Each exam covers at least 20 of the 27 competencies. Together, a series of three mock exams covers all 27.
- Troubleshooting has at least 4 questions, at least one each for TS-1 (node) and TS-2 (control plane component),
  solved on the node itself (`ssh <node>`, `crictl`, `journalctl`, `/etc/kubernetes/manifests`).
- Do not repeat a scenario already used in another CK-X CKA lab (see section 5); vary the fault, not just the names.

### Question text

- English, imperative, specific: exact resource names, namespaces, images (pinned tags), ports, file paths.
- Start with where to work, as the real exam does: `Use context cka-c1` / `ssh cka-c2-control-plane`, and set
  `context` and `machineHostname` in `assessment.json` to the same cluster.
- Say exactly where to save output files (`/home/candidate/exam/<N>/...`) and in which format.
- Never hint at the solution command in the task text; hints belong in `answers.md`.

### Tagging

Put the competency IDs first in each question's `concepts` array, followed by free-text concepts, for example:

```json
"concepts": ["TS-2", "WL-5", "static pods", "kube-scheduler"]
```

### Fault-injection scenarios

- Breaking scenarios (kubelet, static pod manifests, etcd, CNI, CoreDNS, kube-proxy, apiserver) run only on clusters
  dedicated to breaking (for example `cka-c2`, `cka-c3`), never on the shared workload cluster.
- A fault that takes down a whole cluster API (for example a broken kube-apiserver manifest) gets a cluster of its own.
- Every question must be independent: solving them in any order gives the same score.

### Grading

Follow the script conventions and the verification checklist in `how-to-add-new-labs.md`: behaviour-based checks,
fail fast, every step FAILs before solving and PASSes after following `answers.md`, untouched exam scores 0/100,
fully solved exam scores 100/100.

## 4. Planning template

Every new CKA mock exam plan includes this table (one row per question):

| # | Cluster / host | Competency IDs | Domain | Points | Setup (fault or starting state) | Candidate task | Grading steps (behaviour checked) | Risks (e.g. default state passes by accident) |
|---|---|---|---|---|---|---|---|---|

and a coverage matrix of the 27 competency IDs × existing and new exams.

## 5. Coverage of existing CKA labs

### cka-005: CKA Mock Exam 1 – Multi-cluster (KIND)

Derived from `facilitator/assets/exams/cka/005/assessment.json` (`context`, `concepts`, `weightage`).

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---|---|
| 1 | cka-c2 | TS-1 | 5 | Worker NotReady: kubelet stopped and disabled |
| 2 | cka-c2 | TS-2, WL-5 | 5 | kube-scheduler static pod broken, new pods Pending |
| 3 | cka-c2 | TS-2, WL-1 | 5 | kube-controller-manager static pod broken, Deployments create no pods |
| 4 | cka-c1 | TS-3 | 4 | `kubectl top`: find the busiest pod and worker node |
| 5 | cka-c1 | TS-4, WL-2 | 5 | CrashLoopBackOff found through logs of a multi-container pod |
| 6 | cka-c1 | TS-5, SN-3 | 6 | Service has no endpoints (selector/targetPort) |
| 7 | cka-c2 | CA-4 | 7 | etcd snapshot save and restore |
| 8 | cka-c1 | CA-1 | 5 | ServiceAccount, Role/ClusterRole and bindings |
| 9 | cka-c1 | CA-6 | 5 | Helm install from a local chart and a Kustomize overlay |
| 10 | cka-c1 | CA-8 | 4 | Install a CRD and create a custom resource |
| 11 | cka-c3 | CA-7, SN-1 | 4 | Cluster without CNI: install Calico with the right pod CIDR |
| 12 | cka-c1 | SN-2 | 5 | NetworkPolicy with namespace and pod selectors |
| 13 | cka-c1 | SN-4 | 5 | Gateway and HTTPRoute with path routing and URL rewrite |
| 14 | cka-c1 | SN-5, SN-3 | 5 | NodePort Service and Ingress with path routing |
| 15 | cka-c1 | SN-6 | 5 | CoreDNS forwarding for a custom domain |
| 16 | cka-c1 | WL-1, WL-3 | 8 | Rolling update, rollback and HPA (autoscaling/v2) |
| 17 | cka-c1 | WL-5, WL-2, STO-1, STO-2, STO-3 | 17 | Node affinity, taints/tolerations, ConfigMap/Secret, StorageClass, PVC and resize |

Points per domain: Troubleshooting 30, Cluster Architecture 25, Services & Networking 20, Workloads & Scheduling + Storage 25 (Q16 8, Q17 17).

### cka-006: CKA Mock Exam 2 – Multi-cluster (KIND)

Derived from `facilitator/assets/exams/cka/006/assessment.json` (cluster, competency IDs and summed verification `weightage`).

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---:|---|
| 1 | cka-c2 | TS-1, CA-7 | 6 | Repair a worker kubelet runtime endpoint |
| 2 | cka-c3 | TS-2 | 6 | Restore a broken kube-apiserver static Pod |
| 3 | cka-c1 | TS-3 | 5 | Inspect resource metrics and report the busiest analytics container |
| 4 | cka-c1 | TS-4, WL-4 | 6 | Add a native sidecar to expose application logs from a shared volume |
| 5 | cka-c2 | TS-5, SN-6 | 7 | Restore CoreDNS name resolution |
| 6 | cka-c2 | CA-2, CA-3 | 7 | Set node prerequisites and rejoin a reset worker with kubeadm |
| 7 | cka-c1 | CA-1 | 5 | Configure CSR-based user access to namespaced Pods |
| 8 | cka-c1 | CA-6, CA-8 | 5 | Upgrade a Helm operator release with its CRD |
| 9 | cka-c1 | CA-4, WL-4 | 5 | Drain a worker while respecting a PodDisruptionBudget |
| 10 | cka-c2 | CA-5, CA-3 | 4 | Upload certificates to prepare another control-plane join |
| 11 | cka-c1 | SN-4 | 6 | Configure weighted and header-matched Gateway API routing |
| 12 | cka-c1 | SN-3 | 6 | Configure a selectorless Service and EndpointSlice |
| 13 | cka-c1 | SN-2, SN-1 | 6 | Restrict egress while preserving required Pod connectivity |
| 14 | cka-c1 | WL-1, WL-2 | 8 | Roll back a Deployment and apply its intended configuration |
| 15 | cka-c1 | WL-4, WL-5 | 8 | Configure probes and priority for a restarting workload |
| 16 | cka-c1 | STO-3, STO-2 | 5 | Reuse a retained PV with a replacement claim |
| 17 | cka-c1 | STO-1 | 5 | Create a default dynamic StorageClass and claim |

Points per domain: Troubleshooting 30, Cluster Architecture 26, Services & Networking 18, Workloads & Scheduling 16, Storage 10 (total 100).

### cka-007: CKA Mock Exam 3 – HA & Upgrade (KIND)

Derived from `facilitator/assets/exams/cka/007/assessment.json` (cluster, competency IDs and summed verification `weightage`).

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---:|---|
| 1 | cka-c3 | TS-1 | 6 | Repair kubelet on a worker in the HA cluster |
| 2 | cka-c3 | TS-2, CA-5 | 7 | Recover an apiserver on the second HA control plane |
| 3 | cka-c1 | TS-3, WL-3 | 6 | Repair CPU-based HPA scaling |
| 4 | cka-c1 | TS-4 | 5 | Find a restarting container and save its previous logs |
| 5 | cka-c3 | TS-5, SN-1, SN-3 | 6 | Repair kube-proxy and restore ClusterIP and NodePort reachability |
| 6 | cka-c2 | CA-4, CA-3 | 8 | Upgrade a v1.36.4 control plane offline to v1.37.0 |
| 7 | cka-c3 | CA-5, CA-4 | 6 | Remove a stray etcd learner not attached to a node |
| 8 | cka-c1 | CA-1 | 6 | Configure a scoped ServiceAccount token identity |
| 9 | cka-c1 | CA-6, CA-8 | 6 | Upgrade a Helm release that installs CRDs |
| 10 | cka-c1 | SN-4, SN-5 | 7 | Migrate TLS Ingress routing to Gateway API |
| 11 | cka-c1 | SN-2 | 6 | Apply ingress and egress policy with a port range |
| 12 | cka-c1 | SN-6 | 6 | Add a CoreDNS rewrite for a service name |
| 13 | cka-c1 | WL-1 | 5 | Stage a StatefulSet image rollout with a partition |
| 14 | cka-c1 | WL-5, WL-2 | 5 | Spread a configured Deployment over eligible workers |
| 15 | cka-c1 | WL-4 | 5 | Configure CronJob retry behaviour and a manual run |
| 16 | cka-c1 | STO-1, STO-2 | 5 | Enforce single-Pod use of a dynamically provisioned volume |
| 17 | cka-c1 | STO-3 | 5 | Bind a claim to an existing PV without changing the PV |

Points per domain: Troubleshooting 30, Cluster Architecture 26, Services & Networking 19, Workloads & Scheduling 15, Storage 10 (total 100).

Combined coverage across cka-005, cka-006 and cka-007 is **27/27 competency IDs**. Areas that remain thin:

- **CA-2** appears only in cka-006 Q6, focused on sysctl infrastructure preparation.
- **CA-7** is covered through CNI/CRI; there is no real CSI driver task.
- **WL-3** appears in cka-005 Q16 and cka-007 Q3.
- **SN-5** appears in cka-005 Q14 and cka-007 Q10, which migrates Ingress to Gateway API.
- **STO-1/2/3** and **WL-2** now have dedicated questions in the later exams, while some coverage remains bundled in cka-005 Q17.

### cka-008: CKA Exercises (KIND)

This untimed practice set includes 34 exercises across five clusters. The 99 checks in
`facilitator/assets/exams/cka/008/assessment.json` cover **26 of 27 competency IDs**. For CA-5, use cka-006 or cka-007.

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---:|---|
| 1 | cka-c1 | WL-5 | 2 | Set Pod requests and limits, record the Pod IP and update labels |
| 2 | cka-c1 | WL-4, TS-4 | 3 | Stream application logs with a native sidecar and a shared volume |
| 3 | cka-c1 | WL-2 | 3 | Load ConfigMap and Secret values into a Pod and mount configuration files |
| 4 | cka-c1 | CA-1 | 3 | Grant a ServiceAccount namespaced permissions and read access to nodes |
| 5 | cka-c1 | SN-2, SN-1 | 3 | Restrict backend ingress and allow DNS egress with NetworkPolicy |
| 6 | cka-c1 | WL-1 | 2 | Roll out a Deployment image update and roll back to the previous revision |
| 7 | cka-c1 | WL-1, STO-3 | 3 | Verify StatefulSet DNS, Pod identity and PVC retention after deletion |
| 8 | cka-c2 | CA-4 | 3 | Cordon, drain and uncordon a worker, then scale the workload |
| 9 | cka-c2 | CA-4, CA-3 | 4 | Upgrade the control plane and worker offline from v1.36.4 to v1.37.0 |
| 10 | cka-c1 | WL-4, CA-4 | 2 | Create a static Pod and verify that kubelet recreates its mirror Pod |
| 11 | cka-c5 | TS-1, TS-2, TS-5, SN-6 | 5 | Troubleshoot kubelet, CoreDNS and kube-proxy and identify an RBAC denial in audit logs |
| 12 | cka-c1 | STO-2, STO-3 | 4 | Verify persistent data across Pod recreation and release a retained hostPath PV |
| 13 | cka-c1 | CA-6, WL-1 | 3 | Install, upgrade and roll back an NGINX Helm release |
| 14 | cka-c1 | CA-6 | 2 | Build a Kustomize base and deploy a staging overlay |
| 15 | cka-c1 | SN-4, SN-3 | 3 | Route HTTP traffic to a Service through an Envoy Gateway and HTTPRoute |
| 16 | cka-c1 | WL-3, TS-3 | 3 | Configure a CPU-based HPA and capture scaling under load |
| 17 | cka-c1 | TS-1, TS-4 | 3 | Inspect a Pod with an ephemeral container and check kubelet from a node debug Pod |
| 18 | cka-c5 | CA-7, CA-2 | 3 | Install Docker and cri-dockerd on the control plane while keeping kubelet on containerd |
| 19 | cka-c1 | SN-5, SN-3 | 3 | Route web and API requests to separate backends through an NGINX Ingress |
| 20 | cka-c1 | WL-5, CA-1 | 3 | Enforce Pod Security Standards and inspect audit events |
| 21 | cka-c1 | WL-4 | 2 | Run a Job with serial completions and trigger a backup CronJob manually |
| 22 | cka-c1 | WL-5 | 2 | Configure PriorityClasses and assign them to Pods |
| 23 | cka-c1 | WL-5, TS-3 | 3 | Calculate worker capacity and adjust requests to schedule Pending Pods |
| 24 | cka-c1 | WL-5, WL-1 | 2 | Patch a Deployment to assign a PriorityClass |
| 25 | cka-c1 | STO-1, STO-2, STO-3 | 3 | Bind a local PV using WaitForFirstConsumer and node affinity |
| 26 | cka-c5 | CA-7, CA-2 | 4 | Install cri-dockerd and switch the second worker's kubelet to its CRI socket |
| 27 | cka-c3 | CA-7, SN-1, SN-2 | 4 | Install Calico with Tigera Operator and test cross-node traffic and policy enforcement |
| 28 | cka-c1 | SN-2, SN-1 | 4 | Control traffic between frontend, backend and database namespaces |
| 29 | cka-c4 | TS-2, CA-4 | 3 | Restore the API server by correcting its etcd endpoint |
| 30 | cka-c1 | WL-2, WL-1 | 3 | Update an NGINX ConfigMap and verify TLS 1.2 and 1.3 connections |
| 31 | cka-c1 | CA-8, CA-6 | 4 | Install Argo CD and sync the guestbook application |
| 32 | cka-c1 | TS-5, SN-3 | 2 | Restore Service endpoints and verify DNS and traffic to the backend |
| 33 | cka-c1 | SN-3, WL-1 | 2 | Expose a named container port through a NodePort Service |
| 34 | cka-c1 | CA-8 | 2 | Discover a CRD, inspect its schema and save the custom resource |

Counting each exercise under its first competency ID gives 13 points for Troubleshooting, 32 for Cluster Architecture,
15 for Services & Networking, 33 for Workloads & Scheduling and 7 for Storage (100 total).

### cka-009: CKA Mock Exam 4 – Node Maintenance and Networking (KIND)

Adapted from TECH WITH MOHAMED’s Mock Exam 01. Both imported exams preserve the original 15 tasks
and their order. Each runs for 120 minutes. The first competency ID determines the domain score.
On cka-c2 the reporting Pods can move to the control plane even while the other worker is NotReady.

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---:|---|
| 1 | cka-c1 | TS-4, WL-2, WL-1 | 7 | Diagnose a crash loop and mount the missing application configuration |
| 2 | cka-c1 | SN-3, TS-5, SN-6 | 6 | Repair a Service selector and verify endpoints and HTTP over DNS |
| 3 | cka-c1 | CA-1 | 8 | Grant list-only access to Pods and Deployments in one namespace |
| 4 | cka-c2 | CA-4, WL-4, STO-2 | 8 | Cordon and selectively drain a worker without interrupting Redis or losing local data |
| 5 | cka-c1 | STO-3, STO-2, WL-1 | 6 | Bind a static RWX claim and share writes between replicas on one worker |
| 6 | cka-c1 | SN-2, SN-1, CA-7 | 8 | Enforce three-tier ingress with Calico and probe permitted and denied paths |
| 7 | cka-c1 | TS-3, WL-3 | 6 | Check CPU metrics and configure an active HPA |
| 8 | cka-c1 | SN-5, SN-3, WL-2 | 6 | Route two HTTPS paths and verify the supplied certificate and hostname |
| 9 | cka-c1 | STO-1, STO-3, STO-2, SN-6, WL-4 | 6 | Provision per-ordinal storage and verify Redis over stable DNS names |
| 10 | cka-c1 | WL-5, TS-3 | 6 | Enforce aggregate requests and container minimums with admission probes |
| 11 | cka-c1 | CA-4, WL-5 | 8 | Enforce restricted Pod Security and audit baseline violations |
| 12 | cka-c1 | WL-4, TS-4 | 5 | Configure CronJob concurrency and retries, then run a manual Job |
| 13 | cka-c2 | TS-1, CA-4 | 7 | Diagnose a stopped kubelet and restore worker readiness |
| 14 | cka-c1 | TS-2, CA-1, WL-2 | 8 | Identify a ConfigMap read, caller, result and timestamp in the API audit log |
| 15 | cka-c1 | WL-4, TS-4 | 5 | Run three serial Job completions and check each Pod's logs |

The 32 checks cover 21 competencies. Domain scores are 28 for Troubleshooting, 24 for Cluster Architecture,
20 for Services & Networking, 16 for Workloads & Scheduling and 12 for Storage.

### cka-010: CKA Mock Exam 5 – API Troubleshooting and Certificates (KIND)

Adapted from TECH WITH MOHAMED’s Mock Exam 02. Only cka-c2 undergoes control-plane restarts.
The workload cluster records the API errors, CronJob suspension, eviction outcomes and custom resource
creation needed to grade actions whose history is invisible in the final cluster state.

| # | Cluster | Competency IDs | Points | Scenario |
|---|---|---|---:|---|
| 1 | cka-c1 | SN-6, SN-1, SN-3, TS-5 | 9 | Diagnose cross-namespace DNS and Service connectivity and repair the fault |
| 2 | cka-c1 | TS-4, WL-1 | 7 | Inspect logs and roll back a faulty image to the previous working revision |
| 3 | cka-c1 | WL-2, WL-1 | 4 | Map Secret keys to environment variables and verify values without printing them |
| 4 | cka-c1 | TS-1, CA-7, WL-5 | 7 | Diagnose missing DaemonSet coverage on the tainted control plane |
| 5 | cka-c1 | TS-2, TS-3, TS-4, CA-1 | 8 | Inspect API health and trace a burst of 403 and 404 responses |
| 6 | cka-c1 | TS-4, WL-2, WL-1 | 8 | Reload configuration by rolling restart and verify fresh startup logs |
| 7 | cka-c1 | WL-5 | 4 | Assign scheduling priorities and explain preemption |
| 8 | cka-c1 | SN-3, SN-1 | 9 | Expose a NodePort and test the Service and both worker addresses |
| 9 | cka-c1 | WL-4, TS-4 | 4 | Suspend and resume a UTC CronJob and verify its output |
| 10 | cka-c2 | CA-3, CA-4, CA-7, TS-2 | 8 | Renew kubeadm leaf certificates and restart all four static components |
| 11 | cka-c1 | CA-4, WL-4, WL-5 | 8 | Observe a blocked drain under a PodDisruptionBudget and recover all replicas |
| 12 | cka-c1 | CA-8 | 8 | Discover a CRD, save a live custom resource and delete the instance |
| 13 | cka-c1 | WL-5 | 3 | Run a compliant Pod and verify restricted admission |
| 14 | cka-c1 | STO-1, STO-2, STO-3, CA-7 | 10 | Provision a local-path claim on first use and test the writable mount |
| 15 | cka-c1 | WL-5 | 3 | Enforce namespace quotas and per-container limits |

The 27 checks cover 20 competencies. Domain scores are 30 for Troubleshooting, 24 for Cluster Architecture,
18 for Services & Networking, 18 for Workloads & Scheduling and 10 for Storage. The two networking tasks
and the single storage task each split their points between two checks to keep the original numbering.

Update this section whenever a CKA lab is added or changed.
