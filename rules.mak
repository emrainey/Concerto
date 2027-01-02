# Copyright (C) 2010 Erik Rainey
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

# Basic definitions for parsing and tokenizing
EMPTY:=
SPACE:=$(EMPTY) $(EMPTY)
COMMA:=$(EMPTY),$(EMPTY)
TOKENS=$(subst :,$(SPACE),$(1))
# Macros for text manipulation
lowercase = $(subst A,a,$(subst B,b,$(subst C,c,$(subst D,d,$(subst E,e,$(subst F,f,$(subst G,g,$(subst H,h,$(subst I,i,$(subst J,j,$(subst K,k,$(subst L,l,$(subst M,m,$(subst N,n,$(subst O,o,$(subst P,p,$(subst Q,q,$(subst R,r,$(subst S,s,$(subst T,t,$(subst U,u,$(subst V,v,$(subst W,w,$(subst X,x,$(subst Y,y,$(subst Z,z,$1))))))))))))))))))))))))))
uppercase = $(subst a,A,$(subst b,B,$(subst c,C,$(subst d,D,$(subst e,E,$(subst f,F,$(subst g,G,$(subst h,H,$(subst i,I,$(subst j,J,$(subst k,K,$(subst l,L,$(subst m,M,$(subst n,N,$(subst o,O,$(subst p,P,$(subst q,Q,$(subst r,R,$(subst s,S,$(subst t,T,$(subst u,U,$(subst v,V,$(subst w,W,$(subst x,X,$(subst y,Y,$(subst z,Z,$1))))))))))))))))))))))))))
rwildcard = $(foreach d,$(wildcard $1*),$(call rwildcard,$d/,$2) $(filter $(subst *,%,$2),$d))
concat    = $(subst $(SPACE),,$(1))
expand_tilde = $(if $(filter ~,$(1)),$(HOME),$(patsubst ~/%,$(HOME)/%,$(1)))
strip_slash  = $(if $(filter /,$(1)),/,$(patsubst %/,%,$(1)))
norm_path    = $(call strip_slash,$(call expand_tilde,$(strip $(1))))
join_destdir = $(if $(1),$(1)$(if $(filter /%,$(2)),$(2),/$(2)),$(2))
# Define all but don't do anything with it yet.
.PHONY: all
all::

# Remove the implicit rules for compiling.
.SUFFIXES:

# Define our pathing and default variable values
HOST_ROOT ?= $(abspath .)
BUILD_FOLDER ?= concerto
CONCERTO_ROOT ?= $(HOST_ROOT)/$(BUILD_FOLDER)
BUILD_OUTPUT ?= out
BUILD_TARGET ?= $(CONCERTO_ROOT)/target.mak
BUILD_PLATFORM ?= $(CONCERTO_ROOT)/platform.mak
BUILD_PROJECT ?= $(CONCERTO_ROOT)/project.mak
DIRECTORIES ?= source
ifeq ($(NO_OPTIMIZE),1)
TARGET_BUILD?=debug
else ifeq ($(FINAL_BUILD),1)
TARGET_BUILD?=production
else
TARGET_BUILD?=release
endif

# Define the prelude and finale files so that SUBMAKEFILEs know what they are
# And if the users go and make -f concerto.mak then it will not work right.
PRELUDE := $(CONCERTO_ROOT)/prelude.mak
FINALE  := $(CONCERTO_ROOT)/finale.mak
SUBMAKEFILE := concerto.mak

# Allows the commands to be printed out when invoked
ifeq ($(BUILD_DEBUG),1)
SHOW_COMMANDS:=1
SHOW_MAKEDEBUG:=1
endif

ifeq ($(SHOW_COMMANDS),1)
Q:=
else
Q:=@
endif

include $(CONCERTO_ROOT)/os.mak
include $(CONCERTO_ROOT)/machine.mak
include $(CONCERTO_ROOT)/shell.mak
include $(CONCERTO_ROOT)/scm.mak

