#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 31
[[ -s $work/application.yaml ]] || { echo "missing $work/application.yaml" >&2; exit 1; }
if grep -Eq '^[[:space:]]*kind:[[:space:]]*CustomResourceDefinition[[:space:]]*$' "$work/application.yaml"; then
  echo "application.yaml must not contain CustomResourceDefinition manifests" >&2
  exit 1
fi
rendered=$(k apply --dry-run=server -f "$work/application.yaml" -o json 2>&1) || {
  echo "kubectl server-side dry-run failed for $work/application.yaml: $rendered" >&2
  exit 1
}
printf '%s' "$rendered" | jq -e '
  [if .kind == "List" then .items[] else . end] |
  (all(.[]; .kind != "CustomResourceDefinition")) and
  any(.[];
    .apiVersion == "argoproj.io/v1alpha1" and
    .kind == "Application" and
    .metadata.name == "my-app" and
    .metadata.namespace == "argocd" and
    .spec.project == "default" and
    (.spec.source.repoURL | test("^https://github[.]com/argoproj/argocd-example-apps([.]git)?/?$")) and
    .spec.source.path == "guestbook" and
    .spec.destination.server == "https://kubernetes.default.svc" and
    .spec.destination.namespace == "exercise-31" and
    .spec.syncPolicy.automated.prune == true and
    .spec.syncPolicy.automated.selfHeal == true and
    any(.spec.syncPolicy.syncOptions[]?; . == "CreateNamespace=true")
  )
' >/dev/null || { echo "application.yaml dry-run output does not match required Application spec" >&2; exit 1; }
