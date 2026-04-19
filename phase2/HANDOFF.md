# Phase 2.5.1 handoff — execute composite-unit refactor plan

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded), and `phase2/HANDOFF.md` (this file).

## Where things stand

Phase 2.5.1 composite-unit refactor is **spec + plan complete, ready to execute.**

- **Spec:** `docs/superpowers/specs/2026-04-19-codepalace-composite-unit-refactor-design.md` (550 lines, 11 sections).
- **Plan:** `docs/superpowers/plans/2026-04-19-codepalace-composite-unit-refactor.md` (24 tasks across 7 phases, 3220 lines).

Brainstorming + design are done. User chose inline execution via the `superpowers:executing-plans` skill.

## What the refactor does

Replaces the composite-satellite yaw-correction chain and the plant-attract post-pass with a unified `FurnitureUnit` pipeline: compose composites as rigid units in a composite-local frame, place them with a single world transform, render them as one Node3D subtree per unit.

Four modules with explicit DbC contracts:
- `FurnitureGrouping.gd` (existing, extended) — kin + generalised cross-kin redistribution.
- `FurnitureComposite.gd` (new) — bakes composite-local manifests.
- `FurniturePlacer.gd` (new) — wall-hugger / centre-spiral / scatter / cluster placement.
- `FurnitureLayout.gd` — thin orchestrator.

Plus renderer rewrite (`PalaceRenderer._populate_room_furniture` iterates units, mirror applied once per unit root).

New features:
- Couch U-set composite: couch + 2 armchairs (front_u) + optional coffee-table (center_u).
- Nested tabletop filling: a plant can sit on a coffee-table that's a satellite of a couch.
- CentreSpiral placement (golden-angle distribution for centre-seekers).
- WallHugger placement (outer wall first, short walls fallback).

## Execute the plan

1. Use the `superpowers:executing-plans` skill.
2. Plan: `docs/superpowers/plans/2026-04-19-codepalace-composite-unit-refactor.md`.
3. 24 tasks, phase-grouped. Each task is test-first TDD with explicit file paths, complete code, exact commands.

## Working conventions (unchanged)

- User runs Godot with hot-reload (`-e` then F5); don't ask to restart.
- HUD dials > commit-and-observe for visual iteration.
- Commits follow `phase2.5.1: <topic>` with `Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>` trailer.
- Decoration must encode a real function (`feedback_data_driven_placement.md`).
- GDScript type inference: `var x := min(a, b)` fails — use `var x: float = min(a, b)`.
- Test runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Smoke runner: `~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3`

## What to keep in mind during execution

- **Phase A (tasks 1-4)** is config-only and reversible; low risk. If visuals regress before Phase B completes, revert to the commit before Task 1.
- **Phase B (tasks 5-14)** builds `FurnitureComposite.gd` incrementally. Each slot type (long_a, short_1, front_u, center_u, tabletop, nested) is its own task with its own test. The module stays dormant until Phase E wires it in.
- **Phase C (tasks 15-17)** extends `FurnitureGrouping.gd`. Existing grouping tests may need small updates if a scene that previously produced scatter now produces composite after cross-kin redistribution lands.
- **Phase D (tasks 18-21)** builds `FurniturePlacer.gd`. `_mirror_yaw` correctness is the spec's key promise — Task 18 tests it in isolation; re-verify with the integration in Phase F.
- **Phase E (task 22)** is the moment old code gets deleted. Tests should still pass (they've been migrated piece-by-piece).
- **Phase F (task 23)** rewrites the renderer. After this, the full scene renders via the new pipeline. The yaw-correction chain is gone.
- **Phase G (task 24)** is visual smoke + HUD calibration. Regenerate scenes, walk through both corpora, adjust defaults if needed.

## Success criteria

- All 209 existing GUT tests still pass, plus ~30-40 new cases.
- Both `cardano-scene.json` and `opnet-scene.json` render clean (no script errors, no dropped-unit warnings beyond what's expected for oversized composites).
- Composite rooms on both east and west sides of the hallway display chairs facing their anchor correctly. No yaw inversions.
- Couch rooms with armchair + coffee-table kin show a full U-set with optional plant on the coffee-table.
- Wardrobes / desks / beds are flush to walls with back to wall.
- Dinner-tables / palace-long-tables sit in the room centre, distributed via golden-angle spiral when there are multiple.
