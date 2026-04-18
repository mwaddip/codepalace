# Session Context (as of 2026-04-18, late evening)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files (icons, templates, configs, docs) → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built a hand-authored metaphor-test renderer (4 rooms on a hallway, frozen). Phase 2 is the language-agnostic scene.json → walkable palace pipeline, now substantially populated.

## Phase 2 state — everything but paintings / windows / nested hallways / shipped view

### Phase 2.3 — TypeScript source-view analyzer (SHIPPED + extended)

Lives in `analyzers/ts/`. 64 node:test cases green. Emits v1 `scene.json` from any TS codebase.

- Extensions layered on during 2.5:
  - `resolve.ts` — local specifier resolution with `.js` → `.ts` stripping.
  - `package-exports.ts` — counts a package's top-level exports via ts-morph.
  - `imports.ts` — `names: string[]` alongside each specifier.
  - `symbol-index.ts` — one-pass `canonicalToConsumers` / `canonicalToBytes` / `packageUsedSymbols` / `entryPoints`.
  - `scene.ts::buildRoom` — emits shared-utility canonicals as FunctionEntries in consumer rooms; correct `called`; per-room `used_exports`.
  - `scene.ts::buildSingleFileRoom` — dispatcher sub-hallway children now get the full function/dep pipeline (no more empty placeholder rooms).
  - `deps.ts` — populates `total_exports` via `countPackageExports`.

### Phase 2.2 — rooms-only renderer (SHIPPED)

Lives in `phase2/`. Godot 4.3. `phase2/scripts/PalaceRenderer.gd`:

- Loads `phase2/data/cardano-scene.json` or `opnet-scene.json` at runtime (toggle SCENE_JSON_PATH).
- Walks the tree, flattens leaf rooms onto one corridor.
- Room sizing: `side = LOG_SIDE_K * ln(total_bytes / bytes_per_voxel) ^ LOG_SIDE_P`, HUD-tunable.
- East/west assignment via walk-order greedy-least-sum.
- Labels flat on floor along iso-diagonal.
- Doors: `DOOR_H=6.4`, `DOOR_W=3.84`, staggered 25%.

### Phase 2.4 — boxes (SHIPPED 2026-04-18)

- `BoxTraits.gd` — SHA-256 → 8 trait slots.
- `BoxLayout.gd` — derived `box_bytes_per_voxel` calibration + per-box dims + back-wall packing.
- `BoxMesh.gd` — open cartons + sealed WASM crates + partial-unpacked lifted items (Marie Kondo visual).
- Lifted items capped by renderer-computed `max_lifted_items` (respects room walls + box along-wall extent).
- Lifted items' extent feeds into furniture's box_footprint reservation.

### Phase 2.5 — furniture (SHIPPED 2026-04-18 + live iteration)

See `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_furniture_shipped.md` for the full decomposition.

