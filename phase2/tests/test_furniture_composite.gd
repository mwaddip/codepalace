extends GutTest

const FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")
const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# Synthetic member dict — matches the shape produced by FurnitureGrouping._enrich.
func _member(canonical: String, item_name: String, bytes: int, called := true,
             family := "", tier := "small", kin_key := "") -> Dictionary:
    return {
        "canonical": canonical,
        "item_name": item_name,
        "bytes": bytes,
        "called": called,
        "family": family,
        "tier": tier,
        "size_modulation": 1.0,
        "kin_key": kin_key if kin_key != "" else canonical,
    }

# Synthetic composite group.
func _composite_group(anchor: Dictionary, satellites: Array, kinship := "file") -> Dictionary:
    return {
        "tier": "composite",
        "kinship": kinship,
        "anchor": anchor,
        "satellites": satellites,
    }

func test_module_loads():
    # Smoke — the module must be a loadable GDScript.
    assert_not_null(FurnitureComposite)

func test_compose_scatter_single_member_unit():
    var m := _member("foo::a", "side-table", 1000, true, "Surface", "small")
    var unit := FurnitureComposite.compose_scatter(m, 10.0, {})
    assert_eq(unit.members.size(), 1)
    var member: Dictionary = unit.members[0]
    assert_eq(member.canonical, "foo::a")
    assert_eq(member.item_name, "side-table")
    assert_eq(member.role, "anchor")
    assert_eq(member.vertical, "floor")
    assert_eq(member.local_offset, Vector3.ZERO, "scatter anchor sits at composite origin")
    assert_eq(member.local_yaw, 0.0)
    assert_true(unit.bbox.x > 0.0 and unit.bbox.y > 0.0)
    # bbox == dims x/z for a trivial scatter.
    assert_almost_eq(unit.bbox.x, member.dims.x, 0.001)
    assert_almost_eq(unit.bbox.y, member.dims.z, 0.001)
    assert_false(unit.dropped)
    assert_true(member.has("composite_id"))
    assert_eq(member.kin_key, "foo::a")

func test_compose_cluster_anchor_at_origin_satellites_biased():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var sat1 := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var sat2 := _member("kin::ch2", "dining-chair", 100, true, "Seating", "small")
    var group := {
        "tier": "cluster",
        "kinship": "file",
        "anchor": anchor,
        "satellites": [sat1, sat2],
    }
    var tuning := {"cluster_bias_radius_factor": 2.5}
    var unit := FurnitureComposite.compose_cluster(group, 10.0, tuning)
    assert_eq(unit.members.size(), 3)
    var anchor_m: Dictionary = unit.members[0]
    assert_eq(anchor_m.role, "anchor")
    assert_eq(anchor_m.local_offset, Vector3.ZERO, "anchor at composite origin")
    # Satellites must all share the same composite_id as the anchor.
    var cid: String = anchor_m.composite_id
    for i in range(1, unit.members.size()):
        assert_eq(unit.members[i].composite_id, cid)
        assert_eq(unit.members[i].role, "satellite")
        # Satellite offset is within bias_radius of origin.
        var off_len := Vector2(unit.members[i].local_offset.x, unit.members[i].local_offset.z).length()
        var max_bias: float = 2.5 * max(anchor_m.dims.x, anchor_m.dims.z)
        assert_true(off_len <= max_bias + 0.01, "satellite offset within bias radius")
    # Bbox covers all members.
    assert_true(unit.bbox.x > 0.0 and unit.bbox.y > 0.0)

func test_compose_composite_anchor_only_baseline():
    # Composite group with anchor but no satellites (degenerate case).
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var group := _composite_group(anchor, [])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 1)
    assert_eq(unit.members[0].canonical, "kin::tbl")
    assert_eq(unit.members[0].role, "anchor")
    assert_eq(unit.members[0].local_offset, Vector3.ZERO, "anchor at composite origin")
    assert_almost_eq(unit.bbox.x, unit.members[0].dims.x, 0.001)
    assert_almost_eq(unit.bbox.y, unit.members[0].dims.z, 0.001)
    assert_eq(unit.members[0].composite_id, "composite:kin::tbl")
    assert_false(unit.dropped)

