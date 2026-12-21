# Kế hoạch: Chuyển CK-X sang KIND multi-cluster để ôn CKA giống đề thật

> **Trạng thái:** Hoàn tất (Phase 0–5 và bước tích hợp chạy thật end-to-end đã xong; chưa push)
> **Mục tiêu:** Giữ nguyên cách chạy của CK-X (`docker compose up --build`, facilitator → jumphost → k8s-api-server),
> nhưng cluster được tạo bằng **KIND (kubeadm thật)**, hỗ trợ **nhiều cluster trong một đề**, cho phép
> **SSH vào node** để làm troubleshooting thật (kubelet, static pod, etcd, CNI), và tạo một bộ **Mock Exam CKA**
> bám sát syllabus.

---

## 1. Hiện trạng (đã khảo sát)

| Thành phần | Hiện tại | Vấn đề với CKA |
|---|---|---|
| `kind-cluster/scripts/env-setup` | Tạo **k3d (k3s)**, 1 cluster `cluster`, API qua `k8s-api-server:6443` | k3s gộp control plane thành 1 process, không có kubelet systemd, không có `/etc/kubernetes/manifests`, không có etcd (chạy SQLite) |
| `jumphost/scripts/prepare-exam-env.sh` | `ssh candidate@k8s-api-server "env-setup N"` → tải `assets.tar.gz` → chạy `scripts/setup/q*_setup.sh` | Chỉ có 1 cluster; không có cách vào node |
| `facilitator/src/services/examService.js` | Chỉ đọc `config.workerNodes` rồi gọi `prepare-exam-env <nodes> <examId>` | Không truyền được topology nhiều cluster |
| Verification | Chạy trên jumphost với `KUBECONFIG=/home/candidate/.kube/kubeconfig` | Script không chỉ định `--context` |
| UI (`app/public/js/components/question-service.js`) | Hiển thị `ssh <machineHostname>` và namespace | Không hiển thị context/cluster |
| Đề cũ | 37 chỗ dùng `k3d-cluster-agent-*`, 5 chỗ dùng `ingressClassName: traefik`, dựa vào servicelb và local-path của k3s | Chuyển cứng sang KIND sẽ làm hỏng các đề cũ |

**Quyết định kiến trúc:** thêm **engine theo từng đề**: `"engine": "kind"` trong `config.json`. Đề nào không khai báo thì mặc định `k3d`, nên toàn bộ đề cũ chạy y như trước. Image `k8s-api-server` cài **cả k3d và kind**.

---

## 2. Trải nghiệm thi mục tiêu (giống đề thật)

- Mỗi câu hỏi ghi rõ **host cần SSH**, ví dụ `ssh cka-c1`. Vào host đó thì `kubectl` đã trỏ sẵn tới đúng cluster (giống môi trường thi PSI hiện tại).
  Cách cũ cũng dùng được: kubeconfig mặc định chứa đủ các context (`kubectl config use-context cka-c2`).
- Từ jumphost có thể SSH vào node: `ssh cka-c2-control-plane`, `ssh cka-c2-worker`. Trong node có `systemctl`, `journalctl`, `crictl`, `/etc/kubernetes/manifests`, `/var/lib/kubelet`, `etcdctl`, tức là thao tác thật.
- Mỗi đề có 2–3 cluster với vai trò khác nhau:

| Cluster | Node | Vai trò | Addon |
|---|---|---|---|
| `cka-c1` | 1 control plane + 2 worker | Cluster chính: workloads, networking, storage, RBAC, Helm/Kustomize, Gateway | Calico, metrics-server, ingress-nginx, Gateway API (CRD + controller), MetalLB, local-path (`standard`) |
| `cka-c2` | 1 control plane + 1 worker | Cluster bị làm hỏng: troubleshoot node và control plane, etcd backup/restore | Calico, metrics-server |
| `cka-c3` *(tuỳ chọn)* | 1 control plane | Cluster chưa có CNI: thí sinh phải cài CNI | không có (`disableDefaultCNI: true`) |

> **Tài nguyên:** đo thực tế profile **full** (6 node + Calico + metrics-server) đạt peak khoảng **4,3 GB**; tạo 3 cluster song song mất **131–147 giây**. Giữ limit `k8s-api-server` = **4 CPU / 10 GB**.
> Máy dev: 40 GB RAM, Docker Desktop đang cấp **24 GiB** → dùng profile **full làm mặc định**.
> Profile lite (bỏ `cka-c3`, `cka-c1` chỉ 1 worker, khoảng 4 GB) vẫn khai báo được theo từng đề qua `config.json`.
> **Cleanup và cache:** `env-cleanup` giữ lại image `kindest/node` đã pin và volume `kind-docker-data` (`/var/lib/docker` của `k8s-api-server`), nên lần warm-up sau không phải pull lại image.

---

## 3. Thiết kế kỹ thuật

### 3.1 Schema `config.json` (tương thích ngược)

```json
{
  "lab": "cka-005",
  "engine": "kind",
  "workerNodes": 2,
  "clusters": [
    { "name": "cka-c1", "workers": 2, "cni": "calico",
      "addons": ["metrics-server", "ingress-nginx", "gateway-api", "metallb"] },
    { "name": "cka-c2", "workers": 1, "cni": "calico", "addons": ["metrics-server"] },
    { "name": "cka-c3", "workers": 0, "cni": "none" }
  ],
  "answers": "assets/exams/cka/005/answers.md",
  "questions": "assessment.json",
  "totalMarks": 100, "lowScore": 50, "mediumScore": 66, "highScore": 85
}
```

