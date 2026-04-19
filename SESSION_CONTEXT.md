# Session Context (as of 2026-04-19 — silhouette meshes shipped)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files (icons, templates, configs, docs) → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built a hand-authored metaphor-test renderer (4 rooms on a hallway, frozen). Phase 2 is the language-agnostic scene.json → walkable palace pipeline, now substantially populated with real per-item silhouettes.

## Phase 2 state — rooms + boxes + furniture silhouettes + natural pairs shipped

### Phase 2.3 — TypeScript source-view analyzer (SHIPPED)

Lives in `analyzers/ts/`. 64 node:test cases green. Emits v1 `scene.json` from any TS codebase.

### Phase 2.2 — rooms-only renderer (SHIPPED)

Lives in `phase2/`. Godot 4.3. `phase2/scripts/PalaceRenderer.gd` loads `cardano-scene.json` or `opnet-scene.json` (toggle `SCENE_JSON_PATH`), flattens the tree onto a single corridor, emits rooms with floor labels.

### Phase 2.4 — boxes (SHIPPED 2026-04-18)

Open cartons + sealed WASM crates + partial-unpacked lifted items. Locked calibration: `_fill_factor=0.35`, `box_gap=2.0`.

### Phase 2.5 — furniture layout + grouping (SHIPPED 2026-04-18)

Placeholder meshes. Yaw-aware footprint. Per-box obstacle rects. Doorway clearance. Plant-attract-to-tables. Dispatcher sub-hallway rooms populated. Perspective camera default FOV 50.

### Phase 2.5+ — natural pairs (SHIPPED 2026-04-18)

`FurnitureGrouping.gd` emits composite / cluster / scatter tiers. File-kin beats dir-kin. Composites fuse anchor + satellite into rigid units with shared `composite_id`.

### Phase 2.6 — furniture identity redesign (SHIPPED 2026-04-18)

`FurnitureFrequency.gd` splits by byte percentile: above threshold → big-tier showpieces (hash from 13 items), below → small-tier scenery via 13-bucket population funnel to `SMALL_TIER_PRIORITY` list. Bins removed. 26 items across both tiers.

### Phase 2.6.1 — cross-kin chair redistribution (SHIPPED 2026-04-19)

Chairs in groups without chair-host anchors get extracted and re-fed to anchors in priority order (palace > dinner > regular > desk), upgrading scatter/cluster to composite. Members carry `kin_key` for future highlight logic.

### Phase 2.5.1 — furniture silhouettes (SHIPPED 2026-04-19)

`FurnitureMesh.gd` rewritten with dispatcher + 26 per-item `_build_<item>` silhouette builders replacing the single placeholder prism. Style B ("honest"): 2-7 primitives per item using `BoxMesh` + `CylinderMesh` + `SphereMesh`. Primary + accent color split across body vs structural primitives.

Delegation pattern for visual variants: twin-bed wraps single-bed; side-table/coffee-table/regular-table wrap dinner-table; chest-of-drawers wraps dresser; armoire wraps wardrobe.

**Public API unchanged.** `build(item_name, dims, traits, label_scale)` signature identical; `PalaceRenderer` untouched.

**Locked defaults (unchanged from 2.6):**
- `_fill_factor` (boxes) = **0.35**
- `furniture_fill_factor` = **0.11**
- `door clear` = **2.0**
- `perspective` FOV = **50**
- All label scales = **1.0**
- `LOG_SIDE_K` = `LOG_SIDE_P` = **1.45**, `bytes_per_voxel` = **10**, `box_gap` = **2.0**
- `large threshold` = **90**, `small-tier size var` = **0**

**Current scene counts:**
- cardano: 29 rooms / 243 functions / 48 shared-utility canonicals / 17 deps with total / 15 partial
- opnet: 35 rooms / 560 functions / 30 deps with total / 30 partial

**Tests:** 64 analyzer + 209 GUT (699 asserts). All green. Both scenes render clean headless, no unknown-item warnings.

**Commit trail:** `6b97a4b` → `5011ff6` (32 commits: spec + plan + 30 code commits).

## Phase 1 state (frozen)

46/46 GUT tests green. `phase1/scenes/HallwayVariants.tscn` is the polished 4-room demo.

## Run commands

```bash
# Renderer (with editor for F5 hot-reload)
~/.local/bin/godot -e --path /home/mwaddip/projects/codepalace/phase2

# Headless runtime smoke (exits after N seconds)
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

**Pick the next thread at session start.** Silhouettes shipped; user can now *see* real shapes and judge remaining tuning threads. See `phase2/HANDOFF.md`.

Deferred threads (pick one per session):
1. **Coffee-table stacking tightening.** Known funny-feature since 2.6: coffee-table's `tabletop_slots.max_count = 3` + CAPACITY for vase/plant-pot/magazine-stack/book-stack can stack 3 items on a 1.4m tabletop, visually overlapping. Now that silhouettes show real shapes, the user can decide whether to reduce `max_count` to 2 or add inter-item `ITEM_GAP` to tabletop slots.
2. **Wall-hugging.** Storage items (dresser, wardrobe, chest-of-drawers, armoire) and beds prefer wall-adjacent placement. Currently scatter is uniform.
3. **Corner preference.** Sculptures, mannequins, suits-of-armor bias toward room corners.
4. **Module clustering.** Beyond pairs, all same-file functions visibly cluster within a room.
5. **Orientation logic.** Couches face open sight lines, beds face walls (outside composites too).
6. **Density feedback.** Visualise dropped items.
7. **Silhouette detail / polish.** Move from Style B (honest) toward Style C (detailed) for specific items if the user finds certain silhouettes under-read.
8. **Per-wear-type visuals.** Currently only `abandoned` has visual treatment; 15 other `PALETTE_WEAR` values are dead.
9. **Subtype variation.** `FurnitureTraits.subtype_index` is currently unused visually; could drive sub-shape variation per item (e.g., 4-leg vs sled vs pedestal chair).
10. **Windows on outside walls** — room-name-hash window pattern, plants attracted to sills as well as tables.
11. **Paintings** — non-code files on walls (small) / as display furniture (large).
12. **Nested hallway visualisation** — sub-hallways as actual nested corridors instead of flattened.
13. **Cross-room doors** — doorways between related rooms (not just room ↔ hallway).
14. **Shipped-view frontend**.
15. **Additional language frontends** (Rust, Python, Go).
16. **Reorderable priority list HUD** (drag-and-drop list for `SMALL_TIER_PRIORITY`).

## Key files

- `CLAUDE.md` — vision.
- `docs/superpowers/specs/2026-04-19-codepalace-silhouettes-design.md` — silhouettes design.
- `docs/superpowers/plans/2026-04-19-codepalace-silhouettes.md` — the executed 31-task plan.
- `analyzers/ts/` — TS analyzer (64 tests).
- `phase2/scripts/PalaceRenderer.gd` — renderer + HUD.
- `phase2/scripts/CameraController.gd` — orbit orthographic / perspective + WASD.
- `phase2/scripts/FurnitureMesh.gd` — dispatcher + 26 per-item silhouette builders + 3 primitive helpers.
- `phase2/scripts/{Box,Furniture}{Traits,Layout}.gd` — rendering units.
- `phase2/scripts/FurnitureFrequency.gd` — per-scene big/small assignment.
- `phase2/scripts/FurnitureGrouping.gd` — composite/cluster/scatter grouping + cross-kin chair pass.
- `phase2/data/{cardano,opnet}-scene.json` — committed demo scenes.
- `phase2/HANDOFF.md` — next-session resume prompt.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
