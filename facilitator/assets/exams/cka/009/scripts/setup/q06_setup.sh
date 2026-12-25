#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
fresh shop
k -n default delete pod outside-shop outside-backend --ignore-not-found --timeout=75s
k -n default run outside-shop --labels=app=frontend --image=busybox:1.36 --command -- sleep 86400
k -n default run outside-backend --labels=app=backend --image=busybox:1.36 --command -- sleep 86400
for target in frontend:80 backend:8080 database:5432 probe:80; do
  name=${target%:*}
  port=${target#*:}
  k -n shop run "$name" --image=busybox:1.36 --labels="app=$name" --command -- sh -c \
    "mkdir -p /www && echo $name >/www/index.html && httpd -p 9090 -h /www && exec httpd -f -p $port -h /www"
done
k -n shop wait --for=condition=Ready pods --all --timeout=150s
ready default outside-shop 120s
ready default outside-backend 120s
for target in frontend:80 backend:8080 database:5432; do
  ip=$(k -n shop get pod "${target%:*}" -o jsonpath='{.status.podIP}')
  retry 5 k -n default exec outside-shop -- wget -qO- -T 3 "http://$ip:${target#*:}/"
  retry 5 k -n default exec outside-backend -- wget -qO- -T 3 "http://$ip:${target#*:}/"
done
