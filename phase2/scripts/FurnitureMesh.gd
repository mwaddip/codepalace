# Phase 2.5 furniture mesh builder. v1 ships a single placeholder builder
# (family-colored prism + Label3D + optional wear overlay). Phase 2.5.1 swaps
# the dispatcher body for 24 per-item silhouette builders; the
# `build(item_name, dims, traits)` signature is stable across phases.
extends RefCounted

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Entry point — consumers call this only. v1 dispatches to build_placeholder.
# label_scale: multiplier on Label3D.pixel_size (1.0 default, 0 hides).
static func build(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    return build_placeholder(item_name, dims, traits, label_scale)

static func build_placeholder(item_name: String, dims: Vector3, traits: Dictionary, label_scale: float = 1.0) -> Node3D:
    var root := Node3D.new()
    root.name = "Furniture_" + item_name

    var body := MeshInstance3D.new()
    body.name = "Body"
    var mesh := BoxMesh.new()
    mesh.size = dims
    body.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = _resolve_family_color(traits.get("family", "Seating"))
    mat.roughness = _material_roughness(traits.get("material", "oak-light"))
    body.material_override = mat
    body.position = Vector3(dims.x / 2.0, dims.y / 2.0, dims.z / 2.0)
    root.add_child(body)

    # Tabletop plant — a small Accent-colored vase-ish prism sitting on the
    # top centre of any Surface-family item. Read the height back so the
    # Label3D can clear the plant rather than hide behind it.
    var plant_height: float = 0.0
    if traits.get("family", "") == "Surface":
        plant_height = _attach_tabletop_plant(root, dims)

    if label_scale > 0.0:
        var label := Label3D.new()
        label.name = "ItemLabel"
        label.text = item_name
        label.pixel_size = 0.02 * label_scale
        label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        label.position = Vector3(dims.x / 2.0, dims.y + plant_height + 0.3, dims.z / 2.0)
        root.add_child(label)

    if traits.get("wear", "") == "abandoned":
        _attach_dust_layer(root, dims)
        _attach_cobweb(root, dims)
        mat.albedo_color = _desaturate(mat.albedo_color, 0.65)

    return root

# --- helpers ---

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

# Plant-pot / vase on a table top. Scales with the table (capped so tiny
# tables don't host tiny plants below visibility). Returns the plant's
# height so the caller can position the Label3D above it.
static func _attach_tabletop_plant(root: Node3D, dims: Vector3) -> float:
    var plant := MeshInstance3D.new()
    plant.name = "TabletopPlant"
    var plant_w: float = clamp(dims.x * 0.25, 0.25, 0.55)
    var plant_d: float = clamp(dims.z * 0.25, 0.25, 0.55)
    var plant_h: float = clamp(min(dims.x, dims.z) * 0.4, 0.3, 0.8)
    var m := BoxMesh.new()
    m.size = Vector3(plant_w, plant_h, plant_d)
    plant.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(_FurnitureTraits.FAMILY_BASE_COLOR.get("Accent", "#7a8866"))
    mat.roughness = 0.75
    plant.material_override = mat
    plant.position = Vector3(
        dims.x / 2.0,
        dims.y + plant_h / 2.0,
        dims.z / 2.0,
    )
    root.add_child(plant)
    return plant_h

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
