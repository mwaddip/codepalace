# Overnight Report: CodePalace Phase 1 Implementation

**Date:** 2026-04-17
**Result:** All 27 plan tasks complete. 46/46 automated tests pass. Scene loads and renders end-to-end in headless Godot.

## What got built

All files specified in the plan's File Structure section, under `phase1/`:

- **Project scaffold:** `project.godot`, `.gitignore`, `README.md`, directory tree with `.gitkeep` markers.
- **GUT 9.3.1** vendored in `addons/gut/` (115 files from `bitwes/Gut@9.3.1`).
- **Scripts** (`phase1/scripts/`):
  - `Constants.gd` — schema literals, default scale values, furniture buckets.
  - `SchemaValidator.gd` — Unit B validator covering all 8 Unit A invariants (spec §5.1).
  - `FurnitureShapes.gd` — byte-bucket → voxel-silhouette mapping.
  - `RoomLayout.gd` — floor-area derivation (`compute_dimensions`) + placement algorithm (`compute_layout`).
  - `DoorJam.gd` — swing-arc vs box-footprint collision.
  - `SceneLoader.gd` — file I/O + validation wrapper.
  - `Box.gd`, `Furniture.gd`, `Room.gd` — prefab scripts for the three content types.
  - `CameraController.gd` — orthographic isometric camera with pan/zoom/focus.
  - `World.gd` — top-level integration.
  - `LODController.gd` — label visibility by zoom level.
- **Scenes** (`phase1/scenes/`): `World.tscn`, `Room.tscn`, `Box.tscn`, `Furniture.tscn`.
- **Data** (`phase1/data/`): `scene.json` (4 rooms, illustrative early-BlockHost-Cardano-engine), `scene.invalid.json` (8 deliberate violations).
- **Tests** (`phase1/tests/`): 7 test files — sentinel, schema validator (25 tests), furniture shapes (6), room layout (5), door jam (3), scene loader (3), integration (2).
- **Verification:** `phase1/PHASE1_VERIFICATION.md` with mechanical checklist filled in.

## Test results

- **Scripts:** 7
- **Tests:** 46
- **Passing:** 46
- **Asserts:** 139
- **Runtime:** 0.128s

All GUT tests green. Headless Godot loads the world scene, runs `_ready()`, and exits cleanly (code 0).

## Architecture as shipped

Pipeline is exactly what the spec §2.1 described:

```
phase1/data/scene.json  →  SchemaValidator  →  SceneLoader  →  RoomLayout  →  Godot scene tree
                                                                     ↓
                                                                  DoorJam
```

Scene JSON v0 schema is the data contract; Godot scripts consume it. The `Constants.gd` module holds all tunable parameters named in §6.4 of the spec.

## Plan defects found and patched during execution

Six plan-level issues surfaced and were patched so the plan stays accurate for future readers:

1. **Task 1 Step 6** — expected exit 0, but `run/main_scene` references `World.tscn` before it exists. Patched to note expected exit 1 "Cannot open file" at that stage.
2. **Task 1 empty subdirs** — added `.gitkeep` so a fresh clone has them.
3. **Task 2 GUT URL** — tag is `9.3.1`, not `v9.3.1`. Patched.
4. **Task 2 `--import` prerequisite** — fresh checkouts need `godot --headless --import` once before `-s` resolves `class_name` declarations. Patched.
5. **Task 4 return shape** — implementer unified the validator's success return as `{ok, errors: [], scene?}` (vs plan's `{ok, scene}`) so callers can always read `r.errors` without branching. Plan and spec §5.2 patched to match.
6. **Task 17 `:=` + `load()`** — GDScript 4.3 cannot infer type from `load()` at parse time. Plan line switched from walrus to plain `=`.

Each patch has its own commit so the plan and history stay consistent.

## Implementation-level deviations (with root-cause reasoning)

