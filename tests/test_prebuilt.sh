#!/bin/sh
# Tests for TARGETTYPE := prebuilt (issue #19).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_tool" \
         "$PROJ/source/02_sameext" \
         "$PROJ/source/03_notarget/sub" \
         "$PROJ/source/04_abspath" \
         "$PROJ/source/05_prelib" \
         "$PROJ/source/06_app" \
         "$PROJ/source/07_skip_with_val" \
         "$PROJ/source/08_skip_no_val" \
         "$PROJ/source/09_custom_install" \
         "$PROJ/source/10_readonly" \
         "$PROJ/external"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

# 01: prebuilt executable script (TARGET without extension) + TESTPRGM
printf '#!/bin/sh\necho "hello from mytool"\n' > "$PROJ/source/01_tool/mytool.sh"
chmod +x "$PROJ/source/01_tool/mytool.sh"
cat > "$PROJ/source/01_tool/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := mytool
TARGETTYPE := prebuilt
PREBUILT := mytool.sh
TESTPRGM := mytool.sh
TESTPATH := .
include $(FINALE)
EOF

# 02: TARGET already carries same extension as PREBUILT
printf 'bin-v1\n' > "$PROJ/source/02_sameext/foo.bin"
cat > "$PROJ/source/02_sameext/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := foo.bin
TARGETTYPE := prebuilt
PREBUILT := foo.bin
include $(FINALE)
EOF

# 03: TARGET omitted, PREBUILT in subdirectory
printf 'sub-data\n' > "$PROJ/source/03_notarget/sub/data.dat"
cat > "$PROJ/source/03_notarget/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGETTYPE := prebuilt
PREBUILT := sub/data.dat
include $(FINALE)
EOF

# 04: Absolute path PREBUILT
printf 'external-blob\n' > "$PROJ/external/ext.bin"
cat > "$PROJ/source/04_abspath/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := ext
TARGETTYPE := prebuilt
PREBUILT := $(HOST_ROOT)/external/ext.bin
include $(FINALE)
EOF

# 05: Real prebuilt static library (.a)
cat > "$PROJ/external/prelib.c" << 'EOF'
int prelib_add(int a, int b) { return a + b; }
EOF
$TEST_CC -c "$PROJ/external/prelib.c" -o "$PROJ/external/prelib.o"
ar rcs "$PROJ/source/05_prelib/libprelib.a" "$PROJ/external/prelib.o"
cat > "$PROJ/source/05_prelib/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := libprelib
TARGETTYPE := prebuilt
PREBUILT := libprelib.a
include $(FINALE)
EOF

# 06: Executable linking against the prebuilt static library
cat > "$PROJ/source/06_app/main.c" << 'EOF'
#include <stdio.h>
int prelib_add(int a, int b);
int main(void) {
    printf("sum=%d\n", prelib_add(19, 23));
    return prelib_add(19, 23) == 42 ? 0 : 1;
}
EOF
cat > "$PROJ/source/06_app/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := testapp
TARGETTYPE := exe
CSOURCES := main.c
STATIC_LIBS := prelib
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# 07: SKIPBUILD=1 with PREBUILT set
printf 'should-not-copy\n' > "$PROJ/source/07_skip_with_val/skip1.dat"
cat > "$PROJ/source/07_skip_with_val/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := skip1
TARGETTYPE := prebuilt
PREBUILT := skip1.dat
SKIPBUILD := 1
include $(FINALE)
EOF

# 08: SKIPBUILD=1 without PREBUILT set
cat > "$PROJ/source/08_skip_no_val/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := skip2
TARGETTYPE := prebuilt
SKIPBUILD := 1
include $(FINALE)
EOF

# 09: Custom INSTALL_PATH
printf 'custom-cfg\n' > "$PROJ/source/09_custom_install/mycfg.conf"
cat > "$PROJ/source/09_custom_install/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := mycfg
TARGETTYPE := prebuilt
PREBUILT := mycfg.conf
INSTALL_PATH := $(HOST_ROOT)/custom_inst
include $(FINALE)
EOF

# 10: Read-only prebuilt file (also verifies INSTALL_PATH does not leak from 09)
printf 'readonly-v1\n' > "$PROJ/source/10_readonly/ro.dat"
chmod 444 "$PROJ/source/10_readonly/ro.dat"
cat > "$PROJ/source/10_readonly/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := ro
TARGETTYPE := prebuilt
PREBUILT := ro.dat
include $(FINALE)
EOF

cd "$PROJ"
OUT="$TEST_OUT_REL"

# 1. Single-target build
make NO_BANNER=1 mytool
assert_exec "$OUT/mytool.sh"
assert_not_exists "$OUT/foo.bin"
pass "prebuilt: single-target build preserves executable bit"

# 2. make outputs
OUTPUTS="$(make NO_BANNER=1 outputs)"
assert_str_grep "$OUT/mytool.sh" "$OUTPUTS"
assert_str_grep "$OUT/foo.bin" "$OUTPUTS"
assert_str_grep "$OUT/data.dat" "$OUTPUTS"
assert_str_grep "$OUT/ext.bin" "$OUTPUTS"
assert_str_grep "$OUT/libprelib.a" "$OUTPUTS"
assert_str_grep "$OUT/mycfg.conf" "$OUTPUTS"
assert_str_grep "$OUT/ro.dat" "$OUTPUTS"
assert_str_not_grep "$OUT/skip1" "$OUTPUTS"
assert_str_not_grep "$OUT/skip2" "$OUTPUTS"
pass "prebuilt: make outputs accurate and excludes SKIPBUILD modules"

