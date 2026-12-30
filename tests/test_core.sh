#!/bin/sh
# Core Concerto build system tests (library, dsmo, exe, transitive static libs, clean, scrub).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_base" \
         "$PROJ/source/02_mid" \
         "$PROJ/source/03_dyn" \
         "$PROJ/source/04_app"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/calc.h" << 'EOF'
#ifndef CALC_H
#define CALC_H
int base_val(void);
int mid_add(int x);
int dyn_mul(int x, int y);
#endif
EOF

cat > "$PROJ/source/01_base/base.c" << 'EOF'
#include "calc.h"
int base_val(void) { return 20; }
EOF
cat > "$PROJ/source/01_base/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := base
TARGETTYPE := library
CSOURCES := base.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/02_mid/mid.c" << 'EOF'
#include "calc.h"
int mid_add(int x) { return base_val() + x; }
EOF
cat > "$PROJ/source/02_mid/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := mid
TARGETTYPE := library
CSOURCES := mid.c
STATIC_LIBS := base
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/03_dyn/dyn.c" << 'EOF'
#include "calc.h"
int dyn_mul(int x, int y) { return x * y; }
EOF
cat > "$PROJ/source/03_dyn/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := dyn
TARGETTYPE := dsmo
CSOURCES := dyn.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cat > "$PROJ/source/04_app/main.c" << 'EOF'
#include <stdio.h>
#include "calc.h"
int main(void) {
    int v = mid_add(1) * dyn_mul(1, 2);
    printf("result=%d\n", v);
    return v == 42 ? 0 : 1;
}
EOF
cat > "$PROJ/source/04_app/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := calcapp
TARGETTYPE := exe
CSOURCES := main.c
STATIC_LIBS := mid
SHARED_LIBS := dyn
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cd "$PROJ"
OUT="$TEST_OUT_REL"

# 1. make outputs
OUTPUTS="$(make NO_BANNER=1 outputs)"
assert_str_grep "$OUT/libbase.a" "$OUTPUTS"
assert_str_grep "$OUT/libmid.a" "$OUTPUTS"
assert_str_grep "$OUT/libdyn${TEST_DSO_EXT}" "$OUTPUTS"
assert_str_grep "$OUT/calcapp" "$OUTPUTS"
pass "core: make outputs lists library, dsmo, and exe targets"

# 2. make build (verifies transitive static lib dependency base <- mid <- calcapp)
make NO_BANNER=1 build
assert_file "$OUT/libbase.a"
assert_file "$OUT/libmid.a"
assert_file "$OUT/libdyn${TEST_DSO_EXT}"
assert_exec "$OUT/calcapp"
pass "core: full build with static, transitive static, and shared libs"

# 3. make clean & make scrub
make NO_BANNER=1 clean
assert_not_exists "$OUT/libbase.a"
assert_not_exists "$OUT/libmid.a"
assert_not_exists "$OUT/libdyn${TEST_DSO_EXT}"
assert_not_exists "$OUT/calcapp"
pass "core: make clean removes build targets"

make NO_BANNER=1 scrub
assert_not_exists "$PROJ/out"
pass "core: make scrub removes output directory"
