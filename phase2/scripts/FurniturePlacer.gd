# Phase 2.5.1 furniture placer. Pure functions; takes composed FurnitureUnits
# and assigns room-local (root_position, root_yaw, world_footprint) per
# strategy. Strategy dispatch driven by anchor's wall_affinity.
#
# Placement order: wall-huggers → centre-spiral → cluster + scatter.
# Within each tier: bytes desc. Units that fail placement get dropped=true.
extends RefCounted

const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# -----------------------------------------------------------------------------
# Geometry helpers — used by renderer + placer + tests.
# -----------------------------------------------------------------------------

# Mirror a room-local yaw to world yaw per sign_x.
# East (X-flip, sign_x > 0): world = 360 - local.
# West (Z-flip, sign_x < 0): world = 180 - local.
static func _mirror_yaw(local_yaw: float, sign_x: int) -> float:
    if sign_x > 0:
        return fposmod(360.0 - local_yaw, 360.0)
    else:
        return fposmod(180.0 - local_yaw, 360.0)

# Transform a room-local anchor-centre point to world-anchor-centre per sign_x.
static func _mirror_position(
    room_local_anchor_centre: Vector3,
    sign_x: int,
    hall_edge_x: float,
    z_start: float,
    room_dims: Vector2
) -> Vector3:
    var wx: float
    var wz: float
    if sign_x > 0:
        wx = hall_edge_x + room_dims.x - room_local_anchor_centre.x
        wz = z_start + room_local_anchor_centre.z
    else:
        wx = hall_edge_x - room_dims.x + room_local_anchor_centre.x
        wz = z_start + room_dims.y - room_local_anchor_centre.z
    return Vector3(wx, 0.0, wz)

# -----------------------------------------------------------------------------
# Placement constants
# -----------------------------------------------------------------------------
const WALL_PADDING: float = 0.2
const ITEM_GAP: float = 0.3
const MAX_RETRIES: int = 32

# -----------------------------------------------------------------------------
# Public entry: place(units, room_dims, obstacles, doorways, tuning)
# -----------------------------------------------------------------------------
const DEFAULT_CENTRE_SPIRAL_STEP: float = 2.0
const DEFAULT_SPIRAL_RETRY_STEP: float = 1.0
const GOLDEN_ANGLE_DEG: float = 137.5077640500378  # 360° × (1 − 1/φ)

static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    var forbidden: Array = []
    forbidden.append_array(obstacles)
    forbidden.append_array(doorways)

    var wall_units: Array = []
    var center_units: Array = []
    var other_units: Array = []
    for u in units:
        var aff: String = _FurnitureLayout._WALL_AFFINITY.get(u.members[0].item_name, "any")
        match aff:
            "wall":   wall_units.append(u)
            "center": center_units.append(u)
            _:        other_units.append(u)

    var by_bytes = func(a, b):
        var ba: int = 0
        for m in a.members: ba += int(m.bytes)
        var bb: int = 0
        for m in b.members: bb += int(m.bytes)
        return ba > bb
    wall_units.sort_custom(by_bytes)
    center_units.sort_custom(by_bytes)
    other_units.sort_custom(by_bytes)

    var placed: Array = []
    for u in wall_units:
        placed.append(_place_wall_hugger(u, room_dims, forbidden, placed))
    for i in range(center_units.size()):
        placed.append(_place_centre_spiral(center_units[i], i, room_dims, forbidden, placed, tuning))
    for u in other_units:
        placed.append(_place_scatter(u, room_dims, forbidden, placed))

    return placed

static func _place_centre_spiral(
    unit: Dictionary, spiral_index: int, room_dims: Vector2,
    forbidden: Array, already_placed: Array, tuning: Dictionary
) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_canonical: String = unit.members[0].canonical
    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var yaw_seed: float = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0

    var bbox_x: float = unit.bbox.x
    var bbox_z: float = unit.bbox.y
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var room_centre := Vector2(room_dims.x / 2.0, room_dims.y / 2.0)
    var step: float = float(tuning.get("centre_spiral_step", DEFAULT_CENTRE_SPIRAL_STEP))
    var retry_step: float = float(tuning.get("spiral_retry_step", DEFAULT_SPIRAL_RETRY_STEP))

    var r: float = step * sqrt(float(spiral_index))
    var theta_deg: float = float(spiral_index) * GOLDEN_ANGLE_DEG
    var theta_rad: float = deg_to_rad(theta_deg)

    for retry in range(MAX_RETRIES):
        var cx: float = room_centre.x + r * cos(theta_rad)
        var cz: float = room_centre.y + r * sin(theta_rad)
        # Clamp to room bounds.
        var min_cx: float = WALL_PADDING + fp_x / 2.0
        var max_cx: float = room_dims.x - WALL_PADDING - fp_x / 2.0
        var min_cz: float = WALL_PADDING + fp_z / 2.0
        var max_cz: float = room_dims.y - WALL_PADDING - fp_z / 2.0
        cx = clamp(cx, min_cx, max_cx)
        cz = clamp(cz, min_cz, max_cz)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "centre-spiral"
            out.dropped = false
            return out
        r += retry_step

    # Spiral exhausted — scatter fallback.
    var s_out: Dictionary = _place_scatter(unit, room_dims, forbidden, already_placed)
    s_out.strategy = "centre-spiral"
    return s_out

