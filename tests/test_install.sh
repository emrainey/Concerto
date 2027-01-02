#!/bin/sh
# Copyright (C) 2027 Erik Rainey
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Tests configurable install locations:
# - PREFIX (including ~/... expansion such as ~/.local)
# - DESTDIR staging with relative DSO symlinks
# - Individual INSTALL_BIN / INSTALL_LIB / INSTALL_INC overrides (CLI and environment.mak)
# - Per-module INSTALL_PATH on exe, dsmo, and prebuilt (with non-leaking verification)
# - Multi-combo OS default isolation (Linux /usr vs Darwin /usr/local)

set -eu
. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"
FAKE_HOME="$PROJ/fake_home"
mkdir -p "$FAKE_HOME"
mkdir -p "$PROJ/include" \
         "$PROJ/source/01_dso" \
         "$PROJ/source/02_app" \
         "$PROJ/source/03_custom_exe" \
         "$PROJ/source/04_plain_exe" \
         "$PROJ/source/05_prebuilt"

cat > "$PROJ/Makefile" <<EOF
CONCERTO_ROOT := $CONCERTO_DIR
TARGET_COMBOS := $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/greeter.h" <<'EOF'
#ifndef GREETER_H
#define GREETER_H
int greet_value(int x);
#endif
EOF

# 01_dso: shared library
cat > "$PROJ/source/01_dso/greeter.c" <<'EOF'
#include "greeter.h"
int greet_value(int x) { return x * 3 + 1; }
EOF

cat > "$PROJ/source/01_dso/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := greeter
TARGETTYPE := dsmo
VERSION := 1.2
CSOURCES := greeter.c
IDIRS += $(HOST_ROOT)/include
include $(FINALE)
EOF

# 02_app: executable linking shared library
cat > "$PROJ/source/02_app/main.c" <<'EOF'
#include <stdio.h>
#include "greeter.h"
int main(void) {
    printf("greet=%d\n", greet_value(7));
    return greet_value(7) == 22 ? 0 : 1;
}
EOF

cat > "$PROJ/source/02_app/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := greet_app
TARGETTYPE := exe
CSOURCES := main.c
IDIRS += $(HOST_ROOT)/include
SHARED_LIBS := greeter
include $(FINALE)
EOF

# 03_custom_exe: executable with per-module INSTALL_PATH using ~/
cat > "$PROJ/source/03_custom_exe/helper.c" <<'EOF'
#include <stdio.h>
int main(void) { puts("helper-ok"); return 0; }
EOF

cat > "$PROJ/source/03_custom_exe/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := custom_helper
TARGETTYPE := exe
CSOURCES := helper.c
INSTALL_PATH := ~/.local/libexec/custom_tools/
include $(FINALE)
EOF

# 04_plain_exe: paired executable verifying INSTALL_PATH does not leak from 03_custom_exe
cat > "$PROJ/source/04_plain_exe/plain.c" <<'EOF'
#include <stdio.h>
int main(void) { puts("plain-ok"); return 0; }
EOF

cat > "$PROJ/source/04_plain_exe/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := plain_tool
TARGETTYPE := exe
CSOURCES := plain.c
include $(FINALE)
EOF

# 05_prebuilt: prebuilt resource
printf 'data-v1\n' > "$PROJ/source/05_prebuilt/sample.dat"
cat > "$PROJ/source/05_prebuilt/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := sample_res
TARGETTYPE := prebuilt
PREBUILT := sample.dat
include $(FINALE)
EOF

cd "$PROJ"

# ---------------------------------------------------------------------------
# 1. Default install paths per OS (no PREFIX set) & multi-combo isolation
# ---------------------------------------------------------------------------
VARS_MULTI="$(make NO_BANNER=1 vars \
    TARGET_COMBOS="PC:LINUX:${TEST_CPU}:1:release:GCC PC:DARWIN:${TEST_CPU}:1:release:CLANG")"
