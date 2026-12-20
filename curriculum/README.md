# Curriculum

Graders and helpers for lab material. Upstream lab sources are **not** copied
into this repo; they are referenced through a git submodule.

| path | what |
|---|---|
| `upstream/tfpro-labs` | submodule: [Hedronite/tfpro-labs](https://github.com/Hedronite/tfpro-labs), a fork of [lance0821/tfpro-labs](https://github.com/lance0821/tfpro-labs), pinned to `a96cfa3` |
| `week1/tf/graders/<lab>/hedronite_grader.tftest.hcl` | our `terraform test` grader for each lab, written here (not derived from upstream test files) |
| `week1/tf/labs/01-lifecycle-guardrails/` | lab 01 written by Hedronite (MIT): `starter/` (broken, staged), `reference/` (answer), `README.md`, `ci-gate.sh` + `ci-gate.log` (reference must PASS, starter must FAIL) |
| `week1/tf/labs/10-edge-provider-aliases/` | lab 10 written by Hedronite (MIT): provider alias, `~> 6.71` bound, no static keys; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/11-import-and-remote-state/` | lab 11 written by Hedronite (MIT): import block, moved block, native `use_lockfile` locking, root-output sharing through `terraform_remote_state`; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/12-sensitive-values-and-credentials/` | lab 12 written by Hedronite (MIT): sensitive variable and output, no secret in a tag or a default, no provider keys in configuration; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/13-release-ledger-guardrails/` | lab 13 written by Hedronite (MIT): versioning, `ignore_changes`, `moved` block, `required_version` bound; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/14-ledger-shards-and-state/` | lab 14 written by Hedronite (MIT): `import` with `for_each`, `removed` block, partial backend configuration with native locking; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/15-audit-account-assumed-role/` | lab 15 written by Hedronite (MIT): a resource sent to an aliased provider, `assume_role` instead of static keys, sensitive variable and output; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/16-edge-rollout-and-service/` | lab 16 written by Hedronite (MIT): a Deployment rollout (RollingUpdate, deadline, revision history, pinned image, readiness probe, CPU request), a Service whose selector and targetPort reach the Pods, and an HPA on the right target; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/17-checkpoint-job-and-claim/` | lab 17 written by Hedronite (MIT): a checkpointing training Job (retry budget, deadline, `podFailurePolicy` FailJob on exit 78 and Ignore on disruption, pinned image) and a claim that keeps its data (`ReadWriteOncePod`, StorageClass `Retain`); static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/18-visible-failure-deployment/` | lab 18 written by Hedronite (MIT): a Deployment whose failures stay visible (`terminationMessagePolicy: FallbackToLogsOnError`, stdout logs, rollout history and deadline, probes, `readOnlyRootFilesystem` with an `emptyDir` at `/tmp`, pinned image); static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/19-queue-retry-and-dead-letters/` | lab 19 written by Hedronite (MIT): SQS retention and redrive limit, an `import` block adopting the existing dead-letter queue, `required_version` and AWS provider bounds; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/20-ledger-archive-moved-and-remote-state/` | lab 20 written by Hedronite (MIT): a `moved` block for a renamed bucket, `prevent_destroy`, bucket versioning, and a KMS key read from `terraform_remote_state` (mock provider, `override_data`); `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/21-deploy-canary-alarm-and-removed/` | lab 21 written by Hedronite (MIT): CloudWatch alarm evaluation periods, missing-data handling and alarm actions, `create_before_destroy` on the SNS topic, and a `removed` block with `destroy = false` (mock provider); `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/22-worker-pool-import-drift-and-workspace-state/` | lab 22 written by Hedronite (MIT): remote state read from the prod workspace, subnets from remote state outputs, `ignore_changes` on `desired_capacity`, and an `import` block for an existing SQS queue (mock provider); `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/24-swap-api-rollout-service-and-policy/` | lab 24 written by Hedronite (MIT): a Deployment that rolls out without losing capacity and keeps history (`maxUnavailable: 0`, `maxSurge`, `revisionHistoryLimit`, probes, `minReadySeconds`, pinned image), a Service whose selector and named `targetPort` give it endpoints, and a NetworkPolicy allowing ingress only from the gateway and egress only for DNS; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/25-single-writer-job-and-claim/` | lab 25 written by Hedronite (MIT): a checkpointing training Job that is one copy by design (`parallelism: 1`, `completions: 1`, `restartPolicy: Never`), has bounded retries (`backoffLimit`, `activeDeadlineSeconds`), a `podFailurePolicy` (FailJob on exit 78, Ignore `DisruptionTarget`) and `ttlSecondsAfterFinished`, writes to a `ReadWriteOncePod` claim on a StorageClass with `WaitForFirstConsumer`, `allowVolumeExpansion` and `Retain`; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/26-worker-chain-module-grouping-and-merge/` | lab 26 written by Hedronite (MIT): a worker chain in start order; `for` grouping mode (`...`), `for_each` module keys instead of `count`, `merge` precedence so a worker own tags win, and a rest-for-one dependents list built with an `if` filter; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/27-canary-steps-lifecycle-and-abort/` | lab 27 written by Hedronite (MIT): canary rollout steps; a `validation` block so steps rise strictly and end at 100, a `for` expression for the stable/canary split, a conditional that sends all traffic to stable on abort, and `replace_triggered_by` with `create_before_destroy` so a new release gets a new canary slot; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/28-canary-against-control-pooled-and-gated/` | lab 28 written by Hedronite (MIT): a canary judged against its control; a `validation` block so canary and control differ, `for` filters that keep control readings inside the canary window and leave thin readings out, pooled errors over requests with an exact integer verdict, and a `postcondition` on a promotion gate that stops the plan while the canary is bad; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/29-trusted-sources-and-replays/` | lab 29 written by Hedronite (MIT): a canary verdict from trusted readings only; a `validation` block that refuses an empty trusted-source list or a version listed as its own source, a `contains` filter that trusts exact source names (not prefixes), grouping with `...` so a replayed reading counts once, and a `postcondition` on a promotion gate that lets only a good verdict through; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/30-paired-model-promotion-gate/` | lab 30 written by Hedronite (MIT): a candidate model judged against the serving model on the same labelled requests; a `validation` block so serving and candidate differ, `for` filters with `contains` that score only requests both models answered, wins and losses counted only where exactly one model was right (both wrong is not a loss), and a `postcondition` on a promotion gate that lets only a good verdict through; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/31-checkpoint-resume-gate/` | lab 31 written by Hedronite (MIT): where a training job may resume from; a `validation` block that refuses keeping fewer than two checkpoint versions or an unbounded rollback budget, a `sha256` check that sets aside an edited checkpoint, a finite-loss filter that catches `inf` as well as `NaN`, and a `postcondition` on a resume gate that stops the plan when no good checkpoint is left or the job gave up; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/32-repair-flap-card/` | lab 32 written by Hedronite (MIT): a status card over an automatic-action log; a `validation` block that refuses a zero-second window or a flap threshold of 1, a recent window where an action exactly `window` seconds old still counts, a `>=` flap threshold, the last action named with its age and reason, and a `postcondition` on a panel gate that stops the plan when self-repair is flapping or the record is unreadable or dated after now; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/33-escalation-ladder/` | lab 33 written by Hedronite (MIT): a supervisor decision that escalates to its parent when a worker's own restart budget is spent; a root module that calls a local child module `./modules/ladder` and reads only its outputs, a `validation` block that refuses a zero budget, a parent that abandons once its window holds `parent_intensity` group restarts (`>=`), other running workers stopped in reverse start order, doubling delays capped at 300 s and 600 s, and a `postcondition` on an escalation gate that stops the plan when the parent abandons the group; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/34-drift-ledger/` | lab 34 written by Hedronite (MIT): a reconciler's desired state against its last observation; `triggers_replace` so a new version replaces a unit's record while a replica change updates it in place, `lifecycle { ignore_changes }` so an on-call note written by another process is never overwritten, a unit missing from the observation counted as drift, and a `postcondition` gate that stops the plan once failed repairs reach `give_up_after` (`>=`), with backoff doubling from `base_s` capped at `cap_s`; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/35-heal-ledger/` | lab 35 written by Hedronite (MIT): honest heal times from a reconciler's own record; open incidents kept with an "at least" age so `closed + open = incidents`, the headline is the median of self-heals (numeric sort with `format`/`tonumber`, `slice`, null with nothing self-closed) not the mean, a closed incident after `needs_human` counted as a human fix, and `lifecycle { replace_triggered_by }` so a new incident set replaces the published report while the same set leaves it alone; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/tf/labs/36-repair-allowlist/` | lab 36 written by Hedronite (MIT): a self-healer turns recorded repair requests into commands only from a policy allowlist; `contains` for an exact unit match (a name that merely starts like a listed one is refused), an action allowlist (`action_not_allowed`), the command as an argument vector `[program, action, unit]` instead of a string for `sh -c` (an escaped unit name reaches the program unchanged), JSON-escaped report lines so a newline cannot forge a summary, and `validation` blocks that refuse a shell as the program or an empty allowlist; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh` |
| `week1/k8s/labs/37-edgeserve-gate-before-ready/` | lab 37 written by Hedronite (MIT): an inference Deployment that is alive before it is ready and ready only behind its model gate; a regular init container (not a sidecar) that checks the model files before the server starts, a read-only model mount, a `startupProbe` on `/healthz` with a two-minute budget, liveness on `/healthz` and readiness on `/readyz` (liveness on `/readyz` restarts in a loop when no version passes), `minReadySeconds: 30` with `maxUnavailable: 0`, and a Service without `publishNotReadyAddresses` and with a named `targetPort`; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/38-trainpub-data-gate-job/` | lab 38 written by Hedronite (MIT): a nightly training Job that refuses a batch failing its data schema with exit 65 and must stop, not retry; `restartPolicy: Never` with a `podFailurePolicy` rule `FailJob` on exit code 65 and an `Ignore` rule on `DisruptionTarget`, a bounded Job (`backoffLimit` 1-4, `activeDeadlineSeconds`, `ttlSecondsAfterFinished` of an hour or more, one completion, one Pod), the batch volume mounted read-only, a model store on a StorageClass with `reclaimPolicy: Retain` and `allowVolumeExpansion: true` and a `ReadWriteOncePod` claim, and cpu/memory requests with a memory limit equal to the request; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/k8s/labs/39-held-rollout-last-good-serves/` | lab 39 written by Hedronite (MIT): a Deployment whose blocked update leaves the last good version serving and says so; `RollingUpdate` with `maxUnavailable: 0` and `maxSurge` of 1 or more (not `Recreate`), a `readinessProbe` on `/readyz`, `progressDeadlineSeconds` from 60 to 900 and above `minReadySeconds` so a stall shows as `Progressing False ProgressDeadlineExceeded`, `revisionHistoryLimit` of 2 or more so the rollout can be undone, a Pod template `version` label equal to the image tag with a selector on `app` only, and a release step that runs `kubectl rollout status --timeout` and on failure `kubectl rollout undo` and `exit 1` (no `|| true`); static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/40-watchdog-silence/` | lab 40 written by Hedronite (MIT): a watchdog that notices a worker that is still running but has gone silent; a root module that calls a local child module `./modules/watchdog` once per worker with `for_each` keyed by worker name and reads only its outputs, a `validation` block that refuses a `startup_grace_s` not longer than `period_s x failure_threshold`, the liveness timeout as `period_s x failure_threshold`, a starting worker judged by the longer `startup_grace_s`, silence equal to the deadline counted as past it (`>=`), and a `postcondition` on a silence gate that stops the plan when any worker is past its deadline; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/41-rolling-heal-floor/` | lab 41 written by Hedronite (MIT): one scheduling pass of a rolling self-heal that keeps at least `min_available` replicas available; a `validation` block that refuses `min_available` outside 1..replicas or a negative `min_ready_s`, a replica counted as available only when it is ready and has been ready for at least `min_ready_s` (exactly `min_ready_s` counts), queued replicas considered in request order with a deferred one not blocking a later one, stopping an `unready` or `starting` replica costing no availability, a replacement allowed when it leaves exactly `min_available`, and a `postcondition` on a floor gate that stops the plan when a pass would leave fewer than `min_available` available; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/42-deferred-wait-ledger/` | lab 42 written by Hedronite (MIT): how long each deferred replica waited and how its wait ended; a `validation` block that refuses a wait that ends before it opened or after its record ended, a recovery no later than the replacement ending the wait as `recovered` rather than `replaced`, waits still open when the record ends kept as `still_waiting` with an "at least" age, `replaced + recovered + still_waiting = deferrals` guarded by a `postcondition`, and an `import` block that adopts the ledger record an earlier tool wrote by its id instead of creating a new one; built-in `terraform_data` only, four `terraform test` graders; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh` |
| `week1/tf/labs/43-trusted-heartbeats/` | lab 43 written by Hedronite (MIT): which recorded heartbeats the watchdog believed; `layout` marked `sensitive` because it holds the worker keys, `validation` blocks that refuse malformed heartbeats and a duplicate worker, the tag checked first (`bad_tag` before `wrong_instance`), a `seq` equal to the last accepted `seq` rejected as `replayed`, `key_lengths` exported instead of the keys, and an `accepted + rejected = heartbeats` postcondition. Maghrib 2026-12-16 Sec |
| `week1/k8s/labs/44-edgeserve-live-reload/` | lab 44 written by Hedronite (MIT): a live reload that reaches the running inference Pods, and Pods that stay ready and reachable; the reload policy ConfigMap mounted as a directory, read-only, with no `subPath` or `subPathExpr` (a subPath mount never receives ConfigMap updates) and not through an environment variable, a Deployment that is not `paused` (a paused Deployment starts no rollout on a template change), no `readinessGates` whose condition nobody sets (a missing gate condition defaults to False), and a Service without `internalTrafficPolicy: Local` whose selector matches the Pods; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh`. Maghrib 2026-12-17 AI |
| `week1/k8s/labs/45-trainpub-promotion-gate-cronjob/` | lab 45 written by Hedronite (MIT): a nightly promotion gate that runs once, on time, keeps its failed runs, and leaves an audit snapshot behind; the CronJob `trainpub-gate` with `concurrencyPolicy: Forbid` and `startingDeadlineSeconds` between 600 and 7200 and not suspended, `failedJobsHistoryLimit` 1 or more, a Job Pod `restartPolicy` of `Never` or `OnFailure`, an HPA on CPU with `minReplicas` at least 1 (scale to zero needs an object or external metric) targeting the Deployment `edgeserve`, and a VolumeSnapshotClass with `deletionPolicy: Retain` for the pre-gate snapshot; static Nushell checker, no cluster; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh`. Maghrib 2026-12-18 ML |
| `week1/tf/labs/46-board-policy-paging/` | lab 46 written by Hedronite (MIT): which status boards page a person, decided by the policy list of (user_impact, attention) pairs; the floor is a whole number of at least 1, a board pages only when its pair is in the policy (an open deferral, unaffected/watch, stays quiet), available = floor minus hung units (a deferred replica still serves), and the summary counts every board that pages; simulated with the built-in terraform_data and terraform test, no cloud; `starter/`, `reference/`, `README.md`, `check.sh`, `ci-gate.sh`. Maghrib 2026-12-19 UIUX |
| `week1/tf/labs.txt` | grader → lab source map (submodule dir, or `local:<dir>` for Hedronite-authored labs), plus lab type (`fix` / `explain`) |
| `week1/tf/stage.sh` | copy labs from the submodule into a workspace and add our grader as `tests/hedronite_grader.tftest.hcl` |
| `week1/tf/grade.sh` | `terraform init -backend=false` + `terraform test` of our grader only, in each staged lab, one `RESULT` line each |
| `week1/tf/logs/run-2026-10-30.txt` | grader run log (Terraform 1.10.5, host run of grade.sh on all 9 labs, plus broken 08/09 copies and a 04 probe) |

## License note

`lance0821/tfpro-labs` has no license file, so all rights stay with its author.
This repo is MIT and therefore must not contain upstream lab files: only our
graders and scripts live here, and the labs are pulled in through the submodule.
Keep it that way until the upstream author grants a license.

## Use

```bash
git submodule update --init                     # fetch the pinned upstream labs
curriculum/week1/tf/stage.sh ~/lab-workspaces/default/week1/tf          # all labs
curriculum/week1/tf/stage.sh ~/lab-workspaces/default/week1/tf 07 09    # some labs
# fix main.tf per the lab README, then:
curriculum/week1/tf/grade.sh ~/lab-workspaces/default/week1/tf 07
```

`stage.sh` never overwrites a lab dir that already exists in the destination
(set `STAGE_FORCE=1` to restage from scratch); it always refreshes our grader.
Some upstream labs ship their own `tests/*.tftest.hcl`; those are left in place
and `grade.sh` runs only `tests/hedronite_grader.tftest.hcl` (`-filter`).
In particular, staged lab 07 still contains upstream's own `tests/basic.tftest.hcl`;
a plain `terraform test` there also runs that file and fails on its
`output.<name>.value` bug, so grade lab 07 with `grade.sh`.

Graders use `mock_provider "aws"`: no cloud credentials and no cloud calls.
`grade.sh` also clears the environment before calling Terraform: only `PATH`,
a throwaway `HOME` (removed on exit), `TF_CLI_CONFIG_FILE=/dev/null`,
`TF_IN_AUTOMATION=1` and, if set, `TF_PLUGIN_CACHE_DIR` pass through. It skips
backend init (`init -backend=false`), and a static pre-check fails any lab whose
`backend "<type>" {}` block references `var.*` or `local.*` (Terraform's
"Variables not allowed"), without ever configuring a backend. `init` still
downloads providers from the Terraform registry. Terraform >= 1.7.

## Lab types

`labs.txt` gives each lab a type; `stage.sh` and `grade.sh` print it.

| type | as shipped | grader | student task |
|---|---|---|---|
| `fix` | broken | FAILs until fixed | fix `main.tf` per the lab README until the grader PASSes |
| `explain` | already correct | PASSes as shipped; it is a regression check | do not change the config; write up why it is correct (which README task each block satisfies and what would break without it) |

Labs 07, 08 and 09 are `explain` labs: their upstream configs already ship in the
correct end state, so a grader cannot turn them red. Their graders stay as
regression checks: a FAIL on 07–09 means the staged config drifted, not that
the student has work left. The graders were also checked against deliberately
broken scratch copies of 08 and 09 and fail them (see `week1/tf/logs/run-2026-10-30.txt`).

Lab 09's upstream README has a "Starting assumptions" section copied from an S3
lab (bucket versioning, lifecycle, tags). It does not describe the
security-group lab; use its Tasks and Success criteria instead.

## Grader status against the labs as shipped (`a96cfa3`)

Provider pins and lock files: lab 01 pins Terraform `= 1.10.5` and `hashicorp/aws` `= 6.71.0`
and ships a `.terraform.lock.hcl`; `grade.sh` inits it with `-lockfile=readonly` and refuses to
grade it if the lock is missing. Labs 02-09 come from the submodule unchanged, with loose
upstream pins (`required_version = ">= 1.6, < 2.0"`, `hashicorp/aws` `"~> 6.0"`) and no lock
file; `grade.sh` prints a WARNING for each and lets init resolve the provider. In-image runs
(`hedronite/fullstack-lab-tf:1.10.5-aws`, offline) resolve `aws` to 6.71.0 from the image's
provider mirror; a host run resolves whatever 6.x the registry offers that day. Upstream files
are not overlaid or patched.

The run logs in `week1/tf/logs/` show the output of running the upstream labs (via the
`upstream/tfpro-labs` submodule) through our graders, including Terraform's own warnings for
those configs; nothing in them is redacted.

| lab | type | as shipped | note |
|---|---|---|---|
| 01–03, 05 | fix | FAIL | intended |
| 04 | fix | FAIL | `grade.sh`'s backend pre-check flags `local.network_state_key` in the `backend "s3"` block; the grader itself checks that remote values are surfaced |
| 06 | fix | PASS | the shipped config already has distinct aliased providers; the grader only checks distinct aliased regions; README tasks 2–3 (child module with `configuration_aliases`) are not graded, review by hand |
| 07 | explain | PASS | validation, precondition and check already present |
| 08 | explain | PASS | IAM role, policy, instance profile and EC2 already wired; broken copy FAILs |
| 09 | explain | PASS | separate rule resources keyed by port already; broken copy FAILs |
