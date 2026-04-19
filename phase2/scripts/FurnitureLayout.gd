# Phase 2.6 furniture layout logic. Pure functions; no Godot nodes touched.
extends RefCounted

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

# Spec §5.5 — per-anchor slot allocation. Each slot specifies:
#   satellite_type: "dining-chair" etc., or "any" for tabletop slots that
#     accept any eligible satellite.
#   side: "long_a" | "long_b" | "short_1" | "short_2" | "centre"
#   slot: 0-indexed position within that side (floor slots only)
#   axis: "x" | "z" (tabletop slots only)
#   max_count: upper bound for tabletop slot (spreads via i/(N+1))
#
# Tabletop slots support up to max_count items distributed along the axis.
# Floor slots are individual satellite positions.
const _COMPOSITE_SIDE_ALLOC := {
    "desk": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "side-table": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "coffee-table": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 3},
        ],
    },
    "nightstand": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 2},
        ],
    },
    "bookshelf": {
        "floor_slots": [],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 4},
        ],
    },
    "regular-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "dinner-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
            {"side": "short_1", "satellite_type": "dining-chair", "slot": 0},
            {"side": "short_2", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 1},
        ],
    },
    "palace-long-table": {
        "floor_slots": [
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 2},
            {"side": "long_a", "satellite_type": "dining-chair", "slot": 3},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 0},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 1},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 2},
            {"side": "long_b", "satellite_type": "dining-chair", "slot": 3},
            {"side": "short_1", "satellite_type": "dining-chair", "slot": 0},
            {"side": "short_2", "satellite_type": "dining-chair", "slot": 0},
        ],
        "tabletop_slots": [
            {"side": "centre", "axis": "x", "satellite_type": "any", "max_count": 2},
        ],
    },
    "couch": {
        "floor_slots": [
            # Short-end satellites (existing).
            {"side": "short_1", "satellite_type": "side-table",     "slot": 0},
            {"side": "short_2", "satellite_type": "magazine-stack", "slot": 0},
            # U-shape armchair satellites.
            {"side": "front_u", "satellite_type": "armchair",       "slot": 0},  # left
            {"side": "front_u", "satellite_type": "armchair",       "slot": 1},  # right
            # Optional centre coffee-table — only filled if a coffee-table is available.
            {"side": "center_u", "satellite_type": "coffee-table",  "slot": 0},
        ],
        "tabletop_slots": [],
    },
    "single-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [],
    },
    "twin-bed": {
        "floor_slots": [
            {"side": "short_1", "satellite_type": "nightstand", "slot": 0},
            {"side": "short_2", "satellite_type": "nightstand", "slot": 0},
        ],
        "tabletop_slots": [],
    },
}

# Returns capacities dict for an anchor: satellite_item → max count.
# Combines floor_slots and tabletop_slots.
static func _composite_satellite_capacities(item_name: String) -> Dictionary:
    var out: Dictionary = {}
    if not _COMPOSITE_SIDE_ALLOC.has(item_name):
        return out
    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[item_name]
    for slot in alloc.get("floor_slots", []):
        var t: String = slot.satellite_type
        out[t] = out.get(t, 0) + 1
    for ts in alloc.get("tabletop_slots", []):
        var t2: String = ts.satellite_type
        if t2 == "any":
            # "any" tabletop — declare under synthetic umbrella key.
            out["tabletop_any"] = out.get("tabletop_any", 0) + int(ts.max_count)
        else:
            out[t2] = out.get(t2, 0) + int(ts.max_count)
    return out

# CHAIR_MARGIN = perimeter buffer around chair slots for the composite bbox.
const CHAIR_MARGIN: float = 0.15

# Derived uniform perimeter reservation: max satellite x/z dim + CHAIR_MARGIN.
static func _composite_chair_reserve(satellites: Array) -> float:
    var max_dim: float = 0.0
    for s in satellites:
        var d: Vector3 = s.dims
        max_dim = max(max_dim, max(d.x, d.z))
    return max_dim + CHAIR_MARGIN

