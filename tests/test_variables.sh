#!/bin/sh
# Tests for CONCERTO_VARIABLES export and clearing in prelude.mak (issue #9).
# Verifies at least two modules of every build type (library, dsmo, exe,
# prebuilt, doxygen, latex, jar, tar, deb) plus pre/post plugins so that
# variables set on the first module never leak into the second.

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
WORK="$TEST_TMPDIR"
MOCK_CONCERTO="$WORK/concerto"
PROJ="$WORK/project"

# Copy Concerto into a temporary root so we can drop test plugins into components/
mkdir -p "$MOCK_CONCERTO"
cp -R "$CONCERTO_DIR"/*.mak "$MOCK_CONCERTO/"
cp -R "$CONCERTO_DIR/compilers" "$CONCERTO_DIR/components" "$CONCERTO_DIR/os" "$CONCERTO_DIR/tools" "$MOCK_CONCERTO/"

# Add a test pre-module plugin exporting CUSTOM_PRE_VAR and DUPE_VAR
cat > "$MOCK_CONCERTO/components/pre-module-plugins/test_pre_vars.mak" << 'EOF'
CONCERTO_VARIABLES += CUSTOM_PRE_VAR DUPE_VAR
EOF

# Add a test post-module plugin exporting CUSTOM_POST_VAR and duplicate DUPE_VAR
cat > "$MOCK_CONCERTO/components/post-module-plugins/test_post_vars.mak" << 'EOF'
CONCERTO_VARIABLES += CUSTOM_POST_VAR DUPE_VAR
ifneq ($(CUSTOM_POST_VAR),)
DEFS += GOT_POST_$(CUSTOM_POST_VAR)
endif
ifneq ($(CUSTOM_PRE_VAR),)
DEFS += GOT_PRE_$(CUSTOM_PRE_VAR)
endif
EOF

mkdir -p "$PROJ/source/01_lib_a" \
         "$PROJ/source/02_lib_b" \
         "$PROJ/source/03_dso_a" \
         "$PROJ/source/04_dso_b" \
         "$PROJ/source/05_exe_a" \
         "$PROJ/source/06_exe_b" \
         "$PROJ/source/07_pb_a" \
         "$PROJ/source/08_pb_b" \
         "$PROJ/source/09_doxy_a" \
         "$PROJ/source/10_doxy_b" \
         "$PROJ/source/11_latex_a" \
         "$PROJ/source/12_latex_b" \
         "$PROJ/source/13_jar_a" \
         "$PROJ/source/14_jar_b" \
         "$PROJ/source/15_tar_a" \
         "$PROJ/source/16_tar_b" \
         "$PROJ/source/17_deb_a" \
         "$PROJ/source/18_deb_b"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $MOCK_CONCERTO
DIRECTORIES := source
TARGET_COMBOS := $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

# Pre-set CUSTOM_PRE_VAR in environment.mak to verify pre-module plugin clearing runs before Module 1
cat > "$PROJ/environment.mak" << 'EOF'
CUSTOM_PRE_VAR := from_env_should_clear
EOF

# ---- 1 & 2: library pair (+ pre/post plugin vars & MODULE_% var) ----
cat > "$PROJ/source/01_lib_a/a.c" << 'EOF'
int lib_a_fn(void) { return 1; }
EOF
cat > "$PROJ/source/01_lib_a/concerto.mak" << EOF
include \$(PRELUDE)
ifneq (\$(CUSTOM_PRE_VAR),)
\$(error CUSTOM_PRE_VAR was not cleared before Module 1: \$(CUSTOM_PRE_VAR))
endif
TARGET := lib_a
TARGETTYPE := library
CSOURCES := a.c
CFLAGS := $TEST_CFLAGS -DLIB_A_CFLAG
DEFS := LIB_A_DEF
VERSION := 2.1
CUSTOM_PRE_VAR := ALPHA
CUSTOM_POST_VAR := BETA
USE_OPENMP := true
MODULE_FOO := BAR
include \$(FINALE)
EOF

cat > "$PROJ/source/02_lib_b/b.c" << 'EOF'
int lib_b_fn(void) { return 2; }
EOF
cat > "$PROJ/source/02_lib_b/concerto.mak" << EOF
include \$(PRELUDE)
\$(foreach v,DEFS CFLAGS VERSION CUSTOM_PRE_VAR CUSTOM_POST_VAR USE_OPENMP MODULE_FOO,\$(if \$(\$(v)),\$(error \$(v) leaked from lib_a into lib_b: \$(\$(v)))))
TARGET := lib_b
TARGETTYPE := library
CSOURCES := b.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# ---- 3 & 4: dsmo pair ----
cat > "$PROJ/source/03_dso_a/da.c" << 'EOF'
int dso_a_fn(void) { return 3; }
EOF
cat > "$PROJ/source/03_dso_a/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := dso_a
TARGETTYPE := dsmo
CSOURCES := da.c
CFLAGS := $TEST_CFLAGS
DEFS := DSO_A_DEF
STATIC_LIBS := lib_a
VERSION := 3.4
include \$(FINALE)
EOF

cat > "$PROJ/source/04_dso_b/db.c" << 'EOF'
int dso_b_fn(void) { return 4; }
EOF
cat > "$PROJ/source/04_dso_b/concerto.mak" << EOF
include \$(PRELUDE)
\$(foreach v,DEFS STATIC_LIBS VERSION,\$(if \$(\$(v)),\$(error \$(v) leaked from dso_a into dso_b: \$(\$(v)))))
TARGET := dso_b
TARGETTYPE := dsmo
CSOURCES := db.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# ---- 5 & 6: exe pair ----
cat > "$PROJ/source/05_exe_a/ea.c" << 'EOF'
int lib_a_fn(void);
int dso_a_fn(void);
int main(void) { return lib_a_fn() + dso_a_fn() - 4; }
EOF
cat > "$PROJ/source/05_exe_a/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := exe_a
TARGETTYPE := exe
CSOURCES := ea.c
CFLAGS := $TEST_CFLAGS
DEFS := EXE_A_DEF
STATIC_LIBS := lib_a
SHARED_LIBS := dso_a
TESTPRGM := exe_a
TESTOPTS := --verbose
TESTPATH := /tmp/exe_a_path
INSTALL_PATH := /tmp/exe_a_inst
include \$(FINALE)
EOF

cat > "$PROJ/source/06_exe_b/eb.c" << 'EOF'
int main(void) { return 0; }
EOF
cat > "$PROJ/source/06_exe_b/concerto.mak" << EOF
include \$(PRELUDE)
\$(foreach v,DEFS STATIC_LIBS SHARED_LIBS TESTPRGM TESTOPTS TESTPATH INSTALL_PATH,\$(if \$(\$(v)),\$(error \$(v) leaked from exe_a into exe_b: \$(\$(v)))))
TARGET := exe_b
TARGETTYPE := exe
CSOURCES := eb.c
CFLAGS := $TEST_CFLAGS
include \$(FINALE)
EOF

# ---- 7 & 8: prebuilt pair ----
printf 'pb-a\n' > "$PROJ/source/07_pb_a/a.bin"
cat > "$PROJ/source/07_pb_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := pb_a
TARGETTYPE := prebuilt
PREBUILT := a.bin
INSTALL_PATH := /tmp/pb_a_inst
TESTPRGM := pb_a.bin
TESTOPTS := --check
TESTPATH := .
include $(FINALE)
EOF

printf 'pb-b\n' > "$PROJ/source/08_pb_b/b.dat"
cat > "$PROJ/source/08_pb_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,PREBUILT INSTALL_PATH TESTPRGM TESTOPTS TESTPATH,$(if $($(v)),$(error $(v) leaked from pb_a into pb_b: $($(v)))))
TARGET := pb_b
TARGETTYPE := prebuilt
PREBUILT := b.dat
include $(FINALE)
EOF

# ---- 9 & 10: doxygen pair ----
printf 'PROJECT_NAME = DoxyA\n' > "$PROJ/source/09_doxy_a/Doxyfile.custom"
cat > "$PROJ/source/09_doxy_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := doxy_a
TARGETTYPE := doxygen
DOXYFILE := Doxyfile.custom
PDFNAME := doxy_a.pdf
IDIRS += /tmp/doxy_a_inc
include $(FINALE)
EOF

printf 'PROJECT_NAME = DoxyB\n' > "$PROJ/source/10_doxy_b/Doxyfile"
cat > "$PROJ/source/10_doxy_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,DOXYFILE PDFNAME IDIRS,$(if $($(v)),$(error $(v) leaked from doxy_a into doxy_b: $($(v)))))
TARGET := doxy_b
TARGETTYPE := doxygen
include $(FINALE)
EOF

# ---- 11 & 12: latex pair ----
cat > "$PROJ/source/11_latex_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := latex_a
TARGETTYPE := latex
PDFNAME := paper_a.pdf
TEXFILES := a.tex
DOTFILES := g.dot
MSCFILES := m.msc
BIBFILES := r.bib
STYFILES := s.sty
BSTFILES := b.bst
IMGFILES := i.png
USE_SVG := true
include $(FINALE)
EOF

cat > "$PROJ/source/12_latex_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,PDFNAME TEXFILES DOTFILES MSCFILES BIBFILES STYFILES BSTFILES IMGFILES USE_SVG,$(if $($(v)),$(error $(v) leaked from latex_a into latex_b: $($(v)))))
TARGET := latex_b
TARGETTYPE := latex
TEXFILES := b.tex
include $(FINALE)
EOF

# ---- 13 & 14: jar pair ----
cat > "$PROJ/source/13_jar_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := jar_a
TARGETTYPE := jar
JSOURCES := A.java
JAVA_LIBS := dep_jar
ENTRY := com.example.A
CLASSPATH := /tmp/fake_cp
MANIFEST := custom.mf
include $(FINALE)
EOF

cat > "$PROJ/source/14_jar_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,JSOURCES JAVA_LIBS ENTRY CLASSPATH MANIFEST,$(if $($(v)),$(error $(v) leaked from jar_a into jar_b: $($(v)))))
TARGET := jar_b
TARGETTYPE := jar
JSOURCES := B.java
include $(FINALE)
EOF

# ---- 15 & 16: tar pair ----
cat > "$PROJ/source/15_tar_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := tar_a
TARGETTYPE := tar
BINS := exe_a
INCS := a.h
INC_SUBPATH := sub_a
STATIC_LIBS := lib_a
SHARED_LIBS := dso_a
VERSION := 4.0
include $(FINALE)
EOF

cat > "$PROJ/source/16_tar_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,BINS INCS INC_SUBPATH STATIC_LIBS SHARED_LIBS VERSION,$(if $($(v)),$(error $(v) leaked from tar_a into tar_b: $($(v)))))
TARGET := tar_b
TARGETTYPE := tar
BINS := exe_b
include $(FINALE)
EOF

# ---- 17 & 18: deb pair ----
cat > "$PROJ/source/17_deb_a/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := deb_a
TARGETTYPE := deb
FILE_PATH := etc/deb_a
FILES := a.cfg
BINS := exe_a
INCS := a.h
INC_SUBPATH := deb_sub_a
include $(FINALE)
EOF

cat > "$PROJ/source/18_deb_b/concerto.mak" << 'EOF'
include $(PRELUDE)
$(foreach v,FILE_PATH FILES BINS INCS INC_SUBPATH,$(if $($(v)),$(error $(v) leaked from deb_a into deb_b: $($(v)))))
TARGET := deb_b
TARGETTYPE := deb
BINS := exe_b
include $(FINALE)
EOF

cd "$PROJ"

VARS_OUT="$(make NO_BANNER=1 SHOW_MAKEDEBUG=1 vars)"

# 1. Verify library pair + plugin isolation
assert_str_grep "01_lib_a.*_DEFS=.*LIB_A_DEF" "$VARS_OUT"
assert_str_grep "01_lib_a.*_DEFS=.*GOT_PRE_ALPHA" "$VARS_OUT"
assert_str_grep "01_lib_a.*_DEFS=.*GOT_POST_BETA" "$VARS_OUT"
assert_str_grep "01_lib_a.*_DEFS=.*USE_OPENMP" "$VARS_OUT"
assert_str_not_grep "02_lib_b.*_DEFS=.*LIB_A_DEF" "$VARS_OUT"
assert_str_not_grep "02_lib_b.*_DEFS=.*GOT_PRE_" "$VARS_OUT"
assert_str_not_grep "02_lib_b.*_DEFS=.*GOT_POST_" "$VARS_OUT"
assert_str_not_grep "02_lib_b.*_DEFS=.*USE_OPENMP" "$VARS_OUT"
pass "variables: library pair + pre/post plugin variables isolated"

# 2. Verify dsmo pair isolation (VERSION resets to 1.0, no leaked DEFS/STATIC_LIBS)
assert_str_grep "03_dso_a.*_VERSION=3\.4" "$VARS_OUT"
assert_str_grep "04_dso_b.*_VERSION=1\.0" "$VARS_OUT"
assert_str_not_grep "04_dso_b.*_DEFS=.*DSO_A_DEF" "$VARS_OUT"
assert_str_grep "04_dso_b.*_STATIC_LIBS=$" "$VARS_OUT"
pass "variables: dsmo pair isolated"

# 3. Verify exe pair isolation (TESTPRGM/TESTOPTS/TESTPATH/libs/INSTALL_PATH do not leak)
assert_str_grep "05_exe_a.*_TESTPRGM=exe_a$" "$VARS_OUT"
assert_str_grep "06_exe_b.*_TESTPRGM=$" "$VARS_OUT"
assert_str_grep "06_exe_b.*_TESTOPTS=$" "$VARS_OUT"
assert_str_grep "06_exe_b.*_TESTPATH=\.$" "$VARS_OUT"
assert_str_not_grep "06_exe_b.*_TESTPATH=.*exe_a_path" "$VARS_OUT"
assert_str_grep "06_exe_b.*_STATIC_LIBS=$" "$VARS_OUT"
assert_str_grep "06_exe_b.*_SHARED_LIBS=$" "$VARS_OUT"
pass "variables: exe pair isolated"

# 4. Verify prebuilt pair isolation
assert_str_grep "07_pb_a.*_OUT =pb_a\.bin$" "$VARS_OUT"
assert_str_grep "08_pb_b.*_OUT =pb_b\.dat$" "$VARS_OUT"
assert_str_grep "08_pb_b.*_TESTPRGM=$" "$VARS_OUT"
assert_str_not_grep "08_pb_b.*_INSTALL_PATH=.*pb_a_inst" "$VARS_OUT"
pass "variables: prebuilt pair isolated"

# 5. Verify doxygen pair isolation (default Doxyfile & refman.pdf restored on doxy_b)
assert_str_grep "09_doxy_a.*_DOXYFILE=.*Doxyfile\.custom$" "$VARS_OUT"
assert_str_grep "09_doxy_a.*_PDFNAME=doxy_a\.pdf$" "$VARS_OUT"
assert_str_grep "10_doxy_b.*_DOXYFILE=.*/Doxyfile$" "$VARS_OUT"
assert_str_grep "10_doxy_b.*_PDFNAME=refman\.pdf$" "$VARS_OUT"
assert_str_not_grep "10_doxy_b.*_IDIRS=.*doxy_a_inc" "$VARS_OUT"
pass "variables: doxygen pair isolated"

