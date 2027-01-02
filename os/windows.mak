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

ifeq ($($(_MODULE)_TYPE),dsmo)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_LIB))
endif

$(_MODULE)_INSTALL_DSO   := $(COPY) $(call PATH_CONV,$($(_MODULE)_BIN)) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR))
$(_MODULE)_UNINSTALL_DSO := $(CLEAN) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT))
$(_MODULE)_LN_DSO        := $(SET_RW) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT))
$(_MODULE)_UNLN_DSO      := $(SET_RW) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT))

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNLN_DSO)
	-$(Q)$(call $(_MODULE)_UNINSTALL_DSO)
endef

define $(_MODULE)_INSTALL
installdirs::
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)
	$(Q)$(call $(_MODULE)_INSTALL_DSO)
	$(Q)$(call $(_MODULE)_LN_DSO)
endef

# Windows does not support soft-linking versions
define $(_MODULE)_CLEAN_LNK
clean::
endef

else ifeq ($($(_MODULE)_TYPE),exe)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_BIN))
endif

$(_MODULE)_ATTRIB_EXE    := $(ATTRIB) $(call PATH_CONV,$($(_MODULE)_BIN))
$(_MODULE)_INSTALL_EXE   := $(COPY) $(call PATH_CONV,$($(_MODULE)_BIN)) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR))
$(_MODULE)_UNINSTALL_EXE := $(CLEAN) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT))

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNINSTALL_EXE)
endef

define $(_MODULE)_INSTALL
installdirs::
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)
	$(Q)$(call $(_MODULE)_INSTALL_EXE)
	$(Q)$(call $(_MODULE)_ATTRIB_EXE)
endef

else ifeq ($($(_MODULE)_TYPE),prebuilt)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else ifneq ($(filter $(suffix $($(_MODULE)_OUT)),$(LIB_EXT) $(DSO_EXT)),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_LIB))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_BIN))
endif

$(_MODULE)_INSTALL_PREBUILT   := $(COPY) $(call PATH_CONV,$($(_MODULE)_BIN)) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR))
$(_MODULE)_UNINSTALL_PREBUILT := $(CLEAN) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT))

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNINSTALL_PREBUILT)
endef

define $(_MODULE)_INSTALL
installdirs::
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(MKDIR) $(call PATH_CONV,$($(_MODULE)_INSTALL_DIR)) $(QUIET)
	$(Q)$(call $(_MODULE)_INSTALL_PREBUILT)
endef

endif

