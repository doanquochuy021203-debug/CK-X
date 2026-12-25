#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 03
ready exercise-03 app
k -n exercise-03 get pod app -o json | jq -e '
  def has_cm_key($k):
    any(.envFrom[]?; .configMapRef.name == "app-config") or
    any(.env[]?; .name == $k and .valueFrom.configMapKeyRef.name == "app-config" and .valueFrom.configMapKeyRef.key == $k);
  def has_sec_key($k):
    any(.envFrom[]?; .secretRef.name == "db-creds") or
    any(.env[]?; .name == $k and .valueFrom.secretKeyRef.name == "db-creds" and .valueFrom.secretKeyRef.key == $k);
  any(.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")) and
    has_cm_key("APP_MODE") and
    has_cm_key("LOG_LEVEL") and
    has_sec_key("DB_USER") and
    has_sec_key("DB_PASS"))'
k -n exercise-03 exec app -- sh -c '
  [ "${APP_MODE:-}" = "production" ] &&
  [ "${LOG_LEVEL:-}" = "debug" ] &&
  [ "${DB_USER:-}" = "admin" ] &&
  [ "${DB_PASS:-}" = "s3cretP@ss" ]'
