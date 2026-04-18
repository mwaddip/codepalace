# Phase 2.5 furniture layout logic. Pure functions; no Godot nodes touched.
extends RefCounted

# Bin count (spec §6: 6 size bins — Tiny/Small/Smallish/Medium/Large/Grand).
const NUM_BINS: int = 6

# -----------------------------------------------------------------------------
# Unit A — Size-bin calibration (spec §6.2)
# -----------------------------------------------------------------------------

# Given a list of unique functions (each {canonical, bytes}) and alpha in (0, 10],
# return a dictionary canonical -> bin in [0, 5].
static func compute_bin_map(unique_functions: Array, alpha: float) -> Dictionary:
    var result: Dictionary = {}
    if unique_functions.is_empty():
        return result
    var sorted_funcs = unique_functions.duplicate()
    sorted_funcs.sort_custom(func(a, b): return a["bytes"] < b["bytes"])
    var n = sorted_funcs.size()
    # Rank ties: share the first occurrence's percentile so identical-bytes
    # funcs land in the same bin.
    var first_index_of: Dictionary = {}
    for i in range(n):
        var b = sorted_funcs[i]["bytes"]
        if not first_index_of.has(b):
            first_index_of[b] = i
    for i in range(n):
        var f = sorted_funcs[i]
        var rank = first_index_of[f["bytes"]]
        var percentile: float
        if n > 1:
            percentile = float(rank) / float(n)
        else:
            percentile = 0.0
        var scaled: float = pow(percentile, alpha)
        var bin_idx: int = int(floor(scaled * NUM_BINS))
        bin_idx = clamp(bin_idx, 0, NUM_BINS - 1)
        result[f["canonical"]] = bin_idx
    return result

# -----------------------------------------------------------------------------
# Unit B — Furniture calibration (spec §7.1)
# -----------------------------------------------------------------------------

# Given rooms (each {functions: Array[{bytes}], z_width, x_depth}), a fill_factor
# in (0, 1), and room_h, return a positive furniture_bytes_per_voxel such that
# the densest-furniture room fills exactly `fill_factor x room_volume`.
# Returns 1.0 as a sentinel for a scene with no furniture at all.
static func compute_calibration(rooms: Array, fill_factor: float, room_h: float) -> float:
    assert(fill_factor > 0.0 and fill_factor < 1.0)
    assert(room_h > 0.0)
    var max_density: float = 0.0
    for r in rooms:
        var funcs = r.get("functions", [])
        if funcs.is_empty():
            continue
        var total_bytes: float = 0.0
        for f in funcs:
            total_bytes += float(f["bytes"])
        var vol: float = float(r["z_width"]) * float(r["x_depth"]) * room_h
        if vol <= 0.0:
            continue
        var density = total_bytes / vol
        if density > max_density:
            max_density = density
    if max_density <= 0.0:
        return 1.0
    return max_density / fill_factor

# -----------------------------------------------------------------------------
# Unit C — Scattered placement (spec §8.2)
# -----------------------------------------------------------------------------

const WALL_PADDING: float = 0.2
const ITEM_GAP: float = 0.3
const MAX_RETRIES: int = 32

# Item aspect ratios in Godot axis order (x-footprint, y-height, z-footprint).
# Product is normalised at build time so actual volume tracks `bytes / bpv`
# regardless of how elongated the silhouette is. Heights in middle slot so
# `dims.y` is the ceiling-clamp axis; `dims.x`/`dims.z` the floor-footprint.
const ASPECTS := {
    "folding-chair":      Vector3(0.6, 2.8, 0.6),
    "dining-chair":       Vector3(0.7, 2.0, 0.7),
    "armchair":           Vector3(1.2, 1.3, 1.1),
    "couch":              Vector3(2.5, 0.8, 1.0),
    "single-bed":         Vector3(1.0, 0.5, 2.1),
    "twin-bed":           Vector3(1.4, 0.5, 2.1),
    "small-round-table":  Vector3(1.0, 1.0, 1.0),
    "side-table":         Vector3(0.8, 1.6, 0.8),
    "regular-table":      Vector3(1.6, 0.6, 1.1),
    "desk":               Vector3(1.8, 0.6, 1.0),
    "dinner-table":       Vector3(2.5, 0.4, 1.1),
    "palace-long-table":  Vector3(4.0, 0.3, 1.0),
    "magazine-rack":      Vector3(0.7, 2.0, 0.7),
    "nightstand":         Vector3(0.7, 1.8, 0.8),
    "chest-of-drawers":   Vector3(1.2, 1.1, 0.8),
    "dresser":            Vector3(1.6, 0.8, 0.9),
    "armoire":            Vector3(1.3, 1.2, 0.8),
    "wardrobe":           Vector3(1.4, 1.0, 0.8),
    "plant-pot":          Vector3(0.8, 1.6, 0.8),
    "potted-plant":       Vector3(1.0, 1.0, 1.0),
    "floor-plant":        Vector3(1.0, 1.0, 1.0),
    "mannequin":          Vector3(0.5, 4.0, 0.5),
    "suit-of-armor":      Vector3(0.7, 2.9, 0.7),
    "sculpture":          Vector3(1.2, 1.2, 1.2),
}

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")
const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# Items that should attract toward tabletops rather than scatter on the floor.
const PLANT_ITEMS := ["plant-pot", "potted-plant", "floor-plant"]