Trong `assessment.json`, mỗi câu thêm `"context": "cka-c1"`, và `machineHostname` = tên host tương ứng (`cka-c1`).

### 3.2 Luồng setup mới

```
facilitator (examService)
  └─ prepare-exam-env <workerNodes> <examId> <engine> <clustersB64>       # 2 tham số cuối là tuỳ chọn
       jumphost
       ├─ engine=k3d  → ssh k8s-api-server "env-setup N"                  # giữ nguyên như cũ
       └─ engine=kind → ssh k8s-api-server "env-setup-kind <clustersB64>"
            k8s-api-server
            ├─ sinh kind config cho từng cluster (chạy song song)
            │    networking.apiServerAddress: 0.0.0.0, apiServerPort: 6443+i
            │    kubeadmConfigPatches: certSANs [k8s-api-server]
            │    disableDefaultCNI: true; không truyền --wait khi tạo cluster
            │    podSubnet riêng: cka-c1=10.244.0.0/16, cka-c2=10.245.0.0/16, cka-c3=10.246.0.0/16
            │    containerd config_path + hosts.toml cho registry mirror (xem 3.5)
            ├─ cài Calico trước; đặt CALICO_IPV4POOL_CIDR khớp podSubnet của từng cluster
            ├─ chờ nodes Ready bằng vòng lặp có timeout tường minh; sau đó cài các addon còn lại
            ├─ copy etcdctl/etcdutl vào các node control plane
            └─ ghi kubeconfig vào volume chung kube-config:
                 /home/candidate/.kube/cka-c1.kubeconfig, ...       (từng cluster)
                 /home/candidate/.kube/kubeconfig                    (merged, context = tên cluster)
       ├─ tải assets.tar.gz, chạy scripts/setup/q*_setup.sh (như cũ)
       └─ done
```

Cleanup: `env-cleanup` xoá **cả** cluster k3d và mọi cluster kind (`kind get clusters | xargs -n1 kind delete cluster --name`).

### 3.3 SSH vào host và node (trên jumphost, không cần cài sshd trong node)

`/home/candidate/.ssh/config` được bake sẵn trong image jumphost:

```
# Host cho từng cluster: ssh cka-c1 → shell trên jumphost với KUBECONFIG của cluster đó
Host cka-c1 cka-c2 cka-c3
  HostName localhost
  RequestTTY yes
  RemoteCommand CKX_HOST=%n KUBECONFIG=/home/candidate/.kube/%n.kubeconfig exec bash -l

# Node: ssh cka-c2-worker → docker exec vào container node KIND trên k8s-api-server
Host cka-*-control-plane cka-*-worker*
  HostName k8s-api-server
  RequestTTY yes
  RemoteCommand docker exec -it %n bash -l
```

> **Lưu ý:** `ssh <cluster>` và `ssh <node>` chỉ dùng tương tác. `RemoteCommand` khiến `ssh cka-c1 <lệnh>` bị từ chối. Script setup và validation phải dùng `kubectl --context <cluster>` và `ckx-node <node> <lệnh>`.

- `.bashrc` đặt `PS1` theo `CKX_HOST`, để prompt hiển thị đúng `candidate@cka-c1`.
- Helper cài trong jumphost dùng cho setup/validation: `ckx-node <node> <cmd...>`, chạy `ssh k8s-api-server docker exec <node> sh -c "<cmd>"`.

### 3.4 Quy ước viết script

- **Luôn** truyền `--context <cluster>` trong setup và validation, vì thí sinh có thể đã đổi current-context.
- Kiểm tra cấp node dùng `ckx-node`, ví dụ `ckx-node cka-c2-worker systemctl is-active kubelet`.
- Validation phải kiểm tra **hành vi thật** khi có thể: curl từ pod test, `auth can-i`, pod thật sự được schedule, `etcdutl snapshot status`. Không chỉ grep chuỗi.
- Setup phải idempotent. Không dùng `set -e` kèm lệnh chờ có timeout ngắn; chờ bằng vòng lặp có giới hạn rõ ràng.
- Các câu độc lập với nhau. Những câu làm hỏng cluster chỉ đặt trên `cka-c2`/`cka-c3`.

### 3.5 Tốc độ và độ ổn định khi warm-up

- Pull sẵn image `kindest/node:<version>` khi `k8s-api-server` khởi động.
- Thêm named volume cho `/var/lib/docker` của `k8s-api-server`, để không phải tải lại sau mỗi lần restart.
- Chạy registry **pull-through cache** (`registry:3.1.3`) trong `k8s-api-server`, cấu hình containerd mirror trong node KIND qua `config_path` và file `hosts.toml` cho `docker.io`, `registry.k8s.io`, `quay.io` (không dùng patch `registry.mirrors` kiểu cũ). Từ lần thi thứ hai trở đi gần như không phải tải lại image.
- Đặt `fs.inotify.max_user_watches/instances` trong entrypoint, vì đây là lỗi kinh điển "too many open files" khi chạy nhiều cluster KIND.
- `warmUpTimeInSeconds` tạm đặt **420**; đo lại và chốt cuối Phase 2.

### 3.6 Version đã pin

| Thành phần | Version đã pin |
|---|---|
| Kubernetes (CKA hiện hành) | v1.37 |
| kind | v0.33.0 |
| `kindest/node` | `kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5` |
| kubectl | v1.37.0 |
| etcdctl / etcdutl | v3.7.3 |
| Calico | v3.33.1 |
| metrics-server | v0.9.1 |
| Gateway API CRD | v1.6.1 (Envoy Gateway v1.10.1 chỉ hỗ trợ Gateway API v1.6.1, lệch đã chấp nhận) |
| Envoy Gateway | v1.10.1 |
| Envoy proxy (data plane của Envoy Gateway) | `envoyproxy/envoy:distroless-v1.40.2` |
| MetalLB | v0.16.1 |
| ingress-nginx | v1.14.2 — đã ngừng bảo trì từ 03/2026; chỉ giữ để luyện Ingress, dùng IngressClass `nginx` |
| Registry mirror (`registry`) | `registry:3.1.3` (pull-through cache, 3 mirror: docker.io / registry.k8s.io / quay.io) |

