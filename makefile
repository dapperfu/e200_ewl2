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

.PHONY: all c cpp rt cleanobj clean doc llvm llvm-list llvm-clean \
	$(LLVM_TARGETS) format format-fix lint
