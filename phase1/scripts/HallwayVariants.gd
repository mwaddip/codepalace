# Visual template #2: several copies of the hallway, each showing a different
# ordering of the same set of rooms. Room z-width is always HALL_PART_LEN
# (uniform — inherited from the hallPart grid); x-depth varies wildly
# (inherited from "data"). Doors land off-centre within each room's z-span
# via DOOR_STAGGER.
#
# No sample contents. No data. Just architecture, so the ordering's effect
# on the overall shape is readable at a glance.
extends Node3D

# --- A fixed bench of four rooms, varying only in x-depth ---
const ROOMS = [
    {"id": "A", "x_depth": 6.0,  "label": "A (6)"},
    {"id": "B", "x_depth": 12.0, "label": "B (12)"},
    {"id": "C", "x_depth": 20.0, "label": "C (20)"},
    {"id": "D", "x_depth": 4.0,  "label": "D (4)"},
]

# --- Ordering patterns to compare ---
# Each pattern lists room ids in z-order per side (north → south).
const PATTERNS = [
    {"name": "alternating (A east, B west, C east, D west)", "east": ["A", "C"], "west": ["B", "D"]},
    {"name": "split (A,B east; C,D west)",                   "east": ["A", "B"], "west": ["C", "D"]},
    {"name": "sorted by size ascending, alternated",          "east": ["D", "B"], "west": ["A", "C"]},
]

# --- Hallway cross-section + grid ---
const ROOM_W: float  = 8.0
const ROOM_H: float  = 8.0
const WALL_T: float  = 0.4
const FLOOR_T: float = 0.1

const HALL_PART_LEN: float = 15.0
const DOOR_W: float        = 1.8
const DOOR_H: float        = 3.0
const DOOR_STAGGER: float  = 0.25

const CELL_SPACING: float = 10.0  # empty world-units between adjacent cells

# --- Colours ---
const C_FLOOR_HALL = Color(0.48, 0.37, 0.25)   # warm wood (hallway)
const C_FLOOR_ROOM = Color(0.55, 0.42, 0.28)   # slightly warmer (rooms)
const C_WALL       = Color(0.86, 0.80, 0.72)

# --- Derived at runtime ---
var _room_d: float     # hallway length (same across all cells)
var _num_hall_parts: int
var _max_depth: float
var _cell_width: float

func _ready() -> void:
    _num_hall_parts = int(ceil(float(max(_east_len_max(), _west_len_max())) / 1.0))
    # Simpler: use max of east/west list length across all patterns
    _num_hall_parts = _max_side_count()
    _room_d = float(_num_hall_parts) * HALL_PART_LEN
    _max_depth = _compute_max_depth()
    _cell_width = ROOM_W + 2.0 * (_max_depth + WALL_T) + CELL_SPACING

    _setup_world_env()
    _setup_light()
    _build_all_patterns()
    _setup_camera()

func _east_len_max() -> int:
    var m := 0
    for p in PATTERNS: m = max(m, p.east.size())
    return m

func _west_len_max() -> int:
    var m := 0
    for p in PATTERNS: m = max(m, p.west.size())
    return m

func _max_side_count() -> int:
    return max(_east_len_max(), _west_len_max())

func _compute_max_depth() -> float:
    var m := 0.0
    for r in ROOMS: m = max(m, float(r.x_depth))
    return m

func _room_by_id(id: String) -> Dictionary:
    for r in ROOMS:
        if r.id == id:
            return r
    return {}

# ---------- environment, light, camera ----------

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
    add_child(cam)
    var total_w = _cell_width * PATTERNS.size()
    var centre = Vector3(total_w / 2.0, ROOM_H / 2.0, _room_d / 2.0)
    var extent = max(total_w, _room_d)
    cam.set_orbit(centre, extent * 1.3, extent * 1.0)

# ---------- top-level build ----------

func _build_all_patterns() -> void:
    for i in PATTERNS.size():
        # Each cell's hallway west wall sits at x = cell_origin + _max_depth + WALL_T
        var cell_origin_x = float(i) * _cell_width
        var hallway_x0 = cell_origin_x + _max_depth + WALL_T
        _build_one_cell(hallway_x0, PATTERNS[i])

