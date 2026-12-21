#!/usr/bin/env bash
set -u
ckx-node cka-c2-control-plane etcdutl snapshot status /opt/backup/etcd-snapshot.db >/dev/null 2>&1
