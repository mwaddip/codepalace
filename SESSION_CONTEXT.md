# Session Context (as of 2026-04-19 — silhouettes + polish; composite yaw refactor pending)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built a hand-authored metaphor-test renderer. Phase 2 is the language-agnostic scene.json → walkable palace pipeline, now populated with real per-item silhouettes (phase 2.5.1).

## Phase 2 state

### Phase 2.3 — TypeScript source-view analyzer (SHIPPED)

Lives in `analyzers/ts/`. 64 node:test cases green. Emits v1 `scene.json` from any TS codebase.

**2026-04-19 change:** every export is now marked `called = true`. Old heuristic (called iff internally imported or in package.json entry) falsely tagged a library's public API as abandoned, since the analyzer can't see external consumers. The user runs dead-code analysis separately; CodePalace shouldn't guess. Scenes regenerated.

### Phase 2.2 — rooms-only renderer (SHIPPED)

`phase2/scripts/PalaceRenderer.gd`. Godot 4.3. Loads `cardano-scene.json` or `opnet-scene.json` (toggle `SCENE_JSON_PATH`), flattens the tree onto a corridor, emits rooms with floor labels.

### Phase 2.4 — boxes (SHIPPED 2026-04-18)

Open cartons + sealed WASM crates + partial-unpacked lifted items. Locked: `_fill_factor=0.35`, `box_gap=2.0`.

### Phase 2.5 — furniture layout + grouping (SHIPPED 2026-04-18)

`FurnitureLayout` + `FurnitureGrouping`. Yaw-aware footprints, per-box obstacles, doorway clearance, plant-attract-to-tables, dispatcher sub-hallway rooms populated.

### Phase 2.5+ — natural pairs (SHIPPED 2026-04-18)

`FurnitureGrouping.gd` emits composite / cluster / scatter tiers. File-kin > dir-kin. Composites fuse anchor + satellite with a shared `composite_id`.

### Phase 2.6 — furniture identity redesign (SHIPPED 2026-04-18)

`FurnitureFrequency` splits by byte percentile: big tier = showpieces, small tier = scenery via 13-bucket population funnel. 26 items total.

### Phase 2.6.1 — cross-kin chair redistribution (SHIPPED 2026-04-19)

Chairs without chair-host anchors get re-fed to anchors in priority order (palace > dinner > regular > desk). Members carry `kin_key` for future highlight logic.

### Phase 2.5.1 — furniture silhouettes (SHIPPED 2026-04-19)

`FurnitureMesh.gd` dispatches to 26 per-item `_build_<item>` silhouette builders. Style B (2-7 primitives, honest). Primary + accent color split. `BoxMesh` + `CylinderMesh` + `SphereMesh` only.

### Phase 2.5.1 polish pass (SHIPPED 2026-04-19)

After silhouettes landed the user walked through cardano + opnet and flagged issues. Fixes that landed:

- **ASPECTS rebased to real metres** (doorway = 2.40 m = `DOOR_H = 6.4` → 1 scene unit ≈ 0.375 m). Chair 1.00 m tall, dining-table 0.75 m, palace-long-table 0.85 m, wardrobe 2.00 m, bookshelf 1.90 m, etc. Chair seat now sits below table top with real legroom.
- **Label quad removed** (`alpha_cut = ALPHA_CUT_DISCARD`), text stays.
- **Dust + cobweb overlays dropped** — most opnet/cardano functions were `called=false`, so every item had a translucent dust quad. Desaturation alone now carries the abandoned signal.
- **Short_2 / long_b slot positions fixed.** Used to centre on the composite bbox edge instead of the anchor edge; now consistent with short_1 / long_a.
- **Non-chair satellites sit flush** against the anchor (outward half-footprint offset). Chairs still straddle the anchor edge (their back under the table is intended).
- **Nightstand height aligns to bed mattress top.** When a nightstand is a satellite of a bed, its dims.y is rescaled so `0.98 × nightstand.y = 0.8 × bed.y`. Applies in both composite and cluster fallback.
- **Desk height matches regular-table.** Desk aspect z raised 0.70 → 0.84 so normalised product equals regular-table's; same `norm_y` ⇒ same `dims.y` at equal volume.
- **Chair-under-table height rescale.** When dining-chair is a satellite of desk/regular-table/dinner-table/palace-long-table, chair dims rescale uniformly to `dims.y = 1.33 × anchor.dims.y`. Chair seat (0.53×) always lands below anchor top (0.92×).
- **Anchor / satellite entries** tagged with `composite_role` so the renderer can distinguish them.

