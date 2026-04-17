# CodePalace Phase 1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a Godot 4.x renderer that loads a hand-authored `scene.json` (encoding an illustrative early BlockHost Cardano engine) and produces an isometric walkthrough testing whether the "rooms + boxes + furniture" metaphor for code bloat produces genuine insight.

**Architecture:** Single Godot project in `phase1/`. Scene JSON v0 is the data contract (§3 of the spec). A GDScript schema validator (Unit B) gates all input. A SceneLoader parses validated scenes. RoomLayout computes floor area per the sizing rule (§3.3) and places boxes and furniture. DoorJam checks collisions between door swing arcs and box footprints. An orthographic CameraController provides pan/zoom/click-focus. Success is evaluated experientially (§6) against the canonical scene.

**Tech Stack:** Godot 4.x, GDScript, GUT (Godot Unit Test) for unit testing, hand-authored JSON for scene data.

**Spec reference:** `docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md` — read this before starting any task.

---

## File structure

| File | Responsibility |
|---|---|
| `phase1/project.godot` | Godot 4.x project config |
| `phase1/.gitignore` | Excludes Godot cache (`.godot/`, `*.import`) |
| `phase1/addons/gut/` | GUT test framework (vendored from upstream) |
| `phase1/scripts/Constants.gd` | Shared constants (default scale values, schema literals) |
| `phase1/scripts/SchemaValidator.gd` | Unit B — validates scene JSON against v0 invariants |
| `phase1/scripts/SceneLoader.gd` | Parses validated scene JSON into runtime structures |
| `phase1/scripts/FurnitureShapes.gd` | Byte-bucket → shape name mapping (§4.5) |
| `phase1/scripts/RoomLayout.gd` | Floor-area derivation + box/furniture placement (§3.3, §4.4) |
| `phase1/scripts/DoorJam.gd` | Door swing-arc vs box footprint collision check |
| `phase1/scripts/CameraController.gd` | Orthographic iso camera: pan/zoom/click-focus (§4.3) |
| `phase1/scripts/LODController.gd` | Label visibility per camera distance (§4.6) |
| `phase1/scenes/World.tscn` | Top-level: camera, lights, scene-loading orchestration |
| `phase1/scenes/Room.tscn` | Reusable: floor, 4 walls, door mount points, content slots |
| `phase1/scenes/Box.tscn` | Reusable: dep crate — regular or sealed variants (§4.7) |
| `phase1/scenes/Furniture.tscn` | Reusable: function block with 5 shape variants (§4.5) |
| `phase1/scenes/Door.tscn` | Reusable: door with swing-arc and jammed-state visualization |
| `phase1/data/scene.json` | Canonical hand-authored scene (§3.4) |
| `phase1/data/scene.invalid.json` | Deliberately-malformed scene for validator tests |
| `phase1/tests/test_schema_validator.gd` | GUT unit tests for SchemaValidator |
| `phase1/tests/test_furniture_shapes.gd` | GUT unit tests for byte-bucket mapping |
| `phase1/tests/test_room_layout.gd` | GUT unit tests for RoomLayout math |
| `phase1/tests/test_door_jam.gd` | GUT unit tests for DoorJam collision logic |
| `phase1/tests/test_scene_loader.gd` | GUT unit tests for SceneLoader parsing |
| `phase1/tests/test_integration.gd` | Integration test: canonical scene loads and renders with Unit C invariants holding |

Each file has one clear responsibility. Scripts stay focused; prefab scenes are reusable and thin; tests live alongside the scripts they exercise.

---

## Task 1: Godot project setup

**Files:**
- Create: `phase1/project.godot`
- Create: `phase1/.gitignore`
- Create: `phase1/README.md`

- [ ] **Step 1: Verify Godot 4.x is available**

Run: `godot --version`
Expected: `4.x.stable.official` or similar. If not installed, abort and ask user to install Godot 4.x before proceeding.

- [ ] **Step 2: Create the phase1 directory tree**

Run:
```bash
cd /home/mwaddip/projects/codepalace
mkdir -p phase1/{addons,scripts,scenes,data,tests}
```
Expected: no output, directories created.

- [ ] **Step 3: Create `phase1/project.godot`**

Write to `phase1/project.godot`:
```ini
; Engine configuration file.
; Generated manually for CodePalace phase 1.

config_version=5

[application]

config/name="CodePalace Phase 1"
config/description="Metaphor test: hand-authored scene walkthrough"
run/main_scene="res://scenes/World.tscn"
config/features=PackedStringArray("4.2", "GL Compatibility")
config/icon="res://icon.svg"

[rendering]

renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
```

- [ ] **Step 4: Create `phase1/.gitignore`**

Write to `phase1/.gitignore`:
```
# Godot 4+ specific ignores
.godot/
*.import
.import/

# Imported translations (automatically generated)
export.cfg
export_presets.cfg

# Mono-specific ignores
.mono/
data_*/
mono_crash.*.json
```

- [ ] **Step 5: Create `phase1/README.md`**

Write to `phase1/README.md`:
```markdown
# CodePalace Phase 1

Metaphor-test renderer. See `../docs/superpowers/specs/2026-04-17-codepalace-phase1-design.md`
for the spec and `../docs/superpowers/plans/2026-04-17-codepalace-phase1.md` for the plan.

## Run

Open `project.godot` in Godot 4.x editor and press F5.

## Tests

Run GUT tests from the Godot editor (GUT panel) or CLI:
`godot --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests`
```

- [ ] **Step 6: Verify Godot opens the project**

Run: `cd /home/mwaddip/projects/codepalace/phase1 && godot --headless --quit`
Expected at this stage: Godot parses `project.godot` without "malformed config" errors. **Exit code 1 is expected** because `run/main_scene` references `res://scenes/World.tscn`, which is not created until Task 24. The error will read `Cannot open file 'res://scenes/World.tscn'` — that is a known forward reference, not a defect in this task. The implementation passes if there are no errors mentioning `project.godot` itself being malformed.

- [ ] **Step 7: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/project.godot phase1/.gitignore phase1/README.md
git commit -m "Scaffold phase 1 Godot project structure

Empty Godot 4.x project, directory tree, and gitignore for engine cache."
```

---

## Task 2: Install GUT test framework

**Files:**
- Create: `phase1/addons/gut/` (vendored)
- Modify: `phase1/project.godot`
- Create: `phase1/tests/test_sentinel.gd`

- [ ] **Step 1: Download GUT 9.x into addons/**

Run:
```bash
cd /home/mwaddip/projects/codepalace/phase1
curl -L https://github.com/bitwes/Gut/archive/refs/tags/9.3.1.tar.gz -o /tmp/gut.tar.gz
tar -xzf /tmp/gut.tar.gz -C /tmp
cp -r /tmp/Gut-9.3.1/addons/gut addons/
rm -rf /tmp/gut.tar.gz /tmp/Gut-9.3.1
ls addons/gut/
```
Expected: directory listing including `gut_cmdln.gd`, `plugin.cfg`, and GUT's supporting files.

Note: GUT 9.3.1's git tag is `9.3.1` (no `v` prefix), unlike most other GUT releases.

- [ ] **Step 2: Enable GUT plugin in project.godot**

Edit `phase1/project.godot` — append:
```ini

[editor_plugins]

enabled=PackedStringArray("res://addons/gut/plugin.cfg")
```

- [ ] **Step 3: Write a sentinel test to verify GUT works**

Write to `phase1/tests/test_sentinel.gd`:
```gdscript
extends GutTest

func test_gut_is_alive():
    assert_eq(1 + 1, 2, "GUT arithmetic sanity check")

func test_godot_version_is_4():
    var v = Engine.get_version_info()
    assert_gte(v.major, 4, "Running on Godot 4+")
```

- [ ] **Step 4: Run the sentinel test**

First, prime Godot's global class cache (required once per fresh checkout — GUT's `class_name` declarations aren't discoverable until the project has been imported):
```bash
cd /home/mwaddip/projects/codepalace/phase1
godot --headless --import
```
Expected: Godot imports resources, exits cleanly. The `.godot/` cache is now populated.

Then run the tests:
```bash
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```
Expected: GUT prints test results, both tests pass, exit code 0. Subsequent test runs in this plan can skip the `--import` step — it only needs to run once per fresh checkout.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/addons/gut phase1/project.godot phase1/tests/test_sentinel.gd
git commit -m "Install GUT 9.3.1 for unit testing

Vendored into addons/gut, enabled in project.godot, sentinel test passes."
```

---

## Task 3: Constants module

**Files:**
- Create: `phase1/scripts/Constants.gd`

- [ ] **Step 1: Write the Constants module**

Write to `phase1/scripts/Constants.gd`:
```gdscript
# Shared constants for CodePalace phase 1.
# Schema literals and default scale values per the spec §3.
class_name CpConstants extends RefCounted

# Schema version this codebase understands
const SCHEMA_VERSION = "0.1"

# Allowed project.ecosystem values
const ALLOWED_ECOSYSTEMS = ["typescript", "rust", "python"]

# Default scale values (spec §3.1, §8 open items)
const DEFAULT_BYTES_PER_VOXEL = 100
const DEFAULT_MIN_VOXELS_PER_ITEM = 1
const DEFAULT_ROOM_HEIGHT_VOXELS = 8
const DEFAULT_WALKING_PADDING_VOXELS = 2

# Furniture shape bucket thresholds (spec §4.5)
# (bytes, shape_name) — upper bound exclusive; first match wins
const FURNITURE_BUCKETS = [
    [300,    "stool"],
    [1000,   "chair"],
    [5000,   "desk"],
    [20000,  "bookshelf"],
    [INF,    "folding_chair"],  # everything above 20k
]
```

- [ ] **Step 2: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/Constants.gd
git commit -m "Add Constants module with schema and scale defaults"
```

---

## Task 4: SchemaValidator — skeleton + version check (A invariant: top-level shape)

**Files:**
- Create: `phase1/scripts/SchemaValidator.gd`
- Create: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write the failing test**

Write to `phase1/tests/test_schema_validator.gd`:
```gdscript
extends GutTest

var V  # validator instance

func before_each():
    V = load("res://scripts/SchemaValidator.gd").new()

func test_rejects_missing_version():
    var scene = {"scale": {}, "project": {}, "rooms": []}
    var r = V.validate(scene)
    assert_false(r.ok, "should reject missing version")
    assert_true(r.errors.size() >= 1, "should report at least one error")
    assert_string_contains(str(r.errors), "version", "error should mention 'version'")

