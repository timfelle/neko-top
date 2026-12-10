# Testing {#testing}

\note This section is under construction.


\warning The use of pFUnit requires an up to date version as there are issues in
the pFUnit CTest macros that are fixed in the latest version. In particular the
fix was included in version 4.7.1 of pFUnit.


## Unit Testing

The unit sensitivity and steady-objective drivers call
`solver_tolerance_floor_apply` (`tests/shared/solver_tolerance_floor.f90`) right
after reading the case. For steady-type cases (`strict_convergence` or a
`steady` simulation component) it raises the Krylov and steady tolerances that
the case sets to `max(case value, x * NEKO_EPS)`, with x = 1 for velocity and
scalar, 30 for pressure and 1e4 for `steady`. In double precision this changes
nothing. See the module's docstring for the covered keys.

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
criterion is a norm and cannot be negative, so the fluid is never frozen, in any
working precision. The cases carry a comment saying so, and a warning that
`solver_tolerance_floor_apply` must not be applied to them: it would raise the
negative tolerance and restore the early freeze.

**Why.** The finite-difference (FD) check compares an unperturbed solve with
perturbed solves. With the former `tol` of 1e-10 the unperturbed solve froze at
step 559 of 1000, while the perturbed solves mostly ran to the end (one froze at
step 793 in two of the cases), so the base and perturbed objectives were taken
at different times. At the smallest step, h = 1e-4, the difference quotient
amplifies a relative change of 4e-13 in the objective into about 4 % of the FD
error, and the former references contained that artefact. The table gives the
deviation of the h = 1e-4 FD error from the linear-in-h trend fitted on the
larger steps (magnitudes). The frozen-base values are from re-runs of the
unmodified cases; computed from the old committed references themselves they
are 4.2e-2, 3.9e-2, 3.1e-2 and 3.3e-3 (viscous, brinkman, weights,
dissipation).

| Case                   | Base frozen | Run to the end |
|------------------------|-------------|----------------|
| `viscous_dissipation`  | 4.2e-2      | 2.0e-4         |
| `brinkman_dissipation` | 3.0e-2      | 1.2e-3         |
| `dissipation_weights`  | 2.3e-2      | 1.4e-3         |
| `dissipation`          | 2.6e-3      | 4.4e-4         |

**Why not a tighter or precision-scaled tolerance.** The steady criterion
(change between consecutive steps divided by dt) does not go to zero. In double
precision it plateaus near 1e-10 (minimum 3.6e-11), set by the pressure
increment divided by dt = 1e-3; the velocity part flattens at or below 3e-13.
Once the flow is steady, the criterion measures solver and round-off noise
divided by dt, so running longer does not lower it: it reached 1e-8 by step 450
and stayed between 3e-11 and 6e-10 up to step 1000, and a case run ten times
longer plateaus at the same level. A smaller dt cannot be expected to lower it
either. Tightening the Krylov tolerances to machine epsilon left the plateau
unchanged. The freeze step, and through it the comparison with the reference,
moves when the tolerance changes by a few percent (two cases reproduce the
former references only within -0.8 % and +3.2 % of 1e-10).

The precision matters too: in single precision the criterion of these four
cases never dropped below 4.6e-2, so single-precision builds never froze, even
with the former tolerance of 1e-10, while double precision froze at step 559.
The former cases thus did different things in the two precisions; now both run
to the end. In single precision these cases still fail their finite-difference
check because of cancellation at the smallest perturbation (errors 0.15 to
0.41 at h = 1e-4); this change does not address that.

No tolerance of the form
x * epsilon is therefore both reachable and robust.

**References.** The four references were regenerated from the corrected cases.
The objective column is unchanged to round-off (at most 3e-15 relative), the
FD-estimate column changed by at most 8.4e-7 relative and the error column by up
to 4.1e-2 relative, at h = 1e-4. The comparison tolerances in `FD_check.py`
(5e-6 on values, 1e-2 on the error column), the FD steps and the ctest timeouts
are unchanged. The per-case `fd_test_tolerance` bounds were re-derived from the
run-to-end data with the recipe in `tests/unit/sensitivity/readme.md` and only
tightened: `viscous_dissipation` stays at 5e-5, `brinkman_dissipation` and
`dissipation_weights` go from 3e-5 to 2e-5, and `dissipation`, which had none
and used the driver default of 1e-3, now sets 4e-5. Each case takes about 1.3
times the former wall time (about 300 s, against a timeout of 1800 s).

**Exceptions.** `passive_scalar` keeps its steady freeze: its base and
perturbed solves all freeze at the same step (7247 of 10000), so there is no
time mismatch (trend deviation 3.2e-3 frozen, 3.3e-3 run to the end).
`scalar_mixing` freezes the fluid by design.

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
