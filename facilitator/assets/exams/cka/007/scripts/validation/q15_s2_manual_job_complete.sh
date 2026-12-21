#!/usr/bin/env bash
set -u
# Q15 s2: Job db-migrate-manual was created from the fixed CronJob (annotation cronjob.kubernetes.io/instantiate=manual,
# template restartPolicy OnFailure), is Complete, and its succeeded Pod restarted the container at least twice in place.
k() { kubectl --context cka-c1 -n batch-lab "$@"; }
s=$(k get job db-migrate-manual -o jsonpath='{.metadata.annotations.cronjob\.kubernetes\.io/instantiate}|{.spec.template.spec.restartPolicy}|{.spec.backoffLimit}' 2>/dev/null) || { echo 'Job db-migrate-manual not found' >&2; exit 1; }
IFS='|' read -r inst rp bl <<<"$s"
[ "$inst" = manual ] || { echo "annotation cronjob.kubernetes.io/instantiate is '$inst' (Job not created from the CronJob)" >&2; exit 1; }
[ "$rp" = OnFailure ] || { echo "Job template restartPolicy is '$rp' (Job created before the CronJob was fixed)" >&2; exit 1; }
[ "$bl" = 4 ] || { echo "Job backoffLimit is '$bl'" >&2; exit 1; }
k wait --for=condition=Complete job/db-migrate-manual --timeout=120s >/dev/null 2>&1 || { echo 'Job db-migrate-manual is not Complete' >&2; exit 1; }
pods=$(k get pods -l batch.kubernetes.io/job-name=db-migrate-manual -o jsonpath='{range .items[*]}{.metadata.name}|{.status.phase}|{.status.containerStatuses[0].restartCount}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$pods" | awk -F'|' '$2 == "Succeeded" && $3 + 0 >= 2 {ok = 1} END {exit !ok}' || { echo "no Succeeded Pod with restartCount >= 2: $pods" >&2; exit 1; }
exit 0