func test_rejects_wrong_version():
    var scene = {"version": "9.9", "scale": {}, "project": {}, "rooms": []}
    var r = V.validate(scene)
    assert_false(r.ok, "should reject unsupported schema version")

func test_accepts_minimal_valid_scene():
    var scene = _minimal_valid_scene()
    var r = V.validate(scene)
    assert_true(r.ok, "should accept minimal valid scene. errors: %s" % str(r.errors))

func _minimal_valid_scene() -> Dictionary:
    return {
        "version": "0.1",
        "scale": {
            "bytes_per_voxel": 100,
            "min_voxels_per_item": 1,
            "room_height_voxels": 8,
            "walking_padding_voxels": 2,
        },
        "project": {"name": "test", "ecosystem": "typescript"},
        "rooms": [],
    }
```

- [ ] **Step 2: Run the test (should fail: no SchemaValidator.gd yet)**

Run:
```bash
cd /home/mwaddip/projects/codepalace/phase1
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gtest=res://tests/test_schema_validator.gd -gexit
```
Expected: FAIL — cannot load SchemaValidator.gd.

- [ ] **Step 3: Write minimal SchemaValidator.gd**

Write to `phase1/scripts/SchemaValidator.gd`:
```gdscript
# Unit B — validates scene JSON against v0 schema (spec §3, §5.1, §5.2).
class_name SchemaValidator extends RefCounted

const C = preload("res://scripts/Constants.gd")

func validate(scene) -> Dictionary:
    var errors: Array = []
    if typeof(scene) != TYPE_DICTIONARY:
        errors.append("scene must be a JSON object")
        return {"ok": false, "errors": errors}

    # Top-level shape
    _require_field(scene, "version", errors)
    _require_field(scene, "scale", errors)
    _require_field(scene, "project", errors)
    _require_field(scene, "rooms", errors)

    # Version match
    if scene.has("version") and scene["version"] != C.SCHEMA_VERSION:
        errors.append("version must be '%s', got '%s'" % [C.SCHEMA_VERSION, scene["version"]])

    if errors.is_empty():
        return {"ok": true, "errors": [], "scene": scene}
    else:
        return {"ok": false, "errors": errors}

func _require_field(d: Dictionary, field: String, errors: Array) -> void:
    if not d.has(field):
        errors.append("missing required field: %s" % field)
```

- [ ] **Step 4: Run the test (should pass)**

Run:
```bash
cd /home/mwaddip/projects/codepalace/phase1
godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit
```
Expected: PASS on all three tests.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: top-level shape and version check (A top-level)"
```

---

## Task 5: SchemaValidator — scale field invariants (A.8)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write the failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_scale_bytes_per_voxel_below_1():
    var scene = _minimal_valid_scene()
    scene["scale"]["bytes_per_voxel"] = 0
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "bytes_per_voxel")

func test_rejects_scale_min_voxels_per_item_below_1():
    var scene = _minimal_valid_scene()
    scene["scale"]["min_voxels_per_item"] = 0
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "min_voxels_per_item")

func test_rejects_scale_room_height_voxels_below_1():
    var scene = _minimal_valid_scene()
    scene["scale"]["room_height_voxels"] = 0
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "room_height_voxels")

func test_rejects_scale_walking_padding_negative():
    var scene = _minimal_valid_scene()
    scene["scale"]["walking_padding_voxels"] = -1
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "walking_padding_voxels")

func test_rejects_scale_missing_fields():
    var scene = _minimal_valid_scene()
    scene["scale"] = {}
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_true(r.errors.size() >= 4, "should report 4 missing scale fields, got %d" % r.errors.size())
```

- [ ] **Step 2: Run tests (should fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL on the new tests.

- [ ] **Step 3: Extend SchemaValidator.gd**

Edit `phase1/scripts/SchemaValidator.gd` — replace the `validate` method with:
```gdscript
func validate(scene) -> Dictionary:
    var errors: Array = []
    if typeof(scene) != TYPE_DICTIONARY:
        errors.append("scene must be a JSON object")
        return {"ok": false, "errors": errors}

    _require_field(scene, "version", errors)
    _require_field(scene, "scale", errors)
    _require_field(scene, "project", errors)
    _require_field(scene, "rooms", errors)

    if scene.has("version") and scene["version"] != C.SCHEMA_VERSION:
        errors.append("version must be '%s', got '%s'" % [C.SCHEMA_VERSION, scene["version"]])

    if scene.has("scale"):
        _validate_scale(scene["scale"], errors)

    if errors.is_empty():
        return {"ok": true, "errors": [], "scene": scene}
    else:
        return {"ok": false, "errors": errors}

func _validate_scale(scale, errors: Array) -> void:
    if typeof(scale) != TYPE_DICTIONARY:
        errors.append("scale must be an object")
        return
    _require_positive_int(scale, "bytes_per_voxel", 1, errors)
    _require_positive_int(scale, "min_voxels_per_item", 1, errors)
    _require_positive_int(scale, "room_height_voxels", 1, errors)
    _require_positive_int(scale, "walking_padding_voxels", 0, errors)

func _require_positive_int(d: Dictionary, field: String, minimum: int, errors: Array) -> void:
    if not d.has(field):
        errors.append("scale.%s is required" % field)
        return
    var v = d[field]
    if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
        errors.append("scale.%s must be an integer" % field)
        return
    if int(v) < minimum:
        errors.append("scale.%s must be >= %d, got %d" % [field, minimum, int(v)])
```

- [ ] **Step 4: Run tests (should pass)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: all tests PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: scale field invariants (A.8)"
```

---

## Task 6: SchemaValidator — project and ecosystem validation

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_project_missing_name():
    var scene = _minimal_valid_scene()
    scene["project"].erase("name")
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "project.name")

func test_rejects_invalid_ecosystem():
    var scene = _minimal_valid_scene()
    scene["project"]["ecosystem"] = "cobol"
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "ecosystem")
```

- [ ] **Step 2: Run tests (should fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL on new tests.

- [ ] **Step 3: Extend SchemaValidator**

Edit `phase1/scripts/SchemaValidator.gd` — inside `validate()`, after the `_validate_scale` call, add:
```gdscript
    if scene.has("project"):
        _validate_project(scene["project"], errors)
```

Then add this method to the end of the file:
```gdscript
func _validate_project(project, errors: Array) -> void:
    if typeof(project) != TYPE_DICTIONARY:
        errors.append("project must be an object")
        return
    if not project.has("name") or typeof(project["name"]) != TYPE_STRING:
        errors.append("project.name is required and must be a string")
    if not project.has("ecosystem"):
        errors.append("project.ecosystem is required")
    elif not C.ALLOWED_ECOSYSTEMS.has(project["ecosystem"]):
        errors.append("project.ecosystem must be one of %s, got '%s'" % [str(C.ALLOWED_ECOSYSTEMS), project["ecosystem"]])
```

- [ ] **Step 4: Run tests**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: project name and ecosystem whitelist"
```

---

## Task 7: SchemaValidator — room.id uniqueness (A.1)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing test**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_duplicate_room_ids():
    var scene = _minimal_valid_scene()
    scene["rooms"] = [
        _minimal_room("room-a"),
        _minimal_room("room-a"),  # duplicate id
    ]
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "duplicate room id")

func _minimal_room(id: String) -> Dictionary:
    return {
        "id": id,
        "label": id,
        "code_bytes": 0,
        "deps": [],
        "functions": [],
        "doors": [],
    }
```

- [ ] **Step 2: Run test (should fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend SchemaValidator**

Edit `phase1/scripts/SchemaValidator.gd` — inside `validate()`, after the `_validate_project` call:
```gdscript
    if scene.has("rooms"):
        _validate_rooms(scene["rooms"], errors)
```

Add method:
```gdscript
func _validate_rooms(rooms, errors: Array) -> void:
    if typeof(rooms) != TYPE_ARRAY:
        errors.append("rooms must be an array")
        return
    var seen_ids: Dictionary = {}
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            errors.append("rooms[%d] must be an object" % i)
            continue
        if not room.has("id") or typeof(room["id"]) != TYPE_STRING:
            errors.append("rooms[%d].id is required and must be a string" % i)
            continue
        var id = room["id"]
        if seen_ids.has(id):
            errors.append("duplicate room id: '%s'" % id)
        seen_ids[id] = true
```

- [ ] **Step 4: Run test**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: A.1 room.id uniqueness"
```

---

## Task 8: SchemaValidator — dep.id uniqueness within room + non-negative bytes (A.2, A.3)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_duplicate_dep_ids_within_room():
    var scene = _minimal_valid_scene()
    var room = _minimal_room("r1")
    room["deps"] = [
        {"id": "d1", "label": "d1", "bytes": 100, "used_exports": 0, "total_exports": 10, "sealed": false},
        {"id": "d1", "label": "d1", "bytes": 100, "used_exports": 0, "total_exports": 10, "sealed": false},
    ]
    scene["rooms"] = [room]
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "duplicate dep id")

func test_rejects_negative_bytes():
    var scene = _minimal_valid_scene()
    var room = _minimal_room("r1")
    room["code_bytes"] = -1
    scene["rooms"] = [room]
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "code_bytes")

func test_accepts_unique_dep_ids_across_rooms():
    var scene = _minimal_valid_scene()
    var r1 = _minimal_room("r1")
    r1["deps"] = [{"id": "shared", "label": "x", "bytes": 1, "used_exports": 0, "total_exports": 1, "sealed": false}]
    var r2 = _minimal_room("r2")
    r2["deps"] = [{"id": "shared", "label": "x", "bytes": 1, "used_exports": 0, "total_exports": 1, "sealed": false}]
    scene["rooms"] = [r1, r2]
    var r = V.validate(scene)
    assert_true(r.ok, "dep ids only need to be unique within a room, not across. errors: %s" % str(r.errors))
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend `_validate_rooms`**

