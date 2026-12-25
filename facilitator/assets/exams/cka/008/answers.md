# CKA Exercises

Run the examples from the jumphost. Each exercise specifies its own cluster. Keep the evidence files in /tmp/exam until grading finishes.

## 1. Pod Basics

### Solution

Start on the jumphost. Generate a draft with `k run web -n exercise-01 --image=nginx:1.27 --labels=app=web,tier=frontend --dry-run=client -o yaml` if you prefer to edit a manifest. The commands below apply the complete specification directly.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-01
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: web
  namespace: exercise-01
  labels: {app: web, tier: frontend}
spec:
  containers:
  - name: web
    image: nginx:1.27
    resources:
      requests: {memory: 64Mi, cpu: 100m}
      limits: {memory: 128Mi, cpu: 250m}
YAML
k -n exercise-01 wait --for=condition=Ready pod/web --timeout=150s
k -n exercise-01 get pod web --show-labels
k -n exercise-01 get pod web -o wide
k -n exercise-01 get pod web -o jsonpath='{.status.podIP}' > /tmp/exam/01/ip
k -n exercise-01 label pod web version=v1
k -n exercise-01 label pod web tier-
```

### Verification

```bash
k -n exercise-01 get pod web --show-labels -o wide
k -n exercise-01 describe pod web
cat /tmp/exam/01/ip
```

The IP must match the Pod. Check for `app=web` and `version=v1` without a `tier` label.

### Lỗi thường gặp

- Quên `-n exercise-01` khi chạy `k apply` có thể tạo Pod trong `default`. Dù Pod chạy được, trình chấm vẫn tìm trong namespace đề yêu cầu. Hãy kiểm tra namespace trước khi thao tác hoặc ghi rõ `metadata.namespace` trong manifest.
- `kubectl run` không đặt trực tiếp được các trường tài nguyên này. Hãy sinh YAML bằng `--dry-run=client -o yaml`, lưu ra file, bổ sung `resources` cho container rồi áp dụng manifest.

---

## 2. Multi-Container Pod (Sidecar Logging)

### Solution

Create namespace `exercise-02` and apply a Pod manifest defining `log-agent` under `spec.initContainers` with `restartPolicy: Always` (a native sidecar container). Because native sidecars start before main containers, `log-agent` uses `tail -F` to wait for `/var/log/app/app.log` to be created by `app` and continue following it across rotations. Both containers mount the shared `emptyDir` volume `log-volume` at `/var/log/app`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-02
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: logger
  namespace: exercise-02
spec:
  initContainers:
  - name: log-agent
    image: busybox:1.36
    restartPolicy: Always
    command: ["sh", "-c", "tail -F /var/log/app/app.log"]
    volumeMounts:
    - name: log-volume
      mountPath: /var/log/app
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "while true; do echo \"$(date) - app running\" >> /var/log/app/app.log; sleep 3; done"]
    volumeMounts:
    - name: log-volume
      mountPath: /var/log/app
  volumes:
  - name: log-volume
    emptyDir: {}
YAML
k -n exercise-02 wait --for=condition=Ready pod/logger --timeout=150s
k -n exercise-02 get pod logger
k -n exercise-02 logs logger -c log-agent
```

### Verification

```bash
k -n exercise-02 get pod logger -o wide
k -n exercise-02 logs logger -c log-agent --tail=5
k -n exercise-02 exec logger -c app -- tail -n 5 /var/log/app/app.log
```

The Pod must report `READY 2/2`, and the lines written to `/var/log/app/app.log` by `app` must appear in the logs of `log-agent`.

### Lỗi thường gặp

- Đặt `log-agent` trong `spec.containers` thay vì `spec.initContainers`: container vẫn chạy nhưng không phải native sidecar, do đó không có đảm bảo thứ tự khởi động trước container chính. Native sidecar bắt buộc khai báo trong `spec.initContainers` kèm `restartPolicy: Always` để khởi động trước `app` và tiếp tục chạy song song.
- Dùng `tail -f` (chữ `f` thường) thay vì `tail -F` (chữ `F` hoa): vì native sidecar khởi động trước container `app`, file `/var/log/app/app.log` chưa tồn tại khi `log-agent` bắt đầu chạy nên `tail -f` sẽ báo lỗi hoặc không theo dõi được file. Hãy dùng `tail -F` để chờ file xuất hiện và tiếp tục theo dõi kể cả khi log bị xoay vòng (log rotation).
- Quên gắn cùng một volume `log-volume` vào đúng đường dẫn `/var/log/app` ở cả hai container (hoặc dùng hai `emptyDir` riêng biệt): hai container sẽ có hệ thống file tách rời nên sidecar không thể đọc log của `app`. Hãy kiểm tra `volumeMounts[].name` của cả hai container đều trỏ về đúng `log-volume`.

---

## 3. ConfigMap and Secret

### Solution

Create namespace `exercise-03`, then create ConfigMap `app-config` and Secret `db-creds` using `--from-literal`. Use single quotes around `s3cretP@ss` so the shell passes it literally. Create Pod `app` referencing both objects via `envFrom` to inject all keys as environment variables, and mount `app-config` as a volume at `/etc/config`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-03
k -n exercise-03 create configmap app-config \
  --from-literal=APP_MODE=production \
  --from-literal=LOG_LEVEL=debug
k -n exercise-03 create secret generic db-creds \
  --from-literal=DB_USER=admin \
  --from-literal='DB_PASS=s3cretP@ss'
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: app
  namespace: exercise-03
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    envFrom:
    - configMapRef:
        name: app-config
    - secretRef:
        name: db-creds
    volumeMounts:
    - name: config-vol
      mountPath: /etc/config
  volumes:
  - name: config-vol
    configMap:
      name: app-config
YAML
k -n exercise-03 wait --for=condition=Ready pod/app --timeout=150s
```

### Verification

```bash
k -n exercise-03 exec app -- env | grep -E '^(APP_MODE|LOG_LEVEL|DB_USER|DB_PASS)='
k -n exercise-03 exec app -- ls -la /etc/config/
k -n exercise-03 exec app -- cat /etc/config/APP_MODE
k -n exercise-03 exec app -- cat /etc/config/LOG_LEVEL
```

All four environment variables must match their ConfigMap/Secret values, and `/etc/config/APP_MODE` and `/etc/config/LOG_LEVEL` must contain `production` and `debug`.

### Lỗi thường gặp

- Tham chiếu sai tên ConfigMap hoặc Secret (ví dụ gõ nhầm `app-conf` thay vì `app-config`), hoặc tạo ConfigMap/Secret sau sai namespace: Pod sẽ rơi vào trạng thái `CreateContainerConfigError`. Luôn chạy `kubectl describe pod app -n exercise-03` để xem mục Events trước khi sửa YAML — Kubernetes sẽ ghi rõ chính xác đối tượng nào đang bị thiếu.
- Nhầm lẫn giữa `envFrom` và `env.valueFrom`: `envFrom` nạp toàn bộ các key trong ConfigMap/Secret làm biến môi trường với giữ nguyên tên key, còn `env.valueFrom.configMapKeyRef` (hoặc `secretKeyRef`) chỉ nạp từng key một và có thể đổi tên biến. Khi đề yêu cầu nạp toàn bộ key mà không đổi tên, ưu tiên dùng `envFrom`; nếu đề yêu cầu đổi tên key sang tên biến khác, phải dùng `valueFrom`. Sai lựa chọn thường không báo lỗi lúc apply nhưng tạo sai tên biến môi trường.
- Không bọc nháy đơn giá trị có ký tự đặc biệt khi chạy `--from-literal` (ví dụ mật khẩu chứa `@`, `$`, `!` hoặc khoảng trắng): shell có thể mở rộng biến hoặc tách đối số khiến Secret lưu sai giá trị mà lệnh vẫn thành công. Hãy dùng nháy đơn quanh `'DB_PASS=s3cretP@ss'` rồi xác nhận lại bằng `kubectl exec ... -- env`.
- Quên rằng `mountPath: /etc/config` sẽ ghi đè nội dung thư mục đó nếu container vốn có file bên trong. Với ConfigMap chứa các key riêng lẻ, nếu cần giữ file có sẵn trong thư mục thì phải dùng `subPath` (tuy nhiên lưu ý `subPath` không tự cập nhật khi ConfigMap thay đổi).

---

## 4. RBAC

### Solution

Create namespace `exercise-04` and ServiceAccount `dev-sa` first. Apply Role `pod-manager` with two separate rules (both in the core API group `""`) for `pods` and `services`, then bind it to `dev-sa` using RoleBinding `dev-pod-access`. Next create ClusterRole `node-viewer` (`get`, `list` on `nodes`) and ClusterRoleBinding `dev-node-access` referencing `exercise-04:dev-sa`, then verify allowed, denied, and listed permissions with `kubectl auth can-i`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-04
k -n exercise-04 create serviceaccount dev-sa
k apply -f - <<'YAML'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pod-manager
  namespace: exercise-04
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["get", "list", "watch", "create", "delete"]
- apiGroups: [""]
  resources: ["services"]
  verbs: ["get", "list"]
YAML
k -n exercise-04 create rolebinding dev-pod-access \
  --role=pod-manager \
  --serviceaccount=exercise-04:dev-sa
k create clusterrole node-viewer --verb=get,list --resource=nodes
k create clusterrolebinding dev-node-access \
  --clusterrole=node-viewer \
  --serviceaccount=exercise-04:dev-sa
```

### Verification

```bash
k auth can-i list pods -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i list pods -n default --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i delete services -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i list nodes --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i delete deployments -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
k auth can-i --list -n exercise-04 --as=system:serviceaccount:exercise-04:dev-sa
```

Expected results: `yes` for `list pods` in `exercise-04` and `list nodes`; `no` for `list pods` in `default`, `delete services`, and `delete deployments`.

### Lỗi thường gặp

- Tạo Role và RoleBinding trước nhưng quên tạo ServiceAccount `dev-sa`: Kubernetes vẫn cho tạo RoleBinding trỏ đến tên SA chưa tồn tại, sau đó `kubectl auth can-i` trả về `no` (hoặc dễ làm bạn tưởng rule của Role bị sai và mất thời gian kiểm tra lại YAML). Hãy luôn tạo ServiceAccount trước hoặc kiểm tra `kubectl get sa -n exercise-04`.
- Hiểu nhầm về subresources: cấp `get`, `list` trên `pods` hay `deployments` không tự cấp quyền cho subresource như `pods/log`, `pods/exec`, `pods/portforward`, `deployments/scale` hay `statefulsets/status`. Ví dụ để scale Deployment cần rule riêng với `resources: ["deployments/scale"]` và `verbs: ["patch"]` (hoặc `update`). Hãy kiểm tra rõ bằng `kubectl auth can-i patch deployments/scale --as=...`.
- Hiểu nhầm về wildcard `*`: tài liệu gốc lưu ý nhiều thí sinh tưởng cấp `resources: ["pods"]` (hoặc cấu hình wildcard không đúng API group) là có đủ quyền trên cả subresource. Trong Kubernetes RBAC, `resources: ["*"]` chỉ khớp tài nguyên và subresource trong cùng `apiGroups` của rule đó, còn khai báo `resources: ["pods"]` hoặc `verbs: ["*"]` trên `pods` không bao gồm `pods/log` hay `pods/exec`. Vì vậy, cần liệt kê tường minh subresource cần dùng (ví dụ `["pods", "pods/log"]`) và tránh cấp `*` dư thừa trên bài thi bảo mật.
- Ghi nhầm `apiGroups: ["v1"]` cho tài nguyên core (`pods`, `services`, `nodes`, `namespaces`): trong RBAC, nhóm API core luôn là chuỗi rỗng `apiGroups: [""]`. Dùng `["v1"]` không báo lỗi syntax nhưng quyền không có hiệu lực. Hãy kiểm tra nhóm API của bất kỳ resource nào bằng `kubectl api-resources`.
- Viết sai định dạng `--as`: truyền `--as=dev-sa` sẽ bị hiểu là user thường thay vì ServiceAccount và trả về `no` mà không báo lỗi cú pháp. Định dạng bắt buộc là `--as=system:serviceaccount:<namespace>:<sa-name>`.
- Cấp quyền khác nhau cho `pods` và `services` nhưng dùng cờ CLI `kubectl create role`: một lệnh `--verb=... --resource=pods,services` gộp chung cùng tập verb cho cả hai resource (cấp dư quyền `create/delete/watch` trên `services`). Khi hai resource có danh sách verb khác nhau, hãy viết manifest YAML với từng block rule riêng biệt.

---

## 5. NetworkPolicy

### Solution

Namespace `exercise-05` and the `frontend`, `backend`, and `attacker` Pods are pre-created by setup. Check the CoreDNS namespace and Pod labels first (`kubernetes.io/metadata.name=kube-system` and `k8s-app=kube-dns`), verify baseline HTTP connectivity from `frontend` to `backend`, and apply NetworkPolicy `backend-policy` with both `Ingress` and `Egress` policyTypes. Put `namespaceSelector` and `podSelector` in the same `to` list entry so Kubernetes combines them with logical AND.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
BACKEND_IP=$(k -n exercise-05 get pod backend -o jsonpath='{.status.podIP}')
k -n exercise-05 exec frontend -- wget -qO- -T 3 "http://$BACKEND_IP"
k -n kube-system get pods -l k8s-app=kube-dns --show-labels
k apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: backend-policy
  namespace: exercise-05
spec:
  podSelector:
    matchLabels:
      role: backend
  policyTypes:
  - Ingress
  - Egress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
  egress:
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
YAML
```

### Verification

```bash
BACKEND_IP=$(k -n exercise-05 get pod backend -o jsonpath='{.status.podIP}')
k -n exercise-05 exec frontend -- wget -qO- -T 3 "http://$BACKEND_IP"
k -n exercise-05 exec frontend -- nslookup kubernetes.default.svc.cluster.local
k -n exercise-05 exec attacker -- wget -qO- -T 3 "http://$BACKEND_IP"
k -n exercise-05 exec backend -- getent ahosts kubernetes.default.svc.cluster.local
```

`frontend` must reach `backend` and resolve DNS, `attacker` must time out / fail, and `backend` must resolve DNS via CoreDNS while non-DNS egress (for example port 443 to the `kubernetes` Service IP) is blocked.

### Lỗi thường gặp

- Khai báo `policyTypes: [Ingress, Egress]` nhưng quên rule egress cho DNS (hoặc chỉ mở UDP 53 mà quên TCP 53): khi đã bật `Egress` trong `policyTypes`, toàn bộ lưu lượng đi ra khỏi Pod bị chặn mặc định, làm `backend` không phân giải được tên Service qua CoreDNS (và các truy vấn DNS lớn hoặc fallback TCP sẽ hỏng). Hãy luôn viết rule egress cho CoreDNS cả `UDP` lẫn `TCP` cổng `53` ngay từ đầu.
- Nhầm toán tử AND và OR giữa `namespaceSelector` và `podSelector`: viết hai selector trong **cùng một phần tử** dưới `to:`/`from:` (chỉ một dấu gạch `-` ở đầu) là **AND** (phải thỏa cả hai điều kiện). Tách thành hai dấu gạch `-` riêng biệt là **OR** (chỉ cần thỏa một trong hai), khiến policy vô tình mở toàn bộ Pod trong `kube-system` hoặc mọi Pod có label `k8s-app=kube-dns` ở bất kỳ namespace nào.
- Ghi nhầm label namespace của `kube-system` hoặc label của CoreDNS: không phải cụm nào cũng đặt cùng label tùy chỉnh, nhưng Kubernetes tự gắn `kubernetes.io/metadata.name=kube-system`. Luôn kiểm tra bằng `kubectl get ns kube-system --show-labels` và `kubectl -n kube-system get pods -l k8s-app=kube-dns --show-labels` trước khi áp dụng policy.
- Nghĩ rằng tạo NetworkPolicy xong là chắc chắn có hiệu lực mà không thử cả chiều cho phép lẫn chiều bị chặn (hoặc không kiểm tra CNI): nếu `attacker` vẫn truy cập được `backend`, có thể `podSelector` sai label, nhầm AND/OR, hoặc CNI không hỗ trợ enforce NetworkPolicy (ví dụ cụm mặc định không dùng Calico/Cilium). Hãy kiểm tra Pod CNI (Calico) và thử probe cả hai phía sau khi áp dụng.

---

## 6. Deployment Rolling Update and Rollback

### Solution

Create namespace `exercise-06` and apply Deployment `webapp` with 3 replicas, image `nginx:1.28`, and `RollingUpdate` (`maxSurge: 1`, `maxUnavailable: 0`). Annotate `kubernetes.io/change-cause` after the initial deploy, update the image to `nginx:1.29`, update `kubernetes.io/change-cause` using `--overwrite`, check rollout history, and roll back to `nginx:1.28` with `kubectl rollout undo`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-06
k apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: webapp
  namespace: exercise-06
spec:
  replicas: 3
  selector:
    matchLabels:
      app: webapp
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  template:
    metadata:
      labels:
        app: webapp
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
YAML
k -n exercise-06 annotate deployment webapp kubernetes.io/change-cause="initial deploy nginx:1.28"
k -n exercise-06 rollout status deployment/webapp --timeout=150s
k -n exercise-06 set image deployment/webapp nginx=nginx:1.29
k -n exercise-06 annotate deployment webapp kubernetes.io/change-cause="update to nginx:1.29" --overwrite
k -n exercise-06 rollout status deployment/webapp --timeout=150s
k -n exercise-06 rollout history deployment/webapp
k -n exercise-06 rollout undo deployment/webapp
k -n exercise-06 rollout status deployment/webapp --timeout=150s
```

### Verification

```bash
k -n exercise-06 get deploy webapp
k -n exercise-06 get rs
k -n exercise-06 rollout history deployment/webapp
k -n exercise-06 get deploy webapp -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
```

Deployment `webapp` must show `3/3` Ready on `nginx:1.28`, revision `3` (or higher), and retain the previous `nginx:1.29` ReplicaSet scaled down to `0`.

### Lỗi thường gặp

- Dùng cờ `--record` theo tài liệu cũ: `--record` đã bị deprecated và loại bỏ trên các phiên bản Kubernetes mới (như v1.35–v1.37), nên cột `CHANGE-CAUSE` sẽ hiện `<none>` hoặc báo lỗi cờ không tồn tại. Cách đúng là gắn annotation `kubernetes.io/change-cause` trực tiếp lên Deployment bằng `kubectl annotate`.
- Bất ngờ khi số revision nhảy sau `kubectl rollout undo`: thao tác rollback không xóa revision 2 để quay về đánh số `1, 2`, mà tái sử dụng ReplicaSet cũ khớp hash rồi nâng revision của nó thành `N+1` (ví dụ sau khi undo từ rev 2 về rev 1, lịch sử sẽ là rev `2` và `3`). Đừng tưởng rollback bị lỗi.
- Quên `--overwrite` ở lần `kubectl annotate` thứ hai: annotation `kubernetes.io/change-cause` nằm trên đối tượng Deployment (không phải riêng từng revision), nên khi đổi image từ `nginx:1.28` lên `nginx:1.29`, key này vẫn tồn tại. Lần đầu chưa có key nên không cần `--overwrite`, nhưng lần thứ hai nếu thiếu `--overwrite` lệnh sẽ báo lỗi `already has a value` và không cập nhật nguyên nhân thay đổi.

---

## 7. StatefulSet Deployment

### Solution

Create namespace `exercise-07`, headless Service `mysql`, and StatefulSet `mysql` with 3 replicas, `nginx:1.28`, and a `1Gi` `ReadWriteOnce` `volumeClaimTemplates` entry named `data`. Wait for ordered startup, capture `sts-3.json`, `pods-3.json`, and DNS lookup output from a temporary `busybox:1.37` Pod. Delete `mysql-1` and capture its recreated JSON, scale `3 -> 4 -> 2` while saving `sts-4.json` and `sts-2.json`, then delete the StatefulSet while keeping the headless Service and all four PVCs (`data-mysql-0`..`data-mysql-3`).

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/07
k create namespace exercise-07
k apply -f - <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: mysql
  namespace: exercise-07
  labels:
    app: mysql
spec:
  ports:
  - port: 3306
    name: mysql
  clusterIP: None
  selector:
    app: mysql
---
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: mysql
  namespace: exercise-07
spec:
  serviceName: mysql
  replicas: 3
  selector:
    matchLabels:
      app: mysql
  template:
    metadata:
      labels:
        app: mysql
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
        ports:
        - containerPort: 3306
          name: mysql
        volumeMounts:
        - name: data
          mountPath: /data
  volumeClaimTemplates:
  - metadata:
      name: data
    spec:
      accessModes: ["ReadWriteOnce"]
      resources:
        requests:
          storage: 1Gi
YAML
k -n exercise-07 rollout status statefulset/mysql --timeout=180s
k -n exercise-07 get statefulset mysql -o json > /tmp/exam/07/sts-3.json
k -n exercise-07 get pods -l app=mysql -o json > /tmp/exam/07/pods-3.json
k -n exercise-07 run dns-check --image=busybox:1.37 --restart=Never \
  --command -- nslookup mysql-0.mysql.exercise-07.svc.cluster.local
