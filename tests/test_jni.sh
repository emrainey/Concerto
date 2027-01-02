#!/bin/sh
# Tests for JNI shared object dependencies in Java jar builds (issue #13).

set -eu

. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR"

mkdir -p "$PROJ/include" \
         "$PROJ/source/01_jnifoo" \
         "$PROJ/source/02_myjava/com/example" \
         "$PROJ/source/03_plainjava/com/plain"

cat > "$PROJ/Makefile" << EOF
CONCERTO_ROOT := $CONCERTO_DIR
DIRECTORIES := source
TARGET_COMBOS ?= $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

# Locate JNI headers if a JDK is installed
JNI_INC=""
JNI_MD_INC=""
if command -v javac >/dev/null 2>&1; then
    JAVAC_BIN="$(command -v javac)"
    JAVAC_REAL="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$JAVAC_BIN" 2>/dev/null || echo "$JAVAC_BIN")"
    JDK_HOME="$(cd "$(dirname "$JAVAC_REAL")/.." && pwd)"
    if [ -f "$JDK_HOME/include/jni.h" ]; then
        JNI_INC="$JDK_HOME/include"
        if [ -d "$JDK_HOME/include/darwin" ]; then
            JNI_MD_INC="$JDK_HOME/include/darwin"
        elif [ -d "$JDK_HOME/include/linux" ]; then
            JNI_MD_INC="$JDK_HOME/include/linux"
        fi
    elif [ -f "/opt/homebrew/opt/openjdk/include/jni.h" ]; then
        JNI_INC="/opt/homebrew/opt/openjdk/include"
    fi
fi

cat > "$PROJ/source/01_jnifoo/jnifoo.c" << 'EOF'
#include <jni.h>

JNIEXPORT jint JNICALL Java_com_example_NativeMath_add(JNIEnv *env, jclass cls, jint a, jint b);
JNIEXPORT jint JNICALL Java_com_example_NativeMath_add(JNIEnv *env, jclass cls, jint a, jint b) {
    (void)env;
    (void)cls;
    return a + b;
}
EOF

cat > "$PROJ/source/01_jnifoo/concerto.mak" << EOF
include \$(PRELUDE)
TARGET := jnifoo
TARGETTYPE := dsmo
CSOURCES := jnifoo.c
IDIRS += $JNI_INC $JNI_MD_INC
CFLAGS := $TEST_CFLAGS
CLANG_CFLAGS += -Wno-strict-prototypes -Wno-reserved-identifier
include \$(FINALE)
EOF

cat > "$PROJ/source/02_myjava/com/example/NativeMath.java" << 'EOF'
package com.example;

public class NativeMath {
    static {
        System.loadLibrary("jnifoo");
    }

    public static native int add(int a, int b);

    public static void main(String[] args) {
        int sum = add(19, 23);
        System.out.println("jni_sum=" + sum);
        if (sum != 42) {
            System.exit(1);
        }
    }
}
EOF

cat > "$PROJ/source/02_myjava/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := MyJava
TARGETTYPE := jar
ENTRY := com.example.NativeMath
JSOURCES := $(call all-java-files-under,com)
SHARED_LIBS := jnifoo
include $(FINALE)
EOF

cat > "$PROJ/source/03_plainjava/com/plain/Plain.java" << 'EOF'
package com.plain;

public class Plain {
    public static void main(String[] args) {
        System.out.println("plain_ok");
    }
}
EOF

cat > "$PROJ/source/03_plainjava/concerto.mak" << 'EOF'
include $(PRELUDE)
TARGET := PlainJava
TARGETTYPE := jar
ENTRY := com.plain.Plain
JSOURCES := $(call all-java-files-under,com)
include $(FINALE)
EOF

cd "$PROJ"
OUT="$TEST_OUT_REL"

# 1. Always-on Make vars & outputs check (does not require JDK)
VARS_OUT="$(make NO_BANNER=1 vars)"
assert_str_grep "02_myjava.*_OUT =MyJava\.jar$" "$VARS_OUT"
assert_str_grep "02_myjava.*_SHARED_LIBS=.*/libjnifoo${TEST_DSO_EXT}$" "$VARS_OUT"
assert_str_grep "03_plainjava.*_OUT =PlainJava\.jar$" "$VARS_OUT"
assert_str_grep "03_plainjava.*_SHARED_LIBS=$" "$VARS_OUT"
pass "jni: jar SHARED_LIBS resolves to platform DSO path and does not leak to paired jar"

OUTPUTS="$(make NO_BANNER=1 outputs)"
assert_str_grep "$OUT/libjnifoo${TEST_DSO_EXT}" "$OUTPUTS"
assert_str_grep "$OUT/MyJava.jar" "$OUTPUTS"
assert_str_grep "$OUT/PlainJava.jar" "$OUTPUTS"
pass "jni: make outputs lists JNI DSO and jar targets"

# 2. Live JNI build & execution test (runs when JDK + jni.h are present)
if ! command -v javac >/dev/null 2>&1 || ! command -v java >/dev/null 2>&1 || ! command -v jar >/dev/null 2>&1 || [ -z "$JNI_INC" ]; then
    echo "SKIP: JDK or jni.h not available; skipping live JNI build/run test"
    exit 0
fi

# Building MyJava directly MUST automatically build its JNI SHARED_LIBS dependency (libjnifoo)
make NO_BANNER=1 MyJava
assert_file "$OUT/libjnifoo${TEST_DSO_EXT}"
assert_file "$OUT/MyJava.jar"
pass "jni: building jar target automatically builds dependent JNI shared library"

# Running make test loads libjnifoo via System.loadLibrary and executes native code
TEST_OUT="$(make NO_BANNER=1 test)"
assert_str_grep "jni_sum=42" "$TEST_OUT"
assert_str_grep "plain_ok" "$TEST_OUT"
pass "jni: make test runs jar with -Djava.library.path and executes native JNI method"

# Release copy includes both jar and JNI shared library
make NO_BANNER=1 release RELEASE_DIR="$PROJ/rel"
assert_file "$PROJ/rel/lib/MyJava.jar"
assert_file "$PROJ/rel/lib/libjnifoo${TEST_DSO_EXT}"
pass "jni: make release copies jar and JNI shared library to lib/"
