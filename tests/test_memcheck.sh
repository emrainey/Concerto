#!/bin/sh
# Tests for TEST_RUNNER, make memcheck / valgrind, and SANITIZE=... (issue #14).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_helper" \
         "$PROJ/source/02_good_test" \
         "$PROJ/source/03_ub_test"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/helper.h" << 'EOF'
#ifndef HELPER_H
#define HELPER_H
int helper_add(int a, int b);
#endif
EOF

cat > "$PROJ/source/01_helper/helper.c" << 'EOF'
#include "helper.h"
int helper_add(int a, int b) { return a + b; }
EOF

cat > "$PROJ/source/01_helper/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := helper
TARGETTYPE := dsmo
CSOURCES := helper.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/02_good_test/main.c" << 'EOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "helper.h"

int main(int argc, char **argv) {
    char *buf = (char *)malloc(16);
    if (!buf) return 1;
    strcpy(buf, "ok");
    printf("good_test:%s:%d:%d\n", buf, helper_add(20, 22), argc);
    free(buf);
    return 0;
}
EOF

# Note: TESTPATH intentionally omitted to verify default '.'
cat > "$PROJ/source/02_good_test/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := good_test
TARGETTYPE := exe
CSOURCES := main.c
SHARED_LIBS := helper
TESTPRGM := good_test
TESTOPTS := --arg1
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/03_ub_test/ub.c" << 'EOF'
#include <limits.h>
#include <stdio.h>

static int trigger_overflow(int x) { return x + 1; }

int main(void) {
    volatile int max = INT_MAX;
    printf("val=%d\n", trigger_overflow(max));
    return 0;
}
EOF

cat > "$PROJ/source/03_ub_test/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := ub_test
TARGETTYPE := exe
CSOURCES := ub.c
CFLAGS := $TEST_CFLAGS
CLANG_CFLAGS += -fno-sanitize-recover=undefined
GCC_CFLAGS += -fno-sanitize-recover=undefined
include \$(FINALE)
EOF

# Fake runner wrapper to verify TEST_RUNNER / MEMCHECK plumbing portably
cat > "$PROJ/fake_runner.sh" << 'EOF'
#!/bin/sh
echo "WRAPPER_RAN:$1:$2"
exec "$@"
EOF
chmod +x "$PROJ/fake_runner.sh"

cd "$PROJ"
OUT="$TEST_OUT_REL"

# 1. Normal make test (verifies default TESTPATH='.' and DYLD/LD_LIBRARY_PATH)
TEST_OUT="$(make NO_BANNER=1 test)"
assert_str_grep "good_test:ok:42:2" "$TEST_OUT"
pass "memcheck: make test runs native binary with shared lib and default TESTPATH"

# 2. make test with TEST_RUNNER
RUNNER_OUT="$(make NO_BANNER=1 test TEST_RUNNER="$PROJ/fake_runner.sh")"
assert_str_grep "WRAPPER_RAN:.*/good_test:--arg1" "$RUNNER_OUT"
assert_str_grep "good_test:ok:42:2" "$RUNNER_OUT"
pass "memcheck: TEST_RUNNER wraps test execution and preserves TESTOPTS"

# 3. make memcheck and make valgrind alias with custom MEMCHECK
MC_OUT="$(make NO_BANNER=1 memcheck MEMCHECK="$PROJ/fake_runner.sh")"
assert_str_grep "WRAPPER_RAN:.*/good_test:--arg1" "$MC_OUT"
assert_str_grep "good_test:ok:42:2" "$MC_OUT"
VG_OUT="$(make NO_BANNER=1 valgrind MEMCHECK="$PROJ/fake_runner.sh")"
assert_str_grep "WRAPPER_RAN:.*/good_test:--arg1" "$VG_OUT"
pass "memcheck: make memcheck and make valgrind invoke MEMCHECK wrapper"

# 4. Orthogonal SANITIZE=address,undefined builds into separate out dir (does not clobber release/)
make NO_BANNER=1 build SANITIZE=address,undefined
assert_file "${OUT}_address_undefined/libhelper${TEST_DSO_EXT}"
assert_exec "${OUT}_address_undefined/good_test"
assert_file "${OUT}/good_test"
pass "memcheck: SANITIZE=address,undefined builds DSO and exe into isolated output dir"

# 5. Live UBSan run passes on clean binary and fails on undefined behavior binary
UB_GOOD="$(make NO_BANNER=1 test SANITIZE=undefined)"
assert_str_grep "good_test:ok:42:2" "$UB_GOOD"
make NO_BANNER=1 ub_test SANITIZE=undefined
if "${OUT}_undefined/ub_test" > "$PROJ/ub_err.txt" 2>&1; then
    fail "Expected UBSan-instrumented ub_test to fail on signed integer overflow"
fi
assert_grep "signed integer overflow" "$PROJ/ub_err.txt"
pass "memcheck: SANITIZE=undefined passes clean code and catches real UB at runtime"
