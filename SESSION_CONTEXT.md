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

## Next task

**Open direction** — remaining phase-2 gaps, pick one:

1. **Furniture inside rooms** (§2 of the spec, §4.3 trait slots). Functions → chairs/desks/bookshelves, styled via `canonical` hash → trait slots. Will also populate `used_exports` / `total_exports` which unlocks partially-unpacked boxes as a visible Marie Kondo flag.
2. **Paintings on walls.** Non-code files (icons, configs, docs) rendered on the walls, categorized per §5.4.
3. **Nested hallway visualisation.** Sub-hallways currently flatten into the root hallway. Making them visible requires layout changes.
4. **Shipped-view frontend** (phase 2.6). Deferred by spec; a later phase.
5. **Additional language frontends** (Rust, Python, Go) — after TS is validated end-to-end.

Probably furniture next — it exercises the §4.3 identity-hash system for functions (same machinery as boxes), and landing `used_exports` retroactively upgrades the box visuals to partially-unpacked.

## Key files

- `CLAUDE.md` — vision document.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — phase 2 design (scene v1).
- `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md` — box rendering design + DbC contracts.
- `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` — phase 2.3 plan (executed).
- `docs/superpowers/plans/2026-04-18-codepalace-boxes.md` — phase 2.4 plan (executed).
- `analyzers/ts/` — TS analyzer (complete; 43 tests).
- `phase2/scripts/PalaceRenderer.gd` — scene-driven renderer.
- `phase2/scripts/BoxTraits.gd`, `BoxLayout.gd`, `BoxMesh.gd` — box rendering units.
- `phase2/scripts/CameraController.gd` — orbit camera with WASD pan.
- `phase2/data/cardano-scene.json` — committed demo scene from blockhost-engine-cardano.
- `phase1/scripts/HallwayVariants.gd` — hand-authored reference (frozen).
- `HANDOFF.md` — parked "fill the rooms" phase-1 task prompt.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
