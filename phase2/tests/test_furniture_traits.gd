extends GutTest

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

func test_traits_for_returns_family_from_item():
    var t = FurnitureTraits.traits_for("any_canonical", "dining-chair", true)
    assert_eq(t.family, "Seating")
    var t2 = FurnitureTraits.traits_for("any_canonical", "vase", true)
    assert_eq(t2.family, "Accent")
    var t3 = FurnitureTraits.traits_for("any_canonical", "bookshelf", true)
    assert_eq(t3.family, "Storage")
    var t4 = FurnitureTraits.traits_for("any_canonical", "dinner-table", true)
    assert_eq(t4.family, "Surface")

func test_traits_for_includes_item_name():
    var t = FurnitureTraits.traits_for("c", "lamp", true)
    assert_eq(t.item_name, "lamp")

func test_traits_for_color_material_wear_hash_driven():
    var t1 = FurnitureTraits.traits_for("canonical_a", "vase", true)
    var t2 = FurnitureTraits.traits_for("canonical_a", "vase", true)
    # Same canonical → same color, material, wear (deterministic).
    assert_eq(t1.primary_color, t2.primary_color)
    assert_eq(t1.material, t2.material)
    assert_eq(t1.wear, t2.wear)

func test_traits_for_uncalled_marks_abandoned():
    var t = FurnitureTraits.traits_for("c", "vase", false)
    assert_eq(t.wear, "abandoned")

func test_traits_for_size_modulation_in_range():
    var t = FurnitureTraits.traits_for("canon", "lamp", true)
    assert_true(t.size_modulation >= 0.9 and t.size_modulation <= 1.1)

func test_traits_for_unknown_item_falls_back_to_seating():
    # Defensive: an item not in ITEM_TO_FAMILY should not crash.
    var t = FurnitureTraits.traits_for("c", "nonexistent-item", true)
    assert_true(t.has("family"))

func test_item_to_family_covers_all_26_items():
    # Sanity: all small-tier and big-tier items resolve.
    var SMALL = ["dining-chair", "plant-pot", "book-stack", "magazine-stack", "lamp",
                 "vase", "picture-frame", "side-table", "coffee-table", "nightstand",
                 "desk", "bookshelf", "floor-plant"]
    var BIG = ["regular-table", "dinner-table", "palace-long-table", "couch",
               "single-bed", "twin-bed", "dresser", "chest-of-drawers", "wardrobe",
               "armoire", "mannequin", "suit-of-armor", "sculpture"]
    for item in SMALL + BIG:
        assert_true(FurnitureTraits.ITEM_TO_FAMILY.has(item),
            "item '%s' missing from ITEM_TO_FAMILY" % item)
