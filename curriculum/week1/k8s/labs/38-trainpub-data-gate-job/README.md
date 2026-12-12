# Lab 38: a training Job that refuses bad data and stops, and a model store that keeps what it published

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (workloads and scheduling: Jobs, failure
handling, resource requests; storage: StorageClasses, PersistentVolumeClaims, access modes,
reclaim policies) and the scalability and recovery skills of the AWS DevOps Engineer Professional
guide (Domain 3); no upstream lab text is used.

## Scenario

`trainpub` is a small training job. Each night it reads a batch of user ratings and a written
data schema from the `batches` volume, checks the batch against the schema, and only if the batch
passes it trains and publishes a new, immutable, numbered model version into the `models` volume,
moving the `current` pointer last. When the batch fails the schema it names the rule that failed
and exits 65 (EX_DATAERR) without writing anything. A retry reads the same batch and refuses again,
so a retry cannot help.

The manifests in `starter/` undo all of that. The Job has no `podFailurePolicy` and uses
`restartPolicy: OnFailure`, so a refusal is retried until the default `backoffLimit` of 6 runs
out, and nothing tells a node drain apart from a real failure. Nothing bounds how long the Job may
run or how long its record is kept. The batch is mounted writable. The model store's StorageClass
deletes the volume (and every published version) when its claim is deleted and cannot grow, and
the claim lets many Pods write at once. The container has no resource requests, so the scheduler
places it as if it needed nothing. `starter/` is valid YAML that gets all of this wrong.

## Tasks

Edit `starter/job.yaml` and `starter/storage.yaml`.

1. Stop on bad data: `restartPolicy: Never` and a `podFailurePolicy` rule `action: FailJob` with
   `onExitCodes` (`containerName: trainpub`, `operator: In`, values `[65]`); add a second rule,
   `action: Ignore` on the `DisruptionTarget` Pod condition, so a drained or preempted Pod does
   not use up the retry budget. (A `podFailurePolicy` requires `restartPolicy: Never`.)
2. Bound the Job: `backoffLimit` from 1 to 4, an `activeDeadlineSeconds`,
   `ttlSecondsAfterFinished` of 3600 or more so the refusal can still be read in the morning, and
   `completions: 1`, `parallelism: 1` (one writer).
3. Read the batch, never change it: mount `batches` with `readOnly: true`; `models` stays writable.
4. Keep what was published: the `model-store` StorageClass sets `reclaimPolicy: Retain` and
   `allowVolumeExpansion: true`; the `model-store` claim uses that class and
   `accessModes: [ReadWriteOncePod]`, so only one Pod in the whole cluster can write versions.
5. Tell the scheduler what the job needs: `cpu` and `memory` requests, and a `memory` limit equal
   to the memory request.
6. (Not graded.) In one sentence each: why `restartPolicy: OnFailure` plus `backoffLimit` is the
   wrong answer to exit 65; what `ReadWriteOncePod` adds over `ReadWriteOnce`; why a claim on a
   class with `reclaimPolicy: Delete` is a risky home for published models.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the two manifests with Nushell and prints one `Task n:` line per failed check,
then `RESULT 38-trainpub-data-gate-job fix PASS|FAIL`. It is static and offline: it never calls
`kubectl`, never contacts a cluster and never writes into your tree. Nothing in this lab changes a
cluster, the provisioner `csi.example.com` and the image names are illustrative (nothing is
pulled or provisioned). Because it only reads YAML, it cannot prove the Job behaves this way on a
real cluster; on a practice cluster you would confirm that yourself.

## Run

    cp -R starter /tmp/work38 && cd /tmp/work38   # edit the two manifests
    sh <this lab>/check.sh                         # needs Nushell (nu 0.116) on PATH
    sh <this lab>/ci-gate.sh                       # gate: reference PASS, starter FAIL, mutants FAIL on their own task

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool.

## Sources

Kubernetes documentation: Jobs (Pod failure policy, `backoffLimit`, `activeDeadlineSeconds`, TTL
for finished Jobs), Resource Management for Pods and Containers, Storage Classes
(`reclaimPolicy`, `allowVolumeExpansion`, `volumeBindingMode`), Persistent Volumes (access modes,
`ReadWriteOncePod`). Exit code 65 follows `sysexits.h` (EX_DATAERR).
