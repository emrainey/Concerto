#!/bin/sh
# Tests for TARGETTYPE := negative_compile (issue #16).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_neg_suite/sub" \
         "$PROJ/source/02_neg_moderr" \
         "$PROJ/source/03_neg_noerr" \
         "$PROJ/source/04_neg_skip"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

# Shared header with a C++ deleted copy constructor and static_assert guard
cat > "$PROJ/include/api.hpp" << 'EOF'
#pragma once

class NonCopyable {
public:
    NonCopyable() = default;
    NonCopyable(const NonCopyable&) = delete;
};

template <int N>
struct PowerOfTwo {
    static_assert((N > 0) && ((N & (N - 1)) == 0), "size must be power of two");
    int data[N];
};
EOF

# 1. Expected failure: deleted copy constructor with inline // expected-error:
cat > "$PROJ/source/01_neg_suite/deleted_copy.cpp" << 'EOF'
// expected-error: deleted
#include "api.hpp"

void test_copy(void);
void test_copy(void) {
    NonCopyable a;
    NonCopyable b(a);
    (void)b;
}
EOF

# 2. Expected failure: C++ static_assert in a subdirectory
cat > "$PROJ/source/01_neg_suite/sub/bad_size.cpp" << 'EOF'
// expected-error: size must be power of two
#include "api.hpp"

PowerOfTwo<3> bad_buf;
EOF

# 3. Expected failure: C11 _Static_assert with C-style /* expected-error: ... */
cat > "$PROJ/source/01_neg_suite/bad_c11.c" << 'EOF'
/* expected-error: c11 invariant violated */
_Static_assert(0, "c11 invariant violated");
EOF

cat > "$PROJ/source/01_neg_suite/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := api_neg
TARGETTYPE := negative_compile
CSOURCES := bad_c11.c
CPPSOURCES := \$(call all-cpp-files)
C_STD := c11
CPP_STD := c++17
CFLAGS := $TEST_CFLAGS
CLANG_CFLAGS += -Wno-pre-c11-compat -Wno-missing-variable-declarations
include \$(FINALE)
EOF

# 4. Module-level EXPECTED_ERROR (paired with 03_neg_noerr to verify EXPECTED_ERROR clears!)
cat > "$PROJ/source/02_neg_moderr/mod_err.cpp" << 'EOF'
#include "api.hpp"
PowerOfTwo<5> bad5;
EOF
cat > "$PROJ/source/02_neg_moderr/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := moderr_neg
TARGETTYPE := negative_compile
CPPSOURCES := mod_err.cpp
CPP_STD := c++17
EXPECTED_ERROR := size must be power of two
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# 5. Paired second negative_compile module with NO EXPECTED_ERROR (must NOT inherit from 02!)
cat > "$PROJ/source/03_neg_noerr/other_err.c" << 'EOF'
#error intentional generic failure
EOF
cat > "$PROJ/source/03_neg_noerr/concerto.mak" << EOF
include \$(PRELUDE)
ifneq (\$(EXPECTED_ERROR),)
\$(error EXPECTED_ERROR leaked into 03_neg_noerr: \$(EXPECTED_ERROR))
endif
TARGET := noerr_neg
TARGETTYPE := negative_compile
CSOURCES := other_err.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# 6. SKIPBUILD=1 negative_compile module (would compile if not skipped!)
cat > "$PROJ/source/04_neg_skip/would_pass.c" << 'EOF'
int valid_fn(void);
int valid_fn(void) { return 0; }
EOF
cat > "$PROJ/source/04_neg_skip/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := skip_neg
TARGETTYPE := negative_compile
CSOURCES := would_pass.c
SKIPBUILD := 1
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cd "$PROJ"
OUT="$TEST_OUT_REL"

# 1. make test runs all non-skipped negative_compile modules and passes
TEST_OUT="$(make NO_BANNER=1 test)"
assert_str_grep "deleted_copy.cpp" "$TEST_OUT"
assert_str_grep "bad_size.cpp" "$TEST_OUT"
assert_str_grep "bad_c11.c" "$TEST_OUT"
assert_str_grep "mod_err.cpp" "$TEST_OUT"
assert_str_grep "other_err.c" "$TEST_OUT"
assert_file "$OUT/module/source.01_neg_suite/deleted_copy.neg_pass"
assert_file "$OUT/module/source.01_neg_suite/sub/bad_size.neg_pass"
assert_file "$OUT/module/source.01_neg_suite/bad_c11.neg_pass"
assert_file "$OUT/module/source.02_neg_moderr/mod_err.neg_pass"
assert_file "$OUT/module/source.03_neg_noerr/other_err.neg_pass"
assert_not_exists "$OUT/module/source.04_neg_skip/would_pass.neg_pass"
pass "negative_compile: expected compile failures with inline and module-level patterns pass via make test"

# 2. Incremental make test skips already-passing stamp files
SECOND="$(make NO_BANNER=1 test)"
assert_str_not_grep "Checking expected compile failure" "$SECOND"
pass "negative_compile: incremental make test skips unchanged passing tests"

# 3. make clean removes stamp/err files, and make <TARGET> runs a single suite
make NO_BANNER=1 clean
assert_not_exists "$OUT/module/source.01_neg_suite/deleted_copy.neg_pass"
make NO_BANNER=1 api_neg
assert_file "$OUT/module/source.01_neg_suite/deleted_copy.neg_pass"
assert_not_exists "$OUT/module/source.02_neg_moderr/mod_err.neg_pass"
pass "negative_compile: make clean and single-target make <TARGET> work"

# 4. Unexpected compile SUCCESS must FAIL
mkdir -p "$PROJ/source/05_unexpected_pass"
cat > "$PROJ/source/05_unexpected_pass/ok.cpp" << 'EOF'
// expected-error: size must be power of two
#include "api.hpp"
PowerOfTwo<4> valid_buf;
EOF
cat > "$PROJ/source/05_unexpected_pass/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := bad_neg_pass
TARGETTYPE := negative_compile
CPPSOURCES := ok.cpp
CPP_STD := c++17
CFLAGS := $TEST_CFLAGS
CLANG_CFLAGS += -Wno-missing-variable-declarations
include \$(FINALE)
EOF
if make NO_BANNER=1 bad_neg_pass > "$PROJ/unexpected_pass.txt" 2>&1; then
    fail "Expected negative_compile to FAIL when source compiles successfully"
fi
assert_grep "Expected compile failure" "$PROJ/unexpected_pass.txt"
assert_not_exists "$OUT/module/source.05_unexpected_pass/ok.neg_pass"
rm -rf "$PROJ/source/05_unexpected_pass"
pass "negative_compile: unexpectedly compiling code fails the negative test"

# 5. Failing for the WRONG error message must FAIL
mkdir -p "$PROJ/source/06_wrong_error"
cat > "$PROJ/source/06_wrong_error/typo.cpp" << 'EOF'
// expected-error: size must be power of two
#include "nonexistent_header_xyz.hpp"
EOF
cat > "$PROJ/source/06_wrong_error/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := wrong_err_neg
TARGETTYPE := negative_compile
CPPSOURCES := typo.cpp
CPP_STD := c++17
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF
if make NO_BANNER=1 wrong_err_neg > "$PROJ/wrong_err.txt" 2>&1; then
    fail "Expected negative_compile to FAIL when compiler error does not match expected-error"
fi
assert_grep "expected-error pattern was not found" "$PROJ/wrong_err.txt"
assert_not_exists "$OUT/module/source.06_wrong_error/typo.neg_pass"
rm -rf "$PROJ/source/06_wrong_error"
pass "negative_compile: wrong compiler error fails instead of false-passing"
