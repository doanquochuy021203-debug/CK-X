#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 21
reset_work
reset_ns exercise-21
k create namespace exercise-21
cp /tmp/exam-assets/scripts/q21/backup-script.sh "$work/backup-script.sh"
chmod +x "$work/backup-script.sh"
k -n exercise-21 create configmap backup-script --from-file=backup-script.sh="$work/backup-script.sh"
