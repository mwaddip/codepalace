extends GutTest

var V  # validator instance

func before_each():
    V = load("res://scripts/SchemaValidator.gd").new()

func test_rejects_missing_version():
    var scene = _minimal_valid_scene()
    scene.erase("version")
    var r = V.validate(scene)
    assert_false(r.ok, "should reject missing version")
    assert_true(r.errors.size() >= 1, "should report at least one error")
    assert_string_contains(str(r.errors), "version", "error should mention 'version'")

func test_rejects_wrong_version():
    var scene = {"version": "9.9", "scale": {}, "project": {}, "rooms": []}
    var r = V.validate(scene)
    assert_false(r.ok, "should reject unsupported schema version")
    assert_string_contains(str(r.errors), "version", "error should mention 'version'")

func test_accepts_minimal_valid_scene():
    var scene = _minimal_valid_scene()
    var r = V.validate(scene)
    assert_true(r.ok, "should accept minimal valid scene. errors: %s" % str(r.errors))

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

func test_rejects_duplicate_room_ids():
    var scene = _minimal_valid_scene()
    scene["rooms"] = [
        _minimal_room("room-a"),
        _minimal_room("room-a"),  # duplicate id
    ]
    var r = V.validate(scene)
    assert_false(r.ok)
    assert_string_contains(str(r.errors), "duplicate room id")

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

func test_canonical_scene_is_valid():
    var f = FileAccess.open("res://data/scene.json", FileAccess.READ)
    assert_not_null(f, "canonical scene.json must exist")
    var text = f.get_as_text()
    f.close()
    var parsed = JSON.parse_string(text)
    assert_not_null(parsed, "scene.json must parse as JSON")
    var r = V.validate(parsed)
    assert_true(r.ok, "canonical scene must validate. errors: %s" % str(r.errors))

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

func _minimal_room(id: String) -> Dictionary:
    return {
        "id": id,
        "label": id,
        "code_bytes": 0,
        "deps": [],
        "functions": [],
        "doors": [],
    }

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
