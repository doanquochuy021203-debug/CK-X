#!/usr/bin/env bash
set -u
# Q14 s2: Deployment spec: 4 replicas of nginx:1.27, topologySpreadConstraint (maxSkew 1, kubernetes.io/hostname,
# DoNotSchedule, labelSelector selecting the Pod template labels) and required node affinity
# node-role.kubernetes.io/control-plane DoesNotExist in every nodeSelectorTerm.
d=$(kubectl --context cka-c1 -n edge-lab get deployment edge -o json 2>/dev/null) || { echo 'Deployment edge not found' >&2; exit 1; }
printf '%s' "$d" | jq -e '.spec.replicas == 4 and ((.spec.template.spec.containers // []) | length) >= 1 and .spec.template.spec.containers[0].image == "nginx:1.27"' >/dev/null 2>&1 \
  || { echo 'replicas must be 4 and the container image nginx:1.27' >&2; exit 1; }
printf '%s' "$d" | jq -e '
  (.spec.template.metadata.labels // {}) as $l
  | any((.spec.template.spec.topologySpreadConstraints // [])[];
      (.labelSelector // {}) as $s
      | .maxSkew == 1 and .topologyKey == "kubernetes.io/hostname" and .whenUnsatisfiable == "DoNotSchedule"
        and ((($s.matchLabels // {}) | length) + (($s.matchExpressions // []) | length)) > 0
        and (($s.matchLabels // {}) | to_entries | all(.[]; $l[.key] == .value))
        and (($s.matchExpressions // []) | all(.[]; .key as $k
              | ($l[$k] != null) and ((.operator == "Exists") or (.operator == "In" and any((.values // [])[]; . == $l[$k]))))))' >/dev/null 2>&1 \
  || { echo 'no topologySpreadConstraint maxSkew=1 / kubernetes.io/hostname / DoNotSchedule selecting the Pod labels' >&2; exit 1; }
printf '%s' "$d" | jq -e '
  (.spec.template.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution.nodeSelectorTerms // []) as $t
  | ($t | length) > 0
    and all($t[]; any((.matchExpressions // [])[]; .key == "node-role.kubernetes.io/control-plane" and .operator == "DoesNotExist"))' >/dev/null 2>&1 \
  || { echo 'no required node affinity node-role.kubernetes.io/control-plane DoesNotExist' >&2; exit 1; }
exit 0
