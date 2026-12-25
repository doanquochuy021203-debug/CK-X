#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 18
reset_work
ckx-node cka-c5-control-plane <<'NODE' || { echo "error: Q18 setup failed on cka-c5-control-plane" >&2; exit 1; }
set -u
for f in /opt/cri/docker.tgz /opt/cri/cri-dockerd.tgz; do
  [ -s "$f" ] || { echo "error: required offline archive $f missing on cka-c5-control-plane" >&2; exit 1; }
done
mkdir -p /etc/kubernetes/.ckx-orig
if [ ! -f /etc/kubernetes/.ckx-orig/q18-containerd.sha256 ] && [ -f /usr/local/bin/containerd ]; then
  sha256sum /usr/local/bin/containerd > /etc/kubernetes/.ckx-orig/q18-containerd.sha256
fi
systemctl stop cri-docker.service cri-docker.socket docker.service docker-containerd.service >/dev/null 2>&1 || true
systemctl disable cri-docker.service cri-docker.socket docker.service docker-containerd.service >/dev/null 2>&1 || true
rm -f /etc/systemd/system/cri-docker.service /etc/systemd/system/cri-docker.socket \
      /etc/systemd/system/docker.service /etc/systemd/system/docker-containerd.service \
      /usr/local/bin/cri-dockerd /usr/local/bin/docker /usr/local/bin/dockerd \
      /run/cri-dockerd.sock /var/run/docker.sock \
      /etc/modules-load.d/99-kubernetes-cri.conf /etc/sysctl.d/99-kubernetes-cri.conf
rm -rf /etc/systemd/system/cri-docker.service.d /opt/docker-28.5.2 /etc/docker-q18 /var/lib/docker-q18 /run/docker-q18
systemctl daemon-reload >/dev/null 2>&1 || true
exit 0
NODE
