# Copyright (C) 2011 Erik Rainey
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

# Set the default values if not defined or empty string
ifndef VERSION
VERSION := 1.0
else ifeq ($(VERSION),)
VERSION := 1.0
endif

POST_MODULE_PLUGINS:=$(call rwildcard,$(CONCERTO_ROOT)/components/post-module-plugins/,*.mak)
ifeq ($(SHOW_MAKEDEBUG),1)
$(info POST_MODULE_PLUGINS=$(POST_MODULE_PLUGINS))
endif
-include $(POST_MODULE_PLUGINS)

-include $(CONCERTO_ROOT)/packages.mak

# Users may use the new syntax of all variables starting with "MODULE_" but may not quite
# yet so don't erase the value if it's set.
#$(foreach mvar,$(_MODULE_VARS),$(if $(MODULE_$(mvar)),,$(eval MODULE_$(mvar):=$(value $(mvar)))))

ifeq ($(SHOW_MAKEDEBUG),1)
$(info #### $(_MODULE) ########################################################)
$(foreach mvar,$(sort $(CONCERTO_VARIABLES)),\
	$(if $(value $(mvar)),\
		$(info $(mvar)=$(value $(mvar)))))
$(foreach mvar,$(sort $(filter MODULE_%,$(.VARIABLES))), \
	$(if $(value $(mvar)),\
		$(info $(mvar)=$(value $(mvar)))))
endif

ifeq ($(strip $(TARGETTYPE)),prebuilt)
ifeq ($(strip $(TARGET)),)
TARGET := $(notdir $(strip $(PREBUILT)))
endif
endif

$(_MODULE)_TARGET := $(TARGET)
CONCERTO_TARGETS += $(if $(filter $(CONCERTO_TARGETS),$(TARGET)),,$($(_MODULE)_TARGET))

# Add the paths from the makefile
$(_MODULE)_IDIRS += $(SYSIDIRS) $(IDIRS)
$(_MODULE)_LDIRS += $(LDIRS) $($(TARGET_COMBO_NAME)_LDIRS) $(SYSLDIRS)

# Add any additional libraries which are in this build system
$(_MODULE)_STATIC_LIBS += $(STATIC_LIBS)
$(if $(filter library,$(TARGETTYPE)),\
	$(eval $(TARGET)_DEPENDENT_LIBS=$($(_MODULE)_STATIC_LIBS) \
		$(foreach lib,$($(_MODULE)_STATIC_LIBS),$($(lib)_DEPENDENT_LIBS) )) \
	,)
$(_MODULE)_SHARED_LIBS += $(SHARED_LIBS)
$(_MODULE)_SYS_STATIC_LIBS += $(SYS_STATIC_LIBS)
$(_MODULE)_SYS_SHARED_LIBS += $(SYS_SHARED_LIBS)
$(_MODULE)_BINS := $(strip $($(_MODULE)_BINS) $(BINS))
$(_MODULE)_INCS := $(strip $($(_MODULE)_INCS) $(INCS))
ifdef INC_SUBPATH
$(_MODULE)_INC_SUBPATH := $(INC_SUBPATH)
else
$(_MODULE)_INC_SUBPATH := $(TARGET)
endif
$(_MODULE)_HEADERS := $(HEADERS)

# Copy over the rest of the variables
$(_MODULE)_TYPE := $(strip $(TARGETTYPE))
$(_MODULE)_TDEFS := $(TARGET_DEFS)
$(_MODULE)_DEFS := $(SYSDEFS) $(DEFS) $($(TARGET_COMBO_NAME)_DEFS)
$(_MODULE)_TESTPRGM := $(TESTPRGM)
$(_MODULE)_TESTOPTS := $(TESTOPTS)
$(_MODULE)_TESTPATH := $(if $(strip $(TESTPATH)),$(strip $(TESTPATH)),.)
$(_MODULE)_EXPECTED_ERROR := $(strip $(EXPECTED_ERROR))
$(_MODULE)_VERSION := $(VERSION)

# Set the Install Path
$(_MODULE)_INSTALL_PATH := $(call norm_path,$(INSTALL_PATH))

# Create a big list of all sources files
$(_MODULE)_SRCS := $(strip $(CSOURCES) $(CPPSOURCES) $(ASSEMBLY) $(SOURCES))

NEEDS_COMPILER:=
NEEDS_INSTALL :=

ifneq ($(SKIPBUILD),1)

ifeq ($($(_MODULE)_TYPE),library)
	NEEDS_COMPILER=1
	# no install for libs
else ifeq ($($(_MODULE)_TYPE),dsmo)
	NEEDS_COMPILER=1
	NEEDS_INSTALL=1
else ifeq ($($(_MODULE)_TYPE),exe)
	NEEDS_COMPILER=1
	NEEDS_INSTALL=1
else ifeq ($($(_MODULE)_TYPE),negative_compile)
	NEEDS_COMPILER=1
	# no install for negative_compile
else ifeq ($($(_MODULE)_TYPE),jar)
	include $(CONCERTO_ROOT)/compilers/java.mak
else ifeq ($($(_MODULE)_TYPE),opencl_kernel)
	include $(CONCERTO_ROOT)/compilers/opencl.mak
else ifeq ($($(_MODULE)_TYPE),deb)
	include $(CONCERTO_ROOT)/tools/dpkg.mak
else ifeq ($($(_MODULE)_TYPE),tar)
	include $(CONCERTO_ROOT)/tools/tar.mak
else ifeq ($($(_MODULE)_TYPE),doxygen)
	include $(CONCERTO_ROOT)/tools/doxygen.mak
else ifeq ($($(_MODULE)_TYPE),latex)
	include $(CONCERTO_ROOT)/tools/latex.mak
else ifeq ($($(_MODULE)_TYPE),verilator)
	include $(CONCERTO_ROOT)/tools/verilator.mak
else ifeq ($($(_MODULE)_TYPE),prebuilt)
	NEEDS_COMPILER=0
	NEEDS_INSTALL=1
_PREBUILT := $(strip $(PREBUILT))
ifeq ($(_PREBUILT),)
$(error PREBUILT is not defined for prebuilt module $(_MODULE) in $(THIS_MAKEFILE))
endif
ifeq ($(suffix $($(_MODULE)_TARGET)),$(suffix $(_PREBUILT)))
$(_MODULE)_OUT := $($(_MODULE)_TARGET)
else
$(_MODULE)_OUT := $($(_MODULE)_TARGET)$(suffix $(_PREBUILT))
endif
$(_MODULE)_BIN := $($(_MODULE)_TDIR)/$($(_MODULE)_OUT)
$(_MODULE)_SRCS := $(_PREBUILT)
ifneq ($(or $(filter /%,$(_PREBUILT)),$(findstring :,$(_PREBUILT))),)
$(_MODULE)_PREBUILT_SRC := $(_PREBUILT)
else
$(_MODULE)_PREBUILT_SRC := $($(_MODULE)_SDIR)/$(_PREBUILT)
endif
define $(_MODULE)_BUILD
build:: $($(_MODULE)_BIN)
endef
else
$(error Unknown module type $($(_MODULE)_TYPE) from $(THIS_MAKEFILE))
# \todo add new build types here!
endif

ifeq ($(NEEDS_COMPILER),1)
# which compiler does this need?
ifeq ($(SHOW_MAKEDEBUG),1)
    $(info Using HOST_COMPILER = '$(HOST_COMPILER)' for $(_MODULE))
endif

ifdef LOGFILE
LOGGING:= $(REDIR)$(LOGFILE)
else
LOGGING:=
endif

ifeq ($(HOST_COMPILER),GCC)
	include $(CONCERTO_ROOT)/compilers/gcc.mak
else ifeq ($(HOST_COMPILER),CLANG)
	include $(CONCERTO_ROOT)/compilers/clang.mak
else ifeq ($(HOST_COMPILER),CL)
	include $(CONCERTO_ROOT)/compilers/cl.mak
else ifeq ($(HOST_COMPILER),RVCT)
	include $(CONCERTO_ROOT)/compilers/rvct.mak
else ifeq ($(HOST_COMPILER),CGT6X)
	include $(CONCERTO_ROOT)/compilers/cgt6x.mak
else ifeq ($(HOST_COMPILER),CGTPRU)
	include $(CONCERTO_ROOT)/compilers/cgtpru.mak
else ifeq ($(HOST_COMPILER),QCC)
	include $(CONCERTO_ROOT)/compilers/qcc.mak
else ifeq ($(HOST_COMPILER),TMS470)
	include $(CONCERTO_ROOT)/compilers/tms470.mak
else ifeq ($(HOST_COMPILER),TIARMCGT)
	include $(CONCERTO_ROOT)/compilers/tiarmcgt.mak
else ifeq ($(HOST_COMPILER),NVCC)
	include $(CONCERTO_ROOT)/compilers/nvcc.mak
else ifeq ($(HOST_COMPILER),)
$(error HOST_COMPILER $(origin HOST_COMPILER))
else ifeq ($(filter $(HOST_COMPILER),$(CONCERTO_COMPILERS)),)
$(error HOST_COMPILER => $(HOST_COMPILER) is unknown)
endif

ifeq ($($(_MODULE)_TYPE),negative_compile)
$(_MODULE)_OUT :=
$(_MODULE)_BIN :=
$(_MODULE)_NEG_STAMPS := $(addsuffix .neg_pass,$(basename $($(_MODULE)_OBJS)))
ifeq ($(HOST_COMPILER),NVCC)
$(_MODULE)_NEG_CC := $(NVCC) --std=$($(_MODULE)_C_STD) -dc $($(_MODULE)_CFLAGS)
$(_MODULE)_NEG_CP := $(NVCC) --std=$($(_MODULE)_CPP_STD) -dc $($(_MODULE)_CXXFLAGS)
else ifeq ($(HOST_COMPILER),CL)
$(_MODULE)_NEG_CC := $(CC) $(if $($(_MODULE)_C_STD),/std:$($(_MODULE)_C_STD)) $($(_MODULE)_CFLAGS)
$(_MODULE)_NEG_CP := $(CP) $(if $($(_MODULE)_CPP_STD),/std:$($(_MODULE)_CPP_STD)) $($(_MODULE)_CXXFLAGS)
else ifeq ($(HOST_COMPILER),QCC)
$(_MODULE)_NEG_CC := $(CC) -std=$($(_MODULE)_C_STD) $($(_MODULE)_CFLAGS)
$(_MODULE)_NEG_CP := $(CP) $(if $($(_MODULE)_CPP_STD),-std=$($(_MODULE)_CPP_STD)) $($(_MODULE)_CXXFLAGS)
else
$(_MODULE)_NEG_CC := $(CC) $(if $($(_MODULE)_C_STD),-std=$($(_MODULE)_C_STD)) $($(_MODULE)_CFLAGS)
$(_MODULE)_NEG_CP := $(CP) $(if $($(_MODULE)_CPP_STD),-std=$($(_MODULE)_CPP_STD)) $($(_MODULE)_CXXFLAGS)
endif
endif
endif

ifeq ($(NEEDS_INSTALL),1)
ifeq ($(TARGET_OS),Windows_NT)
	include $(CONCERTO_ROOT)/os/windows.mak
else
	include $(CONCERTO_ROOT)/os/posix.mak
endif
endif

else # SKIPBUILD=1

$(info Build Skipped for $(_MODULE):$($(_MODULE)_TARGET))

endif  # ifneq SKIPBUILD

# Reset Skipbuild
SKIPBUILD:=

###################################################
# RULES
###################################################

.PHONY: $(_MODULE)_copy
# assume that $2 is a directory name
define $(_MODULE)_copy_op
$(_MODULE)_copy:: $(1)
	$(Q)$(MKDIR) $(2)
	$(Q)$(COPY) $(1) $(2)
endef

.PHONY: $(_MODULE)_output
define $(_MODULE)_output_list
$(_MODULE)_output::
	@echo $(1)
endef

$(foreach bin,$($(_MODULE)_BIN),$(eval $(call $(_MODULE)_output_list,$(bin))))

.PHONY: $(TARGET)
$(TARGET):: $(_MODULE)

.PHONY: $(_MODULE)
$(_MODULE):: $($(_MODULE)_BIN)

ifneq ($($(_MODULE)_TESTPRGM),)
TESTABLE_MODULES += $(_MODULE)
MEMCHECK_MODULES += $(_MODULE)
TESTABLE_TARGETS += $($(_MODULE)_TARGET)
.PHONY: $(_MODULE).test $(_MODULE).memcheck

define $(_MODULE)_TESTCASE
$(_MODULE).test:: $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM)
	$(PRINT) Running $(if $(TEST_RUNNER),$(TEST_RUNNER) )$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