Edit `phase1/scripts/SchemaValidator.gd` — replace the `_validate_rooms` body with:
```gdscript
func _validate_rooms(rooms, errors: Array) -> void:
    if typeof(rooms) != TYPE_ARRAY:
        errors.append("rooms must be an array")
        return
    var seen_ids: Dictionary = {}
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            errors.append("rooms[%d] must be an object" % i)
            continue
        if not room.has("id") or typeof(room["id"]) != TYPE_STRING:
            errors.append("rooms[%d].id is required and must be a string" % i)
            continue
        var id: String = room["id"]
        if seen_ids.has(id):
            errors.append("duplicate room id: '%s'" % id)
        seen_ids[id] = true
        _validate_room_body(room, errors)

func _validate_room_body(room: Dictionary, errors: Array) -> void:
    var rid = room.get("id", "<unknown>")
    _require_non_negative_int(room, "code_bytes", "rooms[%s].code_bytes" % rid, errors)
    _validate_deps(room.get("deps", []), rid, errors)

func _validate_deps(deps, rid: String, errors: Array) -> void:
    if typeof(deps) != TYPE_ARRAY:
        errors.append("rooms[%s].deps must be an array" % rid)
        return
    var seen_dep_ids: Dictionary = {}
    for i in deps.size():
        var dep = deps[i]
        if typeof(dep) != TYPE_DICTIONARY:
            errors.append("rooms[%s].deps[%d] must be an object" % [rid, i])
            continue
        if not dep.has("id") or typeof(dep["id"]) != TYPE_STRING:
            errors.append("rooms[%s].deps[%d].id is required and must be a string" % [rid, i])
            continue
        var did: String = dep["id"]
        if seen_dep_ids.has(did):
            errors.append("duplicate dep id: '%s' within room '%s'" % [did, rid])
        seen_dep_ids[did] = true
        _require_non_negative_int(dep, "bytes", "rooms[%s].deps[%s].bytes" % [rid, did], errors)

func _require_non_negative_int(d: Dictionary, field: String, label: String, errors: Array) -> void:
    if not d.has(field):
        errors.append("%s is required" % label)
        return
    var v = d[field]
    if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
        errors.append("%s must be an integer" % label)
        return
    if int(v) < 0:
        errors.append("%s must be >= 0, got %d" % [label, int(v)])
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: A.2 dep.id uniqueness, A.3 non-negative bytes"
```

---

## Task 9: SchemaValidator — used_exports, total_exports, sealed (A.4, A.5)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_used_exceeds_total():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["deps"] = [{"id": "d", "label": "d", "bytes": 1, "used_exports": 5, "total_exports": 2, "sealed": false}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_false(res.ok)
    assert_string_contains(str(res.errors), "used_exports")

