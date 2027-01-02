# Copyright (C) 2012 Erik Rainey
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

CONCERTO_VARIABLES += DOXYFILE PDFNAME

DOXYGEN := doxygen
AWK ?= awk

ifeq ($(strip $(DOXYFILE)),)
DOXYFILE := Doxyfile
endif

ifeq ($(strip $(PDFNAME)),)
PDFNAME := refman.pdf
endif

$(_MODULE)_DOXYFILE := $($(_MODULE)_SDIR)/$(DOXYFILE)
$(_MODULE)_DOXYFILE_MOD := $(TARGET_DOC)/$(_MODULE)/$(notdir $(DOXYFILE))
$(_MODULE)_BIN := $($(_MODULE)_TDIR)/$($(_MODULE)_TARGET).tar.gz

$(_MODULE)_HTML := $(TARGET_DOC)/$(_MODULE)/html/index.html
$(_MODULE)_TEX  := $(TARGET_DOC)/$(_MODULE)/latex/refman.tex
$(_MODULE)_PDFNAME := $(PDFNAME)
$(_MODULE)_PDF := $(TDIR)/$($(_MODULE)_PDFNAME)
$(_MODULE)_EXTRA_INC := $(strip $(IDIRS))

$(_MODULE)_USER_PERL_PATH   := $(strip $(PERL_PATH))
$(_MODULE)_USER_DOT_PATH    := $(strip $(DOT_PATH))
$(_MODULE)_USER_MSCGEN_PATH := $(strip $(MSCGEN_PATH))
$(_MODULE)_USER_DIA_PATH    := $(strip $(DIA_PATH))

ifeq ($(HOST_OS),Windows_NT)
_DOXY_IS_WINDOWS       := 1
_DOXY_HOST_PERL_PATH   :=
_DOXY_HOST_DOT_PATH    :=
_DOXY_HOST_MSCGEN_PATH :=
_DOXY_HOST_DIA_PATH    :=
else
_DOXY_IS_WINDOWS       := 0
_DOXY_HOST_PERL_PATH   := $(shell command -v perl 2>/dev/null)
_DOXY_HOST_DOT_BIN     := $(shell command -v dot 2>/dev/null)
_DOXY_HOST_DOT_PATH    := $(patsubst %/,%,$(dir $(_DOXY_HOST_DOT_BIN)))
_DOXY_HOST_MSCGEN_BIN  := $(shell command -v mscgen 2>/dev/null)
_DOXY_HOST_MSCGEN_PATH := $(patsubst %/,%,$(dir $(_DOXY_HOST_MSCGEN_BIN)))
_DOXY_HOST_DIA_BIN     := $(shell command -v dia 2>/dev/null)
_DOXY_HOST_DIA_PATH    := $(patsubst %/,%,$(dir $(_DOXY_HOST_DIA_BIN)))
endif

#$(info Modified Doxyfile should be in $($(_MODULE)_DOXYFILE_MOD))

define $(_MODULE)_DOCUMENTS

$($(_MODULE)_DOXYFILE_MOD): $($(_MODULE)_DOXYFILE) $($(_MODULE)_SDIR)/$(SUBMAKEFILE) $(CONCERTO_ROOT)/tools/doxyfile.awk | $(TARGET_DOC)/$(_MODULE)/.gitignore
	$(Q)$(AWK) -f $(CONCERTO_ROOT)/tools/doxyfile.awk \
		-v SDIR="$($(_MODULE)_SDIR)" \
		-v OUTPUT_DIR="$(TARGET_DOC)/$(_MODULE)" \
		-v WARN_LOG="$(TARGET_DOC)/$(_MODULE)/warnings.txt" \
		-v TAG_FILE="$(TARGET_DOC)/$(_MODULE)/$(_MODULE).tags" \
		-v PROJ_NUM="$(SCM_VERSION)" \
		-v EXTRA_INCLUDE_PATH="$($(_MODULE)_EXTRA_INC)" \
		-v IS_WINDOWS="$(_DOXY_IS_WINDOWS)" \
		-v USER_PERL_PATH="$($(_MODULE)_USER_PERL_PATH)" \
		-v USER_DOT_PATH="$($(_MODULE)_USER_DOT_PATH)" \
		-v USER_MSCGEN_PATH="$($(_MODULE)_USER_MSCGEN_PATH)" \
		-v USER_DIA_PATH="$($(_MODULE)_USER_DIA_PATH)" \
		-v HOST_PERL_PATH="$(_DOXY_HOST_PERL_PATH)" \
		-v HOST_DOT_PATH="$(_DOXY_HOST_DOT_PATH)" \
		-v HOST_MSCGEN_PATH="$(_DOXY_HOST_MSCGEN_PATH)" \
		-v HOST_DIA_PATH="$(_DOXY_HOST_DIA_PATH)" \
		$($(_MODULE)_DOXYFILE) > $($(_MODULE)_DOXYFILE_MOD)

$($(_MODULE)_HTML): $($(_MODULE)_DOXYFILE_MOD)
	$(Q)$(CLEANDIR) $(TARGET_DOC)/$(_MODULE)/html
	$(Q)$(DOXYGEN) $($(_MODULE)_DOXYFILE_MOD)

$($(_MODULE)_TEX): $($(_MODULE)_DOXYFILE_MOD)
	$(Q)$(CLEANDIR) $(TARGET_DOC)/$(_MODULE)/latex
	$(Q)$(DOXYGEN) $($(_MODULE)_DOXYFILE_MOD)

$($(_MODULE)_PDF): $($(_MODULE)_TEX) | $($(_MODULE)_TDIR)/.gitignore
	-$(Q)$(COPY) $($(_MODULE)_SDIR)/images/* $(TARGET_DOC)/$(_MODULE)/latex/ 2>/dev/null; \
	 cd $(TARGET_DOC)/$(_MODULE)/latex/; \
	 pdflatex -interaction=nonstopmode refman; \
	 bibtex refman; \
	 makeindex refman.idx; \
	 pdflatex -interaction=nonstopmode refman;
	-$(Q)cd $(TARGET_DOC)/$(_MODULE)/latex; cp refman.pdf $($(_MODULE)_PDFNAME); cp refman.pdf $($(_MODULE)_PDF)

$(_MODULE)_docs:: $($(_MODULE)_HTML) $($(_MODULE)_PDF) | $($(_MODULE)_ODIR)/.gitignore $($(_MODULE)_TDIR)/.gitignore
	$(Q)tar zcf $($(_MODULE)_BIN) $(TARGET_DOC)/$(_MODULE)/html

$($(_MODULE)_BIN):: $(_MODULE)_docs

docs:: $(_MODULE)_docs
	$(Q)echo Building docs for $(_MODULE)

html:: $($(_MODULE)_HTML)

pdf:: $($(_MODULE)_PDF)

clean_docs::
	$(Q)$(CLEANDIR) $(TARGET_DOC)/$(_MODULE)/latex
	$(Q)$(CLEANDIR) $(TARGET_DOC)/$(_MODULE)/html
	$(Q)$(CLEAN) $($(_MODULE)_DOXYFILE_MOD)

endef


