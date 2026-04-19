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

# CHAIR_MARGIN = perimeter buffer around chair slots for the composite bbox.
# Preserved for FurnitureComposite to import.
const CHAIR_MARGIN: float = 0.15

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
# `compute_dims_tiered` normalises the product at build time. Doorway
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
static func compute_dims_tiered(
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

# -----------------------------------------------------------------------------
# Orchestrator (phase 2.5.1 composite-unit refactor)
# -----------------------------------------------------------------------------

const _FurnitureComposite = preload("res://scripts/FurnitureComposite.gd")
const _FurniturePlacer = preload("res://scripts/FurniturePlacer.gd")

# layout_room — thin orchestrator.
# group → compose → place → return Array[FurnitureUnit].
# Consumers read units directly; the renderer iterates and builds Node3D subtrees.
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
        "room_dims must be positive")

    # Scene-room-wide small-tier base volume. Drives the uniform branch of
    # compute_dims_tiered so stsv=0 yields identical dims across scatter /
    # cluster / composite groups in the same room. Pre-computed here and
    # threaded through tuning so composers share the same reference.
    var small_byte_total: float = 0.0
    var small_byte_count: int = 0
    for g in groups:
        if g.anchor.get("tier", "big") == "small":
            small_byte_total += float(g.anchor.bytes); small_byte_count += 1
        for s in g.satellites:
            if s.get("tier", "big") == "small":
                small_byte_total += float(s.bytes); small_byte_count += 1
    var stbv_scene: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5 / bpv
    var tuning_with_stbv: Dictionary = tuning.duplicate()
    tuning_with_stbv["stbv"] = stbv_scene

    # Compose each group into a FurnitureUnit.
    var units: Array = []
    for g in groups:
        match g.tier:
            "composite":
                var cu: Dictionary = _FurnitureComposite.compose_composite(g, bpv, tuning_with_stbv)
                units.append(cu)
                # Overflow: satellites that didn't fit into ALLOC slots
                # become individual scatter units so they still render.
                for om in cu.get("overflow_members", []):
                    units.append(_FurnitureComposite.compose_scatter(om, bpv, tuning_with_stbv))
            "cluster":
                units.append(_FurnitureComposite.compose_cluster(g, bpv, tuning_with_stbv))
            _:  # scatter
                units.append(_FurnitureComposite.compose_scatter(g.anchor, bpv, tuning_with_stbv))

    # Cap each unit's member heights to room_h - 0.4 (same clamp as pre-refactor).
    for u in units:
        for m in u.members:
            if m.dims.y > room_h - 0.4:
                var new_h: float = room_h - 0.4
                var ratio: float = new_h / m.dims.y
                var factor: float = 1.0 / sqrt(max(ratio, 0.001))
                m.dims = Vector3(m.dims.x * factor, new_h, m.dims.z * factor)

    # Place units in room via strategy dispatch.
    return _FurniturePlacer.place(units, room_dims, box_obstacles, doorways, tuning)