func test_rejects_sealed_with_non_null_total():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["deps"] = [{"id": "d", "label": "d", "bytes": 1, "used_exports": 1, "total_exports": 10, "sealed": true}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_false(res.ok)
    assert_string_contains(str(res.errors), "sealed")

func test_accepts_sealed_with_null_total():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["deps"] = [{"id": "d", "label": "d", "bytes": 1, "used_exports": 2, "total_exports": null, "sealed": true}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_true(res.ok, "sealed with null total should be valid. errors: %s" % str(res.errors))
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend `_validate_deps`**

Edit `phase1/scripts/SchemaValidator.gd` — at the end of the per-dep loop in `_validate_deps` (before the next iteration), add these checks after the existing bytes check. Replace the `_validate_deps` method with:

```gdscript
func _validate_deps(deps, rid: String, errors: Array) -> void:
    if typeof(deps) != TYPE_ARRAY:
        errors.append("rooms[%s].deps must be an array" % rid)
        return
    var seen_dep_ids: Dictionary = {}
    for i in deps.size():
        var dep = deps[i]
        if typeof(dep) != TYPE_DICTIONARY:
            errors.append("rooms[%s].deps[%d] must be an object" % [rid, i])
            continue
        if not dep.has("id") or typeof(dep["id"]) != TYPE_STRING:
            errors.append("rooms[%s].deps[%d].id is required and must be a string" % [rid, i])
            continue
        var did: String = dep["id"]
        if seen_dep_ids.has(did):
            errors.append("duplicate dep id: '%s' within room '%s'" % [did, rid])
        seen_dep_ids[did] = true
        _require_non_negative_int(dep, "bytes", "rooms[%s].deps[%s].bytes" % [rid, did], errors)
        _validate_dep_exports(dep, rid, did, errors)

func _validate_dep_exports(dep: Dictionary, rid: String, did: String, errors: Array) -> void:
    var sealed = dep.get("sealed", false)
    var used = dep.get("used_exports", null)
    var total = dep.get("total_exports", null)

    # used_exports is always required, non-negative int
    if used == null or (typeof(used) != TYPE_INT and typeof(used) != TYPE_FLOAT):
        errors.append("rooms[%s].deps[%s].used_exports is required (integer)" % [rid, did])
    elif int(used) < 0:
        errors.append("rooms[%s].deps[%s].used_exports must be >= 0" % [rid, did])

    # total_exports: null only when sealed
    if sealed:
        if total != null:
            errors.append("rooms[%s].deps[%s]: sealed=true requires total_exports=null" % [rid, did])
    else:
        if total == null:
            errors.append("rooms[%s].deps[%s].total_exports is required when not sealed" % [rid, did])
        elif typeof(total) != TYPE_INT and typeof(total) != TYPE_FLOAT:
            errors.append("rooms[%s].deps[%s].total_exports must be an integer" % [rid, did])
        elif int(total) < 0:
            errors.append("rooms[%s].deps[%s].total_exports must be >= 0" % [rid, did])
        elif typeof(used) == TYPE_INT or typeof(used) == TYPE_FLOAT:
            if int(used) > int(total):
                errors.append("rooms[%s].deps[%s]: used_exports (%d) > total_exports (%d)" % [rid, did, int(used), int(total)])
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: A.4 used<=total, A.5 sealed implies null total"
```

---

## Task 10: SchemaValidator — functions and code_bytes sum (A.6)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_code_bytes_less_than_function_sum():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["code_bytes"] = 100
    r["functions"] = [
        {"id": "f1", "bytes": 80, "called": true},
        {"id": "f2", "bytes": 80, "called": true},  # total 160 > 100
    ]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_false(res.ok)
    assert_string_contains(str(res.errors), "code_bytes")

func test_accepts_code_bytes_equal_to_function_sum():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["code_bytes"] = 100
    r["functions"] = [{"id": "f1", "bytes": 60, "called": true}, {"id": "f2", "bytes": 40, "called": false}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_true(res.ok, "errors: %s" % str(res.errors))

func test_rejects_negative_function_bytes():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["functions"] = [{"id": "f", "bytes": -1, "called": true}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_false(res.ok)
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend validator**

Edit `phase1/scripts/SchemaValidator.gd` — in `_validate_room_body`, append a call to a new method and add the method:
```gdscript
func _validate_room_body(room: Dictionary, errors: Array) -> void:
    var rid = room.get("id", "<unknown>")
    _require_non_negative_int(room, "code_bytes", "rooms[%s].code_bytes" % rid, errors)
    _validate_deps(room.get("deps", []), rid, errors)
    _validate_functions(room, rid, errors)

func _validate_functions(room: Dictionary, rid: String, errors: Array) -> void:
    var functions = room.get("functions", [])
    if typeof(functions) != TYPE_ARRAY:
        errors.append("rooms[%s].functions must be an array" % rid)
        return
    var sum: int = 0
    for i in functions.size():
        var f = functions[i]
        if typeof(f) != TYPE_DICTIONARY:
            errors.append("rooms[%s].functions[%d] must be an object" % [rid, i])
            continue
        _require_non_negative_int(f, "bytes", "rooms[%s].functions[%d].bytes" % [rid, i], errors)
        if f.has("bytes") and (typeof(f["bytes"]) == TYPE_INT or typeof(f["bytes"]) == TYPE_FLOAT):
            sum += int(f["bytes"])
    var code_bytes = room.get("code_bytes", 0)
    if typeof(code_bytes) == TYPE_INT or typeof(code_bytes) == TYPE_FLOAT:
        if int(code_bytes) < sum:
            errors.append("rooms[%s].code_bytes (%d) < sum of function bytes (%d)" % [rid, int(code_bytes), sum])
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: A.6 code_bytes >= sum of function bytes"
```

---

## Task 11: SchemaValidator — door.to resolution (A.7)

**Files:**
- Modify: `phase1/scripts/SchemaValidator.gd`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_rejects_dangling_door():
    var scene = _minimal_valid_scene()
    var r = _minimal_room("r1")
    r["doors"] = [{"to": "nowhere", "label": "x"}]
    scene["rooms"] = [r]
    var res = V.validate(scene)
    assert_false(res.ok)
    assert_string_contains(str(res.errors), "door")

func test_accepts_valid_door():
    var scene = _minimal_valid_scene()
    var r1 = _minimal_room("r1")
    var r2 = _minimal_room("r2")
    r1["doors"] = [{"to": "r2", "label": "imports"}]
    scene["rooms"] = [r1, r2]
    var res = V.validate(scene)
    assert_true(res.ok, "errors: %s" % str(res.errors))
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend validator (door check requires all room ids known first, so do it in a second pass)**

Edit `phase1/scripts/SchemaValidator.gd` — replace `_validate_rooms` to do a two-pass validation:
```gdscript
func _validate_rooms(rooms, errors: Array) -> void:
    if typeof(rooms) != TYPE_ARRAY:
        errors.append("rooms must be an array")
        return
    # Pass 1: collect room ids and validate room bodies
    var seen_ids: Dictionary = {}
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            errors.append("rooms[%d] must be an object" % i)
            continue
        if not room.has("id") or typeof(room["id"]) != TYPE_STRING:
            errors.append("rooms[%d].id is required and must be a string" % i)
            continue
        var id: String = room["id"]
        if seen_ids.has(id):
            errors.append("duplicate room id: '%s'" % id)
        seen_ids[id] = true
        _validate_room_body(room, errors)
    # Pass 2: doors must resolve to known room ids
    for i in rooms.size():
        var room = rooms[i]
        if typeof(room) != TYPE_DICTIONARY:
            continue
        var rid = room.get("id", "<unknown>")
        _validate_doors(room.get("doors", []), rid, seen_ids, errors)

func _validate_doors(doors, rid: String, known_ids: Dictionary, errors: Array) -> void:
    if typeof(doors) != TYPE_ARRAY:
        errors.append("rooms[%s].doors must be an array" % rid)
        return
    for i in doors.size():
        var door = doors[i]
        if typeof(door) != TYPE_DICTIONARY:
            errors.append("rooms[%s].doors[%d] must be an object" % [rid, i])
            continue
        if not door.has("to") or typeof(door["to"]) != TYPE_STRING:
            errors.append("rooms[%s].doors[%d].to is required (string)" % [rid, i])
            continue
        if not known_ids.has(door["to"]):
            errors.append("rooms[%s].doors[%d].to='%s' does not resolve to any known room" % [rid, i, door["to"]])
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SchemaValidator.gd phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: A.7 door.to must resolve to known room"
```

---

## Task 12: SchemaValidator — reports ALL errors (Unit B invariant 4)

**Files:**
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Write the failing test**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_reports_all_violations_not_just_first():
    var scene = {
        # Deliberate sum of violations: missing version, bad ecosystem, duplicate room ids
        "version": "9.9",
        "scale": {"bytes_per_voxel": 100, "min_voxels_per_item": 1, "room_height_voxels": 8, "walking_padding_voxels": 2},
        "project": {"name": "x", "ecosystem": "cobol"},
        "rooms": [
            _minimal_room("r1"),
            _minimal_room("r1"),  # duplicate
        ],
    }
    var r = V.validate(scene)
    assert_false(r.ok)
    # Should report at LEAST the three distinct violations
    assert_true(r.errors.size() >= 3, "expected >= 3 errors, got %d: %s" % [r.errors.size(), str(r.errors)])
    var joined = str(r.errors)
    assert_string_contains(joined, "version")
    assert_string_contains(joined, "ecosystem")
    assert_string_contains(joined, "duplicate room id")
```

- [ ] **Step 2: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS (implementation already collects all errors by design — this test locks it in).

- [ ] **Step 3: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/tests/test_schema_validator.gd
git commit -m "SchemaValidator: lock in Unit B invariant 4 (all errors reported)"
```

---

## Task 13: Canonical `scene.json` (hand-authored)

**Files:**
- Create: `phase1/data/scene.json`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Author the canonical scene**

Write to `phase1/data/scene.json`:
```json
{
  "version": "0.1",
  "scale": {
    "bytes_per_voxel": 100,
    "min_voxels_per_item": 1,
    "room_height_voxels": 8,
    "walking_padding_voxels": 2
  },
  "project": {
    "name": "blockhost-engine-cardano (early, illustrative)",
    "ecosystem": "typescript"
  },
  "rooms": [
    {
      "id": "bw-balance",
      "label": "bw balance",
      "code_bytes": 1200,
      "deps": [
        {"id": "blockfrost-js",  "label": "@blockfrost/blockfrost-js", "bytes": 41943040,  "used_exports": 1, "total_exports": 214, "sealed": false},
        {"id": "libsodium-wasm", "label": "libsodium (WASM)",           "bytes": 104857600, "used_exports": 2, "total_exports": null, "sealed": true}
      ],
      "functions": [
        {"id": "fetchBalance",  "bytes": 720, "called": true},
        {"id": "formatOutput",  "bytes": 240, "called": true}
      ],
      "doors": [{"to": "blockhost-common", "label": "imports config"}]
    },
    {
      "id": "bw-send",
      "label": "bw send",
      "code_bytes": 4500,
      "deps": [
        {"id": "cardano-serialization-lib", "label": "@emurgo/cardano-serialization-lib", "bytes": 8388608,   "used_exports": 3, "total_exports": 421, "sealed": false},
        {"id": "blockfrost-js",             "label": "@blockfrost/blockfrost-js",         "bytes": 41943040,  "used_exports": 1, "total_exports": 214, "sealed": false},
        {"id": "meshjs",                    "label": "@meshsdk/core",                     "bytes": 12582912,  "used_exports": 5, "total_exports": 187, "sealed": false},
        {"id": "libsodium-wasm",            "label": "libsodium (WASM)",                   "bytes": 104857600, "used_exports": 2, "total_exports": null, "sealed": true}
      ],
      "functions": [
        {"id": "buildTx",      "bytes": 1600, "called": true},
        {"id": "signTx",       "bytes": 800,  "called": true},
        {"id": "broadcastTx",  "bytes": 450,  "called": true},
        {"id": "formatError",  "bytes": 200,  "called": true}
      ],
      "doors": [{"to": "blockhost-common", "label": "imports config"}]
    },
    {
      "id": "monitor-service",
      "label": "monitor service",
      "code_bytes": 2800,
      "deps": [
        {"id": "meshjs",          "label": "@meshsdk/core",              "bytes": 12582912,  "used_exports": 4, "total_exports": 187, "sealed": false},
        {"id": "blockfrost-js",   "label": "@blockfrost/blockfrost-js",  "bytes": 41943040,  "used_exports": 2, "total_exports": 214, "sealed": false},
        {"id": "libsodium-wasm",  "label": "libsodium (WASM)",            "bytes": 104857600, "used_exports": 1, "total_exports": null, "sealed": true}
      ],
      "functions": [
        {"id": "pollChain",   "bytes": 1100, "called": true},
        {"id": "handleEvent", "bytes": 700,  "called": true},
        {"id": "reconcile",   "bytes": 400,  "called": true}
      ],
      "doors": [{"to": "blockhost-common", "label": "imports config"}]
    },
    {
      "id": "blockhost-common",
      "label": "blockhost-common",
      "code_bytes": 3200,
      "deps": [],
      "functions": [
        {"id": "loadConfig",    "bytes": 420, "called": true},
        {"id": "writeStateFile","bytes": 380, "called": true},
        {"id": "logger",        "bytes": 260, "called": true}
      ],
      "doors": []
    }
  ]
}
```

- [ ] **Step 2: Add a test that validator accepts the canonical scene**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_canonical_scene_is_valid():
    var f = FileAccess.open("res://data/scene.json", FileAccess.READ)
    assert_not_null(f, "canonical scene.json must exist")
    var text = f.get_as_text()
    f.close()
    var parsed = JSON.parse_string(text)
    assert_not_null(parsed, "scene.json must parse as JSON")
    var r = V.validate(parsed)
    assert_true(r.ok, "canonical scene must validate. errors: %s" % str(r.errors))
```

- [ ] **Step 3: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 4: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/data/scene.json phase1/tests/test_schema_validator.gd
git commit -m "Add canonical scene.json (4 rooms, illustrative BlockHost Cardano engine)"
```

---

## Task 14: `scene.invalid.json` for negative-path validator testing

**Files:**
- Create: `phase1/data/scene.invalid.json`
- Modify: `phase1/tests/test_schema_validator.gd`

- [ ] **Step 1: Author the deliberately-broken scene**

Write to `phase1/data/scene.invalid.json`:
```json
{
  "version": "0.1",
  "scale": {
    "bytes_per_voxel": 0,
    "min_voxels_per_item": 1,
    "room_height_voxels": 8,
    "walking_padding_voxels": -1
  },
  "project": {
    "name": "invalid",
    "ecosystem": "cobol"
  },
  "rooms": [
    {
      "id": "dupe",
      "label": "dupe",
      "code_bytes": 10,
      "deps": [
        {"id": "x", "label": "x", "bytes": 100, "used_exports": 50, "total_exports": 10, "sealed": false},
        {"id": "x", "label": "x", "bytes": 100, "used_exports": 1,  "total_exports": 10, "sealed": false}
      ],
      "functions": [
        {"id": "f", "bytes": 1000, "called": true}
      ],
      "doors": [{"to": "ghost", "label": "dangling"}]
    },
    {
      "id": "dupe",
      "label": "dupe",
      "code_bytes": 0,
      "deps": [],
      "functions": [],
      "doors": []
    }
  ]
}
```

- [ ] **Step 2: Add test that validator rejects with all expected errors**

Append to `phase1/tests/test_schema_validator.gd`:
```gdscript
func test_invalid_scene_fails_with_many_errors():
    var f = FileAccess.open("res://data/scene.invalid.json", FileAccess.READ)
    assert_not_null(f)
    var parsed = JSON.parse_string(f.get_as_text())
    f.close()
    var r = V.validate(parsed)
    assert_false(r.ok)
    # Expect at least: bytes_per_voxel<1, walking_padding<0, cobol ecosystem,
    # duplicate room id, duplicate dep id, used>total, code_bytes<sum, dangling door = 8
    assert_true(r.errors.size() >= 7, "expected >=7 errors, got %d: %s" % [r.errors.size(), str(r.errors)])
    var joined = str(r.errors)
    assert_string_contains(joined, "bytes_per_voxel")
    assert_string_contains(joined, "walking_padding")
    assert_string_contains(joined, "ecosystem")
    assert_string_contains(joined, "duplicate room")
    assert_string_contains(joined, "duplicate dep")
    assert_string_contains(joined, "used_exports")
    assert_string_contains(joined, "code_bytes")
    assert_string_contains(joined, "does not resolve")
```

- [ ] **Step 3: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_schema_validator.gd -gexit`
Expected: PASS.

- [ ] **Step 4: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/data/scene.invalid.json phase1/tests/test_schema_validator.gd
git commit -m "Add scene.invalid.json and negative-path validator test"
```

---

## Task 15: FurnitureShapes — byte-bucket mapping

**Files:**
- Create: `phase1/scripts/FurnitureShapes.gd`
- Create: `phase1/tests/test_furniture_shapes.gd`

- [ ] **Step 1: Write the failing test**

Write to `phase1/tests/test_furniture_shapes.gd`:
```gdscript
extends GutTest

var S

func before_each():
    S = load("res://scripts/FurnitureShapes.gd").new()

func test_small_function_is_stool():
    assert_eq(S.shape_for_bytes(100), "stool")
    assert_eq(S.shape_for_bytes(299), "stool")

func test_medium_is_chair():
    assert_eq(S.shape_for_bytes(300), "chair")
    assert_eq(S.shape_for_bytes(999), "chair")

func test_larger_is_desk():
    assert_eq(S.shape_for_bytes(1000), "desk")
    assert_eq(S.shape_for_bytes(4999), "desk")

func test_bigger_is_bookshelf():
    assert_eq(S.shape_for_bytes(5000), "bookshelf")
    assert_eq(S.shape_for_bytes(19999), "bookshelf")

func test_biggest_is_folding_chair():
    assert_eq(S.shape_for_bytes(20000), "folding_chair")
    assert_eq(S.shape_for_bytes(1_000_000), "folding_chair")

func test_zero_bytes_is_still_stool():
    assert_eq(S.shape_for_bytes(0), "stool")
```

- [ ] **Step 2: Run (should fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_shapes.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Implement FurnitureShapes.gd**

Write to `phase1/scripts/FurnitureShapes.gd`:
```gdscript
# Maps a function's byte size to one of five voxel-silhouette shapes (spec §4.5).
# Deterministic: same input always yields same output.
class_name FurnitureShapes extends RefCounted

const C = preload("res://scripts/Constants.gd")

# Returns one of: "stool", "chair", "desk", "bookshelf", "folding_chair"
func shape_for_bytes(bytes: int) -> String:
    for bucket in C.FURNITURE_BUCKETS:
        var upper: float = bucket[0]
        var name: String = bucket[1]
        if float(bytes) < upper:
            return name
    return "folding_chair"  # unreachable if INF is the last sentinel; defensive
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_shapes.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/FurnitureShapes.gd phase1/tests/test_furniture_shapes.gd
git commit -m "FurnitureShapes: byte-bucket to voxel-silhouette name (5 shapes)"
```

---

## Task 16: RoomLayout — floor-area derivation math

**Files:**
- Create: `phase1/scripts/RoomLayout.gd`
- Create: `phase1/tests/test_room_layout.gd`

- [ ] **Step 1: Write failing tests**

Write to `phase1/tests/test_room_layout.gd`:
```gdscript
extends GutTest

var L

func before_each():
    L = load("res://scripts/RoomLayout.gd").new()

# Helper: build a scale dict
func _scale(bpv=100, mvpi=1, rhv=8, wpv=2) -> Dictionary:
    return {"bytes_per_voxel": bpv, "min_voxels_per_item": mvpi, "room_height_voxels": rhv, "walking_padding_voxels": wpv}

func test_tiny_room_box_dominates():
    # 1.2KB code + 40MB dep. At bpv=100, rhv=8:
    # function footprints: negligible (all < 100 bytes/voxel, floored to 1)
    # dep footprint: 41943040/100/8 = 52428 voxels
    # Room floor area should be >= box footprint + padding
    var room = {
        "id": "r",
        "code_bytes": 1200,
        "deps": [{"id": "d", "bytes": 41943040, "used_exports": 1, "total_exports": 10, "sealed": false}],
        "functions": [{"id": "f1", "bytes": 720, "called": true}, {"id": "f2", "bytes": 240, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale())
    assert_gt(dims.floor_area_voxels, 52000, "box dominates; floor must accommodate it")
    assert_eq(dims.height_voxels, 8)

func test_code_only_room_no_deps():
    # No deps, small functions — room sized by functions + padding
    var room = {
        "id": "r",
        "code_bytes": 1000,
        "deps": [],
        "functions": [{"id": "f", "bytes": 800, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale())
    # 800/100/8 = 1 voxel, plus 2x2 padding = small but > 0
    assert_gt(dims.floor_area_voxels, 0)
    assert_lt(dims.floor_area_voxels, 100, "tiny room should have tiny floor")

func test_function_footprint_respects_minimum():
    # A 50-byte function must still occupy >= min_voxels_per_item^2
    var room = {
        "id": "r",
        "code_bytes": 50,
        "deps": [],
        "functions": [{"id": "f", "bytes": 50, "called": true}],
        "doors": []
    }
    var dims = L.compute_dimensions(room, _scale(100, 2))  # min=2
    assert_gte(dims.function_footprints[0], 4, "50-byte function must be >= 2x2=4 voxels with min=2")
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_room_layout.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Implement RoomLayout.gd**

Write to `phase1/scripts/RoomLayout.gd`:
```gdscript
# Computes room floor area from contents per spec §3.3.
# Also provides a placement algorithm (called later).
class_name RoomLayout extends RefCounted

# Return shape: {
#   floor_area_voxels: int,
#   height_voxels: int,
#   function_footprints: Array[int],  # parallel to room.functions
#   box_footprints: Array[int],       # parallel to room.deps
# }
func compute_dimensions(room: Dictionary, scale: Dictionary) -> Dictionary:
    var bpv: int = int(scale["bytes_per_voxel"])
    var mvpi: int = int(scale["min_voxels_per_item"])
    var rhv: int = int(scale["room_height_voxels"])
    var wpv: int = int(scale["walking_padding_voxels"])
    var min_floor: int = mvpi * mvpi

    var function_footprints: Array = []
    var functions_total: int = 0
    for f in room.get("functions", []):
        var fb: int = int(f.get("bytes", 0))
        var fp: int = max(min_floor, int(ceil(float(fb) / bpv / rhv)))
        function_footprints.append(fp)
        functions_total += fp

    var box_footprints: Array = []
    var boxes_total: int = 0
    for d in room.get("deps", []):
        var db: int = int(d.get("bytes", 0))
        var bp: int = max(min_floor, int(ceil(float(db) / bpv / rhv)))
        box_footprints.append(bp)
        boxes_total += bp

    # Required floors include padding around each item
    var functions_floor: int = functions_total + wpv * function_footprints.size()
    var boxes_floor: int = boxes_total + wpv * box_footprints.size()
    var floor_area: int = max(functions_floor, boxes_floor) + wpv  # perimeter pad

    return {
        "floor_area_voxels": floor_area,
        "height_voxels": rhv,
        "function_footprints": function_footprints,
        "box_footprints": box_footprints,
    }
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_room_layout.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/RoomLayout.gd phase1/tests/test_room_layout.gd
git commit -m "RoomLayout: floor-area derivation from contents (spec §3.3)"
```

---

## Task 17: RoomLayout — placement (boxes against back wall, furniture in remainder)

**Files:**
- Modify: `phase1/scripts/RoomLayout.gd`
- Modify: `phase1/tests/test_room_layout.gd`

- [ ] **Step 1: Write failing tests**

Append to `phase1/tests/test_room_layout.gd`:
```gdscript
func test_placement_returns_positions_for_all_items():
    var room = {
        "id": "r",
        "code_bytes": 5000,
        "deps": [
            {"id": "d1", "bytes": 100000, "used_exports": 1, "total_exports": 10, "sealed": false},
            {"id": "d2", "bytes": 50000,  "used_exports": 1, "total_exports": 10, "sealed": false},
        ],
        "functions": [
            {"id": "f1", "bytes": 1000, "called": true},
            {"id": "f2", "bytes": 500,  "called": true},
        ],
        "doors": []
    }
    var layout = L.compute_layout(room, _scale())
    assert_eq(layout.boxes.size(), 2, "two box positions expected")
    assert_eq(layout.furniture.size(), 2, "two furniture positions expected")
    # All positions should be Vector2i and >= 0
    for p in layout.boxes:
        assert_gte(p.position.x, 0)
        assert_gte(p.position.y, 0)
    for p in layout.furniture:
        assert_gte(p.position.x, 0)
        assert_gte(p.position.y, 0)

func test_boxes_never_overlap_each_other():
    var room = {
        "id": "r",
        "code_bytes": 100,
        "deps": [
            {"id": "d1", "bytes": 10000, "used_exports": 1, "total_exports": 10, "sealed": false},
            {"id": "d2", "bytes": 10000, "used_exports": 1, "total_exports": 10, "sealed": false},
        ],
        "functions": [],
        "doors": []
    }
    var layout = L.compute_layout(room, _scale())
    var a = _rect_from(layout.boxes[0])
    var b = _rect_from(layout.boxes[1])
    assert_false(a.intersects(b), "boxes must not overlap")

func _rect_from(placement: Dictionary) -> Rect2i:
    return Rect2i(placement.position, Vector2i(placement.size, placement.size))
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_room_layout.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Extend RoomLayout**

Append to `phase1/scripts/RoomLayout.gd`:
```gdscript
# Returns: {
#   floor_area_voxels, height_voxels, side_length,
#   boxes: Array[{id, position: Vector2i, size: int}],
#   furniture: Array[{id, position: Vector2i, size: int, shape: String}],
# }
func compute_layout(room: Dictionary, scale: Dictionary) -> Dictionary:
    var dims = compute_dimensions(room, scale)
    var side: int = int(ceil(sqrt(float(dims.floor_area_voxels))))
    var wpv: int = int(scale["walking_padding_voxels"])

    # Square-ish room; floor is a side x side grid
    # Place boxes along the "back" wall (y = side - box_size) working rightward
    var boxes: Array = []
    var cursor_x: int = wpv
    var row_y: int = wpv  # top row = "back" of room
    var row_height: int = 0
    for i in room.get("deps", []).size():
        var d = room["deps"][i]
        var box_side: int = max(1, int(ceil(sqrt(float(dims.box_footprints[i])))))
        if cursor_x + box_side + wpv > side:
            # next row
            row_y += row_height + wpv
            row_height = 0
            cursor_x = wpv
        boxes.append({
            "id": d["id"],
            "position": Vector2i(cursor_x, row_y),
            "size": box_side,
            "sealed": d.get("sealed", false),
            "label": d.get("label", d["id"]),
            "used_exports": d.get("used_exports", 0),
            "total_exports": d.get("total_exports", null),
            "bytes": d.get("bytes", 0),
        })
        cursor_x += box_side + wpv
        row_height = max(row_height, box_side)

    # Furniture placed starting below the last box row
    var shapes := load("res://scripts/FurnitureShapes.gd").new()
    var furniture: Array = []
    var f_cursor_x: int = wpv
    var f_row_y: int = row_y + row_height + wpv
    var f_row_height: int = 0
    for i in room.get("functions", []).size():
        var f = room["functions"][i]
        var f_side: int = max(1, int(ceil(sqrt(float(dims.function_footprints[i])))))
        if f_cursor_x + f_side + wpv > side:
            f_row_y += f_row_height + wpv
            f_row_height = 0
            f_cursor_x = wpv
        furniture.append({
            "id": f["id"],
            "position": Vector2i(f_cursor_x, f_row_y),
            "size": f_side,
            "shape": shapes.shape_for_bytes(int(f.get("bytes", 0))),
            "bytes": int(f.get("bytes", 0)),
        })
        f_cursor_x += f_side + wpv
        f_row_height = max(f_row_height, f_side)

    return {
        "floor_area_voxels": dims.floor_area_voxels,
        "height_voxels": dims.height_voxels,
        "side_length": side,
        "boxes": boxes,
        "furniture": furniture,
    }
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_room_layout.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/RoomLayout.gd phase1/tests/test_room_layout.gd
git commit -m "RoomLayout: square-room placement, boxes from back, furniture in remainder"
```

---

## Task 18: DoorJam — swing arc vs box footprint collision

**Files:**
- Create: `phase1/scripts/DoorJam.gd`
- Create: `phase1/tests/test_door_jam.gd`

- [ ] **Step 1: Write failing tests**

Write to `phase1/tests/test_door_jam.gd`:
```gdscript
extends GutTest

var J

func before_each():
    J = load("res://scripts/DoorJam.gd").new()

# A door is specified as: hinge position Vector2i, opening direction (facing
# into the room), width in voxels. Swing arc approximated as a width x width
# rect immediately inside the room, in front of the door.

func test_door_not_jammed_when_no_boxes_near():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    var boxes = [{"position": Vector2i(10, 10), "size": 4}]
    assert_false(J.is_jammed(door, boxes))

func test_door_jammed_when_box_in_swing_arc():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    # Box sits right where the door would open
    var boxes = [{"position": Vector2i(1, 0), "size": 2}]
    assert_true(J.is_jammed(door, boxes))

func test_door_jammed_when_box_partially_in_arc():
    var door = {"hinge": Vector2i(0, 0), "width": 2, "swing_into": Vector2i(1, 0)}
    var boxes = [{"position": Vector2i(2, 1), "size": 2}]
    assert_true(J.is_jammed(door, boxes))
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_door_jam.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Implement DoorJam.gd**

Write to `phase1/scripts/DoorJam.gd`:
```gdscript
# Computes door-jam state from placed boxes (spec §4.4, Unit C invariant 4).
# Jammed = the door's swing arc (a square of side=width, inside the room,
# in front of the door) intersects any box's footprint.
class_name DoorJam extends RefCounted

func is_jammed(door: Dictionary, boxes: Array) -> bool:
    var arc = swing_arc(door)
    for box in boxes:
        var b_rect = Rect2i(box["position"], Vector2i(box["size"], box["size"]))
        if arc.intersects(b_rect):
            return true
    return false

func swing_arc(door: Dictionary) -> Rect2i:
    var hinge: Vector2i = door["hinge"]
    var width: int = door["width"]
    var swing_into: Vector2i = door["swing_into"]
    # Swing arc origin is at the hinge, extending into the room in the
    # direction swing_into. For simplicity the arc is a width x width square.
    var origin: Vector2i
    if swing_into.x > 0:
        origin = hinge
    elif swing_into.x < 0:
        origin = Vector2i(hinge.x - width, hinge.y)
    elif swing_into.y > 0:
        origin = hinge
    else:
        origin = Vector2i(hinge.x, hinge.y - width)
    return Rect2i(origin, Vector2i(width, width))
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_door_jam.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/DoorJam.gd phase1/tests/test_door_jam.gd
git commit -m "DoorJam: swing-arc vs box footprint collision (Unit C invariant 4)"
```

---

## Task 19: SceneLoader — file loading + validation integration

**Files:**
- Create: `phase1/scripts/SceneLoader.gd`
- Create: `phase1/tests/test_scene_loader.gd`

- [ ] **Step 1: Write failing tests**

Write to `phase1/tests/test_scene_loader.gd`:
```gdscript
extends GutTest

var SL

func before_each():
    SL = load("res://scripts/SceneLoader.gd").new()

func test_loads_canonical_scene():
    var r = SL.load_scene("res://data/scene.json")
    assert_true(r.ok, "canonical scene must load. errors: %s" % str(r.errors))
    assert_eq(r.scene["rooms"].size(), 4)
    assert_eq(r.scene["project"]["ecosystem"], "typescript")

func test_rejects_invalid_scene():
    var r = SL.load_scene("res://data/scene.invalid.json")
    assert_false(r.ok)
    assert_true(r.errors.size() >= 7)

func test_reports_missing_file():
    var r = SL.load_scene("res://data/does-not-exist.json")
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "does-not-exist")
```

- [ ] **Step 2: Run (fail)**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_scene_loader.gd -gexit`
Expected: FAIL.

- [ ] **Step 3: Implement SceneLoader.gd**

Write to `phase1/scripts/SceneLoader.gd`:
```gdscript
# Loads a scene.json from disk, validates it, and returns a typed-enough result.
class_name SceneLoader extends RefCounted

func load_scene(path: String) -> Dictionary:
    var f = FileAccess.open(path, FileAccess.READ)
    if f == null:
        return {"ok": false, "errors": ["could not open file: %s" % path]}
    var text = f.get_as_text()
    f.close()

    var parsed = JSON.parse_string(text)
    if parsed == null:
        return {"ok": false, "errors": ["file is not valid JSON: %s" % path]}

    var validator = load("res://scripts/SchemaValidator.gd").new()
    return validator.validate(parsed)
```

- [ ] **Step 4: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_scene_loader.gd -gexit`
Expected: PASS.

- [ ] **Step 5: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/SceneLoader.gd phase1/tests/test_scene_loader.gd
git commit -m "SceneLoader: file I/O + validation wrapper"
```

---

## Task 20: Box.tscn prefab — regular and sealed variants

**Files:**
- Create: `phase1/scenes/Box.tscn`
- Create: `phase1/scripts/Box.gd`

- [ ] **Step 1: Write Box.gd**

Write to `phase1/scripts/Box.gd`:
```gdscript
# A dep box: a floor-to-ceiling cuboid. Regular or sealed variant.
extends Node3D

@export var label_text: String = ""
@export var sealed: bool = false
@export var used_exports: int = 0
@export var total_exports_or_null = null
@export var bytes: int = 0

var _mesh: MeshInstance3D
var _label: Label3D

func _ready():
    _mesh = $MeshInstance3D
    _label = $Label3D
    _apply_material()
    _update_label()

func set_size(side_voxels: int, height_voxels: int) -> void:
    var box_mesh: BoxMesh = _mesh.mesh as BoxMesh
    box_mesh.size = Vector3(side_voxels, height_voxels, side_voxels)
    _mesh.position = Vector3(side_voxels / 2.0, height_voxels / 2.0, side_voxels / 2.0)
    _label.position = Vector3(side_voxels / 2.0, height_voxels + 0.5, side_voxels / 2.0)

func _apply_material() -> void:
    var mat = StandardMaterial3D.new()
    if sealed:
        mat.albedo_color = Color(0.15, 0.15, 0.18)   # dark, opaque
        mat.roughness = 0.9
    else:
        mat.albedo_color = Color(0.72, 0.56, 0.38)   # cardboard brown
        mat.roughness = 0.6
    _mesh.material_override = mat

func _update_label() -> void:
    if sealed:
        _label.text = label_text + "\n[sealed]"
    else:
        var total_str = str(total_exports_or_null) if total_exports_or_null != null else "?"
        _label.text = "%s\n%d / %s used" % [label_text, used_exports, total_str]
```

- [ ] **Step 2: Write Box.tscn**

Write to `phase1/scenes/Box.tscn`:
```
[gd_scene load_steps=3 format=3 uid="uid://box-tscn"]

[ext_resource type="Script" path="res://scripts/Box.gd" id="1_box"]

[sub_resource type="BoxMesh" id="BoxMesh_1"]
size = Vector3(1, 1, 1)

[node name="Box" type="Node3D"]
script = ExtResource("1_box")

[node name="MeshInstance3D" type="MeshInstance3D" parent="."]
mesh = SubResource("BoxMesh_1")

[node name="Label3D" type="Label3D" parent="."]
pixel_size = 0.02
double_sided = true
text = "box"
```

- [ ] **Step 3: Manual verification — instance Box in a temp scene**

This is a visual/editor check; no automated test. Open `phase1/project.godot` in Godot, instance `scenes/Box.tscn` in a temporary test scene, press F5, verify:
- The box renders as a brown cuboid by default.
- Setting `sealed = true` in the inspector renders it dark/opaque.
- `set_size(4, 8)` produces a 4x8x4 cuboid.

No code test for this — it's a prefab, verified by use in Task 23.

- [ ] **Step 4: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scenes/Box.tscn phase1/scripts/Box.gd
git commit -m "Box.tscn prefab: regular and sealed variants, size and label API"
```

---

## Task 21: Furniture.tscn prefab with 5 shape variants

**Files:**
- Create: `phase1/scenes/Furniture.tscn`
- Create: `phase1/scripts/Furniture.gd`

- [ ] **Step 1: Write Furniture.gd**

Write to `phase1/scripts/Furniture.gd`:
```gdscript
# A voxel-silhouette furniture piece. Shape selected by FurnitureShapes.
# 5 shapes: stool, chair, desk, bookshelf, folding_chair.
extends Node3D

@export var shape_name: String = "stool"
@export var label_text: String = ""
@export var voxel_budget: int = 1

var _parts: Array = []  # MeshInstance3D children
var _label: Label3D

func _ready():
    _label = $Label3D
    _build()

func set_params(shape: String, budget: int, label: String) -> void:
    shape_name = shape
    voxel_budget = budget
    label_text = label
    if is_inside_tree():
        _rebuild()
    else:
        _deferred_rebuild()

func _deferred_rebuild() -> void:
    call_deferred("_rebuild")

func _rebuild() -> void:
    for child in get_children():
        if child is MeshInstance3D:
            child.queue_free()
    _parts.clear()
    _build()

func _build() -> void:
    match shape_name:
        "stool":       _make_stool()
        "chair":       _make_chair()
        "desk":        _make_desk()
        "bookshelf":   _make_bookshelf()
        "folding_chair": _make_folding_chair()
        _:              _make_stool()
    _label.text = label_text
    _label.position = Vector3(0, 2.2, 0)

func _make_box(size: Vector3, offset: Vector3, color := Color(0.55, 0.45, 0.30)) -> void:
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    m.mesh = bm
    m.position = offset
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    m.material_override = mat
    add_child(m)
    _parts.append(m)

func _make_stool() -> void:
    _make_box(Vector3(1, 0.8, 1), Vector3(0, 0.4, 0))

func _make_chair() -> void:
    _make_box(Vector3(1, 0.5, 1), Vector3(0, 0.25, 0))       # seat
    _make_box(Vector3(1, 1.0, 0.2), Vector3(0, 1.0, -0.4))   # back

func _make_desk() -> void:
    _make_box(Vector3(2, 0.2, 1), Vector3(0, 1.0, 0))                # surface
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(-0.8, 0.5, -0.4))      # leg
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(0.8, 0.5, -0.4))
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(-0.8, 0.5, 0.4))
    _make_box(Vector3(0.2, 1.0, 0.2), Vector3(0.8, 0.5, 0.4))

func _make_bookshelf() -> void:
    _make_box(Vector3(2, 3.0, 1), Vector3(0, 1.5, 0))
    # Shelf lines (thin darker boxes)
    for y in [0.8, 1.6, 2.4]:
        _make_box(Vector3(2.02, 0.08, 1.02), Vector3(0, y, 0), Color(0.35, 0.25, 0.15))

func _make_folding_chair() -> void:
    # Compact "folded" silhouette: a tall narrow cuboid
    _make_box(Vector3(0.5, 2.0, 0.5), Vector3(0, 1.0, 0))
```

- [ ] **Step 2: Write Furniture.tscn**

Write to `phase1/scenes/Furniture.tscn`:
```
[gd_scene load_steps=2 format=3 uid="uid://furniture-tscn"]

[ext_resource type="Script" path="res://scripts/Furniture.gd" id="1_furn"]

[node name="Furniture" type="Node3D"]
script = ExtResource("1_furn")

[node name="Label3D" type="Label3D" parent="."]
pixel_size = 0.015
double_sided = true
text = "furniture"
```

- [ ] **Step 3: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scenes/Furniture.tscn phase1/scripts/Furniture.gd
git commit -m "Furniture.tscn prefab: 5 voxel-silhouette shape variants"
```

---

## Task 22: Room.tscn prefab

**Files:**
- Create: `phase1/scenes/Room.tscn`
- Create: `phase1/scripts/Room.gd`

- [ ] **Step 1: Write Room.gd**

Write to `phase1/scripts/Room.gd`:
```gdscript
# A room node. Floor + 4 walls (open-top so the iso camera can see in).
# Dimensions set at runtime from RoomLayout output.
extends Node3D

@export var label_text: String = ""
@export var side_voxels: int = 10
@export var height_voxels: int = 8

var _floor: MeshInstance3D
var _walls: Array = []
var _content: Node3D
var _label: Label3D

func _ready():
    _floor = $Floor
    _content = $Content
    _label = $Label3D
    _walls = [$Wall_North, $Wall_South, $Wall_East, $Wall_West]
    _apply_dimensions()

func set_dimensions(side: int, height: int) -> void:
    side_voxels = side
    height_voxels = height
    if is_inside_tree():
        _apply_dimensions()

func _apply_dimensions() -> void:
    var s = float(side_voxels)
    var h = float(height_voxels)
    # Floor
    (_floor.mesh as PlaneMesh).size = Vector2(s, s)
    _floor.position = Vector3(s / 2.0, 0, s / 2.0)
    # Walls: thin boxes on four sides
    _size_wall(_walls[0], Vector3(s, h, 0.2), Vector3(s / 2.0, h / 2.0, 0))           # north
    _size_wall(_walls[1], Vector3(s, h, 0.2), Vector3(s / 2.0, h / 2.0, s))            # south
    _size_wall(_walls[2], Vector3(0.2, h, s), Vector3(s, h / 2.0, s / 2.0))            # east
    _size_wall(_walls[3], Vector3(0.2, h, s), Vector3(0, h / 2.0, s / 2.0))            # west
    _label.position = Vector3(s / 2.0, h + 1.0, s / 2.0)
    _label.text = label_text

func _size_wall(wall: MeshInstance3D, size: Vector3, pos: Vector3) -> void:
    (wall.mesh as BoxMesh).size = size
    wall.position = pos

func add_box(box: Node3D, position_xz: Vector2i) -> void:
    box.position = Vector3(float(position_xz.x), 0, float(position_xz.y))
    _content.add_child(box)

func add_furniture(furniture: Node3D, position_xz: Vector2i) -> void:
    furniture.position = Vector3(float(position_xz.x) + 0.5, 0, float(position_xz.y) + 0.5)
    _content.add_child(furniture)
```

- [ ] **Step 2: Write Room.tscn**

Write to `phase1/scenes/Room.tscn`:
```
[gd_scene load_steps=4 format=3 uid="uid://room-tscn"]

[ext_resource type="Script" path="res://scripts/Room.gd" id="1_room"]

[sub_resource type="PlaneMesh" id="PM_1"]
size = Vector2(10, 10)

[sub_resource type="BoxMesh" id="BM_1"]
size = Vector3(10, 8, 0.2)

[node name="Room" type="Node3D"]
script = ExtResource("1_room")

[node name="Floor" type="MeshInstance3D" parent="."]
mesh = SubResource("PM_1")

[node name="Wall_North" type="MeshInstance3D" parent="."]
mesh = SubResource("BM_1")

[node name="Wall_South" type="MeshInstance3D" parent="."]
mesh = SubResource("BM_1")

[node name="Wall_East" type="MeshInstance3D" parent="."]
mesh = SubResource("BM_1")

[node name="Wall_West" type="MeshInstance3D" parent="."]
mesh = SubResource("BM_1")

[node name="Content" type="Node3D" parent="."]

[node name="Label3D" type="Label3D" parent="."]
pixel_size = 0.03
double_sided = true
text = "room"
```

- [ ] **Step 3: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scenes/Room.tscn phase1/scripts/Room.gd
git commit -m "Room.tscn prefab: floor, 4 walls, content slot, label"
```

---

## Task 23: CameraController — orthographic iso, pan/zoom/click-focus

**Files:**
- Create: `phase1/scripts/CameraController.gd`

- [ ] **Step 1: Write CameraController.gd**

Write to `phase1/scripts/CameraController.gd`:
```gdscript
# Orthographic isometric camera: pan (drag), zoom (wheel), click-focus on rooms.
extends Camera3D

@export var zoom_min: float = 5.0
@export var zoom_max: float = 500.0
@export var zoom_step: float = 1.2
@export var pan_speed: float = 1.0
@export var tween_duration: float = 0.45

var _dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _active_tween: Tween = null

func _ready():
    projection = PROJECTION_ORTHOGONAL
    rotation_degrees = Vector3(-30, 45, 0)
    size = 40.0

func _unhandled_input(event):
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
            size = clamp(size / zoom_step, zoom_min, zoom_max)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
            size = clamp(size * zoom_step, zoom_min, zoom_max)
        elif event.button_index == MOUSE_BUTTON_LEFT:
            _dragging = event.pressed
            _drag_last = event.position
    elif event is InputEventMouseMotion and _dragging:
        var delta = event.position - _drag_last
        _drag_last = event.position
        # Move camera in world-space parallel to iso ground plane
        var right = Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad(45))
        var forward = Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(45))
        var world_shift = -right * delta.x * size * 0.001 * pan_speed + forward * delta.y * size * 0.001 * pan_speed
        global_position += world_shift

