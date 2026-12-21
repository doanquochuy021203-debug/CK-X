#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q9 S3: Kiểm tra user node-reader có thể list nodes (auth can-i)
RESULT=$(kubectl auth can-i list nodes --as=node-reader 2>/dev/null || echo "no")
if [[ "$RESULT" != "yes" ]]; then
    echo "User node-reader cannot list nodes. kubectl auth can-i returned: $RESULT"
    exit 1
fi

echo "User node-reader can list nodes - validation successful"
exit 0
