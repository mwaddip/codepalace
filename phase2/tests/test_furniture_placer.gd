extends GutTest

const FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")

func test_mirror_yaw_east_xflip():
    # East (sign_x > 0): X-flip → world_yaw = 360 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, 1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, 1), 270.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, 1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, 1), 90.0, 0.001)

func test_mirror_yaw_west_zflip():
    # West (sign_x < 0): Z-flip → world_yaw = 180 - local_yaw (mod 360).
    assert_almost_eq(FurniturePlacer._mirror_yaw(0.0, -1), 180.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(90.0, -1), 90.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(180.0, -1), 0.0, 0.001)
    assert_almost_eq(FurniturePlacer._mirror_yaw(270.0, -1), 270.0, 0.001)

const FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")

func _synth_member(canonical: String, item_name: String, bytes: int) -> Dictionary:
    return {
        "canonical": canonical, "item_name": item_name, "bytes": bytes,
        "called": true, "family": "", "tier": "small",
        "size_modulation": 1.0, "kin_key": canonical,
    }

func test_scatter_single_unit_placed_in_room():
    var member := _synth_member("foo::a", "side-table", 500)
    var unit := FurnitureComposite.compose_scatter(member, 10.0, {})
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(10.0, 10.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_false(p.dropped)
    assert_eq(p.strategy, "scatter")
    # Position is within the room with wall padding.
    var x: float = p.root_position.x
    var z: float = p.root_position.z
    var fp: Vector2 = p.world_footprint
    assert_true(x - fp.x / 2.0 >= 0.0 and x + fp.x / 2.0 <= 10.0,
        "unit fits within room X")
    assert_true(z - fp.y / 2.0 >= 0.0 and z + fp.y / 2.0 <= 10.0,
        "unit fits within room Z")

func test_scatter_no_overlap_between_units():
    var units: Array = []
    for i in range(3):
        var m := _synth_member("foo::%d" % i, "side-table", 500)
        units.append(FurnitureComposite.compose_scatter(m, 10.0, {}))
    var placed: Array = FurniturePlacer.place(units, Vector2(15.0, 15.0), [], [], {})
    var non_dropped: Array = []
    for p in placed:
        if not p.dropped: non_dropped.append(p)
    # Verify no-overlap between non-dropped units.
    for i in range(non_dropped.size()):
        for j in range(i + 1, non_dropped.size()):
            var a: Dictionary = non_dropped[i]
            var b: Dictionary = non_dropped[j]
            var ax: float = a.root_position.x - a.world_footprint.x / 2.0
            var az: float = a.root_position.z - a.world_footprint.y / 2.0
            var aw: float = a.world_footprint.x
            var ad: float = a.world_footprint.y
            var bx: float = b.root_position.x - b.world_footprint.x / 2.0
            var bz: float = b.root_position.z - b.world_footprint.y / 2.0
            var bw: float = b.world_footprint.x
            var bd: float = b.world_footprint.y
            var ox: bool = (ax < bx + bw) and (bx < ax + aw)
            var oz: bool = (az < bz + bd) and (bz < az + ad)
            assert_false(ox and oz, "units %d and %d overlap" % [i, j])
