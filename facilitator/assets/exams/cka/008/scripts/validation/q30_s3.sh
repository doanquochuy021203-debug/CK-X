#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 30

k -n exercise-30 rollout status deployment/tls-app --timeout=60s >/dev/null
k -n exercise-30 get service tls-app >/dev/null

pf_log=$(mktemp)
pf_pid=""
cleanup() {
  if [[ -n "$pf_pid" ]]; then
    kill "$pf_pid" >/dev/null 2>&1 || true
    wait "$pf_pid" >/dev/null 2>&1 || true
  fi
  rm -f "$pf_log"
}
trap cleanup EXIT

# Run kubectl directly so the EXIT trap owns the port-forward PID.
kubectl --context "$context" -n exercise-30 port-forward svc/tls-app :443 >"$pf_log" 2>&1 &
pf_pid=$!

port=""
for _ in $(seq 1 20); do
  port=$(sed -n 's/.*127\.0\.0\.1:\([0-9]*\) ->.*/\1/p' "$pf_log" | head -n1 || true)
  if [[ -n "$port" ]]; then
    break
  fi
  sleep 0.5
done
[[ -n "$port" ]]

# Both TLS 1.2 and TLS 1.3 must negotiate cleanly and serve tls-ok.
out12=$(echo | timeout 10 openssl s_client -connect "127.0.0.1:${port}" -servername tls-app.exercise-30.svc.cluster.local -tls1_2 2>&1 || true)
grep -Eq 'Protocol[[:space:]]*:[[:space:]]*TLSv1\.2' <<<"$out12"
curl -sk --tlsv1.2 --tls-max 1.2 --max-time 5 "https://127.0.0.1:${port}/" | grep -qx "tls-ok"

out13=$(echo | timeout 10 openssl s_client -connect "127.0.0.1:${port}" -servername tls-app.exercise-30.svc.cluster.local -tls1_3 2>&1 || true)
grep -Eq 'Protocol[[:space:]]*:[[:space:]]*TLSv1\.3|New,[[:space:]]*TLSv1\.3,' <<<"$out13"
curl -sk --tlsv1.3 --max-time 5 "https://127.0.0.1:${port}/" | grep -qx "tls-ok"

# TLS 1.1 must be rejected by the server (not falsely passing on a client CLI error).
if out11=$(timeout 10 openssl s_client -connect "127.0.0.1:${port}" -servername tls-app.exercise-30.svc.cluster.local -tls1_1 -cipher 'DEFAULT:@SECLEVEL=0' </dev/null 2>&1); then
  exit 1
fi
grep -Eqi 'alert protocol version|alert number 70|alert handshake failure' <<<"$out11"