# 6. Verify latex pair isolation (PDFNAME defaults to latex_b.pdf, no leaked DOT/MSC/BIB/STY/BST/IMG)
assert_str_grep "11_latex_a.*_BIN =.*/paper_a\.pdf$" "$VARS_OUT"
assert_str_grep "12_latex_b.*_BIN =.*/latex_b\.pdf$" "$VARS_OUT"
assert_str_grep "12_latex_b.*_SRCS=b\.tex$" "$VARS_OUT"
assert_str_not_grep "12_latex_b.*_OBJS=.*g\.pdf" "$VARS_OUT"
assert_str_not_grep "12_latex_b.*_OBJS=.*m\.pdf" "$VARS_OUT"
assert_str_not_grep "12_latex_b.*_OBJS=.*r\.bib" "$VARS_OUT"
pass "variables: latex pair isolated"

# 7. Verify jar pair isolation (no leaked JSOURCES/JAVA_LIBS/ENTRY/CLASSPATH/MANIFEST)
assert_str_grep "13_jar_a.*_ENTRY=com\.example\.A$" "$VARS_OUT"
assert_str_grep "13_jar_a.*_MANIFEST=custom\.mf$" "$VARS_OUT"
assert_str_grep "14_jar_b.*_SRCS=B\.java$" "$VARS_OUT"
assert_str_not_grep "14_jar_b.*_ENTRY=.*com\.example" "$VARS_OUT"
assert_str_not_grep "14_jar_b.*_CLASSPATH=.*fake_cp" "$VARS_OUT"
assert_str_not_grep "14_jar_b.*_MANIFEST=.*custom\.mf" "$VARS_OUT"
assert_str_not_grep "14_jar_b.*_JAVA_LIBS=.*dep_jar" "$VARS_OUT"
pass "variables: jar pair isolated"

