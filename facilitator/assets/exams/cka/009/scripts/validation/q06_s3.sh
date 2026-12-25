#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
source /tmp/exam-assets/scripts/network.sh
policy backend 8080
allow frontend backend 8080
deny shop probe backend 8080
deny shop database backend 8080
deny default outside-shop backend 8080
deny shop frontend backend 9090