# satellite_positions(anchor_item, anchor_dims, chair_reserve, satellite_counts)
# satellite_counts: {item_name: int} (e.g. {"dining-chair": 6, "vase": 1})
# Returns Array[{position: Vector2, yaw: float, vertical: String, satellite_type: String}].
static func _composite_satellite_positions(
    anchor_item: String, anchor_dims: Vector2, chair_reserve: float,
    satellite_counts: Dictionary
) -> Array:
    var out: Array = []
    if not _COMPOSITE_SIDE_ALLOC.has(anchor_item):
        return out
    var alloc: Dictionary = _COMPOSITE_SIDE_ALLOC[anchor_item]
    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.y
    var cr: float = chair_reserve

    # Group floor slots by (side, satellite_type) for evenly-distributed placement.
    var floor_by_side: Dictionary = {}  # (side+type) → list of slot dicts
    for slot in alloc.get("floor_slots", []):
        var key = "%s|%s" % [slot.side, slot.satellite_type]
        if not floor_by_side.has(key):
            floor_by_side[key] = []
        floor_by_side[key].append(slot)

    # Process each grouped side: place up to satellite_counts[type] from this side.
    var taken_per_type: Dictionary = {}
    for key in floor_by_side:
        var slots_arr: Array = floor_by_side[key]
        var first: Dictionary = slots_arr[0]
        var sat_type: String = first.satellite_type
        var to_place: int = min(slots_arr.size(),
            int(satellite_counts.get(sat_type, 0)) - int(taken_per_type.get(sat_type, 0)))
        if to_place <= 0:
            continue
        for i in range(to_place):
            var pos: Vector2
            # Satellite silhouettes have their front on +Z (chair back on -Z side).
            # Yaw here is the composite-local rotation that makes the chair's +Z
            # face the anchor's centre:
            #   long_a  (+Z of anchor): face -Z → yaw = 180
            #   long_b  (-Z of anchor): face +Z → yaw = 0
            #   short_1 (+X of anchor): face -X → yaw = 270
            #   short_2 (-X of anchor): face +X → yaw = 90
            # Positions are centred on the anchor's edge on the respective side
            # (e.g. short_1 at X = cr + anchor_x, short_2 at X = cr). The
            # previous code used 0.0 for short_2 / long_b which straddled the
            # bbox edge instead of the anchor edge — asymmetric with short_1
            # / long_a and invisible while placeholder prisms rendered the
            # same from every angle.
            var yaw: float = 0.0
            match first.side:
                "long_a":
                    var cx = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_x
                    pos = Vector2(cx - cr / 2.0, cr + anchor_z)
                    yaw = 180.0
                "long_b":
                    var cx2 = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_x
                    pos = Vector2(cx2 - cr / 2.0, cr)
                    yaw = 0.0
                "short_1":
                    var cz = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_z
                    pos = Vector2(cr + anchor_x, cz - cr / 2.0)
                    yaw = 270.0
                "short_2":
                    var cz2 = cr + float(i + 1) / float(slots_arr.size() + 1) * anchor_z
                    pos = Vector2(cr, cz2 - cr / 2.0)
                    yaw = 90.0
            out.append({
                "position": pos,
                "yaw": yaw,
                "vertical": "floor",
                "satellite_type": sat_type,
            })
            taken_per_type[sat_type] = int(taken_per_type.get(sat_type, 0)) + 1

    # Tabletop slots — distribute along the configured axis at i/(N+1).
    for ts in alloc.get("tabletop_slots", []):
        var pool_type: String = ts.satellite_type
        var max_n: int = int(ts.max_count)
        # Collect remaining satellite items eligible for this tabletop slot.
        var remaining: Array = []
        for item_name in satellite_counts:
            if pool_type != "any" and item_name != pool_type:
                continue
            var remaining_count: int = int(satellite_counts[item_name]) - int(taken_per_type.get(item_name, 0))
            for _i in range(remaining_count):
                remaining.append(item_name)
        if remaining.is_empty():
            continue
        var n_to_place: int = min(remaining.size(), max_n)
        for i in range(n_to_place):
            var item: String = remaining[i]
            var pos2: Vector2
            if ts.axis == "x":
                var cx3 = cr + float(i + 1) / float(n_to_place + 1) * anchor_x
                pos2 = Vector2(cx3, cr + anchor_z / 2.0)
            else:  # axis == "z"
                var cz3 = cr + float(i + 1) / float(n_to_place + 1) * anchor_z
                pos2 = Vector2(cr + anchor_x / 2.0, cz3)
            out.append({
                "position": pos2,
                "yaw": 0.0,
                "vertical": "tabletop",
                "satellite_type": item,
            })
            taken_per_type[item] = int(taken_per_type.get(item, 0)) + 1
    return out