# 3. Full build including exe linked against prebuilt static library
make NO_BANNER=1 build
assert_file "$OUT/foo.bin"
assert_not_exists "$OUT/foo.bin.bin"
assert_file "$OUT/data.dat"
assert_file "$OUT/ext.bin"
assert_file "$OUT/libprelib.a"
assert_exec "$OUT/testapp"
assert_file "$OUT/mycfg.conf"
assert_file "$OUT/ro.dat"
assert_not_exists "$OUT/skip1.dat"
nm "$OUT/testapp" | grep -q "prelib_add" || fail "Expected prelib_add symbol in testapp"
pass "prebuilt: full build, path forms, and linking against prebuilt static lib"

# 4. make test on prebuilt executable
TEST_OUT="$(make NO_BANNER=1 test)"
assert_str_grep "hello from mytool" "$TEST_OUT"
pass "prebuilt: make test runs prebuilt TESTPRGM"

# 5. Incremental build does not re-copy
SECOND="$(make NO_BANNER=1 build)"
assert_str_not_grep "Copying Prebuilt" "$SECOND"
pass "prebuilt: incremental build is up to date"

# 6. Selective rebuild on read-only source change
sleep 1
chmod 644 "$PROJ/source/10_readonly/ro.dat"
printf 'readonly-v2\n' > "$PROJ/source/10_readonly/ro.dat"
chmod 444 "$PROJ/source/10_readonly/ro.dat"
REBUILD="$(make NO_BANNER=1 build)"
assert_str_grep "ro.dat" "$REBUILD"
assert_str_not_grep "mytool.sh" "$REBUILD"
[ "$(cat "$OUT/ro.dat")" = "readonly-v2" ] || fail "Expected updated ro.dat contents"
pass "prebuilt: read-only source update triggers selective rebuild"

# 7. Rebuild on concerto.mak change
sleep 1
touch "$PROJ/source/02_sameext/concerto.mak"
REBUILD2="$(make NO_BANNER=1 build)"
assert_str_grep "foo.bin" "$REBUILD2"
assert_str_not_grep "ro.dat" "$REBUILD2"
pass "prebuilt: concerto.mak change triggers rebuild"

# 8. install & uninstall (INSTALL_BIN, INSTALL_LIB, INSTALL_PATH, no leak)
make NO_BANNER=1 install INSTALL_BIN="$PROJ/inst/bin" INSTALL_LIB="$PROJ/inst/lib"
assert_file "$PROJ/inst/bin/mytool.sh"
assert_file "$PROJ/inst/bin/foo.bin"
assert_file "$PROJ/inst/bin/data.dat"
assert_file "$PROJ/inst/bin/ext.bin"
assert_file "$PROJ/inst/bin/ro.dat"
assert_file "$PROJ/inst/lib/libprelib.a"
assert_file "$PROJ/custom_inst/mycfg.conf"
assert_not_exists "$PROJ/custom_inst/ro.dat"

make NO_BANNER=1 uninstall INSTALL_BIN="$PROJ/inst/bin" INSTALL_LIB="$PROJ/inst/lib"
assert_not_exists "$PROJ/inst/bin/mytool.sh"
assert_not_exists "$PROJ/inst/bin/foo.bin"
assert_not_exists "$PROJ/inst/bin/ro.dat"
assert_not_exists "$PROJ/inst/lib/libprelib.a"
assert_not_exists "$PROJ/custom_inst/mycfg.conf"
pass "prebuilt: install and uninstall respect INSTALL_BIN, INSTALL_LIB, and INSTALL_PATH"

# 9. release copy
make NO_BANNER=1 release RELEASE_DIR="$PROJ/rel"
assert_file "$PROJ/rel/bin/mytool.sh"
assert_file "$PROJ/rel/lib/libprelib.a"
pass "prebuilt: make release copies libs to lib/ and binaries to bin/"

# 10. clean
make NO_BANNER=1 clean
assert_not_exists "$OUT/mytool.sh"
assert_not_exists "$OUT/libprelib.a"
assert_not_exists "$OUT/foo.bin"
pass "prebuilt: make clean removes prebuilt outputs"

# 11. multi-combo build
make NO_BANNER=1 build TARGET_COMBOS="$TEST_COMBO $TEST_DEBUG_COMBO"
assert_file "$TEST_OUT_REL/mytool.sh"
assert_file "$TEST_DEBUG_OUT_REL/mytool.sh"
pass "prebuilt: multi-combo build"

# 12. missing PREBUILT errors instead of leaking prior module's PREBUILT
mkdir -p "$PROJ/source/11_missing"
cat > "$PROJ/source/11_missing/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := broken
TARGETTYPE := prebuilt
include $(FINALE)
EOF
if make NO_BANNER=1 build > "$PROJ/missing_err.txt" 2>&1; then
    fail "Expected build to fail when PREBUILT is not defined"
fi
assert_grep "PREBUILT is not defined" "$PROJ/missing_err.txt"
pass "prebuilt: missing PREBUILT errors cleanly without leaking"
