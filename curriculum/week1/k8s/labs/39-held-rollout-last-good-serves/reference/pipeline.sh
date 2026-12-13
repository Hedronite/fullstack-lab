#!/bin/sh
# Release step for the held Deployment (illustrative; the lab checker only reads this file).
set -eu
kubectl apply -f deployment.yaml
kubectl rollout status deployment/held --timeout=360s || { kubectl rollout undo deployment/held; exit 1; }
