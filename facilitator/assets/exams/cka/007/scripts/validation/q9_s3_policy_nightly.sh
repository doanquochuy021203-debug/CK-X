#!/usr/bin/env bash
# shellcheck disable=SC2015 # "A && B || { fail; }" is the intended guard pattern
set -u
# BackupPolicy nightly in apps runs every day at 02:00 (cron "0 2 * * *", leading zeros accepted) and keeps backups for 7 days.
ctx=cka-c1
sched=$(kubectl --context "$ctx" -n apps get backuppolicies.backup.ckx.io nightly -o jsonpath='{.spec.schedule}' 2>/dev/null) || { echo 'BackupPolicy apps/nightly missing' >&2; exit 1; }
days=$(kubectl --context "$ctx" -n apps get backuppolicies.backup.ckx.io nightly -o jsonpath='{.spec.retention.days}' 2>/dev/null) || days=
[ "$days" = 7 ] || { echo "retention.days is '$days'" >&2; exit 1; }
read -r m hr dom mon dow extra <<< "$sched"
case "$m" in 0|00) ;; *) echo "schedule '$sched' is not daily at 02:00" >&2; exit 1 ;; esac
case "$hr" in 2|02) ;; *) echo "schedule '$sched' is not daily at 02:00" >&2; exit 1 ;; esac
[ "$dom" = '*' ] && [ "$mon" = '*' ] && [ "$dow" = '*' ] && [ -z "$extra" ] || { echo "schedule '$sched' is not daily at 02:00" >&2; exit 1; }
exit 0
