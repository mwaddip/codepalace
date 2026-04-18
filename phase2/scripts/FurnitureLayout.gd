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

# -----------------------------------------------------------------------------
# Unit D — Composite helpers (spec §5.4)
# -----------------------------------------------------------------------------

const CHAIR_MARGIN: float = 0.15

# Per-anchor composite allocation. Fill order: long_A, long_B, short_end_1, short_end_2.
# Desk seats one chair on its long-A side (typical desk/chair arrangement).
const _COMPOSITE_SIDE_ALLOC := {
    "desk":              {"long_side": 1, "short_end": 0, "total": 1},
    "dinner-table":      {"long_side": 2, "short_end": 1, "total": 6},
    "palace-long-table": {"long_side": 4, "short_end": 1, "total": 10},
}

static func _composite_capacity(item_name: String) -> int:
    if _COMPOSITE_SIDE_ALLOC.has(item_name):
        return int(_COMPOSITE_SIDE_ALLOC[item_name]["total"])
    return 0

# Derived uniform perimeter reservation: max chair x/z dim + CHAIR_MARGIN.
# Satellites must each have a `dims` Vector3 field.
static func _composite_chair_reserve(satellites: Array) -> float:
    var max_dim: float = 0.0
    for s in satellites:
        var d: Vector3 = s.dims
        max_dim = max(max_dim, max(d.x, d.z))
    return max_dim + CHAIR_MARGIN

# Chair positions in composite-unrotated-local coords (anchor top-left at (cr, cr)).
# Returns Array[{position: Vector2, yaw: float}] where position is the chair SLOT
# top-left corner (slot is cr × cr) and yaw is relative to the composite frame.
static func _composite_chair_positions(item_name: String, anchor_dims: Vector2,
                                        chair_reserve: float, n: int) -> Array:
    var out: Array = []
    if not _COMPOSITE_SIDE_ALLOC.has(item_name) or n <= 0:
        return out

    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[item_name]
    var long_cap: int = int(alloc["long_side"])
    var short_cap: int = int(alloc["short_end"])

    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.y
    var cr: float = chair_reserve

    # Long side A (+z edge of anchor). Chair slot sits at z = cr + anchor_z.
    var long_a_count: int = min(n, long_cap)
    for i in range(1, long_a_count + 1):
        var cx: float = cr + float(i) / float(long_cap + 1) * anchor_x
        var px: float = cx - cr / 2.0
        var pz: float = cr + anchor_z
        out.append({"position": Vector2(px, pz), "yaw": 270.0})

    if out.size() >= n: return out

    # Long side B (-z edge). Chair slot sits at z = 0.
    var long_b_count: int = min(n - out.size(), long_cap)
    for i in range(1, long_b_count + 1):
        var cx: float = cr + float(i) / float(long_cap + 1) * anchor_x
        var px: float = cx - cr / 2.0
        var pz: float = 0.0
        out.append({"position": Vector2(px, pz), "yaw": 90.0})

    if out.size() >= n: return out

    # Short end 1 (+x edge). Chair slot sits at x = cr + anchor_x.
    var short_1_count: int = min(n - out.size(), short_cap)
    for i in range(1, short_1_count + 1):
        var cz: float = cr + float(i) / float(short_cap + 1) * anchor_z
        var px: float = cr + anchor_x
        var pz: float = cz - cr / 2.0
        out.append({"position": Vector2(px, pz), "yaw": 180.0})

    if out.size() >= n: return out

    # Short end 2 (-x edge). Chair slot sits at x = 0.
    var short_2_count: int = min(n - out.size(), short_cap)
    for i in range(1, short_2_count + 1):
        var cz: float = cr + float(i) / float(short_cap + 1) * anchor_z
        var px: float = 0.0
        var pz: float = cz - cr / 2.0
        out.append({"position": Vector2(px, pz), "yaw": 0.0})

    return out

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

