# Copyright (C) 2013 Erik Rainey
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

CONCERTO_VARIABLES += C_STD CPP_STD CXXFLAGS AFLAGS RVCT_CFLAGS RVCT_CXXFLAGS RVCT_AFLAGS RVCT_LDFLAGS

# check for the supported CPU types for this compiler
ifeq ($(filter $(TARGET_FAMILY),ARM),)
$(error TARGET_FAMILY $(TARGET_FAMILY) is not supported by this compiler)
endif

# check for the support OS types for this compiler
ifeq ($(filter $(TARGET_OS),LINUX Windows_NT),)
$(error TARGET_OS $(TARGET_OS) is not supported by this compiler)
endif

CC = armcc
CP = armcc
AS = armasm
AR = armar
LD = armcc
EXTS := .c .cpp .s

ifeq ($(strip $($(_MODULE)_TYPE)),library)
BIN_PRE:=$(LIB_PRE)
BIN_EXT:=$(LIB_EXT)
else ifeq ($(strip $($(_MODULE)_TYPE)),dsmo)
BIN_PRE:=$(LIB_PRE)
BIN_EXT:=$(DSO_EXT)
else
BIN_PRE:=
BIN_EXT:=$(EXE_EXT)
endif

$(_MODULE)_OUT  := $(BIN_PRE)$($(_MODULE)_TARGET)$(BIN_EXT)
$(_MODULE)_BIN  := $($(_MODULE)_TDIR)/$($(_MODULE)_OUT)
$(_MODULE)_OBJS := $(filter %$(OBJ_EXT), $(sort $(foreach ext,$(EXTS),$($(_MODULE)_SRCS:%$(ext)=$($(_MODULE)_ODIR)/%$(OBJ_EXT)) )))
# Redefine the local static libs and shared libs with REAL paths and pre/post-fixes
$(_MODULE)_STATIC_LIBS := $(foreach lib,$(STATIC_LIBS),$($(_MODULE)_TDIR)/lib$(lib)$(LIB_EXT))
$(_MODULE)_SHARED_LIBS := $(foreach lib,$(SHARED_LIBS),$($(_MODULE)_TDIR)/lib$(lib)$(DSO_EXT))
ifeq ($(BUILD_MULTI_PROJECT),1)
$(_MODULE)_STATIC_LIBS += $(foreach lib,$(SYS_STATIC_LIBS),$($(_MODULE)_TDIR)/lib$(lib)$(LIB_EXT))
$(_MODULE)_SHARED_LIBS += $(foreach lib,$(SYS_SHARED_LIBS),$($(_MODULE)_TDIR)/lib$(lib)$(DSO_EXT))
$(_MODULE)_PLATFORM_LIBS := $(foreach lib,$(PLATFORM_LIBS),$($(_MODULE)_TDIR)/lib$(lib)$(DSO_EXT))
endif
$(_MODULE)_DEP_HEADERS := $(foreach inc,$($(_MODULE)_HEADERS),$($(_MODULE)_SDIR)/$(inc).h)

$(_MODULE)_COPT := $(CFLAGS) $(RVCT_CFLAGS)
$(_MODULE)_LOPT := $(LDFLAGS) $(RVCT_LDFLAGS)
$(_MODULE)_COPT += -Wall -fms-extensions -Wno-write-strings

ifeq ($(TARGET_BUILD),debug)
$(_MODULE)_COPT += -g
else ifeq ($(TARGET_BUILD),release)
$(_MODULE)_COPT += -O3 -Otime
$(_MODULE)_LOPT += --no_debug
else ifeq ($(TARGET_BUILD),production)
$(_MODULE)_COPT += -O3 -Otime
$(_MODULE)_LOPT += --no_debug
endif

ifeq ($(TARGET_ENDIAN),LITTLE)
$(_MODULE)_COPT += -mlittle-endian
else
$(_MODULE)_COPT += -mbig-endian
endif

ifeq ($(TARGET_OS),LINUX)
$(_MODULE)_COPT += --arm_linux_paths --arm_linux_config_file=$($(_MODULE)_CONFIG) --apcs=/fpic -W
$(_MODULE)_LOPT += --arm_linux --arm_linux_config_file=$($(_MODULE)_CONFIG) --apcs=/fpic
endif

ifeq ($(HOST_CPU),$(TARGET_CPU))
else ifeq ($(TARGET_CPU),M3)
else ifeq ($(TARGET_CPU),M4)
else ifeq ($(TARGET_CPU),A8)
else ifeq ($(TARGET_CPU),A9)
else ifeq ($(TARGET_CPU),A15)
endif


