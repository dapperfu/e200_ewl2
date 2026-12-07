# Rebuild the EWL libraries with the NXP PowerPC VLE LLVM toolchain.
#
# One configured build tree produces the libraries for ONE variant, selected
# by EWL_CPU and EWL_FLOAT. Use the presets in CMakePresets.json (one per
# variant) or the llvm targets of the top-level Makefile to build them all.
#
#   cmake --preset e200z4-fp-spe
#   cmake --build --preset e200z4-fp-spe
#
# Archives are written to ${EWL_LIB_OUT}/<cpu>/<float dir>/, mirroring the
# layout of the GCC-built archives under lib/ (which are never touched).
#
# The toolchain builds EWL for each of its runtime variants instead: it passes
# the target options of the variant in EWL_TARGET_FLAGS, and the archives go
# to ${EWL_LIB_OUT} itself.
#
# The source lists and flags follow EWL_C/EWL_C.GCC.mak,
# EWL_C++/EWL_C++.GCC.mak, EWL_Runtime/EWL_Runtime.GCC.mak and their
# config.PA-GCC.mak files. Differences from the GCC build are marked "LLVM:".

cmake_minimum_required(VERSION 3.21)

if(NOT CMAKE_TOOLCHAIN_FILE)
  set(CMAKE_TOOLCHAIN_FILE "${CMAKE_CURRENT_LIST_DIR}/cmake/powerpc-vle-llvm.cmake"
      CACHE FILEPATH "Toolchain file")
endif()

project(EWL LANGUAGES C CXX ASM)

# ---------------------------------------------------------------------------
# Variant selection
# ---------------------------------------------------------------------------

set(EWL_CPU "e200z4" CACHE STRING "Target core (-mcpu)")
set_property(CACHE EWL_CPU PROPERTY STRINGS
             e200z1 e200z3 e200z4 e200z4251n3 e200z6 e200z7)

set(EWL_FLOAT "fp_spe" CACHE STRING
    "Float mode: soft, fp (single-precision EFPU), spe (SPE, soft float), fp_spe (SPE + single-precision EFPU)")
set_property(CACHE EWL_FLOAT PROPERTY STRINGS soft fp spe fp_spe)

set(EWL_LIB_OUT "${CMAKE_SOURCE_DIR}/lib_llvm" CACHE PATH
    "Root directory for the built archives")
set(EWL_TARGET_FLAGS "" CACHE STRING
    "Target options of one toolchain runtime variant (semicolon separated). When set, they replace the options EWL_CPU and EWL_FLOAT select, and the archives go to EWL_LIB_OUT itself.")
set(EWL_OPT_FLAGS "-Os;-g" CACHE STRING
    "Optimization and debug flags (semicolon separated)")
set(EWL_DEBUG_PREFIX "S32DS/e200_ewl2" CACHE STRING
    "Path recorded in debug info in place of the source directory")
option(EWL_WERROR
       "Compile with -Wall -Wextra -Werror (the vendor sources are not warning clean)"
       OFF)

if(EWL_TARGET_FLAGS)
  # A runtime variant of the toolchain, built with that variant's options.
  # LLVM: __PPC_VLE__ selects the VLE forms of the inline assembly, as
  # BASIC_VLE_CFLAGS does; a Book E variant (BASIC_BOOKE_CFLAGS) leaves it
  # undefined. The compiler reports which of the two the options select.
  include(CheckSymbolExists)
  set(_ewl_target_flags ${EWL_TARGET_FLAGS})
  string(REPLACE ";" " " CMAKE_REQUIRED_FLAGS "${EWL_TARGET_FLAGS}")
  unset(EWL_TARGET_VLE CACHE)
  check_symbol_exists(__VLE__ "" EWL_TARGET_VLE)
  unset(CMAKE_REQUIRED_FLAGS)
  if(EWL_TARGET_VLE)
    list(APPEND _ewl_target_flags -D__PPC_VLE__=1)
  endif()
  set(_ewl_out "${EWL_LIB_OUT}")
