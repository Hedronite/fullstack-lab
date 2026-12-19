# Lab 45: a nightly promotion gate that runs once, on time, and leaves its evidence behind

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (workloads and scheduling: Jobs and CronJobs,
workload autoscaling; storage: volume snapshots) and the scalability and recovery skills of the AWS
DevOps Engineer Professional guide (Domain 3); no upstream lab text is used.

## Scenario

Every night at 02:00 UTC the CronJob `trainpub-gate` runs `trainpub gate`. By then the day's training
run has published a new numbered model version into the `model-store` volume and moved the `current`
pointer to it. The gate scores that version and the last good version on the same labelled eval set
(the ConfigMap `trainpub-eval-set`), promotes the new version if it is no worse, and otherwise moves
`current` back to the last good version and appends the decision to the decision log. Before each run,
the VolumeSnapshot `model-store-before-gate` is taken so the state before the gate can be audited.
The serving Deployment `edgeserve` is scaled by the HorizontalPodAutoscaler `edgeserve` on CPU.

The manifests in `starter/` undo that. The CronJob uses `concurrencyPolicy: Allow` and has no
`startingDeadlineSeconds`: a slow gate can overlap the next run, and both would move the same
`current` pointer, and after an outage a missed run starts hours late on stale state. It sets
`failedJobsHistoryLimit: 0`, so a failed gate run and its logs are deleted before morning. Its Pod
template says `restartPolicy: Always`, which a Job Pod may not use. The HPA sets `minReplicas: 0`
while it scales on CPU, and the API server rejects that, because scaling to zero needs an object or
external metric. The snapshot class uses `deletionPolicy: Delete`, so deleting the VolumeSnapshot
object also deletes the snapshot kept for audit. `starter/` is valid YAML that gets all of this wrong.

## Tasks

Edit `starter/cronjob.yaml`, `starter/hpa.yaml` and `starter/snapshot.yaml`.

1. One gate at a time, on time: the CronJob `trainpub-gate` sets `concurrencyPolicy: Forbid` and
   `startingDeadlineSeconds` between 600 and 7200 (a missed nightly run must not start more than two
   hours late; below 10 seconds the CronJob may not be scheduled), and is not suspended.
2. Keep the evidence of a failed run: `failedJobsHistoryLimit` is 1 or more.
3. A Job Pod restart policy: the gate Pod template sets `restartPolicy: Never` or `OnFailure`.
4. Autoscaling the serving Deployment stays valid: the HPA `edgeserve` scales on CPU, so
   `minReplicas` is at least 1; `maxReplicas` is at least `minReplicas` and at least 2; and
   `scaleTargetRef` names the Deployment `edgeserve`.
5. The audit snapshot survives: the VolumeSnapshotClass `model-store-snap` sets
   `deletionPolicy: Retain`, and the VolumeSnapshot `model-store-before-gate` uses that class and the
   claim `model-store`.
6. (Not graded.) In one sentence each: why two overlapping gate runs are a problem for the
   `current` pointer; why `activeDeadlineSeconds` does not stop a late start; what
   `deletionPolicy: Delete` removes when a VolumeSnapshot is deleted.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the three manifests with Nushell and prints one `Task n:` line per failed check,
then `RESULT 45-trainpub-promotion-gate-cronjob fix PASS|FAIL`. It is static and offline: it never
calls `kubectl`, never contacts a cluster and never writes into your tree. Nothing in this lab
changes a cluster, and the driver `csi.example.com` and the image name are illustrative (nothing is
pulled or snapshotted). Because it only reads YAML, it cannot prove that the gate runs this way on a
real cluster; on a practice cluster you would confirm that yourself.

## Run

    cp -R starter /tmp/work45 && cd /tmp/work45   # edit the manifests
    sh <this lab>/check.sh                         # needs Nushell (nu 0.116) on PATH
    sh <this lab>/ci-gate.sh                       # gate: reference PASS, starter FAIL, mutants FAIL on their own task

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool (the mutant step of `ci-gate.sh` uses `python3`).

## Sources

Kubernetes documentation: CronJobs (concurrency policy `Forbid`; `startingDeadlineSeconds`, a
deadline for starting a Job that missed its scheduled time; `failedJobsHistoryLimit`, default 1;
schedule suspension), Jobs (a Job Pod template may set `restartPolicy` to `Never` or `OnFailure`),
Horizontal Pod Autoscaling (scaling to and from zero: supported only for object and external
metrics; `minReplicas: 0` requires at least one such metric, otherwise the API server rejects it),
Volume Snapshots (VolumeSnapshotClass `deletionPolicy`: `Delete` removes the underlying snapshot with
the VolumeSnapshotContent, `Retain` keeps both).
