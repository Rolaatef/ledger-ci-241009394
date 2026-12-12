#!/bin/bash
exec > >(tee REPORT.md) 2>&1

# High value transaction limit
HIGH_VALUE_LIMIT=700
MAINTAINER_ID="241009394"

# Get input directory (default: batches)
INPUT_DIR="${1:-batches}"

# Check that input directory exists
if [[ ! -d "$INPUT_DIR" ]]; then
    echo "Error: Directory not found: $INPUT_DIR" >&2
    exit 1
fi

shopt -s nullglob
files=("$INPUT_DIR"/*.csv)

if [[ ${#files[@]} -eq 0 ]]; then
    echo "Error: No CSV files found in $INPUT_DIR" >&2
    exit 1
fi

# Initialize counters
total=0
approved_volume=0
issues=0
high_value=0

declare -A category_count
declare -A category_approved
declare -A category_issues

# Read all CSV files
for file in "${files[@]}"; do
    while IFS=, read -r tx_id category status amount; do

        # Skip CSV header
        [[ "$tx_id" == "TX_ID" ]] && continue

        # Remove Windows carriage return if present
        amount="${amount//$'\r'/}"

        total=$((total + 1))

        if [[ "$status" == "APPROVED" ]]; then
            approved_volume=$((approved_volume + amount))
            category_approved["$category"]=$(( ${category_approved["$category"]:-0} + amount ))
        else
            category_approved["$category"]=${category_approved["$category"]:-0}
        fi

        category_count["$category"]=$(( ${category_count["$category"]:-0} + 1 ))

        if [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
            issues=$((issues + 1))
            category_issues["$category"]=$(( ${category_issues["$category"]:-0} + 1 ))
        else
            category_issues["$category"]=${category_issues["$category"]:-0}
        fi

        if (( amount > HIGH_VALUE_LIMIT )); then
            high_value=$((high_value + 1))
        fi

    done < "$file"
done

# Generate report
echo "Ledger Report"
echo "============="
echo "Maintainer ID: $MAINTAINER_ID"
echo "high_value_limit: $HIGH_VALUE_LIMIT"
echo "Total Transactions: $total"
echo "Approved Volume: \$$approved_volume"
echo "Flagged or Declined: $issues"
echo "High-Value Transactions (>$HIGH_VALUE_LIMIT): $high_value"
echo
echo "Category Summary:"

# Print categories in sorted order
while IFS= read -r category; do

    count=${category_count["$category"]}
    approved=${category_approved["$category"]:-0}
    category_issue=${category_issues["$category"]:-0}

    if (( category_issue > 0 )); then
        label="REVIEW"
    else
        label="CLEAR"
    fi

    echo "- $category: $count transactions (\$$approved approved, $category_issue issues) [$label]"

done < <(printf '%s\n' "${!category_count[@]}" | sort)