# Optionally include any environment variables from local directory where the Makefile is called from
HOST_ENVIRONMENT ?= $(HOST_ROOT)/environment.mak
ifneq ($(wildcard $(HOST_ENVIRONMENT)),)
$(info Using $(HOST_ENVIRONMENT) for environment variables.)
-include $(HOST_ENVIRONMENT)
endif

# Snapshot user/environment install overrides before per-combo target.mak runs
_USER_PREFIX      := $(call norm_path,$(PREFIX))
_USER_DESTDIR     := $(call norm_path,$(DESTDIR))
_USER_INSTALL_BIN := $(call norm_path,$(INSTALL_BIN))
_USER_INSTALL_LIB := $(call norm_path,$(INSTALL_LIB))
_USER_INSTALL_INC := $(call norm_path,$(INSTALL_INC))

# Check for COMBOS, if none existed make a single COMBO
TARGET_COMBOS ?= $(HOST_PLATFORM):$(HOST_OS):$(HOST_CPU):0:$(TARGET_BUILD):$(HOST_COMPILER)

# Find all the Makfiles in the subfolders, these will be pulled in to make
TARGET_MAKEFILES := $(filter %/$(SUBMAKEFILE),$(sort $(foreach d,$(DIRECTORIES),$(strip $(call rwildcard,$(d)/,*.mak)))))

# These variables will be appended by each new submakefile included in the combo
MODULES:=
CONCERTO_TARGETS :=
TESTABLE_MODULES :=
INSTALLCHECK_MODULES :=
MEMCHECK_MODULES :=
COVERAGE_MODULES :=
DIST_MODULES :=
CONCERTO_VARIABLES :=
CONCERTO_COMPILERS := GCC CLANG CL RVCT CGT6X CGTPRU QCC TMS470 TIARMCGT NVCC

# Tools/defaults for standard GNU Make targets
ETAGS ?= etags
DIST_NAME ?= $(notdir $(HOST_ROOT))$(if $(strip $(SCM_VERSION)),-$(strip $(SCM_VERSION)))
_TAG_DIRS = $(wildcard $(DIRECTORIES) include)
_TAG_EXTS := *.c *.cpp *.cc *.cxx *.h *.hpp *.hh *.S *.s *.java *.cu *.cl *.v *.sv *.vh *.svh
_TAG_FILES = $(sort $(foreach d,$(_TAG_DIRS),$(foreach ext,$(_TAG_EXTS),$(call rwildcard,$(d)/,$(ext)))))

# Enable coverage automatically when invoking coverage targets
ifneq ($(filter coverage clean_coverage,$(MAKECMDGOALS)),)
COVERAGE := 1
endif

# Runtime memory-check defaults (used by 'make memcheck' / 'make valgrind')
VALGRIND ?= valgrind
VALGRIND_OPTS ?= --leak-check=full --error-exitcode=1
ifeq ($(HOST_OS),DARWIN)
MEMCHECK ?= leaks --atExit --
else
MEMCHECK ?= $(VALGRIND) $(VALGRIND_OPTS)
endif

# Define a macro to make the output target path
MAKE_OUT = $(1)/$(BUILD_OUTPUT)/$(TARGET_PLATFORM)/$(TARGET_CPU)/$(TARGET_OS)/$(TARGET_BUILD)$(if $(strip $(SANITIZE)),_$(subst $(COMMA),_,$(strip $(SANITIZE))))$(if $(filter 1,$(COVERAGE)),_cov)

# Define a macro to remove a combo from the combos list if it matches a value
FILTER_COMBO = $(foreach combo,$(TARGET_COMBOS),$(if $(filter $(1),$(subst :, ,$(combo))),$(combo)))
FILTER_OUT_COMBO = $(foreach combo,$(TARGET_COMBOS),$(if $(filter $(1),$(subst :, ,$(combo))), ,$(combo))) 

# If CFLAGS or LDFLAGS is set by the system, preserve it for now 
# TODO add SYSCFLAGS and SYSLDFLAGS to all compiler files.
ifneq ($(CFLAGS),)
SYSCFLAGS := $(CFLAGS)
endif
ifneq ($(LDFLAGS),)
SYSLDFLAGS := $(LDFLAGS)
endif