Nguồn pin và ghi chú: `.spike/phase0/REPORT-versions.md`. Trước khi vendor, xác minh ngày phát hành của từng version, đặc biệt etcd v3.7.3, Gateway API v1.6.1 và MetalLB v0.16.1. Nếu bản nào chưa đủ 7 ngày, lùi về patch ổn định trước đó và ghi rõ lý do.

---

## 4. Các Phase

### Phase 0 — Spike: kiểm tra tính khả thi (làm trước, quyết định go/no-go)
1. Trong container `k8s-api-server` (docker:dind, privileged, trên Docker Desktop/WSL2 cgroup v2), cài kind, tạo 1 cluster 1 control plane + 1 worker với config ở mục 3.2.
2. Từ jumphost chạy `kubectl --server https://k8s-api-server:6443 get nodes` (kiểm tra certSAN).
3. `docker exec <node> systemctl stop kubelet`, xác nhận node chuyển `NotReady` rồi khôi phục được.
4. Cài Calico và metrics-server; xác nhận NetworkPolicy được enforce và `kubectl top` chạy được.
5. Đo RAM, thời gian tạo 2–3 cluster song song. **Chốt version** kind và `kindest/node` theo phiên bản Kubernetes của kỳ thi CKA hiện hành.

**Tiêu chí đạt:** cả 5 bước thành công, tạo 3 cluster trong < 6 phút, RAM nằm trong giới hạn.

### Kết quả Phase 0
**GO — 5/5 bước đạt.** Chi tiết: [`.spike/phase0/REPORT-runtime.md`](.spike/phase0/REPORT-runtime.md).

### Phase 1 — Hạ tầng engine KIND
| File | Thay đổi |
|---|---|
| `kind-cluster/Dockerfile` | Cài `kind` và `kubectl` (đã pin), `jq`, `bash`; vendor `/opt/ckx/addons/*` và etcdctl/etcdutl |
| `kind-cluster/entrypoint.sh` | Đặt sysctl inotify, pull `kindest/node`, khởi động registry mirror |
| `kind-cluster/scripts/env-setup-kind` *(mới)* | Giải mã cluster spec, tạo các cluster song song, cài CNI/addon, ghi kubeconfig |
| `kind-cluster/scripts/env-cleanup` | Xoá thêm các cluster kind |
| `jumphost/Dockerfile` | Thêm `~/.ssh/config` (mục 3.3), helper `ckx-node`, PS1 theo `CKX_HOST` |
| `jumphost/scripts/prepare-exam-env.sh` | Nhận thêm tham số `engine` và `clustersB64`, rẽ nhánh k3d/kind |
| `facilitator/src/services/examService.js`, `jumphostService.js` | Đọc `engine`/`clusters` trong config, truyền xuống jumphost. Giữ đúng pattern trả `{success, ...}` |
| `facilitator/tests/` | Unit test cho chuỗi lệnh `prepare-exam-env` (có và không có clusters) |
| `app/public/js/components/question-service.js` | Hiển thị thêm dòng `kubectl config use-context <context>` nếu câu hỏi có `context` |
| `docker-compose.yaml` | Tăng limit của `k8s-api-server` lên 4 CPU / 10 GB, thêm volume `/var/lib/docker`, `expose` dải 6443–6446 |

**Tiêu chí đạt:** đề smoke `other/kind-smoke` (2 cluster, 3 câu: 1 câu kubectl, 1 câu SSH vào node, 1 câu chuyển context) chạy trọn vòng start → làm bài → chấm → cleanup qua UI. Các đề cũ (ví dụ `ckad-001`, `cka-002`) vẫn chạy được trên k3d.

### Kết quả Phase 1
**ĐẠT.** Số liệu đo thực tế trong [`.spike/phase1/REPORT-e2e.md`](.spike/phase1/REPORT-e2e.md):
- `other/kind-smoke` (2 cluster, 5 node): warm-up **238 s**, RAM đỉnh `kind-cluster` **4,52 GiB / 10 GiB**.
- `cka-002` (k3d, đường cũ): READY sau **42 s**, RAM đỉnh **1,71 GiB**.
- Chấm qua API: bài sai **0/30** (mọi verification FAIL); cùng đề, bài đúng **30/30**.
- `npx jest`: **10/10** test pass.
- Terminate chạy `cleanup-exam-env`: cluster kind và kubeconfig bị xoá, image `kindest/node` đã pin được giữ lại.

Báo cáo chi tiết: [`REPORT-infra.md`](.spike/phase1/REPORT-infra.md), [`REPORT-app.md`](.spike/phase1/REPORT-app.md), [`REPORT-e2e.md`](.spike/phase1/REPORT-e2e.md).

Sai lệch so với kế hoạch:
- Kiểm tra qua facilitator API, chưa qua trình duyệt.
- Cùng một đề được chấm hai lần (WRONG rồi CORRECT), không tạo đề mới.
- `ssh <cluster> <cmd>` bị từ chối vì `RemoteCommand`. Chỉ dùng `ssh <cluster>` tương tác.
- Đường kind: `env-cleanup` giữ `exit 0` gốc trước các dòng prune của dind. Nhánh "k3d không chạy" thoát sớm nên không prune.

