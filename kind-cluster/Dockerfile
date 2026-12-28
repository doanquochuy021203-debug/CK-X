FROM docker:dind

# Accept build-time architecture argument
ARG TARGETARCH

#install curl
RUN apk add --no-cache curl jq bash coreutils
# use our own to start kind cluster
ARG KIND_VERSION=v0.33.0
ARG KUBECTL_VERSION=v1.37.0
ARG ETCD_VERSION=v3.7.3
ARG UPGRADE_K8S_VERSION=v1.37.0

RUN mkdir -p /opt/ckx/bin \
    && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL -o /usr/local/bin/kind "https://kind.sigs.k8s.io/dl/$KIND_VERSION/kind-linux-$TARGETARCH" \
    && chmod +x /usr/local/bin/kind \
    && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL -o /usr/local/bin/kubectl "https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$TARGETARCH/kubectl" \
    && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL -o /tmp/kubectl.sha256 "https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$TARGETARCH/kubectl.sha256" \
    && echo "$(cat /tmp/kubectl.sha256)  /usr/local/bin/kubectl" | sha256sum -c - \
    && rm -f /tmp/kubectl.sha256 \
    && chmod +x /usr/local/bin/kubectl \
    && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "https://github.com/etcd-io/etcd/releases/download/$ETCD_VERSION/etcd-$ETCD_VERSION-linux-$TARGETARCH.tar.gz" -o /tmp/etcd.tar.gz \
    && tar -xzf /tmp/etcd.tar.gz -C /tmp \
    && install -m 0755 "/tmp/etcd-$ETCD_VERSION-linux-$TARGETARCH/etcdctl" /opt/ckx/bin/etcdctl \
    && install -m 0755 "/tmp/etcd-$ETCD_VERSION-linux-$TARGETARCH/etcdutl" /opt/ckx/bin/etcdutl \
    && rm -rf /tmp/etcd.tar.gz "/tmp/etcd-$ETCD_VERSION-linux-$TARGETARCH"

# kubeadm/kubelet/kubectl for in-exam cluster upgrades; env-setup-kind copies them into
# /opt/k8s-<version>/ of every node of a cluster with upgradeTarget.
RUN set -e; mkdir -p "/opt/ckx/k8s/$UPGRADE_K8S_VERSION" && cd "/opt/ckx/k8s/$UPGRADE_K8S_VERSION" \
    && bins="kubeadm kubelet"; if [ "$UPGRADE_K8S_VERSION" = "$KUBECTL_VERSION" ]; then cp /usr/local/bin/kubectl kubectl; else bins="$bins kubectl"; fi \
    && for bin in $bins; do \
         curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL -o "$bin" "https://dl.k8s.io/release/$UPGRADE_K8S_VERSION/bin/linux/$TARGETARCH/$bin" \
         && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL -o "$bin.sha256" "https://dl.k8s.io/release/$UPGRADE_K8S_VERSION/bin/linux/$TARGETARCH/$bin.sha256" \
         && echo "$(cat "$bin.sha256")  $bin" | sha256sum -c - \
         && rm -f "$bin.sha256" || exit 1; \
       done \
    && chmod 0755 kubeadm kubelet kubectl

COPY addons/ /opt/ckx/addons/
COPY templates/ /opt/ckx/templates/
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

# persist existing entrypoint
RUN cp /usr/local/bin/dockerd-entrypoint.sh /usr/local/bin/startup.sh

#copy scripts
COPY scripts/ /usr/local/bin/

#make scripts executable
RUN chmod +x /usr/local/bin/env-setup
RUN chmod +x /usr/local/bin/env-cleanup
RUN chmod +x /usr/local/bin/k3d-install.sh
RUN chmod +x /usr/local/bin/env-setup-kind /opt/ckx/addons/*.sh /opt/ckx/addons/registry-mirror/*.sh

# Prevent DinD's nested Docker networks (e.g. kind, k3d) from colliding with outer bridge subnets (172.17-172.23).
RUN mkdir -p /etc/docker && printf '%s\n' \
    '{"default-address-pools":[{"base":"172.24.0.0/13","size":16}]}' \
    > /etc/docker/daemon.json

# Pre-install k3d at build time so k3d exams never depend on runtime GitHub downloads.
ARG K3D_VERSION=v5.8.3
RUN TAG="$K3D_VERSION" bash /usr/local/bin/k3d-install.sh && k3d --version

ENV KIND_DEFAULT_VERSION=kindest/node:v1.37.0@sha256:a1ed56cfb0e7b93589bdf97c8cd566405a265939e3620fc4f5de89adff580ae5

RUN apk add --no-cache openssh-server
RUN apk add bash 
RUN apk add openssh-server-pam

RUN ssh-keygen -A

# allow root ssh login without password 
RUN sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config
RUN sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config
RUN sed -i 's/#PermitEmptyPasswords no/PermitEmptyPasswords yes/' /etc/ssh/sshd_config
RUN sed -i 's/#PubkeyAuthentication yes/PubkeyAuthentication no/' /etc/ssh/sshd_config
RUN sed -i 's/^#UsePAM yes/UsePAM no/' /etc/ssh/sshd_config

# create a non-login user for ssh access
RUN adduser -D -s /bin/bash candidate
RUN passwd -d candidate

# #set not password for candidate user
RUN echo "candidate::0:0:candidate:/home/candidate:/bin/bash" > /etc/passwd
RUN echo "candidate:x:1000:1000:candidate:/home/candidate:/bin/bash" >> /etc/passwd

# create a home directory for the candidate user
RUN mkdir -p /home/candidate /opt/ckx/bin
RUN chown -R candidate: /home/candidate

EXPOSE 6443-6446 22
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]