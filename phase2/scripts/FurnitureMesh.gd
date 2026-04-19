# Phase 2.5.1 furniture mesh builder. Dispatches by item_name to 26 per-item
# silhouette builders; falls back to _build_placeholder for unknown items.
# Public signature unchanged: build(item_name, dims, traits, label_scale).
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# === Public entry ===

static func build(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    var root: Node3D = _build_by_item_name(item_name, dims, traits)
    root.name = "Furniture_" + item_name
    _attach_label(root, item_name, dims, label_scale)
    _apply_wear(root, dims, traits)
    return root

# Kept for compatibility — delegates to build().
static func build_placeholder(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    return build(item_name, dims, traits, label_scale)

# === Dispatcher ===

# Per-builder cases are appended here as each builder task lands.
static func _build_by_item_name(item_name: String, dims: Vector3, traits: Dictionary) -> Node3D:
    match item_name:
        "dining-chair": return _build_dining_chair(dims, traits)
        "couch": return _build_couch(dims, traits)
        "single-bed": return _build_single_bed(dims, traits)
        "twin-bed": return _build_twin_bed(dims, traits)
        "dinner-table": return _build_dinner_table(dims, traits)
        "side-table": return _build_side_table(dims, traits)
        "coffee-table": return _build_coffee_table(dims, traits)
        "regular-table": return _build_regular_table(dims, traits)
        "palace-long-table": return _build_palace_long_table(dims, traits)
        "desk": return _build_desk(dims, traits)
        "bookshelf": return _build_bookshelf(dims, traits)
        "book-stack": return _build_book_stack(dims, traits)
        "magazine-stack": return _build_magazine_stack(dims, traits)
        "nightstand": return _build_nightstand(dims, traits)
        "dresser": return _build_dresser(dims, traits)
        "chest-of-drawers": return _build_chest_of_drawers(dims, traits)
        "wardrobe": return _build_wardrobe(dims, traits)
        "armoire": return _build_armoire(dims, traits)
        "lamp": return _build_lamp(dims, traits)
        "plant-pot": return _build_plant_pot(dims, traits)
        "vase": return _build_vase(dims, traits)
        "floor-plant": return _build_floor_plant(dims, traits)
        "mannequin": return _build_mannequin(dims, traits)
        "suit-of-armor": return _build_suit_of_armor(dims, traits)
        "sculpture": return _build_sculpture(dims, traits)
        "picture-frame": return _build_picture_frame(dims, traits)
        _:
            return _build_placeholder(dims, traits)

# === Builders: Seating ===

static func _build_dining_chair(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.45 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    # 4 legs (accent)
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Seat (primary), sits on top of legs
    var seat_w := 0.9 * dims.x
    var seat_h := 0.08 * dims.y
    var seat_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(seat_w, seat_h, seat_d),
        Vector3(dims.x / 2.0, leg_h + seat_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Back (primary), vertical panel at rear. Height chosen so leg+seat+back
    # never exceeds dims.y: 0.45 + 0.08 + 0.45 = 0.98 ≤ 1.0.
    var back_w := 0.9 * dims.x
    var back_h := 0.45 * dims.y
    var back_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, leg_h + seat_h + back_h / 2.0, back_d / 2.0),
        primary, mat))

    return root

static func _build_couch(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent) — low wide block
    var base_w := dims.x
    var base_h := 0.5 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Left armrest (accent)
    var arm_w := 0.1 * dims.x
    var arm_h := 0.8 * dims.y
    var arm_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(arm_w / 2.0, arm_h / 2.0, dims.z / 2.0),
        accent, mat))
    # Right armrest (accent)
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(dims.x - arm_w / 2.0, arm_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Back (primary). Sits on base (base_h = 0.5 dims.y); back_h = 0.5 dims.y
    # keeps base+back within dims.y envelope.
    var back_w := 0.8 * dims.x
    var back_h := 0.5 * dims.y
    var back_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, base_h + back_h / 2.0, back_d / 2.0),
        primary, mat))

    # Cushion strip (primary)
    var cushion_w := 0.8 * dims.x
    var cushion_h := 0.15 * dims.y
    var cushion_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(cushion_w, cushion_h, cushion_d),
        Vector3(dims.x / 2.0, base_h + cushion_h / 2.0, dims.z - cushion_d / 2.0),
        primary, mat))

    return root

