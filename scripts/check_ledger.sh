#!/usr/bin/env bash

failures=0

check_structure() {
  local path
  for path in batches scripts tests/sample_batches; do
    if [[ ! -d "$path" ]]; then
      echo "[FAIL] Missing directory: $path"
      failures=$((failures + 1))
    fi
  done
  if [[ ! -f tests/expected_output.txt ]]; then
    echo "[FAIL] Missing file: tests/expected_output.txt"
    failures=$((failures + 1))
  fi
}

check_scripts() {
  local script first_line
  shopt -s nullglob
  local scripts=(scripts/*.sh)
  if (( ${#scripts[@]} == 0 )); then
    echo "[FAIL] No shell scripts found in scripts/"
    failures=$((failures + 1))
    return
  fi
  for script in "${scripts[@]}"; do
    IFS= read -r first_line < "$script" || true
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang: $script"
      failures=$((failures + 1))
    fi
    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script"
      failures=$((failures + 1))
    fi
    if ! bash -n "$script"; then
      echo "[FAIL] Bash syntax check failed: $script"
      failures=$((failures + 1))
    fi
  done
}

check_secrets() {
  if grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    echo "[FAIL] Potential secret found in batches/ or scripts/"
    failures=$((failures + 1))
  fi
}

check_batches() {
  local file tx_id category status amount extra line_number
  shopt -s nullglob
  local csv_files=(batches/*.csv)
  if (( ${#csv_files[@]} == 0 )); then
    echo "[FAIL] No CSV batch files found in batches/"
    failures=$((failures + 1))
    return
  fi
  for file in "${csv_files[@]}"; do
    if [[ ! -s "$file" ]]; then
      echo "[FAIL] Batch is empty: $file"
      failures=$((failures + 1))
      continue
    fi
    line_number=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}${category:-}${status:-}${amount:-}${extra:-}" ]]; do
      line_number=$((line_number + 1))
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $file:$line_number must contain exactly 4 columns with non-empty ID and category"
        failures=$((failures + 1))
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $file:$line_number has invalid status: $status"
        failures=$((failures + 1))
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $file:$line_number has invalid amount: $amount"
        failures=$((failures + 1))
      elif (( 10#$amount <= 0 )); then
        echo "[FAIL] $file:$line_number amount must be positive: $amount"
        failures=$((failures + 1))
      fi
    done < "$file"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional report comparison failed"
    failures=$((failures + 1))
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
fi

echo "RESULT: $failures CHECK(S) FAILED!" >&2
exit 1
