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
    # Prefer scene-room-wide stbv passed by the orchestrator; fall back to
    # per-member when called in isolation (tests, experiments).
    var stbv: float = float(tuning.get("stbv", (float(member.bytes) * 0.5) / bpv))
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
        "bbox_offset":      Vector3.ZERO,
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

    var stbv: float
    if tuning.has("stbv"):
        stbv = float(tuning["stbv"])
    else:
        var stbv_total: float = float(anchor.bytes)
        var n: int = 1
        for s in satellites:
            stbv_total += float(s.bytes); n += 1
        stbv = (stbv_total / float(n)) * 0.5 / bpv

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
    var bbox_offset := Vector3((min_x + max_x) / 2.0, 0.0, (min_z + max_z) / 2.0)

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "bbox_offset":      bbox_offset,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "strategy":         "",
        "dropped":          false,
    }

const CHAIR_MARGIN: float = 0.15
const CHAIR_UNDER_TABLE_HEIGHT_FACTOR: float = 1.33
const CHAIR_HOST_ITEMS := [
    "desk", "regular-table", "dinner-table", "palace-long-table"
]
const DEFAULT_FRONT_U_GAP: float = 0.5
const DEFAULT_CENTER_U_GAP: float = 0.3

# Items eligible for "any" tabletop slots. A chair, bed, or wardrobe landing
# on top of a table is a bug. Only tabletop-friendly items qualify.
const TABLETOP_ELIGIBLE := [
    "plant-pot", "vase", "book-stack", "magazine-stack", "picture-frame"
]

