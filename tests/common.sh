#!/bin/sh
# Shared helpers for Concerto test scripts.

set -eu

CONCERTO_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Choose a working TARGET_COMBO and compiler flags for the current host.
HOST_UNAME_S="$(uname -s)"
HOST_UNAME_M="$(uname -m)"

case "$HOST_UNAME_S" in
    Darwin)
        TEST_OS="DARWIN"
        TEST_CPU="x86_64"
        TEST_COMPILER="CLANG"
        TEST_CFLAGS="-arch x86_64 -Wno-missing-prototypes"
        TEST_CC="clang -arch x86_64"
        TEST_DSO_EXT=".dylib"
        ;;
    Linux)
        TEST_OS="LINUX"
        TEST_CPU="$HOST_UNAME_M"
        if command -v gcc >/dev/null 2>&1; then
            TEST_COMPILER="GCC"
            TEST_CC="gcc"
        else
            TEST_COMPILER="CLANG"
            TEST_CC="clang"
        fi
        TEST_CFLAGS=""
        TEST_DSO_EXT=".so"
        ;;
    *)
        TEST_OS="LINUX"
        TEST_CPU="x86_64"
        TEST_COMPILER="GCC"
        TEST_CFLAGS=""
        TEST_CC="cc"
        TEST_DSO_EXT=".so"
        ;;
esac

TEST_COMBO="PC:${TEST_OS}:${TEST_CPU}:0:release:${TEST_COMPILER}"
TEST_DEBUG_COMBO="PC:${TEST_OS}:${TEST_CPU}:0:debug:${TEST_COMPILER}"
TEST_OUT_REL="out/PC/${TEST_CPU}/${TEST_OS}/release"
TEST_DEBUG_OUT_REL="out/PC/${TEST_CPU}/${TEST_OS}/debug"

TEST_TMPDIR=""

setup_tmpdir() {
    TEST_TMPDIR="$(mktemp -d "${TMPDIR:-/tmp}/concerto-test.XXXXXX")"
    trap 'cleanup_tmpdir' EXIT INT TERM
}

cleanup_tmpdir() {
    if [ -n "${TEST_TMPDIR:-}" ] && [ -d "$TEST_TMPDIR" ]; then
        chmod -R u+w "$TEST_TMPDIR" 2>/dev/null || true
        rm -rf "$TEST_TMPDIR"
    fi
}

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

pass() {
    echo "PASS: $*"
}

assert_file() {
    [ -f "$1" ] || fail "Expected file to exist: $1"
}

assert_exec() {
    [ -x "$1" ] || fail "Expected executable file: $1"
}

assert_not_exists() {
    [ ! -e "$1" ] || fail "Expected path NOT to exist: $1"
}

assert_grep() {
    pattern="$1"
    file="$2"
    grep -q "$pattern" "$file" || fail "Expected pattern '$pattern' in $file"
}

assert_not_grep() {
    pattern="$1"
    file="$2"
    if grep -q "$pattern" "$file"; then
        fail "Did not expect pattern '$pattern' in $file"
    fi
}

assert_str_grep() {
    pattern="$1"
    str="$2"
    printf '%s\n' "$str" | grep "$pattern" >/dev/null 2>&1 || fail "Expected pattern '$pattern' in output"
}

assert_str_not_grep() {
    pattern="$1"
    str="$2"
    if printf '%s\n' "$str" | grep "$pattern" >/dev/null 2>&1; then
        fail "Did not expect pattern '$pattern' in output"
    fi
}
