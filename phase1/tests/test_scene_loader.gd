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