### Phase 2.5.1 yaw rabbit hole — SPEC + PLAN READY

Six attempts at per-entry yaw correction confirmed the bug is architectural, not formulaic. Brainstorming + design completed 2026-04-19.

- **Spec:** `docs/superpowers/specs/2026-04-19-codepalace-composite-unit-refactor-design.md` (550 lines).
- **Plan:** `docs/superpowers/plans/2026-04-19-codepalace-composite-unit-refactor.md` (24 tasks, 7 phases).

Refactor splits `FurnitureLayout` into four modules (`FurnitureGrouping` extended, new `FurnitureComposite` + `FurniturePlacer`, thin orchestrator layout). `PalaceRenderer` rewritten to iterate units with one world transform per unit root. New features: couch U-set (armchairs + optional coffee-table, optional plant on coffee-table via nested tabletop filling), CentreSpiral placement (golden-angle), WallHugger placement (outer wall preferred). Lamp satellites deleted (lamps now floor-standalone). Attract post-pass deleted (replaced by generalised cross-kin redistribution in grouping).

**Next session executes the plan inline via `superpowers:executing-plans`.**

**Locked defaults (unchanged except where noted above):**
- `_fill_factor` (boxes) = **0.35**
- `furniture_fill_factor` = **0.11**
- `door clear` = **2.0**
- `perspective` FOV = **50**
- `large threshold` = **90**, `small-tier size var` = **0**
- `LOG_SIDE_K` = `LOG_SIDE_P` = **1.45**, `bytes_per_voxel` = **10**, `box_gap` = **2.0**

**Scene counts (post-regeneration):**
- cardano: 29 rooms / 243 functions, all called=true.
- opnet: 35 rooms / 560 functions, all called=true.

**Tests:** 64 analyzer + 209 GUT (701 asserts). Green.

## Phase 1 state (frozen)

46/46 GUT tests green. `phase1/scenes/HallwayVariants.tscn`.

## Run commands

```bash
# Renderer (editor + F5 hot-reload)
~/.local/bin/godot -e --path /home/mwaddip/projects/codepalace/phase2

# Headless smoke
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3

# Regenerate a scene
cd analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > ../../phase2/data/cardano-scene.json

# Phase 2 tests
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit

# Analyzer tests
cd analyzers/ts && npm test
```

## Next task

**Execute the composite-unit refactor plan inline.** Plan: `docs/superpowers/plans/2026-04-19-codepalace-composite-unit-refactor.md`. 24 tasks, 7 phases. Use `superpowers:executing-plans`. Start with Task 1 (add `_WALL_AFFINITY` dict).

Longer-term threads still open (unchanged by refactor):
1. **Coffee-table stacking tightening.** `max_count = 3` on 1.4m tabletop stacks items visually.
2. **Wall-hugging.** Storage + beds prefer wall-adjacent placement.
3. **Corner preference.** Sculptures / mannequins / suits-of-armor bias toward corners.
4. **Silhouette polish / Style C.**
5. **Per-wear-type visuals.** 15 dead `PALETTE_WEAR` slots.
6. **Subtype variation.** `subtype_index` unused visually.
7. **Orientation logic for non-composite items.** (Couch back to wall etc.)
8. **Density feedback.** Visualise drops.
9. **Reorderable priority list HUD.**
10. **Windows, paintings, nested hallways, cross-room doors, shipped-view frontend, more language frontends.**

## Key files

- `CLAUDE.md` — vision.
- `docs/superpowers/specs/2026-04-19-codepalace-silhouettes-design.md` — silhouette design.
- `docs/superpowers/plans/2026-04-19-codepalace-silhouettes.md` — executed 31-task plan.
- `analyzers/ts/` — TS analyzer (64 tests).
- `phase2/scripts/PalaceRenderer.gd` — renderer + HUD. Lines 855-920 hold the furniture placement loop (where composite satellites currently get per-entry yaw correction).
- `phase2/scripts/FurnitureLayout.gd` — composite layout (`_place_composite` around line 640).
- `phase2/scripts/FurnitureGrouping.gd` — grouping + cross-kin pass.
- `phase2/scripts/FurnitureMesh.gd` — 26 silhouette builders + 3 primitive helpers.
- `phase2/scripts/FurnitureFrequency.gd` — per-scene big/small assignment.
- `phase2/data/{cardano,opnet}-scene.json` — committed demo scenes (regenerated with called=true for all exports).
- `phase2/HANDOFF.md` — next-session resume prompt.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