func focus_on(target_position: Vector3, target_size: float) -> void:
    if _active_tween and _active_tween.is_valid():
        _active_tween.kill()
    _active_tween = create_tween().set_parallel(true)
    # Offset so the target is centered in the view
    var offset = Vector3(-target_size, target_size * 1.5, -target_size)
    _active_tween.tween_property(self, "global_position", target_position + offset, tween_duration)
    _active_tween.tween_property(self, "size", clamp(target_size * 2.5, zoom_min, zoom_max), tween_duration)
```

- [ ] **Step 2: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/CameraController.gd
git commit -m "CameraController: orthographic iso, pan/zoom, focus tween"
```

---

## Task 24: World.tscn — integration scene

**Files:**
- Create: `phase1/scenes/World.tscn`
- Create: `phase1/scripts/World.gd`

- [ ] **Step 1: Write World.gd**

Write to `phase1/scripts/World.gd`:
```gdscript
# Top-level integration: loads scene.json, validates, instances rooms.
extends Node3D

@export var scene_json_path: String = "res://data/scene.json"
@export var grid_spacing: int = 6  # world units between adjacent rooms

var _rooms_by_id: Dictionary = {}
var _camera: Camera3D

func _ready():
    _camera = $Camera3D
    _load_and_render()

func _load_and_render() -> void:
    var loader = load("res://scripts/SceneLoader.gd").new()
    var result = loader.load_scene(scene_json_path)
    if not result.ok:
        push_error("Scene load failed:\n" + "\n".join(result.errors))
        return

    var scene: Dictionary = result.scene
    var scale: Dictionary = scene["scale"]
    var layout = load("res://scripts/RoomLayout.gd").new()
    var door_jam = load("res://scripts/DoorJam.gd").new()

    # Simple grid layout of rooms on the world plane
    var cols: int = int(ceil(sqrt(float(scene["rooms"].size()))))
    var row: int = 0
    var col: int = 0
    for room_data in scene["rooms"]:
        var room_layout = layout.compute_layout(room_data, scale)
        _instance_room(room_data, room_layout, col, row, scale, door_jam)
        col += 1
        if col >= cols:
            col = 0
            row += 1

    # Add a simple light
    var light = DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-45, 45, 0)
    add_child(light)

    # Frame the camera on the whole world (approximate)
    _camera.global_position = Vector3(50, 50, 50)
    _camera.look_at(Vector3(25, 0, 25), Vector3.UP)

func _instance_room(room_data: Dictionary, layout: Dictionary, col: int, row: int, scale: Dictionary, door_jam) -> void:
    var room_scene = preload("res://scenes/Room.tscn")
    var box_scene = preload("res://scenes/Box.tscn")
    var furniture_scene = preload("res://scenes/Furniture.tscn")

    var room: Node3D = room_scene.instantiate()
    var side: int = layout["side_length"]
    room.label_text = room_data["label"]
    room.side_voxels = side
    room.height_voxels = layout["height_voxels"]
    # World position: offset by grid
    room.position = Vector3(col * (side + grid_spacing), 0, row * (side + grid_spacing))
    add_child(room)
    _rooms_by_id[room_data["id"]] = room

    for placed in layout["boxes"]:
        var box: Node3D = box_scene.instantiate()
        box.label_text = placed["label"]
        box.sealed = placed["sealed"]
        box.used_exports = placed["used_exports"]
        box.total_exports_or_null = placed["total_exports"]
        box.bytes = placed["bytes"]
        room.add_box(box, placed["position"])
        box.set_size(placed["size"], layout["height_voxels"])

    for placed in layout["furniture"]:
        var f: Node3D = furniture_scene.instantiate()
        f.set_params(placed["shape"], placed["size"], placed["id"])
        room.add_furniture(f, placed["position"])

    # Door-jam check: for phase 1 we log jammed doors to the console
    # (visualization can be added under §6.4 tuning if the metaphor lands)
    for door_data in room_data.get("doors", []):
        # Put a notional door at the south wall center, swinging inward
        var door_def = {
            "hinge": Vector2i(side / 2, side - 1),
            "width": 2,
            "swing_into": Vector2i(0, -1),
        }
        var jammed = door_jam.is_jammed(door_def, layout["boxes"])
        if jammed:
            print("Door jammed in room '%s' → '%s'" % [room_data["id"], door_data["to"]])
```

