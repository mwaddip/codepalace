# Phase 2.5+ handoff — continue furniture placement / grouping iteration

Paste the prompt below into a fresh session.

---

Load CLAUDE.md, SESSION_CONTEXT.md, memory (auto-loaded).

Phase 2.5 furniture pipeline is shipped and iterated. Full triplet (FurnitureTraits / FurnitureLayout / FurnitureMesh) wired into PalaceRenderer with HUD dials, analyzer symbol-index extensions, yaw-aware footprints, per-box obstacle rects, doorway clearance, plant-attract-to-tables (data-driven), dispatcher subroom population, and perspective camera. Paired calibrated defaults: box fill 0.35, furniture fill 0.11, size α 1.0, door clear 2.0, perspective FOV 50. 82 GUT tests / 64 analyzer tests green. Full state in `project_furniture_shipped.md` and `SESSION_CONTEXT.md`.

**Next: continue iterating on furniture placement / grouping logic.**

The user directs the scope at session start. Possible threads (not committed — ask which to pursue):

1. **Natural pairs.** Seating + Surface together (couch-and-coffee-table clusters). Today every item scatters independently; grouping related items — maybe by shared canonical path prefix, by called-status, or by module — would read as furniture sets.
2. **Wall-hugging.** Large storage (armoire, wardrobe, dresser, chest-of-drawers) and beds should prefer wall-adjacent placement rather than the room center. Current scatter is uniform over the floor.
3. **Corner preference.** Sculptures, suit-of-armor, mannequin — statue-y Accent items tend to go in corners in real rooms. Low-effort bias.
4. **Module clustering.** Functions from the same file or same sub-directory cluster together within a room rather than spreading across the floor. Harder but reads as "these utilities live near each other."
5. **Orientation logic.** Beds face a wall; couches face a clear sight-line; chairs face tables. Right now yaw is a hash nibble. A semantic yaw choice would transform the read.
6. **Density feedback.** When a room drops N items via the retry loop, surface that visually (smaller items? ghost items? warning icon?). Currently it logs a push_warning and moves on.

Any of these are data-driven in spirit — they key off the function's canonical / traits / bin / called. Follow the `feedback_data_driven_placement.md` rule: no decoration without a corresponding function.

**Working conventions (unchanged):**

- User runs Godot with hot-reload (`-e` then F5 in the editor). Don't ask them to restart.
- HUD dials > commit-and-observe for visual iteration.
- Preserve camera state on rebuilds (don't reintroduce `_update_camera_orbit` into `_rebuild_palace`).
- Keep all layout-obstacle integrations as `Array[Rect2]` parameters on `FurnitureLayout.layout_room` — they concatenate into the forbidden list.
- Commits follow `phase2: <topic>` convention.
- `FurnitureMesh.build_placeholder` is the interface; do NOT swap the dispatcher for 24 per-item silhouettes here (that's phase 2.5.1, a separate session).
- Windows + windowsill plants: deferred to a fresh session after placement/grouping work lands; see the list in SESSION_CONTEXT.md.

**Scope reminder — what this phase still does NOT ship:**

Paintings. Cross-room doors. Nested hallway visualization. Types/interfaces as furniture. Transitive re-export collapse. Shipped view. Windows (explicit hold). Silhouette design (explicit hold).

**Anchor points to sanity-check before starting:**

- `phase2/scripts/FurnitureLayout.gd::layout_room` — the main placement loop. New placement biases likely touch this function (or post-process its output).
- `phase2/scripts/FurnitureTraits.gd::traits_for` — if new behavior needs a per-item hash input, slot 7 is currently unused.
- `phase2/scripts/PalaceRenderer.gd::_populate_room_furniture` — where world-coord transform happens. If you add a new per-item visual (e.g., a corner-anchor pivot) it goes here or into FurnitureMesh.
- Tests: `phase2/tests/test_furniture_layout.gd` — add a test for any new placement constraint before changing layout_room.

Start by asking which thread to pursue, or propose your own based on what you see in the current scenes (cardano + opnet are committed).
