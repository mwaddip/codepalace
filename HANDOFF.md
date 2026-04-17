# Handoff Prompt — Next Session: Fill the Rooms

Copy-paste this into a fresh Claude session in the `codepalace` working dir.

---

You're continuing work on **CodePalace phase 1** — a Godot 4.x metaphor-test visualizer for code bloat where modules are rooms, dependencies are boxes, and functions are furniture.

**Start by reading, in this order:**
1. `SESSION_CONTEXT.md` — current state, architectural pivot, what's done and what's not.
2. `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` §3 (schema), §4 (renderer), and especially **§9 (hallway-based layout)** which supersedes §4's grid model.
3. `phase1/scripts/HallwayVariants.gd` — the current reference implementation for visuals; your new code should match this style.

**Then tackle this task: fill the rooms.**

Right now `HallwayVariants.tscn` renders a polished hallway with four empty rooms (A 6×10, B 12×14, C 20×20, D 4×7). The next step is to place **boxes** (dependencies) and **furniture** (functions) inside each room, matching the metaphor in spec §3.3 and §4.5.

### What needs to happen

1. **Design the in-room placement algorithm.**
   - A room has interior `x_depth × z_width × ROOM_H`. Its door is at a specific z inside the hallway's long wall (DOOR_STAGGER = 0.25 rule).
   - Boxes stack against one wall (spec §4.4: "along the wall opposite the door"). With the hallway model, "opposite the door" = the far wall (outer east/west wall of the room, not shared with the hallway).
   - Furniture fills the remaining floor space.
   - **Clipping is a known hazard.** Earlier in the project, boxes clipped through walls when placed with insufficient margin. Leave at least `walking_padding_voxels` between box footprints and every wall.

2. **Derive box and furniture footprints from scene data.**
   - Boxes: footprint = `dep.bytes / (bytes_per_voxel * room_height_voxels)` (spec §3.3). Currently `bytes_per_voxel = 5000`, `room_height_voxels = 24`.
   - Furniture: similarly from `function.bytes`. Shape chosen by byte-bucket per spec §4.5 (stool / chair / desk / bookshelf / folding_chair).
   - Subject to `min_voxels_per_item` floor.

3. **Decide the room sizing rule.**
   - Today, `HallwayVariants` uses hand-picked `z_width` and `x_depth` per room.
   - For data-driven rooms, a rule is needed. Probably `z_width ∝ some_f(total function bytes)` and `x_depth ∝ some_f(total dep bytes)`, with floors ensuring the door fits. Propose and justify before implementing.

4. **Sample scene first, data integration second.**
   - Start by adding a single sample box + chair + desk inside ONE room (say, room C — the largest). Iterate on placement until it looks right visually, respecting the "box dominates room" metaphor.
   - Once placement reads, generalize across all rooms and connect to `HallwayVariants`' room data.
   - Only then consider porting to `World.gd` with the canonical `scene.json`.

### Visual vocabulary to preserve

From `HallwayVariants.gd` constants:
- `C_BOX = Color(0.72, 0.56, 0.38)` (cardboard brown, regular deps)
- `C_SEAL = Color(0.15, 0.15, 0.18)` (sealed crate, WASM / opaque deps)
- `C_FURN = Color(0.55, 0.40, 0.25)` (furniture)
- Materials: `StandardMaterial3D`, roughness 0.75.
- Labels: billboarded Label3D, `pixel_size = 0.03` for the room-scale elements.
- Sealed crates: no `used_exports / total_exports` affordance (spec §5.3 invariant 3).

### Gotchas and guardrails

- **Read `~/projects/OVERRIDES.md`** before writing code — especially rules 5 (root-cause mandate), 6 (forced verification), 7 (context decay — re-read files before editing if you've been working a while), and 8 (edit integrity).
- **Follow Design-by-Contract** per the saved memory. Before implementing, write/update the contract for "RoomInterior" (or whatever unit fills rooms) — preconditions, postconditions, invariants.
- **Don't regress to the grid layout.** Hallway is locked in; see memory `project_hallway_layout.md`.
- **Camera controls exist** — left-drag pan, wheel zoom, Q/E rotate. The `CameraController` is already working.
- **Tests: `cd phase1 && godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`** should stay green (46/46).
- **Run: `~/.local/bin/godot --path phase1`** (close and relaunch — no hot reload from CLI).

### Deliverables

1. A concrete proposal for the in-room placement algorithm (spec + contract).
2. One room filled visually (e.g. room C in HallwayVariants) as a working proof.
3. Decision on how `z_width` / `x_depth` scale with data (even if a temporary rule).
4. Tests for the placement math, if there's meaningful logic to test.
5. Commits per the project's pattern (one atomic commit per logical step, message starting with a module/feature prefix).

### If the user wants comparison / iteration

`HallwayVariants.gd` already supports multiple patterns — just expand its `PATTERNS` array if the user wants to compare placement approaches side-by-side.

---

**First action:** read `SESSION_CONTEXT.md` and `spec §9`, then tell the user (1) how you plan to size rooms from data, (2) how you plan to place boxes and furniture inside a room, and (3) which room you'll fill first as a sample, and wait for approval before coding.