### Hợp đồng Phase 1
Hợp đồng mà các phase sau phụ thuộc, đối chiếu với code đã triển khai ([`contract.md`](.spike/phase1/contract.md)). Chỉ ghi nhận sai lệch, không sửa code.

| Mục | Trạng thái | Ghi chú |
|---|---|---|
| `ckx-node <node> <cmd...>` | **Đúng như ghi** | Ba chế độ: (1) 1 tham số: chuỗi được gửi nguyên qua stdin, shell trên node diễn giải (`;`, `\|`, `&&`, `$VAR`); (2) từ 2 tham số: mỗi tham số giữ nguyên qua `printf %q`, như argv của `docker exec`; (3) không tham số + stdin: stdin là script (`ckx-node <node> < script.sh`, heredoc). Chạy bằng `docker exec -i <node> bash -l` qua stdin, giữ exit code, kiểm tra tên node. Kiểm chứng bằng stub cục bộ (`.spike/phase1/ckx-node-test/run.sh`); kiểm chứng `bash` có trong `kindest/node` ở bước tích hợp. |
| Kubeconfig merged `/home/candidate/.kube/kubeconfig`, context = tên cluster | **Đúng như ghi** | `env-setup-kind` đổi `kind-<name>` thành `<name>` cho cluster, user và context. Current-context là cluster đầu tiên. |
| `/home/candidate/.kube/<cluster>.kubeconfig` | **Đúng như ghi** | Server `https://k8s-api-server:<6443+i>`, cluster/user/context đều tên `<cluster>`. |
| Tên node `cka-cX-control-plane` / `cka-cX-worker[N]` | **Đúng như ghi** | Tên mặc định của kind: `worker`, `worker2`, ... Đã xác nhận trong e2e. |
| Pod subnet c1 `10.244.0.0/16`, c2 `10.245.0.0/16`, c3 `10.246.0.0/16` | **Đúng như ghi** | Template dùng `{{POD_SUBNET}}`, mặc định `10.(244+i).0.0/16`. Calico nhận cùng CIDR qua `CALICO_IPV4POOL_CIDR`. |
| IngressClass `nginx` | **Ngoài phạm vi Phase 1** | Phase 1 không tạo IngressClass. Không xung đột với Phase 2. |
| GatewayClass `envoy` | **Ngoài phạm vi Phase 1** | Phase 1 không tạo GatewayClass. Không xung đột với Phase 2. |
| StorageClass `standard` | **Ngoài phạm vi Phase 1** | Không script nào tạo. Dựa vào StorageClass mặc định của kind. Chưa kiểm chứng trong Phase 1 vì không có test PVC. |

Thông tin giao diện khác đã được xác nhận:
- API server: `apiServerAddress: 0.0.0.0`, `apiServerPort: 6443+i` trên `k8s-api-server`. Compose expose `6443-6446`.
- certSAN: `k8s-api-server` (qua `kubeadmConfigPatches`).
- Lệnh jumphost: `prepare-exam-env <n> <examId> kind <clustersB64>`. Facilitator gửi đúng dạng này. Đường k3d giữ nguyên lệnh cũ `prepare-exam-env <n> <examId>`.
- Default podSubnet theo index, như bảng trên.
- `cni`: `calico` hoặc `none`. Facilitator và `env-setup-kind` đều kiểm tra. Cluster `none` không cài Calico và không chờ Ready.
- `addons`: Phase 1 chỉ hỗ trợ `metrics-server`. Addon khác: `env-setup-kind` ghi WARNING và bỏ qua. Facilitator không từ chối.
- etcdctl/etcdutl v3.7.3 nằm trong `/usr/local/bin` của `<cluster>-control-plane`, kể cả cluster `none`.
- Host SSH khác: alias cluster hardcode `Host cka-c1 cka-c2 cka-c3`; alias node dùng pattern `cka-*-control-plane cka-*-worker*`. **Khác** với hợp đồng (yêu cầu mọi `<cluster>`): cluster tên khác (ví dụ `dev-c1`) không có alias. Cần sửa `jumphost/Dockerfile` để thêm.
- Ngoài hợp đồng: `env-setup-kind` xoá cluster kind cùng tên trước khi tạo (idempotent). Facilitator kiểm tra `addons` là mảng chuỗi.
- Lượt e2e kind-smoke với cleanup đã sửa và ckx-node mới: hoãn sang bước tích hợp.

### Phase 2 — Addon và image cache
- Chốt Envoy Gateway làm Gateway controller; ingress-nginx v1.14.2 làm Ingress controller (IngressClass `nginx`). Vendor manifest đã pin: Calico, metrics-server (`--kubelet-insecure-tls`), ingress-nginx (bản cho kind), Gateway API CRDs, Envoy Gateway và MetalLB (dải IP lấy từ subnet của network `kind`).
- Registry pull-through cache và preload các image hay dùng (`nginx`, `busybox`, `httpd`, `redis`).
- Thử resize PVC thật trên StorageClass `standard` (local-path) và ghi lại kết quả.

**Tiêu chí đạt:** Ingress, Gateway và LoadBalancer trả về HTTP 200 khi curl từ jumphost hoặc từ pod; lần warm-up thứ hai nhanh hơn rõ rệt.

