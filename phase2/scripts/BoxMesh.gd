# Builds Godot meshes for a single box. Two visual variants:
#   - open box (cardboard, label, optional tape strip)
#   - sealed crate (wooden planks, iron straps, hazard label) — Task 9
# Pure rendering; takes resolved trait values, not dep ids.
extends RefCounted

const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# Maps grain palette entries to albedo colors.
const GRAIN_COLORS = {
    "cardboard-light":  Color(0.86, 0.72, 0.50),
    "cardboard-medium": Color(0.78, 0.62, 0.40),
    "cardboard-dark":   Color(0.65, 0.50, 0.32),
    "kraft":            Color(0.74, 0.58, 0.36),
    "pine":             Color(0.76, 0.62, 0.40),
    "oak-light":        Color(0.66, 0.50, 0.32),
    "oak-dark":         Color(0.45, 0.32, 0.20),
    "walnut":           Color(0.34, 0.22, 0.14),
    "mahogany":         Color(0.40, 0.20, 0.14),
    "plywood":          Color(0.78, 0.66, 0.46),
    "particle-board":   Color(0.62, 0.52, 0.40),
    "plastic-blue":     Color(0.32, 0.40, 0.62),
    "plastic-grey":     Color(0.55, 0.56, 0.58),
    "plastic-white":    Color(0.85, 0.85, 0.84),
    "metal-grey":       Color(0.50, 0.52, 0.56),
    "metal-rust":       Color(0.55, 0.32, 0.20),
}

const TAPE_COLOR := Color(0.80, 0.74, 0.55)  # generic tape; refined by strap palette later