ifeq ($(HOST_OS),Windows_NT)
	$(Q)cd $($(_MODULE)_TESTPATH) && PATH=$(PATH)\;$($(_MODULE)_TDIR) $(TEST_RUNNER) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
else ifeq ($(HOST_OS),DARWIN)
	$(Q)cd $($(_MODULE)_TESTPATH) && DYLD_LIBRARY_PATH=$($(_MODULE)_TDIR) $(TEST_RUNNER) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
else
	$(Q)cd $($(_MODULE)_TESTPATH) && LD_LIBRARY_PATH=$($(_MODULE)_TDIR) $(TEST_RUNNER) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
endif

$(_MODULE).memcheck:: $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM)
	$(PRINT) Running $(MEMCHECK) $($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
ifeq ($(HOST_OS),Windows_NT)
	$(Q)cd $($(_MODULE)_TESTPATH) && PATH=$(PATH)\;$($(_MODULE)_TDIR) $(MEMCHECK) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
else ifeq ($(HOST_OS),DARWIN)
	$(Q)cd $($(_MODULE)_TESTPATH) && DYLD_LIBRARY_PATH=$($(_MODULE)_TDIR) $(MEMCHECK) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
else
	$(Q)cd $($(_MODULE)_TESTPATH) && LD_LIBRARY_PATH=$($(_MODULE)_TDIR) $(MEMCHECK) $($(_MODULE)_TDIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
endif

endef

$(eval $(call $(_MODULE)_TESTCASE))

ifeq ($(NEEDS_INSTALL),1)
INSTALLCHECK_MODULES += $(_MODULE)
.PHONY: $(_MODULE).installcheck
$(_MODULE)_INST_LIBDIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_LIB))
define $(_MODULE)_INSTALLCHECK
$(_MODULE).installcheck::
	$(PRINT) Checking installed $(if $(TEST_RUNNER),$(TEST_RUNNER) )$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_TESTPRGM) $($(_MODULE)_TESTOPTS)