# 8. Verify tar pair isolation (VERSION resets to 1.0, INC_SUBPATH resets to tar_b, no leaked BINS/INCS/libs)
assert_str_grep "15_tar_a.*_INC_SUBPATH=sub_a$" "$VARS_OUT"
assert_str_grep "16_tar_b.*_INC_SUBPATH=tar_b$" "$VARS_OUT"
assert_str_grep "16_tar_b.*_VERSION=1\.0$" "$VARS_OUT"
assert_str_grep "16_tar_b.*_BINS=.*exe_b$" "$VARS_OUT"
assert_str_not_grep "16_tar_b.*_BINS=.*exe_a" "$VARS_OUT"
assert_str_grep "16_tar_b.*_STATIC_LIBS=$" "$VARS_OUT"
assert_str_grep "16_tar_b.*_SHARED_LIBS=$" "$VARS_OUT"
pass "variables: tar pair isolated"

# 9. Verify deb pair isolation (FILE_PATH, FILES, BINS, INCS, INC_SUBPATH cleared before deb_b)
assert_str_grep "17_deb_a.*_INC_SUBPATH=deb_sub_a$" "$VARS_OUT"
assert_str_grep "18_deb_b.*_INC_SUBPATH=deb_b$" "$VARS_OUT"
assert_str_grep "18_deb_b.*_BINS=.*exe_b$" "$VARS_OUT"
assert_str_not_grep "18_deb_b.*_BINS=.*exe_a" "$VARS_OUT"
pass "variables: deb pair isolated"

