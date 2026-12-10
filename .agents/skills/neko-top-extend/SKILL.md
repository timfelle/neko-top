---
name: neko-top-extend
description: Add or change a Neko-TOP objective, constraint, mapping function, design type, optimiser, simulation component or source term, including registration, CMake wiring, documentation and the finite-difference sensitivity test that must accompany it.
---

# Extending Neko-TOP

Use this skill when adding a new type to the optimisation chain, or changing
one. Building and running tests is covered by `neko-top-build-test`; the case
file side by `neko-top-case-setup`.

## Ground truth

Read these first. If this skill and the files disagree, the files win and
this skill should be updated.

- `documentation/pages/dev_guide/contributing.md` and `code-structure.md`:
  style gates and the design, problem, optimiser, simulation, continuation
  objects.
- `documentation/pages/theory/adjoint.md`: what an adjoint forcing and a
  sensitivity are, before touching either.
- `tests/unit/sensitivity/readme.md`: the finite-difference (FD) harness,
  its case keys and how tolerances are derived.
- The factory file of the kind you extend (list below), and the sibling you
  copy from.

## Where each kind of type lives

Each entry: copy from / register in / CMake list / user doc page.

- Objective: a file in `sources/problem/objectives/`; register in
  `objective_factory.f90`; list in that folder's `CMakeLists.txt`; page
  `user_guide/objectives_and_constraints.md`.
- Constraint: `sources/problem/constraints/volume_constraint.f90`;
  `constraint_factory.f90`; that folder's `CMakeLists.txt`; same page.
- Mapping: `sources/mapping_functions/linear_mapping.f90` (the simplest);
  `mapping_fctry.f90`; `sources/mapping_functions/CMakeLists.txt`; page
  `user_guide/mapping_cascade.md`.
- Design type: `sources/design/design_types/`;
  `sources/design/design_factory.f90`; `sources/design/CMakeLists.txt`; page
  `user_guide/design_types.md`.
- Optimiser: `sources/optimizer/`; `optimizer_factory.f90`;
  `sources/optimizer/CMakeLists.txt`; page `user_guide/configuration.md`.
- Simulation component: `sources/simulation_components/steady_simcomp.f90`;
  `neko_top_simcomps.f90`; that folder's `CMakeLists.txt`; page
  `user_guide/simulation_components.md`.
- Source term: `sources/source_terms/simple_brinkman_source_term.f90`;
  `neko_top_source_terms.f90`; that folder's `CMakeLists.txt`; page
  `dev_guide/simulation.md`.

Pages named `user_guide/...` or `dev_guide/...` are under
`documentation/pages/`. Bare file names are in the same folder as the
file you copy from.

## Registration

There are two mechanisms, and which one applies depends on the kind:

- Objectives, constraints, mappings, designs and optimisers are selected by
  a closed `select case` on the `type` string inside the factory file. Add
  the `use` of your module, a `case` that allocates your type, and the
  string to the `KNOWN_TYPES` array (and enlarge its length). A mapping can
  list a second spelling in the same `case`, as `heaviside_mapping` does.
- Simulation components and source terms are registered with Neko's own
  registries. Add an allocator to `register_simcomps` in
  `sources/simulation_components/neko_top_simcomps.f90` or to
  `register_source_terms` in `sources/source_terms/neko_top_source_terms.f90`
  (both are called by `neko_top_register_types()` in `sources/neko_top.f90`,
  which every driver calls at start-up). Do not call the registry from
  elsewhere.

Then add the new `.f90` file to the `target_sources(neko-top ...)` list of the
`CMakeLists.txt` in its folder, as a full `${CMAKE_CURRENT_SOURCE_DIR}/...`
path. Device-capable mappings also have `bcknd/` files per backend, listed
in `sources/mapping_functions/CMakeLists.txt`: mirror an existing one
(`RAMP_mapping`) rather than writing a CPU-only version.

## What a new objective or constraint must provide

Both extend `base_functional_t` (`sources/problem/base_functional.f90`), which
declares the deferred `free`, `update_value` and `update_sensitivity`.
The factory calls `object%init(json, design, simulation)`; copy how the
sibling provides it. An objective that depends on the flow also needs an adjoint
forcing: the existing objectives build one of the source terms in
`sources/source_terms/adjoint_*_source_term.f90` while initialising, see
`viscous_dissipation_init_attributes`. The
adjoint-derived `d/dchi` is computed once for all objectives together (see
`tests/unit/sensitivity/readme.md`, `fd_test_targets`), so a new objective's
own `update_sensitivity` may legitimately be empty, as for
`viscous_dissipation`.

Every procedure and type gets a Doxygen docstring; read the style gates in
`AGENTS.md` and `contributing.md`.

## The finite-difference test that must accompany it

A new sensitivity is not accepted on inspection: compare the adjoint
gradient with a finite difference of the functional.

1. Copy the nearest case in `tests/unit/sensitivity/*.case` and change the
   `objectives` / `constraints` entry to yours. The generic driver
   `problem_tester.f90` needs no change.
2. Register the file name in the `test_list` of
   `tests/unit/sensitivity/CMakeLists.txt`. That creates the CTest
   `<case>_sensitivity` with labels `sensitivity;unit` (and 300 s timeout).
3. Set `optimization.fd_test_tolerance` for the case. Derive it from a
   measured run with the procedure in the readme (it describes the error
   column of `FD_check_<case>.csv`); do not guess it. The optional keys
   `fd_test_strict`, `fd_test_targets`, `fd_test_perturbations`,
   `fd_test_central_difference` and `fd_test_mode` are documented there.
4. The check fails, rather than passes, when the sensitivity is identically
   zero or the functional does not respond to the perturbation. A green run
   therefore does test something; confirm this once by running the case
   with a deliberately wrong sensitivity and seeing it fail.
5. For a steady or long case, the regression tier
   (`tests/regression/sensitivity/`) compares the sweep with a recorded
   reference in `reference_data/ref_FD_check_<case>.csv`; a new case without
   a reference fails. Add the case to the fast or slow list in that
   directory's `CMakeLists.txt` only when the unit tier is not enough.
6. A mapping additionally needs a unit test of its forward and backward
   (chain-rule) routines, as `tests/unit/mapping/mapping_finite_difference.pf`
   does with closed-form derivatives. How to register a `.pf` is in
   `neko-top-build-test`.

A failing check points at the sensitivity or at the case parameters; do not
raise a tolerance to make it pass without re-deriving it as in the readme.

## Documentation and completion

- Update the user-guide page in the table, and the case-file option tables
  in `configuration.md` if you added a key. Headings in the pages carry
  `{#anchor}` ids so that they can be linked; do the same.
- Checklist: factory entry, `KNOWN_TYPES`, `CMakeLists.txt`, docstrings,
  doc page, FD case registered with a derived tolerance, the full
  `ctest --test-dir build -LE sensitivity_slow` green.
- If a device backend file was touched, say whether a GPU build was run.