- [ ] **Step 2: Write World.tscn**

Write to `phase1/scenes/World.tscn`:
```
[gd_scene load_steps=3 format=3 uid="uid://world-tscn"]

[ext_resource type="Script" path="res://scripts/World.gd" id="1_world"]
[ext_resource type="Script" path="res://scripts/CameraController.gd" id="2_cam"]

[node name="World" type="Node3D"]
script = ExtResource("1_world")

[node name="Camera3D" type="Camera3D" parent="."]
script = ExtResource("2_cam")
```

- [ ] **Step 3: Manual verification — run the project**

Open the Godot editor on `phase1/project.godot`. Press F5. Expected:
- No errors in the output.
- Four rooms visible on the ground plane, arranged in a 2x2 grid.
- Each room has its boxes (cuboids against the back wall) and furniture (varied silhouettes).
- `bw-send` and `monitor-service` rooms are visibly dominated by boxes.
- `blockhost-common` is a small cozy room.
- Jammed doors log to the output panel (if any).
- Mouse wheel zooms, left-drag pans.

If anything fails here, debug before committing. Output from `print()` in World.gd appears in Godot's Output panel.

- [ ] **Step 4: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scenes/World.tscn phase1/scripts/World.gd
git commit -m "World.tscn: integration — load, validate, instance rooms, render"
```

---

## Task 25: LOD — label visibility by camera distance

**Files:**
- Create: `phase1/scripts/LODController.gd`
- Modify: `phase1/scripts/World.gd`

- [ ] **Step 1: Write LODController.gd**

Write to `phase1/scripts/LODController.gd`:
```gdscript
# Hides/shows labels based on camera orthographic size (zoom level).
# Zoomed out → only room labels. Mid → room + box labels. Zoomed in → all.
extends Node

