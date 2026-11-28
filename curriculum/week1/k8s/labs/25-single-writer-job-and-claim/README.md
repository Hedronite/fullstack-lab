# Lab 25: a training Job that may start twice, the claim it writes to, and the class behind the claim

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (Jobs and workload primitives, PersistentVolumeClaims,
StorageClasses) and the scalability and recovery skills of the AWS DevOps Engineer Professional guide;
no upstream lab text is used.

## Scenario

`trainguard` is a checkpointing training program. It runs as a Job, writes its checkpoint to a claim,
and takes a lease on the checkpoint directory so that two copies never write at once (the Kubernetes
Jobs documentation says the same program may sometimes be started twice, even with parallelism 1,
completions 1 and `restartPolicy: Never`). The starter manifests are valid YAML that undermine this:
three parallel copies, `restartPolicy: OnFailure`, 50 retries with no deadline, no Pod failure policy
(a configuration error is retried 50 times and a node drain spends the budget), no cleanup of the
finished Job, an unpinned image, no resource requests and no lease time-to-live. The claim is
`ReadWriteOnce` (one node, not one Pod) on a class that binds immediately, deletes the volume with the
claim and cannot grow. The point of the lab: a job that recovers by itself needs bounded retries, the
right failures treated differently, exactly one writer by construction, and checkpoints that outlive
the claim.

## Tasks

Edit the three files in `starter/`.

1. One copy by design: `parallelism: 1`, `completions: 1`, `restartPolicy: Never`.
2. Bounded retries: `backoffLimit` from 1 to 6 and `activeDeadlineSeconds` of 3600 or less.
3. A `podFailurePolicy` with a `FailJob` rule on exit code 78 for the `trainer` container
   (`onExitCodes`, operator `In`) and an `Ignore` rule for the `DisruptionTarget` Pod condition.
4. Cleanup: `ttlSecondsAfterFinished` between 1 and 86400.
5. One writer for the volume: the claim requests exactly `ReadWriteOncePod`, and the Job mounts that
   claim (`claimName` equals the claim's name, and the container mounts the volume).
6. The StorageClass has `volumeBindingMode: WaitForFirstConsumer`, `allowVolumeExpansion: true` and
   `reclaimPolicy: Retain`, and the claim's `storageClassName` is that class.
7. The trainer has env `LEASE_TTL_SECS` of 30 or more (as a string), `resources.requests` for cpu and
   memory, and a pinned image tag (or digest).
8. (Not graded.) In one sentence each: why is `ReadWriteOncePod` stronger than `ReadWriteOnce` for a
   single-writer job; why does an `Ignore` rule for `DisruptionTarget` matter during a node drain; why
   does `activeDeadlineSeconds` win over `backoffLimit`.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the three manifests with Nushell and prints one `Task n:` line per failed check, then
`RESULT 25-single-writer-job-and-claim fix PASS|FAIL`. It is static and offline: it never calls
`kubectl`, never contacts a cluster and never writes into your tree. Nothing in this lab changes a
cluster. Because it only reads YAML, it cannot prove that your storage driver supports
`ReadWriteOncePod` (it needs a CSI driver; see the Persistent Volumes documentation) or that a second
copy would be refused; on a practice cluster you would confirm both yourself. `provisioner:
csi.example.com` is a placeholder.

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs no
other tool (it also ran on Nushell 0.108).
