#!/bin/sh
# Tests for per-module language standards (C_STD, CPP_STD) and per-language /
# per-compiler flags (CFLAGS, CXXFLAGS, AFLAGS, LDFLAGS, <COMPILER>_*) (issue #11).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_modern" \
         "$PROJ/source/02_defaults"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

# Module 1: mixed C11 + C++17 with C++-only flags and per-compiler flags
cat > "$PROJ/source/01_modern/mod1_c.c" << 'EOF'
#if !defined(__STDC_VERSION__) || __STDC_VERSION__ != 201112L
#error Expected C11 standard
#endif
#if defined(USING_CLANG_CXXFLAGS) || defined(USING_GCC_CXXFLAGS)
#error CXXFLAGS leaked into C compilation
#endif
#if defined(__clang__)
#  ifndef USING_CLANG_CFLAGS
#    error Expected CLANG_CFLAGS to be applied under CLANG
#  endif
#  ifdef USING_GCC_CFLAGS
#    error GCC_CFLAGS should not be applied under CLANG
#  endif
#elif defined(__GNUC__)
#  ifndef USING_GCC_CFLAGS
#    error Expected GCC_CFLAGS to be applied under GCC
#  endif
#  ifdef USING_CLANG_CFLAGS
#    error CLANG_CFLAGS should not be applied under GCC
#  endif
#endif

_Static_assert(sizeof(int) >= 4, "int must be at least 32 bits");

int mod1_c_val(void);
int mod1_c_val(void) { return 11; }
EOF

cat > "$PROJ/source/01_modern/mod1_cpp.cpp" << 'EOF'
#if !defined(__cplusplus) || __cplusplus < 201703L
#error Expected C++17 or newer standard
#endif
#ifdef __GXX_RTTI
#error Expected -fno-rtti from CXXFLAGS to disable RTTI
#endif
#if defined(__clang__)
#  ifndef USING_CLANG_CFLAGS
#    error Expected CLANG_CFLAGS to be applied to C++ under CLANG
#  endif
#  ifndef USING_CLANG_CXXFLAGS
#    error Expected CLANG_CXXFLAGS to be applied to C++ under CLANG
#  endif
#  if defined(USING_GCC_CFLAGS) || defined(USING_GCC_CXXFLAGS)
#    error GCC flags should not be applied under CLANG
#  endif
#elif defined(__GNUC__)
#  ifndef USING_GCC_CFLAGS
#    error Expected GCC_CFLAGS to be applied to C++ under GCC
#  endif
#  ifndef USING_GCC_CXXFLAGS
#    error Expected GCC_CXXFLAGS to be applied to C++ under GCC
#  endif
#  if defined(USING_CLANG_CFLAGS) || defined(USING_CLANG_CXXFLAGS)
#    error CLANG flags should not be applied under GCC
#  endif
#endif

struct Pair { int a; int b; };

extern "C" int mod1_c_val(void);
int mod1_cpp_val(void);
int mod1_cpp_val(void) {
    Pair p{17, 14};
    auto [x, y] = p;
    return x + y + mod1_c_val();
}
EOF

cat > "$PROJ/source/01_modern/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := modern
TARGETTYPE := library
CSOURCES := mod1_c.c
CPPSOURCES := mod1_cpp.cpp
C_STD := c11
CPP_STD := c++17
CFLAGS := $TEST_CFLAGS
CXXFLAGS += -fno-rtti
CLANG_CFLAGS += -DUSING_CLANG_CFLAGS -Wno-c++98-compat -Wno-c++14-compat -Wno-c++17-extensions -Wno-pre-c++17-compat -Wno-declaration-after-statement
CLANG_CXXFLAGS += -DUSING_CLANG_CXXFLAGS
GCC_CFLAGS += -DUSING_GCC_CFLAGS
GCC_CXXFLAGS += -DUSING_GCC_CXXFLAGS
CL_CFLAGS += /DUSING_CL_CFLAGS
AFLAGS += -DTEST_AFLAG
CLANG_AFLAGS += -DTEST_CLANG_AFLAG
GCC_AFLAGS += -DTEST_GCC_AFLAG
include \$(FINALE)
EOF

# Module 2: paired default module (must NOT inherit C_STD, CPP_STD, CXXFLAGS, or compiler flags)
cat > "$PROJ/source/02_defaults/mod2_c.c" << 'EOF'
#if !defined(__STDC_VERSION__) || __STDC_VERSION__ != 199901L
#error Expected default C99 standard (C_STD leaked from previous module)
#endif
#if defined(USING_CLANG_CFLAGS) || defined(USING_GCC_CFLAGS) || defined(USING_CLANG_CXXFLAGS) || defined(USING_GCC_CXXFLAGS)
#error Compiler flags leaked from previous module
#endif
#if defined(_XOPEN_SOURCE) || defined(_BSD_SOURCE) || defined(_GNU_SOURCE)
#error Feature-test macros must not be forcibly injected by target.mak
#endif
#ifdef __APPLE__
#include <string.h>
#endif

int mod2_c_val(void);
int mod2_c_val(void) {
#ifdef __APPLE__
    char buf[8];
    (void)strlcpy(buf, "ok", sizeof(buf));
#endif
    return 99;
}
EOF

cat > "$PROJ/source/02_defaults/mod2_cpp.cpp" << 'EOF'
#if !defined(__cplusplus) || __cplusplus != 201103L
#error Expected default C++11 standard (CPP_STD leaked from previous module)
#endif
#ifndef __GXX_RTTI
#error Expected default RTTI enabled (CXXFLAGS -fno-rtti leaked from previous module)
#endif
#if defined(USING_CLANG_CFLAGS) || defined(USING_GCC_CFLAGS) || defined(USING_CLANG_CXXFLAGS) || defined(USING_GCC_CXXFLAGS)
#error Compiler flags leaked from previous module
#endif

