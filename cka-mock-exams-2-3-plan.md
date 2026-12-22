# Kế hoạch: CKA Mock Exam 2 (`cka-006`) và Mock Exam 3 (`cka-007`) trên KIND

> **Status:** Phases 0-6 and post-Phase-5 regression complete: `cka-005` untouched 0/100, `kind-smoke` untouched 0/30; both teardown checks clean (2026-12-22).
> **Phạm vi:** 2 đề CKA mới, mỗi đề 17 câu, 120 phút, đạt 66%, tổng `weightage` = 100, viết tiếng Anh.
> `cka-006` khó tương đương `cka-005`; `cka-007` khó hơn (nhiều câu nhiều bước, có HA và kubeadm upgrade).
> **Tuân theo:** `docs/cka-exam-blueprint.md` (format, tỉ trọng ±3, mã năng lực, quy tắc câu phá hoại, mẫu bảng mục 4),
> `docs/how-to-add-new-labs.md` (schema KIND, `ckx-node`, quy ước script, checklist kiểm chứng), `AGENTS.md`.
> **Ghi chú:** các đường dẫn `.spike/...` là log nội bộ, không commit.

Nguồn đã đọc để lập plan: blueprint, `how-to-add-new-labs.md`, `cka-kind-multicluster-plan.md` (Hợp đồng Phase 1,
Kết quả, Việc tương lai), toàn bộ `facilitator/assets/exams/cka/005/`, `git show ecfea41`/`a9fd809`,
`kind-cluster/scripts/env-setup-kind`, `kind-cluster/templates/kind-cluster.yaml.tmpl`, `kind-cluster/addons/`,
`kind-cluster/Dockerfile`, `kind-cluster/entrypoint.sh`, `kind-cluster/scripts/env-cleanup`, `jumphost/Dockerfile`,
`jumphost/scripts/ckx-node`, `jumphost/scripts/prepare-exam-env.sh`, `facilitator/src/services/examService.js`
(`validateExamConfig`), `jumphostService.js` (chấm tuần tự từng verification), `labs.json`, `docker-compose.yaml`.

---

## 0. Version và nguồn (đã tra, ngày 2026-12-21)

