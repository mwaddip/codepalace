# Visual template #2: several copies of the hallway, each with the same set
# of rooms ordered differently. Each room owns a z-width (along the hallway)
# and an x-depth (away from it), both varying with "data".
#
# Doors:
# - N and S short-sides: entry/exit (always present).
# - Each room on E/W sides: one door, placed at room_z_start + stagger *
#   room_z_width. East rooms get stagger = DOOR_STAGGER (near the room's
#   north edge); west rooms get stagger = 1.0 - DOOR_STAGGER (near south).
#   This keeps the "doors don't face each other" look without requiring a
#   uniform hallPart grid.
#
# Hallway length for each cell is max(sum of east z-widths, sum of west
# z-widths). Whichever side is shorter, its last room is simply followed
# by solid wall.
#
# Partition walls (perpendicular to hallway, between rooms on the same
# side): each sized to the deeper of its two neighbors, so the corner of
# the deeper room is always covered.
extends Node3D

# --- Bench of rooms, varying in both z_width and x_depth ---
# z_width is the extent along the hallway; x_depth is perpendicular.
# Larger rooms get more of both.
const ROOMS = [
    {"id": "A", "z_width": 10.0, "x_depth": 6.0,  "label": "A 6x10"},
    {"id": "B", "z_width": 14.0, "x_depth": 12.0, "label": "B 12x14"},
    {"id": "C", "z_width": 20.0, "x_depth": 20.0, "label": "C 20x20"},
    {"id": "D", "z_width": 7.0,  "x_depth": 4.0,  "label": "D 4x7"},
]

# --- Ordering pattern: alternating (chosen as default after side-by-side
#     comparison with split and sorted). Add more entries to compare again.
const PATTERNS = [
    {"name": "alternating (A,B,C,D → E,W,E,W)", "east": ["A", "C"], "west": ["B", "D"]},
]

# --- Hallway cross-section ---
const ROOM_W: float  = 8.0
const ROOM_H: float  = 8.0
const WALL_T: float  = 0.4
const FLOOR_T: float = 0.1

# --- Door sizing + placement rule ---
const DOOR_W: float = 1.8
const DOOR_H: float = 3.0
# Fraction from a room's north edge where the east-side door sits. West-side
# doors mirror to 1.0 - DOOR_STAGGER (near the room's south edge).
const DOOR_STAGGER: float = 0.25

# --- Grid ---
const CELL_SPACING: float = 10.0

# --- Colours ---
const C_FLOOR_HALL = Color(0.42, 0.32, 0.22)   # darker, public-corridor feel
const C_WALL       = Color(0.86, 0.80, 0.72)
const C_THRESHOLD  = Color(0.22, 0.19, 0.15)   # dark strip under each door

# Per-room floor tints — cycled per room so adjacent rooms read as distinct.
const C_FLOOR_ROOM_PALETTE = [
    Color(0.58, 0.44, 0.28),   # warm wood
    Color(0.62, 0.48, 0.28),   # golden
    Color(0.55, 0.40, 0.30),   # reddish brown
    Color(0.60, 0.46, 0.32),   # pale tan
]

# --- Derived at runtime ---
var _max_depth: float
var _cell_width: float
var _max_hall_d: float

func _ready() -> void:
    _max_depth = _compute_max_depth()
    _cell_width = ROOM_W + 2.0 * (_max_depth + WALL_T) + CELL_SPACING
    _max_hall_d = _compute_max_hall_d()

    _setup_world_env()
    _setup_light()
    _build_all_patterns()
    _setup_camera()

func _compute_max_depth() -> float:
    var m := 0.0
    for r in ROOMS: m = max(m, float(r.x_depth))
    return m

# The longest hallway among all patterns — used for camera framing.
func _compute_max_hall_d() -> float:
    var m := 0.0
    for p in PATTERNS:
        var east_total = _sum_z_widths(p.east)
        var west_total = _sum_z_widths(p.west)
        m = max(m, max(east_total, west_total))
    return m

func _sum_z_widths(ids: Array) -> float:
    var total := 0.0
    for id in ids:
        total += float(_room_by_id(id).z_width)
    return total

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
    var centre = Vector3(total_w / 2.0, ROOM_H / 2.0, _max_hall_d / 2.0)
    var extent = max(total_w, _max_hall_d)
    cam.set_orbit(centre, extent * 1.3, extent * 1.0)

# ---------- top-level build ----------

func _build_all_patterns() -> void:
    for i in PATTERNS.size():
        var cell_origin_x = float(i) * _cell_width
        var hallway_x0 = cell_origin_x + _max_depth + WALL_T
        _build_one_cell(hallway_x0, PATTERNS[i])