assert_str_grep "02_app\.PC\.LINUX\.${TEST_CPU}\.release_INSTALL_BIN=/usr/bin" "$VARS_MULTI"
assert_str_grep "02_app\.PC\.LINUX\.${TEST_CPU}\.release_INSTALL_LIB=/usr/lib" "$VARS_MULTI"
assert_str_grep "02_app\.PC\.LINUX\.${TEST_CPU}\.release_INSTALL_INC=/usr/include" "$VARS_MULTI"
assert_str_grep "02_app\.PC\.DARWIN\.${TEST_CPU}\.release_INSTALL_BIN=/usr/local/bin" "$VARS_MULTI"
assert_str_grep "02_app\.PC\.DARWIN\.${TEST_CPU}\.release_INSTALL_LIB=/usr/local/lib" "$VARS_MULTI"
assert_str_grep "02_app\.PC\.DARWIN\.${TEST_CPU}\.release_INSTALL_INC=/usr/local/include" "$VARS_MULTI"
pass "install: default OS prefixes (/usr on Linux, /usr/local on Darwin) isolated across combos"

# ---------------------------------------------------------------------------
# 2. Install & uninstall into ~/.local via PREFIX=~/.local (quoted so Make expands ~)
# ---------------------------------------------------------------------------
HOME="$FAKE_HOME" make NO_BANNER=1 install 'PREFIX=~/.local/'

assert_exec "$FAKE_HOME/.local/bin/greet_app"
assert_exec "$FAKE_HOME/.local/bin/plain_tool"
assert_file "$FAKE_HOME/.local/bin/sample_res.dat"
assert_file "$FAKE_HOME/.local/lib/libgreeter${TEST_DSO_EXT}.1.2"
assert_file "$FAKE_HOME/.local/lib/libgreeter${TEST_DSO_EXT}"
assert_exec "$FAKE_HOME/.local/libexec/custom_tools/custom_helper"
assert_not_exists "$FAKE_HOME/.local/libexec/custom_tools/plain_tool"

# Verify DSO symlink is relative (points to libgreeter.<ext>.1.2, not an absolute path)
LINK_TARGET="$(readlink "$FAKE_HOME/.local/lib/libgreeter${TEST_DSO_EXT}")"
if [ "$LINK_TARGET" != "libgreeter${TEST_DSO_EXT}.1.2" ]; then
    fail "expected relative DSO symlink 'libgreeter${TEST_DSO_EXT}.1.2', got '$LINK_TARGET'"
fi

# Verify installed executable runs against the installed shared library
if [ "$TEST_OS" = "DARWIN" ]; then
    RUN_OUT="$(DYLD_LIBRARY_PATH="$FAKE_HOME/.local/lib" "$FAKE_HOME/.local/bin/greet_app")"
else
    RUN_OUT="$(LD_LIBRARY_PATH="$FAKE_HOME/.local/lib" "$FAKE_HOME/.local/bin/greet_app")"
fi
assert_str_grep "greet=22" "$RUN_OUT"
assert_str_grep "helper-ok" "$("$FAKE_HOME/.local/libexec/custom_tools/custom_helper")"

HOME="$FAKE_HOME" make NO_BANNER=1 uninstall 'PREFIX=~/.local'
assert_not_exists "$FAKE_HOME/.local/bin/greet_app"
assert_not_exists "$FAKE_HOME/.local/bin/plain_tool"
assert_not_exists "$FAKE_HOME/.local/bin/sample_res.dat"
assert_not_exists "$FAKE_HOME/.local/lib/libgreeter${TEST_DSO_EXT}.1.2"
assert_not_exists "$FAKE_HOME/.local/lib/libgreeter${TEST_DSO_EXT}"
assert_not_exists "$FAKE_HOME/.local/libexec/custom_tools/custom_helper"
pass "install: PREFIX=~/.local expands tilde, creates dirs, installs/runs/uninstalls exe, dsmo, prebuilt, and INSTALL_PATH"

