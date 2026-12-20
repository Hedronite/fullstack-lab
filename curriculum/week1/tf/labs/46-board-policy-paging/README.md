# Lab 46: board policy paging (which boards page a person)

Authored for Hedronite (Evan Eugene Pincham, MIT); no upstream or bootcamp lab text used. Simulated: the only
resource is the built-in `terraform_data`, so there is no provider download, no cloud account, no keys, no cost,
and no cluster. No board is rendered here: each board reading is recorded input, a `user_impact` and an
`attention`, and the lab decides which readings page a person.

**Objectives:** DOP-4.2 (the board as a local stand-in for a dashboard panel, where the policy decides what the
panel escalates), CKA Troubleshooting (a reading is judged by what it says, not by whether it is the newest),
in spirit. House objectives on the status board (impact and attention reported separately; a deferral made to
keep the floor is not lost capacity) are tracked with the quiz, not in this lab.

## Scenario

A self-healing service writes many events, and most of them are the service working. A status board reads them
and answers two questions separately: what users get right now (`user_impact`: unaffected, degraded,
users_affected, unknown) and whether a person is needed (`attention`: none, watch, act, investigate). Whether a
board pages a person is a separate decision, the **policy**: a short list of (`user_impact`, `attention`) pairs
on which a board may page. The default policy is:

- `degraded` with `act`
- `users_affected` with `act`
- `unknown` with `investigate`

A pair that is not on the list never pages. A finished repair reads `unaffected` and `none`, and an open
deferral, a replacement postponed so the service keeps its availability floor, reads `unaffected` and `watch`.
Neither pages. The floor is the smallest number of units that must keep serving. Available units are the floor
minus the units hung and not yet restarted; a deferred replica is still serving and is not subtracted.

With the default readings the board lines are:

    quiet board=week user_impact=unaffected attention=none
    quiet board=deferral user_impact=unaffected attention=watch
    page board=hang user_impact=degraded attention=act
    page board=gave-up user_impact=users_affected attention=act
    page board=untrusted user_impact=unknown attention=investigate
    quiet board=odd user_impact=degraded attention=watch

and the summary is boards 6, pages 3, quiet 3. With floor 3, one hung unit and one deferred replica,
`available` is 2.

`starter/` plans and applies, and is wrong in four ways: it accepts a floor of 0 or a fraction; it pages every
board whose attention is not `none`, so the open deferral and the `degraded`/`watch` board page; it subtracts
deferred replicas from the available count; and its summary counts only boards whose attention is `act`, so the
`unknown`/`investigate` page is missed and the postcondition `pages + quiet == boards` fails.

## Tasks

Edit `starter/main.tf` and `starter/variables.tf`.

1. A valid floor: `floor` is a whole number of at least 1; 0, a negative number and a fraction are refused.
2. The policy decides: a board pages only when its (`user_impact`, `attention`) pair is in `policy`.
3. Deferred replicas still serve: `available = floor - hung_units`.
4. The summary agrees with the lines: `summary.pages` counts the boards that page, including a page whose
   attention is `investigate`, and `summary.quiet` counts the rest.

## How to run this lab

Terraform 1.10 or newer. From this directory:

    cp -R starter /tmp/work46 && cd /tmp/work46 && sh <path-to-this-lab>/check.sh

The checker copies the .tf files into a temporary directory, runs `terraform test` per task, and prints one
`RESULT task<N> PASS|FAIL` line per task, then `RESULT 46-board-policy-paging fix PASS|FAIL`. The in-lab gate is
`sh ci-gate.sh`: reference PASS, starter FAIL, and each single-edit mutant fails on its own task only.