func _build_one_cell(hallway_x0: float, pattern: Dictionary) -> void:
    var east_total = _sum_z_widths(pattern.east)
    var west_total = _sum_z_widths(pattern.west)
    var hall_d = max(east_total, west_total)

    # Door z-positions per side (derived from each room's own span)
    var east_doors: Array = _compute_door_positions(pattern.east, DOOR_STAGGER)
    var west_doors: Array = _compute_door_positions(pattern.west, 1.0 - DOOR_STAGGER)

    # Hallway
    _build_hallway_floor(hallway_x0, hall_d)
    _build_short_wall_with_door(hallway_x0, -WALL_T / 2.0)           # N entry
    _build_short_wall_with_door(hallway_x0, hall_d + WALL_T / 2.0)   # S entry
    _build_long_wall_with_doors(hallway_x0 + ROOM_W + WALL_T / 2.0, east_doors, hall_d)  # east wall
    _build_long_wall_with_doors(hallway_x0 - WALL_T / 2.0,            west_doors, hall_d)  # west wall

    # Rooms
    _build_east_side(hallway_x0, pattern.east)
    _build_west_side(hallway_x0, pattern.west)

    # Door thresholds (dark floor strips at each door — makes the opening read)
    for dz in east_doors:
        _place_threshold(hallway_x0 + ROOM_W + WALL_T / 2.0, dz)
    for dz in west_doors:
        _place_threshold(hallway_x0 - WALL_T / 2.0, dz)
    # Short-side entry thresholds (N and S)
    var door_x = hallway_x0 + ROOM_W / 2.0
    _place_threshold_rotated(door_x, -WALL_T / 2.0)
    _place_threshold_rotated(door_x, hall_d + WALL_T / 2.0)

func _compute_door_positions(room_ids: Array, stagger: float) -> Array:
    var doors: Array = []
    var z_cursor := 0.0
    for id in room_ids:
        var r = _room_by_id(id)
        doors.append(z_cursor + stagger * float(r.z_width))
        z_cursor += float(r.z_width)
    return doors

# ---------- hallway floor ----------

func _build_hallway_floor(hall_x0: float, hall_d: float) -> void:
    var f = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(ROOM_W, FLOOR_T, hall_d)
    f.mesh = bm
    f.position = Vector3(hall_x0 + ROOM_W / 2.0, -FLOOR_T / 2.0, hall_d / 2.0)
    f.material_override = _mat(C_FLOOR_HALL)
    add_child(f)

# ---------- hallway walls ----------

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

func _build_long_wall_with_doors(x_centre: float, door_z_list: Array, hall_d: float) -> void:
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
    if cursor_z < hall_d:
        var seg_len = hall_d - cursor_z
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, cursor_z + seg_len / 2.0),
            Vector3(WALL_T, ROOM_H, seg_len)
        )

# ---------- east-side rooms ----------
# Each east room tiles along z from cumulative start to cumulative end.
# Draws: floor, east wall, label. Partition (N/S) walls are drawn between
# rooms and at the outer ends, sized to cover the deeper of each pair.

func _build_east_side(hall_x0: float, room_ids: Array) -> void:
    if room_ids.is_empty(): return
    var hall_east_outer = hall_x0 + ROOM_W + WALL_T
    var z_cursor := 0.0
    for i in room_ids.size():
        var room = _room_by_id(room_ids[i])
        _draw_side_room(
            hall_east_outer, +1, z_cursor, float(room.z_width), float(room.x_depth), room.label, i
        )
        z_cursor += float(room.z_width)
    _draw_side_partitions(hall_east_outer, +1, room_ids)

func _build_west_side(hall_x0: float, room_ids: Array) -> void:
    if room_ids.is_empty(): return
    var hall_west_outer = hall_x0 - WALL_T
    var z_cursor := 0.0
    for i in room_ids.size():
        var room = _room_by_id(room_ids[i])
        _draw_side_room(
            hall_west_outer, -1, z_cursor, float(room.z_width), float(room.x_depth), room.label, i
        )
        z_cursor += float(room.z_width)
    _draw_side_partitions(hall_west_outer, -1, room_ids)

