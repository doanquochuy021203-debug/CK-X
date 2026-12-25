#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 34
reset_work
reset_ns exercise-34

k delete crd databases.platform.example --ignore-not-found --timeout=60s

k apply -f - <<'YAML'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: databases.platform.example
spec:
  group: platform.example
  scope: Namespaced
  names:
    plural: databases
    singular: database
    kind: Database
    shortNames:
    - db
  versions:
  - name: v1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              engine:
                type: string
              replicas:
                type: integer
              storage:
                type: string
YAML

k wait --for=condition=Established crd/databases.platform.example --timeout=60s
k create namespace exercise-34