ifeq ($(HOST_OS),Windows_NT)
	$(Q)cd $($(_MODULE)_TESTPATH) && PATH=$(PATH)\;$($(_MODULE)_INST_LIBDIR) $(TEST_RUNNER) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_TESTPRGM)" $($(_MODULE)_TESTOPTS)
else ifeq ($(HOST_OS),DARWIN)
	$(Q)cd $($(_MODULE)_TESTPATH) && DYLD_LIBRARY_PATH="$($(_MODULE)_INST_LIBDIR)" $(TEST_RUNNER) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_TESTPRGM)" $($(_MODULE)_TESTOPTS)
else
	$(Q)cd $($(_MODULE)_TESTPATH) && LD_LIBRARY_PATH="$($(_MODULE)_INST_LIBDIR)" $(TEST_RUNNER) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_TESTPRGM)" $($(_MODULE)_TESTOPTS)
endif
endef

$(eval $(call $(_MODULE)_INSTALLCHECK))
endif
endif

ifeq ($(COVERAGE),1)
ifneq ($(filter $($(_MODULE)_TYPE),library dsmo exe),)
ifneq ($($(_MODULE)_OBJS),)
COVERAGE_MODULES += $(_MODULE)
$(_MODULE)_COVDIR := $($(_MODULE)_TDIR)/coverage/$(_MODULE_NAME)

