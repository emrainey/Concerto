#!/bin/sh
# Run all Concerto test suites.

set -eu

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
FAILED=0
PASSED=0

for script in "$TESTS_DIR"/test_*.sh; do
    name="$(basename "$script")"
    echo "========================================"
    echo "Running $name"
    echo "========================================"
    if sh "$script"; then
        PASSED=$((PASSED + 1))
    else
        echo "FAILED: $name" >&2
        FAILED=$((FAILED + 1))
    fi
done

echo "========================================"
echo "Summary: $PASSED passed, $FAILED failed"
echo "========================================"

[ "$FAILED" -eq 0 ]