# Macro to include the combo rules
define CONCERTO_BUILD
include $(CONCERTO_ROOT)/combo.mak
endef

include $(CONCERTO_ROOT)/combo_filters.mak

# Multi-core Build (Single Core is degenerative)
# This actually invokes the above macro
$(foreach TARGET_COMBO,$(TARGET_COMBOS),$(eval $(call CONCERTO_BUILD)))

ifndef NO_TARGETS
.PHONY: all dir depend build install install-strip installdirs uninstall \
        clean clean_target mostlyclean distclean maintainer-clean scrub \
        outputs modules targets vars release dist TAGS \
        test tests check installcheck memcheck valgrind coverage clean_coverage \
        docs clean_docs html pdf latex clean_latex analysis \
        lint schem schem_open clean_schem \
        todo fixme bugs help

depend::

all:: build

build:: dir depend

installdirs::

install:: build

install-strip:: install

uninstall::

mostlyclean:: clean

distclean:: scrub

maintainer-clean:: distclean
	$(if $(wildcard $(HOST_ROOT)/TAGS),$(Q)$(CLEAN) $(call PATH_CONV,$(HOST_ROOT)/TAGS))

html::

pdf::

docs::

clean_docs::

latex::

clean_latex::

lint::

schem::

schem_open::

clean_schem::

ifeq ($(strip $(DIST_MODULES)),)
dist::
	$(PRINT) Creating source archive $(BUILD_OUTPUT)/$(DIST_NAME).tar.gz
	$(Q)$(MKDIR) $(call PATH_CONV,$(BUILD_OUTPUT))
	$(Q)tar --exclude=$(BUILD_OUTPUT) --exclude=.git --exclude=.svn --exclude=TAGS -czf "$(HOST_ROOT)/$(BUILD_OUTPUT)/$(DIST_NAME).tar.gz" -C "$(HOST_ROOT)" .
else
dist::
endif

TAGS:
	$(if $(_TAG_FILES),$(Q)$(ETAGS) -o "$(HOST_ROOT)/TAGS" $(_TAG_FILES),$(PRINT) No source files found for TAGS)

outputs:: $(foreach mod,$(MODULES),$(mod)_output)

modules::
	$(PRINT) Modules are invokable makefile rules.
	$(foreach mod,$(MODULES),$(info MODULES+=$(mod)))

targets::
	$(info Concerto targets are the names of the binaries generated.) 
	$(info Targets are invokable makefile rules. However, each combo version will be built.)
	$(foreach target,$(CONCERTO_TARGETS),$(info CONCERTO_TARGETS+=$(target)))

scrub::
	$(if $(wildcard $(BUILD_OUTPUT)),$(info Deleting $(BUILD_OUTPUT)),$(info BUILD_OUTPUT does not exist!))
	$(if $(wildcard $(BUILD_OUTPUT)),-$(Q)$(CLEANDIR) $(call PATH_CONV,$(BUILD_OUTPUT)))

vars:: $(foreach mod,$(MODULES),$(mod)_vars)
	$(PRINT) HOST_ROOT=$(HOST_ROOT)
	$(PRINT) HOST_CPU=$(HOST_CPU)
	$(PRINT) HOST_FAMILY=$(HOST_FAMILY)
	$(PRINT) HOST_OS=$(HOST_OS)
	$(PRINT) MAKEFILE_LIST=$(MAKEFILE_LIST)
	$(PRINT) TARGET_MAKEFILES=$(TARGET_MAKEFILES)

ifneq ($(RELEASE_DIR),)
release:: $(foreach mod,$(MODULES),$(mod)_copy)
endif

tests::
	$(info All testable modules:)
	$(foreach mod,$(TESTABLE_MODULES),$(info $(mod).test))

test:: $(foreach mod,$(TESTABLE_MODULES),$(mod).test)

check:: test

installcheck:: $(foreach mod,$(INSTALLCHECK_MODULES),$(mod).installcheck)

memcheck:: $(foreach mod,$(MEMCHECK_MODULES),$(mod).memcheck)

valgrind:: memcheck

