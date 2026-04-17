# Visual template for what a CodePalace room should look like.
# Built from scratch with no data driving it — tweak the constants below
# and re-run to iterate on materials, lighting, wall thickness, door size.
#
# Architectural model:
# - The hallway is made of NUM_ROOMS door-slots, grouped in hallParts.
# - Each hallPart is HALL_PART_LEN long and has one door on each long side
#   (east and west), so it serves two neighbouring rooms.
# - A hallway with NUM_ROOMS rooms uses ceil(NUM_ROOMS / 2) hallParts; if
#   NUM_ROOMS is odd, the last door slot (west of the last hallPart) is
#   omitted — wall renders solid there.
# - The short sides (north and south) always have a single centred door,
#   acting as the hallway entry/exit.
#
# Once the look is right, port these choices back into Room.gd / Box.gd /
# Furniture.gd so the canonical scene inherits the same visual language.
extends Node3D

# --- Room cross-section (world units, not voxels) ---
const ROOM_W: float  = 8.0    # width (east-west, cross-section)
const ROOM_H: float  = 8.0    # height (ceiling)
const WALL_T: float  = 0.4    # wall thickness
const FLOOR_T: float = 0.1    # floor thickness

# --- Hall length model ---
const HALL_PART_LEN: float = 15.0   # length of one hallPart
const NUM_ROOMS: int       = 4      # number of connected rooms; each gets one long-side door

# --- Door dimensions ---
const DOOR_W: float = 1.8     # door opening width
const DOOR_H: float = 3.0     # door opening height; (ROOM_H - DOOR_H) = lintel

# East and west doors of the same hallPart are offset from each other by
# ±DOOR_STAGGER × HALL_PART_LEN from the hallPart's centre (east shifted
# toward the part's start, west toward its end). Set to 0.0 to have doors
# face each other again.
const DOOR_STAGGER: float = 0.25

# --- Colours ---
const C_FLOOR = Color(0.48, 0.37, 0.25)   # warm wood
const C_WALL  = Color(0.86, 0.80, 0.72)   # warm beige
const C_BOX   = Color(0.72, 0.56, 0.38)   # cardboard
const C_SEAL  = Color(0.15, 0.15, 0.18)   # sealed crate (dark)
const C_FURN  = Color(0.55, 0.40, 0.25)   # dark wood furniture

# --- Derived at runtime ---
var _num_hall_parts: int
var _room_d: float

func _ready() -> void:
    _num_hall_parts = int(ceil(float(NUM_ROOMS) / 2.0))
    _room_d = float(_num_hall_parts) * HALL_PART_LEN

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
    light.rotation_degrees = Vector3(-58, 32, 0)
    light.light_energy = 1.2
    light.shadow_enabled = true
    add_child(light)

func _setup_camera() -> void:
    var cam = load("res://scripts/CameraController.gd").new()
    add_child(cam)  # must be in tree before orbit math runs
    var centre = Vector3(ROOM_W / 2.0, ROOM_H / 2.0, _room_d / 2.0)
    var extent = max(ROOM_W, _room_d)
    cam.set_orbit(centre, extent * 1.5, extent * 1.3)

# ---------- floor ----------

func _build_floor() -> void:
    var f = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(ROOM_W, FLOOR_T, _room_d)
    f.mesh = bm
    f.position = Vector3(ROOM_W / 2.0, -FLOOR_T / 2.0, _room_d / 2.0)
    f.material_override = _mat(C_FLOOR)
    add_child(f)

# ---------- walls ----------
# The room interior occupies x in [0, ROOM_W], y in [0, ROOM_H], z in [0, _room_d].
# Walls sit OUTSIDE that interior. North/south walls cover the full width
# including the corners; east/west walls span z in [0, _room_d] only. This
# gives clean 90° corners with no overlap and no gap.
func _build_walls_with_doors() -> void:
    # Short walls: N and S, each with a centred entry door.
    _build_short_wall_with_door(-WALL_T / 2.0)            # north
    _build_short_wall_with_door(_room_d + WALL_T / 2.0)   # south

    # Long-side door slots: each hallPart gets one east door and one west
    # door, staggered by ±DOOR_STAGGER × HALL_PART_LEN from the hallPart's
    # centre. East is shifted toward the start of the part, west toward
    # the end. Slot order is per-hallPart (east first, then west); if
    # NUM_ROOMS is odd, the last slot (west of the last hallPart) is dropped.
    var east_doors: Array = []
    var west_doors: Array = []
    for i in _num_hall_parts:
        var centre_z = (float(i) + 0.5) * HALL_PART_LEN
        var east_z = centre_z - DOOR_STAGGER * HALL_PART_LEN
        var west_z = centre_z + DOOR_STAGGER * HALL_PART_LEN
        var east_slot = 2 * i + 1  # 1-based
        var west_slot = 2 * i + 2
        if east_slot <= NUM_ROOMS:
            east_doors.append(east_z)
        if west_slot <= NUM_ROOMS:
            west_doors.append(west_z)

    _build_long_wall_with_doors(ROOM_W + WALL_T / 2.0, east_doors)  # east
    _build_long_wall_with_doors(-WALL_T / 2.0, west_doors)          # west

