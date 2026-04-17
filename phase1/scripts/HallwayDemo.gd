# Visual template for what a CodePalace room should look like.
# Built from scratch with no data driving it — tweak the constants below
# and re-run to iterate on materials, lighting, wall thickness, door size.
#
# Once the look is right, port these choices back into Room.gd / Box.gd /
# Furniture.gd so the canonical scene inherits the same visual language.
extends Node3D

# --- Room dimensions (world units, not voxels) ---
const ROOM_W: float  = 8.0    # width (east-west, cross-section)
const ROOM_H: float  = 8.0    # height (ceiling)
const ROOM_D: float  = 30.0   # depth (north-south, hallway length) — ~3.75:1
const WALL_T: float  = 0.4    # wall thickness
const FLOOR_T: float = 0.1    # floor thickness

# --- Door dimensions ---
const DOOR_W: float = 1.8     # door opening width
const DOOR_H: float = 3.0     # door opening height; room height - DOOR_H = lintel
const DOOR_Z_OFFSET: float = 0.0  # door centred along the east/west wall

# --- Colours ---
const C_FLOOR = Color(0.48, 0.37, 0.25)   # warm wood
const C_WALL  = Color(0.86, 0.80, 0.72)   # warm beige
const C_BOX   = Color(0.72, 0.56, 0.38)   # cardboard
const C_SEAL  = Color(0.15, 0.15, 0.18)   # sealed crate (dark)
const C_FURN  = Color(0.55, 0.40, 0.25)   # dark wood furniture

func _ready() -> void:
    _setup_world_env()
    _setup_camera()
    _setup_light()
    _build_floor()
    _build_walls_with_doors()
    _build_sample_contents()

# ---------- world/environment ----------

func _setup_world_env() -> void:
    var env = Environment.new()
    env.background_mode = Environment.BG_CLEAR_COLOR
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.58, 0.62, 0.68)
    env.ambient_light_energy = 0.55
    var we = WorldEnvironment.new()
    we.environment = env
    add_child(we)

func _setup_light() -> void:
    var light = DirectionalLight3D.new()
    # Angle chosen so shadows fall into the room from the doors' direction
    light.rotation_degrees = Vector3(-58, 32, 0)
    light.light_energy = 1.2
    light.shadow_enabled = true
    add_child(light)

func _setup_camera() -> void:
    var cam = Camera3D.new()
    cam.projection = Camera3D.PROJECTION_ORTHOGONAL
    var centre = Vector3(ROOM_W / 2.0, 0, ROOM_D / 2.0)
    var dist = max(ROOM_W, ROOM_D) * 1.2
    cam.position = centre + Vector3(dist, dist, dist)
    cam.size = max(ROOM_W, ROOM_D) * 1.3
    add_child(cam)  # must be in tree before look_at uses global_position
    cam.look_at(centre, Vector3.UP)

# ---------- floor ----------

func _build_floor() -> void:
    var f = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(ROOM_W, FLOOR_T, ROOM_D)
    f.mesh = bm
    f.position = Vector3(ROOM_W / 2.0, -FLOOR_T / 2.0, ROOM_D / 2.0)
    f.material_override = _mat(C_FLOOR)
    add_child(f)

# ---------- walls ----------
# North and south walls are solid. East and west walls have a door gap
# centred vertically on the wall, with a lintel above it.

func _build_walls_with_doors() -> void:
    # Solid walls at z=0 (north) and z=ROOM_D (south)
    _place_wall(
        Vector3(ROOM_W / 2.0, ROOM_H / 2.0, 0.0),
        Vector3(ROOM_W + WALL_T * 2.0, ROOM_H, WALL_T)
    )
    _place_wall(
        Vector3(ROOM_W / 2.0, ROOM_H / 2.0, ROOM_D),
        Vector3(ROOM_W + WALL_T * 2.0, ROOM_H, WALL_T)
    )

    # East wall (x=ROOM_W) with door gap centred at z = ROOM_D/2
    _build_wall_with_door_gap(ROOM_W, 1.0)  # side = +1 (east)
    # West wall (x=0) with door gap centred at z = ROOM_D/2
    _build_wall_with_door_gap(0.0, -1.0)    # side = -1 (west)

