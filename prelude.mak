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

# Take the Makefile list and remove prelude and finale includes
# @note MAKEFILE_LIST is an automatic variable!

# Get all the Concerto files (can't use TARGET_MAKEFILES since we don't know the ordering)
CONCERTO_MAKEFILES := $(filter %/$(SUBMAKEFILE),$(MAKEFILE_LIST))
THIS_MAKEFILE := $(lastword $(CONCERTO_MAKEFILES))
_MODPATH := $(subst /$(SUBMAKEFILE),,$(THIS_MAKEFILE))
_MODDIR := $(subst /,.,$(_MODPATH))

$(if $(SHOW_MAKEDEBUG),$(info HOST_ROOT=$(HOST_ROOT)))
$(if $(SHOW_MAKEDEBUG),$(info MAKEFILE_LIST (so far) = $(MAKEFILE_LIST)))
$(if $(SHOW_MAKEDEBUG),$(info CONCERTO_MAKEFILES=$(CONCERTO_MAKEFILES)))
$(if $(SHOW_MAKEDEBUG),$(info THIS_MAKEFILE=$(THIS_MAKEFILE)))
$(if $(SHOW_MAKEDEBUG),$(info _MODPATH=$(_MODPATH)))
$(if $(SHOW_MAKEDEBUG),$(info _MODDIR=$(_MODDIR)))

# Error if empty
$(if $(_MODPATH),,$(error $(THIS_MAKEFILE) failed to get module path))

# if the makefile didn't define the module name, use the directory name
ifeq ($(BUILD_MULTI_PROJECT),1)
ifneq ($(_MODULE),)
_MODULE:=$(_MODDIR)+$(_MODULE)
else
_MODULE:=$(_MODDIR)
endif
else ifeq ($(_MODULE),) # not multiproject and _MODULE was not set
_MODULE:=$(_MODDIR)
endif
$(if $(SHOW_MAKEDEBUG),$(info _MODULE=$(_MODULE)))

# if there's no module name, fail
$(if $(_MODULE),,$(error Failed to create module name!))

# Save the short name of the module
_MODULE_NAME := $(_MODULE)

ifneq ($(TARGET_COMBOS),)
# Append differentiation if in multi-core mode
_MODULE := $(_MODULE).$(TARGET_PLATFORM).$(TARGET_OS).$(TARGET_CPU).$(TARGET_BUILD)
endif

# Print some info to show that we're processing the makefiles
$(if $(SHOW_MAKEDEBUG),$(info Adding Module $(_MODULE) to MODULES))

# IF there is a conflicting _MODULE, error
$(if $(filter $(_MODULE),$(MODULES)),$(error MODULE $(_MODULE) already defined in $(MODULES)!))

# Add the current module to the modules list
MODULES += $(_MODULE)

# Define the Path to the Source Files (always use the directory) and Header Files
$(_MODULE)_SDIR := $(HOST_ROOT)/$(_MODPATH)
$(_MODULE)_IDIRS:= $($(_MODULE)_SDIR)

# Route the output for each module into it's own folder
$(_MODULE)_ODIR := $(TARGET_OUT)/module/$(_MODULE_NAME)
$(_MODULE)_TDIR := $(TARGET_OUT)

# Set the initial linking directories to the target directory
$(_MODULE)_LDIRS := $($(_MODULE)_TDIR)

# Set the install directory if it's not set already
ifeq ($(strip $(_COMBO_INSTALL_LIB)),)
$(_MODULE)_INSTALL_LIB := $($(_MODULE)_TDIR)
else
$(_MODULE)_INSTALL_LIB := $(_COMBO_INSTALL_LIB)
endif
ifeq ($(strip $(_COMBO_INSTALL_BIN)),)
$(_MODULE)_INSTALL_BIN := $($(_MODULE)_TDIR)
else
$(_MODULE)_INSTALL_BIN := $(_COMBO_INSTALL_BIN)
endif
ifeq ($(strip $(_COMBO_INSTALL_INC)),)
$(_MODULE)_INSTALL_INC := $($(_MODULE)_TDIR)/include
else
$(_MODULE)_INSTALL_INC := $(_COMBO_INSTALL_INC)
endif

# Define a ".gitignore" file which will help in making sure the module's output
# folder always exists.
%.gitignore:
	-$(Q)$(MKDIR) $(call PATH_CONV,$(dir $@)) $(QUIET)
	-$(Q)$(TOUCH) $(call PATH_CONV,$@)

dir:: $($(_MODULE)_ODIR)/.gitignore

# This is just to keep track of other variables that DO NOT get cleared out
# every time we process a $(SUBMAKEFILE)
_SYSTEM_VARS := SYSIDIRS SYSLDIRS SYSDEFS SYSCFLAGS SYSLDFLAGS PREFIX DESTDIR INSTALL_BIN INSTALL_LIB INSTALL_INC

# Define convenience variables
RDIR := $(subst $(HOST_ROOT)/,,$($(_MODULE)_SDIR))
SDIR := $($(_MODULE)_SDIR)
TDIR := $($(_MODULE)_TDIR)
ODIR := $($(_MODULE)_ODIR)

# Pull in the definitions which will be redefined for this makefile
include $(CONCERTO_ROOT)/definitions.mak

# Load any pre module plugins (plugins may append to CONCERTO_VARIABLES)
PRE_MODULE_PLUGINS:=$(call rwildcard,$(CONCERTO_ROOT)/components/pre-module-plugins/,*.mak)
-include $(PRE_MODULE_PLUGINS)

# Core $(SUBMAKEFILE) variables to clear before each module is parsed.
# Compilers, tools, and plugins export additional variables via CONCERTO_VARIABLES += ...
CONCERTO_VARIABLES += TARGET TARGETTYPE VERSION SKIPBUILD LOGFILE
CONCERTO_VARIABLES += DEFS CFLAGS CXXFLAGS AFLAGS LDFLAGS IDIRS LDIRS C_STD CPP_STD
CONCERTO_VARIABLES += $(foreach c,$(CONCERTO_COMPILERS),$(c)_CFLAGS $(c)_CXXFLAGS $(c)_AFLAGS $(c)_LDFLAGS)
CONCERTO_VARIABLES += STATIC_LIBS SHARED_LIBS SYS_STATIC_LIBS SYS_SHARED_LIBS
CONCERTO_VARIABLES += CSOURCES CPPSOURCES ASSEMBLY SOURCES HEADERS
CONCERTO_VARIABLES += BINS INCS INC_SUBPATH INSTALL_PATH
CONCERTO_VARIABLES += TESTPRGM TESTOPTS TESTPATH PREBUILT EXPECTED_ERROR
CONCERTO_VARIABLES += KCSOURCES XDC_GOALS XDC_SUFFIXES XDC_PROFILES XDC_ARGS NOT_PKGS XDC_PACKAGES

CONCERTO_VARIABLES := $(sort $(CONCERTO_VARIABLES))
_MODULE_VARS := $(CONCERTO_VARIABLES)

ifeq ($(SHOW_MAKEDEBUG),1)
$(info CONCERTO_VARIABLES=$(CONCERTO_VARIABLES))
endif

# Clear out all the module variables
ifeq ($(filter 3.80 3.81,$(MAKE_VERSION)),)
$(foreach mvar,$(CONCERTO_VARIABLES),$(eval undefine $(mvar)))
else
$(foreach mvar,$(CONCERTO_VARIABLES),$(eval $(mvar):=$(EMPTY)))
endif

# Clearing all "MODULE_%" variables
$(foreach mod,$(filter MODULE_%,$(.VARIABLES)),$(eval $(mod):=$(EMPTY)))