define $(_MODULE)_COVERAGE
.PHONY: $(_MODULE).coverage $(_MODULE)_clean_coverage
$(_MODULE).coverage:: test
	$(PRINT) Generating coverage for $(_MODULE) in $($(_MODULE)_COVDIR)
	$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_COVDIR))
ifeq ($(HOST_OS),Windows_NT)
	$(Q)cd $(call PATH_CONV,$($(_MODULE)_COVDIR)) && $(foreach obj,$($(_MODULE)_OBJS),if exist $(call PATH_CONV,$(basename $(obj)).gcno) $($(_MODULE)_GCOV) $(call PATH_CONV,$(basename $(obj)).gcno) &) rem
else
	$(Q)cd $($(_MODULE)_COVDIR) && for gcno in $(foreach obj,$($(_MODULE)_OBJS),$(basename $(obj)).gcno); do if [ -f "$$$$gcno" ]; then $($(_MODULE)_GCOV) "$$$$gcno"; fi; done
endif

$(_MODULE)_clean_coverage::
	$(PRINT) Cleaning coverage for $(_MODULE)
	-$(Q)$(CLEANDIR) $(call PATH_CONV,$($(_MODULE)_COVDIR))

$(_MODULE)_clean:: $(_MODULE)_clean_coverage
endef

