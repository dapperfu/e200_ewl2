all:
	"$(MAKE)" -f EWL_C.$(VENDOR).mak -C EWL_C
	"$(MAKE)" -f EWL_C++.$(VENDOR).mak -C EWL_C++
	"$(MAKE)" -f EWL_Runtime.$(VENDOR).mak -C EWL_Runtime

c:
	"$(MAKE)" -j6 -f EWL_C.$(VENDOR).mak -C EWL_C

cpp:
	"$(MAKE)" -j6 -f EWL_C++.$(VENDOR).mak -C EWL_C++

rt:
	"$(MAKE)" -j6 -f EWL_Runtime.$(VENDOR).mak -C EWL_Runtime

cleanobj:
	"$(MAKE)" -j6 -f EWL_C.$(VENDOR).mak -C EWL_C cleanobj 
	"$(MAKE)" -j6 -f EWL_C++.$(VENDOR).mak -C EWL_C++ cleanobj
	"$(MAKE)" -j6 -f EWL_Runtime.$(VENDOR).mak  -C EWL_Runtime cleanobj

clean:
	"$(MAKE)" -j6 -f EWL_C.$(VENDOR).mak -C EWL_C clean 
	"$(MAKE)" -j6 -f EWL_C++.$(VENDOR).mak -C EWL_C++ clean
	"$(MAKE)" -j6 -f EWL_Runtime.$(VENDOR).mak  -C EWL_Runtime clean
	@rm -fr doc

doc:
	doxygen Doxyfile

#
# LLVM (clang) build of the libraries, driven through CMake.
#
# One CMake preset per variant (core + float mode), see CMakePresets.json and
# CMakeLists.txt. Archives go to lib_llvm/<core>/<float dir>/; the GCC-built
# archives under lib/ are not touched.
#
#   make llvm                  build every variant (use -jN to parallelise)
#   make llvm-e200z4-fp-spe    build one variant
#   make llvm-list             list the variants
#   make llvm-clean            remove build/llvm and lib_llvm
#
# The toolchain is found through POWERPC_VLE_LLVM (default
# /opt/nxp/powerpc-vle-llvm).
#

CMAKE ?= cmake

LLVM_VARIANTS  = e200z1-soft
LLVM_VARIANTS += e200z3-soft e200z3-fp e200z3-spe e200z3-fp-spe
LLVM_VARIANTS += e200z4-soft e200z4-fp e200z4-spe e200z4-fp-spe
LLVM_VARIANTS += e200z4251n3-soft e200z4251n3-fp
LLVM_VARIANTS += e200z6-soft e200z6-fp e200z6-spe e200z6-fp-spe
LLVM_VARIANTS += e200z7-soft e200z7-fp e200z7-spe e200z7-fp-spe

LLVM_TARGETS = $(addprefix llvm-,$(LLVM_VARIANTS))

llvm: $(LLVM_TARGETS)

$(LLVM_TARGETS): llvm-%:
	$(CMAKE) --preset $* > /dev/null
	+$(CMAKE) --build --preset $*

llvm-list:
	@echo $(LLVM_VARIANTS)

llvm-clean:
	rm -fr build/llvm lib_llvm

#
# Source checks.
#
# format      checks formatting against .clang-format and fails on any
#             difference; it does not modify files.
# format-fix  rewrites the files in place.
# lint        runs cppcheck with the MISRA addon.
#

CLANG_FORMAT ?= clang-format
CPPCHECK     ?= cppcheck

C_SOURCE_DIRS = EWL_C EWL_Runtime
C_SOURCES = $(shell find $(C_SOURCE_DIRS) -name '*.c')
C_HEADERS = $(shell find $(C_SOURCE_DIRS) -name '*.h')

format:
	$(CLANG_FORMAT) --dry-run --Werror $(C_SOURCES) $(C_HEADERS)

format-fix:
	$(CLANG_FORMAT) -i $(C_SOURCES) $(C_HEADERS)

lint:
	$(CPPCHECK) --addon=misra --std=c89 --enable=warning,style,portability \
		--error-exitcode=1 --inline-suppr --quiet \
		-I EWL_C/include -I EWL_Runtime/include $(C_SOURCES)

