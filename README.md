# e200_ewl2

The Embedded Warrior Library (EWL 15.1) for bare-metal NXP PowerPC e200 cores:
the C library, the C++ library and the runtime, as shipped with S32 Design
Studio for Power Architecture v2017.R1, plus a clang build and Debian
packaging.

The sources are Freescale/NXP's and keep their original copyright notices.
This repository adds no licence of its own.

## Layout

| Path | Contents |
|---|---|
| `EWL_C/` | C library sources and headers (`libc`, `libc99`, `libm`, `libhosted`, `libuart_e200`) |
| `EWL_C++/` | C++ library sources and headers (`libc++`, `libstdc++`) |
| `EWL_Runtime/` | Start-up code, C++ ABI support and semihosting (`librt`) |
| `EWL_ReleaseNotes/` | Vendor release notes |
| `lib/` | GCC-built archives and the `ewl_*.specs` files |
| `lib_llvm/` | clang-built archives (generated, see below) |
| `CMakeLists.txt`, `CMakePresets.json`, `cmake/` | clang build |
| `Makefile` | Entry point for every build, check and packaging target |

## Building with clang (NXP PowerPC VLE LLVM)

Requires CMake 3.21 or later and the `powerpc-vle-llvm` toolchain. The
toolchain root is taken from `-DEWL_LLVM_ROOT=<dir>`, then the
`POWERPC_VLE_LLVM` environment variable, then `/opt/nxp/powerpc-vle-llvm`.

```bash
make -j8 llvm                # build every variant
make llvm-e200z4-fp-spe      # build one variant
make llvm-list               # list the variants
make llvm-clean              # remove build/llvm and lib_llvm
```

One variant can also be built with CMake directly:

```bash
cmake --preset e200z4-fp-spe
cmake --build --preset e200z4-fp-spe
```

Archives are written to `lib_llvm/<core>/<float dir>/`, mirroring the layout
of `lib/`. The GCC archives under `lib/` are never touched.

The toolchain builds EWL for each of its own runtime variants instead, with
`-DEWL_TARGET_FLAGS=<options of the variant>` (semicolon separated). Those
options replace the ones `EWL_CPU` and `EWL_FLOAT` select, `__PPC_VLE__` is
defined when they select VLE, and the archives go to `EWL_LIB_OUT` itself.
The library build ignores the default configuration file of an installed
toolchain (`--no-default-config`), which sets up applications, not EWL.

| Core | Float modes |
|---|---|
| e200z1 | soft |
| e200z3, e200z4, e200z6, e200z7 | soft, fp, spe, fp-spe |
| e200z4251n3 | soft, fp |

| Float mode | Meaning | Directory |
|---|---|---|
| soft | No SPE, software floating point | `<core>/` |
| fp | Single-precision EFPU | `<core>/fp/` |
| spe | SPE, software floating point | `<core>/spe/` |
| fp-spe | SPE and single-precision EFPU | `<core>/fp/spe/` |

This clang has no e200z0 or e200z2, which the GCC build also targets.
`libsupc++` is not rebuilt: its sources (GNU libsupc++) are not in this tree.

The vendor sources are not warning clean, so `-Wall -Wextra -Werror` is off
by default; turn it on with `-DEWL_WERROR=ON`.

## Building with GCC

The original vendor makefiles are still in place and need the S32DS
`powerpc-eabivle` GCC toolchain. `POWERPC_TOOLS` points at it and defaults to
`../powerpc-eabivle-4_9` beside this tree:

```bash
make            # C, C++ and runtime libraries
make c          # one of: c, cpp, rt
make cleanobj
make clean
```

`VENDOR` selects the `EWL_*.$(VENDOR).mak` makefiles; the ones in this tree
are `GCC`.

## Source checks

```bash
make format       # check against .clang-format; fails on a difference, changes nothing
make format-fix   # reformat in place
make lint         # cppcheck with the MISRA addon
make doc          # Doxygen, using Doxyfile
```

## Debian package

```bash
make deb          # build the clang variants, then the package
make deb-clean    # remove build/deb
```

`make deb` writes `build/deb/e200-ewl2_<version>_all.deb`. The package
installs under `/opt/e200-toolchain/e200_ewl2` (`DEB_PREFIX`) and keeps the
layout of this tree: the three `include` directories, `lib_llvm/`, `lib/`
when present, and the release notes.

The version is `15.1+git<commit date>.<commit hash>`, with `.dirty` appended
when tracked files have uncommitted changes. Set `DEB_VERSION` to override it.

## Changes from the vendor sources

- `EWL_C/src/math/fabsf.c` maps `__fabs` to the clang builtin.
- The semihosting system calls in `EWL_Runtime` build with clang.
- The C sources and headers were reformatted with clang-format. `#include`
  lines keep the vendor order (`SortIncludes: false`), because some headers
  depend on what precedes them.

`git log` has the unmodified vendor import of each changed file as its own
commit, so `git diff` against it shows exactly what was changed.