static func _build_single_bed(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 4 legs (accent)
    var leg_w := 0.06 * dims.x
    var leg_d := 0.06 * dims.z
    var leg_h := 0.25 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Frame (accent) — thin slab bridging the legs
    var frame_w := dims.x
    var frame_h := 0.1 * dims.y
    var frame_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(frame_w, frame_h, frame_d),
        Vector3(dims.x / 2.0, leg_h + frame_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Mattress (primary)
    var mattress_w := 0.95 * dims.x
    var mattress_h := 0.45 * dims.y
    var mattress_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(mattress_w, mattress_h, mattress_d),
        Vector3(dims.x / 2.0, leg_h + frame_h + mattress_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Headboard (accent) — at +z end, extending up
    var hb_w := dims.x
    var hb_h := 0.95 * dims.y
    var hb_d := 0.05 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(hb_w, hb_h, hb_d),
        Vector3(dims.x / 2.0, hb_h / 2.0, dims.z - hb_d / 2.0),
        accent, mat))

    return root

static func _build_twin_bed(dims: Vector3, traits: Dictionary) -> Node3D:
    # Same composition as single-bed; aspect differs via FurnitureLayout.ASPECTS.
    return _build_single_bed(dims, traits)

# === Builders: Surface ===

static func _build_dinner_table(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    # 4 legs (accent)
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary)
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_side_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)

static func _build_coffee_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)

static func _build_regular_table(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dinner_table(dims, traits)

static func _build_palace_long_table(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Legs thicker (scales with elongation so corners aren't pinheads)
    var leg_w := 0.04 * dims.x
    var leg_d := 0.2 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.03 * dims.x
    var inset_z := 0.08 * dims.z

    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    var top_w := 0.98 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_desk(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var leg_w := 0.07 * dims.x
    var leg_d := 0.07 * dims.z
    var leg_h := 0.92 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z

    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary)
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Modesty panel (accent) — vertical plane behind knees
    var mp_w := 0.9 * dims.x
    var mp_h := 0.7 * dims.y
    var mp_d := 0.04 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(mp_w, mp_h, mp_d),
        Vector3(dims.x / 2.0, mp_h / 2.0, mp_d / 2.0),
        accent, mat))

    return root

# === Builders: Storage ===

static func _build_bookshelf(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    var upright_w := 0.05 * dims.x
    var upright_h := dims.y
    var upright_d := dims.z
    # Left upright (accent)
    root.add_child(_make_box_primitive(
        Vector3(upright_w, upright_h, upright_d),
        Vector3(upright_w / 2.0, upright_h / 2.0, upright_d / 2.0),
        accent, mat))
    # Right upright (accent)
    root.add_child(_make_box_primitive(
        Vector3(upright_w, upright_h, upright_d),
        Vector3(dims.x - upright_w / 2.0, upright_h / 2.0, upright_d / 2.0),
        accent, mat))

    # Back panel (accent)
    var back_w := dims.x
    var back_h := dims.y
    var back_d := 0.05 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(back_w, back_h, back_d),
        Vector3(dims.x / 2.0, dims.y / 2.0, back_d / 2.0),
        accent, mat))

    # 4 shelves (primary), distributed along dims.y
    var shelf_w := 0.9 * dims.x
    var shelf_h := 0.04 * dims.y
    var shelf_d := 0.85 * dims.z
    var y_fractions := [0.02, 0.35, 0.68, 0.96]
    for f in y_fractions:
        root.add_child(_make_box_primitive(
            Vector3(shelf_w, shelf_h, shelf_d),
            Vector3(dims.x / 2.0, f * dims.y + shelf_h / 2.0, dims.z / 2.0),
            primary, mat))

    return root

