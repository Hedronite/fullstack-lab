# Lab 44: a live reload that reaches the running Pods, and Pods that stay ready and reachable

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (workloads: ConfigMaps to configure applications,
rolling updates; services and networking: ClusterIP Services, endpoints and readiness) and the
incident-response skills of the AWS DevOps Engineer Professional guide (remediating a non-desired
state, analysing failed deployments); no upstream lab text is used.

## Scenario

`edgeserve` is a small inference service that runs in three Pods. It is already serving a model
version, and a deployer can ask it to reload a new version without a restart. The reload policy (whether
a reload is gated, what to do on a refusal, the gate threshold) lives in the ConfigMap
`edgeserve-reload-policy`, as the file `policy.yaml`. The server watches that file and applies a
changed policy without a restart.

The manifests in `starter/` undo all of that. The policy is mounted with `subPath: policy.yaml`, so
a change to the ConfigMap never reaches the file in the container. The Deployment is left
`paused: true` from an earlier fix, so a change to the Pod template starts no rollout. The Pod
template lists a `readinessGates` entry for `example.com/model-warm`, a condition that no
controller ever sets; a missing gate condition defaults to False, so the Pods stay not ready. The
Service sets `internalTrafficPolicy: Local`, so clients on a node that runs no `edgeserve` Pod find
no endpoints. `starter/` is valid YAML that gets all of this wrong.

## Tasks

Edit `starter/deployment.yaml`, `starter/service.yaml` and, if needed, `starter/configmap.yaml`.

1. A policy change reaches the running server: the `api` container mounts the ConfigMap
   `edgeserve-reload-policy` as a directory (no `subPath` or `subPathExpr`) with `readOnly: true`,
   and does not take the policy from an environment variable. The ConfigMap is not `immutable`.
2. Template changes roll out: the Deployment is not paused (`spec.paused` absent or false).
3. Readiness follows the readiness probe: the Pod template lists no `readinessGates`.
4. Every client reaches the Service: the Service does not set `internalTrafficPolicy: Local`, and
   its selector matches the Pod template labels.
5. (Not graded.) In one sentence each: why a ConfigMap value taken from an environment variable
   needs a Pod restart to change; why pausing a Deployment can still be useful; what a readiness
   gate is for when a controller does set its condition.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the three manifests with Nushell and prints one `Task n:` line per failed check,
then `RESULT 44-edgeserve-live-reload fix PASS|FAIL`. It is static and offline: it never calls
`kubectl`, never contacts a cluster and never writes into your tree. Nothing in this lab changes a
cluster, and the image name is illustrative (nothing is pulled). Because it only reads YAML, it
cannot prove that a policy change reaches the server on a real cluster; on a practice cluster you
would confirm that yourself.

## Run

    cp -R starter /tmp/work44 && cd /tmp/work44   # edit the manifests
    sh <this lab>/check.sh                         # needs Nushell (nu 0.116) on PATH
    sh <this lab>/ci-gate.sh                       # gate: reference PASS, starter FAIL, mutants FAIL on their own task

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool (the mutant step of `ci-gate.sh` uses `python3`).

## Sources

Kubernetes documentation: ConfigMaps ("Mounted ConfigMaps are updated automatically": subPath mounts
and environment variables do not receive updates), Deployments ("Pausing and Resuming a rollout of a
Deployment"), Pod Lifecycle ("Pod readiness gates": a missing condition defaults to False), Service
traffic policies (`internalTrafficPolicy: Local`).