# Composite unit. Anchor at origin; satellites positioned per ALLOC slot
# geometry. Nested tabletop slots filled one level deep. Nightstand-to-bed
# and chair-to-anchor rescales applied to member dims.
static func compose_composite(group: Dictionary, bpv: float, tuning: Dictionary) -> Dictionary:
    var anchor: Dictionary = group.anchor
    var satellites: Array = group.satellites
    var stsv: float = float(tuning.get("small_tier_size_variation", 0.0))

    var stbv: float
    if tuning.has("stbv"):
        stbv = float(tuning["stbv"])
    else:
        var small_byte_total: float = 0.0
        var small_byte_count: int = 0
        if anchor.get("tier", "big") == "small":
            small_byte_total += float(anchor.bytes); small_byte_count += 1
        for s in satellites:
            if s.get("tier", "big") == "small":
                small_byte_total += float(s.bytes); small_byte_count += 1
        stbv = (small_byte_total / float(max(small_byte_count, 1))) * 0.5 / bpv

    var anchor_dims: Vector3 = _FurnitureLayout.compute_dims_tiered(
        float(anchor.bytes), anchor.item_name, bpv, float(anchor.size_modulation),
        anchor.get("tier", "big"), stsv, stbv)

    # Per-satellite dims.
    var sat_dims: Array = []
    for s in satellites:
        var d: Vector3 = _FurnitureLayout.compute_dims_tiered(
            float(s.bytes), s.item_name, bpv, float(s.size_modulation),
            s.get("tier", "big"), stsv, stbv)
        sat_dims.append(d)

    # Nightstand-to-bed rescale: so nightstand's top (0.98 × ns.y) meets bed's
    # mattress top (0.8 × bed.y). Applied before chair-under-table rescale.
    if anchor.item_name == "single-bed" or anchor.item_name == "twin-bed":
        for si in range(satellites.size()):
            if satellites[si].item_name != "nightstand": continue
            var target_y: float = 0.8 * anchor_dims.y / 0.98
            sat_dims[si] = Vector3(sat_dims[si].x, target_y, sat_dims[si].z)

    # Chair-under-table rescale: chair dims.y = 1.33 * anchor.dims.y.
    if anchor.item_name in CHAIR_HOST_ITEMS:
        for si in range(satellites.size()):
            if satellites[si].item_name != "dining-chair":
                continue
            var target_y: float = CHAIR_UNDER_TABLE_HEIGHT_FACTOR * anchor_dims.y
            var scale: float = target_y / max(sat_dims[si].y, 0.001)
            sat_dims[si] = sat_dims[si] * scale

    var composite_id: String = "composite:" + anchor.canonical
    var members: Array = [_member_dict(anchor, anchor_dims, Vector3.ZERO, 0.0, "anchor", "floor", composite_id)]

    var alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC.get(anchor.item_name, {})
    var floor_slots: Array = alloc.get("floor_slots", [])

    # Group floor slots by (side, satellite_type) for even distribution along a side.
    var slots_by_side_type: Dictionary = {}
    for slot in floor_slots:
        var key: String = "%s|%s" % [slot.side, slot.satellite_type]
        if not slots_by_side_type.has(key):
            slots_by_side_type[key] = []
        slots_by_side_type[key].append(slot)

    # Assign satellites to slots greedily.
    var emitted_satellite_indices: Dictionary = {}
    for key in slots_by_side_type:
        var slots_arr: Array = slots_by_side_type[key]
        var first: Dictionary = slots_arr[0]
        var sat_type: String = first.satellite_type

        # Collect unemitted satellite indices of matching type.
        var sat_indices: Array = []
        for si in range(satellites.size()):
            if emitted_satellite_indices.has(si): continue
            if satellites[si].item_name != sat_type: continue
            sat_indices.append(si)
        if sat_indices.is_empty(): continue

        var to_place: int = min(slots_arr.size(), sat_indices.size())
        for i in range(to_place):
            var si: int = sat_indices[i]
            var slot: Dictionary = slots_arr[i]
            var offset_yaw: Array = _floor_slot_offset_yaw(
                slot.side, i, to_place, anchor_dims, sat_dims[si], sat_type, tuning)
            var local_offset: Vector3 = offset_yaw[0]
            var local_yaw: float = offset_yaw[1]
            members.append(_member_dict(
                satellites[si], sat_dims[si], local_offset, local_yaw,
                "satellite", "floor", composite_id))
            emitted_satellite_indices[si] = true

    # Process anchor's direct tabletop_slots.
    var tabletop_slots: Array = alloc.get("tabletop_slots", [])
    for ts in tabletop_slots:
        var pool_type: String = ts.satellite_type  # "any" or a specific item
        var max_n: int = int(ts.max_count)

        # Collect eligible satellites not yet emitted. "any" pool is
        # whitelisted to TABLETOP_ELIGIBLE so a leftover chair can't end up
        # on top of a table.
        var candidates: Array = []
        for si in range(satellites.size()):
            if emitted_satellite_indices.has(si): continue
            if pool_type == "any":
                if not TABLETOP_ELIGIBLE.has(satellites[si].item_name): continue
            elif satellites[si].item_name != pool_type:
                continue
            candidates.append(si)
        if candidates.is_empty(): continue

        var n_to_place: int = min(candidates.size(), max_n)
        for i in range(n_to_place):
            var si: int = candidates[i]
            var tpos: Vector3 = _tabletop_slot_offset(
                ts.axis, i, n_to_place, anchor_dims, sat_dims[si])
            members.append(_member_dict(
                satellites[si], sat_dims[si], tpos, 0.0,
                "satellite", "tabletop", composite_id))
            emitted_satellite_indices[si] = true

    # Nested tabletop filling — Surface-family floor satellites with their
    # own tabletop_slots in ALLOC get their tabletop slots filled one level deep.
    # We walk members collected so far; new members appended during iteration
    # don't recurse (depth 1).
    var frozen_members_count: int = members.size()
    for mi in range(1, frozen_members_count):  # skip anchor at 0
        var sat_member: Dictionary = members[mi]
        if sat_member.vertical != "floor": continue
        if sat_member.family != "Surface": continue
        if not _FurnitureLayout._COMPOSITE_SIDE_ALLOC.has(sat_member.item_name): continue
        var sat_alloc: Dictionary = _FurnitureLayout._COMPOSITE_SIDE_ALLOC[sat_member.item_name]
        var sat_tabletop_slots: Array = sat_alloc.get("tabletop_slots", [])
        for ts in sat_tabletop_slots:
            var pool_type: String = ts.satellite_type
            var max_n: int = int(ts.max_count)
            var candidates: Array = []
            for si in range(satellites.size()):
                if emitted_satellite_indices.has(si): continue
                if pool_type == "any":
                    if not TABLETOP_ELIGIBLE.has(satellites[si].item_name): continue
                elif satellites[si].item_name != pool_type:
                    continue
                candidates.append(si)
            if candidates.is_empty(): continue
            var n_to_place: int = min(candidates.size(), max_n)
            for i in range(n_to_place):
                var si: int = candidates[i]
                var sub_off: Vector3 = _tabletop_slot_offset(
                    ts.axis, i, n_to_place,
                    sat_member.dims, sat_dims[si])
                # Compose-local position = satellite's composite-local offset
                # + sub_off relative to satellite's own origin.
                var nested_offset := Vector3(
                    sat_member.local_offset.x + sub_off.x,
                    sub_off.y,     # tabletop y is satellite.dims.y (absolute)
                    sat_member.local_offset.z + sub_off.z,
                )
                members.append(_member_dict(
                    satellites[si], sat_dims[si], nested_offset, 0.0,
                    "satellite", "tabletop", composite_id))
                emitted_satellite_indices[si] = true

    # Compute bbox covering all floor members.
    var bbox_min_x: float = -anchor_dims.x / 2.0
    var bbox_max_x: float =  anchor_dims.x / 2.0
    var bbox_min_z: float = -anchor_dims.z / 2.0
    var bbox_max_z: float =  anchor_dims.z / 2.0
    for m in members:
        if m.role == "anchor": continue
        var mx: float = m.local_offset.x
        var mz: float = m.local_offset.z
        var mdx: float = m.dims.x
        var mdz: float = m.dims.z
        # Axis-aligned footprint depends on local_yaw (0/90/180/270).
        var fp_x: float
        var fp_z: float
        if int(m.local_yaw) % 180 == 0:
            fp_x = mdx; fp_z = mdz
        else:
            fp_x = mdz; fp_z = mdx
        bbox_min_x = min(bbox_min_x, mx - fp_x / 2.0)
        bbox_max_x = max(bbox_max_x, mx + fp_x / 2.0)
        bbox_min_z = min(bbox_min_z, mz - fp_z / 2.0)
        bbox_max_z = max(bbox_max_z, mz + fp_z / 2.0)

    var bbox := Vector2(bbox_max_x - bbox_min_x, bbox_max_z - bbox_min_z)
    # bbox_offset: centre of the composite's axis-aligned footprint in
    # composite-local coords (anchor sits at origin). Asymmetric composites
    # (e.g., bed + nightstand on one side) have a non-zero offset. The
    # placer rotates this by root_yaw to get the world bbox centre for
    # collision checks.
    var bbox_offset := Vector3(
        (bbox_min_x + bbox_max_x) / 2.0,
        0.0,
        (bbox_min_z + bbox_max_z) / 2.0,
    )

    # Overflow: satellites the ALLOC slots couldn't absorb. Returned so the
    # orchestrator can re-emit them as scatter units rather than dropping
    # them silently.
    var overflow: Array = []
    for si in range(satellites.size()):
        if emitted_satellite_indices.has(si): continue
        overflow.append(satellites[si])

    return {
        "root_position":    Vector3.ZERO,
        "root_yaw":         0.0,
        "bbox":             bbox,
        "bbox_offset":      bbox_offset,
        "world_footprint":  Vector2.ZERO,
        "members":          members,
        "overflow_members": overflow,
        "strategy":         "",
        "dropped":          false,
    }

