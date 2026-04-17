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
    # Body — single colored box mesh.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = dims
    body.mesh = bm
    body.position = Vector3(dims.y / 2.0, dims.z / 2.0, dims.x / 2.0)  # center within local frame
    var color: Color = GRAIN_COLORS.get(traits.grain, Color(0.78, 0.62, 0.40))
    body.material_override = _mat(color, 0.85)
    root.add_child(body)

    # Open-top interior cap: a darker rectangle slightly inset from the top face.
    var interior := MeshInstance3D.new()
    var inset := 0.10
    var ibm := BoxMesh.new()
    ibm.size = Vector3(max(dims.y - 2.0 * inset, 0.01), 0.04, max(dims.x - 2.0 * inset, 0.01))
    interior.mesh = ibm
    interior.position = Vector3(dims.y / 2.0, dims.z - 0.02, dims.x / 2.0)
    interior.material_override = _mat(Color(0.16, 0.11, 0.07), 0.95)
    root.add_child(interior)

    # Tape strip across the front face when traits.seal == "taped".
    if traits.seal == "taped":
        var tape := MeshInstance3D.new()
        var tbm := BoxMesh.new()
        tbm.size = Vector3(0.02, dims.z * 0.18, dims.x)
        tape.mesh = tbm
        tape.position = Vector3(0.0, dims.z * 0.55, dims.x / 2.0)
        tape.material_override = _mat(TAPE_COLOR, 0.7)
        root.add_child(tape)

    # Label3D on the front face (the face at local x = 0, facing -X).
    if label != "":
        var l := Label3D.new()
        l.text = label
        l.position = Vector3(-0.01, dims.z / 2.0, dims.x / 2.0)
        # Face -X (front of box).
        l.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
        l.pixel_size = clamp(dims.z / 200.0, 0.01, 0.06)
        l.modulate = Color(0.18, 0.13, 0.08)
        l.no_depth_test = false
        root.add_child(l)

    return root

func _build_sealed(root: Node3D, dims: Vector3, traits: Dictionary, label: String) -> Node3D:
    # Body — wooden box, darker than cardboard.
    var body := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = dims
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

    # Hazard-stencil label panel — yellow border rectangle with the text.
    if label != "":
        var panel := MeshInstance3D.new()
        var pbm := BoxMesh.new()
        var panel_w: float = min(dims.z * 0.55, dims.x * 0.6)
        var panel_h: float = dims.z * 0.22
        pbm.size = Vector3(0.005, panel_h, panel_w)
        panel.mesh = pbm
        panel.position = Vector3(-0.01, dims.z * 0.45, dims.x / 2.0)
        var hazard := _mat(Color(0.05, 0.04, 0.03), 1.0)
        panel.material_override = hazard
        root.add_child(panel)

        var l := Label3D.new()
        l.text = "WASM\n" + label
        l.position = Vector3(-0.02, dims.z * 0.45, dims.x / 2.0)
        l.basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)
        l.pixel_size = clamp(dims.z / 220.0, 0.01, 0.05)
        l.modulate = Color(0.92, 0.74, 0.18)
        l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        root.add_child(l)

    return root

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    return m