# Given an Array of Groups and layout constants, place furniture on the
# non-box floor. Returns Array of Entry dicts. See spec §3.2 for contracts.
# Task 4: scatter-only behavior preserved; composite/cluster branches in later tasks.
static func layout_room(
    groups: Array,
    bpv: float,
    box_obstacles: Array,
    room_h: float,
    doorways: Array = [],
    room_dims: Vector2 = Vector2.ZERO,
    tuning: Dictionary = {}
) -> Array:
    if groups.is_empty():
        return []
    assert(room_dims.x > 0.0 and room_dims.y > 0.0,
        "room_dims must be positive; pass Vector2(x_depth, z_width)")

    var entries: Array = []
    var unclaimed_tables: Array = []

    var forbidden: Array = []
    forbidden.append_array(box_obstacles)
    forbidden.append_array(doorways)

    # Sort groups by total bytes desc (anchor + satellites).
    var sorted_groups = groups.duplicate()
    sorted_groups.sort_custom(func(a, b):
        var ta: int = int(a.anchor.bytes)
        for s in a.satellites: ta += int(s.bytes)
        var tb: int = int(b.anchor.bytes)
        for s in b.satellites: tb += int(s.bytes)
        return ta > tb
    )

    # Plants post-process after all tables exist — regardless of group tier.
    var plant_members: Array = []

    for g in sorted_groups:
        match g.tier:
            "composite":
                # Composites never contain plant items (chair-shaped satellites only).
                _place_composite(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
            "cluster":
                # Plants collected globally; non-plants go through cluster dispatch.
                var non_plant_sats: Array = []
                for s in g.satellites:
                    if _is_plant_item(s.item_name):
                        plant_members.append(s)
                    else:
                        non_plant_sats.append(s)
                if _is_plant_item(g.anchor.item_name):
                    plant_members.append(g.anchor)
                    for s in non_plant_sats:
                        _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
                else:
                    var g_filtered: Dictionary = {
                        "tier": "cluster",
                        "kinship": g.kinship,
                        "anchor": g.anchor,
                        "satellites": non_plant_sats,
                    }
                    _place_cluster(g_filtered, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
            _:  # scatter
                if _is_plant_item(g.anchor.item_name):
                    plant_members.append(g.anchor)
                else:
                    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)

    for m in plant_members:
        _place_plant(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)

    return entries

# -----------------------------------------------------------------------------
# Placement helpers (Task 6)
# -----------------------------------------------------------------------------

const DEFAULT_CLUSTER_BIAS_STRENGTH: float = 0.7
const DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR: float = 2.5

# Cluster placement — anchor scattered, satellites biased toward anchor pos.
static func _place_cluster(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary
) -> void:
    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
    # If anchor failed to place, satellites scatter independently.
    var anchor_entry: Dictionary = {}
    for e in entries:
        if e.canonical == g.anchor.canonical:
            anchor_entry = e
            break
    if anchor_entry.is_empty():
        for s in g.satellites:
            _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
        return

    var bias_strength: float = float(tuning.get("cluster_bias_strength", DEFAULT_CLUSTER_BIAS_STRENGTH))
    var bias_factor: float = float(tuning.get("cluster_bias_radius_factor", DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR))
    var max_fp: float = max(anchor_entry.footprint.x, anchor_entry.footprint.y)
    var bias_radius: float = bias_factor * max_fp
    var anchor_cx: float = anchor_entry.position.x + anchor_entry.footprint.x / 2.0
    var anchor_cz: float = anchor_entry.position.z + anchor_entry.footprint.y / 2.0

    for s in g.satellites:
        _place_cluster_satellite(
            s, bpv, anchor_cx, anchor_cz, bias_radius, bias_strength,
            entries, unclaimed_tables, forbidden, room_h, room_dims
        )

static func _place_cluster_satellite(
    m: Dictionary, bpv: float, anchor_cx: float, anchor_cz: float,
    bias_radius: float, bias_strength: float,
    entries: Array, unclaimed_tables: Array, forbidden: Array,
    room_h: float, room_dims: Vector2
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
    if dims.y > room_h - 0.4:
        var new_h = room_h - 0.4
        var ratio = new_h / dims.y
        dims.y = new_h
        var factor = 1.0 / sqrt(max(ratio, 0.001))
        dims.x *= factor
        dims.z *= factor

    var seeds = _seeds_from_canonical(canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
    var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING - fp_x
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING - fp_z

    # Phase 1: blended biased + scatter candidate.
    for retry in range(MAX_RETRIES):
        var off_x: float = (x_seed * 2.0 - 1.0) * bias_radius
        var off_z: float = (z_seed * 2.0 - 1.0) * bias_radius
        var biased_px: float = anchor_cx + off_x - fp_x / 2.0
        var biased_pz: float = anchor_cz + off_z - fp_z / 2.0
        var scatter_px: float = avail_x_min + x_seed * max(0.0, avail_x_max - avail_x_min)
        var scatter_pz: float = avail_z_min + z_seed * max(0.0, avail_z_max - avail_z_min)
        var px: float = biased_px * bias_strength + scatter_px * (1.0 - bias_strength)
        var pz: float = biased_pz * bias_strength + scatter_pz * (1.0 - bias_strength)
        px = clamp(px, avail_x_min, max(avail_x_min, avail_x_max))
        pz = clamp(pz, avail_z_min, max(avail_z_min, avail_z_max))
        if not _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            entries.append({
                "position": Vector3(px, 0.0, pz),
                "yaw": yaw,
                "dims": dims,
                "footprint": Vector2(fp_x, fp_z),
                "canonical": canonical,
                "traits_input": canonical,
                "called": m.called,
                "on_host": false,
            })
            if m.family == "Surface":
                unclaimed_tables.append(entries.size() - 1)
            return
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    # Phase 2: fall through to full-room scatter.
    _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)

static func _place_scatter(
    m: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
    if dims.y > room_h - 0.4:
        var new_h = room_h - 0.4
        var ratio = new_h / dims.y
        dims.y = new_h
        var factor = 1.0 / sqrt(max(ratio, 0.001))
        dims.x *= factor
        dims.z *= factor

    var seeds = _seeds_from_canonical(canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = dims.x if yaw_idx % 2 == 0 else dims.z
    var fp_z: float = dims.z if yaw_idx % 2 == 0 else dims.x

    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING

    for retry in range(MAX_RETRIES):
        var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
        var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
        if avail_x_range <= 0.0 or avail_z_range <= 0.0:
            break
        var px = avail_x_min + x_seed * avail_x_range
        var pz = avail_z_min + z_seed * avail_z_range
        if _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            var r = _retry_seeds(x_seed, z_seed, retry)
            x_seed = r[0]; z_seed = r[1]
            continue
        entries.append({
            "position": Vector3(px, 0.0, pz),
            "yaw": yaw,
            "dims": dims,
            "footprint": Vector2(fp_x, fp_z),
            "canonical": canonical,
            "traits_input": canonical,
            "called": m.called,
            "on_host": false,
        })
        if m.family == "Surface":
            unclaimed_tables.append(entries.size() - 1)
        return
    push_warning("FurnitureLayout: dropped %s after %d retries" % [canonical, MAX_RETRIES])

# Collision check: returns true if rect (px, pz, fp_x, fp_z) overlaps any entry
# (with ITEM_GAP padding) or any rect in `forbidden`.
static func _rect_collides(px: float, pz: float, fp_x: float, fp_z: float,
                            entries: Array, forbidden: Array) -> bool:
    for e in entries:
        var ex = e.position.x; var ez = e.position.z
        var ew = e.footprint.x + ITEM_GAP; var ed = e.footprint.y + ITEM_GAP
        var overlap_x = (px < ex + ew) and (ex < px + fp_x + ITEM_GAP)
        var overlap_z = (pz < ez + ed) and (ez < pz + fp_z + ITEM_GAP)
        if overlap_x and overlap_z:
            return true
    for rect in forbidden:
        var rx1 = rect.position.x; var rz1 = rect.position.y
        var rx2 = rx1 + rect.size.x; var rz2 = rz1 + rect.size.y
        var overlap_rx = (px < rx2) and (rx1 < px + fp_x)
        var overlap_rz = (pz < rz2) and (rz1 < pz + fp_z)
        if overlap_rx and overlap_rz:
            return true
    return false

# Composite placement (spec §5.1). Emits N+1 entries sharing composite_id.
# If placement fails after MAX_RETRIES, drops with a warning — Task 7 replaces
# with cluster fallback.
static func _place_composite(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary
) -> void:
    var anchor: Dictionary = g.anchor
    var satellites: Array = g.satellites

    var anchor_dims: Vector3 = _compute_dims(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation)
    )
    if anchor_dims.y > room_h - 0.4:
        anchor_dims.y = room_h - 0.4

    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _compute_dims(float(s.bytes), s.item_name, bpv, float(s.size_modulation))
        if d.y > room_h - 0.4:
            d.y = room_h - 0.4
        sat_dims.append(d)

    var sat_for_reserve: Array = []
    for d in sat_dims:
        sat_for_reserve.append({"dims": d})
    var chair_reserve: float = _composite_chair_reserve(sat_for_reserve)

    var bbox_x: float = anchor_dims.x + 2.0 * chair_reserve
    var bbox_z: float = anchor_dims.z + 2.0 * chair_reserve

    var seeds = _seeds_from_canonical(anchor.canonical)
    var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]
    var yaw_idx: int = int(floor(yaw_seed * 4.0))
    var yaw: float = float(yaw_idx) * 90.0
    var fp_x: float = bbox_x if yaw_idx % 2 == 0 else bbox_z
    var fp_z: float = bbox_z if yaw_idx % 2 == 0 else bbox_x

    var avail_x_min = WALL_PADDING
    var avail_x_max = room_dims.x - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = room_dims.y - WALL_PADDING

    var placed: bool = false
    var composite_min_x: float = 0.0
    var composite_min_z: float = 0.0
    for retry in range(MAX_RETRIES):
        var avail_x_range = max(0.0, avail_x_max - avail_x_min - fp_x)
        var avail_z_range = max(0.0, avail_z_max - avail_z_min - fp_z)
        if avail_x_range <= 0.0 or avail_z_range <= 0.0:
            break
        var px = avail_x_min + x_seed * avail_x_range
        var pz = avail_z_min + z_seed * avail_z_range
        if not _rect_collides(px, pz, fp_x, fp_z, entries, forbidden):
            composite_min_x = px
            composite_min_z = pz
            placed = true
            break
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    if not placed:
        # Degrade to cluster — anchor + each satellite via cluster logic.
        var fallback_group := {
            "tier": "cluster",
            "kinship": g.kinship,
            "anchor": anchor,
            "satellites": satellites,
        }
        _place_cluster(fallback_group, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning)
        return

    var composite_id: String = "composite:" + anchor.canonical
    var chair_positions: Array = _composite_chair_positions(
        anchor.item_name, Vector2(anchor_dims.x, anchor_dims.z),
        chair_reserve, satellites.size()
    )

    # Anchor's unrotated corner within composite bbox.
    var anchor_local := Vector2(chair_reserve, chair_reserve)
    var anchor_rot_corner = _rotate_footprint_local(
        anchor_local, Vector2(anchor_dims.x, anchor_dims.z), yaw_idx, bbox_x, bbox_z
    )
    var anchor_world_pos = Vector3(
        composite_min_x + anchor_rot_corner.x,
        0.0,
        composite_min_z + anchor_rot_corner.y
    )
    var anchor_fp_x = anchor_dims.x if yaw_idx % 2 == 0 else anchor_dims.z
    var anchor_fp_z = anchor_dims.z if yaw_idx % 2 == 0 else anchor_dims.x
    entries.append({
        "position": anchor_world_pos,
        "yaw": yaw,
        "dims": anchor_dims,
        "footprint": Vector2(anchor_fp_x, anchor_fp_z),
        "canonical": anchor.canonical,
        "traits_input": anchor.canonical,
        "called": anchor.called,
        "on_host": false,
        "composite_id": composite_id,
    })
    unclaimed_tables.append(entries.size() - 1)

    for i in range(chair_positions.size()):
        var cp: Dictionary = chair_positions[i]
        var sat: Dictionary = satellites[i]
        var sdims: Vector3 = sat_dims[i]

        # Chair AABB within its cr × cr slot — depends on chair_local_yaw.
        var cly: int = int(cp.yaw)
        var chair_slot_fp_x: float
        var chair_slot_fp_z: float
        if cly % 180 == 0:
            chair_slot_fp_x = sdims.x
            chair_slot_fp_z = sdims.z
        else:
            chair_slot_fp_x = sdims.z
            chair_slot_fp_z = sdims.x

        var chair_local := Vector2(
            cp.position.x + (chair_reserve - chair_slot_fp_x) / 2.0,
            cp.position.y + (chair_reserve - chair_slot_fp_z) / 2.0,
        )
        var chair_rot_corner = _rotate_footprint_local(
            chair_local, Vector2(chair_slot_fp_x, chair_slot_fp_z),
            yaw_idx, bbox_x, bbox_z
        )
        var chair_world = Vector3(
            composite_min_x + chair_rot_corner.x,
            0.0,
            composite_min_z + chair_rot_corner.y
        )
        var chair_world_yaw: float = fposmod(yaw + cp.yaw, 360.0)

        var world_fp_x: float
        var world_fp_z: float
        if yaw_idx % 2 == 0:
            world_fp_x = chair_slot_fp_x
            world_fp_z = chair_slot_fp_z
        else:
            world_fp_x = chair_slot_fp_z
            world_fp_z = chair_slot_fp_x

        entries.append({
            "position": chair_world,
            "yaw": chair_world_yaw,
            "dims": sdims,
            "footprint": Vector2(world_fp_x, world_fp_z),
            "canonical": sat.canonical,
            "traits_input": sat.canonical,
            "called": sat.called,
            "on_host": false,
            "composite_id": composite_id,
        })

# Rotate the unrotated-local top-left corner (local_pos) of a rect with dims
# (local_dims) by yaw_idx × 90° inside an unrotated bbox (bbox_x, bbox_z).
# Returns the rotated rect's top-left corner in the rotated-frame.
static func _rotate_footprint_local(
    local_pos: Vector2, local_dims: Vector2, yaw_idx: int,
    bbox_x: float, bbox_z: float
) -> Vector2:
    var x = local_pos.x
    var z = local_pos.y
    var w = local_dims.x
    var h = local_dims.y
    match yaw_idx:
        0: return Vector2(x, z)
        1: return Vector2(bbox_z - z - h, x)
        2: return Vector2(bbox_x - x - w, bbox_z - z - h)
        3: return Vector2(z, bbox_x - x - w)
    return Vector2(x, z)

# Plant placement — landing on an unclaimed table or falling through to scatter.
static func _place_plant(
    m: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2
) -> void:
    if unclaimed_tables.is_empty():
        _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims)
        return
    var table_idx: int = unclaimed_tables.pop_front()
    var table: Dictionary = entries[table_idx]
    var raw_dims: Vector3 = _compute_dims(float(m.bytes), m.item_name, bpv, float(m.size_modulation))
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
        "canonical": m.canonical,
        "traits_input": m.canonical,
        "called": m.called,
        "on_host": true,
    })
