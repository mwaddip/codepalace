# Session Context (as of 2026-04-17)

## What CodePalace is

A spatial visualizer for code bloat. Each module is a **room**, function calls are **furniture**, external dependencies are **unopened boxes** — so you can walk through a codebase and *see* where the weight lives. Full vision is in `CLAUDE.md`. Phase 1's goal (from `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md`) is a metaphor test: build the renderer with hand-authored data, decide whether the metaphor clicks, and only then invest in the analyzer.

## What's done

**Phase 1 plan (all 27 tasks): complete.** 46/46 GUT tests green. Plan at `docs/superpowers/plans/2026-04-17-codepalace-phase1.md`; verification checklist at `phase1/PHASE1_VERIFICATION.md`.

**Visual template iteration: complete, polished.** The spec's original "rooms on a grid" layout did not communicate the metaphor once rendered. We pivoted to a **hallway-based layout**:

- Hallway corridor with N/S entry/exit doors.
- Rooms attach to the east and west sides via doors in the long walls.
- Rooms have per-room `z_width` (along hallway) and `x_depth` (perpendicular), both varying with data.
- Ordering: **alternating** (east/west/east/west) chosen after comparing split and sorted-alternated.
- Doors staggered per room: `DOOR_STAGGER = 0.25` (east doors near room's north edge, west near south).
- Partition walls between adjacent same-side rooms size to the deeper neighbour.
- Visual polish: warm-brown floor/wall materials, dark threshold strips at every door, cycled per-room floor tints, shadows from a directional light with ambient fill.

Spec §9 (added post-hoc) documents this pivot. Memory `project_hallway_layout.md` captures the architectural decisions and constants.

**Live templates:**
- `phase1/scenes/HallwayDemo.tscn` + `HallwayDemo.gd` — single empty hallway, iteration sandbox.
- `phase1/scenes/HallwayVariants.tscn` + `HallwayVariants.gd` — **current default scene**. Polished, alternating, four rooms (A 6×10, B 12×14, C 20×20, D 4×7). Room interiors are **empty**.

## Camera controls (both scenes)

- **Left-drag** → pan (moves orbit centre)
- **Mouse wheel** → zoom
- **Q / E** → orbit around vertical axis (90°/s)

## What's NOT done

1. **Rooms are empty.** No boxes (deps), no furniture (functions) inside any room. This is the natural next task.
2. **`World.gd` still uses the old grid layout.** It hasn't been rebuilt for the hallway model. The canonical `scene.json` (4 BlockHost-Cardano rooms) exists and is validated, but rendering it through `World.gd` gives the old broken output, not the hallway.
3. **`z_width` / `x_depth` aren't derived from data yet.** The template uses hand-picked numbers (`A 6×10`, etc.). A rule is needed — likely `z_width ∝ f(function bytes)` and `x_depth ∝ f(dep bytes)`, with a minimum floor for door fit. Noted in spec §8 open items.
4. **Door-jam reinterpretation.** Spec §5.3 invariant 4 was about boxes jamming room doors. In the hallway model, each room has one door into the hallway. Same semantics still apply (box-swing-arc collision) but need to be reimplemented at the room-interior level.
5. **Spec §4 is partially obsolete** — §4.2-4.4 describe the grid layout. §9 supersedes it. The plan document has the same drift.

## Current main scene

`run/main_scene` is `res://scenes/HallwayVariants.tscn`. Switch to `HallwayDemo.tscn` or `World.tscn` by editing `phase1/project.godot`.

## Run

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase1
```

or open the project in the editor (`-e` flag) and F5.

## Tests

```bash
cd phase1
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

46/46 should pass. No new tests have been added for the hallway template (it's visual iteration, not unit-testable in the normal sense).

## Key files

- `CLAUDE.md` — vision document.
- `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — spec, §9 has the hallway update.
- `docs/superpowers/plans/2026-04-17-codepalace-phase1.md` — original plan (outdated in layout details).
- `phase1/PHASE1_VERIFICATION.md` — mechanical criteria checklist.
- `phase1/scripts/HallwayVariants.gd` — current reference for visual language.
- `phase1/scripts/CameraController.gd` — orbital camera used by both templates.
- `OVERNIGHT_REPORT.md` — earlier session summary (from the 27-task implementation pass).
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.

## Next task

See `HANDOFF.md` for the prompt to start the next session on. Short version: **fill the rooms** — put boxes (deps) and furniture (functions) inside each room of `HallwayVariants`, respecting room dimensions and avoiding the wall-clipping issues encountered earlier.