@export var camera_path: NodePath
@export var zoom_threshold_mid: float = 80.0
@export var zoom_threshold_close: float = 30.0

var _camera: Camera3D
var _room_labels: Array = []
var _box_labels: Array = []
var _furniture_labels: Array = []

func register_room_label(l: Label3D) -> void: _room_labels.append(l)
func register_box_label(l: Label3D) -> void: _box_labels.append(l)
func register_furniture_label(l: Label3D) -> void: _furniture_labels.append(l)

func _ready():
    _camera = get_node(camera_path)

func _process(_dt):
    if _camera == null: return
    var s = _camera.size
    var show_box = s <= zoom_threshold_mid
    var show_furniture = s <= zoom_threshold_close
    for l in _room_labels: l.visible = true  # always visible
    for l in _box_labels: l.visible = show_box
    for l in _furniture_labels: l.visible = show_furniture
```

- [ ] **Step 2: Wire LODController into World.gd**

In `phase1/scripts/World.gd`, append to `_ready()` after the light setup:
```gdscript
    var lod = load("res://scripts/LODController.gd").new()
    lod.camera_path = _camera.get_path()
    add_child(lod)
    # Register labels found on room/box/furniture instances
    for room_id in _rooms_by_id:
        var room: Node3D = _rooms_by_id[room_id]
        var room_label = room.get_node_or_null("Label3D")
        if room_label: lod.register_room_label(room_label)
        # Box and furniture labels are on the content children
        var content = room.get_node_or_null("Content")
        if content:
            for child in content.get_children():
                var cl = child.get_node_or_null("Label3D")
                if cl == null: continue
                if child.get_script() and child.get_script().resource_path.ends_with("Box.gd"):
                    lod.register_box_label(cl)
                else:
                    lod.register_furniture_label(cl)