k -n exercise-07 wait --for=jsonpath='{.status.phase}'=Succeeded pod/dns-check --timeout=120s
k -n exercise-07 logs pod/dns-check > /tmp/exam/07/dns.txt
k -n exercise-07 delete pod dns-check --ignore-not-found --timeout=60s
k -n exercise-07 delete pod mysql-1 --timeout=120s
for _ in $(seq 1 30); do k -n exercise-07 get pod mysql-1 >/dev/null 2>&1 && break; sleep 1; done
k -n exercise-07 wait --for=condition=Ready pod/mysql-1 --timeout=150s
k -n exercise-07 get pod mysql-1 -o json > /tmp/exam/07/mysql-1-after.json
k -n exercise-07 scale statefulset mysql --replicas=4
k -n exercise-07 rollout status statefulset/mysql --timeout=180s
k -n exercise-07 get statefulset mysql -o json > /tmp/exam/07/sts-4.json
k -n exercise-07 scale statefulset mysql --replicas=2
k -n exercise-07 rollout status statefulset/mysql --timeout=180s
k -n exercise-07 wait --for=delete pod/mysql-2 pod/mysql-3 --timeout=120s
k -n exercise-07 get statefulset mysql -o json > /tmp/exam/07/sts-2.json
k -n exercise-07 delete statefulset mysql --timeout=120s
k -n exercise-07 get pvc
```

### Verification

```bash
k -n exercise-07 get svc mysql
k -n exercise-07 get pvc
k -n exercise-07 get statefulset mysql || echo "StatefulSet deleted as expected"
ls -la /tmp/exam/07/
cat /tmp/exam/07/dns.txt
```

StatefulSet `mysql` and its Pods must be gone, Service `mysql` must still have `clusterIP: None`, PVCs `data-mysql-0` through `data-mysql-3` must remain `Bound`, and all six snapshot files must exist in `/tmp/exam/07/`.

### Lỗi thường gặp

- Xóa hoặc quên tạo headless Service (`clusterIP: None`): StatefulSet không phải chỉ là Deployment có tên Pod cố định; headless Service mới là nền tảng tạo ra DNS ổn định dạng `<pod>.<service>.<ns>.svc.cluster.local`. Nếu thiếu hoặc sai `serviceName`, lệnh `nslookup mysql-0.mysql.exercise-07.svc.cluster.local` sẽ thất bại.
- Ngạc nhiên khi scale down StatefulSet bị xóa theo thứ tự ngược (`mysql-3`, `mysql-2` trước): với mặc định `OrderedReady`, StatefulSet khởi động tăng dần (`0 -> 1 -> 2`) và thu nhỏ giảm dần (`3 -> 2`) để đảm bảo database/hệ phân tán tắt an toàn.
- Tưởng xóa StatefulSet sẽ xóa luôn dữ liệu/PVC: Kubernetes **không** tự xóa PVC khi xóa StatefulSet hoặc thu nhỏ replicas (`whenDeleted`/`whenScaled` mặc định là `Retain`), nên `data-mysql-0..3` vẫn ở trạng thái `Bound` để tái gắn lại dữ liệu khi tạo lại StatefulSet cùng tên. Đừng chạy `kubectl delete pvc --all` trong bước xác minh.
- Ghi đè hoặc xóa nhầm snapshot trước khi kiểm chứng xong, hoặc chạy `kubectl delete pod mysql-1` mà quên chờ Pod mới tạo lại trước khi `wait --for=condition=Ready`: `mysql-1-after.json` phải mang UID khác `mysql-1` trong `pods-3.json` nhưng vẫn gắn đúng `data-mysql-1` và cùng `ownerReferences` UID của StatefulSet.

---

## 8. Node Drain and Cordon

### Solution

Start on the jumphost targeting context `cka-c2`. This cluster has one schedulable control-plane node (`cka-c2-control-plane`) and one worker node (`cka-c2-worker`). Save each requested JSON snapshot as you move through cordon, drain, uncordon, and scale so the transient states remain verifiable even if `cka-c2-worker` is later drained for maintenance in another task.

### Commands / YAML

```bash
k() { kubectl --context cka-c2 "$@"; }
mkdir -p /tmp/exam/08

# 1. List nodes and identify the worker
k get nodes

# 2. Cordon the worker and save the cordoned node snapshot
k cordon cka-c2-worker
k get nodes
k get node cka-c2-worker -o json > /tmp/exam/08/node-cordoned.json

# 3. Create namespace and Deployment, then wait and snapshot Pod placement
k create namespace exercise-08
k -n exercise-08 create deployment drain-test --image=nginx:1.27 --replicas=3
k -n exercise-08 rollout status deployment/drain-test --timeout=150s
k -n exercise-08 get pods -o wide
k -n exercise-08 get pods -o json > /tmp/exam/08/pods-before-drain.json

# 4. Drain the worker (handling DaemonSets and emptyDir data)
k drain cka-c2-worker --ignore-daemonsets --delete-emptydir-data

# 5. Verify only DaemonSet Pods remain on the worker and snapshot them
k get pods -A --field-selector spec.nodeName=cka-c2-worker
k get pods -A --field-selector spec.nodeName=cka-c2-worker -o json > /tmp/exam/08/pods-after-drain.json

# 6. Uncordon the worker
k uncordon cka-c2-worker
k get nodes

# 7. Scale to 6 replicas, wait for Ready, and snapshot final placement
k -n exercise-08 scale deployment drain-test --replicas=6
k -n exercise-08 rollout status deployment/drain-test --timeout=150s
k -n exercise-08 get pods -o wide
k -n exercise-08 get pods -o json > /tmp/exam/08/pods-after-scale.json
```

### Verification

```bash
k get nodes
k -n exercise-08 get deployment drain-test
k -n exercise-08 get pods -o wide
jq -r '.spec.unschedulable' /tmp/exam/08/node-cordoned.json
jq -r '.items[] | "\(.metadata.name)\t\(.spec.nodeName)"' /tmp/exam/08/pods-before-drain.json
jq -r '.items[] | "\(.metadata.namespace)/\(.metadata.name)\t\(.metadata.ownerReferences[0].kind // "none")"' /tmp/exam/08/pods-after-drain.json
jq -r '.items[] | "\(.metadata.name)\t\(.spec.nodeName)"' /tmp/exam/08/pods-after-scale.json
```

Confirm `node-cordoned.json` has `unschedulable: true`, `pods-before-drain.json` shows 3 Ready Pods not on `cka-c2-worker`, `pods-after-drain.json` lists only `DaemonSet` Pods on `cka-c2-worker`, `cka-c2-worker` is `Ready` without `SchedulingDisabled`, and `pods-after-scale.json` shows 6 Ready Pods with at least one on `cka-c2-worker`.

### Lỗi thường gặp

- Chạy `kubectl drain cka-c2-worker` mà thiếu `--ignore-daemonsets` sẽ thất bại ngay lập tức vì DaemonSet Pod (như `kindnet`, `kube-proxy`) được gắn cố định vào node và không thể bị evict qua lệnh drain. Hãy luôn kèm cả `--ignore-daemonsets --delete-emptydir-data` khi bảo trì node để tránh bị chặn bởi DaemonSet hoặc volume `emptyDir` cục bộ.
- Nhầm lẫn giữa `cordon` và `drain`: `kubectl cordon` chỉ đánh dấu node là `SchedulingDisabled` để **không lập lịch thêm Pod mới**, hoàn toàn **không evict** các Pod đang chạy trên node đó. Muốn vừa khóa lập lịch vừa di chuyển toàn bộ workload (trừ DaemonSet) sang node khác, bạn phải dùng `kubectl drain`.
- Quên chạy `kubectl uncordon cka-c2-worker` trước khi scale lên `6` replicas khiến toàn bộ 3 Pod mới đều dồn lên `cka-c2-control-plane` thay vì phân bổ sang worker. Hãy kiểm tra `kubectl get nodes` không còn chữ `SchedulingDisabled` trước khi scale.
- Trong môi trường có nhiều lệnh drain nối tiếp (ví dụ nâng cấp node ở câu khác), nếu quên lưu các file snapshot JSON đúng thời điểm thì trạng thái tạm thời sẽ mất khi cluster thay đổi. Lưu đúng `node-cordoned.json`, `pods-before-drain.json`, `pods-after-drain.json` và `pods-after-scale.json` ngay sau từng bước.
- Cũng lưu ý rằng một số hướng dẫn cũ dùng cờ `--delete-local-data` (đã deprecated và bỏ trên Kubernetes mới). Trên Kubernetes v1.37, luôn dùng `--delete-emptydir-data`.

---

## 9. kubeadm Cluster Upgrade

### Solution

Upgrade the `cka-c2` cluster offline from `v1.36.4` to `v1.37.0` using `/opt/k8s-v1.37.0/` on both nodes. Always upgrade `cka-c2-control-plane` first (`kubeadm upgrade apply v1.37.0 -y`), bring it back `Ready` and uncordoned, and only then drain and upgrade `cka-c2-worker` (`kubeadm upgrade node`). Because `cka-c2` is offline, pass `v1.37.0` explicitly to `kubeadm upgrade plan` and install the staged binaries directly with `install -m 0755` instead of `apt-get`.

### Commands / YAML

```bash
k() { kubectl --context cka-c2 "$@"; }

# 1. Check current versions
k get nodes
ckx-node cka-c2-control-plane kubeadm version -o short

# 2. Drain control plane, upgrade kubeadm and control plane components
k drain cka-c2-control-plane --ignore-daemonsets --delete-emptydir-data
ssh cka-c2-control-plane
# (Run inside cka-c2-control-plane)
install -m 0755 /opt/k8s-v1.37.0/kubeadm /usr/bin/kubeadm
kubeadm version -o short
kubeadm upgrade plan v1.37.0
kubeadm upgrade apply v1.37.0 -y
install -m 0755 /opt/k8s-v1.37.0/kubelet /usr/bin/kubelet
install -m 0755 /opt/k8s-v1.37.0/kubectl /usr/bin/kubectl
systemctl daemon-reload
systemctl restart kubelet
systemctl is-active kubelet
kubelet --version
kubectl version --client
exit

# Wait for control plane to report v1.37.0 Ready, then uncordon
k get nodes
k uncordon cka-c2-control-plane

# 3. Drain worker, install v1.37.0 binaries, run kubeadm upgrade node
k drain cka-c2-worker --ignore-daemonsets --delete-emptydir-data
ssh cka-c2-worker
# (Run inside cka-c2-worker)
install -m 0755 /opt/k8s-v1.37.0/kubeadm /usr/bin/kubeadm
install -m 0755 /opt/k8s-v1.37.0/kubelet /usr/bin/kubelet
install -m 0755 /opt/k8s-v1.37.0/kubectl /usr/bin/kubectl
kubeadm upgrade node
systemctl daemon-reload
systemctl restart kubelet
systemctl is-active kubelet
kubeadm version -o short
kubelet --version
kubectl version --client
exit

# 4. Uncordon worker and verify cluster and workload
k uncordon cka-c2-worker
k get nodes
k -n exercise-09 get deployment upgrade-web
```

### Verification

```bash
k get nodes -o wide
k -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' | grep kubernetesVersion
k -n kube-system get pods -o wide | grep cka-c2-control-plane
k -n exercise-09 get deployment upgrade-web
ckx-node cka-c2-control-plane 'kubeadm version -o short; kubelet --version; kubectl version --client; systemctl is-active kubelet'
ckx-node cka-c2-worker 'kubeadm version -o short; kubelet --version; kubectl version --client; systemctl is-active kubelet'
```

Both nodes must show `Ready` (no `SchedulingDisabled`) and `v1.37.0`, all control-plane static Pods must run `v1.37.0` images and be `Ready`, `kubeadm-config` must record `v1.37.0`, and `exercise-09/upgrade-web` must report `2/2` available.

### Lỗi thường gặp

- Sau khi thay binary `kubelet`, dịch vụ `kubelet` không tự nhận cấu hình/unit mới nếu quên chạy `systemctl daemon-reload` trước `systemctl restart kubelet`. Luôn chạy `systemctl daemon-reload` rồi mới `systemctl restart kubelet` theo đúng thứ tự trên cả control plane lẫn worker.
- Trên worker node lại chạy nhầm `kubeadm upgrade apply v1.37.0` thay vì `kubeadm upgrade node`. Lệnh `apply` chỉ dùng cho control-plane node đầu tiên; trên worker node lệnh sẽ chạy dở rồi báo lỗi khó hiểu. Luôn dùng `kubeadm upgrade node` trên worker (và các control-plane phụ nếu có).
- Nâng cấp worker trước khi `drain` làm các Pod đang chạy trên node bị giết đột ngột giữa chừng khi `kubelet` restart. Thứ tự an toàn bắt buộc là: `drain` -> thay binary & `kubeadm upgrade node` -> `daemon-reload` & `restart kubelet` -> `uncordon`.
- Chạy `kubeadm upgrade plan` không truyền version mục tiêu (`v1.37.0`) khiến `kubeadm` cố truy cập Internet để tra cứu bản mới nhất và treo hoặc lỗi trong cụm offline. Luôn ghi rõ `kubeadm upgrade plan v1.37.0` và nâng cấp `kubeadm` lên `v1.37.0` trước khi chạy `upgrade apply` (vì `kubeadm` cũ từ chối nâng cấp lên version mới hơn chính nó).
- Quên chạy `kubectl uncordon` sau khi nâng cấp control plane hoặc worker làm node kẹt ở trạng thái `SchedulingDisabled`, hoặc cố dùng `apt-get install` thay vì `/opt/k8s-v1.37.0/` trong cụm KIND offline. Ngoài ra, dùng `cp` đè trực tiếp binary đang chạy có thể gặp lỗi `Text file busy`; hãy dùng `install -m 0755 /opt/k8s-v1.37.0/<bin> /usr/bin/<bin>` để thay thế an toàn.

---

## 10. Static Pod

### Solution

Inspect `/var/lib/kubelet/config.yaml` on `cka-c1-worker` (ignoring commented lines) to discover the active `staticPodPath`. Write `static-web.yaml` directly into that directory, capture the mirror Pod JSON once Ready, delete the mirror Pod via `kubectl` and capture the recreated mirror Pod JSON (which has a brand-new UID), then remove the manifest file so the Pod truly terminates and capture the empty PodList.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/10

# 1. Discover the active staticPodPath on cka-c1-worker
spath=$(ckx-node cka-c1-worker "grep -v '^[[:space:]]*#' /var/lib/kubelet/config.yaml | sed -n 's/^[[:space:]]*staticPodPath:[[:space:]]*\([^#]*\).*/\1/p' | head -n 1 | tr -d '\"'\'' \r'")
printf '%s\n' "$spath" > /tmp/exam/10/static-pod-path
cat /tmp/exam/10/static-pod-path

# 2. Write the static Pod manifest on cka-c1-worker
ckx-node cka-c1-worker <<NODE
cat > "$spath/static-web.yaml" <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: static-web
  namespace: default
  labels:
    app: static-web
spec:
  containers:
  - name: web
    image: nginx:1.27
    ports:
    - containerPort: 80
YAML
NODE

# 3. Wait for the mirror Pod to be Ready and save created.json
k -n default wait --for=create pod/static-web-cka-c1-worker --timeout=90s
k -n default wait --for=condition=Ready pod/static-web-cka-c1-worker --timeout=120s
k -n default get pod static-web-cka-c1-worker -o json > /tmp/exam/10/created.json
orig_uid=$(jq -r '.metadata.uid' /tmp/exam/10/created.json)

# 4. Delete via kubectl, wait for kubelet to recreate it with a new UID, save recreated.json
k -n default delete pod static-web-cka-c1-worker --wait=true
for _ in $(seq 1 40); do
  cur_uid=$(k -n default get pod static-web-cka-c1-worker -o jsonpath='{.metadata.uid}' 2>/dev/null || true)
  cur_ready=$(k -n default get pod static-web-cka-c1-worker -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [ -n "$cur_uid" ] && [ "$cur_uid" != "$orig_uid" ] && [ "$cur_ready" = "True" ]; then
    break
  fi
  sleep 2
done
k -n default get pod static-web-cka-c1-worker -o json > /tmp/exam/10/recreated.json

# 5. Remove the manifest file, wait until the mirror Pod disappears, save deleted.json
ckx-node cka-c1-worker rm -f "$spath/static-web.yaml"
for _ in $(seq 1 40); do
  if ! k -n default get pod static-web-cka-c1-worker >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
k -n default get pods --field-selector metadata.name=static-web-cka-c1-worker -o json > /tmp/exam/10/deleted.json
```

### Verification

```bash
cat /tmp/exam/10/static-pod-path
jq -r '.metadata.name, .metadata.uid, .metadata.annotations["kubernetes.io/config.source"]' /tmp/exam/10/created.json
jq -r '.metadata.name, .metadata.uid, .metadata.annotations["kubernetes.io/config.source"]' /tmp/exam/10/recreated.json
jq '.items | length' /tmp/exam/10/deleted.json
ckx-node cka-c1-worker ls -la "$(cat /tmp/exam/10/static-pod-path)"
k -n default get pods --field-selector metadata.name=static-web-cka-c1-worker
```

Confirm `created.json` and `recreated.json` have `kubernetes.io/config.source: file`, `recreated.json` has a different `.metadata.uid` than `created.json`, `deleted.json` has `0` items, and neither `static-web.yaml` nor `static-web-cka-c1-worker` exists anymore.

### Lỗi thường gặp

- **Không thể xóa static Pod bằng `kubectl`:** Lệnh `kubectl delete pod static-web-cka-c1-worker` chỉ xóa mirror Pod trên API server; kubelet trực tiếp quản lý static Pod từ file manifest nên sẽ tự tạo lại mirror Pod mới (với UID khác) ngay sau vài giây. Muốn xóa hẳn, bắt buộc SSH vào `cka-c1-worker` và xóa file `static-web.yaml` trong `staticPodPath`.
- **Không kiểm tra `staticPodPath` thực tế:** Nhiều thí sinh theo thói quen đặt thẳng manifest vào `/etc/kubernetes/manifests/` mà không kiểm tra `/var/lib/kubelet/config.yaml`. Nếu môi trường thi đổi sang thư mục khác hoặc gõ sai đường dẫn, kubelet sẽ không bao giờ quét thấy Pod. Luôn kiểm tra trường `staticPodPath` đang hoạt động trước.
- **Chú thích (comment) trong cấu hình kubelet dễ gây nhầm lẫn:** Các dòng bắt đầu bằng `#` (ví dụ `# staticPodPath: ...` hoặc `# --feature-gates=...`) không có hiệu lực thực thi nhưng dễ làm đọc nhầm giá trị thật. Khi tra cứu file `/var/lib/kubelet/config.yaml`, hãy lọc bỏ comment bằng `grep -v '^[[:space:]]*#'` để chắc chắn nhìn đúng cấu hình mà kubelet đang chạy.
- **Tên static Pod luôn được nối thêm tên node:** Tạo manifest có `metadata.name: static-web` nhưng chạy `kubectl get pod static-web` sẽ báo `NotFound` vì kubelet tự đặt tên mirror Pod là `static-web-<tên-node>` (ở đây là `static-web-cka-c1-worker`). Hãy tìm bằng `kubectl get pods -A | grep static-web` hoặc chỉ định đủ tên có hậu tố node.
- **Kubelet cần vài giây để quét thư mục manifest:** Vừa tạo hoặc vừa xóa file xong mà kiểm tra ngay có thể thấy Pod chưa xuất hiện (hoặc chưa mất). Đừng vội nghĩ cấu hình sai — hãy chờ vài giây (hoặc dùng vòng lặp/lệnh `wait`) để kubelet kịp đồng bộ với API server.

---

## 11. Troubleshoot Cluster Components

### Solution

Work strictly with context `cka-c5`, targeting `cka-c5-worker` (never `cka-c5-worker2`) for kubelet and `kube-proxy`, and `cka-c5-control-plane` for CoreDNS and API server audit logs. Restore `kubelet` on `cka-c5-worker`, fix the invalid `kubernetes_broken` plugin directive in `kube-system/coredns` and roll out CoreDNS, record the `kube-proxy` evidence from `cka-c5-worker`, and extract the audit flags plus the real `403` RBAC-denied event for `system:serviceaccount:exercise-11:audit-reader`.

### Commands / YAML

```bash
k() { kubectl --context cka-c5 "$@"; }
mkdir -p /tmp/exam/11

# Scenario A: Restore kubelet on cka-c5-worker (do not touch cka-c5-worker2)
ckx-node cka-c5-worker 'systemctl status kubelet --no-pager || true; journalctl -u kubelet --no-pager -n 30'
ckx-node cka-c5-worker 'systemctl enable --now kubelet && systemctl is-active kubelet'
k wait --for=condition=Ready node/cka-c5-worker --timeout=120s

# Scenario B: Inspect and fix CoreDNS Corefile, then restart CoreDNS
k -n kube-system get pods -l k8s-app=kube-dns -o wide
k -n kube-system logs -l k8s-app=kube-dns --tail=30 || true
k -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns
patch=$(k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' \
  | sed 's/kubernetes_broken/kubernetes/g' \
  | jq -Rs '{data:{Corefile:.}}')
k -n kube-system patch configmap coredns --type=merge -p "$patch"
k -n kube-system rollout restart deployment/coredns
k -n kube-system rollout status deployment/coredns --timeout=120s
# Allow the Service endpoints and kube-proxy rules to catch up with the rollout.
wait_for_dns() {
  for attempt in {1..15}; do
    if k -n exercise-11 exec dns-test -- nslookup "$1"; then return 0; fi
    sleep 2
  done
  echo "DNS lookup failed for $1" >&2
  return 1
}
wait_for_dns kubernetes.default.svc.cluster.local
wait_for_dns svc-target.exercise-11.svc.cluster.local

# Scenario C: Verify kube-proxy on cka-c5-worker and save evidence
k -n kube-system get ds kube-proxy
kp_pod=$(k -n kube-system get pods -l k8s-app=kube-proxy --field-selector spec.nodeName=cka-c5-worker -o json \
  | jq -r '[.items[] | select((.metadata.deletionTimestamp // "") == "")][0].metadata.name')
k -n kube-system logs "$kp_pod" --tail=20
k -n kube-system get pod "$kp_pod" -o json > /tmp/exam/11/kube-proxy-pod.json
kp_mode=$(k -n kube-system get configmap kube-proxy -o jsonpath='{.data.config\.conf}' \
  | grep -v '^[[:space:]]*#' \
  | sed -n 's/^[[:space:]]*mode:[[:space:]]*//p' | head -n 1 | tr -d '"'\'' \r')
[ -n "$kp_mode" ] || kp_mode=iptables
printf '%s\n' "$kp_mode" > /tmp/exam/11/kube-proxy-mode
svc_ip=$(k -n exercise-11 get service svc-target -o jsonpath='{.spec.clusterIP}')
if [ "$kp_mode" = "nftables" ]; then
  ckx-node cka-c5-worker nft list ruleset | tr -d '\r' | grep -F -- "$svc_ip" > /tmp/exam/11/svc-target-rules.txt
else
  ckx-node cka-c5-worker iptables-save | tr -d '\r' | grep -F -- "$svc_ip" > /tmp/exam/11/svc-target-rules.txt
fi

# Scenario D: Inspect kube-apiserver audit flags and extract the 403 RBAC event
manifest=$(ckx-node cka-c5-control-plane cat /etc/kubernetes/manifests/kube-apiserver.yaml | tr -d '\r')
audit_log=$(printf '%s\n' "$manifest" | sed -n "s/.*--audit-log-path=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1)
audit_policy=$(printf '%s\n' "$manifest" | sed -n "s/.*--audit-policy-file=\\([^\"'[:space:]]*\\).*/\\1/p" | head -n 1)
printf '%s\n' "$audit_log" > /tmp/exam/11/audit-log-path
printf '%s\n' "$audit_policy" > /tmp/exam/11/audit-policy-file
ckx-node cka-c5-control-plane grep -F 'system:serviceaccount:exercise-11:audit-reader' "$audit_log" \
  | tr -d '\r' \
  | jq -Rc 'fromjson? | select(.stage=="ResponseComplete" and .responseStatus.code==403 and .user.username=="system:serviceaccount:exercise-11:audit-reader" and .objectRef.resource=="secrets" and .objectRef.namespace=="exercise-11")' \
  | tail -n 1 > /tmp/exam/11/denied-audit-event.json
```

### Verification

```bash
k get node cka-c5-worker
k -n kube-system get pods -l k8s-app=kube-dns -o wide
k -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns
k -n exercise-11 exec dns-test -- nslookup svc-target.exercise-11.svc.cluster.local
cat /tmp/exam/11/kube-proxy-mode
head -n 5 /tmp/exam/11/svc-target-rules.txt
cat /tmp/exam/11/audit-log-path /tmp/exam/11/audit-policy-file
jq '{auditID, verb, user: .user.username, resource: .objectRef.resource, namespace: .objectRef.namespace, code: .responseStatus.code}' /tmp/exam/11/denied-audit-event.json
```

Confirm `cka-c5-worker` is `Ready`, CoreDNS is `Ready` on `cka-c5-control-plane` and DNS resolves both Services, `kube-proxy` evidence matches `cka-c5-worker` and the live `svc-target` ClusterIP, and `denied-audit-event.json` matches a live `403` audit record in `/var/log/kubernetes/audit.log`.

### Lỗi thường gặp

- **Bẫy `kubelet`:** Phản xạ đầu tiên khi thấy node `NotReady` là chạy `kubectl describe node` trên control plane — lệnh đó chỉ hiện condition tổng quát chứ không cho thấy nguyên nhân gốc. Hãy vào thẳng node lỗi (`cka-c5-worker`, tránh nhầm `cka-c5-worker2`) và xem `systemctl status kubelet` cùng `journalctl -u kubelet`.
- **Hiểu nhầm về `ps aux | grep kubelet`:** Tiến trình `kubelet` có thể có PID/đường dẫn khác nhau tùy cách cài đặt hoặc môi trường container. Không nên chỉ dựa vào `ps aux`; luôn dùng `systemctl status kubelet` và `systemctl is-active kubelet` để biết trạng thái chuẩn xác của service.
- **Bẫy CoreDNS và `resolv.conf`:** `nslookup` lỗi không phải lúc nào cũng do CoreDNS chết. Trước khi kết luận, hãy kiểm tra `/etc/resolv.conf` bên trong Pod (đảm bảo trỏ đúng IP `kube-dns` và `NetworkPolicy` không chặn UDP/TCP 53), kiểm tra log CoreDNS, ConfigMap `coredns`, và ready addresses của `kube-dns`.
- **Bẫy thứ tự `search` domain của CoreDNS:** Trên Kubernetes mới, CoreDNS tuân thủ thứ tự search domain trong `/etc/resolv.conf` (thường được sinh từ cờ `--cluster-domain` của kubelet). Cấu hình sai search domain có thể gây timeout âm thầm vì client gửi quá nhiều truy vấn SRV/A thừa trước khi ra tới tên đầy đủ.
- **Quên khởi động lại CoreDNS hoặc kẹt Pod cũ khi sửa ConfigMap:** Sửa `ConfigMap coredns` xong mà không chạy `kubectl rollout restart deployment/coredns` sẽ khiến tiến trình CoreDNS giữ nguyên cấu hình lỗi trong bộ nhớ hoặc phải chờ reload chậm. Sau khi sửa `kubernetes_broken` thành `kubernetes`, luôn rollout restart và chờ tất cả Pod CoreDNS `Ready`.
- **Bẫy `kube-proxy`:** Không phải cụm Kubernetes nào cũng chạy `kube-proxy` (các cụm dùng eBPF data plane như Cilium có thể thay thế hoàn toàn). Đồng thời trên cụm dùng `nftables`, `iptables-save` sẽ không chứa rule của Service — hãy đọc trường `mode` trong `ConfigMap kube-system/kube-proxy` trước khi chọn `iptables-save` hay `nft list ruleset`, và đảm bảo lấy đúng Pod/rule trên `cka-c5-worker` thay vì `cka-c5-worker2`.
- **Bẫy audit log JSON và sai tên trường:** Tìm kiếm bằng `grep "error"` gần như không ra gì vì audit log ở định dạng JSON có cấu trúc. Hãy kiểm tra `--audit-log-path` và `--audit-policy-file` trong `/etc/kubernetes/manifests/kube-apiserver.yaml` trước (vì không phải cụm nào cũng bật audit), sau đó lọc bằng `jq` từ jumphost. Lưu ý quan trọng: trong `audit.k8s.io/v1`, mã HTTP nằm ở trường **`.responseStatus.code`** (không phải `.status.code` như một số tài liệu cũ ghi nhầm). Ngoài ra, ở mức audit `Metadata`, sự kiện xác thực lỗi `401` có thể không có sẵn — hãy tập trung truy vấn sự kiện từ chối RBAC thực tế (`403`) cho `system:serviceaccount:exercise-11:audit-reader`.

---

## 12. Storage: PV, PVC, and StorageClass

### Solution

Create namespace `exercise-12` and create `/data/exercise-12` on `cka-c1-worker`. Create static PV `my-pv` (`1Gi`, `ReadWriteOnce`, `manual`, `Retain`, `hostPath: /data/exercise-12`) and PVC `my-pvc` (`500Mi`, `ReadWriteOnce`, `manual`), saving `pvc-bound.json` once Bound. Run `storage-consumer` (`busybox:1.36`, pinned to `cka-c1-worker` via `nodeSelector`) mounting `my-pvc` at `/data`, save `pod-before.json`, write `data persists` to `/data/test.txt`, delete and recreate the Pod, save `pod-after.json` and `test-after.txt`, then delete the Pod and PVC so `my-pv` remains `Released`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/12
k create namespace exercise-12
ckx-node cka-c1-worker 'mkdir -p /data/exercise-12'
k apply -f - <<'YAML'
apiVersion: v1
kind: PersistentVolume
metadata:
  name: my-pv
spec:
  capacity:
    storage: 1Gi
  accessModes:
  - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: manual
  hostPath:
    path: /data/exercise-12
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: my-pvc
  namespace: exercise-12
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 500Mi
  storageClassName: manual
YAML
for _ in $(seq 1 30); do
  [[ "$(k -n exercise-12 get pvc my-pvc -o jsonpath='{.status.phase}')" == "Bound" ]] && break
  sleep 1
done
k -n exercise-12 get pvc my-pvc -o json > /tmp/exam/12/pvc-bound.json
cat <<'YAML' > /tmp/exam/12/pod.yaml
apiVersion: v1
kind: Pod
metadata:
  name: storage-consumer
  namespace: exercise-12
