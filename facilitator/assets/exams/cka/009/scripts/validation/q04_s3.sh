#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
[[ $(cat /tmp/exam/maintenance.txt) == $'shutdown=no\ndata=backup-or-migrate\ndowntime=owner-approval' ]]
