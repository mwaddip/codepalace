# Session Context (as of 2026-04-18)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files (icons, templates, configs, docs) → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built a hand-authored metaphor-test renderer (4 rooms on a hallway). Phase 2 is the real thing: a language-agnostic scene.json emitted by an analyzer, rendered as a walkable palace.

## Phase 2 state — analyzer + rooms + boxes shipped

### Phase 2.3 — TypeScript source-view analyzer (SHIPPED)

Lives in `analyzers/ts/`. 43 tests green. Emits valid v1 `scene.json` from any TS codebase.

- Plan: `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` (executed)
- Spec: `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`
- Corpus: `BLOCKHOST_CARDANO_PATH` (default `/home/mwaddip/projects/blockhost/blockhost-engine-cardano`)
- Deps filtered per-room via `externalSpecifierToPackageName` + `sharedDeps`.
- `scene.ts::collectNodes` recurses subdirectories and flattens into the root hallway.

Known gaps still deferred: cross-room doors, per-symbol byte measurement, `used_exports` / `total_exports`, function-level shared-utility duplication.

### Phase 2.2 — rooms-only renderer (SHIPPED)

Lives in `phase2/`. Godot 4.3 project (phase 1 stays frozen as the reference). `phase2/scripts/PalaceRenderer.gd`:

- Loads `phase2/data/cardano-scene.json` at runtime
- Walks the tree, flattens leaf rooms onto one corridor
- Room sizing: `side = LOG_SIDE_K * ln(total_bytes / bytes_per_voxel) ^ LOG_SIDE_P`, HUD-tunable
- East/west assignment via walk-order greedy-least-sum
- Labels flat on floor along iso-diagonal
- Calibrated: `K=1.45`, `P=1.45`, `bytes_per_voxel=10` (see `project_sizing_sweet_spot.md`)
- **Doors bumped (2026-04-18):** `DOOR_H=6.4` (80% of `ROOM_H`), `DOOR_W=3.84` (0.6 aspect)

### Phase 2.4 — boxes (SHIPPED 2026-04-18)

Deps inside each room render as physical boxes against the outer (back) wall.

- Spec: `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md`
- Plan: `docs/superpowers/plans/2026-04-18-codepalace-boxes.md`
- Memory: `project_box_rendering.md`

**Files:**
- `phase2/scripts/BoxTraits.gd` — SHA-256 of `dep.id` → 8 trait slots (TS-parity tested). 7 palette tables of 16 entries each. Open boxes constrained to cardboard grain (slots 0-3); sealed crates use full palette.
- `phase2/scripts/BoxLayout.gd` — `compute_calibration` (densest-dep room → derived `box_bytes_per_voxel`), `compute_box_dims` (cube-preferred + ceiling flatten), `layout_room` (bytes-desc wall packing, uniform gap).
- `phase2/scripts/BoxMesh.gd` — open cartons (cardboard body + tape cross wrapping all four sides + top Label3D) vs sealed WASM crates (wooden body + plank ridges + iron straps + hazard label).
- `phase2/scripts/PalaceRenderer.gd::_populate_room_boxes` — wires it all together; wraps each box in a centered pivot Node3D for hash-driven Y rotation (±3° from slot 5).

**HUD knobs (in order):** `LOG_SIDE_K`, `LOG_SIDE_P`, `bytes/voxel`, `fill_factor` (default 0.45), `box gap` (default 2.0).

**No-overflow guarantee:** `box_bytes_per_voxel = max_dep_density / fill_factor` where density is `Σ dep.bytes / room_volume`. Densest room fills to `fill_factor × room_volume`; every other room fits with margin by construction. Auto-adapts to new corpora.

**Camera (CameraController.gd):** orbit orthographic + WASD ground-plane pan (added 2026-04-18) + Q/E yaw + left-drag pan + wheel zoom.

**Tests:** 50/50 GUT green. Pinned TS hash-parity fixtures, calibration invariants, box layout no-overlap.

## Phase 1 state (unchanged, frozen)

