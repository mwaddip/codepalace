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

# Cluster unit. Anchor at origin; satellites at hash-biased offsets within
# bias_radius * anchor.footprint_max. Bbox covers all members + gap.
static func compose_cluster(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    push_error("compose_cluster not yet implemented")
    return {}

# Composite unit. Anchor at origin; satellites positioned per ALLOC slot
# geometry. Nested tabletop slots filled one level deep. Nightstand-to-bed
# and chair-to-anchor rescales applied to member dims.
static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    push_error("compose_composite not yet implemented")
    return {}
