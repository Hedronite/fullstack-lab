# Lab 24: a model-swap API that rolls out, rolls back and is reachable only as intended

Author: Evan Eugene Pincham · Licence: MIT, same as this repository (see `/LICENSE`).
Written for Hedronite from scratch: the scenario, manifests, tasks and checker are our own.
It covers topics the public CKA curriculum lists (rolling updates and rollbacks, connectivity
between Pods, Services, Network Policies) and the incident-response skills of the AWS DevOps
Engineer Professional guide (remediating a non-desired state, analysing failed deployments);
no upstream lab text is used.

## Scenario

`swap-api` serves the current model version to a gateway. After a bad rollout last week nobody
could roll back, because the Deployment keeps no history (`revisionHistoryLimit: 0`). It also
lets two of four Pods go away at once during an update (`maxUnavailable: 2`, `maxSurge: 0`),
waits an hour before calling a stuck rollout failed, has no readiness probe (so a Pod that is
not ready still receives traffic), and uses the `:latest` tag. The Service selects Pods with a
label that no Pod has (`swapapi`) and sends traffic to the number `80` instead of the container's
named port. The NetworkPolicy accepts traffic from every Pod in the namespace and says nothing
about egress. `starter/` is valid YAML that gets all of this wrong. The point of the lab: a
service that heals itself needs a rollout that never drops capacity, a record to roll back to,
a Service that really has endpoints, and a policy that allows only the traffic you meant.

## Tasks

Edit the three files in `starter/`.

1. A rollout that keeps capacity: `RollingUpdate` with `maxUnavailable: 0` and a `maxSurge` above 0.
2. History and a deadline: `revisionHistoryLimit` of 5 or more, `progressDeadlineSeconds` of 600 or less.
3. Ready means ready: a `readinessProbe` and a `livenessProbe` (`failureThreshold` 3 or more) on the
   container, and `minReadySeconds` of 5 or more.
4. Same program every rollback: pin the image tag (or a digest).
5. A Service that has endpoints: its selector matches the Pod template labels, and `targetPort` is the
   name of the container port (`http`), not a number.
6. Ingress only from the gateway: the NetworkPolicy selects the `swap-api` Pods, lists both `Ingress`
   and `Egress` in `policyTypes`, and allows ingress only from Pods labelled `app=gateway` on TCP 8080.
7. Egress only for DNS: one peer that selects the `kube-system` namespace and the `k8s-app=kube-dns`
   Pods together (in the same list item), on port 53 for both UDP and TCP.
8. (Not graded.) In one sentence each: why can `kubectl rollout undo` not work with
   `revisionHistoryLimit: 0`; why does a Pod that fails its readiness probe drop out of the Service's
   EndpointSlice; why does an egress-isolated Pod stop resolving names unless you allow DNS.

`reference/` is the worked answer. Do not open it until you are done.

## What the checker does

`check.sh` parses the three manifests with Nushell and prints one `Task n:` line per failed check,
then `RESULT 24-swap-api-rollout-service-and-policy fix PASS|FAIL`. It is static and offline: it
never calls `kubectl`, never contacts a cluster and never writes into your tree. Nothing in this
lab changes a cluster. Because it only reads YAML, it cannot prove that a CNI plugin enforces the
policy or that the probes pass on a real Pod; on a practice cluster you would confirm both yourself.

## Versions

Nushell 0.116 in the lab image `hedronite/fullstack-lab-ops:nickel1.18-nu0.116`; the checker needs
no other tool.