int mod2_cpp_val(void);
int mod2_cpp_val(void) { return 11; }
EOF

cat > "$PROJ/source/02_defaults/concerto.mak" << EOF
include \$(PRELUDE)
\$(foreach v,C_STD CPP_STD CXXFLAGS AFLAGS CLANG_CFLAGS CLANG_CXXFLAGS CLANG_AFLAGS GCC_CFLAGS GCC_CXXFLAGS GCC_AFLAGS CL_CFLAGS,\$(if \$(\$(v)),\$(error \$(v) leaked into 02_defaults: \$(\$(v)))))
TARGET := defaults
TARGETTYPE := library
CSOURCES := mod2_c.c
CPPSOURCES := mod2_cpp.cpp
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

cd "$PROJ"

# 1. Build both modules on the active host compiler (compile-time #if assertions verify actual flags/standards)
make NO_BANNER=1 build
assert_file "$TEST_OUT_REL/libmodern.a"
assert_file "$TEST_OUT_REL/libdefaults.a"
pass "standards_and_flags: mixed C11/C++17 + per-compiler flags compiled and isolated from paired C99/C++11 module"

# 2. Inspect vars across BOTH CLANG and GCC combos simultaneously (verifies multi-compiler scoping & cross-combo clearing)
MULTI_COMBOS="PC:${TEST_OS}:${TEST_CPU}:0:release:CLANG PC:${TEST_OS}:${TEST_CPU}:0:debug:GCC"
VARS_OUT="$(make NO_BANNER=1 vars HOST_CPU="$TEST_CPU" TARGET_COMBOS="$MULTI_COMBOS")"

# CLANG combo (release)
assert_str_grep "01_modern.*release_C_STD=c11$" "$VARS_OUT"
assert_str_grep "01_modern.*release_CPP_STD=c++17$" "$VARS_OUT"
assert_str_grep "01_modern.*release_CFLAGS=.*-DUSING_CLANG_CFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*release_CFLAGS=.*-DUSING_GCC_CFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*release_CFLAGS=.*-fno-rtti" "$VARS_OUT"
assert_str_grep "01_modern.*release_CXXFLAGS=.*-fno-rtti" "$VARS_OUT"
assert_str_grep "01_modern.*release_CXXFLAGS=.*-DUSING_CLANG_CXXFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*release_CXXFLAGS=.*-DUSING_GCC_CXXFLAGS" "$VARS_OUT"

assert_str_grep "02_defaults.*release_C_STD=c99$" "$VARS_OUT"
assert_str_grep "02_defaults.*release_CPP_STD=c++11$" "$VARS_OUT"
assert_str_not_grep "02_defaults.*release_CFLAGS=.*-DUSING_" "$VARS_OUT"
assert_str_not_grep "02_defaults.*release_CXXFLAGS=.*-fno-rtti" "$VARS_OUT"

# GCC combo (debug)
assert_str_grep "01_modern.*debug_C_STD=c11$" "$VARS_OUT"
assert_str_grep "01_modern.*debug_CPP_STD=c++17$" "$VARS_OUT"
assert_str_grep "01_modern.*debug_CFLAGS=.*-DUSING_GCC_CFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*debug_CFLAGS=.*-DUSING_CLANG_CFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*debug_CFLAGS=.*-fno-rtti" "$VARS_OUT"
assert_str_grep "01_modern.*debug_CXXFLAGS=.*-fno-rtti" "$VARS_OUT"
assert_str_grep "01_modern.*debug_CXXFLAGS=.*-DUSING_GCC_CXXFLAGS" "$VARS_OUT"
assert_str_not_grep "01_modern.*debug_CXXFLAGS=.*-DUSING_CLANG_CXXFLAGS" "$VARS_OUT"

assert_str_grep "02_defaults.*debug_C_STD=c99$" "$VARS_OUT"
assert_str_grep "02_defaults.*debug_CPP_STD=c++11$" "$VARS_OUT"
assert_str_not_grep "02_defaults.*debug_CFLAGS=.*-DUSING_" "$VARS_OUT"
assert_str_not_grep "02_defaults.*debug_CXXFLAGS=.*-fno-rtti" "$VARS_OUT"
pass "standards_and_flags: multi-compiler (CLANG + GCC) combos apply only matching compiler flags and clear cleanly"

# 3. Verify target.mak does NOT inject _XOPEN_SOURCE / _BSD_SOURCE / _GNU_SOURCE on LINUX, DARWIN, or CYGWIN
OS_COMBOS="PC:LINUX:${TEST_CPU}:0:release:GCC PC:DARWIN:${TEST_CPU}:0:release:CLANG PC:CYGWIN:${TEST_CPU}:0:release:GCC"
OS_VARS="$(make NO_BANNER=1 vars HOST_CPU="$TEST_CPU" TARGET_COMBOS="$OS_COMBOS")"
assert_str_not_grep "_XOPEN_SOURCE" "$OS_VARS"
assert_str_not_grep "_BSD_SOURCE" "$OS_VARS"
assert_str_not_grep "_GNU_SOURCE" "$OS_VARS"
pass "standards_and_flags: target.mak does not force _XOPEN_SOURCE/_BSD_SOURCE/_GNU_SOURCE on LINUX, DARWIN, or CYGWIN"