# Per-anchor placement affinity; drives FurniturePlacer strategy selection.
# "wall"   — anchor's back (composite-local -Z) flush to a room wall.
# "center" — anchor placed via golden-angle spiral from the room centre.
# "any"    — anchor scattered (hash-driven random position).
# Items not in the dict default to "any".
const _WALL_AFFINITY := {
    "single-bed":        "wall",
    "twin-bed":          "wall",
    "desk":              "wall",
    "wardrobe":          "wall",
    "armoire":           "wall",
    "dresser":           "wall",
    "chest-of-drawers":  "wall",
    "bookshelf":         "wall",
    "couch":             "wall",
    "dinner-table":      "center",
    "regular-table":     "center",
    "palace-long-table": "center",
    "coffee-table":      "center",
    "side-table":        "any",
    "nightstand":        "any",
    "small-round-table": "any",
}

# Item aspect ratios in Godot axis order (x-footprint, y-height, z-footprint).
# Values expressed in real-world metres; only ratios matter since
# `_compute_dims_tiered` normalises the product at build time. Doorway
# reference: DOOR_H=6.4 scene units = 2.40 m, so 1 scene unit ≈ 0.375 m.
# Heights are real — e.g. dining-chair y=1.00 means a 1 m tall chair; chair
# seat (0.53 × y) lands below dining-table top (0.75) with legroom between.
const ASPECTS := {
    "folding-chair":      Vector3(0.45, 0.95, 0.45),
    "dining-chair":       Vector3(0.50, 1.00, 0.55),
    "armchair":           Vector3(0.85, 0.90, 0.90),
    "couch":              Vector3(2.00, 0.80, 0.90),
    "single-bed":         Vector3(1.00, 0.60, 2.00),
    "twin-bed":           Vector3(1.35, 0.60, 2.00),
    "small-round-table":  Vector3(0.80, 0.75, 0.80),
    "side-table":         Vector3(0.45, 0.60, 0.45),
    "regular-table":      Vector3(1.40, 0.75, 0.90),
    # desk z raised from 0.70 to 0.84 so the aspect product matches
    # regular-table's (0.945), giving both items the same normalised y
    # and therefore the same height at equal volume.
    "desk":               Vector3(1.50, 0.75, 0.84),
    "dinner-table":       Vector3(2.20, 0.75, 1.00),
    "palace-long-table":  Vector3(4.00, 0.85, 1.20),
    "magazine-rack":      Vector3(0.45, 0.70, 0.35),
    "nightstand":         Vector3(0.45, 0.65, 0.40),
    "chest-of-drawers":   Vector3(0.90, 1.20, 0.55),
    "dresser":            Vector3(1.50, 0.85, 0.55),
    "armoire":            Vector3(1.20, 2.10, 0.60),
    "wardrobe":           Vector3(1.20, 2.00, 0.60),
    "plant-pot":          Vector3(0.25, 0.30, 0.25),
    "potted-plant":       Vector3(0.30, 0.50, 0.30),
    "floor-plant":        Vector3(0.50, 1.20, 0.50),
    "mannequin":          Vector3(0.45, 1.80, 0.35),
    "suit-of-armor":      Vector3(0.60, 1.85, 0.50),
    "sculpture":          Vector3(0.80, 1.40, 0.80),
    "vase":               Vector3(0.15, 0.35, 0.15),
    "lamp":               Vector3(0.30, 1.50, 0.30),
    "magazine-stack":     Vector3(0.25, 0.10, 0.20),
    "book-stack":         Vector3(0.25, 0.30, 0.20),
    "picture-frame":      Vector3(0.40, 0.50, 0.05),
    "coffee-table":       Vector3(1.20, 0.45, 0.60),
    "bookshelf":          Vector3(0.90, 1.90, 0.35),
}

const _FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")
const _BoxTraits = preload("res://scripts/BoxTraits.gd")

# Items that attract to tabletops via the post-pass instead of scattering.
# floor-plant is standalone (always scatters); potted-plant gone in 2.6.
const TABLETOP_ITEMS := ["plant-pot", "vase"]

static func _is_tabletop_item(item_name: String) -> bool:
    return TABLETOP_ITEMS.has(item_name)

# Deterministic [0,1) seeds for position/yaw derived from canonical via SHA-256.
# Uses a "#pos"-suffixed hash so the seed is independent of the trait slots.
static func _seeds_from_canonical(canonical: String) -> Array:
    var bt := _BoxTraits.new()
    var slots: Array = bt.traits_slots(canonical + "#pos")
    var x_seed = float(slots[0]) / 16.0
    var z_seed = float(slots[1]) / 16.0
    var yaw_seed = float(slots[2]) / 16.0
    return [x_seed, z_seed, yaw_seed]

