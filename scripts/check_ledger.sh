#!/usr/bin/env bash
failures=0

fail() { echo "[FAIL] $1" >&2; failures=$((failures + 1)); }
pass() { echo "[PASS] $1"; }

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then pass "directory $dir exists"; else fail "missing directory $dir"; fi
  done
  if [[ -f tests/expected_output.txt ]]; then pass "tests/expected_output.txt exists"; else fail "missing tests/expected_output.txt"; fi
}

check_scripts() {
  local script first
  for script in scripts/*.sh; do
    first="$(head -n 1 "$script")"
    if [[ "$first" == "#!/usr/bin/env bash" || "$first" == "#!/bin/bash" ]]; then pass "$script shebang"; else fail "$script bad shebang"; fi
    if [[ -x "$script" ]]; then pass "$script executable"; else fail "$script not executable"; fi
    if bash -n "$script"; then pass "$script syntax"; else fail "$script syntax errors"; fi
  done
}

check_secrets() {
  local hits
  hits="$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/)"
  if [[ -n "$hits" ]]; then
    echo "$hits" >&2
    fail "secret pattern found"
  else
    pass "no secrets found"
  fi
}

check_batches() {
  local f tx_id category status amount extra
  for f in batches/*.csv; do
    if [[ -s "$f" ]]; then pass "$f non-empty"; else fail "$f is empty"; continue; fi
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      amount="${amount%$'\r'}"
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" || -z "$amount" ]]; then
        fail "$f: bad column count in row '$tx_id'"; continue
      fi
      [[ "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]] || fail "$f: invalid status '$status' in $tx_id"
      [[ "$amount" =~ ^[0-9]+$ ]] || fail "$f: invalid amount '$amount' in $tx_id"
    done < "$f"
  done
}

check_functional_test() {
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "functional test (diff)"
  else
    fail "functional test diff mismatch"
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
