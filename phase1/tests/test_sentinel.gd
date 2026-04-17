extends GutTest

func test_gut_is_alive():
    assert_eq(1 + 1, 2, "GUT arithmetic sanity check")

func test_godot_version_is_4():
    var v = Engine.get_version_info()
    assert_gte(v.major, 4, "Running on Godot 4+")