static func _build_book_stack(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 3 books stacked with jitter for visible banding
    var book_w := 0.9 * dims.x
    var book_d := 0.9 * dims.z
    var book_h := 0.3 * dims.y
    var x_jitter := [0.0, 0.03 * dims.x, -0.02 * dims.x]
    var z_jitter := [0.0, -0.01 * dims.z, 0.02 * dims.z]
    var colors := [primary, accent, primary]
    for i in 3:
        root.add_child(_make_box_primitive(
            Vector3(book_w, book_h, book_d),
            Vector3(dims.x / 2.0 + x_jitter[i], i * book_h + book_h / 2.0, dims.z / 2.0 + z_jitter[i]),
            colors[i], mat))

    return root

static func _build_magazine_stack(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Flat magazines — thinner (small y) and wider than books.
    var mag_w := 0.95 * dims.x
    var mag_d := 0.95 * dims.z
    var mag_h := 0.3 * dims.y
    var colors := [primary, accent, primary]
    for i in 3:
        root.add_child(_make_box_primitive(
            Vector3(mag_w, mag_h, mag_d),
            Vector3(dims.x / 2.0, i * mag_h + mag_h / 2.0, dims.z / 2.0),
            colors[i], mat))

    return root

static func _build_nightstand(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # 4 legs (accent) — taller than dining-chair legs, carry the top
    var leg_w := 0.1 * dims.x
    var leg_d := 0.1 * dims.z
    var leg_h := 0.9 * dims.y
    var inset_x := 0.05 * dims.x
    var inset_z := 0.05 * dims.z
    for i in 4:
        var px: float = (inset_x + leg_w / 2.0) if (i % 2 == 0) else (dims.x - inset_x - leg_w / 2.0)
        var pz: float = (inset_z + leg_d / 2.0) if (i < 2) else (dims.z - inset_z - leg_d / 2.0)
        root.add_child(_make_box_primitive(
            Vector3(leg_w, leg_h, leg_d),
            Vector3(px, leg_h / 2.0, pz),
            accent, mat))

    # Top (primary) — slab resting on legs
    var top_w := 0.95 * dims.x
    var top_h := 0.08 * dims.y
    var top_d := 0.95 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, leg_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Drawer face (primary) — thin panel between the front legs
    var drawer_w := 0.85 * dims.x
    var drawer_h := 0.5 * dims.y
    var drawer_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(drawer_w, drawer_h, drawer_d),
        Vector3(dims.x / 2.0, 0.35 * dims.y, dims.z - drawer_d / 2.0),
        primary, mat))

    return root

static func _build_dresser(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent)
    var base_w := dims.x
    var base_h := 0.05 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (accent)
    var body_w := dims.x
    var body_h := 0.88 * dims.y
    var body_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(body_w, body_h, body_d),
        Vector3(dims.x / 2.0, base_h + body_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Top (primary)
    var top_w := dims.x
    var top_h := 0.07 * dims.y
    var top_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, base_h + body_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # 3 drawer faces (primary), stacked on front
    var drawer_w := 0.9 * dims.x
    var drawer_h := 0.25 * dims.y
    var drawer_d := 0.05 * dims.z
    var drawer_y_fractions := [0.12, 0.42, 0.72]
    for f in drawer_y_fractions:
        root.add_child(_make_box_primitive(
            Vector3(drawer_w, drawer_h, drawer_d),
            Vector3(dims.x / 2.0, f * dims.y + drawer_h / 2.0, dims.z - drawer_d / 2.0),
            primary, mat))

    return root

static func _build_chest_of_drawers(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_dresser(dims, traits)

static func _build_wardrobe(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent)
    var base_w := dims.x
    var base_h := 0.04 * dims.y
    var base_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (accent)
    var body_w := dims.x
    var body_h := 0.9 * dims.y
    var body_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(body_w, body_h, body_d),
        Vector3(dims.x / 2.0, base_h + body_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Top (primary)
    var top_w := dims.x
    var top_h := 0.06 * dims.y
    var top_d := dims.z
    root.add_child(_make_box_primitive(
        Vector3(top_w, top_h, top_d),
        Vector3(dims.x / 2.0, base_h + body_h + top_h / 2.0, dims.z / 2.0),
        primary, mat))

    # 2 door faces (primary)
    var door_w := 0.48 * dims.x
    var door_h := 0.85 * dims.y
    var door_d := 0.05 * dims.z
    var door_y := base_h + door_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(door_w, door_h, door_d),
        Vector3(0.25 * dims.x, door_y, dims.z - door_d / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(door_w, door_h, door_d),
        Vector3(0.75 * dims.x, door_y, dims.z - door_d / 2.0),
        primary, mat))

    return root

static func _build_armoire(dims: Vector3, traits: Dictionary) -> Node3D:
    return _build_wardrobe(dims, traits)

# === Builders: Accent ===

static func _build_lamp(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base (accent) — flat box
    var base_w := 0.4 * dims.x
    var base_h := 0.05 * dims.y
    var base_d := 0.4 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Stem (accent) — cylinder
    var stem_radius: float = 0.05 * min(dims.x, dims.z)
    var stem_height := 0.7 * dims.y
    root.add_child(_make_cylinder_primitive(
        stem_radius, stem_height,
        Vector3(dims.x / 2.0, base_h + stem_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Shade (primary) — box at top
    var shade_w := 0.5 * dims.x
    var shade_h := 0.2 * dims.y
    var shade_d := 0.5 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(shade_w, shade_h, shade_d),
        Vector3(dims.x / 2.0, base_h + stem_height + shade_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_plant_pot(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pot (accent) — cylinder from floor to ~85% of height
    var pot_radius: float = 0.5 * min(dims.x, dims.z)
    var pot_height := 0.85 * dims.y
    root.add_child(_make_cylinder_primitive(
        pot_radius, pot_height,
        Vector3(dims.x / 2.0, pot_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Dirt cap (primary) — flat box on top of pot opening
    var cap_w := 0.85 * dims.x
    var cap_h := 0.1 * dims.y
    var cap_d := 0.85 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(cap_w, cap_h, cap_d),
        Vector3(dims.x / 2.0, pot_height - cap_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_vase(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var mat: String = traits.material

    # Body (primary) — wide cylinder for most of the height
    var body_radius: float = 0.48 * min(dims.x, dims.z)
    var body_height := 0.7 * dims.y
    root.add_child(_make_cylinder_primitive(
        body_radius, body_height,
        Vector3(dims.x / 2.0, body_height / 2.0, dims.z / 2.0),
        primary, mat))

    # Neck (primary) — narrower cylinder on top
    var neck_radius: float = 0.25 * min(dims.x, dims.z)
    var neck_height := 0.3 * dims.y
    root.add_child(_make_cylinder_primitive(
        neck_radius, neck_height,
        Vector3(dims.x / 2.0, body_height + neck_height / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_floor_plant(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pot (accent)
    var pot_radius: float = 0.25 * min(dims.x, dims.z)
    var pot_height := 0.2 * dims.y
    root.add_child(_make_cylinder_primitive(
        pot_radius, pot_height,
        Vector3(dims.x / 2.0, pot_height / 2.0, dims.z / 2.0),
        accent, mat))

    # Stem (accent) — thin vertical box above pot
    var stem_w := 0.08 * dims.x
    var stem_h := 0.4 * dims.y
    var stem_d := 0.08 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(stem_w, stem_h, stem_d),
        Vector3(dims.x / 2.0, pot_height + stem_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Foliage (primary) — fluffy box on top
    var foliage_w := 0.7 * dims.x
    var foliage_h := 0.4 * dims.y
    var foliage_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(foliage_w, foliage_h, foliage_d),
        Vector3(dims.x / 2.0, pot_height + stem_h + foliage_h / 2.0, dims.z / 2.0),
        primary, mat))

    return root

static func _build_mannequin(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base plate (accent) — short wide slab
    var base_w := 0.6 * dims.x
    var base_h := 0.03 * dims.y
    var base_d := 0.6 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Two legs (primary)
    var leg_w := 0.15 * dims.x
    var leg_h := 0.42 * dims.y
    var leg_d := 0.15 * dims.z
    var leg_y := base_h + leg_h / 2.0
    var leg_left_x := dims.x / 2.0 - 0.1 * dims.x
    var leg_right_x := dims.x / 2.0 + 0.1 * dims.x
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(leg_left_x, leg_y, dims.z / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(leg_right_x, leg_y, dims.z / 2.0),
        primary, mat))

    # Torso (primary)
    var torso_w := 0.4 * dims.x
    var torso_h := 0.3 * dims.y
    var torso_d := 0.2 * dims.z
    var torso_y := base_h + leg_h + torso_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(torso_w, torso_h, torso_d),
        Vector3(dims.x / 2.0, torso_y, dims.z / 2.0),
        primary, mat))

    # Head (primary) — sphere, radius clamped to fit shoulders
    var head_radius: float = min(0.08 * dims.y, 0.4 * min(dims.x, dims.z))
    var head_y := base_h + leg_h + torso_h + head_radius
    root.add_child(_make_sphere_primitive(
        head_radius,
        Vector3(dims.x / 2.0, head_y, dims.z / 2.0),
        primary, mat))

    return root

static func _build_suit_of_armor(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Base plate (accent)
    var base_w := 0.7 * dims.x
    var base_h := 0.03 * dims.y
    var base_d := 0.7 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(base_w, base_h, base_d),
        Vector3(dims.x / 2.0, base_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Legs — 2 narrow boxes (primary)
    var leg_w := 0.18 * dims.x
    var leg_h := 0.4 * dims.y
    var leg_d := 0.18 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(0.35 * dims.x, base_h + leg_h / 2.0, dims.z / 2.0),
        primary, mat))
    root.add_child(_make_box_primitive(
        Vector3(leg_w, leg_h, leg_d),
        Vector3(0.65 * dims.x, base_h + leg_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Torso (primary)
    var torso_w := 0.5 * dims.x
    var torso_h := 0.3 * dims.y
    var torso_d := 0.25 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(torso_w, torso_h, torso_d),
        Vector3(dims.x / 2.0, base_h + leg_h + torso_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Arm strip (primary) — wider than torso, placed at shoulder height (top of torso)
    var arm_w := 0.85 * dims.x
    var arm_h := 0.1 * dims.y
    var arm_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(arm_w, arm_h, arm_d),
        Vector3(dims.x / 2.0, base_h + leg_h + torso_h - arm_h / 2.0, dims.z / 2.0),
        primary, mat))

    # Helm (primary sphere)
    var helm_radius: float = min(0.06 * dims.y, 0.35 * min(dims.x, dims.z))
    var helm_y := base_h + leg_h + torso_h + helm_radius
    root.add_child(_make_sphere_primitive(
        helm_radius,
        Vector3(dims.x / 2.0, helm_y, dims.z / 2.0),
        primary, mat))

    return root

static func _build_picture_frame(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Frame (accent) — thick border with a shallow z extent
    var frame_w := 0.9 * dims.x
    var frame_h := 0.9 * dims.y
    var frame_d := 0.4 * dims.z
    var frame_y := 0.1 * dims.y + frame_h / 2.0
    root.add_child(_make_box_primitive(
        Vector3(frame_w, frame_h, frame_d),
        Vector3(dims.x / 2.0, frame_y, dims.z - frame_d / 2.0),
        accent, mat))

    # Canvas (primary) — smaller box centered on frame's front face
    var canvas_w := 0.8 * dims.x
    var canvas_h := 0.8 * dims.y
    var canvas_d := 0.2 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(canvas_w, canvas_h, canvas_d),
        Vector3(dims.x / 2.0, frame_y, dims.z - frame_d - canvas_d / 2.0),
        primary, mat))

    # Kickstand (accent) — thin vertical box at bottom back
    var kick_w := 0.1 * dims.x
    var kick_h := 0.3 * dims.y
    var kick_d := 0.9 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(kick_w, kick_h, kick_d),
        Vector3(dims.x / 2.0, kick_h / 2.0, dims.z / 2.0),
        accent, mat))

    return root

static func _build_sculpture(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    var primary := Color(traits.primary_color)
    var accent := Color(traits.accent_color)
    var mat: String = traits.material

    # Pedestal (accent) — box bottom third of dims.y
    var ped_w := 0.8 * dims.x
    var ped_h := 0.4 * dims.y
    var ped_d := 0.8 * dims.z
    root.add_child(_make_box_primitive(
        Vector3(ped_w, ped_h, ped_d),
        Vector3(dims.x / 2.0, ped_h / 2.0, dims.z / 2.0),
        accent, mat))

    # Body (primary) — sphere centered above pedestal
    var body_radius: float = min(0.25 * dims.y, 0.4 * min(dims.x, dims.z))
    var body_y := ped_h + body_radius
    root.add_child(_make_sphere_primitive(
        body_radius,
        Vector3(dims.x / 2.0, body_y, dims.z / 2.0),
        primary, mat))

    # Spire (primary) — narrow cylinder extending up from body
    var spire_radius: float = 0.08 * min(dims.x, dims.z)
    var remaining_h: float = max(dims.y - ped_h - 2.0 * body_radius, 0.0)
    var spire_height: float = 0.8 * remaining_h
    var spire_y := ped_h + 2.0 * body_radius + spire_height / 2.0
    root.add_child(_make_cylinder_primitive(
        spire_radius, spire_height,
        Vector3(dims.x / 2.0, spire_y, dims.z / 2.0),
        primary, mat))

    return root

# === Builders: fallback ===

# Single family-colored prism + label. Used when item_name is unknown.
# The body MeshInstance3D is named "Body" to preserve compatibility with
# existing tests that locate it by name.
static func _build_placeholder(dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    root.name = "Furniture_placeholder"
    var family_color := _resolve_family_color(traits.get("family", "Seating"))
    var mat: String = traits.get("material", "oak-light")
    var body := _make_box_primitive(
        dims,
        Vector3(dims.x / 2.0, dims.y / 2.0, dims.z / 2.0),
        family_color, mat)
    body.name = "Body"
    root.add_child(body)
    return root

# === Primitive helpers ===

static func _make_box_primitive(size: Vector3, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

static func _make_cylinder_primitive(radius: float, height: float, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

static func _make_sphere_primitive(radius: float, position: Vector3, color: Color, material: String) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mi.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = _material_roughness(material)
    mi.material_override = mat
    mi.position = position
    return mi

# === Label + wear (hoisted from old build_placeholder) ===

static func _attach_label(root: Node3D, item_name: String, dims: Vector3, label_scale: float) -> void:
    if label_scale <= 0.0:
        return
    var label := Label3D.new()
    label.name = "ItemLabel"
    label.text = item_name
    label.pixel_size = 0.02 * label_scale
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    # Discard transparent quad pixels so only the text glyphs show — no
    # visible rectangular backdrop around the label.
    label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
    label.position = Vector3(dims.x / 2.0, dims.y + 0.3, dims.z / 2.0)
    root.add_child(label)

static func _apply_wear(root: Node3D, dims: Vector3, traits: Dictionary) -> void:
    if traits.get("wear", "") != "abandoned":
        return
    # Dust layer + cobweb geometry removed — with most functions uncalled, the
    # translucent dust quads covered half the palace. Desaturation alone now
    # carries the "abandoned" signal. _attach_dust_layer / _attach_cobweb kept
    # in the file for potential per-family revival.
    for child in root.get_children():
        if not (child is MeshInstance3D):
            continue
        var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
        if mat != null:
            mat.albedo_color = _desaturate(mat.albedo_color, 0.65)

# === Existing helpers (unchanged behaviour) ===

static func _resolve_family_color(family: String) -> Color:
    var hex: String = _FurnitureTraits.FAMILY_BASE_COLOR.get(family, "#888888")
    return Color(hex)

static func _material_roughness(material: String) -> float:
    if material.begins_with("painted") or material == "matte":
        return 0.9
    if material == "lacquer-red":
        return 0.2
    if material == "marble" or material == "brass" or material == "steel":
        return 0.3
    return 0.6

static func _desaturate(c: Color, amount: float) -> Color:
    var grey = (c.r + c.g + c.b) / 3.0
    return Color(lerp(c.r, grey, amount), lerp(c.g, grey, amount), lerp(c.b, grey, amount), c.a)

static func _attach_dust_layer(root: Node3D, dims: Vector3) -> void:
    var dust := MeshInstance3D.new()
    dust.name = "DustLayer"
    var m := BoxMesh.new()
    m.size = Vector3(dims.x * 0.95, 0.02, dims.z * 0.95)
    dust.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.7, 0.68, 0.6, 0.55)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust.material_override = mat
    dust.position = Vector3(dims.x / 2.0, dims.y + 0.01, dims.z / 2.0)
    root.add_child(dust)

static func _attach_cobweb(root: Node3D, dims: Vector3) -> void:
    var web := MeshInstance3D.new()
    web.name = "Cobweb"
    var m := ImmediateMesh.new()
    m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    m.surface_add_vertex(Vector3(0, dims.y, 0))
    m.surface_add_vertex(Vector3(0.3, dims.y - 0.05, 0))
    m.surface_add_vertex(Vector3(0, dims.y - 0.2, 0))
    m.surface_add_vertex(Vector3(dims.x, dims.y, dims.z))
    m.surface_add_vertex(Vector3(dims.x - 0.3, dims.y - 0.05, dims.z))
    m.surface_add_vertex(Vector3(dims.x, dims.y - 0.2, dims.z))
    m.surface_end()
    web.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1.0, 1.0, 1.0, 0.35)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    web.material_override = mat
    root.add_child(web)