**Highlights:**
- `FurnitureTraits` / `FurnitureLayout` / `FurnitureMesh` triplet wired into `PalaceRenderer._populate_room_furniture`.
- Placeholder meshes only (family-colored prism + Label3D + DustLayer/Cobweb for abandoned).
- Yaw-aware footprint (palace-long-tables don't clip).
- Per-box obstacle rects (furniture uses empty corners behind shallow boxes).
- Doorway clearance, HUD-tunable.
- Plant-attract-to-tables (plant-pot / potted-plant / floor-plant functions land on unclaimed Surface entries' tops, scaled to fit).
- Sub-hallway dispatcher rooms now populated.
- Perspective camera mode (default FOV 50) with state preservation across rebuilds.

**Locked defaults (paired calibration):**
- `_fill_factor` (boxes) = **0.35**
- `furniture_fill_factor` = **0.11**
- `size_alpha` = **1.0**
- `door clear` = **2.0**
- `perspective` FOV = **50**
- All label scales = **1.0**
- `LOG_SIDE_K` = `LOG_SIDE_P` = **1.45**, `bytes_per_voxel` = **10**, `box_gap` = **2.0**

**Current scene counts:**
- cardano: 29 rooms / 243 functions / 48 shared-utility canonicals / 17 deps with total / 15 partial
- opnet: 35 rooms / 560 functions / 30 deps with total / 30 partial

**Tests:** 64 analyzer + ~82 GUT (~311 asserts). All green.

### Phase 2.5+ — natural pairs (SHIPPED 2026-04-18 late)

- `FurnitureGrouping.gd` — new pure-functions module. Emits `Array[Group]` with tiers `composite` / `cluster` / `scatter`. File-kin beats dir-kin; solo items scatter.
- `FurnitureLayout.layout_room` signature changed to `(groups, bpv, box_obstacles, room_h, doorways, room_dims, tuning)`. Composite placement fuses dinner-table / palace-long-table + chair-shaped satellites into rigid units with shared `composite_id`. Cluster placement biases satellites toward their anchor via linear-blended seeds. Composites that don't fit degrade to clusters — no drops.
- HUD: `cluster bias`, `cluster radius`, `composites on` (checkbox).
- Defaults: bias strength 0.7, radius factor 2.5, composite on.
- **Post-implementation tweak (same day):** initial thresholds (bin ≥ 4, satellite ≥ 2, only dinner/palace tables) yielded 0 composites in committed scenes — the criteria were too strict for the random trait distribution. Loosened to bin ≥ 3, satellite ≥ 1, desk added as composite anchor (1 chair capacity). Also fixed an anchor-selection bug: was picking the kin-group's overall byte-largest item as anchor, even when that item wasn't a Surface (so composites died if a Storage dresser dominated the file). Now searches for the largest *eligible Surface* item directly. After the fix: a few composites visible in opnet; cardano still produces 0 due to its trait distribution. Further broadening (lower bin threshold, more anchor types) deferred until furniture vocabulary expansion is on the table.
- Spec: `docs/superpowers/specs/2026-04-18-codepalace-natural-pairs-design.md`.
- Plan: `docs/superpowers/plans/2026-04-18-codepalace-natural-pairs.md`.

**Test counts after natural pairs:** 64 analyzer + 110 GUT (473 asserts). All green.

### Phase 2.6 — furniture system redesign (SPEC + PLAN COMMITTED, NOT YET EXECUTED)

After natural pairs landed and the user inspected the rendered scenes, they noted the composites toggle "did nothing" because the criteria still produced 0 visible composites in cardano (3 in opnet). Diagnosis surfaced a deeper problem: the random hash → (family, bin) → item rule produces unrealistic distributions (50 plant-pots, 50 folding-chairs, only 5 normal tables) — opposite of what real houses contain.

A full redesign was brainstormed and written up:

**Spec:** `docs/superpowers/specs/2026-04-18-codepalace-furniture-redesign-design.md`.
**Plan:** `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md` (14 tasks, ~2,900 lines, TDD).

**What the redesign does:**
- New module `FurnitureFrequency.gd` computes per-scene `canonical → {tier, item_name}`.
- Above a HUD threshold (default 90 = top 10% by bytes), functions become showpiece "obstacles" via straight hash-pick from a 13-item BIG_TIER_POOL.
- Below threshold, functions land in 13 hash-driven buckets (`(slot[0]*16 + slot[1]) % 13`), buckets are ranked by population per-scene, then mapped to a real-house-frequency-ordered SMALL_TIER_PRIORITY list (chairs are common, tables less so, etc.).
- 26 distinct items total (13 small + 13 big tier).
- Bins disappear entirely. `compute_bin_map` deleted. `traits_for(canonical, item_name, called)` is the new signature.
- Composability expands to per-anchor CAPACITY tables and per-satellite HOST_WHITELIST. Greedy best-anchor algorithm.
- Tabletop satellites: vase + plant-pot land on any Surface (composite anchor or satellite). Existing plant-attract logic widens.
- Two new HUD dials: `large threshold` (default 90), `small-tier size var` (default 0). `size α` removed.
- `FurnitureMesh.build_placeholder` is item-name-agnostic — no new mesh code; new items render automatically.

**Status:** brainstormed, specced, planned, all docs committed (commits `73e8d34` spec, `09b159d` plan). **No source code changed yet.** Next session should execute the plan inline via the `superpowers:executing-plans` skill.

After the redesign ships, the user wants to focus on "actual furniture designs" — i.e., phase 2.5.1 silhouette meshes (26 per-item primitive compositions replacing `FurnitureMesh.build_placeholder`).

Deferred (still explicit holds):
- Silhouette meshes for composites → phase 2.5.1 (next thread per user).
- Reorderable priority list HUD (drag-and-drop list).
- Wall-hugging, corner preference, module clustering beyond pairs, orientation logic, density feedback → fresh sessions.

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

**Execute the phase 2.6 furniture redesign plan inline.** See `phase2/HANDOFF.md` for the fresh-session resume prompt. Plan file: `docs/superpowers/plans/2026-04-18-codepalace-furniture-redesign.md`. Use `superpowers:executing-plans` skill.

Long-term deferred (after redesign ships):
1. **Phase 2.5.1 silhouette design** — 26 per-item primitive compositions replacing `FurnitureMesh.build_placeholder` (user explicitly wants this next).
2. **Windows on outside walls** — room-name-hash window pattern, plants attracted to sills as well as tables.
3. **Paintings** — non-code files on walls (small) / as display furniture (large).
4. **Nested hallway visualisation** — sub-hallways as actual nested corridors instead of flattened.
5. **Cross-room doors** — doorways between related rooms (not just room ↔ hallway).
6. **Shipped-view frontend**.
7. **Additional language frontends** (Rust, Python, Go).

## Key files

- `CLAUDE.md` — vision.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — palace model spec.
- `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md` — furniture design.
- `docs/superpowers/plans/2026-04-18-codepalace-furniture.md` — the executed plan (v1 + post-plan iteration landed inline).
- `analyzers/ts/` — TS analyzer (64 tests).
- `phase2/scripts/PalaceRenderer.gd` — renderer + HUD.
- `phase2/scripts/CameraController.gd` — orbit orthographic / perspective + WASD.
- `phase2/scripts/{Box,Furniture}{Traits,Layout,Mesh}.gd` — rendering units.
- `phase2/data/{cardano,opnet}-scene.json` — committed demo scenes.
- `phase2/HANDOFF.md` — next-session resume prompt.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
