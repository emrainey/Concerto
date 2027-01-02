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
         "$PROJ/source/04_app" \
         "$PROJ/source/05_cpp_exts/sub"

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

# 05_cpp_exts: verify file macros for .cpp, .cxx, .cc, .h, .hpp, .hh (issue #12)
cat > "$PROJ/source/05_cpp_exts/a.hpp" << 'EOF'
#pragma once
int cpp_a(void);
EOF
cat > "$PROJ/source/05_cpp_exts/b.hh" << 'EOF'
#pragma once
int cpp_b(void);
EOF
cat > "$PROJ/source/05_cpp_exts/sub/c.h" << 'EOF'
#pragma once
int cpp_c(void);
EOF
cat > "$PROJ/source/05_cpp_exts/a.cpp" << 'EOF'
#include "a.hpp"
int cpp_a(void) { return 1; }
EOF
cat > "$PROJ/source/05_cpp_exts/b.cxx" << 'EOF'
#include "b.hh"
int cpp_b(void) { return 2; }
EOF
cat > "$PROJ/source/05_cpp_exts/sub/c.cc" << 'EOF'
#include "sub/c.h"
int cpp_c(void) { return 3; }
EOF
cat > "$PROJ/source/05_cpp_exts/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := cppexts
TARGETTYPE := library
CPPSOURCES := \$(call all-cpp-files)
_CHK_CXX := \$(strip \$(call all-cxx-files))
_CHK_CC  := \$(strip \$(call all-cc-files))
_CHK_H   := \$(sort \$(call all-h-files))
_CHK_HPP := \$(strip \$(call all-hpp-files))
_CHK_HH  := \$(strip \$(call all-hh-files))
_CHK_IN  := \$(sort \$(call all-cpp-files-in,\$(SDIR)))
_CHK_HIN := \$(sort \$(call all-h-files-in,\$(SDIR)))
_CHK_UND := \$(strip \$(call all-cpp-files-under,sub))
_CHK_HUND := \$(strip \$(call all-h-files-under,sub))
ifneq (\$(_CHK_CXX),b.cxx)
\$(error Expected all-cxx-files=b.cxx, got \$(_CHK_CXX))
endif
ifneq (\$(_CHK_CC),sub/c.cc)
\$(error Expected all-cc-files=sub/c.cc, got \$(_CHK_CC))
endif
ifneq (\$(_CHK_H),a.hpp b.hh sub/c.h)
\$(error Expected all-h-files='a.hpp b.hh sub/c.h', got '\$(_CHK_H)')
endif
ifneq (\$(_CHK_HPP),a.hpp)
\$(error Expected all-hpp-files=a.hpp, got \$(_CHK_HPP))
endif
ifneq (\$(_CHK_HH),b.hh)
\$(error Expected all-hh-files=b.hh, got \$(_CHK_HH))
endif
ifneq (\$(_CHK_IN),a.cpp b.cxx)
\$(error Expected all-cpp-files-in='a.cpp b.cxx', got '\$(_CHK_IN)')
endif
ifneq (\$(_CHK_HIN),a.hpp b.hh)
\$(error Expected all-h-files-in='a.hpp b.hh', got '\$(_CHK_HIN)')
endif
ifneq (\$(_CHK_UND),sub/c.cc)
\$(error Expected all-cpp-files-under=sub/c.cc, got \$(_CHK_UND))
endif
ifneq (\$(_CHK_HUND),sub/c.h)
\$(error Expected all-h-files-under=sub/c.h, got \$(_CHK_HUND))
endif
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
assert_file "$OUT/libcppexts.a"
nm "$OUT/libcppexts.a" | grep -q "cpp_a" || fail "Expected cpp_a in libcppexts.a"
nm "$OUT/libcppexts.a" | grep -q "cpp_b" || fail "Expected cpp_b in libcppexts.a"
nm "$OUT/libcppexts.a" | grep -q "cpp_c" || fail "Expected cpp_c in libcppexts.a"
pass "core: full build with static, transitive static, shared libs, and .cpp/.cxx/.cc/.hpp/.hh macros"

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