$(eval $(call $(_MODULE)_COVERAGE))
endif
endif
endif

ifeq ($($(_MODULE)_TYPE),library)

define $(_MODULE)_BUILD_LIB
$($(_MODULE)_BIN): $($(_MODULE)_OBJS) $($(_MODULE)_STATIC_LIBS)
	$(PRINT) Linking $$@
	-$(Q)$(call $(_MODULE)_LINK_LIB) $(LOGGING)
endef

$(eval $(call $(_MODULE)_BUILD_LIB))
$(eval $(call $(_MODULE)_INSTALL))
$(eval $(call $(_MODULE)_BUILD))
$(eval $(call $(_MODULE)_UNINSTALL))
$(if $($(_MODULE)_BIN), \
	$(if $(RELEASE_DIR), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/lib)),))

else ifeq ($($(_MODULE)_TYPE),exe)

define $(_MODULE)_BUILD_EXE
$($(_MODULE)_BIN): $($(_MODULE)_OBJS) $($(_MODULE)_STATIC_LIBS) $($(_MODULE)_SHARED_LIBS) $($(_MODULE)_DEPS)
	$(PRINT) Linking $$@
	-$(Q)$(call $(_MODULE)_LINK_EXE,$(call dependent-static-libs,$(_MODULE))) $(LOGGING)
endef

$(eval $(call $(_MODULE)_BUILD_EXE))
$(eval $(call $(_MODULE)_INSTALL))
$(eval $(call $(_MODULE)_BUILD))
$(eval $(call $(_MODULE)_UNINSTALL))
$(if $($(_MODULE)_BIN), \
	$(if $(RELEASE_DIR), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/bin)),))

else ifeq ($($(_MODULE)_TYPE),dsmo)

define $(_MODULE)_BUILD_DSO
$($(_MODULE)_BIN): $($(_MODULE)_OBJS) $($(_MODULE)_STATIC_LIBS) $($(_MODULE)_SHARED_LIBS) $($(_MODULE)_DEPS)
	$(PRINT) Linking $$@
	$(Q)$(call $(_MODULE)_LINK_DSO) $(LOGGING)
	-$(Q)$(call $(_MODULE)_LN_DSO)
endef

$(eval $(call $(_MODULE)_BUILD_DSO))
$(eval $(call $(_MODULE)_INSTALL))
$(eval $(call $(_MODULE)_BUILD))
$(eval $(call $(_MODULE)_UNINSTALL))
$(if $($(_MODULE)_BIN), \
	$(if $(RELEASE_DIR), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN).$($(_MODULE)_VERSION), $(RELEASE_DIR)/lib)) \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/lib)),))

else ifeq ($($(_MODULE)_TYPE),objects)

$($(_MODULE)_BIN): $($(_MODULE)_OBJS)

else ifeq ($($(_MODULE)_TYPE),negative_compile)

