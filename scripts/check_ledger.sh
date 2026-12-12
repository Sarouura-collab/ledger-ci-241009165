#!/usr/bin/env bash
set -u

failures=0

fail() { echo "[FAIL] $1" >&2; failures=$((failures + 1)); }

check_structure() {
  local d
  for d in batches scripts tests/sample_batches; do
    [ -d "$d" ] || fail "missing directory: $d"
  done
  [ -f tests/expected_output.txt ] || fail "missing file: tests/expected_output.txt"
}

check_scripts() {
  local s first sh
  for s in scripts/generate_ledger.sh scripts/check_ledger.sh; do
    if [ ! -f "$s" ]; then fail "missing script: $s"; continue; fi
    IFS= read -r first < "$s"
    case "$first" in
      '#!/usr/bin/env bash'|'#!/bin/bash') ;;
      *) fail "bad shebang in $s: $first" ;;
    esac
    [ -x "$s" ] || fail "script is not executable: $s"
  done
  for sh in $(find scripts -type f -name '*.sh' 2>/dev/null); do
    bash -n "$sh" 2>/dev/null || fail "syntax error in $sh"
  done
}

check_secrets() {
  local m f
  for m in "CARD_NUMBER=" "CVV=" "SECRET_KEY="; do
    for f in $(find batches scripts -type f 2>/dev/null); do
      [ "$f" = "scripts/check_ledger.sh" ] && continue
      grep -q -F -- "$m" "$f" 2>/dev/null && fail "forbidden marker '$m' found in $f"
    done
  done
}

check_data() {
  local f line n commas tx catg st amt
  local files=()
  for f in batches/*.csv; do [ -e "$f" ] && files+=("$f"); done
  if [ "${#files[@]}" -eq 0 ]; then fail "no CSV files found in batches/"; return; fi
  for f in "${files[@]}"; do
    if [ ! -s "$f" ]; then fail "empty CSV file: $f"; continue; fi
    n=0
    while IFS= read -r line || [ -n "$line" ]; do
      n=$((n + 1))
      line="${line%$'\r'}"
      [ -z "$line" ] && continue
      commas="${line//[^,]/}"
      if [ "${#commas}" -ne 3 ]; then
        fail "$f line $n: expected 4 comma-separated fields"
        continue
      fi
      IFS=',' read -r tx catg st amt <<< "$line"
      [ -n "$tx" ] || fail "$f line $n: empty transaction ID"
      [ -n "$catg" ] || fail "$f line $n: empty category"
      case "$st" in
        APPROVED|DECLINED|FLAGGED) ;;
        *) fail "$f line $n: invalid status '$st'" ;;
      esac
      printf '%s' "$amt" | grep -q -E '^[0-9]+$' || fail "$f line $n: amount is not numeric '$amt'"
    done < "$f"
  done
}

check_functional() {
  local out
  [ -f tests/expected_output.txt ] || return
  [ -f scripts/generate_ledger.sh ] || return
  out="$(mktemp)"
  if ! bash scripts/generate_ledger.sh tests/sample_batches > "$out" 2>/dev/null; then
    fail "generate_ledger.sh failed on the sample batch"
    rm -f "$out"
    return
  fi
  if ! diff -u tests/expected_output.txt "$out" > /dev/null 2>&1; then
    fail "sample report does not match tests/expected_output.txt"
    diff -u tests/expected_output.txt "$out" >&2 || true
  fi
  rm -f "$out"
}

check_structure
check_scripts
check_secrets
check_data
check_functional

if [ "$failures" -eq 0 ]; then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
fi

echo "RESULT: $failures CHECK(S) FAILED!" >&2
exit 1