46/46 GUT tests green. `phase1/scenes/HallwayVariants.tscn` is the polished 4-room demo. Room interiors are empty; `HANDOFF.md` describes the parked "fill the rooms" task if you want to revisit, but it's not the priority.

### Run / test phase 1

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase1
cd phase1 && godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

### Run phase 2

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase2
```

Regenerate the corpus scene.json:

```bash
cd analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > ../../phase2/data/cardano-scene.json
```

### Run phase 2 tests

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

### Run analyzer tests

```bash
cd analyzers/ts && npm test
```

### Phase 2.5 — furniture design + plan (SHIPPED 2026-04-18, implementation pending)

Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md` (commits `9dcf18d` + `7502565`). 636 lines. 4 families × 6 size bins = 24-item palette (Seating / Surface / Storage / Accent). Adaptive α-curve size bins + derived `furniture_bytes_per_voxel` calibration + scattered placement. `called: false` override → dust + cobwebs. Analyzer extension: one-pass symbol-consumer index unlocks shared-utility duplication (§3.4/§5.6), correct `called`, and `used_exports` / `total_exports`. Box partial-unpacked visual upgrade reuses slot 7's reserved `partially-open`. **v1 ships placeholder meshes** (family-colored labeled prisms); 24 per-item silhouette builders are phase 2.5.1 (separate downstream session). DbC contracts for 7 units (A–G).

Plan: `docs/superpowers/plans/2026-04-18-codepalace-furniture.md` (commit `1bed8c4`). 2779 lines, 15 TDD tasks: analyzer (resolve.ts → package-exports.ts → imports.ts names → symbol-index.ts → scene.ts + deps.ts wiring → regenerate scenes), renderer (FurnitureTraits → FurnitureLayout × 3 functions → FurnitureMesh placeholder → PalaceRenderer integration → HUD sliders), BoxMesh partial-unpacked upgrade, end-to-end validation + defaults tuning + memory update.

## Next task

**Execute the phase 2.5 furniture plan inline**, fresh session. See `phase2/HANDOFF.md` for the resume prompt. Use `superpowers:executing-plans`. Expected HUD defaults after tuning: `furniture_fill_factor = 0.25`, `size_alpha = 1.0` — verify against cardano + opnet.

Follow-up phases (order):

1. **Phase 2.5.1 — silhouette design.** 24 per-item primitive compositions for `FurnitureMesh.build`. Interface is stable; pure mesh craft.
2. **Paintings.** Non-code files on walls (small) / as display furniture (large, reserved display/showcase vocabulary).
3. **Nested hallway visualisation.** Sub-hallways visible as nested corridors rather than flattened.
4. **Shipped-view frontend** (phase 2.6).
5. **Additional language frontends** (Rust, Python, Go).

## Key files

- `CLAUDE.md` — vision document.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — phase 2 design (scene v1).
- `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md` — box rendering design + DbC contracts.
- `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md` — phase 2.5 furniture design + DbC contracts.
- `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` — phase 2.3 plan (executed).
- `docs/superpowers/plans/2026-04-18-codepalace-boxes.md` — phase 2.4 plan (executed).
- `docs/superpowers/plans/2026-04-18-codepalace-furniture.md` — phase 2.5 plan (pending execution).
- `analyzers/ts/` — TS analyzer (complete; 43 tests; phase 2.5 adds resolve.ts / package-exports.ts / symbol-index.ts).
- `phase2/scripts/PalaceRenderer.gd` — scene-driven renderer.
- `phase2/scripts/BoxTraits.gd`, `BoxLayout.gd`, `BoxMesh.gd` — box rendering units.
- `phase2/scripts/CameraController.gd` — orbit camera with WASD pan.
- `phase2/data/cardano-scene.json`, `phase2/data/opnet-scene.json` — committed demo scenes.
- `phase1/scripts/HallwayVariants.gd` — hand-authored reference (frozen).
- `phase2/HANDOFF.md` — phase 2.5 execution resume prompt.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
