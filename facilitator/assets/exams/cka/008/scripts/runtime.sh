#!/bin/bash
# Run inside the two disposable KIND nodes via ckx-node, before exercise setup.
set -euo pipefail
mkdir -p /opt/cri
cd /opt/cri
case $(uname -m) in
  x86_64)
    arch=amd64
    engine=ea90cfd12e1eeb12aa1c971741adb8bd4ed88e2a574eaac13f5029a1dbc6300d
    archive=eb8a965169e82da1e57339a2f0a9296fcaff3202455fd7254080cdb53f4d0522
    package=6e291dbdda27f28ae11f71b671587db0f860954be82e480e387452c91c6a2e17 ;;
  aarch64)
    arch=arm64
    engine=9e4f82996ab790724094475ebed33a736434bfe5d45231b676fef22ffb80044d
    archive=3c96b0ab6eaa12135caaa0e1fcf1570b8d058635c25da52d7070b23a87711ac2
    package=440a56c2933f01db48f49f06f57075c49fe7a55d4148c50ae4fff666fc78dbb6 ;;
  *) exit 1 ;;
esac
fetch() {
  if ! echo "$2  $1" | sha256sum -c --status; then
    curl --retry 3 --connect-timeout 15 --max-time 180 -fsSL "$3" -o "$1"
    echo "$2  $1" | sha256sum -c
  fi
}
fetch docker.tgz "$engine" "https://download.docker.com/linux/static/stable/$(uname -m)/docker-28.5.2.tgz"
release=https://github.com/Mirantis/cri-dockerd/releases/download/v0.4.11
if [[ $(hostname) == cka-c5-control-plane ]]; then
  fetch cri-dockerd.tgz "$archive" "$release/cri-dockerd-0.4.11.$arch.tgz"
  exit 0
fi
[[ $(hostname) == cka-c5-worker2 ]]
fetch cri-dockerd.deb "$package" "$release/cri-dockerd_0.4.11.3-0.debian-bookworm_$arch.deb"
groupadd -f docker
if ! systemctl is-active --quiet docker; then
  tar -xzf docker.tgz
  ln -sf /opt/cri/docker/docker /usr/local/bin/docker
  cat > /etc/systemd/system/docker.service <<'UNIT'
[Unit]
Description=Docker Engine for the runtime migration exercise
After=containerd.service
[Service]
Type=notify
Environment=PATH=/opt/cri/docker:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ExecStart=/opt/cri/docker/dockerd --exec-opt native.cgroupdriver=systemd --bridge=none --iptables=false --ip6tables=false --ip-forward=false --ip-masq=false --storage-driver=vfs
Delegate=yes
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload
  systemctl enable --now docker.service
fi
docker info --format '{{.ServerVersion}}'