#
# Debian package.
#
#   make deb        build the LLVM libraries, then build
#                   build/deb/e200-ewl2_<version>_all.deb
#   make deb-clean  remove build/deb
#
# The package installs under DEB_PREFIX (default /opt/nxp/e200_ewl2), next to
# the powerpc-vle-llvm toolchain, and keeps the layout of this tree:
#
#   EWL_C/include  EWL_C++/include  EWL_Runtime/include   headers
#   lib_llvm/<core>/<float dir>/                           clang-built archives
#   lib/                                                   GCC archives and
#                                                          specs (when present)
#   EWL_ReleaseNotes/                                      release notes
#
# The version is the EWL release (DEB_EWL_VERSION) followed by the date and
# hash of the packaged commit; ".dirty" is appended when tracked files have
# uncommitted changes. Override DEB_VERSION to set it outright.
#

DPKG_DEB ?= dpkg-deb

DEB_NAME        ?= e200-ewl2
DEB_PREFIX      ?= /opt/nxp/e200_ewl2
DEB_EWL_VERSION ?= 15.1
DEB_MAINTAINER  ?= $(shell whoami) <$(shell whoami)@$(shell hostname)>
DEB_OUT         ?= build/deb

DEB_GIT_DATE  = $(shell git log -1 --format=%cd --date=format:%Y%m%d)
DEB_GIT_HASH  = $(shell git rev-parse --short=12 HEAD)
DEB_GIT_DIRTY = $(shell git diff --quiet HEAD || echo .dirty)
DEB_VERSION  ?= $(DEB_EWL_VERSION)+git$(DEB_GIT_DATE).$(DEB_GIT_HASH)$(DEB_GIT_DIRTY)

DEB_STAGE = $(DEB_OUT)/$(DEB_NAME)
DEB_ROOT  = $(DEB_STAGE)$(DEB_PREFIX)
DEB_FILE  = $(DEB_OUT)/$(DEB_NAME)_$(DEB_VERSION)_all.deb

deb: llvm
	rm -fr $(DEB_STAGE)
	mkdir -p $(DEB_STAGE)/DEBIAN $(DEB_ROOT)/EWL_C $(DEB_ROOT)/EWL_C++ \
		$(DEB_ROOT)/EWL_Runtime
	cp -R EWL_C/include $(DEB_ROOT)/EWL_C/
	cp -R EWL_C++/include $(DEB_ROOT)/EWL_C++/
	cp -R EWL_Runtime/include $(DEB_ROOT)/EWL_Runtime/
	cp -R lib_llvm EWL_ReleaseNotes $(DEB_ROOT)/
	if [ -d lib ]; then cp -R lib $(DEB_ROOT)/; fi
	if [ -f Build_Tag.txt ]; then cp Build_Tag.txt $(DEB_ROOT)/; fi
	chmod -R u=rwX,go=rX $(DEB_STAGE)
	{ \
	echo 'Package: $(DEB_NAME)'; \
	echo 'Version: $(DEB_VERSION)'; \
	echo 'Architecture: all'; \
	echo 'Section: devel'; \
	echo 'Priority: optional'; \
	echo 'Maintainer: $(DEB_MAINTAINER)'; \
	echo "Installed-Size: $$(du -sk $(DEB_STAGE)/opt | cut -f1)"; \
	echo 'Recommends: powerpc-vle-llvm'; \
	echo 'Description: EWL C, C++ and runtime libraries for PowerPC e200 cores'; \
	echo ' Headers and static libraries of the Embedded Warrior Library'; \
	echo ' (EWL $(DEB_EWL_VERSION)) for bare-metal NXP e200 cores, built with the'; \
	echo ' powerpc-vle-llvm toolchain. Installed in $(DEB_PREFIX);'; \
	echo ' the clang-built archives are in $(DEB_PREFIX)/lib_llvm.'; \
	} > $(DEB_STAGE)/DEBIAN/control
	SOURCE_DATE_EPOCH=$$(git log -1 --format=%ct) \
		$(DPKG_DEB) --root-owner-group --build $(DEB_STAGE) $(DEB_FILE)

deb-clean:
	rm -fr $(DEB_OUT)

.PHONY: all c cpp rt cleanobj clean doc llvm llvm-list llvm-clean \
	$(LLVM_TARGETS) format format-fix lint deb deb-clean