# Wall-hugger: anchor's back (composite-local -Z) flush to chosen wall.
# Outer (x=0) preferred; falls through to short walls (z=0, z=z_width).
# On full failure: scatter; if scatter also fails: dropped=true.
static func _place_wall_hugger(unit: Dictionary, room_dims: Vector2,
                                forbidden: Array, already_placed: Array) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_m: Dictionary = unit.members[0]
    var anchor_canonical: String = anchor_m.canonical
    var anchor_dims: Vector3 = anchor_m.dims

    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var z_hash: float = seeds[1]
    var x_hash: float = seeds[0]

    # Try outer wall (x=0), then z=0, then z=z_width.
    var candidates := [
        {"wall": "outer", "yaw": 90.0},
        {"wall": "z0",    "yaw": 0.0},
        {"wall": "z1",    "yaw": 180.0},
    ]
    for cand in candidates:
        var yaw: float = cand.yaw
        # Axis-aligned footprint after yaw.
        var fp_x: float
        var fp_z: float
        if int(yaw) % 180 == 0:
            fp_x = unit.bbox.x; fp_z = unit.bbox.y
        else:
            fp_x = unit.bbox.y; fp_z = unit.bbox.x

        # Anchor centre position depending on wall.
        var cx: float; var cz: float
        match cand.wall:
            "outer":
                cx = anchor_dims.z / 2.0  # back of anchor flush to x=0
                var min_cz: float = WALL_PADDING + fp_z / 2.0
                var max_cz: float = room_dims.y - WALL_PADDING - fp_z / 2.0
                if min_cz > max_cz: continue
                cz = min_cz + z_hash * (max_cz - min_cz)
            "z0":
                cz = anchor_dims.z / 2.0
                var min_cx: float = WALL_PADDING + fp_x / 2.0
                var max_cx: float = room_dims.x - WALL_PADDING - fp_x / 2.0
                if min_cx > max_cx: continue
                cx = min_cx + x_hash * (max_cx - min_cx)
            "z1":
                cz = room_dims.y - anchor_dims.z / 2.0
                var min_cx2: float = WALL_PADDING + fp_x / 2.0
                var max_cx2: float = room_dims.x - WALL_PADDING - fp_x / 2.0
                if min_cx2 > max_cx2: continue
                cx = min_cx2 + x_hash * (max_cx2 - min_cx2)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "wall-hugger"
            out.dropped = false
            return out

    # All walls exhausted — fall through to scatter.
    var scatter_out: Dictionary = _place_scatter(unit, room_dims, forbidden, already_placed)
    scatter_out.strategy = "wall-hugger"  # mark origin
    return scatter_out

# Scatter: hash-driven (x, z) with WALL_PADDING, random yaw_idx, retry on collision.
# The unit's root_yaw is hash-picked; world_footprint derived from bbox after yaw.
static func _place_scatter(unit: Dictionary, room_dims: Vector2,
                            forbidden: Array, already_placed: Array) -> Dictionary:
    var out: Dictionary = unit.duplicate(true)
    var anchor_canonical: String = unit.members[0].canonical
    var seeds: Array = _FurnitureLayout._seeds_from_canonical(anchor_canonical)
    var x_seed: float = seeds[0]
    var z_seed: float = seeds[1]
    var yaw_seed: float = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0

    var bbox_x: float = unit.bbox.x
    var bbox_z: float = unit.bbox.y
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var min_x: float = WALL_PADDING + fp_x / 2.0
    var max_x: float = room_dims.x - WALL_PADDING - fp_x / 2.0
    var min_z: float = WALL_PADDING + fp_z / 2.0
    var max_z: float = room_dims.y - WALL_PADDING - fp_z / 2.0
    if min_x > max_x or min_z > max_z:
        out.dropped = true
        out.strategy = "scatter"
        return out

    for retry in range(MAX_RETRIES):
        var cx: float = min_x + x_seed * (max_x - min_x)
        var cz: float = min_z + z_seed * (max_z - min_z)
        if not _collides(cx, cz, fp_x, fp_z, already_placed, forbidden):
            out.root_position = Vector3(cx, 0.0, cz)
            out.root_yaw = yaw
            out.world_footprint = Vector2(fp_x, fp_z)
            out.strategy = "scatter"
            out.dropped = false
            return out
        var r = _FurnitureLayout._retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    out.dropped = true
    out.strategy = "scatter"
    return out

# Collision check. A unit's centre + footprint vs. already-placed unit centres,
# plus forbidden Rect2 obstacles (whose position is a corner).
static func _collides(cx: float, cz: float, fp_x: float, fp_z: float,
                      placed: Array, forbidden: Array) -> bool:
    var ax: float = cx - fp_x / 2.0
    var az: float = cz - fp_z / 2.0
    var aw: float = fp_x + ITEM_GAP
    var ad: float = fp_z + ITEM_GAP
    for p in placed:
        if p.get("dropped", false): continue
        var bx: float = p.root_position.x - p.world_footprint.x / 2.0
        var bz: float = p.root_position.z - p.world_footprint.y / 2.0
        var bw: float = p.world_footprint.x + ITEM_GAP
        var bd: float = p.world_footprint.y + ITEM_GAP
        if (ax < bx + bw) and (bx < ax + aw) and (az < bz + bd) and (bz < az + ad):
            return true
    for rect in forbidden:
        var rx1: float = rect.position.x
        var rz1: float = rect.position.y
        var rx2: float = rx1 + rect.size.x
        var rz2: float = rz1 + rect.size.y
        if (ax < rx2) and (rx1 < ax + fp_x) and (az < rz2) and (rz1 < az + fp_z):
            return true
    return false
