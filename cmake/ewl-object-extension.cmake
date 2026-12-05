# Loaded through CMAKE_USER_MAKE_RULES_OVERRIDE (see powerpc-vle-llvm.cmake)
# while each language is being enabled.
#
# CMake's "Generic" platform names objects <file>.<ext>.obj. Archive members
# are named <file>.o instead, as in the GCC-built EWL archives.

foreach(_ewl_lang C CXX ASM)
  set(CMAKE_${_ewl_lang}_OUTPUT_EXTENSION ".o")
  set(CMAKE_${_ewl_lang}_OUTPUT_EXTENSION_REPLACE 1)
endforeach()
unset(_ewl_lang)