# side = +1 for east, -1 for west. x_plane is the wall's x coordinate.
func _build_wall_with_door_gap(x_plane: float, _side: float) -> void:
    var door_z = ROOM_D / 2.0 + DOOR_Z_OFFSET
    var left_end  = door_z - DOOR_W / 2.0
    var right_start = door_z + DOOR_W / 2.0

    # Segment before the door (z in [0, left_end])
    if left_end > 0.0:
        var len1 = left_end
        _place_wall(
            Vector3(x_plane, ROOM_H / 2.0, len1 / 2.0),
            Vector3(WALL_T, ROOM_H, len1)
        )
    # Segment after the door (z in [right_start, ROOM_D])
    if right_start < ROOM_D:
        var len2 = ROOM_D - right_start
        _place_wall(
            Vector3(x_plane, ROOM_H / 2.0, right_start + len2 / 2.0),
            Vector3(WALL_T, ROOM_H, len2)
        )
    # Lintel above the door (y in [DOOR_H, ROOM_H])
    if DOOR_H < ROOM_H:
        var lintel_h = ROOM_H - DOOR_H
        _place_wall(
            Vector3(x_plane, DOOR_H + lintel_h / 2.0, door_z),
            Vector3(WALL_T, lintel_h, DOOR_W)
        )

func _place_wall(centre: Vector3, size: Vector3) -> void:
    var w = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    w.mesh = bm
    w.position = centre
    w.material_override = _mat(C_WALL)
    add_child(w)

# ---------- sample contents ----------
# One regular box against the north wall, one sealed crate against the
# south wall, and a couple of furniture pieces in between. No data —
# just placeholders so you can see the scale of box vs furniture.

func _build_sample_contents() -> void:
    # Regular (cardboard) box against the north wall
    var box_size = Vector3(3.0, 3.0, 3.0)
    _place_solid(
        Vector3(ROOM_W / 2.0 - 3.5, box_size.y / 2.0, box_size.z / 2.0 + 0.8),
        box_size,
        C_BOX
    )
    # Sealed crate against the north wall, next to the regular box
    var seal_size = Vector3(3.5, 3.5, 3.5)
    _place_solid(
        Vector3(ROOM_W / 2.0 + 1.2, seal_size.y / 2.0, seal_size.z / 2.0 + 0.8),
        seal_size,
        C_SEAL
    )
    # A chair (seat + back) in the middle
    var chair_pos = Vector3(ROOM_W / 2.0 - 2.0, 0.0, ROOM_D / 2.0 + 3.0)
    _place_solid(chair_pos + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0), C_FURN)           # seat
    _place_solid(chair_pos + Vector3(0, 1.3, -0.4), Vector3(1.0, 1.4, 0.15), C_FURN)       # back
    # A desk beside the chair
    var desk_pos = Vector3(ROOM_W / 2.0 + 1.0, 0.0, ROOM_D / 2.0 + 3.0)
    _place_solid(desk_pos + Vector3(0, 1.6, 0), Vector3(2.5, 0.15, 1.2), C_FURN)           # top
    _place_solid(desk_pos + Vector3(-1.1, 0.8, -0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3( 1.1, 0.8, -0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3(-1.1, 0.8,  0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3( 1.1, 0.8,  0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    # A stool near the south end
    _place_solid(
        Vector3(ROOM_W / 2.0, 0.45, ROOM_D - 3.5),
        Vector3(1.0, 0.9, 1.0),
        C_FURN
    )

func _place_solid(centre: Vector3, size: Vector3, color: Color) -> void:
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    m.mesh = bm
    m.position = centre
    m.material_override = _mat(color)
    add_child(m)

# ---------- helper ----------

func _mat(color: Color) -> StandardMaterial3D:
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.75
    return mat
