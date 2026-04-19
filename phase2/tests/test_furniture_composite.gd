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