func test_compose_composite_dinner_table_with_long_side_chairs():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var c1 := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var c2 := _member("kin::ch2", "dining-chair", 100, true, "Seating", "small")
    var c3 := _member("kin::ch3", "dining-chair", 100, true, "Seating", "small")
    var c4 := _member("kin::ch4", "dining-chair", 100, true, "Seating", "small")
    var group := _composite_group(anchor, [c1, c2, c3, c4])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    # Dinner-table ALLOC has 4 long-side chair slots (2 long_a, 2 long_b) +
    # 2 short-end chair slots; short slots handled in next task. With 4
    # chairs available, long slots fill first — all 4 chairs should be
    # placed on long_a/long_b.
    assert_eq(unit.members.size(), 5)
    # Anchor at origin.
    assert_eq(unit.members[0].role, "anchor")
    assert_eq(unit.members[0].local_offset, Vector3.ZERO)
    # All 4 chairs satellites.
    var chair_yaws: Array = []
    for i in range(1, 5):
        assert_eq(unit.members[i].role, "satellite")
        assert_eq(unit.members[i].item_name, "dining-chair")
        chair_yaws.append(unit.members[i].local_yaw)
        # Chair Z offset is at ±anchor.dims.z/2 (long_a or long_b side).
        var off_z: float = unit.members[i].local_offset.z
        assert_true(abs(abs(off_z) - unit.members[0].dims.z / 2.0) < 0.5,
            "chair %d local z offset %f is on long side of anchor" % [i, off_z])
    # long_a yaw = 180, long_b yaw = 0. Exactly 2 of each expected.
    var n_long_a := 0; var n_long_b := 0
    for y in chair_yaws:
        if abs(y - 180.0) < 0.01: n_long_a += 1
        if abs(y - 0.0) < 0.01: n_long_b += 1
    assert_eq(n_long_a, 2, "2 chairs on long_a (yaw 180)")
    assert_eq(n_long_b, 2, "2 chairs on long_b (yaw 0)")

func test_compose_composite_chair_rescales_to_anchor_height():
    var anchor := _member("kin::desk", "desk", 5000, true, "Surface", "big")
    var chair := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var group := _composite_group(anchor, [chair])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 2)
    var anchor_m: Dictionary = unit.members[0]
    var chair_m: Dictionary = unit.members[1]
    assert_almost_eq(chair_m.dims.y, 1.33 * anchor_m.dims.y, 0.001,
        "chair y rescaled to 1.33x anchor y per spec §5.2")

func test_compose_composite_dinner_table_short_end_chairs():
    # Dinner-table has 6 chair slots (4 long + 2 short). With 6 chairs, all slots fill.
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var chairs := []
    for i in range(6):
        chairs.append(_member("kin::ch%d" % i, "dining-chair", 100, true, "Seating", "small"))
    var group := _composite_group(anchor, chairs)
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 7)
    # 4 chairs on long sides (yaw 0 or 180), 2 chairs on short ends (yaw 90 or 270).
    var short_chairs := 0
    for i in range(1, 7):
        var y: float = unit.members[i].local_yaw
        if abs(y - 90.0) < 0.01 or abs(y - 270.0) < 0.01:
            short_chairs += 1
            # Short-end chair X offset at ±anchor.dims.x/2.
            var ox: float = unit.members[i].local_offset.x
            assert_true(abs(abs(ox) - unit.members[0].dims.x / 2.0) < 0.5,
                "short-end chair X offset %f near anchor edge" % ox)
    assert_eq(short_chairs, 2)

func test_compose_composite_single_bed_nightstand_flush_and_rescale():
    var bed := _member("kin::bed", "single-bed", 5000, true, "Sleeping", "big")
    var ns := _member("kin::ns", "nightstand", 500, true, "Surface", "small")
    var group := _composite_group(bed, [ns])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 2)
    var bed_m: Dictionary = unit.members[0]
    var ns_m: Dictionary = unit.members[1]
    # Nightstand on short_1 (+X side). Non-chair satellite → flush outset.
    # Nightstand's OUTER edge at anchor_x/2 + ns.fp_x/2. So its centre is at
    # anchor_x/2 + ns.fp_x/2. Under yaw=270°, fp_x = ns.dims.z.
    var expected_x: float = bed_m.dims.x / 2.0 + ns_m.dims.z / 2.0
    assert_almost_eq(ns_m.local_offset.x, expected_x, 0.01,
        "nightstand flush to anchor edge on +X side")
    # Nightstand-to-bed height rescale per spec §5.2: 0.98 * ns.y = 0.8 * bed.y.
    var target_ns_y: float = 0.8 * bed_m.dims.y / 0.98
    assert_almost_eq(ns_m.dims.y, target_ns_y, 0.01,
        "nightstand y rescaled so its top meets bed mattress top")

