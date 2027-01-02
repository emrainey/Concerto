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

# Negative compile test runner for TARGETTYPE := negative_compile.
# Usage:
#   neg_compile.sh <source> <err_file> <stamp_file> <obj_file> <expected_error> -- <compile_cmd...>

set -eu

if [ "$#" -lt 7 ]; then
    echo "Usage: $0 <source> <err_file> <stamp_file> <obj_file> <expected_error> -- <compile_cmd...>" >&2
    exit 2
fi

SRC_FILE="$1"
ERR_FILE="$2"
STAMP_FILE="$3"
OBJ_FILE="$4"
MOD_EXPECTED="$5"
shift 5

if [ "$1" != "--" ]; then
    echo "Expected '--' separator before compile command" >&2
    exit 2
fi
shift

rm -f "$STAMP_FILE" "$ERR_FILE" "$OBJ_FILE"

if "$@" >"$ERR_FILE" 2>&1; then
    rm -f "$OBJ_FILE"
    echo "FAIL [negative_compile]: Expected compile failure for $SRC_FILE, but compilation succeeded." >&2
    exit 1
fi
rm -f "$OBJ_FILE"

match_pattern() {
    pat="$1"
    if grep -E -- "$pat" "$ERR_FILE" >/dev/null 2>&1; then
        return 0
    fi
    if grep -F -- "$pat" "$ERR_FILE" >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# Check optional module-level EXPECTED_ERROR
if [ -n "$MOD_EXPECTED" ]; then
    if ! match_pattern "$MOD_EXPECTED"; then
        echo "FAIL [negative_compile]: $SRC_FILE failed to compile, but EXPECTED_ERROR was not found: '$MOD_EXPECTED'" >&2
        echo "--- compiler output ($ERR_FILE) ---" >&2
        cat "$ERR_FILE" >&2
        exit 1
    fi
fi

# Check any inline '// expected-error: <pattern>' or '/* expected-error: <pattern> */' directives
PATTERNS="$(awk '
{
    sub(/\r$/, "")
    line = $0
    if (match(line, /\/\/[ \t]*expected-error:[ \t]*/)) {
        pat = substr(line, RSTART + RLENGTH)
        sub(/[ \t]+$/, "", pat)
        if (pat != "") print pat
    } else if (match(line, /\/\*[ \t]*expected-error:[ \t]*/)) {
        pat = substr(line, RSTART + RLENGTH)
        sub(/\*\/.*$/, "", pat)
        sub(/[ \t]+$/, "", pat)
        if (pat != "") print pat
    }
}
' "$SRC_FILE")"

if [ -n "$PATTERNS" ]; then
    OLD_IFS="$IFS"
    IFS='
'
    for pat in $PATTERNS; do
        [ -n "$pat" ] || continue
        if ! match_pattern "$pat"; then
            IFS="$OLD_IFS"
            echo "FAIL [negative_compile]: $SRC_FILE failed to compile, but expected-error pattern was not found: '$pat'" >&2
            echo "--- compiler output ($ERR_FILE) ---" >&2
            cat "$ERR_FILE" >&2
            exit 1
        fi
    done
    IFS="$OLD_IFS"
fi

touch "$STAMP_FILE"