static func _is_plant_item(item_name: String) -> bool:
    return PLANT_ITEMS.has(item_name)

# Deterministic [0,1) seeds for position/yaw derived from canonical via SHA-256.
# Uses a "#pos"-suffixed hash so the seed is independent of the trait slots.
static func _seeds_from_canonical(canonical: String) -> Array:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical + "#pos")
    var x_seed = float(slots[0]) / 16.0
    var z_seed = float(slots[1]) / 16.0
    var yaw_seed = float(slots[2]) / 16.0
    return [x_seed, z_seed, yaw_seed]

static func _compute_dims(bytes: float, item_name: String, bpv: float, size_modulation: float) -> Vector3:
    var vol = (bytes / bpv) * size_modulation
    var aspect: Vector3 = ASPECTS.get(item_name, Vector3(1, 1, 1))
    # Normalise aspect to unit product so actual volume matches `vol` exactly.
    var prod: float = aspect.x * aspect.y * aspect.z
    if prod <= 0.0:
        aspect = Vector3(1, 1, 1)
        prod = 1.0
    var norm: float = pow(prod, 1.0 / 3.0)
    var a := Vector3(aspect.x / norm, aspect.y / norm, aspect.z / norm)
    var s: float = pow(max(vol, 0.001), 1.0 / 3.0)
    return Vector3(s * a.x, s * a.y, s * a.z)

static func _retry_seeds(x_seed: float, z_seed: float, retry_i: int) -> Array:
    var new_x = fposmod(x_seed + 0.37 * (retry_i + 1), 1.0)
    var new_z = fposmod(z_seed + 0.53 * (retry_i + 1), 1.0)
    return [new_x, new_z]

