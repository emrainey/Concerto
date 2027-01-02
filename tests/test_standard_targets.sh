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

# Tests GNU Make standard targets in Concerto:
# - check (alias of test)
# - installdirs, install-strip, installcheck (with PREFIX and DESTDIR)
# - html (Doxygen HTML only) and pdf (Doxygen PDF + LaTeX PDF)
# - dist (both fallback source archive and tar packaging module)
# - TAGS (etags table generation)
# - mostlyclean, distclean, maintainer-clean

set -eu
. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR/proj"
mkdir -p "$PROJ/include" \
         "$PROJ/source/01_dso" \
         "$PROJ/source/02_app" \
         "$PROJ/source/03_docs" \
         "$PROJ/source/04_paper"

cat > "$PROJ/Makefile" <<EOF
CONCERTO_ROOT := $CONCERTO_DIR
TARGET_COMBOS := $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/calc.h" <<'EOF'
#ifndef CALC_H
#define CALC_H
/** @brief Add two integers. */
int calc_add(int a, int b);
#endif
EOF

cat > "$PROJ/source/01_dso/calc.c" <<'EOF'
#include "calc.h"
static int internal_helper(int v) { return v; }
int calc_add(int a, int b) { return internal_helper(a) + b; }
EOF

cat > "$PROJ/source/01_dso/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := calc
TARGETTYPE := dsmo
VERSION := 2.0
CSOURCES := calc.c
IDIRS += $(HOST_ROOT)/include
include $(FINALE)
EOF

cat > "$PROJ/source/02_app/main.c" <<'EOF'
#include <stdio.h>
#include "calc.h"
int main(void) {
    int r = calc_add(19, 23);
    printf("calc=%d\n", r);
    return r == 42 ? 0 : 1;
}
EOF

cat > "$PROJ/source/02_app/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := calc_cli
TARGETTYPE := exe
CSOURCES := main.c
IDIRS += $(HOST_ROOT)/include
SHARED_LIBS := calc
TESTPRGM := calc_cli
include $(FINALE)
EOF

# 03_docs: Doxygen module (for html and pdf targets)
cat > "$PROJ/source/03_docs/Doxyfile" <<'EOF'
PROJECT_NAME           = "CalcDoc"
INPUT                  = ../../include
FILE_PATTERNS          = *.h
GENERATE_HTML          = YES
GENERATE_LATEX         = YES
QUIET                  = YES
WARNINGS               = NO
EOF

cat > "$PROJ/source/03_docs/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := calc_docs
TARGETTYPE := doxygen
DOXYFILE := Doxyfile
PDFNAME := calc_api.pdf
include $(FINALE)
EOF

# 04_paper: LaTeX module (for pdf target)
cat > "$PROJ/source/04_paper/spec.tex" <<'EOF'
\documentclass{article}
\begin{document}
Hello Concerto Standard Targets.
\end{document}
EOF

cat > "$PROJ/source/04_paper/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := calc_spec
TARGETTYPE := latex
TEXFILES := spec.tex
PDFNAME := calc_spec.pdf
include $(FINALE)
EOF

cd "$PROJ"

# ---------------------------------------------------------------------------
# 1. make check (alias for make test)
# ---------------------------------------------------------------------------
CHECK_OUT="$(make NO_BANNER=1 check)"
assert_str_grep "calc=42" "$CHECK_OUT"
pass "standard_targets: make check runs test suite"

# ---------------------------------------------------------------------------
# 2. make installdirs, make install-strip, make installcheck (PREFIX & DESTDIR)
# ---------------------------------------------------------------------------
PREFIX_DIR="$TEST_TMPDIR/local_prefix"
make NO_BANNER=1 installdirs PREFIX="$PREFIX_DIR"
[ -d "$PREFIX_DIR/bin" ] || fail "installdirs did not create bin/"
[ -d "$PREFIX_DIR/lib" ] || fail "installdirs did not create lib/"
assert_not_exists "$PREFIX_DIR/bin/calc_cli"

make NO_BANNER=1 install-strip PREFIX="$PREFIX_DIR"
assert_exec "$PREFIX_DIR/bin/calc_cli"
assert_file "$PREFIX_DIR/lib/libcalc${TEST_DSO_EXT}.2.0"
assert_file "$PREFIX_DIR/lib/libcalc${TEST_DSO_EXT}"

INST_CHECK_OUT="$(make NO_BANNER=1 installcheck PREFIX="$PREFIX_DIR")"
assert_str_grep "calc=42" "$INST_CHECK_OUT"