$(_MODULE)_MAP      := $($(_MODULE)_BIN).map
$(_MODULE)_INCLUDES := $(foreach inc,$($(_MODULE)_IDIRS),-I$(inc))
$(_MODULE)_DEFINES  := $(foreach def,$($(_MODULE)_DEFS),-D$(def))
$(_MODULE)_LIBRARIES:= $(foreach ldir,$($(_MODULE)_LDIRS),-L--userlibpath=$(ldir)) \
                       $(foreach lib,$(STATIC_LIBS),-L$(LIB_PRE)$(lib)$(LIB_EXT)) \
                       $(foreach lib,$(SYS_STATIC_LIBS),-L$(LIB_PRE)$(lib)$(LIB_EXT)) \
                       $(foreach lib,$(SHARED_LIBS),-L$(LIB_PRE)$(lib)$(DSO_EXT)) \
                       $(foreach lib,$(SYS_SHARED_LIBS),-L$(LIB_PRE)$(lib)$(DSO_EXT)) \
                       $(foreach lib,$(PLATFORM_LIBS),-L$(LIB_PRE)$(lib)$(DSO_EXT))
$(_MODULE)_C_STD    := $(if $(strip $(C_STD)),$(strip $(C_STD)),c90)
$(_MODULE)_CPP_STD  := $(strip $(CPP_STD))
$(_MODULE)_AFLAGS   := $($(_MODULE)_INCLUDES) $(AFLAGS) $(RVCT_AFLAGS)
$(_MODULE)_LDFLAGS  += $($(_MODULE)_LOPT)
$(_MODULE)_CFLAGS   := -c $($(_MODULE)_INCLUDES) $($(_MODULE)_DEFINES) $($(_MODULE)_COPT)
$(_MODULE)_CXXFLAGS := $($(_MODULE)_CFLAGS) $(CXXFLAGS) $(RVCT_CXXFLAGS)

###################################################
# COMMANDS
###################################################

$(_MODULE)_LINK_LIB   = $(AR) -rscu $($(_MODULE)_BIN) $($(_MODULE)_OBJS) #$($(_MODULE)_STATIC_LIBS)
$(_MODULE)_LINK_DSO   = $(LD) $($(_MODULE)_LDFLAGS) --shared $($(_MODULE)_OBJS) $($(_MODULE)_LIBRARIES) -o $($(_MODULE)_BIN).$($(_MODULE)_VERSION)
$(_MODULE)_LINK_EXE   = $(LD) $($(_MODULE)_LDFLAGS) $($(_MODULE)_OBJS) $($(_MODULE)_LIBRARIES) $(addprefix -l,$1) -o $($(_MODULE)_BIN)

###################################################
# MACROS FOR COMPILING
###################################################

define $(_MODULE)_BUILD
build:: $($(_MODULE)_BIN)
endef

define $(_MODULE)_COMPILE_TOOLS

$($(_MODULE)_CONFIG): $($(_MODULE)_TDIR)/.gitignore
	@echo [RVCT] Building Configuration File $$(notdir $$<)
	$(Q)$(CC) --arm_linux_configure --arm_linux_config_file=$($(_MODULE)_CONFIG) --configure_gcc=/usr/bin/$(CROSS_COMPILE)gcc

$(ODIR)/%$(OBJ_EXT): $(SDIR)/%.c $($(_MODULE)_CONFIG)
	@echo [RVCT] Compiling C $($(_MODULE)_C_STD) $$(notdir $$<)
	$(Q)$(CC) --$($(_MODULE)_C_STD) $($(_MODULE)_CFLAGS) $$< -o $$@ $(LOGGING)

$(ODIR)/%$(OBJ_EXT): $(SDIR)/%.cpp $($(_MODULE)_CONFIG)
	@echo [RVCT] Compiling C++ $$(notdir $$<)
	$(Q)$(CP) --cpp $(if $($(_MODULE)_CPP_STD),--$($(_MODULE)_CPP_STD)) $($(_MODULE)_CXXFLAGS) $$< -o $$@ $(LOGGING)

$(ODIR)/%$(OBJ_EXT): $(SDIR)/%.s $($(_MODULE)_CONFIG)
	@echo [RVCT] Assembling $$(notdir $$<)
	$(Q)$(AS) $($(_MODULE)_AFLAGS) $$< -o $$@ $(LOGGING)
endef
