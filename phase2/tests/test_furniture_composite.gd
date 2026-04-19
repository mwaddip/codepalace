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
