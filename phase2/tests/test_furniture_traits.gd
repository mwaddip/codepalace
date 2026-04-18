extends GutTest

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

func test_family_cycles_by_slot():
    var valid_families := ["Seating", "Surface", "Storage", "Accent"]
    for canonical in ["foo::a", "bar::b", "baz::c", "qux::d"]:
        var traits = FurnitureTraits.traits_for(canonical, 2, true)
        assert_true(valid_families.has(traits.family),
            "family %s not in valid set for %s" % [traits.family, canonical])

func test_bin_picks_item_within_family():
    var traits_small = FurnitureTraits.traits_for("same::canonical", 0, true)
    var traits_large = FurnitureTraits.traits_for("same::canonical", 5, true)
    assert_eq(traits_small.family, traits_large.family)
    assert_ne(traits_small.item_name, traits_large.item_name)

func test_called_false_forces_abandoned_wear():
    var called_traits = FurnitureTraits.traits_for("foo::a", 2, true)
    var dead_traits   = FurnitureTraits.traits_for("foo::a", 2, false)
    assert_ne(called_traits.wear, "abandoned",
        "called traits should not use 'abandoned' wear (%s)" % called_traits.wear)
    assert_eq(dead_traits.wear, "abandoned")

func test_deterministic():
    var t1 = FurnitureTraits.traits_for("foo::a", 2, true)
    var t2 = FurnitureTraits.traits_for("foo::a", 2, true)
    assert_eq(t1, t2)

func test_all_slots_present():
    var traits = FurnitureTraits.traits_for("foo::a", 2, true)
    for key in ["family", "item_name", "primary_color", "material",
                "accent_color", "subtype_index", "size_modulation", "wear"]:
        assert_true(traits.has(key), "missing slot: %s" % key)

func test_size_modulation_in_expected_range():
    for canonical in ["a::x", "b::y", "c::z", "d::w"]:
        var traits = FurnitureTraits.traits_for(canonical, 2, true)
        assert_true(traits.size_modulation >= 0.9 and traits.size_modulation <= 1.1,
            "size_modulation %s out of range" % traits.size_modulation)

func test_palette_sizes_are_16():
    assert_eq(FurnitureTraits.PALETTE_PRIMARY_COLOR.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_MATERIAL.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_ACCENT_COLOR.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_WEAR.size(), 16)
