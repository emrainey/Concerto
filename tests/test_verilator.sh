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

# Tests TARGETTYPE := verilator and ossschem integration (issue #21):
# - Variable isolation across paired verilator modules (CONCERTO_VARIABLES)
# - Discovery macros (all-v-files, all-sv-files, all-verilog-files, all-vh-files)
# - C++ harness build (--cc --exe --build) + make test
# - Pure SystemVerilog binary build (--binary) + make test
# - Library build (VMODE := lib) and lint mode (VMODE := lint + make lint)
# - JSON elaboration (verilator --json-only) + ossschem build/open + clean_schem

set -eu
. "$(dirname "$0")/common.sh"

setup_tmpdir
PROJ="$TEST_TMPDIR/proj"
mkdir -p "$PROJ/rtl_inc" \
         "$PROJ/source/01_cpp_sim" \
         "$PROJ/source/02_sv_bin" \
         "$PROJ/source/03_vlib" \
         "$PROJ/source/04_vlint"

cat > "$PROJ/Makefile" <<EOF
CONCERTO_ROOT := $CONCERTO_DIR
TARGET_COMBOS := $TEST_COMBO
include \$(CONCERTO_ROOT)/rules.mak
EOF

cat > "$PROJ/rtl_inc/widths.svh" <<'EOF'
`ifndef WIDTHS_SVH
`define WIDTHS_SVH
`ifdef WIDE_MODE
  `define DATA_W 16
`else
  `define DATA_W 8
`endif
`endif
EOF

# 01_cpp_sim: Verilator C++ testbench executable with custom flags, DEFS, IDIRS
cat > "$PROJ/source/01_cpp_sim/adder.sv" <<'EOF'
`include "widths.svh"
module adder #(parameter int WIDTH = `DATA_W) (
    input  logic [WIDTH-1:0] a,
    input  logic [WIDTH-1:0] b,
    output logic [WIDTH-1:0] sum
);
    assign sum = a + b;
endmodule
EOF

cat > "$PROJ/source/01_cpp_sim/sim_main.cpp" <<'EOF'
#include <cstdio>
#include "Vadder.h"
#include "verilated.h"

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    Vadder dut;
    dut.a = 300;
    dut.b = 42;
    dut.eval();
    std::printf("cpp_sum=%u\n", (unsigned)dut.sum);
    // Requires WIDE_MODE (16-bit); 8-bit would wrap to 86
    return dut.sum == 342 ? 0 : 1;
}
EOF

cat > "$PROJ/source/01_cpp_sim/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := adder_cpp_sim
TARGETTYPE := verilator
TOP_MODULE := adder
SVSOURCES := $(call all-sv-files)
CPPSOURCES := $(call all-cpp-files)
IDIRS += $(HOST_ROOT)/rtl_inc
DEFS += WIDE_MODE
VFLAGS += -Wall
OSSSCHEM_FLAGS := --sources $(HOST_ROOT)/rtl_inc
TESTPRGM := adder_cpp_sim
include $(FINALE)
EOF

