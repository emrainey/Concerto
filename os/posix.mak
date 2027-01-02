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

_STRIP_CMD := $(if $(strip $(STRIP)),$(STRIP),$(CROSS_COMPILE)strip)

ifeq ($($(_MODULE)_TYPE),dsmo)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_LIB))
endif

$(_MODULE)_LN_DSO        := $(CD) "$($(_MODULE)_TDIR)" && $(LINK) "$($(_MODULE)_OUT).$($(_MODULE)_VERSION)" "$($(_MODULE)_OUT)"
$(_MODULE)_LN_INST_DSO   := $(CD) "$($(_MODULE)_INSTALL_DIR)" && $(LINK) "$($(_MODULE)_OUT).$($(_MODULE)_VERSION)" "$($(_MODULE)_OUT)"
$(_MODULE)_INSTALL_DSO   := $(INSTALL) "$($(_MODULE)_BIN).$($(_MODULE)_VERSION)" "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT).$($(_MODULE)_VERSION)"
ifeq ($(TARGET_OS),DARWIN)
$(_MODULE)_STRIP_DSO     := $(_STRIP_CMD) -x "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT).$($(_MODULE)_VERSION)"
else
$(_MODULE)_STRIP_DSO     := $(_STRIP_CMD) --strip-unneeded "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT).$($(_MODULE)_VERSION)"
endif
$(_MODULE)_UNINSTALL_DSO := $(CLEAN) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"
$(_MODULE)_UNLN_DSO      := $(CLEAN) "$($(_MODULE)_BIN).$($(_MODULE)_VERSION)"
$(_MODULE)_UNLN_INST_DSO := $(CLEAN) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT).$($(_MODULE)_VERSION)"

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNLN_INST_DSO)
	-$(Q)$(call $(_MODULE)_UNINSTALL_DSO)
endef

define $(_MODULE)_INSTALL
installdirs::
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"
	$(Q)$(call $(_MODULE)_INSTALL_DSO)
	$(Q)$(call $(_MODULE)_LN_INST_DSO)

install-strip:: install
	@echo Stripping $($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT).$($(_MODULE)_VERSION)
	$(Q)$(call $(_MODULE)_STRIP_DSO)
endef

define $(_MODULE)_CLEAN_LNK
clean::
	@echo Removing Link for Shared Object $($(_MODULE)_BIN).$($(_MODULE)_VERSION)
	-$(Q)$(call $(_MODULE)_UNLN_DSO)
endef

else ifeq ($($(_MODULE)_TYPE),exe)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_BIN))
endif

$(_MODULE)_ATTRIB_EXE    := $(SET_EXEC) "$($(_MODULE)_BIN)"
$(_MODULE)_INSTALL_EXE   := $(INSTALL) "$($(_MODULE)_BIN)" "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"
$(_MODULE)_STRIP_EXE     := $(_STRIP_CMD) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"
$(_MODULE)_UNINSTALL_EXE := $(CLEAN) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNINSTALL_EXE)
endef

define $(_MODULE)_INSTALL
installdirs::
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"
	$(Q)$(call $(_MODULE)_INSTALL_EXE)
	$(Q)$(call $(_MODULE)_ATTRIB_EXE)

install-strip:: install
	@echo Stripping $($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)
	$(Q)$(call $(_MODULE)_STRIP_EXE)
endef

else ifeq ($($(_MODULE)_TYPE),prebuilt)

ifneq ($($(_MODULE)_INSTALL_PATH),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_PATH))
else ifneq ($(filter $(suffix $($(_MODULE)_OUT)),$(LIB_EXT) $(DSO_EXT)),)
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_LIB))
else
$(_MODULE)_INSTALL_DIR := $(call join_destdir,$(_USER_DESTDIR),$($(_MODULE)_INSTALL_BIN))
endif

$(_MODULE)_INSTALL_PREBUILT   := $(INSTALL) "$($(_MODULE)_BIN)" "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"
$(_MODULE)_UNINSTALL_PREBUILT := $(CLEAN) "$($(_MODULE)_INSTALL_DIR)/$($(_MODULE)_OUT)"

define $(_MODULE)_UNINSTALL
uninstall::
	@echo Uninstalling $($(_MODULE)_BIN) from $($(_MODULE)_INSTALL_DIR)
	-$(Q)$(call $(_MODULE)_UNINSTALL_PREBUILT)
endef

define $(_MODULE)_INSTALL
installdirs::
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"

install:: $($(_MODULE)_BIN)
	@echo Installing $($(_MODULE)_BIN) to $($(_MODULE)_INSTALL_DIR)
	$(Q)$(MKDIR) "$($(_MODULE)_INSTALL_DIR)"
	$(Q)$(call $(_MODULE)_INSTALL_PREBUILT)
endef

endif
