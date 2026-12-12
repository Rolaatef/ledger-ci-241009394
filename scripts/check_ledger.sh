#!/bin/bash

set -e

echo "================================"
echo "Starting Ledger Quality Checks"
echo "================================"

# Phase 1: Structure Check
echo "[1/5] Checking project structure..."

required_files=(
    ".gitignore"
    ".github/workflows/ci.yml"
    "batches/batch1.csv"
    "batches/batch2.csv"
    "scripts/generate_ledger.sh"
    "scripts/check_ledger.sh"
    "tests/sample_batches/sample.csv"
    "tests/expected_output.txt"
)

for file in "${required_files[@]}"; do
    if [[ ! -f "$file" ]]; then
        echo "FAIL: Missing file: $file"
        exit 1
    fi
done

echo "PASS: Project structure is valid."

# Phase 2: Scripts Hygiene & Syntax
echo "[2/5] Checking scripts..."

for script in scripts/*.sh; do

    if [[ ! -x "$script" ]]; then
        echo "FAIL: Script is not executable: $script"
        exit 1
    fi

    if ! bash -n "$script"; then
        echo "FAIL: Syntax error in $script"
        exit 1
    fi

done

echo "PASS: Scripts hygiene and syntax are valid."


# Phase 3: Secret Scan
echo "[3/5] Scanning for secrets..."

if grep -RInE \
    --exclude-dir=.git \
    --exclude=check_ledger.sh \
    '(AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----)' \
    .; then

    echo "FAIL: Potential secret detected!"
    exit 1
fi

echo "PASS: No secrets detected."

# Phase 4: CSV Schema Validation
echo "[4/5] Validating CSV files..."

csv_files=(batches/*.csv tests/sample_batches/*.csv)

for file in "${csv_files[@]}"; do

    awk -F',' '
    NR == 1 {
        if ($1 != "TX_ID" || $2 != "CATEGORY" || $3 != "STATUS" || $4 != "AMOUNT" || NF != 4) {
            print "FAIL: Invalid CSV header"
            exit 1
        }
        next
    }

    NF != 4 {
        print "FAIL: Invalid number of columns at line " NR
        exit 1
    }

    $1 == "" || $2 == "" || $3 == "" || $4 == "" {
        print "FAIL: Empty field at line " NR
        exit 1
    }

    $3 != "APPROVED" && $3 != "FLAGGED" && $3 != "DECLINED" {
        print "FAIL: Invalid status at line " NR
        exit 1
    }

    $4 !~ /^[0-9]+$/ {
        print "FAIL: Invalid amount at line " NR
        exit 1
    }
    ' "$file" || exit 1

done

echo "PASS: CSV schema is valid."


# Phase 5: Functional Diff
echo "[5/5] Running functional test..."

bash scripts/generate_ledger.sh tests/sample_batches

if ! diff -u tests/expected_output.txt REPORT.md; then
    echo "FAIL: Generated report does not match expected output."
    exit 1
fi

echo "PASS: Functional test passed."

echo "================================"
echo "ALL CHECKS PASSED!"
echo "================================"
