#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n data get pvc db-storage -o json | check '.spec.storageClassName=="fast-rwx" and .spec.resources.requests.storage=="5Gi" and .spec.accessModes==["ReadWriteMany"] and .status.phase=="Bound" and .spec.volumeName=="db-share"'
