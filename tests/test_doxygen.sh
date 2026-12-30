#!/bin/sh
# Tests for tools/doxyfile.awk and tools/doxygen.mak (issue #3).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

# ----------------------------------------------------------------------------
# Part 1: Unit tests for tools/doxyfile.awk (always runs, no doxygen needed)
# ----------------------------------------------------------------------------
cat > "$PROJ/unit.Doxyfile" << 'EOF'
# Sample Doxyfile with all 17 variables from issue #3
PROJECT_LOGO           = images/logo.png
LATEX_HEADER           = tex/header.tex
LATEX_FOOTER           = "tex/my footer.tex"
DOTFILE_DIRS           = diagrams/dot ./extra_dot
MSCFILE_DIRS           = diagrams/msc
DIAFILE_PATH           = diagrams/dia_legacy
DIAFILE_DIRS           = diagrams/dia
CITE_BIB_FILES         = refs/a.bib \
                         refs/b.bib
INPUT                  = ../../include \
                         ./pages
INPUT                 += "my dir" /abs/path $(ENV_DIR)/src # inline comment
IMAGE_PATH             = images
EXAMPLE_PATH           = examples
INCLUDE_PATH           = ../../include
LATEX_OUTPUT           = custom_latex
HTML_OUTPUT            = custom_html
FILE_PATTERNS          = *.c \
                         *.h \
                         ../../include/*.hpp \
                         */ignored/*.c
PERL_PATH              = /nonexistent/perl
DOT_PATH               = /nonexistent/dot
MSCGEN_PATH            = /nonexistent/mscgen
DIA_PATH               = /nonexistent/dia
STRIP_FROM_PATH        = ../..
EOF

awk -f "$CONCERTO_DIR/tools/doxyfile.awk" \
    -v SDIR="/proj/docs/api" \
    -v OUTPUT_DIR="/proj/out/docs/api" \
    -v WARN_LOG="/proj/out/docs/api/warnings.txt" \
    -v TAG_FILE="/proj/out/docs/api/api.tags" \
    -v PROJ_NUM="v1.2.3" \
    -v EXTRA_INCLUDE_PATH="../extra_inc /opt/inc" \
    -v IS_WINDOWS=0 \
    -v USER_PERL_PATH="/custom/bin/perl" \
    -v USER_DOT_PATH="/custom/dot/bin" \
    -v USER_MSCGEN_PATH="" \
    -v USER_DIA_PATH="/custom/dia/bin" \
    -v HOST_PERL_PATH="/usr/bin/perl" \
    -v HOST_DOT_PATH="/usr/bin" \
    -v HOST_MSCGEN_PATH="/host/mscgen/bin" \
    -v HOST_DIA_PATH="/host/dia/bin" \
    "$PROJ/unit.Doxyfile" > "$PROJ/unit.out"

assert_grep '^PROJECT_LOGO           = /proj/docs/api/images/logo.png$' "$PROJ/unit.out"
assert_grep '^LATEX_HEADER           = /proj/docs/api/tex/header.tex$' "$PROJ/unit.out"
assert_grep '^LATEX_FOOTER           = "/proj/docs/api/tex/my footer.tex"$' "$PROJ/unit.out"
assert_grep '^DOTFILE_DIRS           = /proj/docs/api/diagrams/dot /proj/docs/api/extra_dot$' "$PROJ/unit.out"
assert_grep '^MSCFILE_DIRS           = /proj/docs/api/diagrams/msc$' "$PROJ/unit.out"
assert_grep '^DIAFILE_PATH           = /proj/docs/api/diagrams/dia_legacy$' "$PROJ/unit.out"
assert_grep '^DIAFILE_DIRS           = /proj/docs/api/diagrams/dia$' "$PROJ/unit.out"
assert_grep '^CITE_BIB_FILES         = /proj/docs/api/refs/a.bib \\$' "$PROJ/unit.out"
assert_grep '/proj/docs/api/refs/b.bib$' "$PROJ/unit.out"
assert_grep '^INPUT                  = /proj/include \\$' "$PROJ/unit.out"
assert_grep '/proj/docs/api/pages$' "$PROJ/unit.out"
assert_grep '^INPUT                 += "/proj/docs/api/my dir" /abs/path $(ENV_DIR)/src # inline comment$' "$PROJ/unit.out"
assert_grep '^IMAGE_PATH             = /proj/docs/api/images$' "$PROJ/unit.out"
assert_grep '^EXAMPLE_PATH           = /proj/docs/api/examples$' "$PROJ/unit.out"
assert_grep '^INCLUDE_PATH           = /proj/include$' "$PROJ/unit.out"
assert_grep '^FILE_PATTERNS          = \*\.c \\$' "$PROJ/unit.out"
assert_grep '\*\.h \\$' "$PROJ/unit.out"
assert_grep '/proj/include/\*\.hpp \\$' "$PROJ/unit.out"
assert_grep '\*/ignored/\*\.c$' "$PROJ/unit.out"
assert_grep '^PERL_PATH              = /custom/bin/perl$' "$PROJ/unit.out"
assert_grep '^DOT_PATH               = /custom/dot/bin$' "$PROJ/unit.out"
assert_grep '^MSCGEN_PATH            = /host/mscgen/bin$' "$PROJ/unit.out"
assert_grep '^DIA_PATH               = /custom/dia/bin$' "$PROJ/unit.out"
assert_grep '^STRIP_FROM_PATH        = /proj$' "$PROJ/unit.out"
assert_grep '^INCLUDE_PATH += /proj/docs/extra_inc /opt/inc$' "$PROJ/unit.out"
assert_grep '^OUTPUT_DIRECTORY = /proj/out/docs/api$' "$PROJ/unit.out"
assert_grep '^HTML_OUTPUT = html$' "$PROJ/unit.out"
assert_grep '^LATEX_OUTPUT = latex$' "$PROJ/unit.out"
assert_grep '^WARN_LOGFILE = /proj/out/docs/api/warnings.txt$' "$PROJ/unit.out"
assert_grep '^GENERATE_TAGFILE = /proj/out/docs/api/api.tags$' "$PROJ/unit.out"
assert_grep '^PROJECT_NUMBER = v1.2.3$' "$PROJ/unit.out"
pass "doxygen: doxyfile.awk rewrites all 17 variables and overrides cleanly"