ifneq ($($(_MODULE)_NEG_STAMPS),)
TESTABLE_MODULES += $(_MODULE)
TESTABLE_TARGETS += $($(_MODULE)_TARGET)

define $(_MODULE)_NEG_DEPEND
$(1): $(dir $(1)).gitignore
endef

$(foreach stamp,$($(_MODULE)_NEG_STAMPS),$(eval $(call $(_MODULE)_NEG_DEPEND,$(stamp))))

define $(_MODULE)_NEGATIVE_COMPILE
.PHONY: $(_MODULE).test
$(_MODULE):: $($(_MODULE)_NEG_STAMPS)
$(_MODULE).test:: $($(_MODULE)_NEG_STAMPS)

$(ODIR)/%.neg_pass: $(SDIR)/%.c $($(_MODULE)_DEP_HEADERS) $(SDIR)/$(SUBMAKEFILE) $(CONCERTO_ROOT)/tools/neg_compile.sh
	$(PRINT) [NEG] Checking expected compile failure for $$(notdir $$<)
	$(Q)sh $(CONCERTO_ROOT)/tools/neg_compile.sh "$$<" "$(ODIR)/$$*.err" "$$@" "$(ODIR)/$$*$(OBJ_EXT)" "$($(_MODULE)_EXPECTED_ERROR)" -- $($(_MODULE)_NEG_CC) "$$<" $(if $(filter CL,$(HOST_COMPILER)),/Fo"$(ODIR)/$$*$(OBJ_EXT)",-o "$(ODIR)/$$*$(OBJ_EXT)")

$(ODIR)/%.neg_pass: $(SDIR)/%.cpp $($(_MODULE)_DEP_HEADERS) $(SDIR)/$(SUBMAKEFILE) $(CONCERTO_ROOT)/tools/neg_compile.sh
	$(PRINT) [NEG] Checking expected compile failure for $$(notdir $$<)
	$(Q)sh $(CONCERTO_ROOT)/tools/neg_compile.sh "$$<" "$(ODIR)/$$*.err" "$$@" "$(ODIR)/$$*$(OBJ_EXT)" "$($(_MODULE)_EXPECTED_ERROR)" -- $($(_MODULE)_NEG_CP) "$$<" $(if $(filter CL,$(HOST_COMPILER)),/Fo"$(ODIR)/$$*$(OBJ_EXT)",-o "$(ODIR)/$$*$(OBJ_EXT)")

$(ODIR)/%.neg_pass: $(SDIR)/%.cc $($(_MODULE)_DEP_HEADERS) $(SDIR)/$(SUBMAKEFILE) $(CONCERTO_ROOT)/tools/neg_compile.sh
	$(PRINT) [NEG] Checking expected compile failure for $$(notdir $$<)
	$(Q)sh $(CONCERTO_ROOT)/tools/neg_compile.sh "$$<" "$(ODIR)/$$*.err" "$$@" "$(ODIR)/$$*$(OBJ_EXT)" "$($(_MODULE)_EXPECTED_ERROR)" -- $($(_MODULE)_NEG_CP) "$$<" $(if $(filter CL,$(HOST_COMPILER)),/Fo"$(ODIR)/$$*$(OBJ_EXT)",-o "$(ODIR)/$$*$(OBJ_EXT)")

$(ODIR)/%.neg_pass: $(SDIR)/%.cxx $($(_MODULE)_DEP_HEADERS) $(SDIR)/$(SUBMAKEFILE) $(CONCERTO_ROOT)/tools/neg_compile.sh
	$(PRINT) [NEG] Checking expected compile failure for $$(notdir $$<)
	$(Q)sh $(CONCERTO_ROOT)/tools/neg_compile.sh "$$<" "$(ODIR)/$$*.err" "$$@" "$(ODIR)/$$*$(OBJ_EXT)" "$($(_MODULE)_EXPECTED_ERROR)" -- $($(_MODULE)_NEG_CP) "$$<" $(if $(filter CL,$(HOST_COMPILER)),/Fo"$(ODIR)/$$*$(OBJ_EXT)",-o "$(ODIR)/$$*$(OBJ_EXT)")
