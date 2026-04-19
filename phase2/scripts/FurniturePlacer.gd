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
static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    var placed: Array = []
    var forbidden: Array = []
    forbidden.append_array(obstacles)
    forbidden.append_array(doorways)

    # For now: place all units via scatter. Wall-hugger / centre-spiral
    # strategies added in subsequent tasks.
    var sorted_units: Array = units.duplicate()
    sorted_units.sort_custom(func(a, b):
        var ba: int = 0
        for m in a.members: ba += int(m.bytes)
        var bb: int = 0
        for m in b.members: bb += int(m.bytes)
        return ba > bb
    )

    for u in sorted_units:
        var p: Dictionary = _place_scatter(u, room_dims, forbidden, placed)
        placed.append(p)

    return placed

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
