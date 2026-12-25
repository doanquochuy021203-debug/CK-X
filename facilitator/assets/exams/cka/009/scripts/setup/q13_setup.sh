#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
ckx-node cka-c2-worker systemctl stop kubelet
not_ready() {
  k get node cka-c2-worker -o json | check 'any(.status.conditions[]; .type=="Ready" and (.status=="Unknown" or .status=="False"))'
}
retry 60 not_ready