# 02_sv_bin: Paired pure SystemVerilog --binary module (verifies no variables leaked from 01_cpp_sim)
cat > "$PROJ/source/02_sv_bin/sv_tb.sv" <<'EOF'
module sv_tb;
    logic [7:0] a, b, s;
    assign s = a + b;
    initial begin
        a = 8'd19;
        b = 8'd23;
        #1;
        $display("sv_bin_sum=%0d", s);
        if (s !== 8'd42) $fatal(1, "unexpected sum");
        $finish;
    end
endmodule
EOF

cat > "$PROJ/source/02_sv_bin/concerto.mak" <<'EOF'
include $(PRELUDE)
$(foreach v,VSOURCES SVSOURCES VHEADERS TOP_MODULE ENTRY VFLAGS VMODE OSSSCHEM_FLAGS,$(if $($(v)),$(error $(v) leaked into 02_sv_bin: $($(v)))))
TARGET := sv_tb
TARGETTYPE := verilator
SVSOURCES := $(call all-sv-files)
TESTPRGM := sv_tb
include $(FINALE)
EOF

# 03_vlib: Verilated static library (VMODE := lib)
cat > "$PROJ/source/03_vlib/xor_gate.v" <<'EOF'
module xor_gate (
    input  wire a,
    input  wire b,
    output wire y
);
    assign y = a ^ b;
endmodule
EOF

cat > "$PROJ/source/03_vlib/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := xor_gate
TARGETTYPE := verilator
VMODE := lib
VSOURCES := $(call all-v-files)
include $(FINALE)
EOF

# 04_vlint: Lint-only module (VMODE := lint)
cat > "$PROJ/source/04_vlint/inv_gate.sv" <<'EOF'
module inv_gate (
    input  logic a,
    output logic y
);
    assign y = ~a;
endmodule
EOF

cat > "$PROJ/source/04_vlint/concerto.mak" <<'EOF'
include $(PRELUDE)
TARGET := inv_gate
TARGETTYPE := verilator
VMODE := lint
SVSOURCES := $(call all-verilog-files)
include $(FINALE)
EOF

cd "$PROJ"

# 1. Verify Makefile parsing and variable isolation (always runs even without verilator)
VARS_OUT="$(make NO_BANNER=1 vars)"
assert_str_grep "01_cpp_sim.*_TYPE=verilator" "$VARS_OUT"
assert_str_grep "02_sv_bin.*_TYPE=verilator" "$VARS_OUT"
assert_str_grep "03_vlib.*_TYPE=verilator" "$VARS_OUT"
assert_str_grep "04_vlint.*_TYPE=verilator" "$VARS_OUT"
pass "verilator: module parsing, file macros, and paired variable isolation work"

if ! command -v verilator >/dev/null 2>&1; then
    echo "SKIP: verilator not installed; skipping live simulation and schematic tests"
    exit 0
fi

# 2. Build all modes (exe, binary, lib, lint) and run simulations via make test
make NO_BANNER=1 build
assert_exec "$PROJ/$TEST_OUT_REL/adder_cpp_sim"
assert_exec "$PROJ/$TEST_OUT_REL/sv_tb"
assert_file "$PROJ/$TEST_OUT_REL/libxor_gate.a"
assert_file "$PROJ/$TEST_OUT_REL/module/source.04_vlint/inv_gate.lint_pass"

TEST_OUT="$(make NO_BANNER=1 test)"
assert_str_grep "cpp_sum=342" "$TEST_OUT"
assert_str_grep "sv_bin_sum=42" "$TEST_OUT"
pass "verilator: C++ harness (--cc --exe), SV --binary, VMODE=lib, VMODE=lint, and make test pass"

# 3. make lint across all verilator modules
make NO_BANNER=1 lint
assert_file "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.lint_pass"
assert_file "$PROJ/$TEST_OUT_REL/module/source.02_sv_bin/sv_tb.lint_pass"
assert_file "$PROJ/$TEST_OUT_REL/module/source.03_vlib/xor_gate.lint_pass"
pass "verilator: make lint succeeds for all modules"

# 4. make schem (Verilator --json-only + ossschem build --json) and clean_schem
# Create a lightweight mock ossschem for verifying schem_open without launching a browser,
# and as a fallback if real ossschem is not runnable in this environment.
MOCK_OSSSCHEM="$TEST_TMPDIR/mock_ossschem.sh"
MOCK_LOG="$TEST_TMPDIR/mock_ossschem.log"
cat > "$MOCK_OSSSCHEM" <<EOF
#!/bin/sh
set -eu
printf '%s\n' "\$*" >> "$MOCK_LOG"
case "\$1" in
    build)
        shift
        OUT_DIR=""
        while [ \$# -gt 0 ]; do
            case "\$1" in
                --out-dir) OUT_DIR="\$2"; shift 2 ;;
                --top|--sources|--verilator) shift 2 ;;
                --json|--open) shift ;;
                *) shift ;;
            esac
        done
        mkdir -p "\$OUT_DIR"
        printf '{"mock":true}\n' > "\$OUT_DIR/schematic-ir.json"
        printf '{}\n' > "\$OUT_DIR/sources.json"
        printf '<html><body>mock schem</body></html>\n' > "\$OUT_DIR/index.html"
        ;;
    open)
        [ -f "\$2" ] || exit 1
        ;;
    *)
        exit 2
        ;;
esac
EOF
chmod +x "$MOCK_OSSSCHEM"

REAL_OSSSCHEM=""
if command -v ossschem >/dev/null 2>&1 && ossschem --help >/dev/null 2>&1; then
    REAL_OSSSCHEM="$(command -v ossschem)"
elif [ -x "${HOME:-}/.local/bin/ossschem" ] && "${HOME}/.local/bin/ossschem" --help >/dev/null 2>&1; then
    REAL_OSSSCHEM="${HOME}/.local/bin/ossschem"
fi

SCHEM_DIR="$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/schem"
if [ -n "$REAL_OSSSCHEM" ]; then
    make NO_BANNER=1 adder_cpp_sim_schem OSSSCHEM="$REAL_OSSSCHEM"
    assert_file "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.tree.json"
    assert_file "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.tree.meta.json"
    assert_file "$SCHEM_DIR/index.html"
    assert_file "$SCHEM_DIR/schematic-ir.json"
    assert_file "$SCHEM_DIR/sources.json"
    assert_grep "adder" "$SCHEM_DIR/schematic-ir.json"
    pass "verilator+ossschem: real ossschem built schematic-ir.json, sources.json, and index.html"
else
    make NO_BANNER=1 adder_cpp_sim_schem OSSSCHEM="$MOCK_OSSSCHEM"
    assert_file "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.tree.json"
    assert_file "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.tree.meta.json"
    assert_file "$SCHEM_DIR/index.html"
    assert_file "$SCHEM_DIR/schematic-ir.json"
    assert_grep "build --json --top adder" "$MOCK_LOG"
    pass "verilator+ossschem: verilator --json-only + ossschem invocation verified (mock fallback)"
fi

# Verify schem_open invokes 'ossschem open <index.html>' without launching a GUI browser
rm -f "$MOCK_LOG"
make NO_BANNER=1 adder_cpp_sim_schem_open OSSSCHEM="$MOCK_OSSSCHEM"
assert_grep "open .*source.01_cpp_sim/schem/index.html" "$MOCK_LOG"

# Verify clean_schem removes schematic & JSON outputs while keeping sim binary
make NO_BANNER=1 clean_schem
assert_not_exists "$SCHEM_DIR/index.html"
assert_not_exists "$PROJ/$TEST_OUT_REL/module/source.01_cpp_sim/adder.tree.json"
assert_exec "$PROJ/$TEST_OUT_REL/adder_cpp_sim"
pass "verilator+ossschem: schem_open and clean_schem work cleanly"
