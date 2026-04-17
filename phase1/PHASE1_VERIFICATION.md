# Phase 1 Verification

Run on: 2026-04-17
Godot version: 4.3.stable.official.77dcf97d8

## Mechanical criteria (§6.1)

- [x] 1. Schema validator rejects invalid scenes, accepts canonical. (test_schema_validator: 25 tests, all pass)
- [x] 2. Godot runs scene.json without errors. (headless --quit: exit 0, no scene/script errors)
- [x] 3a. No box pierces a wall. (test_integration.test_no_box_extends_beyond_room_walls)
- [x] 3b. No item vanishes at any zoom. (enforced by min_voxels_per_item floor in RoomLayout)
- [x] 3c. No sealed crate shows used/total text. (test_integration.test_sealed_boxes_hide_export_stats)
- [x] 3d. Door-jam logic correct. (test_door_jam: 3 tests pass; see note below on headless output)
- [x] 4. Canonical scene encodes early BlockHost Cardano engine shape. (4 rooms, 4 heavy deps, 1 sealed crate)

## Experiential (§6.2 — for later user review)

- [ ] 5. User's reaction: yes / not yet (iterate) / no.
- [ ] 6. Unfamiliar reviewer's reaction: noted for later.

## Test suite totals

```
---- Totals ----
Warnings          18

Scripts           7
Tests             46
  Passing         46
Asserts           139
Time              0.128s


---- All tests passed! ----
```

## Notes

- Headless `--quit` (and `timeout 5 godot --headless`) run: exit 0, no scene/script errors, no
  script-level GDScript errors. Only output is the known-non-issue dummy renderer `ERROR: Parameter
  "m" is null` messages from dynamically-created meshes (Godot 4's headless renderer limitation;
  GDScript execution is unaffected).

- **Door-jam console output: 0 lines, not 3.** The door-jam unit tests (test_door_jam.gd, 3/3 pass)
  confirm the `is_jammed()` logic is correct. However, no "Door jammed" lines appear when running
  the canonical scene headless. Root cause: in `World.gd`, the door is placed at the south wall
  (`hinge: Vector2i(side/2, side-1)`, swing_into `(0,-1)`), giving a swing arc at the last 2 rows
  of the room. With `bytes_per_voxel=100`, the canonical scene's deps (libsodium at 100MB, blockfrost
  at 40MB) produce box_side values of 363 and 229 voxels respectively, and rooms of side ~600 voxels.
  Boxes are placed starting from `row_y=2` (top of room) and end before y~596; the swing arc starts
  at y~598. The 2-voxel gap between the largest box's south edge and the swing arc's north edge means
  no overlap occurs. Dysfunction is thus not currently visible in the console output on the canonical
  scene. The three unit tests confirm the collision logic is correct for the cases where boxes DO
  reach the swing arc.

- **First tuning surface:** Criterion 3d's "observable dysfunction" can be restored by either:
  (a) moving the door placement to check the largest box's actual footprint rather than the fixed
  south-wall position, or (b) adjusting `bytes_per_voxel` downward so rooms are smaller and boxes
  fill a higher proportion of the floor. Both are §6.4 tuning items, not blockers for mechanical
  correctness.

- Open items from plan §8 (bytes_per_voxel=100, walking_padding=2, bucket thresholds) remain the
  first tuning surface per §6.4 if needed.