### Kết quả Phase 2
**ĐẠT MỘT PHẦN.** HTTP 200 đạt khi curl từ pod hoặc từ shell/container trong dind; chưa đạt khi curl từ client ngoài network `kind`. Chi tiết: [`REPORT-W1.md`](.spike/phase2/REPORT-W1.md), [`REPORT-W2.md`](.spike/phase2/REPORT-W2.md), [`REPORT-W3.md`](.spike/phase2/REPORT-W3.md), [`REPORT-W3a.md`](.spike/phase2/REPORT-W3a.md), [`FIXES.md`](.spike/phase2/FIXES.md).
- Version vendored: Gateway API CRD **v1.6.1** (thay v1.7.0 của plan, lý do ở mục 3.6), MetalLB v0.16.1, ingress-nginx controller-v1.14.2 (bản kind), Envoy Gateway v1.10.1, Envoy proxy distroless-v1.40.2, `registry:3.1.3` (pin digest index đa kiến trúc).
- Registry mirror: 3 instance `registry:3.1.3` (docker.io, registry.k8s.io, quay.io) dùng chung volume cache. containerd đọc `hosts.toml` qua `config_path`, không cần restart containerd. Cache sau lần cold khoảng 655 MB.
- Thời gian cka-c1 (1 control plane + 2 worker), tổng các pha addon: cold **260 s**, warm (cache còn, có Internet) **155 s**. Khi chặn Internet, warm là 276 s vì mirror chờ timeout 15 s cho mỗi tag.
- RAM đỉnh của dind (giới hạn 6 GiB): cold **4,33 GiB** (cả phiên, gồm workload mẫu), warm **3,2 GiB** (tới hết Gateway). Ước lượng cả profile 3 cluster khoảng 6,4 GiB, vượt 6 GiB; chưa đo, cần giới hạn ≥ 8 GiB để kiểm chứng.
- Ma trận HTTP (Ingress, Gateway, LoadBalancer MetalLB): trả 200 đúng backend theo path từ pod trong cluster, container trong network `kind` và shell dind. Từ `ckx-p2-client` (ngoài network `kind`) đều timeout. Validation phải curl từ trong cluster, `ckx-node` hoặc `docker exec`.
- kubectl từ client dùng được qua `ckx-p2-dind:6443`. certSAN chỉ chấp nhận tên đã khai báo (`k8s-api-server`, `ckx-p2-dind`), IP khác bị từ chối.
- PVC resize trên StorageClass `standard` (local-path): API chỉ chấp nhận khi `allowVolumeExpansion: true` (mặc định `false` bị Forbidden). Sau khi bật, `spec` đổi nhưng `status.capacity` và PV vẫn 1Gi, không có controller resize. Vì vậy câu 17 chỉ chấm mức API.
- Sửa lỗi: `install-ingress-nginx.sh` chạy lại làm roll controller và Service nháy sang LoadBalancer, do `nodeSelector` là map atomic. Đã sửa bằng cách lọc bản apply bằng awk và bỏ hai lệnh `patch`. Chạy lần hai còn 1 s, không đổi trạng thái.
- Phát hiện mở: cache thiếu 4 blob layer của image Envoy proxy, nên khi offline Gateway không `Programmed`. Đã thử prefetch qua mirror và Gateway chạy được khi chặn Internet, bước prefetch được đưa vào entrypoint ở bước tích hợp (`registry-mirror/prefetch-images.sh`).
- Chưa kiểm chứng: MetalLB khi nhiều cluster dùng chung network `kind` (mới thử một cluster); timeout riêng của ingress-nginx và Gateway; `warmUpTimeInSeconds`: ước lượng 360 s (warm) và 600 s (cold) từ một cluster nhân hệ số, chưa đo profile 3 cluster, nên giữ 420 cho đến khi đo.

### Phase 3 — Đề `cka-005`: CKA Mock Exam 1 (multi-cluster, 120 phút, đạt 66%)

17 câu, tỉ trọng điểm bám theo domain:

| # | Cluster/host | Domain (tỉ trọng) | Nội dung | Cách chấm |
|---|---|---|---|---|
| 1 | c2 | Troubleshooting | `cka-c2-worker` NotReady: kubelet bị stop và disable | Node Ready, `systemctl is-enabled kubelet` |
| 2 | c2 | Troubleshooting | kube-scheduler hỏng (sửa sai flag/image trong static pod manifest), pod mới bị Pending | Pod scheduler Running, pod test được schedule |
| 3 | c2 | Troubleshooting | kube-controller-manager hỏng, Deployment không tạo ra pod | Deployment test đạt đủ replicas |
| 4 | c1 | Troubleshooting | Dùng `kubectl top`: tìm pod tốn CPU nhất theo label, ghi tên vào file | So khớp với metrics tại thời điểm chấm |
| 5 | c1 | Troubleshooting | Đọc log (`--previous`, multi-container) để tìm lỗi cấu hình, sửa cho app chạy | Pod Running và log không còn lỗi |
| 6 | c1 | Troubleshooting | Service không truy cập được (sai targetPort, thiếu endpoint) | curl thật từ pod test |
| 7 | c2 | Cluster Arch | etcd snapshot save trên control plane (cert `/etc/kubernetes/pki/etcd`) và restore | `etcdutl snapshot status`; resource bị xoá sau khi snapshot xuất hiện lại |
| 8 | c1 | Cluster Arch | RBAC: ServiceAccount + Role/ClusterRole + binding | `kubectl auth can-i --as` (cả quyền được phép và bị cấm) |
| 9 | c1 | Cluster Arch | Helm: cài chart (tgz vendor sẵn, chạy offline) với values; Kustomize overlay | Release, values và resource thực tế |
| 10 | c1 | Cluster Arch | CRD/Operator: cài CRD, tạo CR, xuất danh sách CRD của một operator ra file | Tồn tại CRD/CR, nội dung file |
| 11 | c3 | Cluster Arch | Cluster chưa có CNI: cài Calico/Flannel đúng pod CIDR | Node Ready, CoreDNS Running |
| 12 | c1 | Networking | NetworkPolicy: chỉ cho phép từ namespace/label X, cổng 80 | curl cho phép thành công và curl bị chặn thất bại |
| 13 | c1 | Networking | Gateway API: Gateway + HTTPRoute định tuyến theo path | curl qua Gateway |
| 14 | c1 | Networking | Ingress (ingress-nginx) + Service NodePort | curl theo host/path |
| 15 | c1 | Networking | CoreDNS: forward/stub domain, phân giải tên service/pod | nslookup từ pod |
| 16 | c1 | Workloads | Rolling update/rollback + HPA (autoscaling/v2) | Revision, image, cấu hình HPA |
| 17 | c1 | Workloads + Storage | Node affinity/taint-toleration + ConfigMap/Secret; StorageClass (WaitForFirstConsumer, Retain), PVC bound, resize PVC sau khi đã bound | Vị trí pod, mount; resize PVC chỉ chấm mức API: PVC đã Bound, StorageClass có `allowVolumeExpansion: true`, `spec.resources.requests.storage` đúng giá trị. `standard` (`rancher.io/local-path`) **không** resize thật: `status.capacity` và PV vẫn 1Gi, ổ không đổi kích thước (đo ở Phase 2, nguồn: `.spike/phase2/REPORT-W3.md` mục 5). |

