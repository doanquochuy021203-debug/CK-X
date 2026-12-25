#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
source /tmp/exam-assets/scripts/network.sh
policy frontend 80
allow probe frontend 80
allow backend frontend 80
allow database frontend 80
deny default outside-shop frontend 80
deny default outside-backend frontend 80
deny shop probe frontend 9090
