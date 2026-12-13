# Lab 39: a rollout that keeps the last good version serving, and says when it is stuck

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (workloads: rolling updates and rollbacks;
troubleshooting: reading rollout status) and the monitoring and incident response skills of the
AWS DevOps Engineer Professional guide (Domains 4 and 5); no upstream lab text is used.

## Scenario

`held` is a small web service with a status card. Version v1 serves users. A release moves the
Deployment to v2. If v2 cannot serve, users should keep getting v1, the release step should notice
within minutes, roll back, and fail loudly, and the status card should name the version that is
really serving. The card reads that version from the Pod template's `version` label.

The files in `starter/` undo all of that. The Deployment uses the `Recreate` strategy, so every v1
Pod is stopped before any v2 Pod is ready. The container has no readiness probe, so a v2 Pod that
cannot serve still counts as available. A stalled rollout is reported only after a day. The
revision history is set to 0, so there is nothing to roll back to. The `version` label says v1
while the image is v2, so the card would name the wrong version. The release step ends in
`|| true`, so a failed rollout looks like success. `starter/` is valid YAML and valid shell that
gets all of this wrong.

## Tasks

Edit `starter/deployment.yaml` and `starter/pipeline.sh`.

1. Keep v1 serving during the update: `strategy.type: RollingUpdate` with
   `rollingUpdate.maxUnavailable: 0` and a whole-number `maxSurge` of 1 or more.
2. Count a Pod available only when it can serve: a `readinessProbe` on the `held` container,
   `httpGet` on `/readyz` with a port.
3. Report a stuck rollout within minutes: `progressDeadlineSeconds` from 60 to 900 and greater
   than `minReadySeconds`. Past the deadline the controller sets the condition `Progressing`
   `False` with reason `ProgressDeadlineExceeded`; it does not roll back by itself.
4. Keep something to roll back to: `revisionHistoryLimit` of 2 or more (0 removes the old
   ReplicaSets, and the rollout cannot be undone).
5. Name the serving version honestly: the Pod template label `version` equals the image tag, and
   the selector matches on `app: held` only (never on `version`).
6. Fail the release loudly: `kubectl rollout status deployment/held` with a `--timeout`, and when it
   fails, `kubectl rollout undo deployment/held` and `exit 1`. Never `|| true`.
7. (Not graded.) In one sentence each: why `maxUnavailable: 0` without a readiness probe still lets
   a broken v2 replace v1; why a rollback restores only the Pod template and not the replica count;
   what the status card should say while v2 is blocked and v1 serves.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses `deployment.yaml` with Nushell and reads `pipeline.sh` as text, then prints one
`Task n:` line per failed check and `RESULT 39-held-rollout-last-good-serves fix PASS|FAIL`. It is
static and offline: it never calls `kubectl`, never runs `pipeline.sh`, never contacts a cluster and
never writes into your tree. The image name is illustrative; nothing is pulled. Because it only
reads files, it cannot prove the rollout behaves this way on a real cluster; on a practice cluster
you would confirm that yourself.

## Run

    cp -R starter /tmp/work39 && cd /tmp/work39   # edit the two files
    sh <this lab>/check.sh                         # needs Nushell (nu 0.116) on PATH
    sh <this lab>/ci-gate.sh                       # gate: reference PASS, starter FAIL, mutants FAIL on their own task

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool.

## Sources

Kubernetes documentation: Deployments (Rolling Update Deployment, `maxUnavailable`, `maxSurge`,
Recreate Deployment, Rolling Back a Deployment, Failed Deployment, Progress Deadline Seconds,
Revision History Limit), Configure Liveness, Readiness and Startup Probes.