*(Tuỳ chọn mở rộng: kubeadm upgrade control plane lên minor kế tiếp. Cần preload binary kubeadm/kubelet của version mới vào node; để sang Mock Exam 2.)*

Kèm theo: `answers.md` có lời giải từng bước (đúng như cách làm trong đề thật, có `ssh`, `sudo -i`).

### Kết quả Phase 3
**ĐÃ VIẾT, CHƯA CHẠY TRÊN CLUSTER.** Mọi kiểm chứng là tĩnh hoặc chạy một phần cục bộ. Chi tiết: [`REPORT-w1.md`](.spike/phase3/REPORT-w1.md), [`REPORT-w2.md`](.spike/phase3/REPORT-w2.md), [`REPORT-w3.md`](.spike/phase3/REPORT-w3.md), [`REPORT-w4.md`](.spike/phase3/REPORT-w4.md), [`REPORT-fixA.md`](.spike/phase3/REPORT-fixA.md), [`REPORT-fixB.md`](.spike/phase3/REPORT-fixB.md).
- `facilitator/assets/exams/cka/005/` có đủ 17 câu, tổng **100 điểm** (`assessment.json`, `answers.md`, `config.json`, `scripts/setup`, `scripts/validation`, `scripts/charts`, `scripts/crds`).
- Phân công theo worker: W1 câu 1, 2, 3, 7, 11 (26 điểm); W2 câu 4, 5, 6, 15 (20 điểm); W3 câu 8, 9, 10, 16 (22 điểm); W4 câu 12, 13, 14, 17 (32 điểm).
- Sửa lần 1 (fixA): Q4 thêm Deployment `cache-filler` giữ 512Mi trên `cka-c1-worker` để tạo chênh lệch MEMORY%. Q5 bỏ `rollout status` 150 s; validation chờ tối đa 35 s rồi đo lại 20 s để không chờ backoff.
- Sửa lần 2 (fixB): bỏ `status.phase` khỏi bước xác nhận "Running" của 12 file validation, thay bằng condition `Ready` hoặc `kubectl wait`. Ngoại lệ có chủ đích: Q6 và Q15 (chờ `Succeeded`/`Failed`), Q17 (PVC `Bound`).
- Các worker đã tự sửa lỗi cục bộ: BOM và quyền thực thi, `patch --type=merge` trên mảng `containers`, lệnh `kubectl delete` sai cú pháp, Q7 kiểm thêm `mountPath`, Q9 đổi `commonLabels` sang `labels`, tên node và machineHostname đúng theo hợp đồng.
- Kiểm chứng tĩnh: `bash -n` và ShellCheck đạt 0 cảnh báo cho W1–W4; JSON hợp lệ; `helm lint` và `kubectl kustomize` đạt cho Q9; `curl` và `nslookup` mô phỏng cho Q6, Q15. fixA và fixB chưa chạy ShellCheck.
- Chưa chạy trên cluster (sẽ chạy ở bước tích hợp): rủi ro cao nhất là Q3 (controller-manager có thể không crash khi thiếu `--root-ca-file`, nên validation có thể không fail), Q2 (scheduler crash với kubeconfig sai), Q7 (lệnh `etcdutl snapshot restore`), Q11 (IPPool và Calico), Q12 (NetworkPolicy enforcement), Q13 (Gateway address từ MetalLB), Q17 (PVC `Bound` khi `WaitForFirstConsumer`).

### Phase 4 — Xử lý cka-003 / cka-004 (quyết định theo từng đề)
- Engine chọn theo từng đề: câu nào cần node/control plane/etcd/CNI thật thì chuyển sang KIND (gộp vào cka-005 hoặc Mock Exam 2); phần còn lại giữ trên k3d.
- Với phần giữ trên k3d, sửa các lỗi đã review:
  - Q7 etcd: bỏ, chuyển sang cka-005.
  - Q10: `view` không có quyền với `nodes`.
  - Q16: k3s không có taint control-plane.
  - Q18: `set -e` + timeout.
  - Q20: resize PVC chưa bound.
  - Q8: tên cluster.
  - Các validation chỉ grep chuỗi.
- Đổi tên đề cho đúng bản chất (ví dụ "CKA Practice – Objects & Config"). Troubleshooting thật thì làm ở cka-005.
- Xoá các file `assets.tar.gz` bị commit nhầm (entrypoint sẽ tự sinh lại).