# Empty INPUT defaults to SDIR; CRLF line endings handled cleanly
printf 'PROJECT_NAME = Empty\r\nINPUT =\r\nLATEX_HEADER =\r\n' > "$PROJ/empty.Doxyfile"
awk -f "$CONCERTO_DIR/tools/doxyfile.awk" \
    -v SDIR="/proj/docs/empty" \
    -v OUTPUT_DIR="/proj/out/docs/empty" \
    -v IS_WINDOWS=0 \
    "$PROJ/empty.Doxyfile" > "$PROJ/empty.out"

assert_grep '^INPUT = /proj/docs/empty$' "$PROJ/empty.out"
assert_grep '^LATEX_HEADER =$' "$PROJ/empty.out"
pass "doxygen: empty INPUT defaults to SDIR and CRLF handled"

# ----------------------------------------------------------------------------
# Part 2: End-to-end make docs test (runs when doxygen is installed)
# ----------------------------------------------------------------------------
if ! command -v doxygen >/dev/null 2>&1; then
    echo "SKIP: doxygen not installed; skipping live make docs test"
    exit 0
fi

mkdir -p "$PROJ/include" \
         "$PROJ/docs/api/examples" \
         "$PROJ/docs/api/images" \
         "$PROJ/docs/empty_input"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := docs
TARGET_COMBOS := $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/include/widget.h" << 'EOF'
/**
 * @file widget.h
 * @brief Widget API header.
 *
 * Example:
 * @include demo.c
 */

/** @brief Add two integers. */
int widget_add(int a, int b);
EOF

cat > "$PROJ/docs/api/examples/demo.c" << 'EOF'
#include "widget.h"
int main(void) { return widget_add(1, 2); }
EOF

cat > "$PROJ/docs/api/Doxyfile.api" << 'EOF'
PROJECT_NAME           = "Widget API"
OUTPUT_DIRECTORY       = wrong_out
HTML_OUTPUT            = wrong_html
LATEX_OUTPUT           = wrong_latex
GENERATE_HTML          = YES
GENERATE_LATEX         = YES
INPUT                  = ../../include
FILE_PATTERNS          = *.h
EXAMPLE_PATH           = examples
IMAGE_PATH             = images
INCLUDE_PATH           = ../../include
EOF

cat > "$PROJ/docs/api/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := widget_docs
TARGETTYPE := doxygen
DOXYFILE := Doxyfile.api
PDFNAME := widget_manual.pdf
include $(FINALE)
EOF

cat > "$PROJ/docs/empty_input/local.h" << 'EOF'
/** @file local.h
 *  @brief Local header. */
void local_fn(void);
EOF

cat > "$PROJ/docs/empty_input/Doxyfile" << 'EOF'
PROJECT_NAME           = "Empty Input"
GENERATE_HTML          = YES
GENERATE_LATEX         = YES
INPUT                  =
EOF

cat > "$PROJ/docs/empty_input/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := empty_docs
TARGETTYPE := doxygen
include $(FINALE)
EOF

cd "$PROJ"
DOC_API="$TEST_OUT_REL/docs/docs.api.PC.${TEST_OS}.${TEST_CPU}.release"
DOC_EMPTY="$TEST_OUT_REL/docs/docs.empty_input.PC.${TEST_OS}.${TEST_CPU}.release"

make NO_BANNER=1 docs
assert_file "$DOC_API/html/index.html"
assert_grep "widget_add" "$DOC_API/html/widget_8h.html"
assert_file "$DOC_API/latex/refman.tex"
assert_file "$TEST_OUT_REL/widget_docs.tar.gz"
assert_file "$DOC_EMPTY/html/index.html"
assert_grep "local_fn" "$DOC_EMPTY/html/local_8h.html"
assert_file "$TEST_OUT_REL/empty_docs.tar.gz"
[ ! -s "$DOC_API/warnings.txt" ] || fail "Unexpected Doxygen warnings: $(cat "$DOC_API/warnings.txt")"
pass "doxygen: live make docs builds HTML, LaTeX, and tarballs cleanly"

# clean_docs cleans generated doc directories and modified Doxyfile
make NO_BANNER=1 clean_docs
assert_not_exists "$DOC_API/html"
assert_not_exists "$DOC_API/latex"
assert_not_exists "$DOC_API/Doxyfile.api"
assert_not_exists "$DOC_EMPTY/html"
assert_not_exists "$DOC_EMPTY/latex"
assert_not_exists "$DOC_EMPTY/Doxyfile"
pass "doxygen: make clean_docs cleans generated outputs"