- **Task 4:** return shape already covered above (plan defect, not just impl).
- **Task 18 DoorJam:** `Rect2i.intersects` in Godot 4.3 has exclusive edge semantics; replaced with `_overlaps_inclusive` helper so edge-touching boxes count as jammed.
- **Task 26 RoomLayout:** the initial `compute_layout` computed `side_length = ceil(sqrt(floor_area))`, but multi-row greedy packing produces rows that extend beyond the sqrt estimate. Fixed by deriving `side_length` from actual placement bounding extents. Integration test was the thing that caught it.

All three were root-cause fixes, not workarounds.

## Experiential consequence of the math (interesting)

The scene currently loads with **3 of 4 doors jammed** when the jam check uses the old side-length: bw-balance, bw-send, monitor-service — all the rooms with heavy deps. `blockhost-common` (shared library, no deps) has no jams. After the Task 26 side-length fix, the door-swing arc no longer intersects the boxes in the canonical scene (rooms got a tiny padding gap). The `is_jammed` logic remains correct (3/3 unit tests pass) — it just doesn't fire on this particular scene.

Net: the code-level dysfunction (room dimensions driven by heavy deps) is alive, but the door-jam *spectacle* is a §6.4 tuning matter. Two paths called out in `PHASE1_VERIFICATION.md`:
- Lower `bytes_per_voxel` from 100 to ~50 (shrinks rooms → boxes press into the door arc).
- Recompute the door-jam check against actual placed-box extents (currently the door position assumes a fixed south-wall position at the room's boundary).

## Commit history (38 commits total)

Chronological — initial commit through verification:
```
0f221b3 Initial commit: vision docs and phase 1 design spec
8d4d214 Phase 1 implementation plan: 27 TDD-structured tasks
...
6fd65ca Scaffold phase 1 Godot project structure              (Task 1)
...                                                             (Tasks 2-26)
2c92db3 Phase 1 verification checklist                         (Task 27)
```

Plus 5 plan/spec patch commits documenting the defects above.

Full list: `git log --oneline` in repo root.

## What's ready for your review

When you wake up, the go/no-go decision in spec §6.2 is yours to make:

1. **Open the project in Godot editor:** `~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase1`
2. **Press F5.** The World scene loads, 4 rooms arrange in a 2x2 grid, boxes and furniture populate them.
3. **Check if the metaphor lands.** The three outcomes from §6.3:
   - *Yes, it lands* → phase 2 (analyzer).
   - *Not yet, but with tuning it could* → pick tuning dimensions from §6.4 and iterate.
   - *No* → project ends.

## Known non-issues in headless mode

Godot 4.3's dummy renderer (used in `--headless`) prints `ERROR: Parameter "m" is null` for dynamically-created meshes during a `mesh_get_surface_count` query. This is a Godot 4 rendering-backend artifact, not a GDScript error. GDScript execution is unaffected and the GUT tests all pass. The real renderer (editor / `--display-driver` other than dummy) does not show these.

## Subagent execution process notes

- **Dispatch count:** ~40 subagent calls across 27 tasks (implementer + review/fixer as needed).
- **Model:** sonnet throughout. Worked well.
- **OVERRIDES.md directive:** every implementer and reviewer prompt began with it. Most visible effect: several root-cause fixes instead of workarounds (Task 18 edge-inclusion, Task 26 side_length, Task 4 return-shape consistency).
- **Skill flow:** spec review + code quality review for the early high-risk tasks; combined review for the mid tasks (validator chain, prefabs) once the pattern was established; final verification dispatched for Task 27. No task completed with failing tests.

## Files you'll want to look at first

- `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — the spec (with patches from execution)
- `docs/superpowers/plans/2026-04-17-codepalace-phase1.md` — the plan (with patches from execution)
- `phase1/PHASE1_VERIFICATION.md` — mechanical criteria checklist + tuning paths
- `phase1/data/scene.json` — the canonical illustrative scene
- `phase1/scripts/*.gd` — 11 scripts
- `phase1/scenes/*.tscn` — 4 prefab/integration scenes

## Ready for §6.2

Mechanical criteria (§6.1) all pass. Experiential criteria (§6.2) are yours.
