# Session Context (as of 2026-04-17)

## What CodePalace is

A spatial visualizer for code bloat. Modules → rooms, functions → furniture, third-party deps → boxes stacked in rooms, non-code files (icons, templates, configs, docs) → paintings on walls. Full vision in `CLAUDE.md`.

Phase 1 built the metaphor-test renderer with a hand-authored scene. Phase 2 defines a language-agnostic palace model and real analyzers that produce scenes from actual codebases.

## Phase 2 (current focus)

**Design spec committed** — `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`

- 8 primitives: super-hallway, hallway, sub-hallway, room, furniture, box, painting, door.
- Recursive static palace — one scene, no scene-switching. Meta → submodule → inner dispatcher all first-class.
- Procedural identity via SHA-256 hashes: canonical `path::symbol` for functions; name for rooms and hallways; package name for dep boxes; filename + category for paintings.
- Scene.json schema v1 with a recursive `root` node.
- Design-by-contract per architectural unit (§7).
- **Two view modes plumbed:** source view (spec'd here) and shipped view (plumbing only, deferred). `project.view` is a required field.

**Implementation plan committed** — `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md`

- 15 TDD tasks building `analyzers/ts/` — a Node.js package using `ts-morph`, `node:test`, `tsx`.
- Corpus for end-to-end test: `blockhost-engine-cardano` (46 TS files, 6764 LOC) via `BLOCKHOST_CARDANO_PATH` env var; default path `/home/mwaddip/projects/blockhost/blockhost-engine-cardano`.
- Known gaps deferred (all documented in the plan's self-review): shared-utility duplication (spec §5.6), cross-room doors, per-symbol byte measurement, dep `used_exports` / `total_exports`.
- No code yet — plan is ready for a fresh session to execute task-by-task.

## Phase 1 state (unchanged)

Phase 1 plan complete. 46/46 GUT tests green. `phase1/scenes/HallwayVariants.tscn` is the polished main scene — 4 empty rooms (A 6×10, B 12×14, C 20×20, D 4×7) on a hallway. Room interiors are empty (the "fill the rooms" follow-up task was parked when the 2026-04-17 session pivoted to phase 2). `HANDOFF.md` still describes the fill-rooms task if you want to return to it; it is not the current priority.

### Run / test phase 1

```bash
~/.local/bin/godot --path /home/mwaddip/projects/codepalace/phase1
cd phase1 && godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

## Next task

**Execute the TS frontend plan in a fresh session.** Start at Task 1 (package scaffolding in `analyzers/ts/`). Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans`. The plan is self-contained: 15 tasks with complete code snippets, tests, and commit messages.

Alternative paths (not started, deferred per spec §9):

- **Renderer v1 extension** (phase 2.2) — nested hallways, paintings, identity-hash traits. Needed for the phase-1 renderer to actually visualize a scene.json v1. Independent of the TS frontend; can be done before, after, or in parallel.
- **Shipped-view frontend** (phase 2.6) — after source-view is validated.
- **Additional language frontends** (Rust, Python, Go) — after TS is validated.

## Key files

- `CLAUDE.md` — vision document.
- `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — phase 1 design (scene v0).
- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` — phase 2 design (scene v1, palace model).
- `docs/superpowers/plans/2026-04-17-codepalace-phase1.md` — phase 1 plan (executed).
- `docs/superpowers/plans/2026-04-17-codepalace-ts-frontend-source-view.md` — **phase 2.3 plan (next to execute).**
- `phase1/PHASE1_VERIFICATION.md` — phase 1 mechanical criteria.
- `phase1/scripts/HallwayVariants.gd` — current phase 1 renderer reference.
- `phase1/scripts/CameraController.gd` — orbital camera.
- `HANDOFF.md` — prompt for the parked "fill the rooms" phase-1 task.
- Per-project memory: `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/` — auto-loaded.
