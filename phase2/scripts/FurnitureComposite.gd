# Phase 2.5.1 furniture compositor. Pure functions; no Godot nodes; no room
# coords in inputs or outputs. Given a group (composite/cluster/scatter) plus
# bpv + tuning, produces a FurnitureUnit with a manifest of members in a
# composite-local frame. Room placement is applied later by FurniturePlacer.
#
# FurnitureUnit schema:
# {
#   root_position:    Vector3,        # room-local; set by placer (not here)
#   root_yaw:         float,          # room-local; set by placer (not here)
#   bbox:             Vector2,        # composite-local axis-aligned footprint
#   world_footprint:  Vector2,        # room-local, after root_yaw; set by placer
#   members:          Array[Dictionary],  # anchor first, then satellites
#   strategy:         String,         # set by placer
#   dropped:          bool,           # set by placer
# }
#
# Member schema:
# {
#   canonical:       String,
#   item_name:       String,
#   bytes:           int,
#   called:          bool,
#   family:          String,
#   tier:            String,
#   size_modulation: float,
#   dims:            Vector3,         # post-scaling
#   local_offset:    Vector3,         # composite-local; member centre
#   local_yaw:       float,           # composite-local; 0/90/180/270
#   role:            String,          # "anchor" | "satellite"
#   vertical:        String,          # "floor" | "tabletop"
#   kin_key:         String,
#   composite_id:    String,
# }
extends RefCounted

const _FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

# -----------------------------------------------------------------------------
# Public entry points
# -----------------------------------------------------------------------------

# Trivial 1-member scatter unit. Anchor at origin; bbox = dims x/z.
static func compose_scatter(member: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
    var stbv: float = (float(member.bytes) * 0.5) / bpv
    var dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(member.bytes), member.item_name, bpv, float(member.size_modulation),
        member.get("tier", "big"), stsv, stbv
    )
    var composite_id: String = "scatter:" + member.canonical
    var m: Dictionary = _member_dict(member, dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)
    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             Vector2(dims.x, dims.z),
        "world_footprint":  Vector2.ZERO,
        "members":          [m],
        "strategy":         "",
        "dropped":          false,
    }

# Shared member-dict builder.
static func _member_dict(src: Dictionary, dims: Vector3, local_offset: Vector3,
                         local_yaw: float, role: String, vertical: String,
                         composite_id: String) -> Dictionary:
    return {
        "canonical":       src.canonical,
        "item_name":       src.item_name,
        "bytes":           int(src.bytes),
        "called":          bool(src.called),
        "family":          String(src.get("family", "")),
        "tier":            String(src.get("tier", "big")),
        "size_modulation": float(src.size_modulation),
        "dims":            dims,
        "local_offset":    local_offset,
        "local_yaw":       local_yaw,
        "role":            role,
        "vertical":        vertical,
        "kin_key":         String(src.get("kin_key", src.canonical)),
        "composite_id":    composite_id,
    }

const DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR: float = 2.5
const CLUSTER_MEMBER_GAP: float = 0.3

# Deterministic [0,1) seeds from canonical — same formula as FurnitureLayout.
static func _seeds_from_canonical(canonical: String) -> Array:
    return _FurnitureLayout._seeds_from_canonical(canonical)

# Cluster bakes satellites at hash-biased offsets around the anchor in the
# cluster's local frame (anchor at origin). No room coords involved.
static func compose_cluster(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))
    var bias_factor: float = float(tuning.get("cluster_bias_radius_factor", DEFAULT_CLUSTER_BIAS_RADIUS_FACTOR))

    var stbv_total: float = float(anchor.bytes)
    var n: int = 1
    for s in satellites:
        stbv_total += float(s.bytes); n += 1
    var stbv: float = (stbv_total / float(n)) * 0.5 / bpv

    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)
    var max_anchor_fp: float = max(anchor_dims.x, anchor_dims.z)
    var bias_radius: float = bias_factor * max_anchor_fp

    var composite_id: String = "cluster:" + anchor.canonical

    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    var min_x: float = -anchor_dims.x / 2.0
    var max_x: float =  anchor_dims.x / 2.0
    var min_z: float = -anchor_dims.z / 2.0
    var max_z: float =  anchor_dims.z / 2.0

    for s in satellites:
        var sd: Vector3 = _FurnitureLayout.compute_dims_tiered(
            float(s.bytes), s.item_name, bpv, float(s.size_modulation),
            s.get("tier", "big"), stsv, stbv)
        var seeds: Array = _seeds_from_canonical(s.canonical)
        var x_seed: float = seeds[0]
        var z_seed: float = seeds[1]
        var off_x: float = (x_seed * 2.0 - 1.0) * bias_radius
        var off_z: float = (z_seed * 2.0 - 1.0) * bias_radius
        var offset: Vector3 = Vector3(off_x, 0.0, off_z)
        members.append(_member_dict(s, sd, offset, 0.0, "satellite", "floor", composite_id))
        min_x = min(min_x, off_x - sd.x / 2.0)
        max_x = max(max_x, off_x + sd.x / 2.0)
        min_z = min(min_z, off_z - sd.z / 2.0)
        max_z = max(max_z, off_z + sd.z / 2.0)

    var bbox := Vector2((max_x - min_x) + CLUSTER_MEMBER_GAP, (max_z - min_z) + CLUSTER_MEMBER_GAP)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }

# Composite unit. Anchor at origin; satellites positioned per ALLOC slot
# geometry. Nested tabletop slots filled one level deep. Nightstand-to-bed
# and chair-to-anchor rescales applied to member dims.
static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))

    # Small-tier reference volume — mirrors FurnitureLayout.layout_room.
    var small_byte_total: float = 0.0
    var small_byte_count: int = 0
    if anchor.get("tier", "big") == "small":
        small_byte_total += float(anchor.bytes); small_byte_count += 1
    for s in satellites:
        if s.get("tier", "big") == "small":
            small_byte_total += float(s.bytes); small_byte_count += 1
    var stbv: float = (small_byte_total / float(max(small_byte_count, 1))) * 0.5 / bpv

    # Anchor dims.
    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)

    var composite_id: String = "composite:" + anchor.canonical
    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    # Satellite slots handled in subsequent tasks; for now return anchor-only.
    var bbox := Vector2(anchor_dims.x, anchor_dims.z)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }
