# CK-X Simulator: Development Setup Guide

This document provides step-by-step instructions for setting up and running the CK-X Simulator locally for development purposes.

## Prerequisites

### System Requirements
- **Operating System**: Linux, macOS, or Windows 10/11 with WSL2
- **CPU**: 4+ cores recommended (minimum 2 cores)
- **RAM** (memory given to Docker):
  - k3d labs: 8GB minimum, 16GB recommended
  - KIND multi-cluster labs (`cka-005` through `cka-008`) need at least 16 GB. We recommend 24 GB. See [Memory requirements for KIND labs](#memory-requirements-for-kind-labs).
- **Storage**: 20GB free space

### Required Software
- **Docker**: v20.10.0 or newer
- **Docker Compose**: v2.0.0 or newer

## Installation Steps

### 1. Clone the Repository

```bash
git clone https://github.com/your-org/ck-x-simulator.git
cd ck-x-simulator
```

### 2. Configure the Environment

Review the `docker-compose.yaml` file to understand the service configuration. Key services include:

- **remote-desktop**: VNC server (Ubuntu 24.04 + XFCE, served over noVNC)
- **webapp**: Web Application frontend
- **nginx**: Reverse proxy (only service exposed to users)
- **jumphost**: SSH access host
- **remote-terminal**: Remote terminal service
- **k8s-api-server**: Docker-in-Docker host that creates the exam clusters: k3d (k3s) by default, or KIND (kubeadm) clusters for labs with `"engine": "kind"`
- **redis**: Redis database for Facilitator
- **facilitator**: Backend service

### 3. Start the Services

```bash
# Build and start all services
docker compose up --build
```

This command will build and start all the services defined in `docker-compose.yaml`.

## Accessing the Application

### 1. Web Interface

Once all services are running, access the web interface via Nginx:

```
http://localhost:30080
```

### 2. VNC Remote Desktop

The VNC server is not directly exposed outside the container network. To access it:

1. The web interface proxies VNC connections through Nginx
2. Default VNC password: `bakku-the-wizard` (configured in compose.yaml)
3. VNC resolution: 1280x800

### 3. SSH Access

SSH access is provided through the jumphost service:

- **Hostname**: ckad9999
- **Username**: candidate
- **Password**: password (configured in compose.yaml)

The SSH service is not directly exposed outside the container network and is accessed through the webapp.

## Service Details

### 1. Remote Desktop (VNC)

```yaml
# From compose.yaml
remote-desktop:
  image: nishanb/ck-x-simulator-remote-desktop:latest
  hostname: terminal
  expose:
    - "5901"  # VNC port (internal only)
    - "6901"  # Web VNC port (internal only)
  environment:
    - VNC_PW=bakku-the-wizard
    - VNC_PASSWORD=bakku-the-wizard
    - VNC_VIEW_ONLY=false
    - VNC_RESOLUTION=1280x800
```

The remote desktop provides a graphical interface for the exam environment.

### 2. Web Application

```yaml
# From compose.yaml
webapp:
  image: nishanb/ck-x-simulator-webapp:latest
  expose:
    - "3000"  # Only exposed to internal network
  environment:
    - VNC_SERVICE_HOST=remote-desktop
    - VNC_SERVICE_PORT=6901
    - VNC_PASSWORD=bakku-the-wizard
    - SSH_HOST=remote-terminal
    - SSH_PORT=22
    - SSH_USER=candidate
    - SSH_PASSWORD=password
```

The web application serves as the frontend interface for the simulator.

### 3. Nginx (Reverse Proxy)

```yaml
# From compose.yaml
nginx:
  image: nishanb/ck-x-simulator-nginx:latest
  ports:
    - "30080:80"  # Expose Nginx on port 30080
```

Nginx is the only service directly exposed to users and handles routing to internal services.

### 4. Kubernetes Cluster

```yaml
# From docker-compose.yaml
k8s-api-server:
  image: nishanb/ck-x-simulator-cluster:latest
  container_name: kind-cluster
  hostname: k8s-api-server
  privileged: true  # Required for the nested Docker daemon
  expose:
    - "6443-6446"
    - "22"
  volumes:
    - kube-config:/home/candidate/.kube  # Shared volume for Kubernetes config
    - kind-docker-data:/var/lib/docker   # Nested Docker images and registry cache
  deploy:
    resources:
      limits:
        cpus: "4"
        memory: 12G
```

The container runs its own Docker daemon. Each lab chooses the engine in its `config.json`:

- **k3d** (default): `env-setup` creates one k3s cluster named `cluster`; its API is served on port 6443.
- **KIND** (`"engine": "kind"`): `env-setup-kind` creates every cluster listed in `clusters` in parallel. Nodes default to `kindest/node:v1.37.0`; `v1.36.4` is supported for upgrade labs. `controlPlanes: 3` makes an HA control plane, and `upgradeTarget: "v1.37.0"` preloads the offline upgrade binaries in `/opt/k8s-v1.37.0/`. It installs Calico and requested addons, then writes `/home/candidate/.kube/<cluster>.kubeconfig` plus a merged `/home/candidate/.kube/kubeconfig`. Cluster `i` serves its API on port `6443+i`.

At exam end `env-cleanup` deletes the k3d cluster and every KIND cluster and removes the kubeconfig files.

### 5. Facilitator Service

```yaml
# From compose.yaml
facilitator:
  image: nishanb/ck-x-simulator-facilitator:latest
  hostname: facilitator
  expose:
    - "3000"
  ports:
    - "3001:3000"
  environment:
    - PORT=3000
    - NODE_ENV=prod
    - SSH_HOST=jumphost
    - SSH_PORT=22
    - SSH_USERNAME=candidate
    - LOG_LEVEL=info
    - REDIS_HOST=redis
    - REDIS_PORT=6379
```

The facilitator service handles backend operations and communicates with the Kubernetes cluster.

## Memory Requirements for KIND Labs

The five clusters in `cka-008` run 11 nodes. On a fresh volume, the highest working set sampled every 10 seconds was **11.21 GiB** during grading. The container reached its 12 GiB limit including cache, with no out-of-memory kills. Allow extra room for the desktop and the other services.

Measured peak memory of the `kind-cluster` container: 5.72 GiB for `cka-005` (3 clusters, 6 nodes, empty image cache), 5.62 GiB for `cka-005` with a warm cache, and 5.15 GiB for `kind-smoke` (2 clusters, 5 nodes). `cka-006` (7 nodes) peaked at 7.92 GiB during warm-up and 8.54 GiB solved. `cka-007` (9 nodes plus 1 load balancer) peaked at 9.12–9.22 GiB during the upgrade and 9.50 GiB over the full solved Run 1. The clean Run 2b passed, but its memory sampler output was unusable. The k3d lab `cka-002` peaked at 1.71 GiB. The `kind-cluster` container limit is 12 GB; the other services have about 4 GB of memory limits in total (the jumphost has none).

- Give Docker at least **16 GB** for KIND labs; **24 GB** is recommended. On Docker Desktop with WSL2 this is the WSL2 VM memory (`memory=` in `%UserProfile%\.wslconfig`).
- **Windows: keep enough pagefile.** The WSL2 VM takes its memory from the Windows commit limit (physical RAM + pagefile), not from free RAM only. When the commit limit is exhausted, the VM can fail with `VirtualAlloc commit failed`, which stops every container, including the running exam.
  - Before creating a KIND lab, check free commit and keep at least 12 GB free:

    ```powershell
    $o = Get-CimInstance Win32_OperatingSystem
    "{0:N1} GB free commit" -f ($o.FreeVirtualMemory / 1MB)
    ```

  - If it is too low or the error appears: close memory-heavy applications, enlarge the pagefile (System Properties > Advanced > Performance > Virtual memory, system-managed or a fixed size large enough for the VM), then restart the VM with `wsl --shutdown` and start Docker Desktop again.

## Image Cache and Warm-up

KIND nodes pull images through registry pull-through mirrors that run inside `k8s-api-server`:

- Three `registry:3.1.3` containers (`ckx-mirror-docker`, `ckx-mirror-k8s`, `ckx-mirror-quay`) proxy docker.io, registry.k8s.io and quay.io and share the cache volume `ckx-registry-cache`. Every KIND node gets `hosts.toml` files that point containerd at them.
- At startup the entrypoint pulls both pinned node images (`kindest/node:v1.37.0` and `kindest/node:v1.36.4`) and the HA load balancer (`envoyproxy/envoy:v1.36.2`) in the background. It also starts the mirrors and prefetches supported images from `kind-cluster/addons/images.txt`. Check `/var/log/ckx-prefetch.log` in `kind-cluster` for skipped registries and failed pulls.
- `cka-008` needs Internet access even with a warm image cache. Setup fetches pinned Calico and Argo CD manifests and container runtime packages. Exercises 13 and 31 also use external Helm and Git repositories.
- The nested Docker data, including `kindest/node`, the mirrors and their cache, lives in the `kind-docker-data` volume (`/var/lib/docker`), so it survives container restarts and exam cleanup. `docker compose down -v` deletes it, and the next KIND exam starts cold again.

The first KIND exam on a new volume downloads images through the mirrors. Later exams can reuse cached images. The table measures warm-up from exam creation to `READY` through the facilitator API.

| Lab | Engine | Warm-up |
| --- | --- | --- |
| `cka-005` (3 clusters, 6 nodes) | KIND | 356 s with an empty cache; 258 s and 274 s with a warm cache |
| `cka-006` (3 clusters, 7 nodes) | KIND | 457 s measured; configured warm-up 550 s |
| `cka-007` (3 clusters, 9 nodes + 1 LB) | KIND | 550 s Run 1, 582 s Run 2, 396 s clean Run 2b; configured warm-up 700 s |
| `cka-008` (5 clusters, 11 nodes) | KIND | 370 s on fresh volumes with background downloads already running. Configured estimate 720 s. |
| `kind-smoke` (2 clusters, 5 nodes) | KIND | 245 s, 228 s, 229 s |
| `cka-002` | k3d | 42 s, 62 s, 46 s |
| `cka-003` | k3d | 61 s, 76 s |
| `cka-004` | k3d | 76 s, 46 s |
| `ckad-001` | k3d | 31 s, 46 s |

`warmUpTimeInSeconds` in `labs.json` is set above these values (`cka-005`: 430 s, the cold warm-up plus 20%; `kind-smoke`: 420 s; `cka-006`: 550 s; `cka-007`: 700 s, based on the 582 s measured run plus 20%).

## Development Workflow

### 1. Modifying Services

To modify a service, edit its corresponding directory and then rebuild:

```bash
# Edit files in the respective service directory
# Then rebuild and restart the service
docker compose up --build <service-name>
```

### 2. Inspecting Logs

```bash
# View logs for all services
docker compose logs

# View logs for a specific service
docker compose logs <service-name>

# Follow logs
docker compose logs -f <service-name>
```

### 3. Accessing Containers

```bash
# Get shell access to a container
docker compose exec <service-name> bash

# Examples:
docker compose exec webapp bash
docker compose exec facilitator bash
docker compose exec k8s-api-server bash
```

## Troubleshooting

### 1. Container Startup Issues

If containers fail to start, check the logs:

```bash
docker compose logs <service-name>
```

### 2. VNC Connection Issues

```bash
# Check if VNC server is running
docker compose exec remote-desktop ps aux | grep vnc

# Restart VNC service
docker compose restart remote-desktop
```

### 3. Kubernetes Cluster Issues

```bash
# List exam clusters
docker exec kind-cluster k3d cluster list
docker exec kind-cluster kind get clusters

# Setup progress: env-setup-kind logs "PHASE <step> <cluster> <seconds>" lines to the container log
docker logs kind-cluster

# Image prefetch through the registry mirrors
docker exec kind-cluster cat /var/log/ckx-prefetch.log

# Restart the cluster host
docker compose restart k8s-api-server
```

### 4. Resource Constraints

If your system cannot handle the resource requirements, adjust the limits in `docker-compose.yaml`. KIND labs use the `k8s-api-server` limit of 12G; see [Memory requirements for KIND labs](#memory-requirements-for-kind-labs).



```yaml
deploy:
  resources:
    limits:
      cpus: '1'  # Reduce CPU allocation
      memory: 1G  # Reduce memory allocation
```

## Network Architecture

All services are connected through the `ckx-network` bridge network:

```yaml
networks:
  ckx-network:
    name: ckx-network
    driver: bridge
```

Services can communicate with each other using their service names as hostnames.

## Volume Management

The system uses persistent volumes for:

```yaml
volumes:
  kube-config:  # Shared volume for Kubernetes configuration
  kind-docker-data:  # Nested Docker data of k8s-api-server: kindest/node image, registry mirrors and their cache
```

## Reference Links

- [Docker Compose Documentation](https://docs.docker.com/compose/)
- [Kubernetes Documentation](https://kubernetes.io/docs/)
- [k3d Documentation](https://k3d.io/)
- [KIND Documentation](https://kind.sigs.k8s.io/)
- [VNC Documentation](https://www.realvnc.com/en/connect/docs/)
