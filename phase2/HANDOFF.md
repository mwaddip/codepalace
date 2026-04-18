# Phase 2.5 handoff — execute the furniture plan

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory, `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md`, and `docs/superpowers/plans/2026-04-18-codepalace-furniture.md`.

The furniture design spec + implementation plan both landed on 2026-04-18 (commits `9dcf18d`, `7502565`, `1bed8c4`). Spec is 636 lines; plan is 2779 lines, 15 TDD tasks. v1 ships the *full furniture pipeline* (FurnitureTraits / FurnitureLayout / FurnitureMesh triplet, analyzer symbol-index extension, box partial-unpacked upgrade, HUD sliders) using **placeholder meshes** (family-colored labeled prisms). The 24 per-item silhouette builders are a separate downstream session (phase 2.5.1) — the `FurnitureMesh.build(item_name, dims, traits)` interface is deliberately stable so that swap is additive.

**Next: execute the plan inline.**

Invoke `superpowers:executing-plans`. Proceed task-by-task, running tests after each step, committing per the plan's task boundaries. The plan is self-contained — every task has exact file paths, complete code blocks, commands with expected output.

**Anchor points before starting Task 1:**

- `phase2/scripts/BoxTraits.gd` — `FurnitureTraits.gd` calls `BoxTraits.compute_slots(canonical)` for hash parity. Re-read it to confirm the static method exists and its return shape matches the plan's assumption (`Array` of 8 ints in 0–15).
- `phase2/scripts/PalaceRenderer.gd` — Task 12 assumes `_populate_room_boxes` either already returns a `Rect2` box footprint or needs a small signature change. Read the current function body before editing; the plan's Step 12.5 describes the required return shape.
- `phase2/scripts/BoxMesh.gd` — Task 14 changes `build`'s signature to add a `dep` parameter. Check current callers (only `PalaceRenderer`) and update in lockstep.
- `analyzers/ts/src/imports.ts` — Task 3 adds a `names: string[]` field to `ImportSpec`. Any existing consumers of `ImportSpec` (currently only `scene.ts`) must still compile; if TypeScript complains about untouched consumers, add a trivial `.names` reference or ignore-destructure.

**What NOT to regress:**

- Don't change `LOG_SIDE_K = 1.45`, `LOG_SIDE_P = 1.45`, `bytes_per_voxel = 10`, `fill_factor = 0.45`, `box_gap = 2.0`, `DOOR_H = 6.4`, `DOOR_W = 3.84`, `ROOM_W = 12`. Those are the sizing-sweet-spot values locked in project memory.
- Don't break phase 1 (`phase1/` is frozen; 46/46 GUT tests must still pass there if anyone runs them).
- Don't design the 24 mesh silhouettes — v1 is **one placeholder builder only**. That's phase 2.5.1's job.
- Don't regenerate `cardano-scene.json` or `opnet-scene.json` in a way that loses the new fields (`used_exports`, `total_exports`, imported canonicals in `functions[]`). Run the analyzer only *after* the scene.ts changes land in Task 5.

**Calibration expectation:**

After Task 15 completes, the HUD defaults (`furniture_fill_factor = 0.25`, `size_alpha = 1.0`) should be verified against both cardano and opnet corpora. If either scene reads wrong, tune live via the HUD and lock the new defaults in code + commit per Step 15.5. Then update memory per Step 15.6.

**Working conventions (from project memory):**

- User runs Godot with hot-reload (`godot -r` style). Don't ask them to restart between edits. They verify visuals by reloading the already-open window.
- User prefers conversational chat over AskUserQuestion multi-choice.
- DbC contracts are at the architecture/unit boundary, not function-level. The spec already captures them for Units A–G.
- Commits: follow the `phase2: <topic>` convention from recent history. The plan's commit messages already match this style.

**Scope reminder — what this phase DOES NOT ship:**

Paintings (non-code files rendered as wall-hangings or display furniture — posters, frames, trinket-shelves, bookshelves, vitrines, gallery-cabinets — the vocabulary is reserved, not implemented here). Cross-room doors. Nested hallway visualization. Natural furniture sets. Types/interfaces as furniture. Transitive re-export collapse. Shipped view.
