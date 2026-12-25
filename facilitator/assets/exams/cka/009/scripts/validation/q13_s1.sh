#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
ckx-node cka-c2-worker systemctl is-active --quiet kubelet
