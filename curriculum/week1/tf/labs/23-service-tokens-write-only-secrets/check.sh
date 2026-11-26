#!/bin/sh
# Lab 23 (service tokens and write-only secrets) checker, POSIX sh (the lab image has no bash).
# Run it from a starter/ or reference/ tree (scripts/ci_gate.py copies it into a clean copy
# and runs `sh check.sh`). It never writes into that tree: the .tf files and the lock file are
# copied into a mktemp work dir (removed by a trap on EXIT/INT/TERM), the grader is staged
# there, and terraform runs through `env -i` with only PATH, LANG, a throwaway HOME,
# TF_IN_AUTOMATION=1 and TF_CLI_CONFIG_FILE. No AWS_*, TF_* or HOME from the caller reaches it.
# TF_CLI_CONFIG_FILE = $CI_GATE_TF_CLI_CONFIG if set (pass a provider-mirror-only file),
# else a generated mirror-only config when /opt/tf-mirror exists (the lab image), else /dev/null.
# The grader below is a byte-for-byte copy of graders/23-service-tokens-write-only-secrets/
# hedronite_grader.tftest.hcl (ci_gate copies only this file); ci-gate.sh fails on drift.
# Also greps the .tf text (variable default, task 1; secret_string_wo_version, task 3).
# Prints `RESULT 23-service-tokens-write-only-secrets fix PASS|FAIL`; exit 0 PASS, 1 grader FAIL,
# 3 setup/init failure (no RESULT line, so a crash never counts as the expected FAIL).
set -u
lab=23-service-tokens-write-only-secrets
src=$(pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/hx-check.XXXXXX") || exit 3
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
mkdir -p "$work/ws/tests" "$work/home" || exit 3
cp "$src"/*.tf "$work/ws/" || { echo "check.sh: no .tf files in $src" >&2; exit 3; }
[ -f "$src/.terraform.lock.hcl" ] && cp "$src/.terraform.lock.hcl" "$work/ws/"
if [ -n "${CI_GATE_TF_CLI_CONFIG:-}" ]; then cfg=$CI_GATE_TF_CLI_CONFIG
elif [ -d /opt/tf-mirror ]; then
  cfg=$work/mirror.tfrc
  printf 'provider_installation {\n  filesystem_mirror {\n    path = "/opt/tf-mirror"\n  }\n}\n' > "$cfg"
else cfg=/dev/null; fi
tf() { env -i PATH="$PATH" LANG="${LANG:-C.UTF-8}" HOME="$work/home" TF_IN_AUTOMATION=1 TF_CLI_CONFIG_FILE="$cfg" terraform "$@"; }
cd "$work/ws" || exit 3
cat > tests/hedronite_grader.tftest.hcl <<'HEDRONITE_GRADER_EOF'
# Hedronite lab 23 (service tokens and write-only secrets) grader.
# Offline by construction: mock_provider means no cloud credentials, no cloud calls, no cost.
# Needs Terraform >= 1.11 (write-only arguments) and >= 1.7 for mock_provider.
#
# The run passes two throwaway tokens, applies against the mock provider, and checks that the
# token variable carries the sensitive mark (task 1), that one secret exists per service name
# (task 2), and that no token is stored in the secret version's ordinary secret_string
# attribute (task 3). A default on the variable (task 1) and the version argument next to the
# write-only argument (task 3) are not visible in a mock apply, so check.sh checks them
# statically on the .tf text.

mock_provider "aws" {}

variables {
  service_tokens = {
    billing = "grader-token-billing"
    search  = "grader-token-search"
  }
}

run "tokens_are_sensitive_and_not_stored" {
  command = apply

  assert {
    condition     = issensitive(var.service_tokens)
    error_message = "Task 1: var.service_tokens must be declared sensitive = true."
  }

  assert {
    condition     = length(aws_secretsmanager_secret.svc) == 2 && contains(keys(aws_secretsmanager_secret.svc), "billing") && contains(keys(aws_secretsmanager_secret.svc), "search")
    error_message = "Task 2: one aws_secretsmanager_secret.svc per service name (billing, search); iterate over the names with nonsensitive(toset(keys(...)))."
  }

  assert {
    condition     = alltrue([for k, v in aws_secretsmanager_secret_version.svc : nonsensitive(v.secret_string == null)])
    error_message = "Task 3: the token must not be passed in secret_string (stored in state); use secret_string_wo."
  }
}
HEDRONITE_GRADER_EOF
if ! tf init -backend=false -input=false -lockfile=readonly -no-color >/dev/null; then
  echo "check.sh: terraform init failed (providers not available offline?); no verdict" >&2
  exit 3
fi
# The default on the variable (task 1) and the version argument beside the write-only argument
# (task 3) are not visible to the mock apply, so they are checked statically on the .tf text
# (comments stripped, whitespace collapsed). Every failure prints its task message; the grader
# still runs.
static=0
flat=$(cat ./*.tf | sed 's/#.*$//; s,//.*$,,' | tr '\n\t' '  ' | tr -s ' ')
case "$flat" in
  *'variable "service_tokens" {'*) ;;
  *) echo "Task 1: variable \"service_tokens\" is missing."; static=1 ;;
esac
if printf '%s' "$flat" | sed 's/.*variable "service_tokens" {//; s/} *variable.*//' | grep -Eq '(^| )default *='; then
  echo "Task 1: var.service_tokens still has a default; the value must come from outside the code."
  static=1
fi
if ! printf '%s' "$flat" | grep -Eq 'secret_string_wo_version *= *[0-9]+'; then
  echo "Task 3: no secret_string_wo_version next to secret_string_wo (the version is how you rotate a write-only value)."
  static=1
fi
if tf test -no-color -filter=tests/hedronite_grader.tftest.hcl && [ "$static" -eq 0 ]; then r=PASS; else r=FAIL; fi
echo "RESULT $lab fix $r"
[ "$r" = PASS ]
