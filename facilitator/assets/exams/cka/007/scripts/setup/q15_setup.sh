#!/usr/bin/env bash
set -u
# Q15: CronJob batch-lab/db-migrate whose container fails on attempts 1 and 2 inside the same Pod (counter on an
# emptyDir) and succeeds on attempt 3. With restartPolicy Never and backoffLimit 0 every run fails.
# A first run (Job db-migrate-run1, created from the CronJob) shows the failure. Schedule 03:00 daily, so it
# normally does not fire during the exam.
ctx=cka-c1
ns=batch-lab
kc() { kubectl --context "$ctx" "$@"; }
k() { kubectl --context "$ctx" -n "$ns" "$@"; }

kc create namespace "$ns" --dry-run=client -o yaml | kc apply -f - || exit 1

# Reset: CronJob, every Job and Pod of the namespace.
k delete cronjob db-migrate --ignore-not-found=true --cascade=foreground --timeout=90s || exit 1
k delete job --all --ignore-not-found=true --cascade=foreground --timeout=90s || exit 1
k delete pod --all --ignore-not-found=true --grace-period=1 --timeout=90s || exit 1
end=$((SECONDS + 90))
while [ -n "$(k get cronjob,job,pod -o name 2>/dev/null)" ]; do
  [ "$SECONDS" -lt "$end" ] || { echo 'old CronJob/Jobs/Pods still present in batch-lab' >&2; exit 1; }
  sleep 3
done

k apply -f - <<'EOF' || exit 1
apiVersion: batch/v1
kind: CronJob
metadata:
  name: db-migrate
  namespace: batch-lab
spec:
  schedule: "0 3 * * *"
  concurrencyPolicy: Allow
  successfulJobsHistoryLimit: 3
  failedJobsHistoryLimit: 3
  jobTemplate:
    spec:
      backoffLimit: 0
      template:
        metadata:
          labels:
            app: db-migrate
        spec:
          restartPolicy: Never
          containers:
            - name: migrate
              image: busybox:1.36
              command:
                - sh
                - -c
                - 'n=$(cat /work/count 2>/dev/null || echo 0); n=$((n+1)); echo "$n" > /work/count; echo "migration attempt $n"; [ "$n" -ge 3 ]'
              volumeMounts:
                - name: work
                  mountPath: /work
          volumes:
            - name: work
              emptyDir: {}
EOF

# Show the failure once (non-fatal wait).
k create job db-migrate-run1 --from=cronjob/db-migrate || exit 1
end=$((SECONDS + 90))
until k get job db-migrate-run1 -o jsonpath='{range .status.conditions[*]}{.type}={.status}{"\n"}{end}' 2>/dev/null | grep -qx 'Failed=True'; do
  [ "$SECONDS" -lt "$end" ] || { echo 'warning: db-migrate-run1 has not failed yet' >&2; break; }
  sleep 3
done
k get cronjob,job,pod
exit 0
