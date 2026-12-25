#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
rm -f /tmp/exam/database.json
k apply -f - <<'YAML'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata: {name: databases.example.com}
spec:
  group: example.com
  scope: Namespaced
  names:
    plural: databases
    singular: database
    kind: Database
    shortNames: [db]
  versions:
  - name: v1alpha1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            required: [engine, version]
            properties:
              engine: {type: string}
              version: {type: string}
YAML
k wait --for=condition=Established crd/databases.example.com --timeout=60s
cat > /tmp/exam/database-sample.yaml <<'YAML'
apiVersion: example.com/v1alpha1
kind: Database
metadata: {name: sample-db, namespace: default}
spec: {engine: PostgreSQL, version: '16'}
YAML
remove -n default databases.example.com sample-db
