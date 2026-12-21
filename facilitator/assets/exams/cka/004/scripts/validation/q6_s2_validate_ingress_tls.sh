#!/bin/bash
set -e

CTX="k3d-cluster"
PROBE_POD="q6-ingress-probe-$$"
TMP_DIR=$(mktemp -d)

delete_probe() {
  kubectl --context "$CTX" delete pod "$PROBE_POD" -n ingress-tls-ns --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
cleanup() {
  delete_probe
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

# Q6 S2: Verify Ingress has TLS config with secret ingress-tls-secret, the secret cert covers secure.exam.local,
# and Traefik serves that certificate (CN/SAN match) over HTTPS

kubectl --context "$CTX" get ingress secure-ingress -n ingress-tls-ns || {
  echo "Ingress secure-ingress not found in namespace ingress-tls-ns"
  exit 1
}

TLS_SECRET=$(kubectl --context "$CTX" get ingress secure-ingress -n ingress-tls-ns -o jsonpath='{.spec.tls[0].secretName}')
if [[ "$TLS_SECRET" != "ingress-tls-secret" ]]; then
  echo "Ingress TLS secretName incorrect. Expected 'ingress-tls-secret', got '$TLS_SECRET'"
  exit 1
fi

BACKEND_SVC=$(kubectl --context "$CTX" get ingress secure-ingress -n ingress-tls-ns -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.name}')
if [[ "$BACKEND_SVC" != "secure-app-svc" ]]; then
  echo "Ingress backend service incorrect. Expected 'secure-app-svc', got '$BACKEND_SVC'"
  exit 1
fi

# (a) Certificate stored in the Secret must carry CN or SAN DNS secure.exam.local
kubectl --context "$CTX" get secret ingress-tls-secret -n ingress-tls-ns -o jsonpath='{.data.tls\.crt}' | base64 -d > "$TMP_DIR/secret.crt"
SECRET_CERT_NAMES=$(openssl x509 -noout -subject -ext subjectAltName -in "$TMP_DIR/secret.crt" 2>/dev/null || true)
if ! grep -qE "CN ?= ?secure\.exam\.local|DNS:secure\.exam\.local" <<<"$SECRET_CERT_NAMES"; then
  echo "ingress-tls-secret certificate does not contain CN or SAN secure.exam.local. Got: $SECRET_CERT_NAMES"
  exit 1
fi

# (b) Traefik must serve that certificate (not its default cert) on HTTPS for secure.exam.local.
# k3d does not publish ingress ports in env-setup, so the Traefik ClusterIP service is probed from inside the cluster.
PROBE_OK=0
for _ in 1 2 3 4 5; do
  if OUT=$(kubectl --context "$CTX" run "$PROBE_POD" -n ingress-tls-ns --rm -i --restart=Never --pod-running-timeout=60s --image=curlimages/curl:8.12.1 --command -- sh -c "curl --fail --silent --show-error --insecure -v --connect-timeout 3 --max-time 10 --connect-to secure.exam.local:443:traefik.kube-system.svc.cluster.local:443 -o /dev/null https://secure.exam.local/ 2>&1" 2>/dev/null) && grep -qE "subject:.*CN ?= ?secure\.exam\.local" <<<"$OUT"; then
    PROBE_OK=1
    break
  fi
  delete_probe
  sleep 3
done
if [[ "$PROBE_OK" -ne 1 ]]; then
  echo "Traefik did not serve a certificate with CN secure.exam.local over HTTPS (HTTP 200 required). Last output: ${OUT:-none}"
  exit 1
fi

echo "Q6 S2: Ingress TLS configuration, secret certificate and Traefik HTTPS certificate validated"
exit 0
