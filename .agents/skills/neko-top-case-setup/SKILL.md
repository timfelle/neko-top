---
name: neko-top-case-setup
description: Help set up, explain, or modify Neko-TOP topology-optimisation cases, including the optimization object (design, mapping cascade, objectives, constraints, solver) layered on a Neko case file, and run them with run.sh.
---

# Neko-TOP Case Setup

Use this skill when helping with a concrete topology-optimisation case:
writing or changing a case file, explaining an existing one, or running an
example. Building the code is covered by `neko-top-build-test`; adding a new
objective, mapping or constraint type is covered by `neko-top-extend`.

## Ground truth

Read these before advising. If this skill and the files disagree, the files
win and this skill should be updated.

- `documentation/pages/user_guide/configuration.md`: the overall case-file
  structure and the `optimization.solver` options (`mma`,
  `steepest_descent`, checkpointing and restart).
- `documentation/pages/user_guide/design_types.md`: the `design` object
  (`brinkman`, `simple`), `initial_distribution` and domain options.
- `documentation/pages/user_guide/mapping_cascade.md`: the `mapping` list of
  a design. The order in the file is the order of execution.
- `documentation/pages/user_guide/objectives_and_constraints.md`: every
  objective and constraint, their keys and time windows.
- `documentation/pages/user_guide/simulation_components.md`: the `steady`
  simulation component used by steady problems.
- `documentation/pages/user_guide/examples.md`: how `run.sh` and the
  `examples/` folder work.
- The factory files list the accepted `type` strings (the `KNOWN_TYPES`
  array in each): `sources/design/design_factory.f90`,
  `sources/mapping_functions/mapping_fctry.f90`,
  `sources/problem/objectives/objective_factory.f90`,
  `sources/problem/constraints/constraint_factory.f90`,
  `sources/optimizer/optimizer_factory.f90`.

## Structure of a case file

A case file is one JSON file with two top-level blocks next to `version`:

- `case`: an ordinary Neko case (mesh, fluid, scalar, time, numerics,
  boundary conditions, simulation components, point zones). Neko-TOP also
  reads an `adjoint_fluid` block here (see `examples/rugby_ball/`).
  For this part defer to Neko: read `$NEKO_DIR/AGENTS.md` and use its
  `neko-simulation-setup` skill if it exists. Do not restate Neko's options.
- `optimization`: read only by Neko-TOP.
  - `design`: `type`, optional `mapping` list, `initial_distribution`,
    `domain`. Point zones named here are defined in `case.point_zones`.
  - `solver`: `type` (`mma` or `steepest_descent`), `max_iterations`, and the
    optimiser's own object (for example `solver.mma`). `steepest_descent`
    handles unconstrained problems only.
  - `objectives`: a list; several are combined as a weighted sum
    (`weight`).
  - `constraints`: a list, handled by MMA.

## Workflow

1. Start from an existing example rather than from scratch. Read
   `examples/examples.md`, then the example's `readme.md`.
   `examples/rugby_ball/rugby_ball.case` is a compact steady Brinkman case
   with a PDE filter and RAMP mapping; `examples/unsteady_mixer/` has
   unsteady cases. Ask the user which is closest when unclear.
2. Ask for missing physics (Reynolds number, boundary zones, volume limit,
   mesh) instead of guessing, and state every assumption made.
3. Change only what the user asked for. Keep `type` strings exactly as
   listed in the factory files; an unknown type stops the run with an
   error naming the known ones.
4. Steady versus unsteady: a `steady` simulation component belongs to
   steady problems only; an unsteady problem that declares it stops at setup
   (`simulation_components.md`). Objective time windows
   (`start_time`, `end_time`) only apply to unsteady problems.
5. Over-integration: `dealias_forcing` and `dealias_sensitivity` of an
   objective must be equal, and default to `case.numerics.dealias`
   (`objectives_and_constraints.md`).
6. Meshes: examples with a `prepare.sh` generate their own mesh with it
   (Neko's `genmeshbox`); `run.sh` also links the `data/` and `data_local/`
   folders. `.nmsh` meshes are linked, not copied.
7. Pretty-format the JSON and name the case after its folder.

## Validation

The repository ships no JSON schema for the `optimization` block. Check a
case by reading the factory files and the user-guide pages above. Neko's
schemas, if its checkout has them (`$NEKO_DIR/doc/schemas/`), cover only the
`case` block. The real validation is a short run (next section).

## Running

- Build first (`neko-top-build-test`). `./run.sh <name>` matches a folder or
  case-file name under `examples/`, builds the `Examples` target from
  `build/`, stages the example in `logs/<name>/`, runs it, and moves the
  output to `results/<name>/`. `./run.sh -h` lists the `.case` files it finds.
- `-p N` sets the number of MPI ranks (or `NPROCS=N`), `-r` reruns an
  example that already has results, `--dry-run` prepares without running.
- The `topopt` driver (`sources/drivers/topopt.f90`) takes the case file as
  its first argument and stops with `Missing parameter file` without one.
  Examples select it with `DRIVER_TYPE "topopt"` in their `CMakeLists.txt`.
- For a quick check, shorten the case (`case.time.end_time`,
  `optimization.solver.max_iterations`) before running the full one.

## Completion checks

- The case file is valid JSON and every `type` is in a `KNOWN_TYPES` list.
- A shortened run started and the log shows the optimiser iterating.
- Say clearly which of these were not run and why.
