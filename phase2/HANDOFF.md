# Phase 2 handoff — figure out the furniture

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory, and `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`.

Phase 2.4 (boxes) shipped on 2026-04-18. `src/` in the cardano demo is visibly dominated by the 4 MB `@noble/curves` crate; smaller rooms have proportionally smaller box walls; sealed-WASM crates render as wooden nailed-shut variants; all 50 GUT tests green. Calibrated defaults `fill_factor = 0.45`, `box_gap = 2.0`, `DOOR_H = 6.4`, `DOOR_W = 3.84`, `ROOM_W = 12`, and the hallway has a red-with-gold-trim carpet. See `project_box_rendering.md` for the full recap.

**Remaining rooms-are-empty problem: functions.** Every room's `functions[]` is loaded in scene.json and ignored by the renderer. The spec §4.3 defines 8 furniture trait slots per function hashed from `<file>::<symbol>` (the `canonical` field). Time to land that.

**Next: brainstorm furniture before coding.**

Key questions to think through (not in order):

- **What does a function become?** Spec says chair / desk / bookshelf / couch / stool / ... driven by slot 1. How many geometry types, and how does the hash map to them? Compare with boxes' slot-4-Shape approach (8 base aspects × 2 refinements).
- **Placement inside the room.** Boxes already occupy the back-wall corridor (up to `fill_factor × room_volume`). Furniture fills the remaining floor. How is it arranged — scattered, clustered near the door, grouped by caller/callee? Does dispatcher-style code visibly cluster?
- **Sizing.** Does furniture size scale with `bytes`? If so, do we need a separate calibration from the box one, or can both share the `box_bytes_per_voxel` ethos (densest-room anchor)?
- **Shared-utility duplication.** Spec §3.4: functions imported by 2+ rooms render identically in each host room. Does the identity hash already guarantee this (yes, canonical is stable), or does the renderer need to explicitly reuse mesh assets?
- **Called vs. uncalled.** `called` field in scene.json is already populated. CLAUDE.md's *"furniture nobody has sat on"* vision — dusty/greyed-out for `called: false`. Wear slot (7) is already in the palette system; point it at `called` for this special case.
- **`used_exports` / `total_exports`.** Currently `null` in the analyzer. Furniture phase is the natural moment to extend the TS analyzer to populate these per dep — because the per-symbol import resolution machinery overlaps with figuring out which functions in a room are called from outside vs. used locally. Once populated, it retroactively unlocks **partially-unpacked boxes** (the items-lifted-out Marie Kondo visual, reserved in `PALETTE_SEAL` as `partially-open`).

**Approach — use the same rigor boxes got:**

1. `superpowers:brainstorming` — chat, not multi-choice (per `feedback_chat_over_multichoice.md`). User runs Godot with hot-reload (`feedback_godot_hot_reload.md`); don't ask them to restart. DbC at architecture level first (`feedback_design_by_contract.md`).
2. Write a design spec at `docs/superpowers/specs/YYYY-MM-DD-codepalace-furniture-design.md` with DbC contracts for each architectural unit (FurnitureTraits / FurnitureLayout / FurnitureMesh / analyzer extension). Commit.
3. `superpowers:writing-plans` → `superpowers:executing-plans` (inline execution; master branch is fine per existing portfolio convention).
4. Visual calibration against the cardano corpus at the end; lock HUD defaults into project memory.

**Files to anchor on:**

- `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md` §2 (primitives), §4.3 (furniture slot palette), §5.6 (shared-utility detection).
- `docs/superpowers/specs/2026-04-18-codepalace-boxes-design.md` — close reference for structure, contracts, and the derived-bpv calibration trick.
- `docs/superpowers/plans/2026-04-18-codepalace-boxes.md` — reference plan shape; 12 tasks, TDD-first for pure units, visual verify for meshes.
- `analyzers/ts/src/hash.ts` — the SHA-256 → slots primitive, already ported to GDScript. Furniture uses the same machinery with input `<file>::<symbol>`.
- `analyzers/ts/src/imports.ts`, `scene.ts` — where `used_exports`/`total_exports` would be populated. Look at how `sharedDeps` filtering handles per-room dep import detection; per-symbol uses the same AST walk.
- `phase2/scripts/BoxTraits.gd`, `BoxLayout.gd`, `BoxMesh.gd` — template for the new `FurnitureTraits.gd` / `FurnitureLayout.gd` / `FurnitureMesh.gd` triplet.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_boxes` — template for a `_populate_room_furniture` that fills the non-box floor area.
- `phase2/data/cardano-scene.json` — live corpus, contains `functions[].canonical` and `functions[].called` for every room.

**What NOT to do:**

- Don't regress boxes. The box pipeline is locked; furniture is additive. If furniture needs the analyzer to emit new fields, those fields should be optional so existing scene.json still renders.
- Don't re-open the sizing-sweet-spot debate. `LOG_SIDE_K=1.45, LOG_SIDE_P=1.45, bytes_per_voxel=10` stay. If furniture reveals new pressure on room sizing, flag it and brainstorm separately — don't silently re-calibrate.
- Don't render `used_exports` on boxes yet. Decide how that visual works once the analyzer emits the data; it's a follow-up pass.
