#!/bin/sh
# Tests for COVERAGE=1, make coverage, and make clean_coverage (issue #15).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_mathlib" \
         "$PROJ/source/02_dynlib" \
         "$PROJ/source/03_runner"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/mathlib.h" << 'EOF'
#ifndef MATHLIB_H
#define MATHLIB_H
int math_choose(int x);
int dyn_double(int x);
#endif
EOF

cat > "$PROJ/source/01_mathlib/mathlib.c" << 'EOF'
#include "mathlib.h"

int math_choose(int x) {
    if (x > 0) {
        return x + 10;
    }
    return -x;
}
EOF

cat > "$PROJ/source/01_mathlib/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := mathlib
TARGETTYPE := library
CSOURCES := mathlib.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/02_dynlib/dynlib.c" << 'EOF'
#include "mathlib.h"

int dyn_double(int x) {
    return x * 2;
}
EOF

cat > "$PROJ/source/02_dynlib/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := dynlib
TARGETTYPE := dsmo
CSOURCES := dynlib.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/03_runner/main.c" << 'EOF'
#include <stdio.h>
#include "mathlib.h"

int main(void) {
    int v = dyn_double(math_choose(11));
    printf("cov_result=%d\n", v);
    return v == 42 ? 0 : 1;
}
EOF

cat > "$PROJ/source/03_runner/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := runner
TARGETTYPE := exe
CSOURCES := main.c
STATIC_LIBS := mathlib
SHARED_LIBS := dynlib
TESTPRGM := runner
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cd "$PROJ"
OUT="$TEST_OUT_REL"
COV_OUT="${OUT}_cov"

# 1. Normal build stays in release/ (no .gcno files)
make NO_BANNER=1 build
assert_exec "$OUT/runner"
assert_not_exists "$OUT/module/source.01_mathlib/mathlib.gcno"
pass "coverage: normal build has no coverage instrumentation"

# 2. make coverage auto-enables COVERAGE=1, isolates into release_cov/, runs tests, and creates .gcov reports
COV_LOG="$(make NO_BANNER=1 coverage)"
assert_str_grep "cov_result=42" "$COV_LOG"
assert_file "$COV_OUT/module/source.01_mathlib/mathlib.gcno"
assert_file "$COV_OUT/module/source.01_mathlib/mathlib.gcda"
assert_file "$COV_OUT/module/source.02_dynlib/dynlib.gcno"
assert_file "$COV_OUT/module/source.02_dynlib/dynlib.gcda"
assert_file "$COV_OUT/module/source.03_runner/main.gcno"
assert_file "$COV_OUT/module/source.03_runner/main.gcda"
assert_file "$COV_OUT/coverage/source.01_mathlib/mathlib.c.gcov"
assert_file "$COV_OUT/coverage/source.02_dynlib/dynlib.c.gcov"
assert_file "$COV_OUT/coverage/source.03_runner/main.c.gcov"
assert_grep "math_choose" "$COV_OUT/coverage/source.01_mathlib/mathlib.c.gcov"
assert_grep "#####:" "$COV_OUT/coverage/source.01_mathlib/mathlib.c.gcov"
assert_str_grep "Lines executed:" "$COV_LOG"
# Verify normal release build was untouched
assert_exec "$OUT/runner"
pass "coverage: make coverage builds library/dsmo/exe with --coverage, runs tests, and generates gcov reports"

# 3. make clean_coverage removes generated coverage report directories
make NO_BANNER=1 clean_coverage
assert_not_exists "$COV_OUT/coverage/source.01_mathlib"
assert_not_exists "$COV_OUT/coverage/source.02_dynlib"
assert_not_exists "$COV_OUT/coverage/source.03_runner"
pass "coverage: make clean_coverage cleans generated coverage reports"

# 4. make clean COVERAGE=1 removes instrumented objects, .gcno/.gcda, and targets
make NO_BANNER=1 clean COVERAGE=1
assert_not_exists "$COV_OUT/runner"
assert_not_exists "$COV_OUT/module/source.01_mathlib"
assert_exec "$OUT/runner"
pass "coverage: make clean COVERAGE=1 cleans coverage artifacts without touching normal build"