# Build one pattern cell: a hallway anchored at world x = hallway_x0 (its
# interior's west edge), plus rooms on both sides per the pattern.
func _build_one_cell(hallway_x0: float, pattern: Dictionary) -> void:
    # Hallway floor
    _build_hallway_floor(hallway_x0)
    # Long-side doors for this pattern: one per room on its side
    var east_doors: Array = []
    var west_doors: Array = []
    var max_side = max(pattern.east.size(), pattern.west.size())
    for i in max_side:
        var centre_z = (float(i) + 0.5) * HALL_PART_LEN
        var east_z = centre_z - DOOR_STAGGER * HALL_PART_LEN
        var west_z = centre_z + DOOR_STAGGER * HALL_PART_LEN
        if i < pattern.east.size(): east_doors.append(east_z)
        if i < pattern.west.size(): west_doors.append(west_z)
    # Hallway walls
    _build_short_wall_with_door(hallway_x0, -WALL_T / 2.0)             # north entry
    _build_short_wall_with_door(hallway_x0, _room_d + WALL_T / 2.0)    # south entry
    _build_long_wall_with_doors(hallway_x0 + ROOM_W + WALL_T / 2.0, east_doors)
    _build_long_wall_with_doors(hallway_x0 - WALL_T / 2.0, west_doors)

    # Rooms on each side
    for i in pattern.east.size():
        var room_data = _room_by_id(pattern.east[i])
        var z_start = float(i) * HALL_PART_LEN
        _build_east_room(hallway_x0, z_start, room_data)
    for i in pattern.west.size():
        var room_data = _room_by_id(pattern.west[i])
        var z_start = float(i) * HALL_PART_LEN
        _build_west_room(hallway_x0, z_start, room_data)

    # Label above the hallway
    _place_label(
        Vector3(hallway_x0 + ROOM_W / 2.0, ROOM_H + 2.0, -WALL_T - 3.5),
        pattern.name
    )

# ---------- hallway floor + walls ----------

func _build_hallway_floor(hall_x0: float) -> void:
    var f = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(ROOM_W, FLOOR_T, _room_d)
    f.mesh = bm
    f.position = Vector3(hall_x0 + ROOM_W / 2.0, -FLOOR_T / 2.0, _room_d / 2.0)
    f.material_override = _mat(C_FLOOR_HALL)
    add_child(f)

# Short-side wall with centred entry door (N or S wall of the hallway).
func _build_short_wall_with_door(hall_x0: float, z_centre: float) -> void:
    var door_x = hall_x0 + ROOM_W / 2.0
    var gap_start = door_x - DOOR_W / 2.0
    var gap_end = door_x + DOOR_W / 2.0
    var x_start = hall_x0 - WALL_T
    var x_end = hall_x0 + ROOM_W + WALL_T

    if gap_start > x_start:
        var len1 = gap_start - x_start
        _place_wall(
            Vector3(x_start + len1 / 2.0, ROOM_H / 2.0, z_centre),
            Vector3(len1, ROOM_H, WALL_T)
        )
    if gap_end < x_end:
        var len2 = x_end - gap_end
        _place_wall(
            Vector3(gap_end + len2 / 2.0, ROOM_H / 2.0, z_centre),
            Vector3(len2, ROOM_H, WALL_T)
        )
    if DOOR_H < ROOM_H:
        var lintel_h = ROOM_H - DOOR_H
        _place_wall(
            Vector3(door_x, DOOR_H + lintel_h / 2.0, z_centre),
            Vector3(DOOR_W, lintel_h, WALL_T)
        )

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
    if cursor_z < _room_d:
        var seg_len = _room_d - cursor_z
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
            Vector3(WALL_T, ROOM_H, seg_len)
        )

# ---------- rooms attached to hallway ----------
# An east-side room attaches to the hallway's east wall, occupies z in
# [z_start, z_start + HALL_PART_LEN], and extends x_depth units east.
# We draw its 3 non-hallway walls (N, S, E) plus its own floor. The west
# wall is the hallway's (already drawn, with door gap).