else()
  # LLVM: this clang has no e200z0 or e200z2, which the GCC build also
  # targets.
  set(_ewl_cpus e200z1 e200z3 e200z4 e200z4251n3 e200z6 e200z7)
  if(NOT EWL_CPU IN_LIST _ewl_cpus)
    message(FATAL_ERROR "EWL_CPU='${EWL_CPU}' is not one of: ${_ewl_cpus}")
  endif()

  # Float modes each core can run. e200z1 has no SPE or EFPU; e200z4251n3 has
  # the scalar single-precision EFPU but no SPE.
  set(_ewl_float_e200z1      soft)
  set(_ewl_float_e200z3      soft fp spe fp_spe)
  set(_ewl_float_e200z4      soft fp spe fp_spe)
  set(_ewl_float_e200z4251n3 soft fp)
  set(_ewl_float_e200z6      soft fp spe fp_spe)
  set(_ewl_float_e200z7      soft fp spe fp_spe)
  if(NOT EWL_FLOAT IN_LIST _ewl_float_${EWL_CPU})
    message(FATAL_ERROR
      "EWL_FLOAT='${EWL_FLOAT}' is not available for ${EWL_CPU}; "
      "choose one of: ${_ewl_float_${EWL_CPU}}")
  endif()

  # LLVM: mapping of the GCC float options, which this clang does not accept
  # (-mabi=spe, -mfpu=sp_full, -mfloat-gprs=single):
  #   GCC -mno-spe -msoft-float                        -> soft
  #   GCC -mno-spe -mfpu=sp_full -mfloat-gprs=single   -> fp
  #   GCC -mspe -mabi=spe -msoft-float                 -> spe
  #   GCC -mspe -mabi=spe -mfpu=sp_full ...=single     -> fp_spe
  if(EWL_FLOAT STREQUAL "soft")
    set(_ewl_float_flags -mno-spe -msoft-float)
    set(_ewl_float_dir "")
  elseif(EWL_FLOAT STREQUAL "fp")
    # SHELL: keeps CMake from de-duplicating the repeated -Xclang.
    set(_ewl_float_flags
        "SHELL:-Xclang -target-feature -Xclang +efp-scalar-only")
    set(_ewl_float_dir "fp")
  elseif(EWL_FLOAT STREQUAL "spe")
    set(_ewl_float_flags -mspe -msoft-float)
    set(_ewl_float_dir "spe")
  else()
    set(_ewl_float_flags -mspe)
    set(_ewl_float_dir "fp/spe")
  endif()

  set(_ewl_target_flags
      -mcpu=${EWL_CPU} -mvle ${_ewl_float_flags} -D__PPC_VLE__=1)
  set(_ewl_out "${EWL_LIB_OUT}/${EWL_CPU}")
  if(_ewl_float_dir)
    string(APPEND _ewl_out "/${_ewl_float_dir}")
  endif()
endif()

# ---------------------------------------------------------------------------
# Common flags (PLATFORM_FLAGS, BASIC_ALIGN_4_CFLAGS, BASIC_VLE_CFLAGS, OPTS)
# ---------------------------------------------------------------------------

# Keep CMake from adding its own per-configuration flags.
set(CMAKE_C_FLAGS_INIT "")
set(CMAKE_BUILD_TYPE "" CACHE STRING "Unused; see EWL_OPT_FLAGS" FORCE)

add_compile_options(
  ${_ewl_target_flags}
  -funsigned-char
  -mregnames
  -D__PPC_EABI__=1
  ${EWL_OPT_FLAGS}
  -ffunction-sections
  -fdata-sections
  "-fdebug-prefix-map=${CMAKE_SOURCE_DIR}=${EWL_DEBUG_PREFIX}"
  # LLVM: -mbig and -meabi are implied by the powerpc-eabi target and are
  # rejected as options. -misel is left to -mcpu rather than forced.
  # LLVM: without -fno-builtin clang may turn the library's own memcpy,
  # memset and similar loops into calls to themselves.
  -fno-builtin
  # LLVM: the toolchain has compiler-rt builtins for a subset of variants
  # only. That matters when linking an application, not for archives.
  -Wno-missing-multilib
  # LLVM: an installed toolchain's default configuration file sets up
  # applications for its own copy of EWL. The library sets up its own headers
  # and prefix files.
  --no-default-config
)

