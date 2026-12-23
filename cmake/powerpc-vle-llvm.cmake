# CMake toolchain file for the NXP PowerPC VLE LLVM toolchain.
#
# The toolchain root is taken, in order, from:
#   1. -DEWL_LLVM_ROOT=<dir> on the cmake command line
#   2. the POWERPC_VLE_LLVM environment variable
#   3. /opt/nxp/powerpc-vle-llvm
#
# Only the tools are selected here. The CPU, VLE and float-mode flags are
# added per variant by the top-level CMakeLists.txt (EWL_CPU / EWL_FLOAT).

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR powerpc)

if(NOT EWL_LLVM_ROOT)
  if(DEFINED ENV{POWERPC_VLE_LLVM})
    set(EWL_LLVM_ROOT "$ENV{POWERPC_VLE_LLVM}")
  else()
    set(EWL_LLVM_ROOT "/opt/nxp/powerpc-vle-llvm")
  endif()
endif()
set(EWL_LLVM_ROOT "${EWL_LLVM_ROOT}" CACHE PATH
    "Root of the NXP PowerPC VLE LLVM toolchain")

# A Windows-hosted toolchain names its tools with .exe.
set(_ewl_x "")
if(EXISTS "${EWL_LLVM_ROOT}/bin/clang.exe")
  set(_ewl_x ".exe")
endif()

if(NOT EXISTS "${EWL_LLVM_ROOT}/bin/clang${_ewl_x}")
  message(FATAL_ERROR
    "No clang found under EWL_LLVM_ROOT='${EWL_LLVM_ROOT}'. "
    "Set -DEWL_LLVM_ROOT=<dir> or the POWERPC_VLE_LLVM environment variable.")
endif()

set(CMAKE_C_COMPILER   "${EWL_LLVM_ROOT}/bin/clang${_ewl_x}")
set(CMAKE_CXX_COMPILER "${EWL_LLVM_ROOT}/bin/clang++${_ewl_x}")
set(CMAKE_ASM_COMPILER "${EWL_LLVM_ROOT}/bin/clang${_ewl_x}")
set(CMAKE_AR           "${EWL_LLVM_ROOT}/bin/llvm-ar${_ewl_x}"     CACHE FILEPATH "Archiver")
set(CMAKE_RANLIB       "${EWL_LLVM_ROOT}/bin/llvm-ranlib${_ewl_x}" CACHE FILEPATH "Ranlib")

# The toolchain ships no C library (EWL is the C library), so compiler checks
# must not try to link an executable.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
set(CMAKE_TRY_COMPILE_PLATFORM_VARIABLES EWL_LLVM_ROOT)

# Name objects <file>.o rather than the Generic platform's <file>.<ext>.obj.
set(CMAKE_USER_MAKE_RULES_OVERRIDE
    "${CMAKE_CURRENT_LIST_DIR}/ewl-object-extension.cmake")

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