# Also verify install-strip + installcheck under DESTDIR staging
STAGE_DIR="$TEST_TMPDIR/stage_root"
make NO_BANNER=1 install-strip DESTDIR="$STAGE_DIR" PREFIX="/usr/local"
assert_exec "$STAGE_DIR/usr/local/bin/calc_cli"
assert_file "$STAGE_DIR/usr/local/lib/libcalc${TEST_DSO_EXT}.2.0"
STAGE_CHECK_OUT="$(make NO_BANNER=1 installcheck DESTDIR="$STAGE_DIR" PREFIX="/usr/local")"
assert_str_grep "calc=42" "$STAGE_CHECK_OUT"
pass "standard_targets: installdirs, install-strip, and installcheck work with PREFIX and DESTDIR"

# ---------------------------------------------------------------------------
# 3. make html and make pdf (if doxygen / pdflatex are installed)
# ---------------------------------------------------------------------------
if command -v doxygen >/dev/null 2>&1; then
    make NO_BANNER=1 html
    assert_file "$PROJ/$TEST_OUT_REL/docs/source.03_docs.PC.${TEST_OS}.${TEST_CPU}.release/html/index.html"
    # html target should NOT create the docs tarball
    assert_not_exists "$PROJ/$TEST_OUT_REL/calc_docs.tar.gz"
    pass "standard_targets: make html builds Doxygen HTML without full docs tarball"
else
    echo "SKIP: doxygen not installed"
fi

if command -v pdflatex >/dev/null 2>&1; then
    make NO_BANNER=1 pdf
    assert_file "$PROJ/$TEST_OUT_REL/calc_spec.pdf"
    if command -v doxygen >/dev/null 2>&1; then
        assert_file "$PROJ/$TEST_OUT_REL/calc_api.pdf"
    fi
    pass "standard_targets: make pdf builds LaTeX and Doxygen PDFs"
else
    echo "SKIP: pdflatex not installed"
fi

# ---------------------------------------------------------------------------
# 4. make dist (fallback source archive when no tar/deb module exists)
# ---------------------------------------------------------------------------
make NO_BANNER=1 dist DIST_NAME="calc-src-1.0"
assert_file "$PROJ/out/calc-src-1.0.tar.gz"
DIST_LIST="$(tar tzf "$PROJ/out/calc-src-1.0.tar.gz")"
assert_str_grep "include/calc.h" "$DIST_LIST"
assert_str_grep "source/02_app/main.c" "$DIST_LIST"
assert_str_not_grep "calc-src-1.0.tar.gz" "$DIST_LIST"
pass "standard_targets: make dist creates fallback source archive excluding BUILD_OUTPUT"

# ---------------------------------------------------------------------------
# 5. make dist with a TARGETTYPE := tar module
# ---------------------------------------------------------------------------
mkdir -p "$PROJ/source/05_pkg"
cat > "$PROJ/source/05_pkg/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := calc_pkg
TARGETTYPE := tar
VERSION := 2.0
BINS := calc_cli
INCS := $(HOST_ROOT)/include/calc.h
INC_SUBPATH := calc
include $(FINALE)
EOF

make NO_BANNER=1 dist
assert_file "$PROJ/$TEST_OUT_REL/calc-pkg_${TEST_CPU}_2.0.tar.bz2"
pass "standard_targets: make dist builds TARGETTYPE := tar module when present"

# ---------------------------------------------------------------------------
# 6. make TAGS + mostlyclean / distclean / maintainer-clean
# ---------------------------------------------------------------------------
if command -v etags >/dev/null 2>&1; then
    make NO_BANNER=1 TAGS
    assert_file "$PROJ/TAGS"
    assert_grep "calc_add" "$PROJ/TAGS"
    pass "standard_targets: make TAGS generates etags table"
else
    echo "SKIP: etags not installed"
fi

make NO_BANNER=1 mostlyclean
assert_not_exists "$PROJ/$TEST_OUT_REL/calc_cli"
if command -v etags >/dev/null 2>&1; then
    assert_file "$PROJ/TAGS"
fi

make NO_BANNER=1 distclean
assert_not_exists "$PROJ/out"
if command -v etags >/dev/null 2>&1; then
    assert_file "$PROJ/TAGS"
fi

make NO_BANNER=1 maintainer-clean
assert_not_exists "$PROJ/out"
assert_not_exists "$PROJ/TAGS"
pass "standard_targets: mostlyclean, distclean, and maintainer-clean clean at the expected levels"