endef

$(eval $(call $(_MODULE)_NEGATIVE_COMPILE))
endif

else ifeq ($($(_MODULE)_TYPE),prebuilt)

ifneq ($($(_MODULE)_BIN),)
# Copy the prebuilt file to the target output directory and update its timestamp
# so Make dependency tracking works properly (cp -a on POSIX and copy on Windows
# both preserve the source timestamp).
define $(_MODULE)_PREBUILT
$($(_MODULE)_BIN): $($(_MODULE)_PREBUILT_SRC) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) | $($(_MODULE)_TDIR)/.gitignore
	$(PRINT) Copying Prebuilt binary $($(_MODULE)_PREBUILT_SRC) to $($(_MODULE)_BIN)
	$(Q)$(COPY) $(call PATH_CONV,$($(_MODULE)_PREBUILT_SRC)) $(call PATH_CONV,$($(_MODULE)_BIN))
ifeq ($(HOST_OS),Windows_NT)
	$(Q)cd $(call PATH_CONV,$($(_MODULE)_TDIR)) && $(COPY) $(call PATH_CONV,$($(_MODULE)_BIN))+,,
else
	$(Q)$(TOUCH) $(call PATH_CONV,$($(_MODULE)_BIN))
endif
endef

$(eval $(call $(_MODULE)_PREBUILT))
$(eval $(call $(_MODULE)_INSTALL))
$(eval $(call $(_MODULE)_BUILD))
$(eval $(call $(_MODULE)_UNINSTALL))
$(if $(RELEASE_DIR), \
	$(if $(filter $(suffix $($(_MODULE)_OUT)),$(LIB_EXT) $(DSO_EXT)), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/lib)), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/bin))),)
endif

else ifeq ($($(_MODULE)_TYPE),jar)

$(eval $(call $(_MODULE)_BUILD))
$(if $($(_MODULE)_BIN), \
	$(if $(RELEASE_DIR), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/lib)),))

else ifneq ($(filter $($(_MODULE)_TYPE),deb tar),)

$(eval $(call $(_MODULE)_PACKAGE))

else ifeq ($($(_MODULE)_TYPE),doxygen)

$(eval $(call $(_MODULE)_DOCUMENTS))

else ifeq ($($(_MODULE)_TYPE),latex)

# $($(_MODULE)_COMPILE_TOOLS) will pickup the rules

else ifeq ($($(_MODULE)_TYPE),verilator)

$(eval $(call $(_MODULE)_VERILATOR))
$(if $($(_MODULE)_BIN), \
	$(if $(RELEASE_DIR), \
		$(eval $(call $(_MODULE)_copy_op, $($(_MODULE)_BIN), $(RELEASE_DIR)/bin)),))

endif

define $(_MODULE)_PLATFORM_DEPS
.PHONY: $($(_MODULE)_PLATFORM_LIBS)
endef

$(eval $(call $(_MODULE)_PLATFORM_DEPS))

define $(_MODULE)_CLEAN
.PHONY: clean_target clean $(_MODULE)_clean $(_MODULE)_clean_target
clean_target:: $(_MODULE)_clean_target
clean:: $(_MODULE)_clean

$(_MODULE)_clean_target::
	$(PRINT) Cleaning $(_MODULE) target $($(_MODULE)_BIN)
	-$(Q)$(CLEAN) $(call PATH_CONV,$($(_MODULE)_BIN))
ifneq ($($(_MODULE)_MAP),)
	$(PRINT) Cleaning $(_MODULE) target mapfile $($(_MODULE)_MAP)
	-$(Q)$(CLEAN) $(call PATH_CONV,$($(_MODULE)_MAP))
endif

$(_MODULE)_clean:: $(_MODULE)_clean_target
	$(PRINT) Cleaning $($(_MODULE)_ODIR)
	-$(Q)$(CLEANDIR) $(call PATH_CONV,$($(_MODULE)_ODIR))

endef

# Include compiler generated dependency rules
# Second rule is to support module source sub-directories
define $(_MODULE)_DEPEND
-include $(1).dep
$(1)$(2): $(dir $(1)).gitignore
endef

