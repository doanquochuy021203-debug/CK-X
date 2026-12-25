#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n dev exec web-check -- wget -qO- -T 5 http://web.dev.svc.cluster.local/ | grep -F 'Welcome to nginx!'
