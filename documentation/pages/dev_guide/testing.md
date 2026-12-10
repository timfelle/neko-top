# Testing {#testing}

\note This section is under construction.


\warning The use of pFUnit requires an up to date version as there are issues in
the pFUnit CTest macros that are fixed in the latest version. In particular the
fix was included in version 4.7.1 of pFUnit.


## Unit Testing

## Build types {#testing-build-types}

`./setup.sh -t` builds tests and, unless a build type is already chosen
(the `CMAKE_BUILD_TYPE` environment variable), defaults `CMAKE_BUILD_TYPE` to
`Testing`. `Testing` is an optimised configuration (`-g -O2` for GNU, debug
symbols kept) with the same warning set as `Debug`, so the test suite runs at
a realistic speed while still surfacing compiler warnings. See the
[setup script variables](@ref installation-setup) for the other build types
and `CMAKE_BUILD_TYPE`.

## Runtime checks {#testing-runtime-checks}

GNU builds can additionally enable bounds/do/pointer/recursion checking,
floating-point exception traps and poisoned values for uninitialised variables
via `-DNEKO_TOP_RUNTIME_CHECKS=ON` (default `AUTO`). Setting `AUTO` enables
runtime known passing checks for `Debug` builds and disables them otherwise.
Setting `ON` enables all runtime checks regardless of the build type, and
setting `OFF` disables all runtime checks.

### Known failing tests with runtime checks enabled

- Several tests currently fail with it enabled, due to collapsed-index loops in
the sources (for example `x(i,1,1,1)` with `i` running over the whole array,
which `-fcheck=bounds` rejects).

## Regression testing {#testing-regression}

`tests/regression/mma/run.sh` and `tests/regression/sensitivity/run.sh` are
developer scripts that run their regression cases directly against an
already-built `reg_mma_bin` / `sensitivity_regression_driver`, independently
of `ctest`. Both locate the binary in the build tree (its
`RUNTIME_OUTPUT_DIRECTORY`) via `NEKO_TOP_BUILD_DIR`, which defaults to
`<repo root>/build` -- the directory `./setup.sh -t` creates -- and can be
set to a differently-named build directory.

### Steady FD cases run to the end time {#testing-regression-steady}

The steady regression sensitivity cases `viscous_dissipation`,
`brinkman_dissipation`, `dissipation` and `dissipation_weights` run every
forward solve to the end time. Their `steady` simulation component stays in
place and still writes `steady_state_data.csv`, but its `tol` is `-1.0`. The
criterion is a norm and cannot be negative, so the fluid is never frozen. The
cases carry a comment saying so.

**Why.** The finite-difference (FD) check compares an unperturbed solve with
perturbed solves. With the former `tol` of 1e-10 the two did not stop at the
same step: in the former references the objective of every perturbed solve
equals the run-to-end value to round-off, while the base objective differs from
it by 2e-14 to 4e-13 relative. At the smallest step, h = 1e-4, the difference
quotient amplifies that difference into up to a few per cent of the FD error,
and the former references contained that artefact. The table gives the
deviation of the h = 1e-4 FD error from the linear-in-h trend fitted on
h = 1e-2 and 1e-3 (magnitudes), computed from the former references and from
the regenerated ones.

| Case                   | Former references | Run to the end |
|------------------------|-------------------|----------------|
| `viscous_dissipation`  | 4.2e-2            | 2.0e-4         |
| `brinkman_dissipation` | 5.2e-2            | 4.9e-4         |
| `dissipation_weights`  | 1.7e-2            | 5.5e-4         |
| `dissipation`          | 3.3e-3            | 4.4e-4         |

**Why not a tighter tolerance.** The steady criterion is the change between
consecutive steps divided by dt. In the run-to-end solves of these cases,
sampled every 50 steps, the criterion of the base solve is set by the pressure:
1.7e-8 at step 450, 9.0e-10 at step 500, 3.1e-9 at step 550, and between
8.7e-11 and 4.4e-10 from step 600 to step 1000, while the velocity part stays at
or below 8.1e-13 from step 650. It does not decrease steadily, so the step at
which a tolerance near 1e-10 is first met is set by noise. The perturbed solves
decay more slowly, with a criterion roughly proportional to the step: at step
1000 its pressure part is 2.2e-7 to 6.1e-7 at h = 1e-1 and 1.4e-10 to 1.7e-9 at
h = 1e-4, and none of them is below 1e-10 at a sampled step. Any tolerance in
that range therefore stops the base and the perturbed solves at different
steps, or not at all.

**References.** The four references were regenerated from the corrected cases
(double precision, CPU, 2 ranks). The objective column is unchanged to
round-off (at most 2.2e-15 absolute), the FD-estimate column changed by at most
4.7e-9 absolute (at h = 1e-4) and the error column by up to 5.5 % relative, at
h = 1e-4. The comparison tolerances in `FD_check.py`, the per-case
`fd_test_tolerance` bounds, the FD steps and the ctest timeouts are unchanged.

**Exceptions.** `passive_scalar` keeps its steady freeze; it was not
re-measured for this change. `scalar_mixing` freezes the fluid by design.

**Adding a steady FD regression case.** Either make sure that the base and all
perturbed solves freeze at the same step (compare `steady_state_data.csv`), or
run to the end time with a negative `tol`. Do not rely on a freeze step when
generating a reference.

## Validation tests {#testing-validation}

Validation tests reproduce published results and run for hours, so they are
not registered by default. Configure with `-DNEKO_TOP_VALIDATION_TESTS=ON` to
register them, and select them with `ctest -L validation`. They do not carry
the `regression` label, so `ctest -L regression` never runs them.

- `borrvall_rugby_ball_validation_0p8` runs the Borrvall & Petersson (2003)
  rugby ball with a fluid volume fraction of 0.8 (about 80 minutes on eight
  MPI ranks; set `NEKO_TOP_RUGBY_BALL_RANKS` to use another count). It checks
  that the final objective is within 2% of the paper's 31.75, that the final
  design is feasible, and that the paper's stopping rule is met before the
  last iteration.

The fast `borrvall_rugby_ball_regression` test runs the same physics on a
small mesh for a few iterations and compares the whole optimization history
with a stored reference. It is part of the default suite.

## Keeping test executables in sync {#testing-build-fixtures}

CTest only runs tests; it does not build anything. After editing the sources,
build before testing, or `ctest` runs the executables from the previous build:

```bash
cmake --build build
ctest --test-dir build
```

Some regression tests register their build step as a test of its own, so that
running `ctest` alone keeps their executable in sync with the sources. The CI
job for the valgrind regression tests relies on this, as it runs `ctest`
without a separate build step. In `tests/regression/valgrind/CMakeLists.txt`:

- `regression_valgrind_build` runs `cmake --build` for `reg_valgrind_bin` and
  is the setup test (`FIXTURES_SETUP`) of the `regression_valgrind_bin`
  fixture.
- `regression_valgrind_steady_mixer` and `regression_valgrind_unsteady_mixer`
  require that fixture (`FIXTURES_REQUIRED`).

Concurrent `cmake --build` calls on one build tree race on shared outputs, so
every test that builds in the tree should take the `neko_top_build_tree`
resource lock (`RESOURCE_LOCK`). CTest then never runs two of them at once
under `ctest -j`.