# ---------------------------------------------------------------------------
# 3. DESTDIR staging with PREFIX=/usr/local
# ---------------------------------------------------------------------------
STAGE="$PROJ/stage"
HOME="$FAKE_HOME" make NO_BANNER=1 install DESTDIR="$STAGE/" PREFIX="/usr/local"

assert_exec "$STAGE/usr/local/bin/greet_app"
assert_exec "$STAGE/usr/local/bin/plain_tool"
assert_file "$STAGE/usr/local/bin/sample_res.dat"
assert_file "$STAGE/usr/local/lib/libgreeter${TEST_DSO_EXT}.1.2"
assert_file "$STAGE/usr/local/lib/libgreeter${TEST_DSO_EXT}"
assert_exec "$STAGE$FAKE_HOME/.local/libexec/custom_tools/custom_helper"

STAGE_LINK="$(readlink "$STAGE/usr/local/lib/libgreeter${TEST_DSO_EXT}")"
if [ "$STAGE_LINK" != "libgreeter${TEST_DSO_EXT}.1.2" ]; then
    fail "expected relative staged DSO symlink 'libgreeter${TEST_DSO_EXT}.1.2', got '$STAGE_LINK'"
fi

HOME="$FAKE_HOME" make NO_BANNER=1 uninstall DESTDIR="$STAGE" PREFIX="/usr/local"
assert_not_exists "$STAGE/usr/local/bin/greet_app"
assert_not_exists "$STAGE/usr/local/lib/libgreeter${TEST_DSO_EXT}.1.2"
assert_not_exists "$STAGE/usr/local/lib/libgreeter${TEST_DSO_EXT}"
assert_not_exists "$STAGE$FAKE_HOME/.local/libexec/custom_tools/custom_helper"
pass "install: DESTDIR staging works with PREFIX, relative DSO symlinks, and INSTALL_PATH"

# ---------------------------------------------------------------------------
# 4. environment.mak overrides (not clobbered by target.mak) + CLI precedence
# ---------------------------------------------------------------------------
cat > "$PROJ/environment.mak" <<'EOF'
PREFIX := ~/.env_local
INSTALL_LIB := ~/.env_local/lib64
EOF

VARS_ENV="$(HOME="$FAKE_HOME" make NO_BANNER=1 vars)"
assert_str_grep "02_app.*_INSTALL_BIN=$FAKE_HOME/.env_local/bin" "$VARS_ENV"
assert_str_grep "02_app.*_INSTALL_LIB=$FAKE_HOME/.env_local/lib64" "$VARS_ENV"
assert_str_grep "02_app.*_INSTALL_INC=$FAKE_HOME/.env_local/include" "$VARS_ENV"

# CLI PREFIX and INSTALL_LIB override environment.mak
VARS_CLI="$(HOME="$FAKE_HOME" make NO_BANNER=1 vars PREFIX="$PROJ/cli_prefix" INSTALL_LIB="$PROJ/cli_lib")"
assert_str_grep "02_app.*_INSTALL_BIN=$PROJ/cli_prefix/bin" "$VARS_CLI"
assert_str_grep "02_app.*_INSTALL_LIB=$PROJ/cli_lib" "$VARS_CLI"
assert_str_grep "02_app.*_INSTALL_INC=$PROJ/cli_prefix/include" "$VARS_CLI"

HOME="$FAKE_HOME" make NO_BANNER=1 install
assert_exec "$FAKE_HOME/.env_local/bin/greet_app"
assert_file "$FAKE_HOME/.env_local/lib64/libgreeter${TEST_DSO_EXT}.1.2"
assert_file "$FAKE_HOME/.env_local/lib64/libgreeter${TEST_DSO_EXT}"
HOME="$FAKE_HOME" make NO_BANNER=1 uninstall
assert_not_exists "$FAKE_HOME/.env_local/bin/greet_app"
assert_not_exists "$FAKE_HOME/.env_local/lib64/libgreeter${TEST_DSO_EXT}"
pass "install: environment.mak PREFIX/INSTALL_LIB respected without clobbering and overridable on CLI"