if(EWL_WERROR)
  add_compile_options(-Wall -Wextra -Werror)
endif()

# ---------------------------------------------------------------------------
# Helper
# ---------------------------------------------------------------------------

# ewl_library(<target> <output name>
#             SOURCES <files...> INCLUDES <dirs...> OPTIONS <flags...>)
function(ewl_library target output_name)
  cmake_parse_arguments(ARG "" "" "SOURCES;INCLUDES;OPTIONS" ${ARGN})
  if(NOT ARG_SOURCES)
    message(FATAL_ERROR "No sources found for ${target}")
  endif()
  add_library(${target} STATIC ${ARG_SOURCES})
  target_include_directories(${target} SYSTEM PRIVATE ${ARG_INCLUDES})
  target_compile_options(${target} PRIVATE -nostdinc ${ARG_OPTIONS})
  set_target_properties(${target} PROPERTIES
    OUTPUT_NAME "${output_name}"
    PREFIX "lib"
    SUFFIX ".a"
    ARCHIVE_OUTPUT_DIRECTORY "${_ewl_out}")
endfunction()

# ---------------------------------------------------------------------------
# EWL_C: libc, libc99, libm, libuart_e200
# ---------------------------------------------------------------------------

set(_c "${CMAKE_SOURCE_DIR}/EWL_C")

set(_ewl_c_includes
  "${_c}/include"
  "${_c}/src"
  "${_c}/include/sun_math"
  "${CMAKE_SOURCE_DIR}/EWL_Runtime/include")

file(GLOB _c_all CONFIGURE_DEPENDS
  "${_c}/src/assert/*.c"
  "${_c}/src/ctype/*.c"
  "${_c}/src/errno/*.c"
  "${_c}/src/locale/*.c"
  "${_c}/src/signal/*.c"
  "${_c}/src/stdio/*.c"
  "${_c}/src/stdlib/*.c"
  "${_c}/src/strings/*.c"
  "${_c}/src/extras/str_extra.c"
  "${_c}/src/pa/*.c")
# Not part of any library in the GCC build: small_string.c, vec_memcpy.c.
# fenv.ppc.c belongs to libm.
list(FILTER _c_all EXCLUDE REGEX "/pa/(small_string|vec_memcpy|fenv\\.ppc)\\.c$")

# __printformat.c and __scanformat.c go to libc99 only; libc uses the
# ewl_printf implementations instead.
set(_c_c99only ${_c_all})
list(FILTER _c_c99only INCLUDE REGEX "/__(printformat|scanformat)\\.c$")
set(_c_common ${_c_all})
list(FILTER _c_common EXCLUDE REGEX "/__(printformat|scanformat)\\.c$")

file(GLOB _c_wide CONFIGURE_DEPENDS "${_c}/src/wchar/*.c" "${_c}/src/wctype/*.c")
file(GLOB _c_fmt  CONFIGURE_DEPENDS "${_c}/src/ewl_printf/*.c")
file(GLOB _c_asm  CONFIGURE_DEPENDS "${_c}/src/pa/*.S")
file(GLOB _c_math CONFIGURE_DEPENDS "${_c}/src/math/*.c")

# LLVM: the GCC build passes no -std for libc, which meant gnu89 for that
# compiler. clang defaults to gnu17, so gnu89 is stated explicitly.
ewl_library(ewl_c c
  SOURCES  ${_c_common} ${_c_fmt} ${_c_asm}
  INCLUDES ${_ewl_c_includes}
  OPTIONS  -std=gnu89 -include lib_ewl.prefix)

ewl_library(ewl_c99 c99
  SOURCES  ${_c_common} ${_c_c99only} ${_c_wide} ${_c_asm}
  INCLUDES ${_ewl_c_includes}
  OPTIONS  -std=c99 -include lib_c99.prefix -D_EWL_C_LOCALE_ONLY=1)

