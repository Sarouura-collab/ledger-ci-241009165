#!/usr/bin/env bash
#
# Payment Ledger Audit Report generator.
# Usage: ./generate_ledger.sh [batches_directory]

set -u

MAINTAINER_ID="241009165"
HIGH_VALUE_LIMIT=750

BATCH_DIR="${1:-batches}"

if [ ! -d "$BATCH_DIR" ]; then
    echo "ERROR: batch directory not found: $BATCH_DIR" >&2
    exit 1
fi

shopt -s nullglob
csv_files=("$BATCH_DIR"/*.csv)
shopt -u nullglob

if [ "${#csv_files[@]}" -eq 0 ]; then
    echo "ERROR: no CSV files found in: $BATCH_DIR" >&2
    exit 1
fi

total_transactions=0
approved_volume=0
issue_count=0
high_value_count=0

declare -A cat_transactions=()
declare -A cat_approved=()
declare -A cat_issues=()

for file in "${csv_files[@]}"; do
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        [ -z "$line" ] && continue

        IFS=',' read -r tx_id category status amount <<< "$line"

        total_transactions=$((total_transactions + 1))
        cat_transactions["$category"]=$(( ${cat_transactions["$category"]:-0} + 1 ))

        if [ "$status" = "APPROVED" ]; then
            approved_volume=$((approved_volume + amount))
            cat_approved["$category"]=$(( ${cat_approved["$category"]:-0} + amount ))
        fi

        if [ "$status" = "FLAGGED" ] || [ "$status" = "DECLINED" ]; then
            issue_count=$((issue_count + 1))
            cat_issues["$category"]=$(( ${cat_issues["$category"]:-0} + 1 ))
        fi

        if [ "$amount" -gt "$HIGH_VALUE_LIMIT" ]; then
            high_value_count=$((high_value_count + 1))
        fi
    done < "$file"
done

echo "# Payment Ledger Audit Report"
echo "-Maintainer ID: $MAINTAINER_ID"
echo "-Total Transactions: $total_transactions"
echo "-Approved Volume: \$$approved_volume"
echo "-Flagged or Declined: $issue_count"
echo "-High-Value Transactions (>$HIGH_VALUE_LIMIT): $high_value_count"
echo ""
echo "## Breakdown by Category"

for category in $(printf '%s\n' "${!cat_transactions[@]}" | sort); do
    txns=${cat_transactions["$category"]}
    approved=${cat_approved["$category"]:-0}
    issues=${cat_issues["$category"]:-0}

    if [ "$issues" -gt 0 ]; then
        flag="[REVIEW]"
    else
        flag="[CLEAR]"
    fi

    echo "-$category: $txns transactions (\$$approved approved, $issues issues) $flag"
done
CARD_NUMBER=4111-2222-3333-4444