### Kết quả Phase 4
**ĐÃ RÀ VÀ SỬA, CHƯA CHẠY TRÊN k3d.** Cả hai đề giữ engine `k3d`. Kiểm chứng chỉ là tĩnh và suy luận. Báo cáo nằm ngoài repo: `%LOCALAPPDATA%\Temp\phase4\report-003.md`, `report-003-r2.md`, `report-004.md`, `report-004-r2.md`.
- `cka-003` (20 câu, tổng 100): bỏ Q7 etcd (k3s dùng SQLite; etcd đã nằm ở cka-005 Q7). Thay bằng câu `cfg-app`: sửa key ConfigMap sai và tạo Secret `app-secret` (`API_TOKEN`), chấm bằng HTTP thật từ pod tạm qua ClusterIP, trọng số 6. Không còn câu nhóm (c).
- `cka-003` Q15: chuyển sang pod `dnsPolicy: None` trỏ tới ClusterIP của `kube-dns`, không sửa `kube-system/coredns`. Q3, Q5, Q13 giảm còn 2 điểm mỗi câu để giữ tổng 100.
- `cka-003` sửa lỗi validator: Q4 parse đơn vị CPU/memory và chấp nhận `>=`; Q10 dùng ClusterRole `sa-node-viewer` riêng để không xung đột với Q9; Q11 và Q19 có đoạn kiểm tra nằm sau `exit 0` nên không bao giờ chạy; Q12 có `app1-ok`/`app2-ok` vì nginx trả 404 khi không có path; Q20 `answers.md` thiếu bước bật `allowVolumeExpansion`.
- `cka-004` (20 câu, tổng 100): không có câu nhóm (c). Q17 đổi từ scale CoreDNS về 0 sang StatefulSet `web` và Service headless `web-headless` trong `dns-local-ns`, không đụng `kube-system`.
- `cka-004` Q13: image đổi thành `registry.k8s.io/kubectl:v1.31.14` (thay `bitnami/kubectl:latest`), chạy `kubectl proxy`. Q6: kiểm CN/SAN `secure.exam.local` của chứng chỉ và HTTPS qua Traefik (setup thêm SAN).
- `cka-004` sửa lỗi: Q18 egress dùng busybox lắng nghe 80 và 8080, `targetPort: 8080` (NetworkPolicy đánh giá sau DNAT); Q20 thêm `podAffinity` để writer và reader cùng node với `hostPath`; Q16 chọn worker động thay vì hardcode `k3d-cluster-agent-0`.
- Cả hai đề: validator xác nhận pod dùng condition `Ready` thay vì `status.phase == Running`.
- Kiểm chứng tĩnh: `cka-003` có 62 script, `bash -n` và ShellCheck `-S warning` đều 0 lỗi, 42/42 validator khớp, không CR/BOM. `cka-004` có 63 script, `bash -n` và ShellCheck đều 0 lỗi, 20 câu tổng 100 khớp `config.json`.
- Cần chạy thật trên k3d: với mỗi câu, setup → chấm (phải FAIL) → làm theo `answers.md` → chấm (phải PASS). Q15 cka-003 vẫn phụ thuộc CoreDNS, nên nếu Q5 chưa sửa thì Q15 có thể FAIL.
- Việc còn lại trước khi phát hành: đổi tên validator không khớp nội dung (`cka-003`: `q7_s1_validate_etcdctl_exists.sh`, `q7_s2_validate_snapshot_file.sh`, `q15_s1_validate_coredns_configmap.sh`; `cka-004`: `q17_s1_validate_coredns_replicas.sh`, `q17_s2_validate_coredns_pods.sh`); xoá `assets.tar.gz` cũ của cả hai đề (facilitator tự tạo lại khi khởi động); cập nhật mô tả `cka-003` trong `labs.json` (còn ghi Q7 chỉ chạy trên KIND); xác minh image k3s mặc định của k3d v5.8.3 (hiện mới là suy luận).

### Kết quả tích hợp (chạy thật end-to-end)
**ĐẠT.** Mọi lượt chạy qua facilitator API (`POST /exams` → `/evaluate` → `/terminate`) bằng harness `.spike/integration/harness/api.sh`. Theo từng câu dùng `qflow.sh`: chấm (phải FAIL) → chạy lại setup → chấm (vẫn FAIL) → giải theo `answers.md` → chấm (phải PASS). Log trong `.spike/integration/` (không commit).

| Chặng | Nội dung | Kết quả đo | Commit |
|---|---|---|---|
| 1 | Build lại toàn stack; nối registry mirror, prefetch image và addon vào `env-setup-kind`; `kind-smoke` cài đủ ingress-nginx, Gateway, MetalLB trên `cka-c1` | `kind-smoke` warm-up **245 s**, RAM đỉnh `kind-cluster` **5,15 GiB**; chấm sai **0/30**, đúng **30/30** | `1673e25`, `3522217`, `a64c9d7` |
| 2 | `cka-005` chạy thật lần đầu; sửa validator PASS khi chưa giải (Q3, Q7, Q8, Q12) hoặc không bao giờ PASS (Q4 tên + selector, Q17 jsonpath `length`); đăng ký đề vào `labs.json` | Cold (cache mirror trống) **356 s**, RAM đỉnh **5,72 GiB**; warm **258 s**, **5,62 GiB**; chưa giải **0/100**, giải hết **100/100**. `warmUpTimeInSeconds` = 430 (356 s + 20%) | `ecfea41`, `61f63db` |
| 2b | `cka-005`: validator kiểm điều kiện rẻ trước khi chờ (Q2, Q3, Q7, Q11, Q13, Q15); pin `nginx:1.27`, thêm `pause:3.10` vào `images.txt` | Warm-up **274 s**; chấm bài chưa giải từ khoảng 12,5 phút xuống **62 s**; **0/100** và **100/100** | `a9fd809` |
| 3 | `cka-003`, `cka-004` chạy thật trên k3d (v1.31.5+k3s1); sửa validator, đổi tên validator lỗi thời, đổi tên và mô tả đề | `cka-003`: warm-up 61 s / 76 s, **0/100** → **100/100**. `cka-004`: lượt đầu bài chưa giải được **9/100** (Q4 setup tạo sẵn secret của Q3), sau sửa **0/100** → **100/100**, warm-up 76 s / 46 s | `698f3b4`, `342e32d`, `cd5b9b8` |

