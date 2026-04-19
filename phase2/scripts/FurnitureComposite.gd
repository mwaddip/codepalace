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
    push_error("compose_scatter not yet implemented")
    return {}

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
