#!/bin/bash
exec >> /proc/1/fd/1 2>&1


# Log function with timestamp
log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1"
}

# Set defaults
NUMBER_OF_NODES=${1:-1}
EXAM_ID=${2:-""}
ENGINE=${3:-k3d}
CLUSTERS_B64=${4:-}

echo "Exam ID: $EXAM_ID"
echo "Number of nodes: $NUMBER_OF_NODES"

#check docker is running
if ! docker info > /dev/null 2>&1; then
  log "Docker is not running"
  log "Attempting to start docker"
  dockerd &
  sleep 5
  #check docker is running 3 times with 5 second interval
  for i in {1..3}; do
    if docker info > /dev/null 2>&1; then
      log "Docker started successfully"
      break
    fi
    log "Docker failed to start, retrying..."
    sleep 5
  done
fi

log "Starting exam environment preparation with $NUMBER_OF_NODES node(s)"

# Validate input
if ! [[ "$NUMBER_OF_NODES" =~ ^[0-9]+$ ]]; then
  log "ERROR: Number of nodes must be a positive integer"
  exit 1
fi

# Wait for k8s-api-server SSH to be reachable (handles container startup race)
ssh_ready=0
for attempt in {1..30}; do
  if ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=3 candidate@k8s-api-server "true" >/dev/null 2>&1; then
    ssh_ready=1
    break
  fi
  log "Waiting for k8s-api-server SSH... (attempt $attempt/30)"
  sleep 2
done
[[ "$ssh_ready" == 1 ]] || { log "ERROR: k8s-api-server SSH not reachable"; exit 1; }

# Setup kind/k3d cluster
if [[ "$ENGINE" == kind ]]; then
  [[ -n "$CLUSTERS_B64" ]] || { log "ERROR: kind clusters spec is required"; exit 2; }
  ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null candidate@k8s-api-server "env-setup-kind $CLUSTERS_B64" || { log "ERROR: kind setup failed"; exit 1; }
  mapfile -t cluster_names < <(printf '%s' "$CLUSTERS_B64" | base64 -d | jq -r '.[].name')
  for cluster in "${cluster_names[@]}"; do
    ready=0
    for attempt in {1..60}; do
      if kubectl --kubeconfig /home/candidate/.kube/kubeconfig --context "$cluster" get nodes >/dev/null 2>&1; then ready=1; break; fi
      sleep 2
    done
    [[ "$ready" == 1 ]] || { log "ERROR: timed out waiting for $cluster"; exit 1; }
  done
elif [[ "$ENGINE" == k3d ]]; then
  # Legacy k3d command with explicit failure check.
  ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null candidate@k8s-api-server "env-setup $NUMBER_OF_NODES $CLUSTER_NAME" || { log "ERROR: k3d setup failed"; exit 1; }
else
  log "ERROR: unsupported engine $ENGINE"; exit 2
fi

#Pull assets from URL
curl -fsS "facilitator:3000/api/v1/exams/$EXAM_ID/assets" -o /tmp/assets.tar.gz || { log "ERROR: failed to download exam assets"; exit 1; }

rm -rf /tmp/exam-assets
mkdir -p /tmp/exam-assets
#Unzip assets
tar -xzvf /tmp/assets.tar.gz -C /tmp/exam-assets || { log "ERROR: failed to extract exam assets"; exit 1; }

#Remove assets.tar.gz
rm -f /tmp/assets.tar.gz

#make every file in /tmp/exam-assets executable
find /tmp/exam-assets -type f -exec chmod +x {} \;

echo "Exam assets downloaded and prepared successfully" 

export KUBECONFIG=/home/candidate/.kube/kubeconfig

sleep 5

#wait till api-server is ready (bounded to 5 minutes)
api_ready=0
for attempt in {1..60}; do
  if kubectl get nodes > /dev/null 2>&1; then
    api_ready=1
    break
  fi
  log "API server is not ready, retrying... (attempt $attempt/60)"
  sleep 5
done
[[ "$api_ready" == 1 ]] || { log "ERROR: timed out waiting for Kubernetes API server"; exit 1; }

echo "API server is ready"

#Run setup scripts
if [[ -x /tmp/exam-assets/scripts/setup.sh ]]; then
  /tmp/exam-assets/scripts/setup.sh || { log "ERROR: lab setup failed"; exit 1; }
else
  for script in /tmp/exam-assets/scripts/setup/q*_setup.sh; do
    [ -f "$script" ] && "$script"
  done
fi

log "Exam environment preparation completed successfully"
exit 0 