# Given a room, per-box obstacle rects, room_h, and optional doorway rects
# (all in room-local coords where x = depth-from-back and z = along-wall),
# lay out furniture on the free floor. Returns an Array of {position: Vector3,
# yaw: float, dims: Vector3, canonical: String, traits_input: String,
# called: bool}. Items that can't be placed within MAX_RETRIES are dropped
# with a warning.
#
# box_obstacles and doorways both behave as rejection rects — any candidate
# footprint overlapping one is retried. Splitting them into two params keeps
# the call-site intent readable; internally they're concatenated.
static func layout_room(
    room: Dictionary,
    bpv: float,
    bin_map: Dictionary,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = []
) -> Array:
    var entries: Array = []
    var funcs = room.get("functions", [])
    if funcs.is_empty():
        return entries

    var z_width = float(room["z_width"])
    var x_depth = float(room["x_depth"])

    # Available region = floor minus wall padding. Box strips are treated as
    # per-rect rejection zones, not a flat back-wall reservation — corners
    # behind shallow boxes (next to a single deep box) stay usable.
    var avail_x_min = WALL_PADDING
    var avail_x_max = x_depth - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = z_width - WALL_PADDING

    var forbidden: Array = []
    forbidden.append_array(box_obstacles)
    forbidden.append_array(doorways)

    var sorted_funcs = funcs.duplicate()
    sorted_funcs.sort_custom(func(a, b): return a["bytes"] > b["bytes"])

    # Split plants off so they process after all non-plants — we want to
    # know which tables (Surface family) exist before deciding which
    # plants can be hosted on them.
    var plants: Array = []
    var non_plants: Array = []
    for f in sorted_funcs:
        var bin = bin_map.get(f["canonical"], 0)
        var traits = _FurnitureTraits.traits_for(f["canonical"], bin, f["called"])
        if _is_plant_item(traits.item_name):
            plants.append(f)
        else:
            non_plants.append(f)
    var processing: Array = []
    processing.append_array(non_plants)
    processing.append_array(plants)

    # Indices into entries[] of already-placed Surface items that still
    # have no plant hosted on top.
    var unclaimed_tables: Array = []

    for f in processing:
        var canonical = f["canonical"]
        var bin = bin_map.get(canonical, 0)
        var traits = _FurnitureTraits.traits_for(canonical, bin, f["called"])

        # Plant-attract-to-tables: if this is a plant function and any
        # Surface entry is still unclaimed, host the plant on top of it
        # instead of scattering on the floor. Scale the plant down to fit
        # the tabletop. Plants that arrive after all tables are claimed
        # (or when no tables exist at all) fall through to floor placement.
        if _is_plant_item(traits.item_name) and not unclaimed_tables.is_empty():
            var table_idx: int = unclaimed_tables.pop_front()
            var table: Dictionary = entries[table_idx]
            var raw_dims: Vector3 = _compute_dims(float(f["bytes"]), traits.item_name, bpv, traits.size_modulation)
            var max_w: float = table.footprint.x * 0.45
            var max_d: float = table.footprint.y * 0.45
            var max_h: float = clamp(min(table.footprint.x, table.footprint.y) * 0.8, 0.3, 1.2)
            var sx: float = min(1.0, max_w / max(raw_dims.x, 0.001))
            var sy: float = min(1.0, max_h / max(raw_dims.y, 0.001))
            var sz: float = min(1.0, max_d / max(raw_dims.z, 0.001))
            var s: float = min(sx, min(sy, sz))
            var plant_dims: Vector3 = raw_dims * s
            var table_cx: float = table.position.x + table.footprint.x / 2.0
            var table_cz: float = table.position.z + table.footprint.y / 2.0
            entries.append({
                "position": Vector3(
                    table_cx - plant_dims.x / 2.0,
                    table.dims.y,
                    table_cz - plant_dims.z / 2.0,
                ),
                "yaw": 0.0,
                "dims": plant_dims,
                "footprint": Vector2(plant_dims.x, plant_dims.z),
                "canonical": canonical,
                "traits_input": canonical,
                "called": f["called"],
                "on_host": true,
            })
            continue

        var dims = _compute_dims(float(f["bytes"]), traits.item_name, bpv, traits.size_modulation)
        # Clamp height to fit under the ceiling; redistribute volume to width/depth.
        if dims.y > room_h - 0.4:
            var new_h = room_h - 0.4
            var ratio = new_h / dims.y
            dims.y = new_h
            var factor = 1.0 / sqrt(max(ratio, 0.001))
            dims.x *= factor
            dims.z *= factor

        var seeds = _seeds_from_canonical(canonical)
        var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

        # Yaw + rotated footprint. Collision & bounds must use the world-axis
        # AABB after Y rotation, not the unrotated dims.
        var yaw_idx: int = int(floor(yaw_seed * 4.0))
        var yaw: float = float(yaw_idx) * 90.0
        var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
        var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

        var placed = false
        for retry in range(MAX_RETRIES):
            var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
            var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
            if avail_x_range <= 0.0 or avail_z_range <= 0.0:
                break
            var px = avail_x_min + x_seed * avail_x_range
            var pz = avail_z_min + z_seed * avail_z_range
            var collides = false
            for e in entries:
                var ex = e.position.x; var ez = e.position.z
                var ew = e.footprint.x + ITEM_GAP; var ed = e.footprint.y + ITEM_GAP
                var overlap_x = (px < ex + ew) and (ex < px + fp_x + ITEM_GAP)
                var overlap_z = (pz < ez + ed) and (ez < pz + fp_z + ITEM_GAP)
                if overlap_x and overlap_z:
                    collides = true
                    break
            # Box + doorway obstacles — no furniture overlapping any.
            if not collides:
                for rect in forbidden:
                    var rx1 = rect.position.x; var rz1 = rect.position.y
                    var rx2 = rx1 + rect.size.x; var rz2 = rz1 + rect.size.y
                    var overlap_rx = (px < rx2) and (rx1 < px + fp_x)
                    var overlap_rz = (pz < rz2) and (rz1 < pz + fp_z)
                    if overlap_rx and overlap_rz:
                        collides = true
                        break
            if not collides:
                entries.append({
                    "position": Vector3(px, 0.0, pz),
                    "yaw": yaw,
                    "dims": dims,
                    "footprint": Vector2(fp_x, fp_z),
                    "canonical": canonical,
                    "traits_input": canonical,
                    "called": f["called"],
                    "on_host": false,
                })
                if traits.family == "Surface":
                    unclaimed_tables.append(entries.size() - 1)
                placed = true
                break
            var r = _retry_seeds(x_seed, z_seed, retry)
            x_seed = r[0]; z_seed = r[1]
        if not placed:
            push_warning("FurnitureLayout: dropped %s after %d retries" % [canonical, MAX_RETRIES])

    return entries
