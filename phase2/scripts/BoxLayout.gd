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