| Thành phần | Chọn | Nguồn / ngày phát hành | Ghi chú |
|---|---|---|---|
| Kubernetes của đề | v1.37.0 (giữ pin hiện tại) | kind v0.33.0 (26/08/2026) mặc định `kindest/node:v1.37.0@sha256:a1ed56cf…` | Không đổi |
| Bản "cũ" cho câu upgrade | **v1.36.4** | Release notes kind v0.33.0 (https://github.com/kubernetes-sigs/kind/releases/tag/v0.33.0): `kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed` | Image dựng sẵn cho đúng kind v0.33.0, phát hành > 7 ngày |
| Đích upgrade | **v1.36.4 → v1.37.0** | https://kubernetes.io/releases/ : 1.38.0 phát hành **2026-12-16** (mới 5 ngày, **không dùng**); 1.37 mới nhất 1.37.4 (2026-12-08) | Dùng v1.37.0 vì khớp image/binary đã pin; không preload v1.38 |
| Image control plane sau upgrade | `registry.k8s.io/kube-{apiserver,controller-manager,scheduler,proxy}:v1.37.0`, `etcd:3.7.0-0`, `coredns/coredns:v1.14.6`, `pause:3.10.2` | `cmd/kubeadm/app/constants/constants.go` tag v1.37.0: `DefaultEtcdVersion = "3.7.0-0"`, `CoreDNSVersion = "v1.14.6"`, `PauseVersion = "3.10.2"` (v1.36.4: etcd `3.6.8-0`, CoreDNS `v1.14.2`) | Upgrade sẽ nâng etcd 3.6.8 → 3.7.0; phải prefetch qua mirror |
| Load balancer của cluster HA trong kind | `docker.io/envoyproxy/envoy:v1.36.2` (digest index `sha256:4972515dd9a069b44beb43cebba7851596e72a8c61cd7a7c33d8f48efc5280ba`, đẩy lên Docker Hub 2025-10-17) | kind v0.33.0 `pkg/cluster/internal/loadbalancer/const.go`; `config.go` cho thấy Envoy có **health check `/healthz` mỗi 2 s, unhealthy sau 2 lần** | dockerd trong dind pull (không qua containerd mirror) → phải `docker pull` trong entrypoint |
| Image curl cho validator HTTPS | `curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c` | Docker Hub, cập nhật 2026-12-09 (12 ngày) | Thêm vào `images.txt` |

Mọi image mới (kể cả workload) phải pin và thêm vào `kind-cluster/addons/images.txt` (trừ image do dockerd pull:
`kindest/node:v1.36.4`, `envoyproxy/envoy:v1.36.2`, hai image này pull trong `entrypoint.sh`).

---

## 1. Ma trận phủ năng lực và điểm theo domain

### 1.1 Ma trận 27 mã × 3 đề (số = câu hỏi)

| Mã | Năng lực | cka-005 | cka-006 | cka-007 |
|---|---|---|---|---|
| STO-1 | StorageClass, dynamic provisioning | Q17 | **Q17** | **Q16** |
| STO-2 | Volume type, access mode, reclaim policy | Q17 | **Q16** | **Q16** |
| STO-3 | PV/PVC | Q17 | **Q16** | **Q17** |
| TS-1 | Troubleshoot cluster/node | Q1 | Q1 | Q1 |
| TS-2 | Troubleshoot cluster components | Q2, Q3 | Q2 | Q2 |
| TS-3 | Monitor resource usage | Q4 | Q3 | Q3 |
| TS-4 | Container output streams | Q5 | Q4 | Q4 |
| TS-5 | Services and networking | Q6 | Q5 | Q5 |
| WL-1 | Rolling update, rollback | Q3, Q16 | Q14 | Q13 |
| WL-2 | ConfigMap, Secret | Q5, Q17 | **Q14** | **Q14** |
| WL-3 | Autoscaling | Q16 | – | Q3 |
| WL-4 | Self-healing primitives | – | **Q4, Q9, Q15** | **Q15** |
| WL-5 | Admission, scheduling | Q2, Q17 | Q15 | Q14 |
| CA-1 | RBAC | Q8 | Q7 | Q8 |
| CA-2 | Chuẩn bị hạ tầng | – | **Q6** | – |
| CA-3 | kubeadm create/manage | – | **Q6, Q10** | **Q6** |
| CA-4 | Lifecycle | Q7 (etcd) | **Q9 (drain)** | **Q6 (upgrade), Q7** |
| CA-5 | HA control plane | – | **Q10** | **Q2, Q7** |
| CA-6 | Helm, Kustomize | Q9 | Q8 | Q9 |
| CA-7 | CNI/CSI/CRI | Q11 | Q1 (CRI) | – |
| CA-8 | CRD, operator | Q10 | Q8 | Q9 |
| SN-1 | Pod connectivity | Q11 | Q13 | Q5 |
| SN-2 | NetworkPolicy | Q12 | Q13 (egress) | Q11 (ingress+egress, endPort) |
| SN-3 | ClusterIP/NodePort/LB, endpoints | Q6, Q14 | Q12 (LB + EndpointSlice) | Q5 |
| SN-4 | Gateway API | Q13 | Q11 (weight, header) | Q10 (TLS, redirect) |
| SN-5 | Ingress | Q14 | – | Q10 (migrate Ingress → Gateway) |
| SN-6 | CoreDNS | Q15 | Q5 | Q12 |
| **Số mã phủ** | | 23/27 | **25/27** (thiếu WL-3, SN-5) | **25/27** (thiếu CA-2, CA-7) |

**Hợp 3 đề: 27/27.** Bốn mã cka-005 thiếu (WL-4, CA-2, CA-3, CA-5) đều có trong cka-006; WL-4, CA-3, CA-5 có lại trong cka-007.
CA-4 phần ngoài etcd: drain (cka-006 Q9) và kubeadm upgrade (cka-007 Q6). STO-1/2/3 và WL-2 có câu riêng ở cả hai đề.
Ghi chú: `assessment.json` của cka-005 chưa gắn mã ở đầu `concepts`; cột cka-005 lấy theo mục 5 của blueprint.

### 1.2 Điểm theo domain

| Domain | Khoảng cho phép | cka-006 | cka-007 |
|---|---|---|---|
| Troubleshooting | 27–33 | 30 (Q1 6, Q2 6, Q3 5, Q4 6, Q5 7) | 30 (Q1 6, Q2 7, Q3 6, Q4 5, Q5 6) |
| Cluster Architecture | 22–28 | 26 (Q6 7, Q7 5, Q8 5, Q9 5, Q10 4) | 26 (Q6 8, Q7 6, Q8 6, Q9 6) |
| Services & Networking | 17–23 | 18 (Q11 6, Q12 6, Q13 6) | 19 (Q10 7, Q11 6, Q12 6) |
| Workloads & Scheduling | 12–18 | 16 (Q14 8, Q15 8) | 15 (Q13 5, Q14 5, Q15 5) |
| Storage | 7–13 | 10 (Q16 5, Q17 5) | 10 (Q16 5, Q17 5) |
| **Tổng / số câu** | 100 / 15–20 | **100 / 17** | **100 / 17** |

Câu nhiều domain tính điểm vào domain chính (cột Domain trong bảng mục 3). Không câu nào > 8 điểm.

---

## 2. Topology và RAM

### 2.1 Cách ước tính RAM

Số đo có sẵn (peak `kind-cluster` khi warm-up): `kind-smoke` 5 node = **5,15 GiB**; `cka-005` 6 node = **5,72 GiB**
(cold) / 5,62 GiB (warm). Suy ra (ước lượng, **phải đo ở Phase 0**):
- nền (dockerd, 3 registry mirror) + `cka-c1` 1 CP + 2 worker + 4 addon ≈ **3,9 GiB**;
- control plane có Calico ≈ 0,75 GiB; worker có Calico ≈ 0,45 GiB; node không CNI ≈ 0,57 GiB (từ hiệu cka-005 − kind-smoke);
- control plane thứ 2, 3 của cluster HA ≈ 0,8 GiB/node (thêm etcd member, apiserver); LB Envoy ≈ 0,03 GiB;
- kubeadm upgrade: thêm ≈ 0,3 GiB tạm thời (pull image, static pod mới chạy song song).

### 2.2 cka-006 (3 cluster, 7 node, tất cả `kindest/node:v1.37.0`)

| Cluster | Node | CNI | Addon | Vai trò | RAM ước tính |
|---|---|---|---|---|---|
| `cka-c1` | 1 CP + 2 worker | calico | metrics-server, ingress-nginx, gateway-api, metallb | Workload chính. `cka-c1-worker2` bị taint `dedicated=payments:NoExecute` (Q9) | 3,9 (gồm nền) |
| `cka-c2` | 1 CP + 2 worker | calico | metrics-server | Phá hoại cấp node: kubelet worker (Q1), CoreDNS (Q5), join worker2 (Q6), upload-certs (Q10) | ≈ 1,7 |
| `cka-c3` | 1 CP | calico | – | Chỉ Q2 (kube-apiserver hỏng, mất API cả cluster) | ≈ 0,75 |
| **Tổng** | 7 node | | | | **≈ 6,4 GiB** (limit 10 GB) |

Config dự kiến (không cần field mới):

```json
"clusters": [
  { "name": "cka-c1", "workers": 2, "cni": "calico", "addons": ["metrics-server", "ingress-nginx", "gateway-api", "metallb"] },
  { "name": "cka-c2", "workers": 2, "cni": "calico", "addons": ["metrics-server"] },
  { "name": "cka-c3", "workers": 0, "cni": "calico" }
]
```

### 2.3 cka-007 (3 cluster, 9 node + 1 LB)

| Cluster | Node | Version | CNI | Addon | Vai trò | RAM ước tính |
|---|---|---|---|---|---|---|
| `cka-c1` | 1 CP + 2 worker | v1.37.0 | calico | 4 addon như trên | Workload chính | 3,9 (gồm nền) |
| `cka-c2` | 1 CP + 1 worker | **v1.36.4** | calico | – | Chỉ Q6 (kubeadm upgrade control plane) | ≈ 1,2 (+0,3 khi upgrade) |
| `cka-c3` | **3 CP** + 1 worker + LB `cka-c3-external-load-balancer` | v1.37.0 | calico | – | HA, phá hoại: kubelet worker (Q1), apiserver trên CP2 (Q2), kube-proxy (Q5), etcd member (Q7) | ≈ 2,9 |
| **Tổng** | | | | | | **≈ 8,3 GiB** (limit 10 GB, sát ngưỡng) |

Config dự kiến (field mới `version`, `controlPlanes`, `upgradeTarget`, xem mục 4):

```json
"clusters": [
  { "name": "cka-c1", "workers": 2, "cni": "calico", "addons": ["metrics-server", "ingress-nginx", "gateway-api", "metallb"] },
  { "name": "cka-c2", "workers": 1, "cni": "calico", "version": "v1.36.4", "upgradeTarget": "v1.37.0" },
  { "name": "cka-c3", "workers": 1, "cni": "calico", "controlPlanes": 3 }
]
```

RAM chỉ bị dùng trong lúc thi: cluster tạo khi bắt đầu đề và bị xoá khi terminate. Limit 10 GB là trần của container.
Ngưỡng (Phase 0, spike S1): peak **≤ 8,5 GiB** → giữ trần 10 GB; **> 8,5 GiB** → nâng trần lên 12 GB (mục 7, điểm 3).

Vì sao cụm HA đủ an toàn cho câu "apiserver hỏng" (Q2 cka-007): LB của kind v0.33.0 là Envoy có health check `/healthz`
(2 s, 2 lần lỗi là loại backend), nên khi apiserver trên CP2 chết, kubectl qua LB vẫn chạy và các câu khác trên `cka-c3`
không bị ảnh hưởng. Blueprint chỉ bắt cluster riêng khi lỗi làm **mất API cả cluster**; ở đây API vẫn còn. Cần spike S2 xác nhận.

### 2.4 Tên host, SSH

Cả hai đề dùng `cka-c1..c3`, nên alias cluster hardcode trong `jumphost/Dockerfile` vẫn dùng được, **không bắt buộc**
alias SSH động. Chỉ cần sửa pattern node `cka-*-control-plane` → `cka-*-control-plane*` để `ssh cka-c3-control-plane2/3`
hoạt động (mục 4, I-5). Alias động vẫn để ở "Việc tương lai" (quyết định ở mục 7, điểm 7).

---

## 3. Bảng câu hỏi

Quy ước chung cho mọi câu (implementer phải theo):
- Câu hỏi mở đầu bằng `Solve this question on cluster cka-cX (ssh <host>).`; `context` và `machineHostname` = cluster.
- `concepts` bắt đầu bằng mã năng lực (cột 3), sau đó là khái niệm tự do.
- File kết quả: `/home/candidate/exam/<N>/...`. Image chỉ dùng `nginx:1.25`, `nginx:1.27`, `busybox:1.36`,
  `registry.k8s.io/pause:3.10`, `curlimages/curl:8.24.0@sha256:7e44…`.
- Setup idempotent: lưu bản gốc vào `/etc/kubernetes/.ckx-orig/` (như cka-005 Q2/Q3/Q7), xoá rồi tạo lại tài nguyên.
- Validator: kiểm tra rẻ trước (flag, object tồn tại), rồi mới chờ có giới hạn; check âm luôn đi kèm check dương.
- Cột "Chấm": `sN (điểm)`; tổng điểm các bước = điểm câu.

### 3.1 cka-006 — CKA Mock Exam 2 (độ khó ≈ cka-005)

| # | Cluster / host | Mã năng lực | Domain | Điểm | Setup (lỗi hoặc trạng thái ban đầu) | Yêu cầu thí sinh | Các bước chấm (hành vi) | Rủi ro |
|---|---|---|---|---|---|---|---|---|
| 1 | cka-c2 / `ssh cka-c2-worker` | TS-1, CA-7 | TS | 6 | Backup kubelet config; đổi container runtime endpoint của kubelet thành `unix:///run/containerd/containerd-ckx.sock` (trong `/var/lib/kubelet/config.yaml` hoặc `kubeadm-flags.env`, vị trí chốt ở spike S6); restart kubelet; chờ node NotReady (vòng lặp như cka-005 Q1) | Node `cka-c2-worker` NotReady. Tìm nguyên nhân bằng log của node, sửa để kubelet active, enabled và node Ready. Không đổi cấu hình kubelet khác | s1 (2) endpoint = `unix:///run/containerd/containerd.sock` (ckx-node, rẻ); s2 (1) kubelet active + enabled; s3 (3) node Ready giữ 30 s và pod pause ghim vào worker Ready | Nếu flag ghi đè config thì lỗi đặt sai file không có tác dụng → S6 chốt file. Node còn Ready ~40 s sau khi kubelet chết → setup phải chờ NotReady. Khác cka-005 Q1 (kubelet bị stop/disable) |
| 2 | cka-c3 / `ssh cka-c3-control-plane` | TS-2 | TS | 6 | Backup manifest; đổi `--etcd-servers=https://127.0.0.1:2379` → `https://127.0.0.1:2380` (cổng peer) trong `kube-apiserver.yaml`; chờ API không trả lời. Re-run setup chỉ dùng `ckx-node` (API có thể đang chết) | `kubectl` tới cka-c3 lỗi. Khôi phục API server, không sửa etcd. Sau đó tạo ConfigMap `api-restored` (namespace `default`, `status=ok`) | s1 (2) flag về 2379 (ckx-node grep, rẻ); s2 (2) `kubectl --request-timeout=5s get --raw /readyz` = ok và pod apiserver Ready giữ 30 s; s3 (2) ConfigMap `api-restored` có `status=ok` | Cần xác nhận apiserver thật sự không lên với cổng 2380 (S6); dự phòng: sai `--etcd-certfile`. Khác cka-005 (scheduler, controller-manager) |
| 3 | cka-c1 / `ssh cka-c1` | TS-3 | TS | 5 | 2 namespace `metrics-a`, `metrics-b`; 4 pod label `team=analytics`, mỗi pod 2–3 container; container `cruncher` trong `metrics-b/etl-2` giữ ~180Mi; container `spinner` trong `metrics-a/report-1` ăn CPU; các container khác < 40Mi | Dùng metrics: ghi `<namespace>/<pod>/<container>` của container tốn memory nhất trong các pod `team=analytics` (mọi namespace) vào `top-memory.txt`; ghi `<namespace>/<pod>` của pod tốn CPU nhất vào `top-cpu.txt` | s1 (3) `top-memory.txt` khớp và vẫn là top theo `kubectl top pod --containers -A` lúc chấm; s2 (2) `top-cpu.txt` khớp | Metrics trễ ~60 s: setup tạo chênh lệch lớn. Khác cka-005 Q4: cấp container và all-namespaces |
| 4 | cka-c1 / `ssh cka-c1` | TS-4, WL-4 | TS | 6 | Deployment `ledger-app` (ns `logging-lab`, 1 replica, busybox) ghi log có số thứ tự, INFO/ERROR vào `/var/log/app/app.log` trên emptyDir `logs`, không ghi stdout | (a) Thêm **native sidecar** `log-shipper` (init container, `restartPolicy: Always`, `busybox:1.36`) stream file log ra stdout, dùng chung volume `logs`; không đổi container app. (b) Ghi mọi dòng chứa `ERROR` lấy từ output của `log-shipper` vào `errors.txt` | s1 (2) spec: initContainer `log-shipper` có `restartPolicy: Always`, image đúng, mount `logs`, container app giữ nguyên; s2 (2) pod Ready và `kubectl logs -c log-shipper --tail=20` có dòng sinh trong 30 s gần nhất; s3 (2) `errors.txt` ≥ 3 dòng, mọi dòng chứa ERROR và có trong log | Thí sinh dùng sidecar thường (containers[]) → s1 FAIL, đúng ý đồ. Khác cka-005 Q5 (log `--previous` crashloop) |
| 5 | cka-c2 / `ssh cka-c2` | TS-5, SN-6 | TS | 7 | Scale `coredns` về 0; đổi selector Service `kube-dns` thành `k8s-app: core-dns`; Deployment `dns-client` (ns `dns-lab`) log lỗi nslookup; Service `web` trong `dns-lab` | Pod trong cka-c2 không phân giải tên. Khôi phục DNS: CoreDNS 2 replica Ready, Service `kube-dns` hoạt động, pod phân giải được `kubernetes.default.svc.cluster.local` và `web.dns-lab.svc.cluster.local`. Không xoá/tạo lại Service `kube-dns` | s1 (2) `coredns` readyReplicas ≥ 2 (rẻ); s2 (2) Service `kube-dns` cùng uid, selector `k8s-app=kube-dns`, EndpointSlice có ≥ 2 endpoint ready cổng 53; s3 (3) pod test (toleration + nodeSelector control-plane) resolve cả hai tên | Q1 làm worker NotReady: pod test và CoreDNS phải chạy được trên CP → validator ghim CP. Khác cka-005 Q15 (forward zone) và cka-004 Q17 cũ |
| 6 | cka-c2 / `ssh cka-c2-control-plane`, `ssh cka-c2-worker2` | CA-2, CA-3 | CA | 7 | Trên worker2: `kubeadm reset -f`, xoá node object, xoá `/etc/sysctl.d/*k8s*`, `sysctl net.ipv4.ip_forward=0` (thêm `net.bridge.bridge-nf-call-iptables=0` nếu S4 xác nhận theo netns). Trên CP: xoá mọi bootstrap token | Node `cka-c2-worker2` phải join lại cka-c2 làm worker. Chuẩn bị node: kernel param lưu bền trong `/etc/sysctl.d/k8s.conf` và áp dụng ngay; trên CP tạo bootstrap token TTL 2h và in lệnh join; join node; node Ready. Được phép bỏ qua các preflight check do S4 liệt kê (ghi rõ tên trong đề) | s1 (2) `sysctl -n` = 1 và giá trị nằm trong file `/etc/sysctl.d/` (ckx-node); s2 (1) có bootstrap token tạo sau setup, hết hạn ≤ 2h05m; s3 (4) node `cka-c2-worker2` Ready, kubelet v1.37.0, pod ghim vào worker2 Ready (chứng minh ip_forward thật) | **Cần spike S4**: reset/join thủ công trong container kind, preflight nào fail, có cần `--ignore-preflight-errors`, kubelet thiếu arg riêng của kind. Re-run setup phải reset lại được node đã join |
| 7 | cka-c1 / `ssh cka-c1` | CA-1 | CA | 5 | Namespace `dev-team`; `anna.key`, `anna.csr` (CN=anna, O=dev) trong `/home/candidate/exam/7/`; xoá CSR/binding cũ | Tạo CSR `anna` (signer `kubernetes.io/kube-apiserver-client`, usage client auth, `expirationSeconds: 86400`), approve, lưu cert `anna.crt`; Role `pod-reader` (get/list/watch pods, get pods/log) trong `dev-team`, RoleBinding cho user `anna`; kubeconfig `anna.kubeconfig` (context `anna@cka-c1`, cert nhúng, server `https://k8s-api-server:6443`) | s1 (1) CSR Approved + có certificate, signer đúng; s2 (2) `kubectl --kubeconfig anna.kubeconfig -n dev-team get pods` thành công (xác thực thật); s3 (2) `auth can-i --as anna`: delete pods = no, list secrets = no, list pods ở `default` = no | Check âm PASS khi chưa giải → ghép cặp với s2. Khác cka-005 Q8 (ServiceAccount) |
| 8 | cka-c1 / `ssh cka-c1` | CA-6, CA-8 | CA | 5 | Chart vendored `widget-operator-0.1.0.tgz`, `-0.2.0.tgz` (bản 0.2.0 có `crds/gadgets.ops.ckx.io` label `app.kubernetes.io/part-of=widget-operator`; "operator" là Deployment `nginx:1.27`); setup cài release `widgets` 0.1.0 trong ns `operators` với `logLevel=debug` | Upgrade release `widgets` lên chart 0.2.0, giữ giá trị đang dùng, thêm `watchNamespace=apps`; đảm bảo CRD của chart có trên cluster; tạo Gadget `g1` ns `apps`, `spec.size: 2` | s1 (2) release revision ≥ 2, chart 0.2.0, values có `logLevel=debug` và `watchNamespace=apps`, operator Ready; s2 (2) CRD `gadgets.ops.ckx.io` Established, đúng label; s3 (1) CR `g1` có `spec.size=2` | Điểm học: `helm upgrade` không cài CRD mới trong `crds/` → phải `helm show crds | kubectl apply`. Gỡ rồi cài lại → revision 1 → s1 FAIL (đề ghi rõ "upgrade"). Helm trên jumphost không pin version (mục 7) |
| 9 | cka-c1 / `ssh cka-c1` | CA-4, WL-4 | CA | 5 | Taint `cka-c1-worker2` `dedicated=payments:NoExecute` (đuổi pod không tolerate ngay khi setup); Deployment `payments` (ns `payments`, 2 replica, tolerate taint, *preferred* affinity về worker2); PDB `payments-pdb` `minAvailable: 2` → drain bị chặn | Đưa `cka-c1-worker2` vào bảo trì: drain (bỏ qua DaemonSet), để ở trạng thái unschedulable. Không xoá/sửa PDB; luôn có ≥ 2 pod `payments` available | s1 (2) node unschedulable và không còn pod không thuộc DaemonSet trên worker2 (rẻ); s2 (2) PDB cùng uid, spec không đổi, `payments` có ≥ 2 pod Ready ở node khác; s3 (1) `status.currentHealthy` ≥ 2 | `--disable-eviction` bỏ qua PDB mà không phát hiện được. **Ràng buộc độc lập:** không câu c1 nào khác cần worker2; taint NoExecute giữ worker2 chỉ cho `payments` và DaemonSet |
| 10 | cka-c2 / `ssh cka-c2-control-plane` | CA-5, CA-3 | CA | 4 | Xoá Secret `kube-system/kubeadm-certs`, xoá file đáp án | Chuẩn bị thêm một control-plane node: upload chứng chỉ control plane với certificate key mới; ghi lệnh join đầy đủ cho control-plane node (token, CA hash, `--control-plane`, `--certificate-key`) vào `/home/candidate/exam/10/cp-join.sh` | s1 (1) Secret `kubeadm-certs` tồn tại, tạo sau setup; s2 (2) file có `kubeadm join cka-c2-control-plane:6443`, token đang tồn tại, hash = sha256 của CA cka-c2, `--control-plane`, key 64 hex; s3 (1) key giải mã được `kubeadm-certs` (S5: `kubeadm join phase control-plane-prepare download-certs` trong container tạm); nếu S5 không khả thi thì s3 chỉ kiểm định dạng | Nếu S5 không khả thi thì key sai vẫn có thể PASS (chấm một phần). Độc lập với Q6: Q6 không chấm token còn tồn tại; setup Q10 không xoá token |
| 11 | cka-c1 / `ssh cka-c1` | SN-4 | SN | 6 | Ns `canary-lab`: Service `shop-v1`, `shop-v2` (busybox httpd trả `v1`/`v2`), Gateway `shop-gw` (class `envoy`, listener `http` cổng 80) | Tạo HTTPRoute `shop-route` gắn `shop-gw`, hostname `shop.ckx.local`: request có header `x-canary: true` → 100% `shop-v2`; còn lại chia 80/20 `shop-v1`/`shop-v2` | s1 (1) HTTPRoute Accepted + ResolvedRefs; s2 (2) 10/10 request có header → `v2`; s3 (3) spec weight 80/20 và 40 request không header: `v1` 24–39 lần, `v2` ≥ 1 lần; host khác → 404 | Kiểm tra theo xác suất: dung sai rộng + kiểm spec. Khác cka-005 Q13 (path + rewrite) |
| 12 | cka-c1 / `ssh cka-c1` | SN-3 | SN | 6 | Pod `legacy-backend` (ns `legacy-host`, ghim control plane bằng toleration, cổng 8080 trả `legacy`), IP ghi vào `backend-ip.txt`; Deployment `storefront` (ns `lb-lab`) | (a) Service `legacy-api` (ns `lb-lab`, cổng 80, **không selector**) và EndpointSlice `legacy-api-1` trỏ tới IP đó cổng 8080. (b) Service `storefront-lb` type LoadBalancer cổng 80; ghi EXTERNAL-IP vào `lb-ip.txt` | s1 (3) Service không có selector, EndpointSlice có label `kubernetes.io/service-name=legacy-api`, curl `legacy-api.lb-lab` từ pod trả `legacy`; s2 (3) `storefront-lb` có IP từ MetalLB, file khớp, curl IP từ pod trả 200 | Re-run setup tạo lại pod → IP đổi → EndpointSlice cũ hỏng (chấp nhận được, chỉ áp dụng trước khi giải) |
| 13 | cka-c1 / `ssh cka-c1` | SN-2, SN-1 | SN | 6 | Ns `secure-app` (pod `app=api`), ns `db` (`app=postgres`, `nc` nghe 5432 và 8080), ns `web-ext` (nginx `app=web`); chưa có policy | NetworkPolicy `api-egress` trong `secure-app` chọn `app=api`: chỉ cho egress tới `app=postgres` ở ns `db` TCP 5432 và DNS tới `kube-dns` (UDP/TCP 53); chặn egress khác; không ảnh hưởng ingress | s1 (2) từ pod `app=api` tạm: kết nối `db` 5432 OK và DNS resolve OK; s2 (2) tới `web-ext` 80 bị chặn và policy `api-egress` tồn tại; s3 (2) tới `db` 8080 bị chặn và ingress từ `web-ext` vào api vẫn được | Check âm PASS khi chưa giải → s2/s3 bắt buộc policy tồn tại. Pod mới thăm dò trước khi Calico áp policy → retry có giới hạn. Khác cka-005 Q12 (ingress) |
| 14 | cka-c1 / `ssh cka-c1` | WL-1, WL-2 | WL | 8 | Deployment `profile` (ns `config-lab`, 3 replica, maxUnavailable 0) có lịch sử: rev1 `nginx:1.25` "v1 initial", rev2 `nginx:1.27` "v2 stable", rev3 thêm env `DEBUG=true` "v3 debug", rev4 image không tồn tại "v4 hotfix" (pod mới ImagePullBackOff); file `app.properties` | (1) Rollback về revision có change-cause `v2 stable` (tìm bằng rollout history). (2) Tạo ConfigMap `profile-config` từ file (key `app.properties`), Secret `profile-db` (`DB_PASSWORD=S3cr3t!`); mount ConfigMap read-only tại `/etc/profile`, đưa key Secret vào env `DB_PASSWORD`. (3) Đặt change-cause `v5 config` cho revision cuối; 3 replica Ready | s1 (3) template `nginx:1.27`, không có env `DEBUG` (chứng minh về rev2, không phải rev3), rollout hoàn tất; s2 (3) exec: nội dung `/etc/profile/app.properties` khớp, `DB_PASSWORD` từ `secretKeyRef`, mount readOnly; s3 (2) annotation `kubernetes.io/change-cause=v5 config` và có trong history | Chấm theo trạng thái cuối (thí sinh sửa tay thay vì undo vẫn đạt nếu đúng trạng thái, như đề thật) |
| 15 | cka-c1 / `ssh cka-c1` | WL-4, WL-5 | WL | 8 | Ns `ha-app`, Deployment `ledger` (2 replica, busybox: ngủ 30 s rồi chạy httpd :8080 có `/healthz`); livenessProbe `initialDelaySeconds: 5`, `failureThreshold: 2` → CrashLoop | (1) Thêm startupProbe httpGet `/healthz` :8080 `periodSeconds: 5`, `failureThreshold: 12`; giữ livenessProbe; thêm readinessProbe httpGet `/healthz`. (2) PriorityClass `ledger-critical` value 100000, `PreemptLowerPriority`, không global default; dùng cho pod. (3) requests cpu 50m / memory 32Mi, limit memory 64Mi. Pod Ready, không restart | s1 (3) 3 probe đúng thông số; s2 (2) PriorityClass đúng và pod có `priority: 100000`; s3 (3) 2 pod Ready, restartCount không đổi trong 40 s, resources đúng | Chờ 40 s chỉ sau khi s1/s2 rẻ đã đạt (fail fast) |
| 16 | cka-c1 / `ssh cka-c1` | STO-3, STO-2 | STO | 5 | PV `archive-pv` (local volume `/mnt/archive` trên `cka-c1-worker`, có `report.txt` chứa marker, `Retain`, RWO, storageClassName `manual`), bind với PVC cũ rồi xoá PVC → PV `Released` còn `claimRef`; lưu uid PV vào ConfigMap `kube-system/ckx-q16` | Tạo PVC `archive-claim` (ns `storage-lab`, `manual`, RWO, 1Gi) bind vào `archive-pv`, không xoá/tạo lại PV, giữ dữ liệu; pod `archive-reader` mount tại `/archive` | s1 (3) PVC Bound vào `archive-pv`, uid PV không đổi, reclaimPolicy vẫn Retain; s2 (2) pod Ready và đọc được marker trong `/archive/report.txt` | Thí sinh xoá/tạo lại PV → uid khác → FAIL (đề ghi rõ). Khác cka-005 Q17 |
| 17 | cka-c1 / `ssh cka-c1` | STO-1 | STO | 5 | `standard` là default; chưa có `local-fast` | Tạo StorageClass `local-fast` (`rancher.io/local-path`, `WaitForFirstConsumer`, `Delete`, `allowVolumeExpansion: true`) và đặt nó là default **duy nhất**; tạo PVC `scratch` (ns `sc-lab`, RWO, 64Mi) **không** khai báo storageClassName và pod `scratch-user` dùng nó | s1 (2) SC đúng thông số, chỉ một default; s2 (2) PVC `scratch` có `storageClassName=local-fast` và Bound; s3 (1) pod Ready, mount đúng | **Ràng buộc độc lập:** mọi PVC khác trong cka-006 phải khai báo storageClassName tường minh. Re-run setup trả default về `standard`, xoá `local-fast` |

Thời gian ước tính (phút): 6, 7, 4, 7, 7, 12, 8, 7, 6, 5, 7, 7, 7, 8, 8, 6, 4 → **≈ 116 phút**.

### 3.2 cka-007 — CKA Mock Exam 3 (khó hơn)

| # | Cluster / host | Mã năng lực | Domain | Điểm | Setup (lỗi hoặc trạng thái ban đầu) | Yêu cầu thí sinh | Các bước chấm (hành vi) | Rủi ro |
|---|---|---|---|---|---|---|---|---|
| 1 | cka-c3 / `ssh cka-c3-worker` | TS-1 | TS | 6 | Backup `/etc/kubernetes/kubelet.conf`; đổi `server:` thành `https://cka-c3-external-load-balancer:16443`; restart kubelet; chờ NotReady | Node `cka-c3-worker` NotReady. Sửa để node Ready. Không join lại node, không cấp lại chứng chỉ | s1 (2) `server` trong kubelet.conf = endpoint của các node khác (LB :6443) và fingerprint client cert không đổi; s2 (4) node Ready giữ 30 s | Join lại/cấp cert mới → s1 FAIL (đề cấm). Cần S6 xác nhận kubelet.conf của worker HA trỏ LB. Khác cka-005 Q1 và cka-006 Q1 |
| 2 | cka-c3 / `ssh cka-c3-control-plane2` | TS-2, CA-5 | TS | 7 | Backup manifest; làm `kube-apiserver.yaml` trên CP2 **không parse được** (chèn tab/sai thụt lề) → kubelet bỏ static pod, mirror pod biến mất; API qua LB vẫn chạy nhờ CP1/CP3 | "Một trong ba API server của cụm HA không chạy": tìm node, sửa. Ghi control-plane endpoint (`host:port` theo kubeadm) vào `endpoint.txt` | s1 (1) `endpoint.txt` = `controlPlaneEndpoint` trong ConfigMap `kubeadm-config`; s2 (2) có mirror pod `kube-apiserver-cka-c3-control-plane2` (rẻ); s3 (4) trên CP2 `curl -sk https://127.0.0.1:6443/readyz` = ok, mirror pod Ready giữ 30 s, các flag chính khớp bản gốc | Chẩn đoán qua `journalctl -u kubelet`, không qua `crictl logs` (khác cka-006 Q2). Cần S2 (LB loại backend chết). Thí sinh sinh lại manifest bằng `kubeadm init phase control-plane` vẫn đạt nếu flag chính đúng |
| 3 | cka-c1 / `ssh cka-c1` | TS-3, WL-3 | TS | 6 | Ns `hpa-lab`: Deployment `search` (`nginx:1.27`, không có resources), HPA v2 `search` CPU 50%, min 2 max 5 → `<unknown>`, FailedGetResourceMetric | Làm HPA chạy: thêm requests cpu 100m / memory 64Mi (không đổi image); thêm metric memory `averageValue: 100Mi`; `behavior.scaleUp`: tối đa 2 pod mỗi 60 s; HPA phải `ScalingActive=True` | s1 (2) requests đúng; s2 (2) spec HPA: CPU 50%, memory 100Mi, policy scaleUp `Pods 2 / 60s`; s3 (2) `ScalingActive=True` và `status.currentMetrics` có cpu | Metrics trễ: chờ ≤ 90 s sau khi s1/s2 đạt. Khác cka-005 Q16 (tạo HPA mới) |
| 4 | cka-c1 / `ssh cka-c1` | TS-4 | TS | 5 | Ns `ingest-lab`: 3 pod `ingest-a/b/c` (label `app=ingest`), container `parser` ghi INFO/ERROR kèm tên pod; container `uploader` của **riêng** `ingest-b` in `upload failed: token expired (attempt N)` rồi exit 1 | (a) Ghi log của **instance trước** của container đang restart vào `uploader-previous.log`. (b) Ghi mọi dòng ERROR của container `parser` trong mọi pod `app=ingest` trong 5 phút gần nhất, mỗi dòng có tiền tố pod/container (dạng `--prefix`), vào `parser-errors.txt` | s1 (2) mọi dòng của file có `ingest-b` và `upload failed`, attempt nhỏ hơn số restart hiện tại; s2 (3) mỗi pod có ≥ 1 dòng, mọi dòng bắt đầu `[pod/ingest-` và chứa ERROR, là tập con của log `parser` | Log thay đổi liên tục: chấm tập con và định dạng, không so khớp tuyệt đối |
| 5 | cka-c3 / `ssh cka-c3` | TS-5, SN-1, SN-3 | TS | 6 | Patch DaemonSet `kube-proxy`: `--config=/var/lib/kube-proxy/config.conf` → `.../kube-proxy.conf` → CrashLoop; **sau đó** tạo ns `svc-lab`, Deployment + Service `orders` (ClusterIP và NodePort 30090) → không có rule | Service `orders` không truy cập được qua ClusterIP và NodePort 30090 dù pod Ready. Sửa nguyên nhân gốc, không sửa Service/Deployment `orders` | s1 (2) arg `--config` đúng file trong ConfigMap và pod kube-proxy Ready trên 3 control plane (rẻ: kiểm arg trước); s2 (2) curl ClusterIP từ pod (ghim CP) trả 200; s3 (2) curl `localhost:30090` trên một CP node (ckx-node) trả 200 | Q1 làm worker NotReady → validator chỉ dùng control plane. Rule iptables cũ còn tồn tại nên Service phải được tạo sau khi kube-proxy hỏng |
| 6 | cka-c2 / `ssh cka-c2-control-plane` | CA-4, CA-3 | CA | 8 | Cluster v1.36.4 (CP + 1 worker); Deployment `web` 2 replica; v1.37.0 được chuẩn bị sẵn trên node theo phương án A: binary trong `/opt/k8s-v1.37.0/` (mục 4, I-3); image v1.37.0 có trong mirror | Upgrade **control plane** `cka-c2-control-plane` từ v1.36.4 lên đúng v1.37.0: drain (bỏ qua DaemonSet), nâng kubeadm, `upgrade plan/apply`, nâng kubelet và kubectl, restart kubelet, uncordon. **Không** upgrade worker | s1 (2) `kubeadm-config` `kubernetesVersion: v1.37.0` và image apiserver/controller-manager/scheduler `v1.37.0` (rẻ); s2 (3) kubeletVersion của CP = v1.37.0, `kubeadm version` và `kubectl version --client` trên node = v1.37.0; s3 (2) CP Ready và schedulable; s4 (1) worker vẫn v1.36.4 Ready, `web` Available | **Cần spike S3.** `kubeadm upgrade apply` mất vài phút (nâng cả etcd 3.6.8 → 3.7.0). Setup không thể hạ version: re-run setup trước khi giải thì vô hại; sau khi giải phải tạo đề mới |
| 7 | cka-c3 / `ssh cka-c3-control-plane` | CA-5, CA-4 | CA | 6 | Từ CP1: `etcdctl member add ckx-stale --learner --peer-urls=https://172.31.255.254:2380` (peer không tồn tại); re-run xoá member cũ rồi thêm lại | Cụm etcd HA có một member thừa không gắn với node nào. Xoá nó, xác nhận 3 member còn lại healthy. Ghi member list (ID hex, tên) vào `members.txt` và tên leader hiện tại vào `leader.txt` | s1 (2) member list đúng 3 member `cka-c3-control-plane{,2,3}` (rẻ); s2 (2) `endpoint health --cluster` 3/3 healthy; s3 (2) `members.txt` có đúng 3 ID; `leader.txt` là một member và khớp leader lúc chấm | **Cần spike S7** (learner chưa start không làm hỏng quorum, xoá được). Leader có thể đổi → điểm `leader.txt` nhỏ. Khác cka-005 Q7 (snapshot/restore) |
| 8 | cka-c1 / `ssh cka-c1` | CA-1 | CA | 6 | Ns `ci`: ConfigMap `app-config`, `other-config` | ServiceAccount `deployer`; Role `config-updater` chỉ get/update/patch ConfigMap `app-config` (`resourceNames`); RoleBinding; Secret `deployer-token` type `kubernetes.io/service-account-token`; kubeconfig `deployer.kubeconfig` dùng token đó (server `https://k8s-api-server:6443`, CA nhúng) | s1 (2) dùng kubeconfig đó patch annotation vô hại vào `app-config` thành công; s2 (2) cùng kubeconfig: get `other-config` bị từ chối, delete `app-config` bị từ chối; s3 (2) Secret có token, kubeconfig dùng token (không dùng client cert) | Check âm ghép cặp với s1. Khác cka-005 Q8 và cka-006 Q7 (CSR) |
| 9 | cka-c1 / `ssh cka-c1` | CA-6, CA-8 | CA | 6 | Chart vendored `backup-operator-1.2.0.tgz` (`crds/` BackupPolicy có openAPI schema: `schedule` string bắt buộc, `retention.days` int 1–30), `values-prod.yaml` | Cài release `backup` (ns `backup-system`, tạo ns) bằng `values-prod.yaml` và `replicaCount=2`; tạo BackupPolicy `nightly` (ns `apps`) chạy 02:00 hằng ngày, giữ 7 ngày (tên field tự tra bằng `kubectl explain`) | s1 (2) release deployed, values gồm giá trị file và `replicaCount=2`, operator 2 pod Ready; s2 (2) CRD Established (do Helm cài từ `crds/`); s3 (2) CR `nightly` có `schedule="0 2 * * *"`, `retention.days=7` | Khác cka-006 Q8 (upgrade, CRD không tự cài) và cka-005 Q9/Q10 |
| 10 | cka-c1 / `ssh cka-c1` | SN-4, SN-5 | SN | 7 | Ns `web-migrate`: Service `app` (`/`) và `api` (`/api`); Secret TLS `shop-tls` (SAN `shop.ckx.local`, CA ở `/home/candidate/exam/10/ca.crt`); Ingress `shop` (class `nginx`, TLS, 2 path) đang chạy | Chuyển sang Gateway API: Gateway `shop-gw` (class `envoy`) listener HTTPS 443 hostname `shop.ckx.local` terminate TLS bằng `shop-tls`, listener HTTP 80 redirect 301 sang https; HTTPRoute tương đương 2 path; xoá Ingress `shop` | s1 (1) Ingress đã xoá, Gateway Programmed; s2 (4) pod curl `--cacert ca.crt --resolve shop.ckx.local:443:<gw-ip>`: `/` → body `app`, `/api` → body `api`; s3 (2) http → 301 `Location: https://shop.ckx.local/` | Cần image curl. Theo hướng ingress-nginx đã ngừng bảo trì. Khác cka-005 Q13/Q14 |
| 11 | cka-c1 / `ssh cka-c1` | SN-2 | SN | 6 | Ns `payments` (`app=api` nghe 8080, 8085, 9090), ns `frontend` (`role=web`, `role=admin`), ns `db` (`app=postgres` 5432); không có policy | Trong `payments`: `default-deny` (ingress + egress mọi pod); `api-ingress`: `app=api` nhận TCP 8080–8089 (một rule dùng `endPort`) chỉ từ `role=web` ở ns `frontend`; `api-egress`: `app=api` tới `db`/`app=postgres` TCP 5432 và DNS | s1 (2) web → api 8080 và 8085 OK; s2 (2) admin → api bị chặn, web → api 9090 bị chặn, policy tồn tại; s3 (2) api → postgres OK, api → frontend bị chặn, DNS OK | Check âm ghép check dương + policy tồn tại; retry chờ Calico. Khác cka-006 Q13 (chỉ egress) |
| 12 | cka-c1 / `ssh cka-c1` | SN-6 | SN | 6 | Ns `dns-rw`: Service `postgres`; CoreDNS mặc định | Sửa CoreDNS: `db.prod.internal` phân giải ra ClusterIP của `postgres.dns-rw` (plugin `rewrite`); `mirror.internal` → `172.30.0.50` (plugin `hosts`, có `fallthrough`); tên dịch vụ cluster vẫn phân giải bình thường | s1 (3) nslookup `db.prod.internal` = ClusterIP `postgres`; s2 (2) `mirror.internal` = 172.30.0.50; s3 (1) `kubernetes.default` vẫn phân giải | Sửa sai CoreDNS c1 có thể làm hỏng DNS câu khác (giống cka-005 Q15, chấp nhận). Output nslookup khác nhau giữa các bản busybox → chấp nhận cả hai dạng |
| 13 | cka-c1 / `ssh cka-c1` | WL-1 | WL | 5 | StatefulSet `kv` (ns `sts-lab`, 4 replica, `nginx:1.25`, RollingUpdate partition 0), headless Service | Chỉ rollout `nginx:1.27` cho ordinal ≥ 2 (`kv-2`, `kv-3`); `kv-0`, `kv-1` giữ `nginx:1.25`; không xoá/tạo lại StatefulSet | s1 (2) uid StatefulSet không đổi, template `nginx:1.27`, `partition: 2`; s2 (3) `kv-2/3` chạy 1.27 Ready, `kv-0/1` chạy 1.25 Ready | Khác cka-005 Q16 (Deployment) |
| 14 | cka-c1 / `ssh cka-c1` | WL-5, WL-2 | WL | 5 | Ns `edge-lab`: ConfigMap `edge-config` (key `edge.conf`), Secret `edge-tls` (`tls.crt`) | Deployment `edge` 4 replica `nginx:1.27`: topologySpreadConstraints `maxSkew: 1`, `kubernetes.io/hostname`, `DoNotSchedule`; không chạy trên control plane (required node affinity `node-role.kubernetes.io/control-plane DoesNotExist`); projected volume `edge-conf` read-only tại `/etc/edge` gộp `edge.conf` và `tls.crt` | s1 (2) chia 2/2 trên 2 worker, không pod nào trên CP; s2 (2) spec spread và affinity đúng; s3 (1) exec: `/etc/edge` có cả hai file | Cần 2 worker c1 sẵn sàng (cka-007 không có câu drain trên c1) |
| 15 | cka-c1 / `ssh cka-c1` | WL-4 | WL | 5 | Ns `batch-lab`: CronJob `db-migrate` (container lỗi 2 lần đầu trong cùng pod nhờ bộ đếm trên emptyDir, sau đó exit 0), `restartPolicy: Never`, `backoffLimit: 0` → job fail | Sửa CronJob: `restartPolicy: OnFailure`, `backoffLimit: 4`, `activeDeadlineSeconds: 120`, `concurrencyPolicy: Forbid`, `successfulJobsHistoryLimit: 2`, `failedJobsHistoryLimit: 1`; tạo Job `db-migrate-manual` từ CronJob, chờ Complete | s1 (2) spec CronJob đúng; s2 (3) Job `db-migrate-manual` có annotation `cronjob.kubernetes.io/instantiate: manual`, Complete, restartCount của pod ≥ 2 (chứng minh retry tại chỗ) | Job tạo trước khi sửa CronJob → fail → phải tạo lại (đề ghi tạo sau) |
| 16 | cka-c1 / `ssh cka-c1` | STO-1, STO-2 | STO | 5 | Ns `rwop-lab` | StorageClass `single-writer` (`rancher.io/local-path`, WFFC, `Delete`); PVC `ledger-data` 256Mi access mode `ReadWriteOncePod`; pod `writer` dùng PVC | s1 (2) SC đúng; s2 (2) PVC RWOP Bound, `writer` Ready; s3 (1) pod thứ hai do validator tạo dùng cùng PVC bị Pending (sự kiện ReadWriteOncePod), sau đó xoá | **Cần spike S9** (local-path có nhận RWOP không). Dự phòng: STO-2 bằng patch `persistentVolumeReclaimPolicy: Retain` cho PV động rồi xoá PVC, chứng minh PV `Released` còn dữ liệu |
| 17 | cka-c1 / `ssh cka-c1` | STO-3 | STO | 5 | PV `reports-pv` (hostPath trên `cka-c1-worker`, 1Gi, `RWO`, class `manual`, label `tier=reports`, có `summary.txt`); PVC `reports-claim` sai 3 chỗ (2Gi, `ReadWriteMany`, selector `tier=report`) → Pending; pod `report-viewer` Pending | Làm `reports-claim` bind vào `reports-pv` mà không sửa PV; pod Running và đọc được `/reports/summary.txt` | s1 (3) PVC Bound vào `reports-pv`, uid và spec PV không đổi; s2 (2) pod Ready, đọc được marker | PVC immutable → phải xoá/tạo lại PVC (và pod) |

Thời gian ước tính (phút): 7, 8, 6, 5, 8, 14, 8, 8, 8, 12, 8, 7, 6, 6, 6, 6, 6 → **≈ 139 phút**, cố ý vượt 120 phút
giống các đề khó; vẫn có thể đạt 66% (quyết định ở mục 7, điểm 4).

### 3.3 Phân tích độc lập (câu chung một cluster)

| Đề / cluster | Các câu | Cách giữ độc lập |
|---|---|---|
| cka-006 / c2 | Q1 (kubelet worker), Q5 (CoreDNS), Q6 (join worker2), Q10 (upload-certs) | Pod của validator Q5 ghim control plane; Q6 không chấm token; Q10 không xoá token; Q1 và Q6 khác node |
| cka-006 / c1 | Q9 drain worker2 và mọi câu c1 khác | Taint NoExecute trên worker2 từ setup; quy định cho writer: không pod nào của câu khác chạy trên worker2; PVC khác phải ghi storageClassName (vì Q17) |
| cka-007 / c3 | Q1 (kubelet worker), Q2 (apiserver CP2), Q5 (kube-proxy), Q7 (etcd member) | API qua LB còn khi CP2 hỏng (S2); validator Q5 chỉ dùng control plane; Q7 không đụng etcd của CP2; không câu nào cần worker Ready |
| cka-007 / c2 | Q6 | Cluster dành riêng (upgrade sinh lại static pod và ConfigMap kube-proxy, sẽ "sửa" lỗi của câu khác nếu đặt chung) |

Thứ tự setup theo glob (`q1, q10..q17, q2..q9`): mọi setup phải đúng bất kể thứ tự; riêng cka-006 Q9 taint NoExecute
đuổi pod không tolerate, nên các setup chạy trước nó tạo pod bằng Deployment hoặc ghim `cka-c1-worker`.

---

## 4. Thay đổi hạ tầng

| ID | File | Làm gì | Kiểm chứng | Ảnh hưởng đề cũ |
|---|---|---|---|---|
| I-1 | `facilitator/src/services/examService.js` (`validateExamConfig`), `facilitator/tests/` | Chấp nhận field tuỳ chọn của `clusters[]`: `version` ∈ {`v1.37.0`, `v1.36.4`} (mặc định `v1.37.0`), `controlPlanes` ∈ {1, 3} (mặc định 1), `upgradeTarget` ∈ {`v1.37.0`}, chỉ hợp lệ khi `version` cũ hơn. Lỗi trả theo pattern hiện tại | Jest: config cũ vẫn hợp lệ; giá trị ngoài allowlist bị từ chối; `npm test` xanh | Không: field vắng mặt = hành vi cũ |
| I-2 | `kind-cluster/templates/kind-cluster.yaml.tmpl`, `kind-cluster/scripts/env-setup-kind` | Image theo `version` (map version → digest) gắn cho **mọi** node (hiện worker không có `image`); sinh N dòng `role: control-plane`; bỏ container `*-external-load-balancer` khỏi vòng lặp copy `hosts.toml` (vì `kind get nodes` có liệt kê LB); copy `etcdctl/etcdutl` vào mọi control plane; nếu có `upgradeTarget` thì chuẩn bị bản v1.37.0 trên node (I-3) | Tạo cka-007 topology; `kind get nodes`; `kubectl get nodes -o wide` đúng version; `ckx-node cka-c3-control-plane2 etcdctl version` | kind-smoke, cka-005: không dùng field mới → template sinh ra giống hệt (so sánh bằng diff file config sinh ra) |
| I-3 | `kind-cluster/Dockerfile` (+ `env-setup-kind`) | **Phương án A (đã chốt):** tải `kubeadm`, `kubelet` v1.37.0 từ `dl.k8s.io` (kiểm sha256 từ file `.sha256` cùng chỗ) vào `/opt/ckx/k8s/v1.37.0/` (kubectl v1.37.0 đã có); `env-setup-kind` copy cả ba vào `/opt/k8s-v1.37.0/` của mọi node thuộc cluster có `upgradeTarget` | S3: upgrade chạy hết offline | Image `kind-cluster` +≈ 150 MB |
| I-4 | `kind-cluster/entrypoint.sh` | Pull nền `kindest/node:v1.36.4@sha256:099e…` và `envoyproxy/envoy:v1.36.2@sha256:4972…` (như đang làm với v1.37.0) | `docker images` trong `kind-cluster` | Thêm ≈ 1 GB disk volume `kind-docker-data`; không chậm readiness (chạy nền) |
| I-5 | `jumphost/Dockerfile` | Pattern node `cka-*-control-plane cka-*-worker*` → `cka-*-control-plane* cka-*-worker*` | `ssh cka-c3-control-plane2` vào được | Không (pattern rộng hơn) |
| I-6 | `kind-cluster/addons/images.txt` | Thêm 7 image control plane v1.37.0 (mục 0), `curlimages/curl:8.24.0@sha256:7e44…` và mọi image workload mới | Log prefetch không lỗi; câu chạy khi chặn Internet | Không |
| I-7 | `docker-compose.yaml` | Chỉ khi S1 đo > 8,5 GiB: nâng trần `k8s-api-server` 10G → 12G (trần, không giữ RAM khi không thi) | Đo lại peak cka-007 | Docker VM 24 GiB đủ; tăng áp lực commit memory Windows (giữ ≥ 12 GB trống) |
| I-8 | `kind-cluster/scripts/env-cleanup` | Không đổi (kind delete xoá cả LB; image được giữ). Chỉ kiểm chứng | Sau terminate: `kind get clusters` rỗng, không còn container LB | Không |
| I-9 | `docs/how-to-add-new-labs.md`, `AGENTS.md`, `docs/development-setup.md`, `kind-cluster/addons/README.md` | Ghi field mới, HA, version, bảng RAM mới | Review | Không |

Không làm trong đợt này: alias SSH động (không cần cho `cka-c1..c3`), thay ingress-nginx, CSI driver
(hostpath CSI cần ~7 image sidecar; Storage chấm mức API như cka-005), MetalLB nhiều cluster.

---

## 5. Kế hoạch theo phase

### Phase 0 — Spike (go/no-go, mỗi spike có time box, một agent chạy Docker)

Chạy trên stack đang dựng (`docker exec kind-cluster ...`), tạo cluster thử bằng `kind create cluster` trực tiếp, xoá sau
mỗi spike. Báo cáo vào `.spike/exam67/phase0/REPORT-<spike>.md` (không commit).

| Spike | Câu hỏi cần trả lời | Đạt khi | Nếu không đạt |
|---|---|---|---|
| S1 RAM/thời gian | Peak `kind-cluster` và thời gian tạo topology cka-006, cka-007 (gồm HA, v1.36.4) | cka-006 ≤ 7,5 GiB; cka-007 ≤ 8,5 GiB; tạo xong < 8 phút | Mục 7, điểm 3 |
| S2 HA trong kind | 3 CP + 1 worker với template của CK-X (certSAN, cổng 6443+i, `kubectl` từ jumphost qua `k8s-api-server`), Calico; làm hỏng manifest apiserver CP2 → kubectl qua LB vẫn chạy ≥ 20/20 lần | Cả hai | Bỏ HA: Q2/Q7 cka-007 chuyển về cluster 1 CP riêng (cần cluster thứ 4 + alias SSH động) |
| S3 kubeadm upgrade | v1.36.4 → v1.37.0 với phương án A (binary đặt sẵn): preflight, `kubeadm-flags.env` có flag kubelet 1.37 đã bỏ không, etcd 3.6.8 → 3.7.0, Calico v3.33.1 trên 1.36, thời gian, offline | Upgrade CP xong < 8 phút thao tác, chạy được khi chặn Internet | Thử patch-only hoặc đổi câu thành upgrade worker; báo user |
| S4 reset + join | `kubeadm reset -f` + `kubeadm join` thủ công trên node kind; preflight nào fail; `ip_forward=0` có chặn join và mạng pod không; `bridge-nf-call-iptables` có theo netns trên kernel WSL2 không; kubelet có cần arg riêng của kind | Join thành công với lệnh có thể ghi trong đáp án | Cung cấp `JoinConfiguration` mẫu để thí sinh điền token/hash |
| S5 certificate key | Kiểm key bằng `kubeadm join phase control-plane-prepare download-certs` trong container tạm `kindest/node` trên network `kind` | Key đúng PASS, key sai FAIL | Q10 cka-006 chỉ chấm định dạng (ghi rõ trong plan) |
| S6 lỗi node/control plane | Vị trí `containerRuntimeEndpoint` của kubelet trong kind v1.37; apiserver với `--etcd-servers` cổng 2380 có thật sự không lên; `kubelet.conf` của worker HA trỏ LB; `curl` có trong node | Lỗi tái hiện được và FAIL ổn định | Đổi sang lỗi dự phòng ghi trong bảng |
| S7 etcd learner | `member add --learner` với peer không tồn tại: cluster healthy, `endpoint health --cluster` bỏ qua member chưa start, `member remove` được | Cả ba | Đổi Q7 cka-007 thành "member list + endpoint status, snapshot từ leader" |
| S8 kube-proxy | Hỏng `--config` → Service mới không có rule, Service cũ còn chạy; sửa xong rule tự có | Cả hai | Lỗi dự phòng: `mode` sai trong ConfigMap |
| S9 RWOP | local-path nhận PVC `ReadWriteOncePod`, pod thứ hai bị chặn | Cả hai | Dùng phương án dự phòng của Q16 cka-007 |
| S10 Gateway | Envoy Gateway v1.10.1: weight, header match, HTTPS terminate, redirect 301 | Cả bốn | Giảm phạm vi câu |

**Tiêu chí đạt Phase 0:** mọi spike có kết luận; thay đổi plan (nếu có) được ghi lại và user duyệt trước Phase 1.

### Kết quả Phase 0 (2026-12-21, mọi spike đạt, không dùng phương án dự phòng)

| Spike | Kết quả | Ảnh hưởng tới implement |
|---|---|---|
| S1 | cka-006: tạo 223 s, peak 7,07 GiB (ổn định 6,91). cka-007: 346 s, peak 8,17 GiB; lúc kubeadm upgrade 8,34 GiB | Giữ trần 10G, **không làm I-7** |
| S2 | HA 3 CP + LB chạy với template CK-X; cert mọi apiserver có SAN `k8s-api-server`; manifest hỏng trên CP2 thì kubelet **giữ** pod cũ cho tới khi restart kubelet; sau restart: apiserver CP2 tắt, kubectl qua LB 20/20; CP2 NotReady (kubelet.conf của CP trỏ apiserver của chính nó), mirror pod cũ vẫn hiện `1/1` | cka-007 Q2: setup restart kubelet; validator không tin mirror pod (dùng node CP2 Ready + crictl + `readyz`). Validator cka-c3 khác (Q5) không dựa vào CP2 |
| S3 | Upgrade CP v1.36.4 → v1.37.0 bằng binary `/opt/k8s-v1.37.0/`: plan 12 s, apply ≈ 195 s, tổng 209 s, không lỗi preflight, `kubeadm-flags.env` giữ nguyên | Offline: image qua mirror; prefetch 7 image ở I-6, kiểm lại log prefetch ở Phase 5 |
| S4 | `kubeadm reset -f` + join bằng đúng lệnh `--print-join-command` thành công, chỉ `[WARNING Swap]`; preflight v1.37 **không** chặn `ip_forward=0`; hai sysctl theo netns; mạng pod vẫn chạy khi `ip_forward=0` (Calico bật forwarding trên `cali*`) | cka-006 Q6: không cần `--ignore-preflight-errors`; s3 (pod trên worker2) không chứng minh ip_forward, CA-2 chấm bằng s1 |
| S5 | `kubeadm join phase control-plane-prepare download-certs` trong container `kindest/node` tạm trên network `kind`: key đúng rc 0, key sai rc 1 | cka-006 Q10 s3 chấm key thật |
| S6 | `containerRuntimeEndpoint` nằm trong `/var/lib/kubelet/config.yaml`; NotReady sau 46 s. apiserver `--etcd-servers` cổng 2380 chết ổn định. kubelet.conf của worker HA trỏ `cka-c3-external-load-balancer:6443`; node có `curl` | Như bảng câu hỏi |
| S7 | Learner thêm bằng peer không tồn tại: `unstarted`, **tên rỗng**, `endpoint health --cluster` 3/3, xoá được theo ID | cka-007 Q7: nhận diện member thừa bằng trạng thái/peer URL, không bằng tên |
| S8 | `--config` sai → kube-proxy Error; Service mới không có rule (ClusterIP, NodePort 30090), Service cũ vẫn chạy; sửa xong rule có ngay | Như bảng câu hỏi |
| S9 | local-path nhận PVC RWOP; pod thứ hai qua scheduler Pending với lý do ReadWriteOncePod; pod đặt `nodeName` bỏ qua scheduler và chạy được | cka-007 Q16 s3: pod thứ hai không đặt `nodeName` |
| S10 | Header match 10/10, weight 80/20 (33/7 trên 40), HTTPS terminate, redirect 301 đều đạt | Như bảng câu hỏi |

Báo cáo chi tiết: `.spike/exam67/phase0/REPORT-S1.md` … `REPORT-S10.md` (không commit).

### Phase 1 — Hạ tầng (I-1 … I-6, I-9 phần kỹ thuật)

- Viết test Jest trước cho I-1, rồi code; sửa `env-setup-kind`, template, Dockerfile, entrypoint, jumphost.
- **Tiêu chí đạt:** `npm test` xanh; `docker compose up --build`; tạo topology cka-007 bằng một đề nháp (`other/`
  hoặc `.spike`) qua API; hồi quy tương thích ngược qua API: `kind-smoke` 0/30 và `cka-005` 0/100 (chưa giải),
  `cka-002` (k3d) chạy và terminate sạch; sau terminate không còn cluster/LB.

### Phase 2 — Viết đề cka-006 (worker song song chỉ viết file)

- Chia theo nhóm câu (ví dụ W1: Q1, Q2, Q5, Q6, Q10; W2: Q3, Q4, Q7, Q8, Q9; W3: Q11–Q13; W4: Q14–Q17); một người gộp
  `assessment.json`, `answers.md`, `config.json`.
- **Tiêu chí đạt:** JSON hợp lệ, tổng 100, điểm domain đúng mục 1.2, `concepts` bắt đầu bằng mã; `bash -n` + ShellCheck
  0 cảnh báo; LF, không BOM; mọi image có trong `images.txt`; `helm lint` chart vendored.

### Phase 3 — Chạy thật cka-006 (một agent, tuần tự)

- Từng câu bằng `.spike/integration/qflow.sh`: FAIL khi chưa giải → chạy lại setup → vẫn FAIL → giải đúng `answers.md` → PASS.
- Toàn đề qua API (`POST /api/v1/exams`, `/evaluate`, `/terminate`): chưa giải **0/100**; giải hết **100/100**.
- Đo: warm-up (đặt `warmUpTimeInSeconds` = đo × 1,2), peak RAM, **thời gian chấm bài chưa giải ≤ 5 phút**.
- Sau terminate: `docker exec kind-cluster kind get clusters` rỗng.
- **Tiêu chí đạt:** đủ các điểm trên; sửa lỗi thì commit `fix(cka-006): ...`; đăng ký `labs.json`.

### Kết quả Phase 3 — cka-006

- Run 2 sạch: tạo đề 457 s; warm-up peak 7.92 GiB, peak khi đã giải 8.54 GiB; đề chưa giải 0/100 (81 s), đã giải 100/100 (173 s), terminate sạch. Warm-up cấu hình **550 s** (457 × 1.2, làm tròn lên).
- Ba cluster, 7 node v1.37.0: cka-c1 có 1 CP + 2 worker + 4 addon; cka-c2 có 1 CP + 2 worker + metrics-server; cka-c3 có 1 CP. Run 1 tạo 396 s.
- Sai khác so với plan: Q6 chấm giá trị sysctl và file `/etc/sysctl.d` vì Calico vẫn cho pod networking chạy khi `ip_forward=0`; Q13 dùng busybox `httpd` thay `nc`; Q14 mount ConfigMap tại `/etc/profile-config` vì nginx có file `/etc/profile`. Q2 chờ ổn định sau một lần apiserver restart; Q14 gọi kubectl trực tiếp vì `timeout` không chạy shell function.

### Phase 4 — Viết đề cka-007 (như Phase 2)

### Phase 5 — Chạy thật cka-007 (như Phase 3)

- Thêm: Q6 chạy trên đề mới mỗi lần (không hạ version được); đo peak RAM lúc upgrade; kiểm tra lại cka-005 0/100 sau khi xong.

### Kết quả Phase 5 — cka-007

- Topology gồm 3 cluster, 9 node + 1 Envoy LB: cka-c1 (1 CP + 2 worker + 4 addon, v1.37.0), cka-c2 (1 CP + 1 worker, v1.36.4, upgradeTarget v1.37.0), cka-c3 (3 CP + 1 worker, v1.37.0).
- Run 1: tạo 550 s; chưa giải 0/100 trong 82 s; giải 100/100 trong 133 s; peak Q6 upgrade 9.22 GiB, full run 9.50 GiB; 24 image prefetch OK, 0 failed; teardown sạch.
- Run 2: tạo 582 s; chưa giải 0/100 trong 82 s; Q6 peak 9.12 GiB, partial-run peak 9.33 GiB. Dừng giữa chừng trước khi làm rõ ngưỡng memory cho thời gian chạy.
- Run 2b sạch với facilitator build mới và trần 12G: tạo 396 s; chưa giải 0/100 trong 82 s; giải 100/100 trong 135 s; teardown sạch. Bộ lấy mẫu RAM bị lỗi/không có dữ liệu nên không có peak cho Run 2b. Warm-up cấu hình **700 s** theo Run 2 (582 × 1.2 = 698.4 s, làm tròn lên).
- I-7 đã tăng limit k8s-api-server từ 10G lên 12G (`ef1c862`). `76a94c8` retry timeout API Calico tạm thời; `52239c7` parse dấu phân cách `│` của bảng leader etcd v3.7; `1e8cb45` đăng ký cka-007. Sai khác khác: Q2 kiểm tra container đang chạy trên CP2 và cửa sổ ổn định vì mirror Pod cũ vẫn Ready; Q7 mô tả learner etcd thừa là member không gắn với node vì tên rỗng.
- Regression checks completed 2026-12-22: `cka-005` READY 274 s, untouched 0/100 (61 s; all verification steps FAIL), terminate 12 s; `kind-smoke` READY 228 s, untouched 0/30 (10 s; all 3 verification steps FAIL), terminate 6 s. Each teardown left no kind clusters and only 3 registry mirrors.

### Phase 6 — Tài liệu

- Cập nhật mục 5 `docs/cka-exam-blueprint.md`: thêm bảng cka-006, cka-007 và danh sách mã còn mỏng.
- `docs/how-to-add-new-labs.md` (field mới, HA, upgrade, bảng RAM), `AGENTS.md`, `docs/development-setup.md`,
  `README.md` (dòng về đề mới); cập nhật plan này với kết quả đo.
- **Tiêu chí đạt:** tài liệu khớp code; `labs.json` có 2 đề với mô tả đúng nội dung.
- **Kết quả:** blueprint có hai bảng 17 câu và tổng domain đúng; guide KIND, AGENTS.md, development setup, addon README, README và plan được cập nhật theo code và số đo. `labs.json` hợp lệ, mô tả cka-006/007 khớp nội dung và warm-up lần lượt 550/700 s. `npm test` đạt 3/3 suites, 22/22 tests.

---

## 6. Quy tắc vận hành cho agent làm sau

1. **Chỉ một agent chạy Docker nặng tại một thời điểm** (build, `docker compose`, tạo cluster, gọi API facilitator).
2. Worker song song **chỉ viết file**: không chạy Docker, không gọi API facilitator, không `kubectl` vào cluster.
3. Trước mỗi lần chạy nặng trên Windows: kiểm tra commit memory trống **≥ 12 GB**
   (`Get-CimInstance Win32_OperatingSystem`, `FreeVirtualMemory`). Nếu VM Docker chết: **dừng, báo cáo**, không thử lại.
4. File dùng **LF**, không BOM, script có quyền thực thi trong git (`git update-index --chmod=+x` nếu cần).
5. Không commit `.spike/`, `.agents/`, `.bob/`. Commit theo Conventional Commits
   (`feat(kind-cluster): ...`, `feat(labs): ...`, `fix(cka-006): ...`, `docs: ...`). **Không push** khi chưa được phép.
6. Script tuân theo mục "Script conventions" của `how-to-add-new-labs.md` (luôn `--context`, `ckx-node`, fail fast,
   không `status.phase == Running`, curl từ pod).
7. Thay đổi hạ tầng phải chạy lại hồi quy tương thích ngược (Phase 1) trước khi viết đề.

---

## 7. Quyết định (user duyệt 2026-12-21)

1. **Nguồn binary cho kubeadm upgrade (cka-007 Q6): phương án A.** Binary kubeadm/kubelet v1.37.0 đặt sẵn trong
   `/opt/k8s-v1.37.0/` của node, chạy offline. Không làm repo apt (phương án B) trong đợt này.
2. **Upgrade v1.36.4 → v1.37.0: đồng ý.** Không dùng v1.38.0 (phát hành 2026-12-16, chưa đủ 7 ngày).
3. **RAM cka-007 (ước tính ≈ 8,3 GiB): đã chốt như dưới.**
   - Cluster chỉ tồn tại khi đang thi: `env-setup-kind` tạo khi bắt đầu đề, `env-cleanup` xoá mọi cluster kind khi
     terminate. Lúc không thi, `kind-cluster` chỉ còn dockerd và 3 registry mirror; image nằm trên disk, không chiếm RAM.
   - `limits.memory: 10G` của `k8s-api-server` là **trần**, không phải RAM giữ sẵn. Vượt trần trong lúc thi thì kernel
     OOM-kill process trong container (node, etcd, apiserver) và đề hỏng giữa chừng. Nâng trần không tốn RAM khi không thi.
   - **Đã chốt:** nếu S1 đo peak cka-007 > 8,5 GiB thì nâng trần lên 12 GB (I-7). Chỉ khi máy không đủ commit memory
     lúc chạy cka-007 (dưới 12 GB trống) mới dùng phương án dự phòng: `cka-c3` bỏ worker, Q1 chuyển sang
     `cka-c3-control-plane3`.
4. **cka-007 dài ≈ 139 phút: giữ nguyên.**
5. **CA-5 ở cka-006 Q10: chấp nhận** (nếu S5 không khả thi, certificate key chỉ chấm định dạng; HA thật ở cka-007).
6. **Drain cka-006 Q9: dùng taint NoExecute** trên `cka-c1-worker2`.
7. **Alias SSH động: hoãn.** Chỉ mở rộng pattern node (I-5).
8. **CA-2 chỉ có cka-006 Q6, phần sysctl: chấp nhận**, nhắc swap và kernel module trong `answers.md`.
9. **Không có CSI: chấp nhận**, Storage chấm mức API.
10. **ingress-nginx:** chỉ dùng cho Ingress nguồn của cka-007 Q10.
11. **Pin Helm trên jumphost** trong commit riêng ở Phase 1.
12. **Gắn mã năng lực cho `concepts` của cka-005** ở Phase 6, commit riêng.
13. **Tên đề:** "CKA Mock Exam 2 – Multi-cluster (KIND)" (`cka-006`) và "CKA Mock Exam 3 – HA & Upgrade (KIND)"
    (`cka-007`), `difficulty`: Hard.