# Tier-aware dims. Big-tier sizes remain byte-driven (legacy behavior).
# Small-tier sizes lerp between a uniform scene-wide base volume and byte-driven
# via stsv ∈ [0, 1]. stsv=0 → all small items same size; stsv=1 → byte-driven.
static func _compute_dims_tiered(
    bytes: float, item_name: String, bpv: float, size_modulation: float,
    tier: String, stsv: float, stbv: float
) -> Vector3:
    var vol: float
    if tier == "big":
        vol = (bytes / bpv) * size_modulation
    else:
        var byte_driven: float = (bytes / bpv) * size_modulation
        # Uniform branch skips size_modulation so stsv=0 gives truly identical
        # dims across small-tier members — otherwise hash-driven modulation
        # leaks ~10% variance that the "uniform" label promises to suppress.
        var uniform: float = stbv
        vol = lerp(uniform, byte_driven, stsv)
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

    # Pre-compute small-tier base volume from input groups.
    # Average bytes among tier="small" members, halved; drives uniform size
    # when small_tier_size_variation = 0.
    var small_byte_total: float = 0.0
    var small_byte_count: int = 0
    for g in groups:
        if g.anchor.get("tier", "big") == "small":
            small_byte_total += float(g.anchor.bytes); small_byte_count += 1
        for s in g.satellites:
            if s.get("tier", "big") == "small":
                small_byte_total += float(s.bytes); small_byte_count += 1
    var small_avg_bytes: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5
    var stbv: float = small_avg_bytes / bpv
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))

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
                _place_composite(g, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning, stsv, stbv)
            "cluster":
                # Plants collected globally; non-plants go through cluster dispatch.
                var non_plant_sats: Array = []
                for s in g.satellites:
                    if _is_tabletop_item(s.item_name):
                        plant_members.append(s)
                    else:
                        non_plant_sats.append(s)
                if _is_tabletop_item(g.anchor.item_name):
                    plant_members.append(g.anchor)
                    for s in non_plant_sats:
                        _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)
                else:
                    var g_filtered: Dictionary = {
                        "tier": "cluster",
                        "kinship": g.kinship,
                        "anchor": g.anchor,
                        "satellites": non_plant_sats,
                    }
                    _place_cluster(g_filtered, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning, stsv, stbv)
            _:  # scatter
                if _is_tabletop_item(g.anchor.item_name):
                    plant_members.append(g.anchor)
                else:
                    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)

    for m in plant_members:
        _place_plant(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)

    return entries

# -----------------------------------------------------------------------------
# Placement helpers (Task 6)
# -----------------------------------------------------------------------------

const DEFAULT_CLUSTER_BIAS_STRENGTH: float = 0.7
const DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR: float = 2.5

# Cluster placement — anchor scattered, satellites biased toward anchor pos.
static func _place_cluster(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary,
    stsv: float, stbv: float
) -> void:
    _place_scatter(g.anchor, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)
    # If anchor failed to place, satellites scatter independently.
    var anchor_entry: Dictionary = {}
    for e in entries:
        if e.canonical == g.anchor.canonical:
            anchor_entry = e
            break
    if anchor_entry.is_empty():
        for s in g.satellites:
            _place_scatter(s, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)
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
            entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv
        )
        # Height alignment for nightstands paired with beds — applies when the
        # group was composited but fell back to cluster (composite bbox
        # couldn't fit the room), or when grouping itself chose cluster tier.
        if (g.anchor.item_name == "single-bed" or g.anchor.item_name == "twin-bed") \
                and s.item_name == "nightstand":
            if not entries.is_empty() and entries[-1].get("canonical", "") == s.canonical:
                var target_y: float = 0.8 * anchor_entry.dims.y / 0.98
                entries[-1]["dims"] = Vector3(
                    entries[-1].dims.x, target_y, entries[-1].dims.z)

static func _place_cluster_satellite(
    m: Dictionary, bpv: float, anchor_cx: float, anchor_cz: float,
    bias_radius: float, bias_strength: float,
    entries: Array, unclaimed_tables: Array, forbidden: Array,
    room_h: float, room_dims: Vector2, stsv: float, stbv: float
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims_tiered(float(m.bytes), m.item_name, bpv, float(m.size_modulation),
        m.get("tier", "big"), stsv, stbv)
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
                "kin_key": m.get("kin_key", ""),
            })
            if m.family == "Surface":
                unclaimed_tables.append(entries.size() - 1)
            return
        var r = _retry_seeds(x_seed, z_seed, retry)
        x_seed = r[0]; z_seed = r[1]

    # Phase 2: fall through to full-room scatter.
    _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)

