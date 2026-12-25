#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
source /tmp/exam-assets/scripts/network.sh
policy database 5432
allow backend database 5432
deny shop probe database 5432
deny shop frontend database 5432
deny default outside-shop database 5432
deny default outside-backend database 5432
deny shop backend database 9090