ewl_library(ewl_m m
  SOURCES  ${_c_math} "${_c}/src/pa/fenv.ppc.c"
  INCLUDES ${_ewl_c_includes}
  OPTIONS  -D_EWL_BUILDING_LIBM=1 -std=c99 -include libm.prefix)

# LLVM: the GCC build passes the CodeWarrior option -lang=c99 here and the
# shipped libuart_e200.a is empty; -std=c99 is used instead. The GCC build
# makes one copy (e200z2, soft float); here it is built for every variant.
ewl_library(ewl_uart_e200 uart_e200
  SOURCES  "${_c}/src/sys/uart_console_io.c"
  INCLUDES ${_ewl_c_includes}
  OPTIONS  -std=c99 -include lib_c99.prefix -D_EWL_C_LOCALE_ONLY=1
           -D_EWL_CONSOLE_SUPPORT=1)

# ---------------------------------------------------------------------------
# EWL_Runtime: librt, libhosted
# ---------------------------------------------------------------------------

set(_rt "${CMAKE_SOURCE_DIR}/EWL_Runtime")

set(_ewl_rt_includes
  "${_c}/include"
  "${_rt}/include"
  "${_rt}/include/pa"
  "${_c}/include/extras")

file(GLOB _rt_c CONFIGURE_DEPENDS "${_rt}/src/*.c")
list(FILTER _rt_c EXCLUDE REGEX "/StaticInitializers\\.c$")
file(GLOB _rt_hosted CONFIGURE_DEPENDS "${_rt}/src/pa/semihosted*.c")

ewl_library(ewl_rt rt
  SOURCES  ${_rt_c}
  INCLUDES ${_ewl_rt_includes}
  OPTIONS  -std=c99 -include lib_runtime.prefix -D_EWL_C_LOCALE_ONLY=1)

# LLVM: the semihosting sources call undeclared functions (malloc, free,
# __read_file, ...). GCC warns about that; clang makes it an error unless
# it is downgraded again.
ewl_library(ewl_hosted hosted
  SOURCES  ${_rt_hosted}
  INCLUDES ${_ewl_rt_includes}
  OPTIONS  -std=c99 -include lib_runtime.prefix -D__SEMIHOSTING
           -D_EWL_C_LOCALE_ONLY=1
           -Wno-error=implicit-function-declaration
           -Wno-error=int-conversion)

# ---------------------------------------------------------------------------
# EWL_C++: libstdc++, libc++
# ---------------------------------------------------------------------------

set(_cxx "${CMAKE_SOURCE_DIR}/EWL_C++")

set(_ewl_cxx_includes "${_cxx}/include" "${_c}/include")

# LLVM: -fno-access-control. ewl_smart_pointers reads a private member
# (shared_ptr_deleter_common::use_count_) from another class, which GCC
# accepted and clang rejects.
set(_ewl_cxx_options
  -nostdinc++
  -fno-threadsafe-statics
  -fno-use-cxa-atexit
  -frtti
  -std=c++0x
  -fno-access-control)

file(GLOB _cxx_src CONFIGURE_DEPENDS "${_cxx}/src/*.cpp")

ewl_library(ewl_stdcxx stdc++
  SOURCES  ${_cxx_src}
  INCLUDES ${_ewl_cxx_includes}
  OPTIONS  ${_ewl_cxx_options} -include lib_c++.prefix -D_EWL_C_LOCALE_ONLY=1)

ewl_library(ewl_cxx c++
  SOURCES  ${_cxx_src}
  INCLUDES ${_ewl_cxx_includes}
  OPTIONS  ${_ewl_cxx_options} -include lib_ewl_c++.prefix)

# ---------------------------------------------------------------------------

if(EWL_TARGET_FLAGS)
  message(STATUS "EWL variant: ${EWL_TARGET_FLAGS} -> ${_ewl_out}")
else()
  message(STATUS "EWL variant: ${EWL_CPU} / ${EWL_FLOAT} -> ${_ewl_out}")
endif()
message(STATUS
  "libsupc++.a is not rebuilt: its sources (GNU libsupc++) are not in this tree.")