spec:
  nodeSelector:
    kubernetes.io/hostname: cka-c1-worker
  containers:
  - name: consumer
    image: busybox:1.36
    command: ["sleep", "3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: my-pvc
YAML
k apply -f /tmp/exam/12/pod.yaml
k -n exercise-12 wait --for=condition=Ready pod/storage-consumer --timeout=150s
k -n exercise-12 get pod storage-consumer -o json > /tmp/exam/12/pod-before.json
k -n exercise-12 exec storage-consumer -- sh -c 'echo "data persists" > /data/test.txt'
k -n exercise-12 delete pod storage-consumer --timeout=120s
k apply -f /tmp/exam/12/pod.yaml
k -n exercise-12 wait --for=condition=Ready pod/storage-consumer --timeout=150s
k -n exercise-12 get pod storage-consumer -o json > /tmp/exam/12/pod-after.json
k -n exercise-12 exec storage-consumer -- cat /data/test.txt > /tmp/exam/12/test-after.txt
k -n exercise-12 delete pod storage-consumer --timeout=120s
k -n exercise-12 delete pvc my-pvc --timeout=120s
k get pv my-pv
```

### Verification

```bash
k get pv my-pv
k -n exercise-12 get pvc,pod
ckx-node cka-c1-worker 'cat /data/exercise-12/test.txt'
cat /tmp/exam/12/test-after.txt
ls -la /tmp/exam/12/
```

PV `my-pv` must remain `Released` with `claimRef` pointing to the deleted `my-pvc`, `/data/exercise-12/test.txt` on `cka-c1-worker` and `/tmp/exam/12/test-after.txt` must both contain `data persists`, and `pod-before.json` / `pod-after.json` must show distinct UIDs on `cka-c1-worker`.

### Lỗi thường gặp

- PVC kẹt ở trạng thái `Pending` dù PV đã tồn tại: hãy kiểm tra theo thứ tự (1) PV đã tạo và đang `Available` chưa (`kubectl get pv`), (2) `capacity` của PV phải lớn hơn hoặc bằng `requests.storage` của PVC, (3) `accessModes` phải khớp chính xác (`ReadWriteOnce` khác `ReadWriteMany`), và (4) `storageClassName` phải trùng từng ký tự (lỗi kinh điển là PV ghi `manual` còn PVC ghi `standard` hoặc để trống nên lấy StorageClass mặc định). Kubernetes không báo lỗi khi apply mà để PVC `Pending` mãi.
- Nhầm lẫn `ReadWriteOnce (RWO)` với `ReadWriteOncePod (RWOP)`: từ Kubernetes v1.36+, cần hiểu chính xác `RWO` cho phép mount đọc-ghi trên **một node** (nhiều Pod trên cùng node vẫn có thể dùng chung), còn `RWOP` mới giới hạn chỉ **một Pod** duy nhất được mount đọc-ghi.
- Nhầm lẫn Reclaim Policy `Retain` với `Delete`: với `Retain`, xóa PVC sẽ chuyển PV sang `Released` (giữ lại dữ liệu trên ổ đĩa và giữ `claimRef` cũ, không tự quay về `Available` cho PVC mới dùng). Với `Delete`, xóa PVC sẽ xóa luôn PV và dữ liệu.
- Lệch namespace giữa PVC và Pod: PV không thuộc namespace nào (cluster-scoped), nhưng PVC và Pod sử dụng nó **bắt buộc** cùng nằm trong `exercise-12`. Nếu Pod ở `default` còn PVC ở `exercise-12`, Pod sẽ kẹt `Pending` vì không tìm thấy `claimName: my-pvc`.
- Nghĩ rằng PVC `Bound` là xong: `Bound` mới chỉ chứng minh ghép nối metadata thành công, chưa chứng minh volume gắn vào Pod được. Luôn kiểm tra Pod đạt `Running`/`Ready` và thực sự ghi/đọc file trong `/data`.
- Quên tạo thư mục `hostPath` `/data/exercise-12` trên đúng node hoặc không ghim Pod vào `cka-c1-worker`: trên cụm nhiều worker (`cka-c1-worker` và `cka-c1-worker2`), nếu Pod đầu chạy trên worker 1 và Pod tái tạo chạy sang worker 2, dữ liệu `hostPath` sẽ biến mất vì hai node có ổ đĩa cục bộ riêng biệt. Hãy tạo thư mục trên `cka-c1-worker` và ghim cả hai Pod vào `cka-c1-worker` (bằng `nodeSelector` hoặc `nodeName`).
- Nếu muốn tái sử dụng một PV `Released` (mở rộng ngoài bài này): không được xóa nhầm dữ liệu trên node; phải patch `spec.claimRef: null` để đưa PV về `Available` rồi tạo PVC mới có `volumeName: my-pv`. Trong bài 12 này, yêu cầu giữ nguyên PV ở trạng thái `Released` để chấm điểm.

---

## 13. Helm Install, Upgrade, and Rollback

### Solution

Use the Bitnami repository. The older chart's original image moved to the Bitnami Legacy repository. The chart's image check requires an explicit override for this repository. Keep the same values on upgrade and specify the revision when rolling back.

### Commands / YAML

```bash
h() { helm --kube-context cka-c1 -n exercise-13 "$@"; }
helm repo add bitnami https://charts.bitnami.com/bitnami --force-update
helm repo update bitnami
h install web bitnami/nginx --version 18.3.5 --create-namespace --wait \
  --set image.repository=bitnamilegacy/nginx --set global.security.allowInsecureImages=true \
  --set service.type=ClusterIP --set replicaCount=2
h list
kubectl --context cka-c1 -n exercise-13 get pods
h upgrade web bitnami/nginx --version 18.3.5 --reuse-values --set replicaCount=3 \
  --description 'Scale web to three replicas' --wait
h history web
h rollback web 1 --wait
```

### Verification

```bash
h history web
kubectl --context cka-c1 -n exercise-13 get deploy,pods
```

Look for two superseded revisions and a deployed rollback. The Deployment should report `2/2` Ready.

### Lỗi thường gặp

- Lỗi `namespace exercise-13 not found` xuất hiện khi cài vào một namespace chưa tồn tại. Chỉ truyền `-n` sẽ không tạo namespace. Thêm `--create-namespace` lúc cài hoặc tạo namespace trước.
- Bỏ số revision khi chạy `helm rollback web` khiến Helm chọn revision ngay trước đó. Cách này tình cờ đúng khi chỉ có hai revision. Với lịch sử dài hơn, hãy xem `helm history web` và chỉ định rõ revision cần khôi phục, ở đây là `1`.

---

## 14. Kustomize: Base and Overlay

### Solution

Create the directory structure under `/tmp/exam/14/kustomize-lab/` with `base/` (`deployment.yaml`, `service.yaml`, `kustomization.yaml`) and `overlays/staging/kustomization.yaml`. Reference `../../base` relatively, override `namespace: exercise-14`, scale `app` to 3 replicas via `replicas:`, and apply `env: staging` using the non-deprecated Kustomize v5 `labels:` block with `includeTemplates: true`. Preview with `kubectl kustomize`, create namespace `exercise-14`, and apply with `kubectl apply -k`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/14/kustomize-lab/base /tmp/exam/14/kustomize-lab/overlays/staging

cat <<'YAML' > /tmp/exam/14/kustomize-lab/base/deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app
  template:
    metadata:
      labels:
        app: app
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports:
        - containerPort: 80
YAML

cat <<'YAML' > /tmp/exam/14/kustomize-lab/base/service.yaml
apiVersion: v1
kind: Service
metadata:
  name: app-svc
spec:
  selector:
    app: app
  ports:
  - port: 80
    targetPort: 80
YAML

cat <<'YAML' > /tmp/exam/14/kustomize-lab/base/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- deployment.yaml
- service.yaml
YAML

cat <<'YAML' > /tmp/exam/14/kustomize-lab/overlays/staging/kustomization.yaml
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
- ../../base
namespace: exercise-14
labels:
- pairs:
    env: staging
  includeTemplates: true
replicas:
- name: app
  count: 3
YAML

k kustomize /tmp/exam/14/kustomize-lab/overlays/staging/
k create namespace exercise-14
k apply -k /tmp/exam/14/kustomize-lab/overlays/staging/
k -n exercise-14 rollout status deployment/app --timeout=150s
```

### Verification

```bash
k -n exercise-14 get pods --show-labels
k -n exercise-14 get deploy app --show-labels
k -n exercise-14 get svc app-svc --show-labels
k -n exercise-14 get endpointslices -l kubernetes.io/service-name=app-svc
```

Deployment `app` must have 3 Ready Pods labeled `env=staging`, and `app-svc` must have 3 ready endpoints on port `80`.

### Lỗi thường gặp

- Dùng đường dẫn tuyệt đối trong `kustomization.yaml` (ví dụ `/tmp/exam/14/kustomize-lab/base`): Kustomize bắt buộc mọi đường dẫn tài nguyên trong `resources:` phải tương đối và nằm trong phạm vi gốc bảo mật của overlay; dùng đường dẫn tuyệt đối sẽ gây lỗi từ chối tải file. Hãy luôn dùng đường dẫn tương đối `../../base` tính từ `overlays/staging/`.
- Quên khai báo `resources:` trong `overlays/staging/kustomization.yaml`: nếu không trỏ về `../../base`, Kustomize không có tài nguyên nền để patch nên trả về output rỗng mà không có lỗi rõ ràng. Luôn chạy `kubectl kustomize <overlay-dir>/` để xem trước manifest đầu ra trước khi `kubectl apply -k`.
- Dùng `commonLabels:` (đã deprecated trên Kustomize v5 / `kubectl v1.37`) hoặc dùng `labels:` nhưng quên `includeTemplates: true`: nếu thiếu `includeTemplates: true`, label `env: staging` chỉ gắn lên Deployment/Service mà **không** gắn xuống Pod template (dẫn đến Pod không có `env=staging`). Ngược lại, nếu bật `includeSelectors: true` trên Deployment đã tồn tại trước đó, lệnh apply có thể thất bại vì `spec.selector` là bất biến (immutable).
- Quên tạo namespace `exercise-14` trước khi `kubectl apply -k`: trường `namespace: exercise-14` trong Kustomize chỉ ghi `metadata.namespace` lên các resource, không tự tạo Namespace. Hãy chạy `kubectl create namespace exercise-14` (hoặc thêm manifest Namespace vào overlay).

---

## 15. Gateway API: Gateway and HTTPRoute

### Solution

Start on the jumphost targeting context `cka-c1`. Confirm the `envoy` GatewayClass is present and accepted, create namespace `exercise-15`, deploy the `web` backend and `web-svc` ClusterIP Service, then create the `web-gateway` Gateway and `web-route` HTTPRoute and verify Gateway status and HTTP routing.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-15
k get gatewayclass envoy

k create deployment web -n exercise-15 --image=nginx:1.28 --replicas=2
k expose deployment web -n exercise-15 --name=web-svc --type=ClusterIP --port=80 --target-port=80
k -n exercise-15 rollout status deployment/web --timeout=120s

k apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web-gateway
  namespace: exercise-15
spec:
  gatewayClassName: envoy
  listeners:
  - name: http
    port: 80
    protocol: HTTP
    allowedRoutes:
      namespaces:
        from: Same
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: web-route
  namespace: exercise-15
spec:
  parentRefs:
  - name: web-gateway
    namespace: exercise-15
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: web-svc
      port: 80
YAML

k -n exercise-15 wait --for=condition=Programmed gateway/web-gateway --timeout=120s
```

### Verification

```bash
k -n exercise-15 get gateway web-gateway -o wide
k -n exercise-15 get gateway web-gateway -o jsonpath='{.status.conditions}'
k -n exercise-15 get httproute web-route -o jsonpath='{.status.parents}'
k -n exercise-15 get endpointslices -l kubernetes.io/service-name=web-svc
GW_IP=$(k -n exercise-15 get gateway web-gateway -o jsonpath='{.status.addresses[0].value}')
k -n exercise-15 run gw-check --rm -i --restart=Never --image=busybox:1.36 -- wget -qO- -T 5 "http://${GW_IP}/"
```

Confirm `web-gateway` reports `Accepted=True` and `Programmed=True` with an assigned address, `web-route` reports `Accepted=True` and `ResolvedRefs=True`, and the HTTP request returns the `nginx:1.28` welcome page.

### Lỗi thường gặp

- Ghi sai `parentRefs[].name` trong `HTTPRoute` (ví dụ `web-gw` thay vì `web-gateway`): Kubernetes không báo lỗi ngay khi apply mà chỉ khiến `HTTPRoute` không bao giờ gắn vào `Gateway`, làm lưu lượng không đi đâu và bạn dễ mất thời gian kiểm tra nhầm backend Pod hoặc selector. Hãy kiểm tra chính xác tên và namespace trong `spec.parentRefs` rồi xem `status.parents[].conditions`.
- Không kiểm tra `GatewayClass` trước khi tạo `Gateway`: nếu cluster chưa có controller hoặc bạn đặt sai `gatewayClassName` (nhầm tên khác thay vì `envoy`), `Gateway` sẽ kẹt ở trạng thái chưa `Programmed` và không có địa chỉ. Hãy chạy `kubectl get gatewayclass` để xác nhận tên class đang được `Accepted=True`.
- Đặt `listeners[].protocol` thành `TCP` thay vì `HTTP`: khi dùng `HTTPRoute`, listener phải dùng giao thức `HTTP` (hoặc `HTTPS`). Nếu dùng `TCP`, `HTTPRoute` sẽ không được chấp nhận.
- Quên `namespace` trong `parentRefs` khi `HTTPRoute` và `Gateway` nằm khác namespace, hoặc đặt `allowedRoutes.namespaces.from` không cho phép namespace chứa route: tuy cùng namespace có thể bỏ qua `parentRefs[].namespace`, tốt nhất vẫn nên ghi rõ `exercise-15` để tránh nhầm lẫn.

---

## 16. Horizontal Pod Autoscaler

### Solution

Start on the jumphost targeting context `cka-c1`. Confirm `metrics-server` and `v1beta1.metrics.k8s.io` are healthy, create namespace `exercise-16`, deploy `load-app` with pinned image `nginx:1.27` and CPU request/limit (`50m`/`100m`), expose `load-svc`, create the `autoscaling/v2` HPA targeting `50%` CPU `Utilization` (optionally setting `behavior.scaleDown.stabilizationWindowSeconds: 30` for faster scale-down verification), verify live metrics, drive concurrent HTTP load against the `load-svc` **ClusterIP** (avoiding CoreDNS load) until replicas scale above `1`, save the live HPA JSON to `/tmp/exam/16/hpa-scaled.json`, then stop the load and observe scale-down.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/16
k get apiservices v1beta1.metrics.k8s.io
k top nodes

k create namespace exercise-16
k apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: load-app
  namespace: exercise-16
spec:
  replicas: 1
  selector:
    matchLabels:
      app: load-app
  template:
    metadata:
      labels:
        app: load-app
    spec:
      containers:
      - name: app
        image: nginx:1.27
        ports:
        - containerPort: 80
        resources:
          requests:
            cpu: 50m
          limits:
            cpu: 100m
---
apiVersion: v1
kind: Service
metadata:
  name: load-svc
  namespace: exercise-16
spec:
  type: ClusterIP
  selector:
    app: load-app
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: load-app
  namespace: exercise-16
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: load-app
  minReplicas: 1
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30
YAML

k -n exercise-16 rollout status deployment/load-app --timeout=120s
k -n exercise-16 get hpa load-app -o yaml

# Resolve Service ClusterIP once so load hits load-app directly without hammering CoreDNS
SVC_IP=$(k -n exercise-16 get service load-svc -o jsonpath='{.spec.clusterIP}')
k -n exercise-16 run load-gen --image=busybox:1.36 --restart=Never -- sh -c \
  "for i in 1 2 3 4 5 6; do (while true; do wget -q -O /dev/null http://${SVC_IP}/ || true; done) & done; wait"

k -n exercise-16 get hpa load-app -w
# Once currentReplicas > 1 and lastScaleTime is set, capture the live HPA JSON evidence
k -n exercise-16 get hpa load-app -o json > /tmp/exam/16/hpa-scaled.json

# Stop load and observe scale-down
k -n exercise-16 delete pod load-gen
k -n exercise-16 get hpa load-app -w
```

### Verification

```bash
k top pods -n exercise-16
k -n exercise-16 get hpa load-app
k -n exercise-16 get hpa load-app -o jsonpath='{.spec.metrics[0].resource.target}'
jq '{uid: .metadata.uid, current: .status.currentReplicas, desired: .status.desiredReplicas, lastScaleTime: .status.lastScaleTime}' /tmp/exam/16/hpa-scaled.json
```

Confirm `target.type` is `Utilization`, `averageUtilization` is `50`, `TARGETS` displays a real percentage rather than `<unknown>`, and `/tmp/exam/16/hpa-scaled.json` matches the live HPA UID with `lastScaleTime` set and `currentReplicas`/`desiredReplicas` greater than `1`.

### Lỗi thường gặp

- Thiếu `resources.requests.cpu` trên Deployment làm HPA hiện `<unknown>/50%` và không bao giờ scale: HPA tính phần trăm sử dụng CPU dựa trên mức CPU đã request; không có request thì không có mẫu số để tính toán. Hãy luôn khai báo `requests.cpu` trên mọi container cần autoscale.
- Dùng nhầm `target.type: AverageValue` hoặc `type: Value` thay vì `type: Utilization`: `AverageValue`/`Value` so sánh giá trị CPU tuyệt đối (như `50m`), không phải phần trăm request như đề bài yêu cầu. Hãy kiểm tra `spec.metrics[0].resource.target` bằng `kubectl get hpa -n exercise-16 -o yaml` để chắc chắn là `type: Utilization` và `averageUtilization: 50` (hoặc tạo bằng `kubectl autoscale ... --cpu-percent=50`).
- Tưởng HPA bị hỏng vì không giảm replica ngay khi tắt tải: mặc định `autoscaling/v2` giữ cửa sổ ổn định giảm tải (stabilization window) `300s` (5 phút) để tránh dao động liên tục (flapping). Trong bài thực hành có thể tùy chọn đặt `spec.behavior.scaleDown.stabilizationWindowSeconds: 30` để quan sát scale-down nhanh hơn mà không cần chờ 5 phút.
- Quên lưu `/tmp/exam/16/hpa-scaled.json` ngay trong lúc đang scale-up: Kubernetes Event (`SuccessfulRescale`) mặc định hết hạn sau 1 giờ, nên trong bài thi 2 giờ nếu hoàn thành sớm rồi chấm sau thì Event có thể đã biến mất. Hãy lưu snapshot JSON trực tiếp từ API khi `currentReplicas > 1`.
- Giả định `metrics-server` luôn sẵn sàng hoặc có số liệu tức thời: nếu `kubectl top pods` báo lỗi API không khả dụng hoặc chưa có dữ liệu, hãy kiểm tra `kubectl get apiservices v1beta1.metrics.k8s.io`, pod `metrics-server` trong `kube-system`, và chờ khoảng 30–60 giây cho chu kỳ thu thập đầu tiên.
- Tạo tải quá nhẹ với một vòng lặp `wget` duy nhất hoặc gọi DNS lặp lại trên từng request: `nginx:1.27` phục vụ file tĩnh rất nhẹ nên hãy chạy nhiều vòng lặp đồng thời và lấy `ClusterIP` của `load-svc` một lần để tránh gây quá tải cho CoreDNS.

---

## 17. kubectl debug: Pod and Node

### Solution

Create `exercise-17/broken-app` pinned to `cka-c1-worker` with `nginx:1.27`. Attach a `busybox:1.36` ephemeral debug container with `--target=broken-app` so it shares the target container's process namespace, allowing `ps aux` to see `nginx` and `wget http://localhost:80` to reach it over the shared network namespace. Then launch a `busybox:1.36` node debug Pod on `cka-c1-worker` and use `chroot /host` to inspect the real `kubelet` systemd unit and `MainPID`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/17

# Part A: Create namespace and broken-app Pod on cka-c1-worker
k create namespace exercise-17
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: broken-app
  namespace: exercise-17
spec:
  nodeSelector:
    kubernetes.io/hostname: cka-c1-worker
  containers:
  - name: broken-app
    image: nginx:1.27
    imagePullPolicy: IfNotPresent
YAML
k -n exercise-17 wait --for=condition=Ready pod/broken-app --timeout=120s

# Attach ephemeral debug container sharing broken-app's PID namespace
k debug broken-app -n exercise-17 --image=busybox:1.36 --target=broken-app -c inspect --attach=false -- \
  sh -c 'ps aux; echo "__CKX_HTTP__"; wget -qO- -T 5 http://localhost:80'
k -n exercise-17 wait --for=jsonpath='{.status.ephemeralContainerStatuses[?(@.name=="inspect")].state.terminated.exitCode}'=0 pod/broken-app --timeout=90s
out=$(k -n exercise-17 logs broken-app -c inspect)
printf '%s\n' "$out" | awk '/^__CKX_HTTP__$/{exit} {print}' > /tmp/exam/17/pod-ps.txt
printf '%s\n' "$out" | awk 'f{print} /^__CKX_HTTP__$/{f=1}' > /tmp/exam/17/pod-http.txt

# Part B: Debug node cka-c1-worker and inspect kubelet via chroot /host
# Note: add --profile=sysadmin if the runtime restricts systemd socket access under the default profile.
k debug node/cka-c1-worker -n exercise-17 --image=busybox:1.36 -c inspect-node --attach=false -- \
  sh -c 'printf "STATUS=%s\nPID=%s\n" "$(chroot /host systemctl is-active kubelet)" "$(chroot /host systemctl show -p MainPID --value kubelet)"'
debug_pod=$(k -n exercise-17 get pods --sort-by=.metadata.creationTimestamp -o name | grep '^pod/node-debugger-cka-c1-worker-' | tail -1)
k -n exercise-17 wait --for=jsonpath='{.status.phase}'=Succeeded "$debug_pod" --timeout=90s
nout=$(k -n exercise-17 logs "$debug_pod" -c inspect-node)
printf '%s\n' "$nout" | sed -n 's/^STATUS=//p' | tail -n 1 > /tmp/exam/17/node-kubelet-status.txt
printf '%s\n' "$nout" | sed -n 's/^PID=//p' | tail -n 1 > /tmp/exam/17/node-kubelet-pid
```

Interactive equivalents: inside `k debug broken-app -n exercise-17 -it --image=busybox:1.36 --target=broken-app`, run `ps aux`, `wget -qO- http://localhost:80`, and optionally `ls /proc/1/root/etc/nginx/` (may need `--profile=sysadmin` if `CAP_SYS_PTRACE` is dropped). Inside `k debug node/cka-c1-worker -n exercise-17 -it --image=busybox:1.36`, run `chroot /host`, then `systemctl status kubelet` and `systemctl show -p MainPID --value kubelet`.

### Verification

```bash
k -n exercise-17 get pod broken-app -o json | jq '.spec.ephemeralContainers'
cat /tmp/exam/17/pod-ps.txt
head -n 5 /tmp/exam/17/pod-http.txt
k -n exercise-17 get pods -o wide
cat /tmp/exam/17/node-kubelet-status.txt /tmp/exam/17/node-kubelet-pid
ckx-node cka-c1-worker systemctl show -p MainPID --value kubelet
```

Confirm `targetContainerName` is `broken-app`, `pod-ps.txt` lists `nginx`, `pod-http.txt` contains `Welcome to nginx!`, `node-kubelet-status.txt` is `active`, and `node-kubelet-pid` matches the live `kubelet` `MainPID` on `cka-c1-worker`.

### Lỗi thường gặp

- **Bẫy debug Pod (quên `--target`):** Chạy `kubectl debug broken-app -n exercise-17 -it --image=busybox:1.36` mà thiếu `--target=broken-app` sẽ tạo ephemeral container trong PID namespace riêng biệt. Khi đó `ps aux` chỉ hiện shell busybox, không hề thấy tiến trình `nginx` của container cần kiểm tra. Cờ `--target=<tên-container>` là bắt buộc để chia sẻ PID namespace.
- **Bẫy debug Node (quên `chroot /host`):** Chạy `kubectl debug node/cka-c1-worker` chỉ gắn filesystem của node vào `/host`, còn root `/` vẫn là container busybox. Nếu quên `chroot /host`, các lệnh như `systemctl status kubelet` hay tìm `/etc/kubernetes/manifests/` sẽ báo lỗi hoặc không tồn tại file. (Ngoài ra, nếu profile mặc định bị giới hạn quyền khi gọi `systemctl` hoặc đọc `/proc/1/root`, hãy thử thêm `--profile=sysadmin`.)
- **Bẫy image chưa được cache:** Nếu chỉ định image debug chưa có sẵn trên node (trong môi trường mạng chậm hoặc không có Internet), Pod debug có thể treo ở trạng thái kéo image. Hãy kiểm tra `crictl images` trên node trước hoặc dùng đúng `busybox:1.36` đã được cache sẵn trong cụm.
- **Bẫy port forwarding và phạm vi mạng:** Bên trong debug container gắn vào Pod, `localhost:80` trỏ thẳng tới network namespace của Pod mục tiêu. Ngược lại, trong debug Pod của **node**, `localhost` là network stack của **node**, không phải của một Pod cụ thể — muốn kết nối Pod/Service phải dùng `<pod-ip>:<port>` hoặc `<service-ip>:<port>`.
- **Bẫy Pod có nhiều container:** Khi Pod có nhiều container, `--target` chỉ chia sẻ PID namespace với **một** container duy nhất được nêu tên. Nếu chọn nhầm container phụ thay vì container gặp sự cố, bạn sẽ không nhìn thấy tiến trình lỗi. Luôn xác định đúng tên container trước khi chạy `kubectl debug`.
- **Bẫy giới hạn tài nguyên node:** `kubectl debug` vẫn tuân theo cơ chế lập lịch và áp lực tài nguyên của node. Nếu node đang chịu `MemoryPressure`/`DiskPressure` hoặc cạn tài nguyên, debug Pod có thể không khởi chạy được — hãy kiểm tra `kubectl describe node cka-c1-worker` trước khi kết luận `kubectl debug` bị lỗi.

---

## 18. CRI-dockerd Installation and Configuration (Control Plane)

### Solution

Work exclusively on `cka-c5-control-plane`. Persist `overlay` and `br_netfilter` plus the CRI `sysctl` settings. Because KIND nodes on Debian 13 already ship `containerd` in `/usr/local/bin/containerd` (without a `dpkg` package), extract `/opt/cri/docker.tgz` into an isolated directory (`/opt/docker-28.5.2/`) and run Docker with its **own** `containerd` (`docker-containerd.service`), config (`/etc/docker-q18/`), and data/exec roots so nothing overwrites system `containerd` or disturbs `kubelet`. Create the `docker` group before starting `cri-docker.socket`, install `/usr/local/bin/cri-dockerd` from `/opt/cri/cri-dockerd.tgz`, and enable/start `cri-docker.socket` and `cri-docker.service`.

### Commands / YAML

```bash
ckx-node cka-c5-control-plane <<'NODE'
set -euo pipefail

# 1. Kernel modules (shared/built-in modules in KIND may make modprobe a no-op)
cat > /etc/modules-load.d/99-kubernetes-cri.conf <<'EOF'
overlay
br_netfilter
EOF
grep -qw overlay /proc/filesystems || modprobe overlay
test -r /proc/sys/net/bridge/bridge-nf-call-iptables || modprobe br_netfilter

# 2. Persistent sysctl settings
cat > /etc/sysctl.d/99-kubernetes-cri.conf <<'EOF'
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward = 1
EOF
if [ -e /proc/sys/net/ipv6/conf/all/forwarding ]; then
  echo 'net.ipv6.conf.all.forwarding = 1' >> /etc/sysctl.d/99-kubernetes-cri.conf
fi
sysctl --system

# 3. Extract Docker 28.5.2 static archive into an isolated directory (do NOT overwrite /usr/local/bin/containerd)
groupadd -f docker
mkdir -p /opt/docker-28.5.2 /etc/docker-q18 /var/lib/docker-q18/containerd /run/docker-q18/containerd /run/docker-q18/exec
tar -xzf /opt/cri/docker.tgz -C /opt/docker-28.5.2
ln -sf /opt/docker-28.5.2/docker/docker /usr/local/bin/docker
ln -sf /opt/docker-28.5.2/docker/dockerd /usr/local/bin/dockerd

cat > /etc/docker-q18/containerd.toml <<'EOF'
version = 2
root = "/var/lib/docker-q18/containerd"
state = "/run/docker-q18/containerd"
[grpc]
  address = "/run/docker-q18/containerd/containerd.sock"
EOF

cat > /etc/docker-q18/daemon.json <<'EOF'
{
  "data-root": "/var/lib/docker-q18",
  "exec-root": "/run/docker-q18/exec"
}
EOF

cat > /etc/systemd/system/docker-containerd.service <<'EOF'
[Unit]
Description=Isolated containerd for Q18 Docker Engine
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
Environment="PATH=/opt/docker-28.5.2/docker:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
ExecStart=/opt/docker-28.5.2/docker/containerd --config /etc/docker-q18/containerd.toml
Restart=always
RestartSec=5
Delegate=yes
KillMode=process

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/docker.service <<'EOF'
[Unit]
Description=Isolated Docker Engine for Q18
After=network-online.target docker-containerd.service
Requires=docker-containerd.service
Wants=network-online.target

[Service]
Type=notify
Environment="PATH=/opt/docker-28.5.2/docker:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
ExecStart=/opt/docker-28.5.2/docker/dockerd --config-file=/etc/docker-q18/daemon.json --containerd=/run/docker-q18/containerd/containerd.sock -H unix:///var/run/docker.sock
ExecReload=/bin/kill -s HUP $MAINPID
TimeoutStartSec=0
Restart=always
RestartSec=2
Delegate=yes
KillMode=process

[Install]
WantedBy=multi-user.target
EOF

# 4. Install cri-dockerd binary from offline archive
tmp_dir=$(mktemp -d)
tar -xzf /opt/cri/cri-dockerd.tgz -C "$tmp_dir"
install -m 0755 "$tmp_dir/cri-dockerd/cri-dockerd" /usr/local/bin/cri-dockerd
rm -rf "$tmp_dir"
/usr/local/bin/cri-dockerd --version

# 5. Create systemd units for cri-docker.service and cri-docker.socket
cat > /etc/systemd/system/cri-docker.service <<'EOF'
[Unit]
Description=CRI Interface for Docker Application Container Engine
Documentation=https://docs.mirantis.com
After=network-online.target firewalld.service docker.service
Wants=network-online.target
Requires=cri-docker.socket

[Service]
Type=notify
ExecStart=/usr/local/bin/cri-dockerd --container-runtime-endpoint fd:// --network-plugin=cni
ExecReload=/bin/kill -s HUP $MAINPID
TimeoutSec=0
RestartSec=2
Restart=always
StartLimitBurst=3
StartLimitInterval=60s
LimitNOFILE=infinity
LimitNPROC=infinity
LimitCORE=infinity
TasksMax=infinity
Delegate=yes
KillMode=process

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/cri-docker.socket <<'EOF'
[Unit]
Description=CRI Docker Socket for the API
PartOf=cri-docker.service

[Socket]
ListenStream=%t/cri-dockerd.sock
SocketMode=0660
SocketUser=root
SocketGroup=docker

[Install]
WantedBy=sockets.target
EOF

# 6. Enable and start Docker, then cri-docker socket and service
systemctl daemon-reload
systemctl enable --now docker-containerd.service docker.service
systemctl enable cri-docker.service cri-docker.socket
systemctl start cri-docker.socket
systemctl start cri-docker.service

# 7. Verify socket and CRI handshake without touching kubelet
ls -la /run/cri-dockerd.sock
docker version
crictl --runtime-endpoint unix:///run/cri-dockerd.sock version
NODE
```

### Verification

```bash
ckx-node cka-c5-control-plane 'systemctl is-active docker cri-docker.socket cri-docker.service kubelet containerd'
ckx-node cka-c5-control-plane 'ls -la /run/cri-dockerd.sock && crictl --runtime-endpoint unix:///run/cri-dockerd.sock version'
kubectl --context cka-c5 get node cka-c5-control-plane -o wide
```

Confirm `docker`, `cri-docker.socket`, `cri-docker.service`, `containerd`, and `kubelet` are all `active`, `crictl` talks to `/run/cri-dockerd.sock`, and `cka-c5-control-plane` stays `Ready` on `containerd://`.

### Lỗi thường gặp

- KIND dùng chung nhân Linux với máy chạy Docker. Nếu nhân đã tích hợp sẵn tính năng, lệnh `modprobe` có thể báo thiếu tệp dù tính năng vẫn hoạt động. Kiểm tra `overlay` trong `/proc/filesystems` và giá trị `net.bridge.bridge-nf-call-iptables` bằng `sysctl`. Vẫn cần khai báo cả hai module trong `/etc/modules-load.d/`.

- **Tải nhầm kiến trúc CPU (arm64 thay vì amd64):** Nhiều người không kiểm tra `uname -m` trước khi tải/chọn archive nên cài nhầm file `arm64`, dẫn đến lỗi khi chạy binary và dễ nhầm thành lỗi cấu hình service. Luôn kiểm tra `uname -m` và dùng đúng file offline trong `/opt/cri/`.
- **Tự tạo thủ công file socket `/run/cri-dockerd.sock`:** Một số bạn chạy `touch /run/cri-dockerd.sock` rồi mới start service. Cách này làm hỏng cơ chế socket activation của systemd — file socket phải do `cri-docker.socket` tự tạo và lắng nghe khi bật/start unit.
- **Quên rằng Docker phải đang chạy trước và phải tạo nhóm `docker`:** Dòng `After=docker.service` trong `cri-docker.service` chỉ sắp thứ tự khởi động chứ **không tự khởi động** Docker; thiếu Docker thì `cri-dockerd` lỗi không kết nối được daemon. Ngoài ra, vì cài từ tarball tĩnh (không qua `.deb`), nhóm hệ thống `docker` có thể chưa tồn tại — phải chạy `groupadd -f docker` trước nếu không `cri-docker.socket` lỗi `SocketGroup=docker`.
- **Ghi đè `/usr/local/bin/containerd` của KIND:** Gói tĩnh `docker.tgz` chứa cả `containerd`, `runc`, `ctr` bên trong thư mục `docker/`. Nếu giải nén thẳng vào `/usr/local/bin/`, bạn sẽ ghi đè runtime `containerd` mà `kubelet` của control plane đang chạy! Phải giải nén vào thư mục tách biệt (như `/opt/docker-28.5.2/`) và chạy `dockerd` với `containerd` cùng cấu hình riêng biệt.
- **Thiếu cờ `--container-runtime-endpoint fd://` trong `cri-docker.service`:** Khi kết hợp với `cri-docker.socket` (`ListenStream=%t/cri-dockerd.sock`), `cri-dockerd` cần `--container-runtime-endpoint fd://` để nhận file descriptor từ systemd. Thiếu cờ này dễ gây xung đột hoặc không khớp đường dẫn socket.
- **Sửa nhầm `kubelet` hoặc `daemon.json` trùng `hosts`:** Câu này chỉ yêu cầu cài đặt/chạy `cri-dockerd`, **không** chuyển `kubelet` trên control plane sang `cri-dockerd`. Ngoài ra, không khai báo `hosts` đồng thời ở cả `daemon.json` lẫn cờ `-H` trên `ExecStart` của `docker.service` (Docker sẽ từ chối khởi động).

---

## 19. Classic Ingress

### Solution

Start on the jumphost targeting context `cka-c1`. Create namespace `exercise-19`, configure `api-app` via a ConfigMap so `nginx:1.28` actually listens on port `8080` and serves HTTP `200` for `/api*`, deploy both `web-app` and `api-app` with `2` replicas, expose `web-service:80` and `api-service:8080`, then create Ingress `app-ingress` with `ingressClassName: nginx`, `defaultBackend`, and `Prefix` rules for `/` and `/api`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-19

k apply -f - <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata:
  name: api-nginx-conf
  namespace: exercise-19
data:
  default.conf: |
    server {
      listen 8080;
      server_name _;
      location / {
        default_type text/plain;
        return 200 "api-ok\n";
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-app
  namespace: exercise-19
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
        ports:
        - containerPort: 80
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-app
  namespace: exercise-19
spec:
  replicas: 2
  selector:
    matchLabels:
      app: api-app
  template:
    metadata:
      labels:
        app: api-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.28
        ports:
        - containerPort: 8080
        volumeMounts:
        - name: conf
          mountPath: /etc/nginx/conf.d/default.conf
          subPath: default.conf
          readOnly: true
      volumes:
      - name: conf
        configMap:
          name: api-nginx-conf
---
apiVersion: v1
kind: Service
metadata:
  name: web-service
  namespace: exercise-19
spec:
  type: ClusterIP
  selector:
    app: web-app
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: api-service
  namespace: exercise-19
spec:
  type: ClusterIP
  selector:
    app: api-app
  ports:
  - port: 8080
    targetPort: 8080
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  namespace: exercise-19
spec:
  ingressClassName: nginx
  defaultBackend:
    service:
      name: web-service
      port:
        number: 80
  rules:
  - http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-service
            port:
              number: 80
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api-service
            port:
              number: 8080
YAML

k -n exercise-19 rollout status deployment/web-app --timeout=120s
k -n exercise-19 rollout status deployment/api-app --timeout=120s
```

### Verification

```bash
k -n exercise-19 get endpointslices
k -n exercise-19 get ingress app-ingress -o wide
k -n exercise-19 describe ingress app-ingress
ING_ADDR=$(k -n exercise-19 get ingress app-ingress -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
k -n exercise-19 run ing-check --rm -i --restart=Never --image=busybox:1.36 -- sh -c \
  "wget -S -T 5 -O- http://${ING_ADDR}/ && wget -S -T 5 -O- http://${ING_ADDR}/api && wget -S -T 5 -O- http://${ING_ADDR}/api/v1/users"
```

Confirm both Services have `2` ready endpoints, `app-ingress` has an assigned `ADDRESS`, and `/`, `/api`, and `/api/v1/users` all return HTTP `200`.

### Lỗi thường gặp

- Tạo Ingress trước khi tạo Service hoặc gõ sai tên/selector Service khiến Ingress báo lỗi không có endpoint (`no endpoints available for backend`): hãy luôn tạo Deployment và Service trước, kiểm tra `EndpointSlice` có đủ Pod IP ở trạng thái Ready rồi mới tạo và kiểm tra Ingress.
- Dùng `pathType: Exact` thay vì `Prefix` cho `/api`: `Exact` chỉ khớp đúng đường dẫn `/api` và khiến mọi request con như `/api/v1/users` không khớp rule `/api` mà rơi sang rule `/` (trả về `404` từ `web-app`). Hãy đọc kỹ yêu cầu và dùng `pathType: Prefix`.
- Quên rằng image mặc định `nginx:1.28` chỉ lắng nghe cổng `80` và không có đường dẫn `/api`: nếu chỉ tạo `api-service` với `targetPort: 8080` mà không cấu hình lại nginx trong `api-app`, request tới `/api` sẽ lỗi `502 Bad Gateway` (hoặc `404` nếu lắng nghe 8080 nhưng không cấu hình location `/api`). Hãy cấu hình `api-app` thực sự lắng nghe trên `8080` và trả `200` cho các đường dẫn dưới `/api`.
- Quên `ingressClassName: nginx` hoặc không có `ingress-nginx` controller đang chạy: Ingress vẫn được tạo thành công nhưng cột `ADDRESS` mãi là trống/`<pending>` và không định tuyến được lưu lượng thực tế. Hãy kiểm tra `kubectl get ingressclass` và trạng thái `app-ingress`.

---

## 20. Pod Security Standards

### Solution

Start on the jumphost targeting context `cka-c1`. Create the three namespaces with exact `pod-security.kubernetes.io/*` labels: `enforce=restricted` on `exercise-20`, `enforce=baseline` on `exercise-20-baseline`, and `audit=restricted` (without `enforce`) on `exercise-20-audit`. Test privileged Pod rejection with `kubectl apply --dry-run=server`, run a non-root `busybox:1.36` Pod in `exercise-20-baseline`, run a privileged `busybox:1.36` Pod in `exercise-20-audit`, then extract its `pod-security.kubernetes.io/audit-violations` annotation from `/var/log/kubernetes/audit.log` on `cka-c1-control-plane` into `/tmp/exam/20/audit-violations.txt`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }

k create namespace exercise-20
k label namespace exercise-20 pod-security.kubernetes.io/enforce=restricted

# Confirm privileged Pod is rejected in exercise-20
k apply --dry-run=server -f - <<'YAML' || true
apiVersion: v1
kind: Pod
metadata:
  name: priv-restricted
  namespace: exercise-20
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    securityContext:
      privileged: true
YAML

k create namespace exercise-20-baseline
k label namespace exercise-20-baseline pod-security.kubernetes.io/enforce=baseline

# Non-root Pod succeeds in exercise-20-baseline
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: safe-pod
  namespace: exercise-20-baseline
spec:
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
YAML
k -n exercise-20-baseline wait --for=condition=Ready pod/safe-pod --timeout=60s

# Confirm privileged Pod is rejected in exercise-20-baseline
k apply --dry-run=server -f - <<'YAML' || true
apiVersion: v1
kind: Pod
metadata:
  name: priv-baseline
  namespace: exercise-20-baseline
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    securityContext:
      privileged: true
YAML

k create namespace exercise-20-audit
k label namespace exercise-20-audit pod-security.kubernetes.io/audit=restricted

# Privileged Pod succeeds in audit-only mode
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: audit-pod
  namespace: exercise-20-audit
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    securityContext:
      privileged: true
YAML
k -n exercise-20-audit wait --for=condition=Ready pod/audit-pod --timeout=60s

mkdir -p /tmp/exam/20
ckx-node cka-c1-control-plane 'grep -F "exercise-20-audit" /var/log/kubernetes/audit.log | grep -F "audit-violations"' \
  | jq -R -r 'fromjson? | select(.objectRef.namespace=="exercise-20-audit" and .objectRef.resource=="pods" and .objectRef.name=="audit-pod" and .verb=="create" and (.annotations["pod-security.kubernetes.io/audit-violations"] // "") != "") | .annotations["pod-security.kubernetes.io/audit-violations"]' \
  | tail -n1 > /tmp/exam/20/audit-violations.txt
```

### Verification

```bash
k get ns exercise-20 exercise-20-baseline exercise-20-audit --show-labels
k -n exercise-20-baseline get pod safe-pod
k -n exercise-20-audit get pod audit-pod
cat /tmp/exam/20/audit-violations.txt
```

Confirm `exercise-20` has `enforce=restricted`, `exercise-20-baseline` has `enforce=baseline`, `exercise-20-audit` has `audit=restricted` without `enforce=restricted`/`baseline`, both `safe-pod` and `audit-pod` are `Ready`, and `/tmp/exam/20/audit-violations.txt` holds the `would violate PodSecurity "restricted:...": privileged ...` annotation string.

### Lỗi thường gặp

- Viết sai tiền tố nhãn PSS (ví dụ `pod-security/enforce=restricted` thay vì `pod-security.kubernetes.io/enforce=restricted`): Kubernetes chấp nhận nhãn tùy chỉnh bình thường và không báo lỗi nên namespace âm thầm giữ chế độ mặc định cho phép tất cả. Luôn kiểm tra lại bằng `kubectl get ns --show-labels` hoặc `kubectl describe ns`.
- Áp nhãn PSS lên namespace đã có Pod đang chạy và kỳ vọng Pod cũ bị dừng: Pod Security Admission chỉ kiểm tra tại thời điểm tạo/cập nhật Pod mới, không áp dụng hồi tố cho Pod đang tồn tại. Muốn kiểm chứng chính sách, phải tạo lại Pod hoặc dùng `--dry-run=server`.
- Nhầm chế độ `audit` với `enforce` (hoặc gắn đồng thời cả `enforce=restricted` lẫn `audit=restricted` trên `exercise-20-audit`): chế độ `audit` chỉ ghi nhận vi phạm và vẫn cho Pod chạy; nếu bạn lỡ thêm `enforce=restricted`, Pod `privileged` sẽ bị từ chối thay vì được tạo và ghi log vi phạm.
- Tìm `audit-violations` trong `metadata.annotations` của Pod thay vì trong Kubernetes audit log: Pod Security Admission ghi annotation `pod-security.kubernetes.io/audit-violations` vào sự kiện audit của `kube-apiserver` (`/var/log/kubernetes/audit.log` trên control plane), không gắn vào đối tượng Pod.
- Dùng image `nginx:1.28` mặc định với `runAsNonRoot: true` mà không đặt `runAsUser` hoặc dùng image non-root: image `nginx` chuẩn chạy bằng UID `0`, nên kubelet sẽ báo lỗi `container has runAsNonRoot and image will run as root`. Hãy đặt `runAsUser: 1000` (với `busybox:1.36`) hoặc dùng image chạy non-root.
- Nhầm rằng `securityContext.runAsNonRoot: true` ở cấp Pod tự ghi đè cấu hình ở cấp container: nếu container đặt `runAsUser: 0`, vi phạm vẫn xảy ra. Với `restricted`, cần kiểm tra cả cấp Pod lẫn từng container.
- Khi phiên bản cluster mới (ví dụ v1.37), các mức PSS gắn theo phiên bản Kubernetes tương ứng (`restricted:latest` hoặc `v1.37`); hãy kiểm tra chuỗi vi phạm trong `audit.log` thay vì chép cứng số phiên bản cũ.

---

## 21. Jobs and CronJobs

### Solution

Namespace `exercise-21`, `/tmp/exam/21/backup-script.sh`, and ConfigMap `backup-script` are pre-created by setup. Create Job `cleanup-job` (`busybox:1.37`, `completions: 3`, `parallelism: 1`, `backoffLimit: 3`, `restartPolicy: Never`) and wait for `Complete`. Then create CronJob `hourly-backup` (`0 * * * *`, `successfulJobsHistoryLimit: 3`, `failedJobsHistoryLimit: 1`, `restartPolicy: OnFailure`) mounting ConfigMap `backup-script` with `defaultMode: 0755` at `/scripts` and executing `/scripts/backup-script.sh`. Trigger a manual Job with `kubectl create job --from=cronjob/hourly-backup`, wait for completion, and inspect its logs.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k apply -f - <<'YAML'
apiVersion: batch/v1
kind: Job
metadata:
  name: cleanup-job
  namespace: exercise-21
spec:
  completions: 3
  parallelism: 1
  backoffLimit: 3
  template:
    spec:
      containers:
      - name: cleanup
        image: busybox:1.37
        command: ["echo", "Cleanup complete"]
      restartPolicy: Never
---
apiVersion: batch/v1
kind: CronJob
metadata:
  name: hourly-backup
  namespace: exercise-21
spec:
  schedule: "0 * * * *"
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 1
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: backup
            image: busybox:1.37
            command: ["/scripts/backup-script.sh"]
            volumeMounts:
            - name: script
              mountPath: /scripts
              readOnly: true
          volumes:
          - name: script
            configMap:
              name: backup-script
              defaultMode: 0755
          restartPolicy: OnFailure
YAML
k -n exercise-21 wait --for=condition=Complete job/cleanup-job --timeout=150s
k -n exercise-21 logs job/cleanup-job --all-pods=true
k -n exercise-21 get cronjob hourly-backup
k -n exercise-21 create job hourly-backup-manual-1 --from=cronjob/hourly-backup
k -n exercise-21 wait --for=condition=Complete job/hourly-backup-manual-1 --timeout=150s
k -n exercise-21 logs job/hourly-backup-manual-1
```

### Verification

```bash
k -n exercise-21 get job cleanup-job -o wide
k -n exercise-21 get pods -l job-name=cleanup-job
k -n exercise-21 get cronjob hourly-backup
k -n exercise-21 get job hourly-backup-manual-1 -o wide
k -n exercise-21 logs job/hourly-backup-manual-1
```

`cleanup-job` must show `3/3` completions with `Cleanup complete` logged three times, and `hourly-backup-manual-1` must succeed with both `Backup started at ...` and `Backup complete` in its logs.

### Lỗi thường gặp

- Tưởng `completions: 3` nghĩa là chạy 3 Pod song song: thực tế `completions` là tổng số lần chạy thành công cần đạt, còn `parallelism` quyết định số Pod chạy đồng thời. Với `parallelism: 1`, 3 Pod sẽ chạy lần lượt (nối tiếp); muốn cả 3 chạy cùng lúc thì phải đặt `parallelism: 3`.
- Ghi sai nhóm API của Job/CronJob là `apiVersion: v1`: cả Job và CronJob đều thuộc `apiVersion: batch/v1`. Ngoài ra, CronJob lồng template của Job trong `spec.jobTemplate.spec.template` (không đặt `spec.template` trực tiếp như Job).
- Pod lỗi không tự biến mất: khi Job thất bại, Pod bị lỗi được giữ lại để debug trừ khi bạn đặt `ttlSecondsAfterFinished`. Nếu thử nghiệm nhiều lần, hãy dọn các Job cũ hoặc theo dõi đúng Job vừa tạo.
- Mount `backup-script.sh` từ ConfigMap nhưng gọi trực tiếp `/scripts/backup-script.sh` mà quên `defaultMode: 0755`: file mount từ ConfigMap mặc định có quyền `0644` (không có bit thực thi), sẽ báo `permission denied`. Hãy đặt `defaultMode: 0755` hoặc chạy qua trình thông dịch `["sh", "/scripts/backup-script.sh"]`.
- Lọc Job chạy tay bằng `-l cronjob-name=hourly-backup`: lệnh `kubectl create job --from=cronjob/hourly-backup` **không** tự gắn label `cronjob-name`; thay vào đó Kubernetes liên kết Job với CronJob qua `metadata.ownerReferences` (và annotation `cronjob.kubernetes.io/instantiate: manual`). Hãy kiểm tra theo tên Job hoặc `ownerReferences`.
- Dùng `echo "Backup at $(date)"` trực tiếp trong `command: ["echo", ...]` mà không gọi shell (`sh -c`): không có shell thì `$(date)` sẽ được in nguyên văn thành chuỗi chữ thay vì thời gian thực. Trong bài này dùng script thật `/scripts/backup-script.sh` có shebang `#!/bin/sh` nên `$(date -u ...)` chạy chính xác.

---

## 22. PriorityClass

### Solution

Create namespace `exercise-22`, define the two cluster-scoped PriorityClasses `high-priority` (`value: 1000`, `preemptionPolicy: PreemptLowerPriority`) and `low-priority` (`value: 10`, `preemptionPolicy: Never`), and create `critical-app` (`nginx:1.28`) and `background-job` (`busybox:1.37`, `sleep 3600`) referencing those classes. Do not drain any node on the shared `cka-c1` cluster.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-22
k apply -f - <<'YAML'
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: high-priority
value: 1000
preemptionPolicy: PreemptLowerPriority
globalDefault: false
description: "High priority for critical applications"
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: low-priority
value: 10
preemptionPolicy: Never
globalDefault: false
description: "Low priority for background jobs"
---
apiVersion: v1
kind: Pod
metadata:
  name: critical-app
  namespace: exercise-22
spec:
  priorityClassName: high-priority
  containers:
  - name: app
    image: nginx:1.28
---
apiVersion: v1
kind: Pod
metadata:
  name: background-job
  namespace: exercise-22
spec:
  priorityClassName: low-priority
  containers:
  - name: worker
    image: busybox:1.37
    command: ["sleep", "3600"]
YAML
k -n exercise-22 wait --for=condition=Ready pod/critical-app pod/background-job --timeout=150s
k -n exercise-22 get pod -o custom-columns=NAME:.metadata.name,CLASS:.spec.priorityClassName,PRIORITY:.spec.priority
```

### Verification

```bash
k get priorityclass high-priority low-priority
k -n exercise-22 get pod critical-app -o json | jq '{name: .metadata.name, class: .spec.priorityClassName, priority: .spec.priority}'
k -n exercise-22 get pod background-job -o json | jq '{name: .metadata.name, class: .spec.priorityClassName, priority: .spec.priority}'
```

`critical-app` must show `high-priority` / `1000`, and `background-job` must show `low-priority` / `10`. Both Pods must be Ready.

### Lỗi thường gặp

- Nghĩ rằng Pod ưu tiên cao hơn sẽ luôn chạy trước ngay cả khi node đã hết tài nguyên do Pod ưu tiên thấp đang chiếm: thứ tự ưu tiên chủ yếu áp dụng khi scheduler xếp lịch các Pod **mới**; nếu Pod ưu tiên thấp đã chạy sẵn, Pod ưu tiên cao chỉ vào được khi bật `preemptionPolicy: PreemptLowerPriority` để trục xuất (evict) Pod ưu tiên thấp — còn với `preemptionPolicy: Never`, Pod chỉ chờ chứ không trục xuất Pod khác.
- Nhầm lẫn giữa Priority (do người dùng đặt qua `PriorityClass`) và QoS Class (`Guaranteed`, `Burstable`, `BestEffort`, do Kubernetes tự gán dựa trên `requests`/`limits`): đây là hai cơ chế độc lập cùng ảnh hưởng đến hành vi xếp lịch và trục xuất khi node chịu áp lực tài nguyên.
- Nghĩ rằng tham chiếu tên `PriorityClass` chưa tồn tại sẽ làm Pod kẹt `Pending` mãi không báo lỗi: thực tế trong Kubernetes hiện đại, admission controller `PodPriority` sẽ **từ chối ngay lúc tạo Pod** với lỗi `no PriorityClass with name ... was found` (trừ khi PriorityClass bị xóa sau khi Pod đã được admit). Vì vậy luôn tạo `PriorityClass` trước khi apply Pod.
- Đặt `globalDefault: true` nhầm chỗ: `PriorityClass` là tài nguyên cấp cụm (cluster-scoped) và mỗi cụm chỉ được có **tối đa một** class `globalDefault: true`; nếu đặt nhầm sẽ ảnh hưởng tới các Pod khác trong cụm hoặc bị API từ chối.

---

## 23. Resource Requests Tuning (Pods Won't Schedule)

### Solution

Create namespace `exercise-23` and inspect actual `Allocatable` and currently allocated requests on `cka-c1-worker` and `cka-c1-worker2` (the control-plane node is tainted `NoSchedule`). Deploy `web` with `3` replicas of `nginx:1.27` requesting `500m` CPU and `512Mi` memory. If all 3 replicas fit on the host cluster, increase the CPU request to `max(worker allocatable CPU) + 1000m` so a real Pod stays `Pending` with `Insufficient cpu`, without adding any quotas or changing node resources. Capture `deploy-pending.json` and `pods-pending.json`, record the per-node capacity calculation in `/tmp/exam/23/calculation.txt`, then lower requests to `100m` CPU and `128Mi` memory so all 3 replicas become Ready.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/23
k create namespace exercise-23
k describe nodes cka-c1-worker cka-c1-worker2

k apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: exercise-23
spec:
  replicas: 3
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        resources:
          requests:
            cpu: "500m"
            memory: "512Mi"
YAML

# Check if initial 500m/512Mi already produces Insufficient cpu/memory; otherwise exceed max worker allocatable CPU.
max_cpu_m=$(k get nodes cka-c1-worker cka-c1-worker2 -o json | jq -r '
  def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end;
  [.items[].status.allocatable.cpu | cpu_m] | max | floor')
pending=false
for _ in $(seq 1 12); do
  if k -n exercise-23 get pods -o json | jq -e '
    any(.items[]; .status.phase == "Pending" and any(.status.conditions[]?;
      .type == "PodScheduled" and .status == "False" and
      ((.message // "") | test("Insufficient (cpu|memory)"; "i"))))' >/dev/null 2>&1; then
    pending=true
    break
  fi
  sleep 1
done
if [[ "$pending" != "true" ]]; then
  over_cpu_m=$((max_cpu_m + 1000))
  k -n exercise-23 set resources deployment/web --requests="cpu=${over_cpu_m}m,memory=512Mi"
  pending=false
  for _ in $(seq 1 45); do
    if k -n exercise-23 get pods -o json | jq -e '
      any(.items[]; .status.phase == "Pending" and any(.status.conditions[]?;
        .type == "PodScheduled" and .status == "False" and
        ((.message // "") | test("Insufficient (cpu|memory)"; "i"))))' >/dev/null 2>&1; then
      pending=true
      break
    fi
    sleep 1
  done
  [[ "$pending" == "true" ]]
fi

k -n exercise-23 get deployment web -o json > /tmp/exam/23/deploy-pending.json
k -n exercise-23 get pods -o json > /tmp/exam/23/pods-pending.json

# Document real allocatable and allocated values for both workers, then compute requests for 3 replicas.
{
  echo "Deployment web resource calculation (3 replicas, nginx:1.27)"
  for node in cka-c1-worker cka-c1-worker2; do
    node_alloc=$(k get node "$node" -o json | jq -r '
      def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end;
      def mem_mi:
        if endswith("Ki") then (rtrimstr("Ki")|tonumber)/1024
        elif endswith("Mi") then rtrimstr("Mi")|tonumber
        elif endswith("Gi") then (rtrimstr("Gi")|tonumber)*1024
        elif endswith("Ti") then (rtrimstr("Ti")|tonumber)*1048576
        elif endswith("K") or endswith("k") then (.[:-1]|tonumber)*1000/1048576
        elif endswith("M") then (rtrimstr("M")|tonumber)*1000000/1048576
        elif endswith("G") then (rtrimstr("G")|tonumber)*1000000000/1048576
        else (tonumber/1048576) end;
      "allocatable_cpu=\(.status.allocatable.cpu|cpu_m|floor)m allocatable_memory=\(.status.allocatable.memory|mem_mi|floor)Mi"')
    node_used=$(k get pods -A --field-selector "spec.nodeName=${node},status.phase!=Succeeded,status.phase!=Failed" -o json | jq -r '
      def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end;
      def mem_mi:
        if endswith("Ki") then (rtrimstr("Ki")|tonumber)/1024
        elif endswith("Mi") then rtrimstr("Mi")|tonumber
        elif endswith("Gi") then (rtrimstr("Gi")|tonumber)*1024
        elif endswith("Ti") then (rtrimstr("Ti")|tonumber)*1048576
        elif endswith("K") or endswith("k") then (.[:-1]|tonumber)*1000/1048576
        elif endswith("M") then (rtrimstr("M")|tonumber)*1000000/1048576
        elif endswith("G") then (rtrimstr("G")|tonumber)*1000000000/1048576
        else (tonumber/1048576) end;
      def reqs: [.items[] | ((.spec.containers // []) + ([.spec.initContainers[]? | select(.restartPolicy=="Always")]))[] | .resources.requests // {}];
      "allocated_cpu=\((reqs | map(.cpu // "0" | cpu_m) | add // 0) | floor)m allocated_memory=\((reqs | map(.memory // "0" | mem_mi) | add // 0) | floor)Mi"')
    echo "$node: $node_alloc $node_used"
  done
  echo "Formula: per-pod available = (Allocatable - Allocated) / 3 replicas (keeping buffer)"
  echo "Selected final requests per replica: cpu=100m, memory=128Mi (3 * 100m = 300m CPU, 3 * 128Mi = 384Mi memory)"
} > /tmp/exam/23/calculation.txt

k -n exercise-23 set resources deployment/web --requests=cpu=100m,memory=128Mi
k -n exercise-23 rollout status deployment/web --timeout=150s
k -n exercise-23 get pods -o wide
k -n exercise-23 top pods || true
```

### Verification

```bash
k -n exercise-23 get deployment web
k -n exercise-23 get pods -o wide
k -n exercise-23 get deployment web -o jsonpath='{.spec.template.spec.containers[0].resources.requests}{"\n"}'
cat /tmp/exam/23/calculation.txt
jq -r '.items[] | select(.status.phase=="Pending") | .metadata.name, (.status.conditions[]? | select(.type=="PodScheduled") | .message)' /tmp/exam/23/pods-pending.json
```

`/tmp/exam/23/pods-pending.json` must record a real `Pending` Pod failing with `Insufficient cpu` or `Insufficient memory`, `/tmp/exam/23/calculation.txt` must document both workers' real capacity and math for 3 replicas, and Deployment `web` must end with `3/3` Ready Pods using explicit lower CPU/memory requests (for example `100m` / `128Mi`).

### Lỗi thường gặp

- Dùng công thức cứng "dành 10% overhead cho mỗi node" thay vì kiểm tra thực tế: trên cụm lab cũng như bài thi thật, số lượng Pod hệ thống (Calico, CoreDNS, metrics-server, ingress-nginx...) chiếm phần tài nguyên khác nhau trên từng node. Luôn chạy `kubectl describe node <node>` để xem chính xác `Allocatable` và `Allocated resources` trước khi tính toán.
- Nhầm `requests` với mức tiêu thụ thực tế (`kubectl top`): `requests` là cam kết cứng cho **scheduler**. Ngay cả khi container `nginx` chỉ dùng thực tế ~5Mi RAM và vài millicore CPU, nếu bạn đặt `requests` lớn hơn phần trống của mọi node, Pod sẽ kẹt `Pending` mãi mãi.
- Quên rằng trên cụm máy cấu hình lớn, `500m`/`512Mi` ban đầu vẫn có thể đủ chỗ cho cả 3 replica nên không thấy `Pending`: thay vì tạo `ResourceQuota`/`LimitRange` hoặc sửa node toàn cục, hãy tăng `requests.cpu` của chính Deployment `web` vượt quá `allocatable.cpu` lớn nhất trong 2 worker để tái hiện đúng lỗi `Insufficient cpu` rồi chụp snapshot `deploy-pending.json` và `pods-pending.json`.
- Quên chờ Pod mới tạo sau khi đổi `requests` hoặc chụp `pods-pending.json` quá muộn (sau khi đã hạ `requests`): ảnh chụp cần khớp cùng `.metadata.uid` của Deployment `web` hiện tại và chứa điều kiện `PodScheduled=False` (`Insufficient cpu`/`Insufficient memory`).
- Sửa nhầm `limits` thay vì `requests` hoặc xóa hẳn `requests`: cần đặt lại giá trị `requests.cpu` và `requests.memory` tường minh thấp hơn ban đầu để cả 3 replica chạy ổn định và để lại dư địa cho các workload khác trên cụm.

---

## 24. PriorityClass and Patch Operations

### Solution

Create namespace `exercise-24` and PriorityClass `critical-priority` (`value: 999999999`, `description: "Critical workload"`). This class is renamed from `high-priority` to avoid colliding with Exercise 22 on the shared cluster. Create Deployment `critical-app` (`busybox:1.36`, `sleep 3600`) without `priorityClassName`, wait for it to become Ready, then patch `.spec.template.spec.priorityClassName` with `kubectl patch` and wait for the rollout. Finally create Deployment `standard-app` at default priority (`0`) and compare the Pods' priority values.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
k create namespace exercise-24
k create priorityclass critical-priority \
  --value=999999999 \
  --description="Critical workload"
k -n exercise-24 create deployment critical-app \
  --image=busybox:1.36 \
  --replicas=1 \
  -- sleep 3600
k -n exercise-24 rollout status deployment/critical-app --timeout=150s
k -n exercise-24 patch deployment critical-app \
  -p '{"spec":{"template":{"spec":{"priorityClassName":"critical-priority"}}}}'
k -n exercise-24 rollout status deployment/critical-app --timeout=150s
k -n exercise-24 create deployment standard-app \
  --image=busybox:1.36 \
  --replicas=1 \
  -- sleep 3600
k -n exercise-24 rollout status deployment/standard-app --timeout=150s
```

### Verification

```bash
k get priorityclass critical-priority
k -n exercise-24 get deploy critical-app -o jsonpath='{.spec.template.spec.priorityClassName}{"\n"}'
k -n exercise-24 get pods -o custom-columns=NAME:.metadata.name,CLASS:.spec.priorityClassName,PRIORITY:.spec.priority
k -n exercise-24 get rs -o custom-columns=NAME:.metadata.name,PRIORITYCLASS:.spec.template.spec.priorityClassName
```

`critical-app` must show at least two ReplicaSets (the earlier one without `priorityClassName`, the active one with `critical-priority`), its Ready Pod must have priority `999999999`, and `standard-app` must be Ready with priority `0`.

### Lỗi thường gặp

- Đặt `priorityClassName` ở `spec.priorityClassName` của Deployment thay vì `spec.template.spec.priorityClassName`: Deployment không có trường `priorityClassName` ở cấp ngoài cùng, chỉ Pod template mới có. Nếu gõ nhầm đường dẫn trong `kubectl patch`, lệnh sẽ báo lỗi schema hoặc âm thầm bỏ qua field; đường dẫn đúng là `{"spec":{"template":{"spec":{"priorityClassName":"critical-priority"}}}}`.
- Đặt giá trị quá thấp hoặc sai số chữ số `9` (ví dụ `100` hoặc `999999` như gợi ý rút gọn): thang ưu tiên người dùng là `0` đến `1000000000` (còn `system-cluster-critical` là `2000000000`, `system-node-critical` là `2000001000`). Đề bài yêu cầu đúng `999999999` (chín chữ số 9).
- Quên lệnh `sleep 3600` khi tạo Deployment bằng `busybox:1.36`: image `busybox` mặc định chạy shell không tương tác rồi thoát ngay với mã `0`, khiến Pod rơi vào `CrashLoopBackOff` và không bao giờ Ready. Luôn truyền `-- sleep 3600` (hoặc `command: ["sleep", "3600"]`).
- Tạo `critical-app` kèm sẵn `priorityClassName` ngay từ đầu thay vì tạo trước rồi `kubectl patch`: không tạo được lịch sử ReplicaSet cũ chưa có `priorityClassName` như quy trình patch yêu cầu.
- Dùng lại tên `high-priority` của Exercise 22 trên cùng cụm `cka-c1`: PriorityClass là tài nguyên cấp cụm, nếu trùng tên sẽ ghi đè hoặc xung đột giá trị (`1000` vs `999999999`). Bài 24 dùng tên riêng `critical-priority` để tránh va chạm.

---

## 25. Storage with WaitForFirstConsumer Binding

### Solution

Create namespace `exercise-25` and create `/tmp/k8s-pv` on `cka-c1-worker2`. Apply StorageClass `local-storage` (`kubernetes.io/no-provisioner`, `WaitForFirstConsumer`) and local PV `local-pv-1` (`1Gi`, `ReadWriteOnce`, `Retain`, `local.path: /tmp/k8s-pv`, `nodeAffinity` pinned to `cka-c1-worker2`). Create PVC `local-pvc`, confirm it stays `Pending` and snapshot it to `/tmp/exam/25/pvc-pending.json`, then create `app-pod` (`busybox:1.36`, `sleep 3600`) mounting `local-pvc` at `/data`. Once `local-pvc` binds and `app-pod` is Ready on `cka-c1-worker2`, write `test data` to `/data/test.txt` and read it back.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/25
k create namespace exercise-25
ckx-node cka-c1-worker2 'mkdir -p /tmp/k8s-pv'
k apply -f - <<'YAML'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-storage
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
---
apiVersion: v1
kind: PersistentVolume
metadata:
  name: local-pv-1
spec:
  capacity:
    storage: 1Gi
  accessModes:
  - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: local-storage
  local:
    path: /tmp/k8s-pv
  nodeAffinity:
    required:
      nodeSelectorTerms:
      - matchExpressions:
        - key: kubernetes.io/hostname
          operator: In
          values:
          - cka-c1-worker2
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: local-pvc
  namespace: exercise-25
spec:
  accessModes:
  - ReadWriteOnce
  storageClassName: local-storage
  resources:
    requests:
      storage: 1Gi
YAML
sleep 3
k -n exercise-25 get pvc local-pvc -o json > /tmp/exam/25/pvc-pending.json
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: app-pod
  namespace: exercise-25
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "3600"]
    volumeMounts:
    - name: data
      mountPath: /data
  volumes:
  - name: data
    persistentVolumeClaim:
      claimName: local-pvc
YAML
k -n exercise-25 wait --for=condition=Ready pod/app-pod --timeout=150s
k -n exercise-25 exec app-pod -- sh -c 'echo "test data" > /data/test.txt'
k -n exercise-25 exec app-pod -- cat /data/test.txt
```

### Verification

```bash
k get storageclass local-storage
k get pv local-pv-1
k -n exercise-25 get pvc local-pvc
k -n exercise-25 get pod app-pod -o wide
k -n exercise-25 exec app-pod -- cat /data/test.txt
ckx-node cka-c1-worker2 'cat /tmp/k8s-pv/test.txt'
```

`local-pvc` must be `Bound` to `local-pv-1` with the same UID as in `/tmp/exam/25/pvc-pending.json`, `app-pod` must run on `cka-c1-worker2`, and both `/data/test.txt` and `cka-c1-worker2:/tmp/k8s-pv/test.txt` must contain `test data`.

### Lỗi thường gặp

- Hoảng loạn khi thấy `local-pvc` kẹt `Pending` sau khi tạo: với `volumeBindingMode: WaitForFirstConsumer`, đây là **hành vi thiết kế đúng**, không phải lỗi. Kubernetes trì hoãn việc bind PVC cho đến khi có một Pod thực sự sử dụng PVC để đảm bảo chọn đúng node khớp `nodeAffinity` của PV. Trong bài thi, thấy PVC `Pending` hãy kiểm tra `volumeBindingMode` của StorageClass trước tiên.
- Thiếu thư mục `/tmp/k8s-pv` trên node `cka-c1-worker2` hoặc quên khai báo `nodeAffinity` cho `local` PV: khác với `hostPath`, volume `local` **bắt buộc** có `spec.nodeAffinity` và yêu cầu thư mục tồn tại sẵn trên đúng node (`cka-c1-worker2`). Nếu thiếu thư mục, Pod sẽ kẹt khi mount với lỗi thư mục không tồn tại; nếu thiếu `nodeAffinity`, API server từ chối tạo PV.
- Ghim `app-pod` vào nhầm node khác (`cka-c1-worker` thay vì `cka-c1-worker2`): scheduler sẽ không thể xếp lịch Pod vì `local-pv-1` chỉ nằm trên `cka-c1-worker2`, làm cả Pod lẫn PVC kẹt `Pending`. Tốt nhất để scheduler tự đặt Pod theo `nodeAffinity` của PV.
- Quên chụp `/tmp/exam/25/pvc-pending.json` trước khi tạo `app-pod`: sau khi tạo Pod, PVC nhanh chóng chuyển sang `Bound` và không còn ghi nhận được trạng thái `Pending` ban đầu (và nếu xóa tạo lại PVC thì UID sẽ thay đổi không khớp PVC đang `Bound`).
- Quên `command: ["sleep", "3600"]` cho container `busybox:1.36`: Pod sẽ chạy xong ngay lập tức và rơi vào `CrashLoopBackOff`, không thể thực thi `kubectl exec` để ghi `/data/test.txt`.

---

## 26. CRI-dockerd Installation and Kubelet Switch (Worker 2)

### Solution

Work exclusively on `cka-c5-worker2`, where Docker Engine is already running and `/opt/cri/cri-dockerd.deb` (`v0.4.11`) is staged offline. Because KIND on Debian 13 places `containerd` in `/usr/local/bin` with no `dpkg` `containerd` package, install with `dpkg --ignore-depends=containerd -i /opt/cri/cri-dockerd.deb`. Ensure the `docker` group exists, persist `overlay`, `br_netfilter`, and the CRI `sysctl` settings, enable/start `cri-docker.socket` and `cri-docker.service`, and update `kubelet`'s container runtime endpoint in `/var/lib/kubelet/kubeadm-flags.env` (and `/var/lib/kubelet/config.yaml` if present) to `unix:///run/cri-dockerd.sock` — never adding the removed `--container-runtime=remote` flag.

### Commands / YAML

```bash
ckx-node cka-c5-worker2 <<'NODE'
set -euo pipefail

# 1. Ensure docker group exists and install cri-dockerd without dpkg containerd dependency
groupadd -f docker
dpkg --ignore-depends=containerd -i /opt/cri/cri-dockerd.deb
cri-dockerd --version

# 2. Load/persist kernel modules and apply/persist sysctl parameters
cat > /etc/modules-load.d/99-kubernetes-cri.conf <<'EOF'
overlay
br_netfilter
EOF
grep -qw overlay /proc/filesystems || modprobe overlay
test -r /proc/sys/net/bridge/bridge-nf-call-iptables || modprobe br_netfilter

cat > /etc/sysctl.d/99-kubernetes-cri.conf <<'EOF'
net.bridge.bridge-nf-call-iptables = 1
net.ipv4.ip_forward = 1
EOF
sysctl --system

# 3. Enable and start actual systemd units (cri-docker.socket and cri-docker.service)
systemctl daemon-reload
systemctl enable cri-docker.socket cri-docker.service
systemctl start cri-docker.socket
systemctl start cri-docker.service

# 4. Verify socket and CRI handshake
ls -la /run/cri-dockerd.sock
crictl --runtime-endpoint unix:///run/cri-dockerd.sock version

# 5. Switch kubelet CRI endpoint (do NOT edit /etc/kubernetes/kubelet.conf and do NOT pass --container-runtime=remote)
if [ -f /var/lib/kubelet/kubeadm-flags.env ]; then
  if grep -q -- '--container-runtime-endpoint=' /var/lib/kubelet/kubeadm-flags.env; then
    sed -i 's|--container-runtime-endpoint=[^"[:space:]]*|--container-runtime-endpoint=unix:///run/cri-dockerd.sock|g' /var/lib/kubelet/kubeadm-flags.env
  else
    sed -i 's|"| --container-runtime-endpoint=unix:///run/cri-dockerd.sock"|2' /var/lib/kubelet/kubeadm-flags.env
  fi
fi
if [ -f /var/lib/kubelet/config.yaml ] && grep -Eq '^[[:space:]]*containerRuntimeEndpoint:' /var/lib/kubelet/config.yaml; then
  sed -i 's|^[[:space:]]*containerRuntimeEndpoint:.*|containerRuntimeEndpoint: unix:///run/cri-dockerd.sock|' /var/lib/kubelet/config.yaml
fi

systemctl daemon-reload
systemctl restart kubelet
systemctl is-active kubelet
NODE

kubectl --context cka-c5 get nodes -o wide
```

### Verification

```bash
ckx-node cka-c5-worker2 'dpkg-query -W -f="${Status}\n" cri-dockerd && systemctl is-active cri-docker.socket cri-docker.service kubelet'
ckx-node cka-c5-worker2 'ls -la /run/cri-dockerd.sock && crictl --runtime-endpoint unix:///run/cri-dockerd.sock version'
kubectl --context cka-c5 get nodes -o custom-columns=NAME:.metadata.name,RUNTIME:.status.nodeInfo.containerRuntimeVersion,READY:.status.conditions[-1].status
```

Confirm `cka-c5-worker2` reports `docker://` and `Ready`, while `cka-c5-control-plane` and `cka-c5-worker` stay on `containerd://`.

### Lỗi thường gặp

- KIND dùng chung nhân Linux với máy chạy Docker. Nếu nhân đã tích hợp sẵn tính năng, lệnh `modprobe` có thể báo thiếu tệp dù tính năng vẫn hoạt động. Kiểm tra `overlay` trong `/proc/filesystems` và giá trị `net.bridge.bridge-nf-call-iptables` bằng `sysctl`. Vẫn cần khai báo cả hai module trong `/etc/modules-load.d/`.

- **Thiếu cấu hình IP forwarding và kernel modules trước khi chạy:** Nếu cài `cri-dockerd` xong nhưng chưa bật `net.ipv4.ip_forward = 1`, `net.bridge.bridge-nf-call-iptables = 1` hoặc chưa nạp/bền vững `overlay` và `br_netfilter`, mạng Pod trên node có thể lỗi và node kẹt `NotReady`. Hãy hoàn tất cấu hình mạng dưới `/etc/modules-load.d/` và `/etc/sysctl.d/` trước khi khởi động `cri-docker.service` và `kubelet`.
- **Chỉ reload thay vì restart `kubelet`:** Khi thay đổi runtime endpoint của `kubelet`, bắt buộc chạy đầy đủ `systemctl daemon-reload` rồi `systemctl restart kubelet` (không chỉ reload) để `kubelet` kết nối lại tới `/run/cri-dockerd.sock`.
- **Lỗi dependency `containerd` khi chạy `dpkg -i`:** Trên node KIND chạy Debian 13, `containerd` nằm ở `/usr/local/bin/containerd` và không có gói `containerd` trong cơ sở dữ liệu `dpkg`, nên `dpkg -i /opt/cri/cri-dockerd.deb` thuần sẽ báo thiếu dependency `containerd`. Hãy dùng `dpkg --ignore-depends=containerd -i /opt/cri/cri-dockerd.deb` (và tuyệt đối không cài đè gói `containerd` của hệ thống).
- **Dùng sai tên systemd unit và thiếu nhóm `docker`:** Gói `cri-dockerd` v0.4.11 cài hai unit có tên thật là **`cri-docker.socket`** và **`cri-docker.service`** (không phải `cri-dockerd.service`), đồng thời socket yêu cầu nhóm `docker` tồn tại (`groupadd -f docker`). Dùng nhầm `systemctl enable cri-dockerd` sẽ báo unit không tồn tại.
- **Nhầm file cấu hình và cờ đã bị loại bỏ trên Kubernetes v1.37:** Tài liệu cũ hướng dẫn sửa `/etc/kubernetes/kubelet.conf` và thêm `--container-runtime=remote` — cả hai đều sai trên Kubernetes hiện đại! `/etc/kubernetes/kubelet.conf` là **kubeconfig** xác thực với API server, còn cờ `--container-runtime=remote` đã bị gỡ từ Kubernetes v1.27 (gây crash `kubelet`). Hãy chỉnh `--container-runtime-endpoint=unix:///run/cri-dockerd.sock` trong `/var/lib/kubelet/kubeadm-flags.env` (và `containerRuntimeEndpoint` trong `/var/lib/kubelet/config.yaml` nếu có).
- **Thao tác nhầm node:** Phải thực hiện duy nhất trên `cka-c5-worker2`; không chỉnh sửa `cka-c5-control-plane` hay `cka-c5-worker` để tránh làm hỏng các câu hỏi khác trên cùng cụm.

---

## 27. CNI Installation (Calico/Tigera Operator)

### Solution

Start on the jumphost targeting context `cka-c3`. Read the actual `podSubnet` from the `kubeadm-config` ConfigMap in `kube-system` (`10.246.0.0/16`) and save it to `/tmp/exam/27/pod-cidr.txt`. Apply `operator-crds.yaml` and `tigera-operator.yaml` from `/tmp/exam-assets/scripts/vendor/` with server-side apply (avoiding the CRD annotation size limit), wait for `tigera-operator` to become available, extract **only the `Installation` custom resource** from `custom-resources.yaml` (skipping optional `Goldmane` / `Whisker` components to save RAM), update `cidr:` to match the cluster `podSubnet`, apply it, wait for `calico-node`, `calico-kube-controllers`, `coredns`, and both nodes to become `Ready`, then test cross-node Pod HTTP connectivity and `NetworkPolicy` blocking.

### Commands / YAML

```bash
k() { kubectl --context cka-c3 "$@"; }
mkdir -p /tmp/exam/27

POD_CIDR=$(k -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' \
  | awk '/podSubnet:/ {print $2; exit}')
printf '%s\n' "$POD_CIDR" > /tmp/exam/27/pod-cidr.txt

k apply --server-side -f /tmp/exam-assets/scripts/vendor/operator-crds.yaml
k apply --server-side -f /tmp/exam-assets/scripts/vendor/tigera-operator.yaml
k -n tigera-operator wait --for=condition=Available deployment/tigera-operator --timeout=300s

awk '
  /^---[[:space:]]*$/ { if (keep) { print buf; found=1 } buf=""; keep=0; next }
  { buf = buf $0 "\n" }
  /^kind:[[:space:]]*Installation[[:space:]]*$/ { keep=1 }
  END { if (keep) { print buf; found=1 } exit !found }
' /tmp/exam-assets/scripts/vendor/custom-resources.yaml \
  | sed -E "s|(cidr:[[:space:]]*)[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+|\1${POD_CIDR}|g" \
  > /tmp/exam/27/installation.yaml
k apply --server-side -f /tmp/exam/27/installation.yaml

until k -n calico-system get daemonset calico-node >/dev/null 2>&1; do sleep 3; done
k -n calico-system rollout status daemonset/calico-node --timeout=300s
k -n calico-system wait --for=condition=Available deployment/calico-kube-controllers --timeout=300s
k -n kube-system wait --for=condition=Available deployment/coredns --timeout=180s
k wait --for=condition=Ready nodes --all --timeout=180s
```

### Verification

```bash
cat /tmp/exam/27/pod-cidr.txt
k get installation default -o jsonpath='{.spec.calicoNetwork.ipPools}'
k get nodes -o wide
k -n calico-system get pods -o wide

k create namespace q27-check
k -n q27-check run srv --image=busybox:1.36 --restart=Never --overrides='{"spec":{"nodeName":"cka-c3-worker"}}' -- \
  sh -c 'mkdir -p /www && echo ok > /www/index.html && exec httpd -f -p 8080 -h /www'
k -n q27-check run cli --image=busybox:1.36 --restart=Never --overrides='{"spec":{"nodeName":"cka-c3-control-plane"}}' -- \
  sleep 300
k -n q27-check wait --for=condition=Ready pod/srv pod/cli --timeout=90s
SRV_IP=$(k -n q27-check get pod srv -o jsonpath='{.status.podIP}')
k -n q27-check exec cli -- wget -qO- -T 5 "http://${SRV_IP}:8080/"
k -n q27-check apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-srv
spec:
  podSelector:
    matchLabels:
      run: srv
  policyTypes:
  - Ingress
  ingress: []
YAML
k -n q27-check exec cli -- wget -qO- -T 3 "http://${SRV_IP}:8080/"  # expected timeout
k delete namespace q27-check
```

Confirm both nodes are `Ready`, `Installation/default` uses `10.246.0.0/16`, Pod IPs belong to `10.246.0.0/16`, cross-node HTTP succeeds before the `NetworkPolicy`, and times out after applying `deny-srv`. (Optional `Goldmane`/`Whisker` components are skipped in the commands above to save RAM, though grading does not fail if additional CRs from `custom-resources.yaml` were applied.)

### Lỗi thường gặp

- Cài Calico với CIDR mặc định (`192.168.0.0/16`) mà không kiểm tra `podSubnet` thực tế của cluster (`10.246.0.0/16`): mạng giữa hai node sẽ hỏng, Pod trên hai node khác nhau không thể giao tiếp hoặc bị lỗi định tuyến/IPAM, buộc phải gỡ và cài lại với đúng CIDR. Luôn đọc `kubeadm-config` trong `kube-system` hoặc tham số `--cluster-cidr` của `kube-controller-manager` trước khi áp `Installation`.
- Áp nguyên toàn bộ file `custom-resources.yaml` thay vì chỉ lấy resource `Installation`: file upstream Tigera v3.33.1 có thể kèm thêm `APIServer`, `Goldmane` và `Whisker`, tiêu tốn thêm RAM không cần thiết trên cluster nhỏ (`cka-c3`). Hãy chỉ trích xuất và áp `kind: Installation` với đúng CIDR.
- Dùng `kubectl apply -f operator-crds.yaml` (client-side apply) thay vì `kubectl apply --server-side -f` hoặc `kubectl create -f`: các CRD của Tigera rất lớn nên dễ vượt giới hạn `262144` byte của annotation `kubectl.kubernetes.io/last-applied-configuration` và báo lỗi.
- Áp `Installation` trước khi `tigera-operator` sẵn sàng hoặc vội kết luận lỗi khi `calico-system` chưa lên ngay: Tigera Operator cần thời gian khởi tạo và kéo/chạy `calico-node`, `calico-kube-controllers` (có thể mất 2–3 phút). Hãy chờ `deployment/tigera-operator` đạt `Available` và theo dõi `calico-system`.
- Viết manifest `Installation` thủ công theo mẫu cũ có trường sai (ví dụ `pointerSize: Felix` không hợp lệ) hoặc dùng bản manifest cũ không khớp với CRD của operator: hãy trích xuất `Installation` trực tiếp từ `/tmp/exam-assets/scripts/vendor/custom-resources.yaml` do đề cung cấp.

---

## 28. Complex NetworkPolicy (Multi-Namespace, Traffic Control)

### Solution

Start on the jumphost targeting context `cka-c1`. Create and label the `frontend`, `backend`, and `database` namespaces, deploy the three labeled workloads (`nginx:1.27` on `80`; `busybox:1.36` `httpd` on `8080`/`9090`; real `redis:7.4-alpine` listening on `6379` and `6380` with `--bind 0.0.0.0 --protected-mode no --save '' --appendonly no`) and their Services, then apply default-deny Ingress/Egress policies, DNS egress (UDP `53`) in all three namespaces, AND matching **both** Ingress (on the destination) and Egress (on the source) allow policies for `frontend -> backend:8080` and `backend -> database:6379`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }

k create namespace frontend
k create namespace backend
k create namespace database
k label namespace frontend name=frontend
k label namespace backend name=backend
k label namespace database name=database

k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: frontend-web
  namespace: frontend
  labels:
    tier: frontend
spec:
  containers:
  - name: web
    image: nginx:1.27
    ports:
    - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: frontend-web
  namespace: frontend
spec:
  type: ClusterIP
  selector:
    tier: frontend
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: backend-api
  namespace: backend
  labels:
    tier: backend
spec:
  containers:
  - name: api
    image: busybox:1.36
    command: ["sh", "-c", "mkdir -p /www && echo backend-ok > /www/index.html && httpd -p 9090 -h /www && exec httpd -f -p 8080 -h /www"]
    ports:
    - containerPort: 8080
    - containerPort: 9090
---
apiVersion: v1
kind: Service
metadata:
  name: backend-api
  namespace: backend
spec:
  type: ClusterIP
  selector:
    tier: backend
  ports:
  - port: 8080
    targetPort: 8080
---
apiVersion: v1
kind: Pod
metadata:
  name: database-redis
  namespace: database
  labels:
    tier: database
spec:
  containers:
  - name: redis
    image: redis:7.4-alpine
    command:
    - sh
    - -c
    - redis-server --port 6380 --bind 0.0.0.0 --protected-mode no --save '' --appendonly no --daemonize yes && exec redis-server --port 6379 --bind 0.0.0.0 --protected-mode no --save '' --appendonly no
    ports:
    - containerPort: 6379
    - containerPort: 6380
---
apiVersion: v1
kind: Service
metadata:
  name: database-redis
  namespace: database
spec:
  type: ClusterIP
  selector:
    tier: database
  ports:
  - port: 6379
    targetPort: 6379
YAML

k -n frontend wait --for=condition=Ready pod/frontend-web --timeout=90s
k -n backend wait --for=condition=Ready pod/backend-api --timeout=90s
k -n database wait --for=condition=Ready pod/database-redis --timeout=120s

for ns in frontend backend database; do
  k apply -f - <<YAML
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: ${ns}
spec:
  podSelector: {}
  policyTypes:
  - Ingress
  - Egress
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns-egress
  namespace: ${ns}
spec:
  podSelector: {}
  policyTypes:
  - Egress
  egress:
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
YAML
done

k apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-egress-to-backend
  namespace: frontend
spec:
  podSelector:
    matchLabels:
      tier: frontend
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          name: backend
      podSelector:
        matchLabels:
          tier: backend
    ports:
    - protocol: TCP
      port: 8080
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend-to-backend
  namespace: backend
spec:
  podSelector:
    matchLabels:
      tier: backend
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: frontend
      podSelector:
        matchLabels:
          tier: frontend
    ports:
    - protocol: TCP
      port: 8080
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-backend-egress-to-database
  namespace: backend
spec:
  podSelector:
    matchLabels:
      tier: backend
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          name: database
      podSelector:
        matchLabels:
          tier: database
    ports:
    - protocol: TCP
      port: 6379
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-backend-to-database
  namespace: database
spec:
  podSelector:
    matchLabels:
      tier: database
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          name: backend
      podSelector:
        matchLabels:
          tier: backend
    ports:
    - protocol: TCP
      port: 6379
YAML
```

### Verification

```bash
for ns in frontend backend database; do k -n "$ns" get networkpolicies; done
k -n frontend exec frontend-web -- curl -fsS --max-time 3 http://backend-api.backend.svc.cluster.local:8080/
k -n backend exec backend-api -- sh -c 'printf "PING\r\nQUIT\r\n" | nc -w 3 database-redis.database.svc.cluster.local 6379'
k -n backend exec backend-api -- nslookup kubernetes.default.svc.cluster.local
DB_IP=$(k -n database get pod database-redis -o jsonpath='{.status.podIP}')
k -n frontend exec frontend-web -- curl --connect-timeout 3 --max-time 4 "http://${DB_IP}:6379/"  # expected timeout
```

Confirm `frontend -> backend:8080` returns `backend-ok`, `backend -> database-redis:6379` returns `+PONG`, DNS resolves in all three namespaces, and all disallowed flows time out (not connection refused).

### Lỗi thường gặp

- Bẫy quy tắc hai chiều (lỗi phổ biến nhất): chỉ viết `Ingress` trên `backend`/`database` mà quên mở `Egress` tương ứng trên Pod nguồn (`frontend`/`backend`). Khi namespace có policy `Egress` (kể cả chỉ để mở DNS UDP `53`), mọi chiều ra khác đều bị chặn ngầm. Cả **egress ở nguồn** lẫn **ingress ở đích** đều phải cho phép thì lưu lượng mới đi qua.
- Quên mở DNS egress (UDP `53`): sau khi bật cô lập egress, mọi lệnh phân giải tên `*.svc.cluster.local` hoặc `kubernetes.default` đều bị timeout. Hãy thêm policy cho phép UDP `53` tới `kube-dns` trong `kube-system` (hoặc `to: []` UDP `53`) cho cả ba namespace.
- Gõ sai hoa/thường hoặc chính tả label selector (ví dụ `tier: Backend` thay vì `tier: backend`, hoặc quên gắn nhãn cho namespace): NetworkPolicy khớp nhãn phân biệt hoa/thường và không báo lỗi khi không khớp bất kỳ Pod/namespace nào. Luôn đối chiếu bằng `kubectl get ns --show-labels` và `kubectl get pods -A --show-labels`.
- Để `redis-server` ở chế độ bảo vệ mặc định (`protected-mode yes`) hoặc chỉ lắng nghe `127.0.0.1`: kết nối từ `backend` sẽ bị Redis từ chối dù NetworkPolicy đã mở đúng. Khi chạy Redis không mật khẩu trong lab, hãy truyền `--bind 0.0.0.0 --protected-mode no`.
- Gửi `PING\r\n` qua `busybox nc` mà không kèm `QUIT\r\n` (hoặc đóng stdin quá sớm): `nc` có thể ngắt kết nối trước khi kịp nhận phản hồi `+PONG`. Dùng `printf 'PING\r\nQUIT\r\n' | nc -w 3 ...` để Redis trả `+PONG` rồi đóng sạch.
- Nhầm rằng `NetworkPolicy` luôn được thực thi trên mọi CNI: các CNI như flannel/kubenet không enforce `NetworkPolicy`, chỉ các CNI như Calico/Cilium mới thực sự chặn gói tin. Trên `cka-c1` đã cài Calico nên nếu lưu lượng cấm vẫn thông thì lỗi nằm ở chính policy.
- Nhầm lẫn `podSelector: {}` / `namespaceSelector: {}` và danh sách hai mục tách rời vs một mục gộp trong `from`/`to`: `namespaceSelector` và `podSelector` đặt **cùng một phần tử mảng** (AND) chỉ chọn Pod khớp trong namespace khớp; nếu tách thành hai dấu `-` riêng (OR) sẽ mở rộng cho toàn bộ namespace hoặc toàn bộ Pod cùng namespace. Ngoài ra `podSelector: {}` khớp mọi Pod trong namespace hiện tại, còn `namespaceSelector: {}` khớp mọi namespace.
- Hành vi `endPort` khác nhau giữa các phiên bản CNI/Calico: nếu dùng dải cổng (`port` + `endPort`), luôn kiểm thử trực tiếp cổng biên trên để tránh sai lệch; với đề bài này chỉ cần mở đúng một cổng (`8080` và `6379`).
- Nhầm giữa `timeout` và `connection refused`: khi policy chặn gói tin, kết nối sẽ **timeout**; nếu nhận `connection refused` (RST) nghĩa là gói tin đã tới được Pod đích nhưng không có tiến trình lắng nghe trên cổng đó (ví dụ quên chạy listener trên `9090` hoặc `6380`). Luôn kiểm chứng tiến trình đang lắng nghe bên trong Pod đích.

---

## 29. Troubleshoot Broken Cluster (Incorrect etcd Endpoint)

### Solution

Because the API server is down, SSH directly to `cka-c4-control-plane`. Compare `--etcd-servers=` in `/etc/kubernetes/manifests/kube-apiserver.yaml` against `--listen-client-urls=` in `/etc/kubernetes/manifests/etcd.yaml` (the source of truth). The manifest currently points to wrong port `2384` instead of the client port `2379`. Update `--etcd-servers=` in place to `https://127.0.0.1:2379` (matching `etcd.yaml`), wait for `kubelet` to recreate the static Pod (restarting `kubelet` once if it does not pick up the change), and verify `/readyz`, `get nodes`, and `get pods -A`.

### Commands / YAML

```bash
ckx-node cka-c4-control-plane <<'NODE'
set -euo pipefail

# 1. Inspect current apiserver etcd-servers flag and etcd listen-client-urls
grep 'etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
grep 'listen-client-urls' /etc/kubernetes/manifests/etcd.yaml

# 2. Extract the loopback/first client URL from etcd.yaml and fix kube-apiserver.yaml in place
client_urls=$(sed -n "s/.*--listen-client-urls=\\([^\"'[:space:]]*\\).*/\\1/p" /etc/kubernetes/manifests/etcd.yaml | head -n 1)
target_url=$(printf '%s\n' "$client_urls" | tr ',' '\n' | grep '^https://127\.0\.0\.1:' | head -n 1 || true)
[ -n "$target_url" ] || target_url=$(printf '%s\n' "$client_urls" | cut -d',' -f1)
sed -i "s|--etcd-servers=[^\"'[:space:]]*|--etcd-servers=$target_url|" /etc/kubernetes/manifests/kube-apiserver.yaml
grep 'etcd-servers' /etc/kubernetes/manifests/kube-apiserver.yaml
NODE

# 3. Wait for API server to come back (restart kubelet only if manifest reload stalls)
k() { kubectl --context cka-c4 "$@"; }
restarted=0
for i in $(seq 1 45); do
  if [ "$(k get --raw=/readyz 2>/dev/null || true)" = "ok" ]; then
    break
  fi
  if [ "$i" -eq 10 ] && [ "$restarted" = "0" ]; then
    ckx-node cka-c4-control-plane systemctl restart kubelet
    restarted=1
  fi
  sleep 2
done

# 4. Verify cluster health
k get --raw=/readyz
k -n kube-system get pod kube-apiserver-cka-c4-control-plane
k get nodes
k get pods -A
```

### Verification

```bash
ckx-node cka-c4-control-plane "grep -E 'etcd-servers|listen-client-urls' /etc/kubernetes/manifests/kube-apiserver.yaml /etc/kubernetes/manifests/etcd.yaml"
ckx-node cka-c4-control-plane 'crictl ps | grep kube-apiserver'
kubectl --context cka-c4 get --raw=/readyz
kubectl --context cka-c4 get nodes
kubectl --context cka-c4 get pods -A
```

Confirm `--etcd-servers` matches a client URL from `etcd.yaml` (`https://127.0.0.1:2379`), `kube-apiserver` is running and stable, `/readyz` returns `ok`, `cka-c4-control-plane` is `Ready`, and `get pods -A` succeeds.

### Lỗi thường gặp

- **Sửa theo phỏng đoán thay vì đối chiếu `etcd.yaml`:** Thấy IP/port sai trong `kube-apiserver.yaml` nhưng lại tự đoán giá trị mới thay vì đọc `--listen-client-urls` trong `/etc/kubernetes/manifests/etcd.yaml`. **Luôn đối chiếu từ nguồn chuẩn (`etcd.yaml`)** — sai một ký tự địa chỉ hoặc giao thức vẫn khiến API server crash liên tục.
- **Chạy `kubectl apply` cho static Pod manifest:** `kubectl apply` không quản lý được static Pod (và API server cũng đang chết nên lệnh càng không chạy được). Phải sửa trực tiếp file trong `/etc/kubernetes/manifests/kube-apiserver.yaml`. Nếu sau ~10 giây `kubelet` vẫn chưa khởi động lại Pod do race condition khi theo dõi file (file watch trên ổ đĩa nhanh), hãy chạy `systemctl restart kubelet` trên `cka-c4-control-plane`.
- **Nhầm chứng chỉ TLS giữa các endpoint etcd:** Nếu chuyển đổi giữa các endpoint etcd khác nhau, hãy kiểm tra cấu hình TLS/chứng chỉ (`--client-cert-auth`, CA và key/cert) khớp với nhau. Lệch CA sẽ gây lỗi `x509: certificate signed by unknown authority` dù đúng IP và cổng.
- **Nhầm cổng client với cổng sai/cổng peer:** Cổng client mặc định của etcd là **`2379`**, không phải `2384` (hay cổng peer `2380`). Luôn xác nhận lại bằng `grep 'listen-client-urls' /etc/kubernetes/manifests/etcd.yaml`.
- **Bẫy hostname và IP trong cụm HA:** Một số cụm dùng hostname (ví dụ `etcd-0`) thay vì IP cho `--etcd-servers`. Khi API server chết, DNS của cụm không hoạt động nên log dễ báo "name resolution failed" — đừng vội đổi hostname sang IP cứng (dễ làm hỏng cụm HA), mà hãy kiểm tra định dạng kết nối, `/etc/hosts` hoặc endpoint thực tế trong `etcd.yaml`.

---

## 30. TLS Configuration Update

### Solution

Start on the jumphost targeting context `cka-c1`. Inspect `tls-config` and `deployment/tls-app` in `exercise-30` to confirm `ssl_protocols TLSv1.3;` is mounted via `subPath`. Update `tls-config` to `ssl_protocols TLSv1.2 TLSv1.3;` (keeping TLS 1.3 enabled and leaving TLS 1.0/1.1 disabled), run `kubectl rollout restart deployment/tls-app`, wait for rollout completion, then verify real TLS 1.2 and TLS 1.3 handshakes (and TLS 1.1 rejection) via `kubectl port-forward`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }

k -n exercise-30 describe deployment tls-app
k -n exercise-30 get cm tls-config -o yaml

k -n exercise-30 get cm tls-config -o json \
  | jq '.data["default.conf"] |= sub("ssl_protocols[[:space:]]+[^;]+;"; "ssl_protocols TLSv1.2 TLSv1.3;")' \
  | k -n exercise-30 replace -f -

k -n exercise-30 rollout restart deployment/tls-app
k -n exercise-30 rollout status deployment/tls-app --timeout=120s
```

### Verification

```bash
PF_LOG=$(mktemp)
kubectl --context cka-c1 -n exercise-30 port-forward svc/tls-app :443 >"$PF_LOG" 2>&1 &
PF_PID=$!
sleep 2
PORT=$(sed -n 's/.*127\.0\.0\.1:\([0-9]*\) ->.*/\1/p' "$PF_LOG" | head -n1)

echo | openssl s_client -connect "127.0.0.1:${PORT}" -servername tls-app.exercise-30.svc.cluster.local -tls1_2 2>&1 | grep -E 'Protocol|Cipher'
echo | openssl s_client -connect "127.0.0.1:${PORT}" -servername tls-app.exercise-30.svc.cluster.local -tls1_3 2>&1 | grep -E 'Protocol|Cipher'
echo | openssl s_client -connect "127.0.0.1:${PORT}" -servername tls-app.exercise-30.svc.cluster.local -tls1_1 -cipher 'DEFAULT:@SECLEVEL=0' 2>&1 | grep -E 'Protocol|alert|error' || true
curl -sk --tlsv1.2 --tls-max 1.2 "https://127.0.0.1:${PORT}/"
curl -sk --tlsv1.3 "https://127.0.0.1:${PORT}/"

kill "$PF_PID" && rm -f "$PF_LOG"
```

Confirm both `TLSv1.2` and `TLSv1.3` negotiate successfully and return `tls-ok`, while `TLSv1.1` fails the handshake.

### Lỗi thường gặp

- Sửa ConfigMap xong nhưng quên restart Deployment: ConfigMap được mount qua `subPath` không tự đồng bộ vào Pod đang chạy, và nginx cũng không tự nạp lại cấu hình khi file đổi. Phải chạy `kubectl rollout restart deployment/tls-app` (hoặc tạo lại Pod) rồi chờ rollout hoàn tất thì cấu hình mới có hiệu lực.
- Thay thế `TLSv1.3` bằng `TLSv1.2` thay vì **bổ sung**: đọc lướt đề dễ khiến bạn sửa thành `ssl_protocols TLSv1.2;`, làm hỏng kết nối TLS 1.3 hiện có. Cần ghi cả hai: `ssl_protocols TLSv1.2 TLSv1.3;`.
- Bật nhầm `TLSv1` hoặc `TLSv1.1` khi mở rộng giao thức: các giao thức cũ đã lỗi thời và vi phạm yêu cầu bảo mật; chỉ bật đúng `TLSv1.2 TLSv1.3`.
- Dùng sai cú pháp `openssl s_client`: quên `-connect <host>:<port>`, quên `-tls1_2` / `-tls1_3` (nên luôn thương lượng lên phiên bản cao nhất), thiếu `echo |` làm lệnh treo chờ stdin, hoặc quên `2>&1` / `2>/dev/null` gây khó đọc.
- Kiểm thử ngay lập tức sau khi chạy `rollout restart` trong lúc Pod cũ đang kết thúc hoặc Pod mới chưa Ready: kết nối có thể bị từ chối tạm thời hoặc vẫn chạm vào Pod cũ chỉ hỗ trợ TLS 1.3. Hãy luôn chờ `kubectl rollout status deployment/tls-app` xong trước khi test.
- Không biết cấu hình TLS nằm ở đâu: trong thực tế có thể nằm trong ConfigMap dạng file mount, biến môi trường, cờ lệnh container hoặc Secret. Hãy kiểm tra `kubectl describe deployment` trước khi chỉnh sửa.

---

## 31. Argo CD Setup (GitOps Deployment)

### Solution

Install Argo CD `v3.2.6` into namespace `argocd` from the staged upstream manifest `/tmp/exam-assets/scripts/vendor/install.yaml` using `kubectl apply --server-side --force-conflicts` (do not install CRDs separately — `install.yaml` already ships them, and server-side apply avoids the 256 KB client-side annotation limit on the Argo CD CRDs). Wait for `argocd-server`, `argocd-repo-server`, and `argocd-application-controller` to become Ready. Save the `Application` manifest (no CRDs) to `/tmp/exam/31/application.yaml`, verify GitHub reachability (`git ls-remote`), apply it, and wait for `my-app` to sync and deploy `guestbook-ui` into `exercise-31`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/31

# 1. Verify upstream repository is reachable (optional pre-check)
git ls-remote https://github.com/argoproj/argocd-example-apps.git HEAD

# 2. Create argocd namespace and install Argo CD v3.2.6 with server-side apply
k create namespace argocd --dry-run=client -o yaml | k apply -f -
k apply --server-side --force-conflicts -n argocd -f /tmp/exam-assets/scripts/vendor/install.yaml

# 3. Wait for Argo CD core workloads
k -n argocd rollout status deployment/argocd-server --timeout=300s
k -n argocd rollout status deployment/argocd-repo-server --timeout=300s
k -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

# 4. Write the Application manifest (without CRDs)
cat > /tmp/exam/31/application.yaml <<'YAML'
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-app
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/argoproj/argocd-example-apps.git
    targetRevision: HEAD
    path: guestbook
  destination:
    server: https://kubernetes.default.svc
    namespace: exercise-31
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
    syncOptions:
    - CreateNamespace=true
YAML

# 5. Validate with server dry-run and apply
k apply --dry-run=server -f /tmp/exam/31/application.yaml -o json > /dev/null
k apply -f /tmp/exam/31/application.yaml

# 6. Wait for sync, health, and guestbook-ui Deployment/Service in exercise-31
for _ in $(seq 1 60); do
  sync=$(k -n argocd get application my-app -o jsonpath='{.status.sync.status}' 2>/dev/null || true)
  health=$(k -n argocd get application my-app -o jsonpath='{.status.health.status}' 2>/dev/null || true)
  if [ "$sync" = "Synced" ] && [ "$health" = "Healthy" ]; then
    break
  fi
  sleep 5
done
k -n exercise-31 rollout status deployment/guestbook-ui --timeout=180s
```

Optional UI access: `k port-forward -n argocd svc/argocd-server 8080:443` and read the initial `admin` password from `k -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`.

### Verification

```bash
k -n argocd get pods
k get crd applications.argoproj.io appprojects.argoproj.io applicationsets.argoproj.io
k -n argocd get application my-app -o jsonpath='{.status.sync.status}{" "}{.status.health.status}{"\n"}'
k -n exercise-31 get deployment,service,pods
```

Confirm Argo CD core controllers are Ready at `v3.2.6`, `/tmp/exam/31/application.yaml` passes `kubectl apply --dry-run=server`, `argocd/my-app` reports `Synced Healthy`, and `guestbook-ui` Deployment and Service are Ready with endpoints in `exercise-31`.

### Lỗi thường gặp

- **Cài đặt riêng CRD hoặc trộn CRD vào file `application.yaml`:** Nhiều người áp dụng thêm `manifests/crds.yaml` riêng lẻ rồi ghép chung vào manifest `Application`, khiến dễ sai phiên bản CRD hoặc sai cấu trúc của tài nguyên `Application` (vốn khác hoàn toàn với `Deployment`). Bản `install.yaml` chính thức của Argo CD đã bao gồm sẵn toàn bộ CRD — chỉ cần áp dụng đúng file đó và để `/tmp/exam/31/application.yaml` chứa duy nhất `kind: Application`.
- **Dùng `kubectl apply` thường (client-side) thay vì `--server-side --force-conflicts`:** Các CRD của Argo CD `v3.2.6` (đặc biệt `applicationsets.argoproj.io` và `applications.argoproj.io`) vượt quá giới hạn `256 KB` của annotation `kubectl.kubernetes.io/last-applied-configuration`, nên `kubectl apply` thông thường sẽ báo lỗi `Too long: must have at most 262144 bytes`. Hãy luôn dùng `kubectl apply --server-side --force-conflicts -n argocd -f /tmp/exam-assets/scripts/vendor/install.yaml`.
- **Sai `repoURL`, `path` hoặc quên `CreateNamespace=true`:** Sai đường dẫn Git (hoặc không kiểm tra khả năng truy cập bằng `git ls-remote` trước) khiến `Application` kẹt ở trạng thái `OutOfSync`/`ComparisonError`. Tương tự, nếu namespace `exercise-31` chưa tồn tại mà thiếu `syncOptions: ["CreateNamespace=true"]`, quá trình sync sẽ thất bại.
- **Đợi nhầm tên Deployment `guestbook` thay vì `guestbook-ui`:** Trong thư mục `guestbook` của repo `argoproj/argocd-example-apps`, tài nguyên thực tế được đặt tên là `Deployment/guestbook-ui` và `Service/guestbook-ui` (không phải `guestbook`). Hãy kiểm tra `kubectl -n exercise-31 get deploy,svc` để thấy đúng tên tài nguyên được sync.
- **Quên chờ controller hoặc kiểm tra quá sớm khi repo-server chưa sẵn sàng:** Áp dụng `Application` ngay lúc `argocd-repo-server` và `argocd-application-controller` chưa Ready hoặc vừa áp dụng xong chưa chờ đủ thời gian kéo image `gb-frontend` sẽ thấy `Unknown`/`Progressing`. Hãy chờ các rollout hoàn tất và dùng vòng lặp có timeout hợp lý.

---

## 32. Troubleshoot a Service with No Endpoints

### Solution

Start on the jumphost targeting context `cka-c1`. Compare the `payments` Service selector (`app=payment`) against the `payments` Deployment Pod labels (`app=payments`). Patch only the `payments` Service selector to `app=payments`, verify both ready Pod IPs appear in the EndpointSlice, and test DNS and HTTP access from `netcheck`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }

k -n exercise-32 get service payments -o yaml
k -n exercise-32 get pods --show-labels
k -n exercise-32 get endpointslices -l kubernetes.io/service-name=payments -o wide

k -n exercise-32 patch service payments --type=merge -p '{"spec":{"selector":{"app":"payments"}}}'
```

### Verification

```bash
k -n exercise-32 get endpointslices -l kubernetes.io/service-name=payments -o wide
k -n exercise-32 exec netcheck -- nslookup payments.exercise-32.svc.cluster.local
k -n exercise-32 exec netcheck -- wget -qO- -T 3 http://payments.exercise-32.svc.cluster.local
```

Confirm the EndpointSlice lists both ready `payments` Pod IPs, `nslookup` resolves to the Service `ClusterIP`, and `wget` returns the `nginx:1.28` welcome page.

### Lỗi thường gặp

- Sửa nhãn của Deployment thay vì sửa `spec.selector` của Service: đề yêu cầu giữ nguyên Deployment; nếu bạn đổi selector/labels của Deployment sẽ làm mất điểm kiểm tra Deployment không bị chỉnh sửa hoặc tạo rollout không cần thiết. Hãy chỉ patch Service `payments`.
- Nhầm lẫn giữa lỗi sai `selector` (không có endpoint nào trong `EndpointSlice`) và lỗi sai `targetPort` (có endpoint Ready nhưng HTTP vẫn lỗi `connection refused`): hãy luôn kiểm tra `EndpointSlice` trước; nếu rỗng thì kiểm tra `selector`, còn nếu đủ IP Ready mà gọi vẫn lỗi thì đối chiếu `port`, `targetPort` và cổng nginx thực sự lắng nghe (`80`).
- Gõ thiếu `-n exercise-32` hoặc dùng `kubectl get endpoints` cũ trong môi trường đã ưu tiên `EndpointSlice`: hãy kiểm tra `kubectl get endpointslices -n exercise-32 -l kubernetes.io/service-name=payments`.
- Chỉ kiểm tra `nslookup` mà không gửi request HTTP từ `netcheck`: ngay cả khi Service không có backend nào, CoreDNS vẫn phân giải bình thường tên Service ra `ClusterIP`. Phải kiểm chứng bằng `wget`/`curl` thì mới chắc chắn lưu lượng đã đi tới Pod.

---

## 33. Named Container Ports and NodePort

### Solution

Start on the jumphost targeting context `cka-c1`. Inspect the container name in `deployment/catalog` (`nginx`), patch the Pod template using a strategic merge patch to add container port `web` (`80/TCP`), wait for the rollout, create `catalog-svc` as a `NodePort` Service targeting the named port `web` on `nodePort: 30080`, then verify EndpointSlices and HTTP access via both `catalog-svc:80` and `<node-ip>:30080`.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }

k -n exercise-33 get deployment catalog -o jsonpath='{.spec.template.spec.containers[*].name}{"\n"}'
k -n exercise-33 get deployment catalog -o jsonpath='{.spec.template.spec.containers[0].ports}{"\n"}'

CONTAINER_NAME=$(k -n exercise-33 get deployment catalog -o jsonpath='{.spec.template.spec.containers[0].name}')
k -n exercise-33 patch deployment catalog --type=strategic -p "{
  \"spec\":{\"template\":{\"spec\":{\"containers\":[{
    \"name\":\"${CONTAINER_NAME}\",
    \"ports\":[{\"name\":\"web\",\"containerPort\":80,\"protocol\":\"TCP\"}]
  }]}}}
}"
k -n exercise-33 rollout status deployment/catalog --timeout=90s

k apply -f - <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: catalog-svc
  namespace: exercise-33
spec:
  type: NodePort
  selector:
    app: catalog
  ports:
  - name: http
    protocol: TCP
    port: 80
    targetPort: web
    nodePort: 30080
YAML
```

### Verification

```bash
k -n exercise-33 get deployment catalog -o jsonpath='{.spec.template.spec.containers[0].ports}{"\n"}'
k -n exercise-33 get service catalog-svc -o yaml
k -n exercise-33 get endpointslices -l kubernetes.io/service-name=catalog-svc -o wide

NODE_IP=$(k get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
k -n exercise-33 run catalog-check --rm -i --restart=Never --image=busybox:1.36 -- sh -c \
  "wget -qO- -T 3 http://catalog-svc:80 && wget -qO- -T 3 http://${NODE_IP}:30080"
```

Confirm the container port list contains `web` (`80/TCP`), `catalog-svc` references `targetPort: web` with `nodePort: 30080`, two ready endpoints exist, and both HTTP requests return the `nginx:1.28` welcome page.

### Lỗi thường gặp

- Ghi sai tên container khi chạy `kubectl patch --type=strategic`: `kubectl create deployment` đặt tên container theo tên image (`nginx`), không phải tên Deployment (`catalog`). Nếu patch sai `name`, Kubernetes sẽ thêm một container thứ hai thiếu `image` và báo lỗi thay vì cập nhật container sẵn có. Hãy kiểm tra `containers[*].name` trước khi patch.
- Đặt `targetPort: 80` (số) thay vì `targetPort: web` (tên cổng): Service vẫn hoạt động bình thường nhưng không đáp ứng yêu cầu dùng named port của đề. Luôn kiểm tra `spec.ports[0].targetPort` là chuỗi `web`.
- Nhầm lẫn giữa `port`, `targetPort`, và `nodePort`: `port` là cổng ClusterIP nội bộ (`80`), `targetPort` là cổng/tên cổng trên container (`web`), còn `nodePort` là cổng mở trên mỗi node (`30080`, nằm trong dải mặc định `30000-32767`).
- Cổng `nodePort: 30080` bị trùng với Service khác trên cluster: mỗi `nodePort` là duy nhất toàn cluster; nếu gặp lỗi `provided port is already allocated`, hãy kiểm tra `kubectl get svc -A` xem Service nào đang giữ cổng đó.
- Hiểu nhầm rằng khai báo `ports` trong Pod template sẽ tự mở cổng mạng: `containerPort` chỉ là metadata cho phép tham chiếu bằng tên (`web`); tiến trình bên trong container (`nginx`) vẫn phải thực sự lắng nghe trên cổng `80`.

---

## 34. CRD Discovery and kubectl explain

### Solution

Start on the jumphost targeting context `cka-c1`. Inspect CRD `databases.platform.example`, record `<group>/<served-version> <scope> <plural> <shortName>` into `/tmp/exam/34/crd-info.txt`, check `kubectl api-resources --api-group=platform.example`, save the `kubectl explain` output for `Database`, `Database.spec`, and `Database.spec.engine` into `/tmp/exam/34/explain.txt`, create the `main-db` custom resource in `exercise-34`, save its live API JSON representation to `/tmp/exam/34/main-db.json`, and finally delete `main-db` while leaving the CRD intact.

### Commands / YAML

```bash
k() { kubectl --context cka-c1 "$@"; }
mkdir -p /tmp/exam/34

k get crd databases.platform.example
k get crd databases.platform.example \
  -o jsonpath='{.spec.group}{"/"}{.spec.versions[?(@.served==true)].name}{" "}{.spec.scope}{" "}{.spec.names.plural}{" "}{.spec.names.shortNames[0]}{"\n"}' \
  > /tmp/exam/34/crd-info.txt

k api-resources --api-group=platform.example

{
  k explain database --api-version=platform.example/v1
  k explain database.spec --api-version=platform.example/v1
  k explain database.spec.engine --api-version=platform.example/v1
} > /tmp/exam/34/explain.txt

k apply -f - <<'YAML'
apiVersion: platform.example/v1
kind: Database
metadata:
  name: main-db
  namespace: exercise-34
spec:
  engine: postgres
  replicas: 2
  storage: 10Gi
YAML

k -n exercise-34 get database.platform.example main-db -o json > /tmp/exam/34/main-db.json
k -n exercise-34 delete database.platform.example main-db
```

### Verification

```bash
cat /tmp/exam/34/crd-info.txt
head -n 30 /tmp/exam/34/explain.txt
jq '{apiVersion, kind, name: .metadata.name, ns: .metadata.namespace, uid: .metadata.uid, spec}' /tmp/exam/34/main-db.json
k -n exercise-34 get database.platform.example main-db  # expected NotFound
k get crd databases.platform.example
```

Confirm `/tmp/exam/34/crd-info.txt` reads `platform.example/v1 Namespaced databases db`, `/tmp/exam/34/explain.txt` documents `Database`, `spec`, and `engine <string>`, `/tmp/exam/34/main-db.json` contains server-populated metadata (`uid`, `resourceVersion`, `creationTimestamp`) and the expected `spec`, and `main-db` is deleted while the CRD remains `Established`.

### Lỗi thường gặp

- Quên truyền `--api-version=platform.example/v1` khi chạy `kubectl explain`: khi cluster có nhiều CRD hoặc nhiều version cùng kind, `kubectl explain` có thể chọn nhầm version hoặc báo mơ hồ. Hãy luôn ghi rõ `--api-version=platform.example/v1`.
- Lưu file YAML/JSON tự soạn cục bộ vào `/tmp/exam/34/main-db.json` thay vì lấy từ API server bằng `kubectl get ... -o json`: file tự viết thiếu `metadata.uid`, `metadata.resourceVersion`, `metadata.creationTimestamp` nên không chứng minh được tài nguyên đã thực sự được tạo qua CRD API.
- Nhầm tên CRD (`databases.platform.example`) với `plural` (`databases`), `kind` (`Database`), hoặc `shortName` (`db`): khi gọi `kubectl get crd` thì dùng `<plural>.<group>`, còn khi tạo/xóa CR thì dùng `database.platform.example` hoặc `db`.
- Xóa nhầm CRD `databases.platform.example` thay vì chỉ xóa CR `main-db`: xóa CRD sẽ làm mất toàn bộ custom resource và schema trên cluster. Luôn kiểm tra tên tài nguyên trong lệnh `kubectl delete`.
- Đặt sai kiểu dữ liệu trong `spec` (ví dụ `replicas: "2"` dạng chuỗi thay vì số nguyên `2`): OpenAPI v3 schema của CRD kiểm tra chặt kiểu dữ liệu và sẽ từ chối khi apply.

---

## Source and license

Adapted from *CKA Certified Kubernetes Administrator*, exercises 01–34 by TECH WITH MOHAMED.

MIT License

Copyright (c) 2026 TECH WITH MOHAMED

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