static func _place_scatter(
    m: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, stsv: float, stbv: float
) -> void:
    var canonical: String = m.canonical
    var dims = _compute_dims_tiered(float(m.bytes), m.item_name, bpv, float(m.size_modulation),
        m.get("tier", "big"), stsv, stbv)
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
            "kin_key": m.get("kin_key", ""),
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

# Composite placement (spec §5.5). Emits N+1 entries sharing composite_id.
# Anchor + each satellite written to entries; Surface satellites placed on the
# floor (e.g., side-table next to couch) join unclaimed_tables so subsequent
# plants/vases can attract to them. Falls back to cluster on placement failure.
static func _place_composite(
    g: Dictionary, bpv: float, entries: Array, unclaimed_tables: Array,
    forbidden: Array, room_h: float, room_dims: Vector2, tuning: Dictionary,
    stsv: float, stbv: float
) -> void:
    var anchor: Dictionary = g.anchor
    var satellites: Array = g.satellites

    var anchor_dims: Vector3 = _compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv
    )
    if anchor_dims.y > room_h - 0.4:
        anchor_dims.y = room_h - 0.4

    # Per-satellite dims (before yaw).
    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _compute_dims_tiered(float(s.bytes), s.item_name, bpv, float(s.size_modulation),
            s.get("tier", "big"), stsv, stbv)
        if d.y > room_h - 0.4:
            d.y = room_h - 0.4
        sat_dims.append(d)
    # Align nightstand height to bed mattress top: bed's mattress surface is
    # at ~0.8 × bed.dims.y, nightstand's usable top at ~0.98 × its dims.y —
    # rescale nightstand Y so the two surfaces meet flush.
    if anchor.item_name == "single-bed" or anchor.item_name == "twin-bed":
        for si in range(satellites.size()):
            if satellites[si].item_name == "nightstand":
                var target_y: float = 0.8 * anchor_dims.y / 0.98
                sat_dims[si] = Vector3(sat_dims[si].x, target_y, sat_dims[si].z)
    # Chair satellites of tables/desks: rescale uniformly so chair.dims.y =
    # 1.33 × anchor.dims.y. Chair seat lands at 0.53 × chair.dims.y =
    # 0.705 × anchor.dims.y, well below the anchor's top surface at
    # 0.92 × anchor.dims.y — prevents the "chair fused into desk" look
    # where a small-bytes anchor happens to be shorter than a stbv-driven
    # chair.
    var chair_host_items := PackedStringArray([
        "desk", "regular-table", "dinner-table", "palace-long-table"])
    if anchor.item_name in chair_host_items:
        for si in range(satellites.size()):
            if satellites[si].item_name != "dining-chair":
                continue
            var target_chair_y: float = 1.33 * anchor_dims.y
            var scale: float = target_chair_y / max(sat_dims[si].y, 0.001)
            sat_dims[si] = sat_dims[si] * scale
    var chair_reserve: float = _composite_chair_reserve(_satellites_with_dims(satellites, sat_dims))
    var bbox_x: float = anchor_dims.x + 2.0 * chair_reserve
    var bbox_z: float = anchor_dims.z + 2.0 * chair_reserve

    # Composite yaw from anchor canonical hash.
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
        # Fallback: cluster.
        var fallback_group := {
            "tier": "cluster",
            "kinship": g.kinship,
            "anchor": anchor,
            "satellites": satellites,
        }
        _place_cluster(fallback_group, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, tuning, stsv, stbv)
        return

    var composite_id: String = "composite:" + anchor.canonical

    # Emit anchor entry.
    var anchor_local := Vector2(chair_reserve, chair_reserve)
    var anchor_rot_corner = _rotate_footprint_local(
        anchor_local, Vector2(anchor_dims.x, anchor_dims.z), yaw_idx, bbox_x, bbox_z)
    var anchor_world_pos = Vector3(
        composite_min_x + anchor_rot_corner.x, 0.0, composite_min_z + anchor_rot_corner.y)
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
        "composite_role": "anchor",
        "kin_key": anchor.get("kin_key", ""),
    })
    if anchor.get("family", "") == "Surface":
        unclaimed_tables.append(entries.size() - 1)

    # Build satellite_counts dict for the helper.
    var sat_counts: Dictionary = {}
    for s in satellites:
        sat_counts[s.item_name] = sat_counts.get(s.item_name, 0) + 1
    var slot_positions: Array = _composite_satellite_positions(
        anchor.item_name, Vector2(anchor_dims.x, anchor_dims.z), chair_reserve, sat_counts)

    # Emit satellites by walking slot_positions in order.
    # Per slot, find the first un-emitted satellite of the matching type.
    var emitted_indices: Dictionary = {}  # satellites array index → bool
    for i in range(slot_positions.size()):
        var cp: Dictionary = slot_positions[i]
        var sat_idx: int = -1
        for si in range(satellites.size()):
            if emitted_indices.has(si):
                continue
            if satellites[si].item_name != cp.satellite_type:
                continue
            sat_idx = si
            break
        if sat_idx < 0:
            continue
        emitted_indices[sat_idx] = true
        var sat: Dictionary = satellites[sat_idx]
        var sdims: Vector3 = sat_dims[sat_idx]

        var cly: int = int(cp.yaw)
        var chair_slot_fp_x: float
        var chair_slot_fp_z: float
        if cly % 180 == 0:
            chair_slot_fp_x = sdims.x
            chair_slot_fp_z = sdims.z
        else:
            chair_slot_fp_x = sdims.z
            chair_slot_fp_z = sdims.x

        # Non-chair satellites (nightstand, side-table, etc.) should not
        # straddle the anchor's edge — they sit flush against it, fully
        # outside. The outward direction is the satellite's back direction
        # in composite-local (chair -Z rotated by yaw):
        #   yaw 0   → outward -Z
        #   yaw 90  → outward -X
        #   yaw 180 → outward +Z
        #   yaw 270 → outward +X
        var cp_position: Vector2 = cp.position
        if cp.satellite_type != "dining-chair":
            var outset: Vector2 = Vector2.ZERO
            var cly_mod: int = ((cly % 360) + 360) % 360
            match cly_mod:
                0:   outset = Vector2(0.0, -chair_slot_fp_z / 2.0)
                90:  outset = Vector2(-chair_slot_fp_x / 2.0, 0.0)
                180: outset = Vector2(0.0,  chair_slot_fp_z / 2.0)
                270: outset = Vector2( chair_slot_fp_x / 2.0, 0.0)
            cp_position = cp.position + outset

        var chair_local := Vector2(
            cp_position.x - chair_slot_fp_x / 2.0,
            cp_position.y - chair_slot_fp_z / 2.0,
        )
        var chair_rot_corner = _rotate_footprint_local(
            chair_local, Vector2(chair_slot_fp_x, chair_slot_fp_z), yaw_idx, bbox_x, bbox_z)

        # Vertical: floor → y=0; tabletop → y=anchor_dims.y.
        var sat_y: float = 0.0 if cp.vertical == "floor" else float(anchor_dims.y)
        var chair_world = Vector3(
            composite_min_x + chair_rot_corner.x, sat_y, composite_min_z + chair_rot_corner.y)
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
            "on_host": cp.vertical == "tabletop",
            "composite_id": composite_id,
            "composite_role": "satellite",
            "kin_key": sat.get("kin_key", ""),
        })
        if sat.get("family", "") == "Surface" and cp.vertical == "floor":
            # Surface satellites placed on floor (e.g. side-table next to couch)
            # become unclaimed for later plants. Tabletop satellites are already
            # on a host so they don't add new tables.
            unclaimed_tables.append(entries.size() - 1)

# Helper: zip satellites with their pre-computed dims for chair_reserve calc.
static func _satellites_with_dims(satellites: Array, dims_arr: Array) -> Array:
    var out: Array = []
    for i in range(satellites.size()):
        out.append({"dims": dims_arr[i]})
    return out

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
    forbidden: Array, room_h: float, room_dims: Vector2, stsv: float, stbv: float
) -> void:
    if unclaimed_tables.is_empty():
        _place_scatter(m, bpv, entries, unclaimed_tables, forbidden, room_h, room_dims, stsv, stbv)
        return
    var table_idx: int = unclaimed_tables.pop_front()
    var table: Dictionary = entries[table_idx]
    var raw_dims: Vector3 = _compute_dims_tiered(float(m.bytes), m.item_name, bpv, float(m.size_modulation),
        m.get("tier", "big"), stsv, stbv)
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
        "kin_key": m.get("kin_key", ""),
    })