coverage:: $(foreach mod,$(COVERAGE_MODULES),$(mod).coverage)

clean_coverage:: $(foreach mod,$(COVERAGE_MODULES),$(mod)_clean_coverage)

todo:
	$(Q)fgrep -Rni TODO $(HOST_ROOT) --exclude-dir=.git \
									 --exclude-dir=.svn \
									 --exclude-dir=docs \
									 --exclude-dir=$(BUILD_FOLDER) \
									 --exclude-dir=$(BUILD_OUTPUT)

fixme:
	$(Q)fgrep -Rni FIXME $(HOST_ROOT) --exclude-dir=.git \
									 --exclude-dir=.svn \
									 --exclude-dir=docs \
									 --exclude-dir=$(BUILD_FOLDER) \
									 --exclude-dir=$(BUILD_OUTPUT)

bugs:
	$(Q)fgrep -Rni "\bug" $(HOST_ROOT) --exclude-dir=.git \
									 --exclude-dir=.svn \
									 --exclude-dir=docs \
									 --exclude-dir=$(BUILD_FOLDER) \
									 --exclude-dir=$(BUILD_OUTPUT)

help: 
	$(PRINT)
	$(PRINT) Available top level rules:
	$(PRINT) " # Build all outputs."
	$(PRINT) " $$ $(MAKE) build"
	$(PRINT) " # Alias of 'build'"
	$(PRINT) " $$ $(MAKE) all"
	$(PRINT) " # Installs built outputs (use PREFIX=~/.local or DESTDIR=/path to customize)"
	$(PRINT) " $$ $(MAKE) install"
	$(PRINT) " # Installs built outputs and strips installed executables/shared libraries"
	$(PRINT) " $$ $(MAKE) install-strip"
	$(PRINT) " # Creates install destination directories"
	$(PRINT) " $$ $(MAKE) installdirs"
	$(PRINT) " # Uninstalls built outputs from install folders"
	$(PRINT) " $$ $(MAKE) uninstall"
	$(PRINT) " # Removes build outputs only (alias: mostlyclean)"
	$(PRINT) " $$ $(MAKE) clean"
	$(PRINT) " # Removes $(BUILD_OUTPUT)/ folder completely (aliases: distclean, maintainer-clean)" 
	$(PRINT) " $$ $(MAKE) scrub"
	$(PRINT) " # Builds distribution packages (tar/deb modules) or a source archive"
	$(PRINT) " $$ $(MAKE) dist"
	$(PRINT) " # Generates an etags TAGS table for project sources"
	$(PRINT) " $$ $(MAKE) TAGS"
	$(PRINT) " # Builds all Doxygen Documentation targets (use 'html' or 'pdf' for single formats)"
	$(PRINT) " $$ $(MAKE) docs"
	$(PRINT) " # Removes all Doxygen Documentation only." 
	$(PRINT) " $$ $(MAKE) clean_docs"
	$(PRINT) " # Shows build module variables" 
	$(PRINT) " $$ $(MAKE) vars"
	$(PRINT) " # Shows buildable modules" 
	$(PRINT) " $$ $(MAKE) modules"
	$(PRINT) " # Shows build targets variables" 
	$(PRINT) " $$ $(MAKE) targets"
	$(PRINT) " # Shows actual build output files" 
	$(PRINT) " $$ $(MAKE) outputs"
	$(PRINT) " # Shows any source lines which has a todo tag" 
	$(PRINT) " $$ $(MAKE) todo"
	$(PRINT) " # Shows any source lines which has a bug tag" 
	$(PRINT) " $$ $(MAKE) bugs"
	$(PRINT) " # Show any test targets which can be called"
	$(PRINT) " $$ $(MAKE) tests"
	$(PRINT) " # Run all testable targets (alias: check; optionally under TEST_RUNNER=...)"
	$(PRINT) " $$ $(MAKE) test"
	$(PRINT) " # Run tests against installed executables/libraries (after 'make install')"
	$(PRINT) " $$ $(MAKE) installcheck"
	$(PRINT) " # Run native test targets under memory checker (valgrind / leaks)"
	$(PRINT) " $$ $(MAKE) memcheck"
	$(PRINT) " # Build with coverage instrumentation, run tests, and generate gcov reports"
	$(PRINT) " $$ $(MAKE) coverage"
	$(PRINT) " # Remove generated coverage reports"
	$(PRINT) " $$ $(MAKE) clean_coverage"
	$(PRINT) " # Lint Verilator RTL modules"
	$(PRINT) " $$ $(MAKE) lint"
	$(PRINT) " # Build RTL schematics via Verilator + ossschem (open with 'schem_open', clean with 'clean_schem')"
	$(PRINT) " $$ $(MAKE) schem"
	$(PRINT)
	$(PRINT) "Concerto Environment Variables (can be passed on command line too)"
	$(PRINT) "BUILD_DEBUG=1 - sets SHOW_COMMANDS and SHOW_MAKEDEBUG" 
	$(PRINT) "SHOW_COMMANDS=1 - shows all commands given the shell"
	$(PRINT) "SHOW_MAKEDEBUG=1 - shows extra makefile debugging"
	$(PRINT) "NO_OPTIMIZE=1 - Controls setting of TARGET_BUILD default. When set to '1', TARGET_BUILD=debug, else the default."
	$(PRINT) "FINAL_BUILD=1 - Puts build into production mode. All debug should be removed, optimizations on and symbols stripped"
	$(PRINT) "SANITIZE=<list> - Comma-separated sanitizers for GCC/Clang (e.g. SANITIZE=address,undefined)"
	$(PRINT) "COVERAGE=1 - Enable code coverage instrumentation (--coverage) for GCC/Clang"
	$(PRINT) "GCOV=<cmd> - Coverage reporting tool for 'make coverage' (default: gcov or llvm-cov gcov)"
	$(PRINT) "TEST_RUNNER=<cmd> - Optional command prefix for running tests in 'make test'"
	$(PRINT) "MEMCHECK=<cmd> - Memory checker command for 'make memcheck' (defaults to valgrind on Linux, leaks on Darwin)"
	$(PRINT) "PREFIX=<dir> - Base install prefix (e.g. ~/.local, /usr/local); sets default INSTALL_BIN, INSTALL_LIB, INSTALL_INC"
	$(PRINT) "DESTDIR=<dir> - Staging root prepended to install/uninstall paths"
	$(PRINT) "INSTALL_BIN / INSTALL_LIB / INSTALL_INC - Override individual install subdirectories"
	$(PRINT) "VERILATOR=<cmd> - Verilator binary for TARGETTYPE := verilator (default: verilator)"
	$(PRINT) "OSSSCHEM=<cmd> - ossschem binary for 'make schem' / 'make schem_open' (default: ossschem or ~/.local/bin/ossschem)"
	$(PRINT)
	$(PRINT) "Overridible Concerto Variables:"
	$(PRINT) "HOST_ROOT - the path to the root of build system to scan for $(SUBMAKEFILE). Defaults to the 'abspath' current directory."
	$(PRINT) "DIRECTORIES - defines which folders under HOST_ROOT which will be scanned for $(SUBMAKEFILE)"
	$(PRINT) "BUILD_FOLDER - the location of the concerto make folder under CONCERTO_ROOT. Defaults to 'concerto'."
	$(PRINT) "CONCERTO_ROOT - the path to the root of the concerto enabled build system. Default is 'HOST_ROOT'/'BUILD_FOLDER'"
	$(PRINT) "BUILD_TARGET - the location and name of the target specializing makefile. Defaults to 'CONCERTO_ROOT'/target.mak"
	$(PRINT) "BUILD_OUTPUT - the location to place the outputs of the build system. Defaults to 'out'"
	$(PRINT) "BUILD_PLATFORM - the location and name of the platform specializing makefile. Defaults to 'CONCERTO_ROOT'/platform.mak"
	$(PRINT) "TARGET_BUILD - Either 'release' (default), 'debug', 'production' or 'profiling'."
	$(PRINT) 

-include $(CONCERTO_ROOT)/project.mak

endif