$(foreach obj,$($(_MODULE)_OBJS),$(eval $(call $(_MODULE)_DEPEND,$(basename $(obj)),$(suffix $(obj)))))
$(eval $(call $(_MODULE)_CLEAN))
$(eval $(call $(_MODULE)_CLEAN_LNK))
$(eval $(call $(_MODULE)_COMPILE_TOOLS))
$(eval $(call $(_MODULE)_ANALYZER))

define $(_MODULE)_VARDEF
$(_MODULE)_vars::
	$(PRINT) =============================================
	$(PRINT) _MODULE=$(_MODULE)
	$(PRINT) $(_MODULE)_TARGET=$($(_MODULE)_TARGET)
	$(PRINT) $(_MODULE)_BIN =$($(_MODULE)_BIN)
	$(PRINT) $(_MODULE)_OUT =$($(_MODULE)_OUT)
	$(PRINT) $(_MODULE)_TYPE=$($(_MODULE)_TYPE)
	$(PRINT) $(_MODULE)_OBJS=$($(_MODULE)_OBJS)
	$(PRINT) $(_MODULE)_SDIR=$($(_MODULE)_SDIR)
	$(PRINT) $(_MODULE)_ODIR=$($(_MODULE)_ODIR)
	$(PRINT) $(_MODULE)_TDIR=$($(_MODULE)_TDIR)
	$(PRINT) $(_MODULE)_SRCS=$($(_MODULE)_SRCS)
	$(PRINT) $(_MODULE)_IDIRS=$($(_MODULE)_IDIRS)
	$(PRINT) $(_MODULE)_LDIRS=$($(_MODULE)_LDIRS)
	$(PRINT) $(_MODULE)_STATIC_LIBS=$($(_MODULE)_STATIC_LIBS)
	$(PRINT) $(_MODULE)_SHARED_LIBS=$($(_MODULE)_SHARED_LIBS)
	$(PRINT) $(_MODULE)_SYS_STATIC_LIBS=$($(_MODULE)_SYS_STATIC_LIBS)
	$(PRINT) $(_MODULE)_SYS_SHARED_LIBS=$($(_MODULE)_SYS_SHARED_LIBS)
	$(PRINT) $(_MODULE)_CLASSES=$($(_MODULES)_CLASSES)
	$(PRINT) $(_MODULE)_TESTPRGM=$($(_MODULE)_TESTPRGM)
	$(PRINT) $(_MODULE)_TESTOPTS=$($(_MODULE)_TESTOPTS)
	$(PRINT) $(_MODULE)_TESTPATH=$($(_MODULE)_TESTPATH)
	$(PRINT) $(_MODULE)_DEFS=$($(_MODULE)_DEFS)
	$(PRINT) $(_MODULE)_C_STD=$($(_MODULE)_C_STD)
	$(PRINT) $(_MODULE)_CPP_STD=$($(_MODULE)_CPP_STD)
	$(PRINT) $(_MODULE)_CFLAGS=$($(_MODULE)_CFLAGS)
	$(PRINT) $(_MODULE)_CXXFLAGS=$($(_MODULE)_CXXFLAGS)
	$(PRINT) $(_MODULE)_INSTALL_BIN=$($(_MODULE)_INSTALL_BIN)
	$(PRINT) $(_MODULE)_INSTALL_LIB=$($(_MODULE)_INSTALL_LIB)
	$(PRINT) $(_MODULE)_INSTALL_INC=$($(_MODULE)_INSTALL_INC)
	$(PRINT) $(_MODULE)_INSTALL_PATH=$($(_MODULE)_INSTALL_PATH)
	$(PRINT) =============================================
endef

$(eval $(call $(_MODULE)_VARDEF))

ifeq ($(SHOW_MAKEDEBUG),1)
$(foreach mvar,$(sort $(filter $(_MODULE)_%,$(.VARIABLES))),$(if $(value $(mvar)),$(info $(mvar)=$(value $(mvar)))))
$(info #### $(_MODULE) ########################################################)
endif

# Now clear out the module variable for repeat definitions
_MODULE :=