# Computes (local_offset, local_yaw) for a floor-slot satellite in
# composite-local frame (anchor centre at origin, anchor aligned with +Z front).
# Side enum: long_a (+Z), long_b (-Z), short_1 (+X), short_2 (-X), front_u,
# center_u. front_u / center_u implemented in later tasks.
static func _floor_slot_offset_yaw(
    side: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3, satellite_type: String,
    tuning: Dictionary
) -> Array:
    var offset: Vector3 = Vector3.ZERO
    var yaw: float = 0.0
    var anchor_x: float = anchor_dims.x
    var anchor_z: float = anchor_dims.z
    # satellite's axis-aligned footprint after its local_yaw.
    var sat_fp_x: float; var sat_fp_z: float

    match side:
        "long_a":
            var fx: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx, 0.0, anchor_z / 2.0)
            yaw = 180.0
        "long_b":
            var fx2: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_x - anchor_x / 2.0
            offset = Vector3(fx2, 0.0, -anchor_z / 2.0)
            yaw = 0.0
        "short_1":
            # +X side of anchor. Satellite faces -X (yaw = 270).
            yaw = 270.0
            sat_fp_x = satellite_dims.z  # after 270° rotation
            sat_fp_z = satellite_dims.x
            var fz: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_z - anchor_z / 2.0
            var cx: float = anchor_x / 2.0
            # Non-chair satellites sit FLUSH against the anchor edge (outward
            # half-footprint offset). Chairs straddle the edge.
            if satellite_type != "dining-chair":
                cx += sat_fp_x / 2.0
            offset = Vector3(cx, 0.0, fz)
        "short_2":
            yaw = 90.0
            sat_fp_x = satellite_dims.z
            sat_fp_z = satellite_dims.x
            var fz2: float = (float(slot_index + 1) / float(total_slots + 1)) * anchor_z - anchor_z / 2.0
            var cx2: float = -anchor_x / 2.0
            if satellite_type != "dining-chair":
                cx2 -= sat_fp_x / 2.0
            offset = Vector3(cx2, 0.0, fz2)
        "front_u":
            # Armchair flanking couch on the +Z side, at ±anchor_x/2.
            # slot 0 = left (-X), yaw 90 (faces +X toward centerline).
            # slot 1 = right (+X), yaw 270 (faces -X toward centerline).
            var front_u_gap: float = float(tuning.get("front_u_gap", DEFAULT_FRONT_U_GAP))
            var sat_depth_after_rotation: float = satellite_dims.x  # yaw 90/270 → depth was x
            var ofz: float = anchor_z / 2.0 + front_u_gap + sat_depth_after_rotation / 2.0
            var ofx: float
            if slot_index == 0:
                ofx = -anchor_x / 2.0
                yaw = 90.0
            else:
                ofx = anchor_x / 2.0
                yaw = 270.0
            offset = Vector3(ofx, 0.0, ofz)
        "center_u":
            # Coffee-table centered in X, in front of couch by its depth + gap.
            var center_u_gap: float = float(tuning.get("center_u_gap", DEFAULT_CENTER_U_GAP))
            # Satellite local_yaw = 0 → footprint z = satellite_dims.z.
            var ctz: float = anchor_z / 2.0 + center_u_gap + satellite_dims.z / 2.0
            offset = Vector3(0.0, 0.0, ctz)
            yaw = 0.0
        _:
            pass
    return [offset, yaw]

# Tabletop offset: distributes satellites along an axis on top of the anchor.
# axis == "x": spread along X, centered on Z; axis == "z": opposite.
# Y = anchor_dims.y (satellite sits on the anchor's top surface).
static func _tabletop_slot_offset(
    axis: String, slot_index: int, total_slots: int,
    anchor_dims: Vector3, satellite_dims: Vector3
) -> Vector3:
    var fraction: float = float(slot_index + 1) / float(total_slots + 1)
    if axis == "x":
        var cx: float = fraction * anchor_dims.x - anchor_dims.x / 2.0
        return Vector3(cx, anchor_dims.y, 0.0)
    else:
        var cz: float = fraction * anchor_dims.z - anchor_dims.z / 2.0
        return Vector3(0.0, anchor_dims.y, cz)
