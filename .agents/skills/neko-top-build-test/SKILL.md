---
name: neko-top-build-test
description: Configure, build and test Neko-TOP - setup.sh flags, the plain CMake route with NEKO_DIR, running the ctest suite or one test by label or regex, the test tiers and labels, and adding a pFUnit unit test and getting it registered.
---

# Neko-TOP Build and Test

Use this skill to build Neko-TOP, run its tests, or add a unit test. Writing
the code under test is covered by `neko-top-extend`.

## Ground truth

Read these before running anything. If this skill and the files disagree, the
files win and this skill should be updated.

- `setup.sh` (`./setup.sh -h` prints the flags and variables) and
  `scripts/dependencies.sh` (`find_neko`, `find_pfunit`, ...).
- `documentation/pages/user_guide/installation.md`: variables, `prepare.env`,
  build types. `documentation/pages/dev_guide/testing.md`: build types,
  runtime checks, regression and validation tests.
- `CMakeLists.txt` (root), `tests/CMakeLists.txt`, `tests/unit/CMakeLists.txt`
  and the `CMakeLists.txt` of each test folder.
- `.github/workflows/check_compile.yml`: what CI runs.

## Build with setup.sh

```sh
./setup.sh -t            # resolve dependencies, build with tests (Testing type)
./setup.sh -t -e         # also build the examples
./setup.sh -d CUDA       # device backend: CPU (default), CUDA or HIP
```

Other flags: `-c` clean `build/` first, `--clean-neko` also reconfigure Neko
(and wipe `build/`), `--docs` build the documentation, `-q` quiet. The build
directory is `build/`. `-t` does not run the suite. CUDA needs `CUDA_ARCH`
and `CUDA_DIR` in the environment (or in `prepare.env`).

`NEKO_DIR` is both the Neko source checkout and its install prefix, and
`setup.sh` may configure, build and install Neko in place there (see
`find_neko` in `scripts/dependencies.sh`: it does so when the tree has
`configure.ac` and is not configured yet, or with `--clean-neko`). Use a
`NEKO_DIR` you are happy to have modified. An installed Neko without
`configure.ac` is reused untouched. The backend of Neko-TOP is read from the
`backend` entry of `neko.pc`, so the `-d` you pass to `setup.sh` must match
the Neko in `NEKO_DIR`.

## Build with plain CMake

Use this when `setup.sh` must not touch `NEKO_DIR`, or to rebuild quickly.
Neko must already be installed under `NEKO_DIR` (absolute path; its
`lib*/libneko.a` and `lib*/pkgconfig/neko.pc` are what CMake looks for).
pFUnit (`PFUNIT_DIR`, default `external/pfunit`) and JSON-Fortran must be
findable too; `setup.sh` is the easy way to get them the first time.

```sh
export NEKO_DIR=/absolute/path/to/neko
cmake -B build -S . -DBUILD_TESTING=ON -DCMAKE_BUILD_TYPE=Testing
cmake --build build --parallel
```

CMake caches the Neko lookup: after changing `NEKO_DIR`, start from an empty
`build/` or configure with `--fresh` (see `installation.md`).

## Running tests

ctest only runs; it never builds. Run `cmake --build build` after every source
change first.

```sh
ctest --test-dir build -N                      # list the registered tests
ctest --test-dir build -LE sensitivity_slow    # the normal suite
ctest --test-dir build -L unit --output-on-failure --parallel   # as in CI
ctest --test-dir build -R mapping_finite       # one test, by name regex
```

`tests/test.sh` is a wrapper (`./tests/test.sh -h`).

Labels (as set with `LABELS` in the test CMake files):

| Label | Meaning |
| --- | --- |
| `unit` | pFUnit tests and the three lint tests; mandatory in CI |
| `lint` | the three `lint_*` tests described below |
| `sensitivity` | finite-difference checks of the adjoint, unit and regression |
| `regression` | compare against recorded references |
| `sensitivity_slow` | steady-state regression sweeps, tens of minutes |
| `valgrind` | memory-checked regression runs, `check_valgrind.yml` |
| `validation` | hours-long; only with `-DNEKO_TOP_VALIDATION_TESTS=ON` |

Component labels (`mapping`, `mma`, `adjoint`, `design`, `checkpointing`,
`constraints`) narrow a run further.

A bare `ctest` exits non-zero by design: the slow sensitivity tier is skipped
unless `NEKO_TOP_RUN_SENSITIVITY_REGRESSION` is set, and a sentinel test named
`sensitivity_slow_tier_opted_in__...` fails to say so. Use `-LE
sensitivity_slow`, or set the variable to run the slow tier (about 50 minutes,
see `tests/regression/sensitivity/CMakeLists.txt`).

## Adding a pFUnit unit test

1. Write `<name>.pf` in the folder of its subject under `tests/unit/` (for
   example `tests/unit/mapping/`). Look at a neighbouring `.pf` first for the
   module layout, and at `tests/unit/optimizer/optimizer_checkpoint.pf` for
   precision handling.
2. Register it in the `CMakeLists.txt` of that folder, copying a neighbouring
   block:
   - `add_pfunit_ctest(<name> TEST_SOURCES <name>.pf LINK_LIBRARIES
     Neko-TOP::neko-top MAX_PES <n>)`, with `TEST_SOURCES` **relative** to
     that `CMakeLists.txt`;
   - `add_dependencies(Unit <name>)`;
   - `set_tests_properties(<name> PROPERTIES LABELS "unit;<area>"
     ENVIRONMENT "NEKO_LOG_FILE=<name>.log" TIMEOUT 120)`.
   A new folder also needs `add_subdirectory(<folder>)` in
   `tests/unit/CMakeLists.txt`. Do not rely on the `PFUNIT_TEST_SOURCES` list
   in that file: nothing fills it at this commit.
3. Make tolerances follow the working precision: `use math, only: NEKO_EPS`
   and scale it, as in the files above, rather than writing a fixed number.
   Tests run in single and double precision.
4. Reconfigure, build, and run it by name: `cmake --build build`, then
   `ctest --test-dir build -R <name> --output-on-failure`. A test never seen
   in `ctest -N` was not registered.

## What the lint tests enforce

All three are in `tests/CMakeLists.txt`, labelled `lint;unit`, and run in
seconds.

- `lint_test_depends` (`tests/check_test_depends.cmake`): every entry of a
  test's `DEPENDS` property must name a registered test. CTest silently
  ignores other entries, such as a build-target name. Depend on a test that
  builds the target (`sensitivity_regression_build` is an example).
- `lint_pfunit_test_sources` (`tests/check_pfunit_test_sources.cmake`): no
  `TEST_SOURCES ... .pf` may be absolute or start with
  `${CMAKE_CURRENT_SOURCE_DIR}`, or pFUnit writes its generated driver into
  the source tree.
- `lint_mpi_bindings` (`tests/check_mpi_bindings.cmake`): reads the built
  library with `nm` and fails if any MPI call links to the legacy F77 binding.
  Every MPI routine a file calls must be in its `use mpi_f08, only:` list.

## Before handing over

- `ctest --test-dir build -LE sensitivity_slow` passes after a fresh build.
- Say which backends and tiers were not run, for example the slow tier or a
  CUDA/HIP build, and why.
