# Session Context (as of 2026-04-17 evening)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files (icons, templates, configs, docs) → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built a hand-authored metaphor-test renderer (4 rooms on a hallway). Phase 2 is the real thing: a language-agnostic scene.json emitted by an analyzer, rendered as a walkable palace.

## Phase 2 state — analyzer shipped, renderer partial

### Phase 2.3 — TypeScript source-view analyzer (SHIPPED)

Lives in `analyzers/ts/`. 15 TDD tasks executed; 43 tests green. Emits valid v1 `scene.json` from any TS codebase.

- Plan: `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` (executed)
- Spec: `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`
- Corpus: `BLOCKHOST_CARDANO_PATH` (default `/home/mwaddip/projects/blockhost/blockhost-engine-cardano`)
- Beyond the plan: `buildRoom` now filters `sharedDeps` per-room via `externalSpecifierToPackageName` — deps are attached only to rooms that actually import them (plan had deferred this; done now).
- Also beyond the plan: `scene.ts`'s `collectNodes` recurses subdirectories and flattens them into the root hallway (plan's implementation only handled top-level).

Known gaps still deferred: cross-room doors, per-symbol byte measurement, `used_exports`/`total_exports`, function-level shared-utility duplication.

### Phase 2.2 — rooms-only renderer (SHIPPED partial)

Lives in `phase2/` as a new Godot 4.3 project (phase 1 stays frozen as the reference). `phase2/scripts/PalaceRenderer.gd`:

- Loads `phase2/data/cardano-scene.json` at runtime
- Walks the tree, flattens leaf rooms onto one corridor (sub-hallways are walked-through; rooms become siblings)
- Sizes rooms: `side = LOG_SIDE_K * ln(total_bytes / bytes_per_voxel) ^ LOG_SIDE_P`, where `total_bytes = code_bytes + Σ dep.bytes`
- Assigns east/west via walk-order greedy-least-sum (balanced without the pyramid of biggest-first)
- Labels flat on floor, centered, rotated to the iso-diagonal, font scaled to room size
- Live HUD sliders in the top-left rebuild the palace on each change (LOG_SIDE_K, LOG_SIDE_P, bytes_per_voxel)
- Calibrated sweet spot (confirmed by the user): K=1.45, P=1.45, bytes_per_voxel=10

Everything a room can carry (furniture, boxes, paintings, doors) is in the scene.json but not yet rendered.

## Phase 1 state (unchanged, frozen)

Phase 1 plan complete. 46/46 GUT tests green. `phase1/scenes/HallwayVariants.tscn` is the polished 4-room demo. Room interiors are empty; the "fill the rooms" follow-up task is parked (`HANDOFF.md` at repo root describes it if you want to revisit, but it's not the priority).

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

### Run analyzer tests

```bash
cd analyzers/ts && npm test
```

## Next task

**Open direction** — three natural next steps, pick one:

1. **Furniture inside rooms** (§2 of the spec, §4.3 trait slots). Each room's `functions[]` should render as chairs/desks/bookshelves inside the room, positioned and styled via `canonical` hash → trait slots. Biggest metaphor payoff yet to land.
2. **Unopened boxes for deps.** Each room's `deps[]` should render as stacked moving boxes against a wall, sized by dep bytes, `sealed` flag toggling crate vs box appearance. This is where the "warehouse full of unopened boxes" metaphor becomes visceral.
3. **Paintings on walls.** Each room's `paintings[]` (icons, templates, configs, etc.) renders on the wall, categorized per §5.4.

Probably furniture first — it's the most obvious "the rooms are empty" visual gap, and it exercises the identity-hash traits (§4) which nothing has used yet.

Other deferred paths (not started):
- **Nested hallway visualisation** (phase 2.2 continuation). Sub-hallways currently flatten; making them visible requires layout changes.
- **Shipped-view frontend** (phase 2.6).
- **Additional language frontends** (Rust, Python, Go) — after TS is validated.

## Key files

- `CLAUDE.md` — vision document.
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — phase 2 design (scene v1).
- `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` — phase 2.3 plan (executed).
- `analyzers/ts/` — TS analyzer (complete; 43 tests).
- `phase2/scripts/PalaceRenderer.gd` — scene-driven renderer (rooms only).
- `phase2/data/cardano-scene.json` — committed demo scene from blockhost-engine-cardano.
- `phase1/scripts/HallwayVariants.gd` — hand-authored reference (frozen).
- `HANDOFF.md` — parked "fill the rooms" phase-1 task prompt.
- `phase2/HANDOFF.md` — prompt for continuing phase 2 work.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
