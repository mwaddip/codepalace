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