# 10. Verify built-in plugins, packages, compilers, and tools exported into CONCERTO_VARIABLES
LAST_VARS_LINE="$(printf '%s\n' "$VARS_OUT" | grep '^CONCERTO_VARIABLES=' | tail -n 1)"
for expected in \
    CUSTOM_PRE_VAR CUSTOM_POST_VAR DUPE_VAR \
    PKGS USE_CUDA HAS_CUDA USE_GLUT USE_OPENCL USE_OPENCV USE_OPENMP USE_SDL \
    DOXYFILE PDFNAME BSTFILES STYFILES IMGFILES TEXFILES DOTFILES MSCFILES BIBFILES USE_SVG \
    JSOURCES JAVA_LIBS ENTRY CLASSPATH MANIFEST \
    FILE_PATH FILES; do
    assert_str_grep "$expected" "$LAST_VARS_LINE"
done
pass "variables: plugins, packages, compilers, and tools export into CONCERTO_VARIABLES"

# 11. Verify CONCERTO_VARIABLES is sorted and deduplicated (DUPE_VAR and PDFNAME appear only once)
for dedup in DUPE_VAR PDFNAME; do
    CNT="$(printf '%s\n' "$LAST_VARS_LINE" | tr ' ' '\n' | grep -c "^${dedup}$")"
    [ "$CNT" -eq 1 ] || fail "Expected $dedup once in CONCERTO_VARIABLES, found $CNT"
done
pass "variables: CONCERTO_VARIABLES deduplicated via sort"

# 12. Verify compiling & linking the paired C/prebuilt targets actually builds cleanly
make NO_BANNER=1 lib_a lib_b dso_a dso_b exe_a exe_b pb_a pb_b
assert_file "$TEST_OUT_REL/liblib_a.a"
assert_file "$TEST_OUT_REL/liblib_b.a"
assert_file "$TEST_OUT_REL/libdso_a${TEST_DSO_EXT}"
assert_file "$TEST_OUT_REL/libdso_b${TEST_DSO_EXT}"
assert_exec "$TEST_OUT_REL/exe_a"
assert_exec "$TEST_OUT_REL/exe_b"
assert_file "$TEST_OUT_REL/pb_a.bin"
assert_file "$TEST_OUT_REL/pb_b.dat"
pass "variables: paired library, dsmo, exe, and prebuilt modules all build cleanly"
