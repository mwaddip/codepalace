extends GutTest

var M

func before_each():
    M = load("res://scripts/BoxMesh.gd").new()

func _traits_open() -> Dictionary:
    return {
        "grain": "cardboard-light",
        "strap": "tape-tan",
        "label": "stamped-black",
        "shape": {"name": "cube-snug", "ratio": Vector3(1, 1, 1)},
        "orient": "upright",
        "wear": "pristine",
        "seal": "open",
    }

func test_partial_unpacked_renders_lifted_items():
    var dep = {
        "id": "@noble/curves",
        "label": "@noble/curves",
        "bytes": 4000000,
        "sealed": false,
        "used_exports": 2,
        "total_exports": 300,
    }
    var n = M.build(dep, Vector3(3, 2, 2), _traits_open())
    var lifted = 0
    for c in n.get_children():
        if String(c.name).begins_with("LiftedItem"):
            lifted += 1
    # items_count = clamp(total_exports - used_exports, 0, 6) = 6
    assert_eq(lifted, 6, "expected 6 lifted items for partial usage")
    n.queue_free()

func test_full_usage_no_lifted_items():
    var dep = {
        "id": "full-dep",
        "label": "full-dep",
        "bytes": 100000,
        "sealed": false,
        "used_exports": 10,
        "total_exports": 10,
    }
    var n = M.build(dep, Vector3(2, 2, 2), _traits_open())
    for c in n.get_children():
        assert_false(String(c.name).begins_with("LiftedItem"),
            "fully-used dep should not render lifted items")
    n.queue_free()

func test_null_total_exports_no_lifted_items():
    var dep = {
        "id": "unknown-dep",
        "label": "unknown-dep",
        "bytes": 50000,
        "sealed": false,
        "used_exports": null,
        "total_exports": null,
    }
    var n = M.build(dep, Vector3(2, 2, 2), _traits_open())
    for c in n.get_children():
        assert_false(String(c.name).begins_with("LiftedItem"))
    n.queue_free()

func test_sealed_skips_lifted_items():
    var dep = {
        "id": "wasm-dep",
        "label": "wasm-dep",
        "bytes": 100000,
        "sealed": true,
        "used_exports": 2,
        "total_exports": 20,
    }
    var traits = _traits_open()
    traits["seal"] = "sealed-WASM"
    var n = M.build(dep, Vector3(2, 2, 2), traits)
    for c in n.get_children():
        assert_false(String(c.name).begins_with("LiftedItem"),
            "sealed crates never show lifted items")
    n.queue_free()