func test_compose_composite_couch_u_set_two_armchairs():
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var group := _composite_group(couch, [a1, a2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3)
    var couch_m: Dictionary = unit.members[0]
    # Both armchairs should sit on the +Z side of the couch (front_u),
    # flanking on ±X near the couch's short ends, facing inward.
    var arm_members := [unit.members[1], unit.members[2]]
    var left_found := false
    var right_found := false
    for a in arm_members:
        assert_eq(a.item_name, "armchair")
        assert_true(a.local_offset.z > 0.0, "armchair in front of couch (+Z)")
        if a.local_offset.x < 0.0:
            left_found = true
            assert_almost_eq(a.local_yaw, 90.0, 0.01,
                "left armchair faces +X toward U centerline")
        if a.local_offset.x > 0.0:
            right_found = true
            assert_almost_eq(a.local_yaw, 270.0, 0.01,
                "right armchair faces -X toward U centerline")
    assert_true(left_found and right_found,
        "couch U-set has one left armchair and one right armchair")
    # Bbox extends on +Z side to cover armchairs.
    assert_true(unit.bbox.y > couch_m.dims.z,
        "composite bbox extends beyond couch depth on Z axis")

func test_compose_composite_couch_u_set_with_coffee_table():
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var ct := _member("kin::ct", "coffee-table", 1500, true, "Surface", "big")
    var group := _composite_group(couch, [a1, a2, ct])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 4)
    # Find the coffee-table member.
    var ct_m: Dictionary = {}
    for m in unit.members:
        if m.item_name == "coffee-table": ct_m = m
    assert_false(ct_m.is_empty(), "coffee-table satellite present")
    assert_eq(ct_m.local_yaw, 0.0, "coffee-table aligned with couch long axis")
    # Coffee-table centered on X, in front of couch (+Z).
    assert_almost_eq(ct_m.local_offset.x, 0.0, 0.01, "coffee-table centered in X")
    assert_true(ct_m.local_offset.z > 0.0, "coffee-table in front of couch (+Z)")

func test_compose_composite_couch_u_set_without_coffee_table():
    # Same as prior but no coffee-table in group: center_u stays empty.
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var group := _composite_group(couch, [a1, a2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3, "no coffee-table placed when none available")

func test_compose_composite_palace_table_with_tabletop_plants():
    # Palace-long-table has tabletop_slots (any × 2). Two plants file-kin with it.
    var tbl := _member("kin::ptbl", "palace-long-table", 8000, true, "Surface", "big")
    var p1 := _member("kin::p1", "plant-pot", 100, true, "Accent", "small")
    var p2 := _member("kin::p2", "plant-pot", 100, true, "Accent", "small")
    var group := _composite_group(tbl, [p1, p2])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 3)
    var tbl_m: Dictionary = unit.members[0]
    for i in range(1, 3):
        var p: Dictionary = unit.members[i]
        assert_eq(p.vertical, "tabletop")
        # Plant y = anchor dims y.
        assert_almost_eq(p.local_offset.y, tbl_m.dims.y, 0.001)
        # Plants distributed along X axis inside anchor's x extent.
        assert_true(abs(p.local_offset.x) < tbl_m.dims.x / 2.0,
            "plant X offset inside anchor X extent")
        # Centered on Z.
        assert_almost_eq(p.local_offset.z, 0.0, 0.01)

func test_compose_composite_plant_on_coffee_table_in_couch_u_set():
    # Couch U-set includes a coffee-table; plant file-kin with the couch also
    # lands on the coffee-table's tabletop_slot via nested filling.
    var couch := _member("kin::sofa", "couch", 5000, true, "Seating", "big")
    var a1 := _member("kin::a1", "armchair", 400, true, "Seating", "small")
    var a2 := _member("kin::a2", "armchair", 400, true, "Seating", "small")
    var ct := _member("kin::ct", "coffee-table", 1500, true, "Surface", "big")
    var plant := _member("kin::p", "plant-pot", 100, true, "Accent", "small")
    var group := _composite_group(couch, [a1, a2, ct, plant])
    var unit := FurnitureComposite.compose_composite(group, 10.0, {})
    assert_eq(unit.members.size(), 5, "couch + 2 armchairs + coffee-table + plant on coffee-table")
    # Find the plant.
    var plant_m: Dictionary = {}
    var ct_m: Dictionary = {}
    for m in unit.members:
        if m.item_name == "plant-pot": plant_m = m
        if m.item_name == "coffee-table": ct_m = m
    assert_false(plant_m.is_empty())
    assert_false(ct_m.is_empty())
    assert_eq(plant_m.vertical, "tabletop")
    # Plant Y is coffee-table.dims.y (not couch.dims.y).
    assert_almost_eq(plant_m.local_offset.y, ct_m.dims.y, 0.001)
    # Plant XZ centered on coffee-table XZ.
    assert_almost_eq(plant_m.local_offset.x, ct_m.local_offset.x, 0.01)
    assert_almost_eq(plant_m.local_offset.z, ct_m.local_offset.z, 0.01)

func test_compose_cluster_deterministic():
    var anchor := _member("kin::tbl", "dinner-table", 5000, true, "Surface", "big")
    var sat := _member("kin::ch1", "dining-chair", 100, true, "Seating", "small")
    var group := {"tier": "cluster", "kinship": "file", "anchor": anchor, "satellites": [sat]}
    var u1 := FurnitureComposite.compose_cluster(group, 10.0, {})
    var u2 := FurnitureComposite.compose_cluster(group, 10.0, {})
    assert_eq(u1.members[1].local_offset, u2.members[1].local_offset,
        "cluster offsets deterministic")
