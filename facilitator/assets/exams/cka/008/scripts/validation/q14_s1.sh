#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 14
base="$work/kustomize-lab/base"
overlay="$work/kustomize-lab/overlays/staging"
for f in "$base/deployment.yaml" "$base/service.yaml" "$base/kustomization.yaml" "$overlay/kustomization.yaml"; do
  [[ -s "$f" ]]
done
overlay_content=$(sed 's/#.*//' "$overlay/kustomization.yaml")
grep -Eq '(^|[[:space:],"'\''[])(\./)?\.\./\.\./base/?([][:space:],"'\'']|$)' <<< "$overlay_content"
k apply --dry-run=client -o json -k "$base" | jq -e '
  (if .kind == "List" then .items else [.] end) as $items |
  any($items[];
    .kind == "Deployment" and .metadata.name == "app" and
    .spec.replicas == 1 and
    any(.spec.template.spec.containers[];
      (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")) and
      any(.ports[]?; .containerPort == 80))) and
  any($items[];
    .kind == "Service" and .metadata.name == "app-svc" and
    (.spec.type // "ClusterIP") == "ClusterIP" and
    any(.spec.ports[]?; .port == 80 and (.targetPort == 80 or .targetPort == null)))'
k apply --dry-run=client -o json -k "$overlay" | jq -e '
  (if .kind == "List" then .items else [.] end) as $items |
  any($items[];
    .kind == "Deployment" and .metadata.name == "app" and
    .metadata.namespace == "exercise-14" and
    .metadata.labels.env == "staging" and
    .spec.template.metadata.labels.env == "staging" and
    .spec.replicas == 3 and
    any(.spec.template.spec.containers[];
      (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")))) and
  any($items[];
    .kind == "Service" and .metadata.name == "app-svc" and
    .metadata.namespace == "exercise-14" and
    .metadata.labels.env == "staging" and
    (.spec.type // "ClusterIP") == "ClusterIP" and
    any(.spec.ports[]?; .port == 80 and (.targetPort == 80 or .targetPort == null)))'
