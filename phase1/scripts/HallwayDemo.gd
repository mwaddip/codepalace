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
    var cam = load("res://scripts/CameraController.gd").new()
    add_child(cam)  # must be in tree before orbit math runs
    var centre = Vector3(ROOM_W / 2.0, ROOM_H / 2.0, ROOM_D / 2.0)
    var extent = max(ROOM_W, ROOM_D)
    cam.set_orbit(centre, extent * 1.5, extent * 1.3)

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

# Wall layout: the room interior occupies x in [0, ROOM_W], y in [0, ROOM_H],
# z in [0, ROOM_D]. Walls sit OUTSIDE that interior box. North/south walls
# extend the full width plus WALL_T on each side so they cover the corners;
# east/west walls only span z in [0, ROOM_D] (their north/south ends meet
# the inside faces of the N/S walls). This gives clean 90° corners with no
# overlap and no gap.
func _build_walls_with_doors() -> void:
    # North wall: outer face at z = -WALL_T, inner face at z = 0
    _place_wall(
        Vector3(ROOM_W / 2.0, ROOM_H / 2.0, -WALL_T / 2.0),
        Vector3(ROOM_W + 2.0 * WALL_T, ROOM_H, WALL_T)
    )
    # South wall: outer face at z = ROOM_D + WALL_T, inner face at z = ROOM_D
    _place_wall(
        Vector3(ROOM_W / 2.0, ROOM_H / 2.0, ROOM_D + WALL_T / 2.0),
        Vector3(ROOM_W + 2.0 * WALL_T, ROOM_H, WALL_T)
    )

    # East wall: outer face at x = ROOM_W + WALL_T, inner face at x = ROOM_W
    _build_wall_with_door_gap(ROOM_W + WALL_T / 2.0)
    # West wall: outer face at x = -WALL_T, inner face at x = 0
    _build_wall_with_door_gap(-WALL_T / 2.0)

# Builds a N/S-running wall centred at x_centre. Splits around the door gap
# (centred at z = ROOM_D/2) and adds a lintel above the opening.
func _build_wall_with_door_gap(x_centre: float) -> void:
    var door_z = ROOM_D / 2.0 + DOOR_Z_OFFSET
    var left_end  = door_z - DOOR_W / 2.0
    var right_start = door_z + DOOR_W / 2.0

    # Segment before the door (z in [0, left_end])
    if left_end > 0.0:
        var len1 = left_end
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, len1 / 2.0),
            Vector3(WALL_T, ROOM_H, len1)
        )
    # Segment after the door (z in [right_start, ROOM_D])
    if right_start < ROOM_D:
        var len2 = ROOM_D - right_start
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, right_start + len2 / 2.0),
            Vector3(WALL_T, ROOM_H, len2)
        )
    # Lintel above the door (y in [DOOR_H, ROOM_H])
    if DOOR_H < ROOM_H:
        var lintel_h = ROOM_H - DOOR_H
        _place_wall(
            Vector3(x_centre, DOOR_H + lintel_h / 2.0, door_z),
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

# Interior safe-placement helper: given a centred footprint (x,z,size_x,size_z),
# returns a position with that footprint fully inside the interior [0,ROOM_W] ×
# [0,ROOM_D] and at least `margin` away from any wall.
func _inside(pos_x: float, pos_z: float, _sx: float, _sz: float) -> Vector2:
    return Vector2(pos_x, pos_z)  # trust caller; here only for future checks

func _build_sample_contents() -> void:
    var margin = 0.3
    # Cardboard box against the NW corner of the room interior
    var box1 = Vector3(2.8, 2.6, 2.4)
    _place_solid(
        Vector3(box1.x / 2.0 + margin, box1.y / 2.0, box1.z / 2.0 + margin),
        box1, C_BOX
    )
    # Sealed crate tucked against the east wall, further down the corridor
    var box2 = Vector3(3.0, 3.0, 3.0)
    _place_solid(
        Vector3(ROOM_W - box2.x / 2.0 - margin, box2.y / 2.0, 8.0),
        box2, C_SEAL
    )
    # Chair (seat + back) roughly mid-hallway
    var chair_pos = Vector3(ROOM_W / 2.0 - 1.6, 0.0, ROOM_D / 2.0 + 1.0)
    _place_solid(chair_pos + Vector3(0, 0.4, 0), Vector3(1.0, 0.8, 1.0), C_FURN)           # seat
    _place_solid(chair_pos + Vector3(0, 1.3, -0.4), Vector3(1.0, 1.4, 0.15), C_FURN)       # back
    # Desk beside the chair
    var desk_pos = Vector3(ROOM_W / 2.0 + 1.4, 0.0, ROOM_D / 2.0 + 1.0)
    _place_solid(desk_pos + Vector3(0, 1.6, 0), Vector3(2.2, 0.15, 1.2), C_FURN)           # top
    _place_solid(desk_pos + Vector3(-0.95, 0.8, -0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3( 0.95, 0.8, -0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3(-0.95, 0.8,  0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    _place_solid(desk_pos + Vector3( 0.95, 0.8,  0.5), Vector3(0.2, 1.6, 0.2), C_FURN)
    # Stool toward the south end
    _place_solid(
        Vector3(ROOM_W / 2.0, 0.45, ROOM_D - 3.0),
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
