# Box layout: calibration pass (Unit A) + per-room layout pass (Unit B).
# Pure functions; no scene state.
extends RefCounted

# Unit A — Calibration pass.
# Returns the box_bytes_per_voxel that makes the densest-dep room render
# at exactly fill_factor of its room volume. Every other room is
# guaranteed to fit (its boxes occupy strictly less than fill_factor of
# its own volume).
#
# rooms: Array of dicts each containing z_width, x_depth, deps[].
# fill_factor: in (0, 1).
# room_h: room height in voxels (matches PalaceRenderer.ROOM_H).
#
# Returns 1.0 sentinel when no room has any deps.
func compute_calibration(rooms: Array, fill_factor: float, room_h: float) -> float:
    var max_density := 0.0
    for r in rooms:
        var floor_area: float = float(r.z_width) * float(r.x_depth)
        if floor_area <= 0.0:
            continue
        var room_volume: float = floor_area * room_h
        var dep_bytes_total := 0.0
        for d in r.get("deps", []):
            dep_bytes_total += float(d.get("bytes", 0))
        if dep_bytes_total <= 0.0:
            continue
        var density: float = dep_bytes_total / room_volume
        if density > max_density:
            max_density = density
    if max_density <= 0.0:
        return 1.0  # sentinel — no deps anywhere
    return max_density / fill_factor

# Compute (width, depth, height) for one box per spec §5.2.
#   1. Normalize the aspect ratio so its product == 1 (cube == (1,1,1)).
#   2. Solve s such that s × ratio satisfies w*d*h == volume; dim = s × ratio.
#   3. If height > ceiling cap, clamp height; redistribute volume to
#      width × depth in the original aspect proportion.
#   4. If width > wall cap, clamp width; redistribute volume to depth.
#
# volume          : box volume in voxel³ (bytes / box_bytes_per_voxel)
# aspect          : (width_ratio, depth_ratio, height_ratio) from PALETTE_SHAPE
# room_h          : ROOM_H from PalaceRenderer
# ceiling_clearance: voxels reserved between top of tallest box and ceiling
# back_wall_length: usable wall length for this box (caller supplies row's remaining width)
# wall_padding    : per-side padding kept clear of partition walls
func compute_box_dims(
    volume: float,
    aspect: Vector3,
    room_h: float,
    ceiling_clearance: float,
    back_wall_length: float,
    wall_padding: float
) -> Vector3:
    if volume <= 0.0:
        return Vector3.ZERO

    # Step 1: normalize aspect so product == 1.
    var product = aspect.x * aspect.y * aspect.z
    if product <= 0.0:
        return Vector3.ZERO
    var inv_cuberoot = pow(1.0 / product, 1.0 / 3.0)
    var ratio = aspect * inv_cuberoot

    # Step 2: solve scaling factor.
    var s = pow(volume, 1.0 / 3.0)
    var w = s * ratio.x
    var d = s * ratio.y
    var h = s * ratio.z

    # Step 3: height clamp + redistribute to floor.
    var h_cap = room_h - ceiling_clearance
    if h > h_cap:
        h = h_cap
        var floor_area = volume / h
        # Distribute floor_area between w and d in original w:d ratio.
        var wd_ratio = ratio.x / ratio.y
        d = sqrt(floor_area / wd_ratio)
        w = floor_area / d

    # Step 4: width clamp + redistribute to depth.
    var w_cap = back_wall_length - 2.0 * wall_padding
    if w > w_cap and w_cap > 0.0:
        w = w_cap
        d = volume / (w * h)

    return Vector3(w, d, h)
