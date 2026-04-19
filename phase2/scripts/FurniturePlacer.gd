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
# Public entry: place(units, room_dims, obstacles, doorways, tuning)
# -----------------------------------------------------------------------------
static func place(units: Array, room_dims: Vector2, obstacles: Array,
                  doorways: Array, tuning: Dictionary) -> Array:
    push_error("FurniturePlacer.place not yet implemented")
    return units