# Shared helpers — `sign_x` is +1 for east (extends x positive), -1 for west.
# `palette_i` picks a floor tint from C_FLOOR_ROOM_PALETTE.
func _draw_side_room(hall_edge_x: float, sign_x: int, z_start: float, z_width: float, x_depth: float, label: String, palette_i: int) -> void:
    var floor_color = C_FLOOR_ROOM_PALETTE[palette_i % C_FLOOR_ROOM_PALETTE.size()]
    # Floor
    var floor_x_center = hall_edge_x + sign_x * x_depth / 2.0
    _place_floor(
        Vector3(floor_x_center, -FLOOR_T / 2.0, z_start + z_width / 2.0),
        Vector3(x_depth, FLOOR_T, z_width),
        floor_color
    )
    # Outer wall (east for east-rooms, west for west-rooms)
    var outer_wall_x = hall_edge_x + sign_x * (x_depth + WALL_T / 2.0)
    _place_wall(
        Vector3(outer_wall_x, ROOM_H / 2.0, z_start + z_width / 2.0),
        Vector3(WALL_T, ROOM_H, z_width)
    )
    # Label hovers just outside the outer wall, near the floor
    var label_x = hall_edge_x + sign_x * (x_depth + 0.5)
    _place_label(
        Vector3(label_x, 0.5, z_start + z_width / 2.0),
        label, 0.03
    )

func _draw_side_partitions(hall_edge_x: float, sign_x: int, room_ids: Array) -> void:
    var n = room_ids.size()
    # Cumulative z positions: z_0 = 0, z_1 = w_0, z_2 = w_0 + w_1, ..., z_n = sum
    var boundaries: Array = [0.0]
    var acc := 0.0
    for id in room_ids:
        acc += float(_room_by_id(id).z_width)
        boundaries.append(acc)
    # For each boundary, determine the partition wall's x-extent:
    # - boundary 0: only first room → depth = rooms[0].x_depth
    # - boundary n: only last room → depth = rooms[n-1].x_depth
    # - boundary i (1..n-1): max(rooms[i-1].x_depth, rooms[i].x_depth)
    for i in boundaries.size():
        var depth: float
        if i == 0:
            depth = float(_room_by_id(room_ids[0]).x_depth)
        elif i == n:
            depth = float(_room_by_id(room_ids[n - 1]).x_depth)
        else:
            var left = float(_room_by_id(room_ids[i - 1]).x_depth)
            var right = float(_room_by_id(room_ids[i]).x_depth)
            depth = max(left, right)
        # z_centre: end-partitions sit outside the tiled range; middle partitions
        # sit on the boundary centred, producing a double-thickness wall between
        # neighbours (same convention as the hallway's own walls against its
        # outer corners).
        var z_centre: float
        if i == 0:
            z_centre = boundaries[i] - WALL_T / 2.0
        elif i == n:
            z_centre = boundaries[i] + WALL_T / 2.0
        else:
            z_centre = boundaries[i]  # centred on boundary
        # x extent: from hall_edge_x outward by (depth + WALL_T) in the sign direction
        var x_start = hall_edge_x
        var x_end = hall_edge_x + sign_x * (depth + WALL_T)
        var x_centre = (x_start + x_end) / 2.0
        var x_size = abs(x_end - x_start)
        _place_wall(
            Vector3(x_centre, ROOM_H / 2.0, z_centre),
            Vector3(x_size, ROOM_H, WALL_T)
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

# Dark floor strip under a long-side door (crosses the wall at wall_x,
# centred on door_z). Reads like a metal threshold or welcome mat.
func _place_threshold(wall_x: float, door_z: float) -> void:
    const STRIP_HEIGHT: float = 0.04
    const STRIP_WIDTH_X: float = 1.4   # extent perpendicular to wall (1.4 = covers WALL_T + ~0.5 each side)
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(STRIP_WIDTH_X, STRIP_HEIGHT, DOOR_W)
    m.mesh = bm
    m.position = Vector3(wall_x, STRIP_HEIGHT / 2.0, door_z)
    m.material_override = _mat(C_THRESHOLD)
    add_child(m)

# Threshold for a short-side door (N/S entry), rotated so its long axis
# is along x.
func _place_threshold_rotated(door_x: float, wall_z: float) -> void:
    const STRIP_HEIGHT: float = 0.04
    const STRIP_WIDTH_Z: float = 1.4
    var m = MeshInstance3D.new()
    var bm = BoxMesh.new()
    bm.size = Vector3(DOOR_W, STRIP_HEIGHT, STRIP_WIDTH_Z)
    m.mesh = bm
    m.position = Vector3(door_x, STRIP_HEIGHT / 2.0, wall_z)
    m.material_override = _mat(C_THRESHOLD)
    add_child(m)

func _mat(color: Color) -> StandardMaterial3D:
    var mat = StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = 0.75
    return mat