# Short wall runs along x, thickness WALL_T in z. Covers corners (x in
# [-WALL_T, ROOM_W+WALL_T]). One centred door.
func _build_short_wall_with_door(z_centre: float) -> void:
    var door_x = ROOM_W / 2.0
    var gap_start = door_x - DOOR_W / 2.0
    var gap_end = door_x + DOOR_W / 2.0
    var x_start = -WALL_T
    var x_end = ROOM_W + WALL_T

    # Left segment
    if gap_start > x_start:
        var len1 = gap_start - x_start
        _place_wall(
            Vector3(x_start + len1 / 2.0, ROOM_H / 2.0, z_centre),
            Vector3(len1, ROOM_H, WALL_T)
        )
    # Right segment
    if gap_end < x_end:
        var len2 = x_end - gap_end
        _place_wall(
            Vector3(gap_end + len2 / 2.0, ROOM_H / 2.0, z_centre),
            Vector3(len2, ROOM_H, WALL_T)
        )
    # Lintel above the door
    if DOOR_H < ROOM_H:
        var lintel_h = ROOM_H - DOOR_H
        _place_wall(
            Vector3(door_x, DOOR_H + lintel_h / 2.0, z_centre),
            Vector3(DOOR_W, lintel_h, WALL_T)
        )

# Long wall runs along z, thickness WALL_T in x. Spans z in [0, _room_d].
# `door_z_list` is a sorted list of door centre z-coordinates for this wall.
func _build_long_wall_with_doors(x_centre: float, door_z_list: Array) -> void:
    var cursor_z := 0.0
    for door_z in door_z_list:
        var gap_start = door_z - DOOR_W / 2.0
        var gap_end = door_z + DOOR_W / 2.0
        if gap_start > cursor_z:
            var seg_len = gap_start - cursor_z
            _place_wall(
                Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
                Vector3(WALL_T, ROOM_H, seg_len)
            )
        if DOOR_H < ROOM_H:
            var lintel_h = ROOM_H - DOOR_H
            _place_wall(
                Vector3(x_centre, DOOR_H + lintel_h / 2.0, door_z),
                Vector3(WALL_T, lintel_h, DOOR_W)
            )
        cursor_z = gap_end
    # Final segment to end of hallway
    if cursor_z < _room_d:
        var seg_len = _room_d - cursor_z
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
            Vector3(WALL_T, ROOM_H, seg_len)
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
# A few placeholders so you can see cardboard, sealed, and furniture
# silhouettes at the right scale. Positions avoid the door slots.

func _build_sample_contents() -> void:
    var margin := 0.3
    # Cardboard box against west wall, between N entry and first long door
    var box1 = Vector3(2.6, 2.6, 2.2)
    _place_solid(
        Vector3(box1.x / 2.0 + margin, box1.y / 2.0, 3.0),
        box1, C_BOX
    )
    # Sealed crate against east wall, between the two east doors (if 2+)
    var box2 = Vector3(3.0, 3.0, 3.0)
    var seal_z = HALL_PART_LEN + HALL_PART_LEN / 2.0 if _num_hall_parts >= 2 else HALL_PART_LEN * 0.75
    _place_solid(
        Vector3(ROOM_W - box2.x / 2.0 - margin, box2.y / 2.0, seal_z),
        box2, C_SEAL
    )
    # A chair (seat + back) centrally placed in the middle of hallPart 0
    var chair_pos = Vector3(ROOM_W / 2.0 - 1.8, 0.0, HALL_PART_LEN * 0.3)
    _place_solid(chair_pos + Vector3(0, 0.4, 0),   Vector3(1.0, 0.8, 1.0),  C_FURN)   # seat
    _place_solid(chair_pos + Vector3(0, 1.3, -0.4), Vector3(1.0, 1.4, 0.15), C_FURN)  # back
    # Desk beside the chair
    var desk_pos = Vector3(ROOM_W / 2.0 + 1.4, 0.0, HALL_PART_LEN * 0.3)
    _place_solid(desk_pos + Vector3(0, 1.6, 0),         Vector3(2.2, 0.15, 1.2), C_FURN)  # top
    _place_solid(desk_pos + Vector3(-0.95, 0.8, -0.5),  Vector3(0.2, 1.6, 0.2),  C_FURN)
    _place_solid(desk_pos + Vector3( 0.95, 0.8, -0.5),  Vector3(0.2, 1.6, 0.2),  C_FURN)
    _place_solid(desk_pos + Vector3(-0.95, 0.8,  0.5),  Vector3(0.2, 1.6, 0.2),  C_FURN)
    _place_solid(desk_pos + Vector3( 0.95, 0.8,  0.5),  Vector3(0.2, 1.6, 0.2),  C_FURN)
    # Stool toward the south end
    _place_solid(
        Vector3(ROOM_W / 2.0, 0.45, _room_d - 3.0),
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