- Mọi câu của `cka-003`, `cka-004`, `cka-005` đều FAIL trước khi giải, FAIL sau khi chạy setup lần 2, PASS sau khi giải.
- Các "bẫy" gặp khi chạy thật đã ghi vào `docs/how-to-add-new-labs.md` (mục "Verification checklist").

### Phase 5 — Tài liệu
- Cập nhật `docs/how-to-add-new-labs.md`: engine, `clusters`, `context`, `ckx-node`, quy ước viết script (mục 3.4).
- Cập nhật `docs/development-setup.md` (RAM/WSL2) và `AGENTS.md`.

### Kết quả Phase 5
**ĐẠT.**
- Hồi quy cuối (21/12, tuần tự, qua API, chưa giải → chấm → terminate): `kind-smoke` warm-up **229 s**, **0/30**; `cka-002` (k3d) **46 s**, **0/102**; `ckad-001` (k3d) **46 s**, **0/108**. Sau mỗi lần terminate: không còn cluster kind/k3d, không còn kubeconfig của đề, chỉ còn 3 container registry mirror. Tổng điểm 102/108 của `cka-002`/`ckad-001` là sẵn có từ upstream (`totalMarks` = 100), không do thay đổi của plan này.
- `npm test` (facilitator): **10/10** test pass; jest 29.7.0 đã nằm trong `devDependencies`.
- Tài liệu (tiếng Anh): `docs/how-to-add-new-labs.md` thêm mục "KIND multi-cluster labs" và sửa phần cân nhắc lỗi thời (SSH chỉ không có trên k3d; setup chạy tuần tự chứ không đồng thời); `docs/development-setup.md` thêm yêu cầu RAM, pagefile Windows, cache image và số đo warm-up; `AGENTS.md` thêm engine, `ckx-node`, quy trình kiểm chứng đề, cách chạy Jest; `README.md` thêm 2 dòng về `cka-005` và yêu cầu RAM.

### Việc tương lai
- **Mock Exam 2** (KIND): kubeadm upgrade control plane lên minor kế tiếp (cần preload binary kubeadm/kubelet bản mới vào node); scale CoreDNS về 0 trên `cka-c2` rồi cho thí sinh tìm và sửa; các câu troubleshoot khác chỉ đặt trên `cka-c2`/`cka-c3`.
- **Thay ingress-nginx:** ingress-nginx đã ngừng bảo trì từ 03/2026; cân nhắc controller Ingress khác (giữ IngressClass `nginx` hoặc đổi tên kèm sửa đề), hoặc chuyển dần câu Ingress sang Gateway API.
- **Alias SSH động:** alias cluster đang hardcode `cka-c1 cka-c2 cka-c3`, alias node chỉ khớp `cka-*`. Sinh `~/.ssh/config` theo `clusters` của từng đề (ví dụ trong `prepare-exam-env`) để tên cluster khác cũng `ssh` được.
- Chưa kiểm chứng: MetalLB khi nhiều cluster cùng bật (hiện `env-setup-kind` từ chối); profile lite (chưa đo RAM).

---

## 5. Rủi ro và cách giảm thiểu

| Rủi ro | Mức | Giảm thiểu |
|---|---|---|
| KIND lồng trong docker:dind trên WSL2/cgroup v2 không chạy | Cao | Phase 0 kiểm tra trước. Phương án dự phòng: mount Docker socket của host vào (kém cô lập hơn) |
| Thiếu RAM khi chạy 3 cluster | Cao | Chọn profile lite/full theo từng đề; ghi rõ yêu cầu RAM |
| Warm-up lâu, pull image lỗi mạng | Trung bình | Registry mirror, preload image, volume cache |
| NetworkPolicy không được enforce | Trung bình | Dùng Calico, không dựa vào CNI mặc định |
| Thí sinh làm hỏng hẳn cluster (ví dụ apiserver) | Thấp | Giống đề thật; câu phá hoại chỉ đặt trên c2/c3 |
| Đề cũ bị ảnh hưởng | Thấp | Engine mặc định `k3d`; Phase 1 có bước chạy lại đề cũ |

---

## 6. Quyết định đã chốt
1. **Tài nguyên:** profile **full** (3 cluster, 6 node) là mặc định. Máy 40 GB RAM, Docker Desktop cấp 24 GiB; `k8s-api-server` limit 4 CPU / 10 GB.
2. **Cách vào cluster:** hỗ trợ **cả hai**: `ssh <host>` (giống PSI) và `kubectl config use-context <cluster>`. UI hiển thị cả hai.
3. **cka-003/004:** quyết định **theo từng đề và từng câu** (xem Phase 4).

## 7. Thứ tự thực hiện
Làm tuần tự P0 → P5. Mỗi Phase dừng lại để review và chạy thử trước khi sang Phase tiếp theo. Phase 0 là điểm go/no-go.
