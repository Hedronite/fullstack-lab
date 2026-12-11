# Lab 37: an inference service that is alive before it is ready, and ready only behind a gate

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (workloads: init containers, probes, rolling
updates; services and networking: Services, endpoints and readiness) and the incident-response
skills of the AWS DevOps Engineer Professional guide (remediating a non-desired state, analysing
failed deployments); no upstream lab text is used.

## Scenario

`edgeserve` is a small inference service. At startup it sends a fixed labelled eval set through
its own chat path and serves a model version only if that version passes; if the version the
deployer asked for fails, it rolls back to the last version that passed. `/healthz` answers 200
while the process is alive. `/readyz` answers 200 only while a version that passed the gate is
serving, and 503 while the model loads or when no version passes. Loading a model can take up to
two minutes.

The Deployment in `starter/` undoes all of that. The init container that copies the model files
and checks their SHA256 sums is declared with `restartPolicy: Always`, which makes it a sidecar:
the server can start before the files are checked. The server mounts the model volume writable.
There is no startup probe, and the liveness probe asks `/readyz`, so a slow load or a night with
no passing version turns into a restart loop. `minReadySeconds` is 0, so a Pod that is ready for a
second and then crashes still counts as available. The Service sets
`publishNotReadyAddresses: true` (copied from a StatefulSet peer-discovery example), so not-ready
Pods stay in its endpoints. `starter/` is valid YAML that gets all of this wrong.

## Tasks

Edit `starter/deployment.yaml` and `starter/service.yaml`.

1. Check the files before the server starts: `verify-models` is a regular init container (no
   `restartPolicy: Always`, no probes, a command), and the `api` container mounts the `models`
   volume with `readOnly: true`.
2. Protect the slow start: a `startupProbe` on `/healthz` with `failureThreshold` x `periodSeconds`
   of 120 or more.
3. Alive is not ready: the `livenessProbe` asks `/healthz`, the `readinessProbe` asks `/readyz`.
4. Count a Pod only after it stayed ready: `minReadySeconds` of 30 or more, with `maxUnavailable: 0`
   and a `maxSurge` above 0.
5. A Service that honours readiness: no `publishNotReadyAddresses: true`, a selector that matches the
   Pod template labels, and `targetPort` set to the container port name (`http`).
6. (Not graded.) In one sentence each: why a liveness probe on `/readyz` restarts the container in a
   loop when no version passes; why a sidecar does not hold the server back; what
   `publishNotReadyAddresses` is for.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the two manifests with Nushell and prints one `Task n:` line per failed check,
then `RESULT 37-edgeserve-gate-before-ready fix PASS|FAIL`. It is static and offline: it never
calls `kubectl`, never contacts a cluster and never writes into your tree. Nothing in this lab
changes a cluster, and the image names are illustrative (nothing is pulled). Because it only reads
YAML, it cannot prove that the probes pass on a real Pod; on a practice cluster you would confirm
that yourself.

## Run

    cp -R starter /tmp/work37 && cd /tmp/work37   # edit the two manifests
    sh <this lab>/check.sh                         # needs Nushell (nu 0.116) on PATH
    sh <this lab>/ci-gate.sh                       # gate: reference PASS, starter FAIL, mutants FAIL on their own task

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool.

## Sources

Kubernetes documentation: Init Containers, Configure Liveness, Readiness and Startup Probes,
Deployments (`minReadySeconds`), Service and the Service API reference (`publishNotReadyAddresses`,
named `targetPort`).
