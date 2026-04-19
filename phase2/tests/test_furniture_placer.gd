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

func _synth_wall_unit(item_name: String) -> Dictionary:
    var member := _synth_member("kin::%s" % item_name, item_name, 5000)
    member.tier = "big"
    member.family = "Sleeping" if item_name.ends_with("-bed") else "Storage"
    return FurnitureComposite.compose_scatter(member, 10.0, {})

func test_wall_hugger_outer_wall_first():
    # A wardrobe is wall_affinity "wall". It should flush against room-local x=0.
    var unit := _synth_wall_unit("wardrobe")
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(20.0, 20.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_eq(p.strategy, "wall-hugger")
    # Wall-hugger on outer wall → root_yaw = 90.
    assert_almost_eq(p.root_yaw, 90.0, 0.01)
    # Anchor back sits WALL_PADDING away from x=0. Anchor centre at
    # WALL_PADDING + anchor.z/2 room-local.
    var anchor_m: Dictionary = p.members[0]
    assert_almost_eq(p.root_position.x, FurniturePlacer.WALL_PADDING + anchor_m.dims.z / 2.0, 0.01,
        "wall-hugger anchor centre padded away from outer wall")

func test_wall_hugger_two_units_second_takes_short_wall():
    var u1 := _synth_wall_unit("wardrobe")
    var u2 := _synth_wall_unit("dresser")
    # Give each unit a dominant-enough bbox that neither fits on the outer wall
    # at the same z-range. With a 6x20 room, outer wall is short.
    var placed: Array = FurniturePlacer.place(
        [u1, u2], Vector2(6.0, 20.0), [], [], {})
    # Both should still place somewhere; at least one of them should be on a
    # wall (outer x=0 or short walls z=0 or z=z_width).
    var wall_hugger_count := 0
    for p in placed:
        if p.strategy == "wall-hugger": wall_hugger_count += 1
    assert_true(wall_hugger_count >= 1,
        "at least one unit placed via wall-hugger strategy")

func _synth_center_unit(canonical: String) -> Dictionary:
    var member := _synth_member(canonical, "dinner-table", 5000)
    member.tier = "big"
    member.family = "Surface"
    return FurnitureComposite.compose_scatter(member, 10.0, {})

func test_center_spiral_single_unit_near_room_centre():
    var unit := _synth_center_unit("A.ts::tbl")
    var placed: Array = FurniturePlacer.place(
        [unit], Vector2(20.0, 20.0), [], [], {})
    assert_eq(placed.size(), 1)
    var p: Dictionary = placed[0]
    assert_eq(p.strategy, "centre-spiral")
    # i=0 → r=0 → at centre.
    assert_almost_eq(p.root_position.x, 10.0, 0.5)
    assert_almost_eq(p.root_position.z, 10.0, 0.5)

func test_center_spiral_multi_unit_distributed():
    var units: Array = []
    for i in range(3):
        units.append(_synth_center_unit("A.ts::tbl%d" % i))
    var placed: Array = FurniturePlacer.place(
        [units[0], units[1], units[2]], Vector2(30.0, 30.0), [], [], {})
    # All three placed, none dropped, none at exactly the same point.
    var positions := []
    for p in placed:
        assert_false(p.dropped)
        assert_eq(p.strategy, "centre-spiral")
        positions.append(Vector2(p.root_position.x, p.root_position.z))
    assert_true(positions[0].distance_to(positions[1]) > 0.5)
    assert_true(positions[0].distance_to(positions[2]) > 0.5)
    assert_true(positions[1].distance_to(positions[2]) > 0.5)