# Builds one box. Returns a Node3D rooted at the box's near-left-bottom corner
# (so the caller can `node.position = layout.position` directly).
#
# dims  : Vector3(width_along_wall, depth_into_room, height)
# traits: from BoxTraits.traits_for
# label : the dep id / label string (may be empty)
func build(dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    var root := Node3D.new()

    # Sealed crates use a different builder (Task 9).
    if traits.seal == "sealed-WASM":
        return _build_sealed(root, dims, traits, label)

    return _build_open(root, dims, traits, label)

func _build_open(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Convention:
    #   dims.x = width along the back wall (maps to Godot Z)
    #   dims.y = depth into the room        (maps to Godot X)
    #   dims.z = height                     (maps to Godot Y, up)
    # Local origin is at the box's near-left-bottom corner.
    # All meshes/labels positioned in Godot's (X=depth, Y=height, Z=along-wall).
    #
    # Body — single colored box mesh.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(dims.y, dims.z, dims.x)
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)
    var color: Color = GRAIN_COLORS.get(traits.grain, Color(0.78, 0.62, 0.40))
    body.material_override = _mat(color, 0.85)
    root.add_child(body)

    # Tape cross — packing-tape pattern that wraps from the top down both
    # sides it crosses. "along" runs along the wall direction (Godot Z),
    # wrapping over the two wall-perpendicular faces (z=0 and z=dims.x).
    # "across" runs into the depth direction (Godot X), wrapping over the
    # front and back faces (x=0 and x=dims.y).
    var tape_mat := _mat(TAPE_COLOR, 0.7)

    # Tape "along" — top run + wraps on the two wall-end faces.
    _add_mesh(root, Vector3(dims.y * 0.18, 0.03, dims.x * 0.98),
        Vector3(dims.y / 2.0, dims.z + 0.005, dims.x / 2.0), tape_mat)
    _add_mesh(root, Vector3(dims.y * 0.18, dims.z, 0.03),
        Vector3(dims.y / 2.0, dims.z / 2.0, -0.005), tape_mat)
    _add_mesh(root, Vector3(dims.y * 0.18, dims.z, 0.03),
        Vector3(dims.y / 2.0, dims.z / 2.0, dims.x + 0.005), tape_mat)

    # Tape "across" — top run + wraps on the front and back faces.
    _add_mesh(root, Vector3(dims.y * 0.98, 0.03, dims.x * 0.18),
        Vector3(dims.y / 2.0, dims.z + 0.005, dims.x / 2.0), tape_mat)
    _add_mesh(root, Vector3(0.03, dims.z, dims.x * 0.18),
        Vector3(-0.005, dims.z / 2.0, dims.x / 2.0), tape_mat)
    _add_mesh(root, Vector3(0.03, dims.z, dims.x * 0.18),
        Vector3(dims.y + 0.005, dims.z / 2.0, dims.x / 2.0), tape_mat)

    # Label3D flat on the top face, rotated to the iso-diagonal so it reads
    # consistently with the room floor labels in PalaceRenderer.
    if label != "":
        _place_top_label(root, dims, label, Color(0.18, 0.13, 0.08))

    return root

func _build_sealed(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Same axis convention as _build_open.
    # Body — wooden box, darker than cardboard.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = Vector3(dims.y, dims.z, dims.x)
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)
    var wood: Color = GRAIN_COLORS.get(traits.grain, Color(0.40, 0.26, 0.16))
    # Force wood-tone darker if grain trait would be cardboard.
    if String(traits.grain).begins_with("cardboard"):
        wood = Color(0.40, 0.26, 0.16)
    body.material_override = _mat(wood, 0.92)
    root.add_child(body)

    # Vertical plank ridges on the front face — three thin protruding bars.
    var plank_count := 3
    for i in range(1, plank_count + 1):
        var ridge := MeshInstance3D.new()
        var rbm := BoxMesh.new()
        rbm.size = Vector3(0.02, dims.z * 0.96, 0.04)
        ridge.mesh = rbm
        var z_pos = dims.x * (float(i) / float(plank_count + 1))
        ridge.position = Vector3(0.0, dims.z / 2.0, z_pos)
        ridge.material_override = _mat(wood.darkened(0.35), 0.95)
        root.add_child(ridge)

    # Iron straps on the top — two thin dark bars across the depth.
    for s in [0.30, 0.70]:
        var strap := MeshInstance3D.new()
        var sbm := BoxMesh.new()
        sbm.size = Vector3(dims.y * 0.96, 0.04, 0.10)
        strap.mesh = sbm
        strap.position = Vector3(dims.y / 2.0, dims.z + 0.01, dims.x * s)
        strap.material_override = _mat(Color(0.10, 0.08, 0.06), 0.55)
        root.add_child(strap)

    # Hazard-stencil label on the top face — yellow "WASM / <dep>" reading
    # along the iso-diagonal like the room floor labels.
    if label != "":
        _place_top_label(root, dims, "WASM\n" + label, Color(0.92, 0.74, 0.18))

    return root

# Places a Label3D flat on the top face of the box, rotated to the iso-diagonal
# so it reads consistently with PalaceRenderer's room floor labels.
func _place_top_label(root: Node3D, dims: Vector3, text: String, modulate: Color) -> void:
    var l := Label3D.new()
    l.text = text
    # Above the top tape (which sits at dims.z + 0.005 with thickness 0.03),
    # so the label is never hidden behind the tape cross.
    l.position = Vector3(dims.y / 2.0, dims.z + 0.05, dims.x / 2.0)
    # Lay flat on top, reading along iso-diagonal (matches room floor labels).
    var reading := Vector3(0.7071, 0, -0.7071)
    var normal := Vector3.UP
    var up_on_top := normal.cross(reading)
    l.basis = Basis(reading, up_on_top, normal)
    # Scale label with the top face's shorter axis so it fits without
    # overflowing. pixel_size of 1 voxel / 40 px reads legibly from walking-height
    # zoom-outs and stays readable at zoom-in without being cartoonish.
    var top_side: float = min(dims.x, dims.y)
    l.pixel_size = clamp(top_side / 40.0, 0.02, 0.18)
    l.modulate = modulate
    # White outline contrasts against any box grain colour.
    l.outline_size = 12
    l.outline_modulate = Color(1.0, 1.0, 1.0, 0.85)
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
    root.add_child(l)

func _add_mesh(parent: Node3D, size: Vector3, position: Vector3, mat: StandardMaterial3D) -> void:
    var node := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    node.mesh = bm
    node.position = position
    node.material_override = mat
    parent.add_child(node)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    return m