func _build_east_room(hall_x0: float, z_start: float, room_data: Dictionary) -> void:
    var x_depth: float = float(room_data.x_depth)
    var x_interior_start = hall_x0 + ROOM_W + WALL_T
    var x_east_edge = x_interior_start + x_depth
    var z_end = z_start + HALL_PART_LEN
    # Floor
    _place_floor(
        Vector3(x_interior_start + x_depth / 2.0, -FLOOR_T / 2.0, z_start + HALL_PART_LEN / 2.0),
        Vector3(x_depth, FLOOR_T, HALL_PART_LEN),
        C_FLOOR_ROOM
    )
    # East wall
    _place_wall(
        Vector3(x_east_edge + WALL_T / 2.0, ROOM_H / 2.0, z_start + HALL_PART_LEN / 2.0),
        Vector3(WALL_T, ROOM_H, HALL_PART_LEN)
    )
    # North wall (covers the NE corner; extends from hallway east wall outer face to room E wall outer face)
    _place_wall(
        Vector3(x_interior_start + x_depth / 2.0, ROOM_H / 2.0, z_start - WALL_T / 2.0),
        Vector3(x_depth + WALL_T, ROOM_H, WALL_T)
    )
    # South wall
    _place_wall(
        Vector3(x_interior_start + x_depth / 2.0, ROOM_H / 2.0, z_end + WALL_T / 2.0),
        Vector3(x_depth + WALL_T, ROOM_H, WALL_T)
    )
    # Label at the outer east corner
    _place_label(
        Vector3(x_east_edge + 0.5, 0.5, z_start + HALL_PART_LEN / 2.0),
        room_data.label, 0.05
    )

func _build_west_room(hall_x0: float, z_start: float, room_data: Dictionary) -> void:
    var x_depth: float = float(room_data.x_depth)
    var x_interior_end = hall_x0 - WALL_T
    var x_interior_start = x_interior_end - x_depth
    var x_west_edge = x_interior_start
    var z_end = z_start + HALL_PART_LEN
    # Floor
    _place_floor(
        Vector3(x_interior_start + x_depth / 2.0, -FLOOR_T / 2.0, z_start + HALL_PART_LEN / 2.0),
        Vector3(x_depth, FLOOR_T, HALL_PART_LEN),
        C_FLOOR_ROOM
    )
    # West wall
    _place_wall(
        Vector3(x_west_edge - WALL_T / 2.0, ROOM_H / 2.0, z_start + HALL_PART_LEN / 2.0),
        Vector3(WALL_T, ROOM_H, HALL_PART_LEN)
    )
    # North wall
    _place_wall(
        Vector3(x_interior_start + x_depth / 2.0 - WALL_T / 2.0, ROOM_H / 2.0, z_start - WALL_T / 2.0),
        Vector3(x_depth + WALL_T, ROOM_H, WALL_T)
    )
    # South wall
    _place_wall(
        Vector3(x_interior_start + x_depth / 2.0 - WALL_T / 2.0, ROOM_H / 2.0, z_end + WALL_T / 2.0),
        Vector3(x_depth + WALL_T, ROOM_H, WALL_T)
    )
    # Label at the outer west corner
    _place_label(
        Vector3(x_west_edge - 0.5, 0.5, z_start + HALL_PART_LEN / 2.0),
        room_data.label, 0.05
    )

# ---------- primitives ----------

func _place_wall(centre: Vector3, size: Vector3) -> void:
    var w = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    w.mesh = bm
    w.position = centre
    w.material_override = _mat(C_WALL)
    add_child(w)

func _place_floor(centre: Vector3, size: Vector3, color: Color) -> void:
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = size
    m.mesh = bm
    m.position = centre
    m.material_override = _mat(color)
    add_child(m)

func _place_label(pos: Vector3, text: String, pixel_size: float = 0.08) -> void:
    var l = Label3D.new()
    l.text = text
    l.position = pos
    l.pixel_size = pixel_size
    l.double_sided = true
    l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(l)

func _mat(color: Color) -> StandardMaterial3D:
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.75
    return mat