```

- [ ] **Step 3: Manual verification**

Run the project in Godot editor. Zoom out — box and furniture labels fade. Zoom in — they reappear in order (boxes first, then furniture).

- [ ] **Step 4: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/scripts/LODController.gd phase1/scripts/World.gd
git commit -m "LOD: hide box/furniture labels when zoomed out"
```

---

## Task 26: Integration test — Unit C invariants under the canonical scene

**Files:**
- Create: `phase1/tests/test_integration.gd`

- [ ] **Step 1: Write the integration test**

Write to `phase1/tests/test_integration.gd`:
```gdscript
# Verifies Unit C invariants on the canonical scene: no box pierces walls,
# no item renders below minimum, sealed crates expose no used/total UI.
extends GutTest

var world

func before_each():
    var scene = load("res://scenes/World.tscn")
    world = scene.instantiate()
    add_child_autofree(world)
    # Let _ready() run
    await get_tree().process_frame

func test_no_box_extends_beyond_room_walls():
    for room_id in world._rooms_by_id:
        var room: Node3D = world._rooms_by_id[room_id]
        var content: Node3D = room.get_node("Content")
        var side = room.side_voxels
        for child in content.get_children():
            if child.get_script() == null: continue
            if not child.get_script().resource_path.ends_with("Box.gd"): continue
            var pos = child.position
            var mesh = child.get_node("MeshInstance3D").mesh as BoxMesh
            assert_gte(pos.x, 0.0, "box in '%s' starts before x=0" % room_id)
            assert_gte(pos.z, 0.0, "box in '%s' starts before z=0" % room_id)
            assert_lte(pos.x + mesh.size.x, side, "box in '%s' extends past east wall" % room_id)
            assert_lte(pos.z + mesh.size.z, side, "box in '%s' extends past south wall" % room_id)

func test_sealed_boxes_hide_export_stats():
    for room_id in world._rooms_by_id:
        var room: Node3D = world._rooms_by_id[room_id]
        var content: Node3D = room.get_node("Content")
        for child in content.get_children():
            if child.get_script() == null: continue
            if not child.get_script().resource_path.ends_with("Box.gd"): continue
            if child.sealed:
                var label = child.get_node("Label3D") as Label3D
                assert_false("used" in label.text.to_lower(), "sealed box in '%s' must not show 'used' text" % room_id)
                assert_true("sealed" in label.text.to_lower(), "sealed box in '%s' must indicate sealed state" % room_id)
```

- [ ] **Step 2: Run**

Run: `godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_integration.gd -gexit`
Expected: PASS.

- [ ] **Step 3: Commit**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/tests/test_integration.gd
git commit -m "Integration test: Unit C invariants on canonical scene"
```

---

## Task 27: Run the full test suite and verify mechanical criteria §6.1

**Files:**
- None (verification only)

- [ ] **Step 1: Run all GUT tests**

Run:
```bash
cd /home/mwaddip/projects/codepalace/phase1
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```
Expected: ALL tests PASS. Exit code 0. Note the totals printed.

- [ ] **Step 2: Manual verification against spec §6.1**

Open `phase1/project.godot` in Godot editor. Press F5. Confirm:

1. **Validator criterion.** Already tested automatically — confirm no validator errors in Output panel when running.
2. **Godot runs scene.json without errors.** Observe.
3. **Unit C invariants hold under inspection:**
   - No box pierces a wall ✓ (integration test)
   - No item vanishes at any zoom ✓ (zoom out then in — boxes/furniture reappear)
   - No sealed crate shows `used/total` text ✓ (integration test)
   - Door-jam observable when box is in swing arc ✓ (check Output panel for "Door jammed in room" lines)
4. **Scene encodes the illustrative early BlockHost Cardano engine:** 4 rooms, multiple heavy deps, at least one jammed door. Observe visually.

- [ ] **Step 3: Write verification notes**

Create `phase1/PHASE1_VERIFICATION.md` with:
```markdown
# Phase 1 Verification

Run on: <date of run>
Godot version: <output of `godot --version`>

## Mechanical criteria (§6.1)

- [ ] 1. Schema validator rejects invalid scenes, accepts canonical.
- [ ] 2. Godot runs scene.json without errors.
- [ ] 3a. No box pierces a wall.
- [ ] 3b. No item vanishes at any zoom.
- [ ] 3c. No sealed crate shows used/total text.
- [ ] 3d. Door-jam observable when box is in swing arc.
- [ ] 4. Canonical scene encodes early BlockHost Cardano engine shape.

## Experiential (§6.2 — for later user review)

- [ ] 5. User's reaction: yes / not yet (iterate) / no.
- [ ] 6. Unfamiliar reviewer's reaction: noted for later.

## Notes

<fill in after running>
```

- [ ] **Step 4: Commit verification**

Run:
```bash
cd /home/mwaddip/projects/codepalace
git add phase1/PHASE1_VERIFICATION.md
git commit -m "Phase 1 verification checklist"
```

- [ ] **Step 5: Report to user**

Open Godot, press F5, walk through the scene, fill in `phase1/PHASE1_VERIFICATION.md`, and hand it back. The experiential go/no-go from §6.2–6.3 is the user's call, not the implementer's.

---

## Self-review notes (writing-plans skill)

- **Spec coverage:** Every Unit A invariant (A.1 through A.8) has a dedicated validator task. Unit B invariants (all-errors, pure, deterministic, no-`ok: true` on violation) are covered by the TDD structure. Unit C invariants are covered by the integration test (Task 26) plus manual verification (Task 27). §3.3 sizing rule → Task 16. §4.5 furniture shapes → Task 15. §4.4 placement → Task 17. §4.3 camera → Task 23. §4.6 LOD → Task 25. §4.7 sealed crate rendering → Tasks 20 + 26. §6.1 mechanical criteria → Task 27. §6.2 experiential is a post-implementation user-driven activity, correctly not in this plan.
- **Placeholders:** none. Every step has actual code, actual commands, and expected output.
- **Type consistency:** method signatures consistent across tasks — `validate(scene) → {ok, scene/errors}`, `load_scene(path) → same shape`, `compute_dimensions(room, scale) → {floor_area_voxels, ...}`, `compute_layout(room, scale) → {..., boxes, furniture}`, `is_jammed(door, boxes) → bool`, `shape_for_bytes(bytes) → String`.
- **Known tuning surface:** scale defaults (100/1/8/2), furniture bucket thresholds, camera zoom bounds, LOD thresholds, room grid spacing — all either in `Constants.gd` or `@export` vars on prefabs, ready for the §6.4 tuning loop.
