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

CONCERTO_VARIABLES += VSOURCES SVSOURCES VHEADERS TOP_MODULE ENTRY VFLAGS VMODE OSSSCHEM_FLAGS

VERILATOR ?= verilator
OSSSCHEM  ?= $(or $(shell command -v ossschem 2>/dev/null),$(wildcard $(HOME)/.local/bin/ossschem),ossschem)

$(_MODULE)_TOP := $(if $(strip $(TOP_MODULE)),$(strip $(TOP_MODULE)),$(if $(strip $(ENTRY)),$(strip $(ENTRY)),$($(_MODULE)_TARGET)))

$(_MODULE)_VSRCS := $(foreach s,$(strip $(VSOURCES) $(SVSOURCES)),$(if $(filter /%,$(s)),$(s),$($(_MODULE)_SDIR)/$(s)))
$(_MODULE)_CPPSRCS := $(foreach s,$(strip $(CPPSOURCES) $(CSOURCES)),$(if $(filter /%,$(s)),$(s),$($(_MODULE)_SDIR)/$(s)))
$(_MODULE)_VHDRS := $(sort $(foreach h,$(strip $(VHEADERS)),$(if $(filter /%,$(h)),$(h),$($(_MODULE)_SDIR)/$(h))) \
                           $(foreach d,$($(_MODULE)_IDIRS),$(wildcard $(d)/*.vh $(d)/*.svh)))
$(_MODULE)_SRCS := $(strip $(VSOURCES) $(SVSOURCES) $(CPPSOURCES) $(CSOURCES))

ifeq ($($(_MODULE)_VSRCS),)
$(error VSOURCES or SVSOURCES must be defined for verilator module $(_MODULE) in $(THIS_MAKEFILE))
endif

$(_MODULE)_STATIC_LIBS := $(foreach lib,$(STATIC_LIBS),$($(_MODULE)_TDIR)/$(LIB_PRE)$(lib)$(LIB_EXT))
$(_MODULE)_SHARED_LIBS := $(foreach lib,$(SHARED_LIBS),$($(_MODULE)_TDIR)/$(LIB_PRE)$(lib)$(DSO_EXT))

$(_MODULE)_VINCLUDES := $(addprefix -I,$(wildcard $($(_MODULE)_IDIRS)))
$(_MODULE)_VDEFINES  := $(addprefix -D,$(strip $(DEFS)))
$(_MODULE)_VFLAGS    := $(strip $(VFLAGS))
$(_MODULE)_VJSON_FLAGS := $(filter-out --binary --build --cc --sc --exe --lint-only,$($(_MODULE)_VFLAGS))

$(_MODULE)_VCFLAGS   := $(strip $(addprefix -I,$(wildcard $($(_MODULE)_IDIRS))) $(addprefix -D,$(strip $(DEFS))) $(CFLAGS) $(CXXFLAGS))
$(_MODULE)_VLDFLAGS  := $(strip $(addprefix -L,$($(_MODULE)_LDIRS)) $(LDFLAGS) $(addprefix -l,$(STATIC_LIBS) $(SYS_STATIC_LIBS) $(SHARED_LIBS) $(SYS_SHARED_LIBS)))

ifneq ($(strip $(VMODE)),)
$(_MODULE)_VMODE := $(strip $(VMODE))
else ifneq ($($(_MODULE)_CPPSRCS),)
$(_MODULE)_VMODE := exe
else
$(_MODULE)_VMODE := binary
endif

$(_MODULE)_VMDIR       := $($(_MODULE)_ODIR)/obj_dir
$(_MODULE)_VLINT_STAMP := $($(_MODULE)_ODIR)/$($(_MODULE)_TOP).lint_pass
$(_MODULE)_VJSON       := $($(_MODULE)_ODIR)/$($(_MODULE)_TOP).tree.json
$(_MODULE)_VMETA       := $($(_MODULE)_ODIR)/$($(_MODULE)_TOP).tree.meta.json
$(_MODULE)_SCHEM_DIR   := $($(_MODULE)_ODIR)/schem
$(_MODULE)_SCHEM_HTML  := $($(_MODULE)_SCHEM_DIR)/index.html
$(_MODULE)_OSSSCHEM_FLAGS := $(strip $(OSSSCHEM_FLAGS))
$(_MODULE)_SCHEM_SOURCES  := $(addprefix --sources ,$(sort $(wildcard $($(_MODULE)_SDIR) $($(_MODULE)_IDIRS))))

ifeq ($($(_MODULE)_VMODE),lib)
$(_MODULE)_OUT := $(LIB_PRE)$($(_MODULE)_TARGET)$(LIB_EXT)
$(_MODULE)_BIN := $($(_MODULE)_TDIR)/$($(_MODULE)_OUT)
else ifeq ($($(_MODULE)_VMODE),lint)
$(_MODULE)_OUT := $($(_MODULE)_TOP).lint_pass
$(_MODULE)_BIN := $($(_MODULE)_VLINT_STAMP)
else ifneq ($(filter $($(_MODULE)_VMODE),exe binary),)
$(_MODULE)_OUT := $($(_MODULE)_TARGET)$(EXE_EXT)
$(_MODULE)_BIN := $($(_MODULE)_TDIR)/$($(_MODULE)_OUT)
else
$(error Unknown VMODE '$($(_MODULE)_VMODE)' for verilator module $(_MODULE); expected exe, binary, lib, or lint)
endif

define $(_MODULE)_VERILATOR

build:: $($(_MODULE)_BIN)

ifeq ($($(_MODULE)_VMODE),exe)
$($(_MODULE)_BIN): $($(_MODULE)_VSRCS) $($(_MODULE)_CPPSRCS) $($(_MODULE)_VHDRS) $($(_MODULE)_STATIC_LIBS) $($(_MODULE)_SHARED_LIBS) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_ODIR)/.gitignore $($(_MODULE)_TDIR)/.gitignore
	$(PRINT) [VERILATOR] Building C++ simulation $($(_MODULE)_OUT) top=$($(_MODULE)_TOP)
	$(Q)$(VERILATOR) --cc --exe --build -j 0 --Mdir "$($(_MODULE)_VMDIR)" --top-module $($(_MODULE)_TOP) \
		$($(_MODULE)_VINCLUDES) $($(_MODULE)_VDEFINES) $($(_MODULE)_VFLAGS) \
		$(if $($(_MODULE)_VCFLAGS),-CFLAGS "$($(_MODULE)_VCFLAGS)") \
		$(if $($(_MODULE)_VLDFLAGS),-LDFLAGS "$($(_MODULE)_VLDFLAGS)") \
		-o "$($(_MODULE)_BIN)" $($(_MODULE)_VSRCS) $($(_MODULE)_CPPSRCS)
else ifeq ($($(_MODULE)_VMODE),binary)
$($(_MODULE)_BIN): $($(_MODULE)_VSRCS) $($(_MODULE)_VHDRS) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_ODIR)/.gitignore $($(_MODULE)_TDIR)/.gitignore
	$(PRINT) [VERILATOR] Building SV binary $($(_MODULE)_OUT) top=$($(_MODULE)_TOP)
	$(Q)$(VERILATOR) --binary -j 0 --Mdir "$($(_MODULE)_VMDIR)" --top-module $($(_MODULE)_TOP) \
		$($(_MODULE)_VINCLUDES) $($(_MODULE)_VDEFINES) $($(_MODULE)_VFLAGS) \
		$(if $($(_MODULE)_VCFLAGS),-CFLAGS "$($(_MODULE)_VCFLAGS)") \
		$(if $($(_MODULE)_VLDFLAGS),-LDFLAGS "$($(_MODULE)_VLDFLAGS)") \
		-o "$($(_MODULE)_BIN)" $($(_MODULE)_VSRCS)
else ifeq ($($(_MODULE)_VMODE),lib)
$($(_MODULE)_BIN): $($(_MODULE)_VSRCS) $($(_MODULE)_VHDRS) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_ODIR)/.gitignore $($(_MODULE)_TDIR)/.gitignore
	$(PRINT) [VERILATOR] Building library $($(_MODULE)_OUT) top=$($(_MODULE)_TOP)
	$(Q)$(VERILATOR) --cc --build -j 0 --Mdir "$($(_MODULE)_VMDIR)" --top-module $($(_MODULE)_TOP) \
		$($(_MODULE)_VINCLUDES) $($(_MODULE)_VDEFINES) $($(_MODULE)_VFLAGS) \
		$(if $($(_MODULE)_VCFLAGS),-CFLAGS "$($(_MODULE)_VCFLAGS)") \
		$($(_MODULE)_VSRCS)
	$(Q)$(COPY) "$($(_MODULE)_VMDIR)/V$($(_MODULE)_TOP)__ALL.a" "$($(_MODULE)_BIN)"
endif

$($(_MODULE)_VLINT_STAMP): $($(_MODULE)_VSRCS) $($(_MODULE)_VHDRS) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_ODIR)/.gitignore
	$(PRINT) [VERILATOR] Linting $($(_MODULE)_TOP)
	$(Q)$(VERILATOR) --lint-only --Mdir "$($(_MODULE)_ODIR)/lint_dir" --top-module $($(_MODULE)_TOP) \
		$($(_MODULE)_VINCLUDES) $($(_MODULE)_VDEFINES) $($(_MODULE)_VJSON_FLAGS) \
		$($(_MODULE)_VSRCS)
	$(Q)$(TOUCH) "$($(_MODULE)_VLINT_STAMP)"

.PHONY: $(_MODULE)_lint $($(_MODULE)_TARGET)_lint
$(_MODULE)_lint:: $($(_MODULE)_VLINT_STAMP)
$($(_MODULE)_TARGET)_lint:: $(_MODULE)_lint
lint:: $(_MODULE)_lint

$($(_MODULE)_VJSON): $($(_MODULE)_VSRCS) $($(_MODULE)_VHDRS) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_ODIR)/.gitignore
	$(PRINT) [VERILATOR] Elaborating JSON for $($(_MODULE)_TOP)
	$(Q)$(VERILATOR) --json-only --Mdir "$($(_MODULE)_ODIR)/json_dir" --top-module $($(_MODULE)_TOP) \
		--json-only-output "$($(_MODULE)_VJSON)" \
		--json-only-meta-output "$($(_MODULE)_VMETA)" \
		$($(_MODULE)_VINCLUDES) $($(_MODULE)_VDEFINES) $($(_MODULE)_VJSON_FLAGS) \
		$($(_MODULE)_VSRCS)

$($(_MODULE)_SCHEM_HTML): $($(_MODULE)_VJSON) | $($(_MODULE)_ODIR)/.gitignore
	$(PRINT) [OSSSCHEM] Building schematic for $($(_MODULE)_TOP)
	$(Q)"$(OSSSCHEM)" build --json --top $($(_MODULE)_TOP) --out-dir "$($(_MODULE)_SCHEM_DIR)" \
		$($(_MODULE)_SCHEM_SOURCES) $($(_MODULE)_OSSSCHEM_FLAGS) \
		"$($(_MODULE)_VJSON)" "$($(_MODULE)_VMETA)"

.PHONY: $(_MODULE)_schem $($(_MODULE)_TARGET)_schem $(_MODULE)_schem_open $($(_MODULE)_TARGET)_schem_open
$(_MODULE)_schem:: $($(_MODULE)_SCHEM_HTML)
$($(_MODULE)_TARGET)_schem:: $(_MODULE)_schem
schem:: $(_MODULE)_schem

$(_MODULE)_schem_open:: $($(_MODULE)_SCHEM_HTML)
	$(PRINT) [OSSSCHEM] Opening $($(_MODULE)_SCHEM_HTML)
	$(Q)"$(OSSSCHEM)" open "$($(_MODULE)_SCHEM_HTML)"
$($(_MODULE)_TARGET)_schem_open:: $(_MODULE)_schem_open
schem_open:: $(_MODULE)_schem_open

clean_schem::
	$(PRINT) Cleaning schematic outputs for $(_MODULE)
	-$(Q)$(CLEANDIR) "$($(_MODULE)_SCHEM_DIR)" "$($(_MODULE)_ODIR)/json_dir"
	-$(Q)$(CLEAN) "$($(_MODULE)_VJSON)" "$($(_MODULE)_VMETA)"

endef
