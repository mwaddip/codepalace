# Box trait derivation: SHA-256 of dep.id → 8 trait slot indices.
# Mirrors analyzers/ts/src/hash.ts byte-for-byte. Pure functions.
extends RefCounted

# --- Palette tables (spec §4.3, §8.2) ---
# All palettes are size 16 so the trait slot integer (0–15) indexes directly.

const PALETTE_GRAIN: Array = [
    "cardboard-light", "cardboard-medium", "cardboard-dark", "kraft",
    "pine", "oak-light", "oak-dark", "walnut",
    "mahogany", "plywood", "particle-board", "plastic-blue",
    "plastic-grey", "plastic-white", "metal-grey", "metal-rust",
]

const PALETTE_STRAP: Array = [
    "tape-tan", "tape-brown", "tape-grey", "tape-clear",
    "twine-natural", "twine-dyed", "rope-thin", "rope-thick",
    "strap-cloth-blue", "strap-cloth-green", "strap-leather", "strap-canvas",
    "wire-iron", "wire-copper", "band-paper", "band-printed",
]

const PALETTE_LABEL: Array = [
    "stamped-black", "stamped-red", "painted-white", "painted-yellow",
    "stenciled-black", "stenciled-orange", "handwritten-marker", "handwritten-pencil",
    "printed-thermal", "sticker-glossy", "sticker-matte", "sticker-torn",
    "embossed-foil", "kraft-tag", "masking-tape", "none",
]

# Slot 4 (Shape): 8 base aspects, each with two refinement variants.
# Each entry is {name, ratio: Vector3} so the layout pass can read aspect
# directly. Aspect ratios: width × depth × height (relative; layout pass
# normalizes them to product == 1 before scaling).
const PALETTE_SHAPE: Array = [
    {"name": "cube-snug",       "ratio": Vector3(1.00, 1.00, 1.00)},
    {"name": "cube-loose",      "ratio": Vector3(1.05, 1.05, 0.91)},
    {"name": "rect-wide-1",     "ratio": Vector3(1.40, 0.85, 0.84)},
    {"name": "rect-wide-2",     "ratio": Vector3(1.55, 0.80, 0.81)},
    {"name": "rect-tall-1",     "ratio": Vector3(0.85, 0.85, 1.38)},
    {"name": "rect-tall-2",     "ratio": Vector3(0.80, 0.80, 1.56)},
    {"name": "long-low-1",      "ratio": Vector3(1.80, 0.75, 0.74)},
    {"name": "long-low-2",      "ratio": Vector3(2.00, 0.71, 0.70)},
    {"name": "flat-pancake-1",  "ratio": Vector3(1.60, 1.60, 0.39)},
    {"name": "flat-pancake-2",  "ratio": Vector3(1.80, 1.40, 0.40)},
    {"name": "square-tall-1",   "ratio": Vector3(0.90, 0.90, 1.23)},
    {"name": "square-tall-2",   "ratio": Vector3(0.95, 0.85, 1.24)},
    {"name": "narrow-cube-1",   "ratio": Vector3(0.78, 1.10, 1.17)},
    {"name": "narrow-cube-2",   "ratio": Vector3(0.75, 1.15, 1.16)},
    {"name": "broad-flat-1",    "ratio": Vector3(1.95, 1.30, 0.39)},
    {"name": "broad-flat-2",    "ratio": Vector3(2.10, 1.20, 0.40)},
]

# Slot 5 (Orientation): mostly upright, occasional sideways/tipped.
const PALETTE_ORIENT: Array = [
    "upright", "upright", "upright", "upright",
    "upright", "upright", "upright", "upright",
    "upright", "upright", "upright", "upright",
    "sideways-1", "sideways-2", "tipped-slight", "tipped-strong",
]

const PALETTE_WEAR: Array = [
    "pristine", "pristine", "pristine",
    "lightly-scuffed", "lightly-scuffed",
    "scuffed", "scuffed",
    "weathered", "weathered",
    "faded", "water-damaged", "corner-crushed", "corner-crushed",
    "dust-ringed", "dust-ringed", "label-peeling",
]

# Slot 7 (Seal): v1 supports open / taped only. sealed-WASM is forced
# via dep.sealed override (see traits_for); partially-open is reserved
# for the furniture phase and intentionally absent from the v1 palette.
const PALETTE_SEAL: Array = [
    "open", "open", "open", "open",
    "open", "open", "open", "open",
    "open", "open", "open", "open",
    "open", "open", "taped", "taped",
]

# Returns 16 hex chars (first 8 bytes) of SHA-256 of the input.
func traits_hash(input: String) -> String:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(input.to_utf8_buffer())
    var bytes := ctx.finish()  # PackedByteArray, 32 bytes
    var s := ""
    for i in range(8):
        s += "%02x" % bytes[i]
    return s

# Returns 8 integer slot values (each 0–15), one per byte's high nibble.
func traits_slots(input: String) -> Array:
    var ctx := HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(input.to_utf8_buffer())
    var bytes := ctx.finish()
    var slots: Array = []
    for i in range(8):
        slots.append(int(bytes[i]) >> 4)
    return slots

# Small hash-driven Y-axis rotation per dep, so a row of boxes never
# reads as a perfectly axis-aligned grid. Range: ±3° from the orient slot.
func rotation_y_deg_for(dep_id: String) -> float:
    var slots := traits_slots(dep_id)
    return (float(slots[4]) - 7.5) * 6.0 / 15.0

# Returns a dictionary of palette-resolved trait values for a dep.
# Slot 7 (seal) is overridden to "sealed-WASM" when sealed is true,
# regardless of the hash. All other slots are hash-driven.
func traits_for(dep_id: String, sealed: bool) -> Dictionary:
    var slots := traits_slots(dep_id)
    var seal_value: Variant = "sealed-WASM" if sealed else PALETTE_SEAL[slots[6]]
    # Open boxes always draw their grain from the first 4 palette entries
    # (cardboard variants only — it's a moving carton, not a wooden crate).
    # Sealed crates use the full grain palette so wood/metal variants can show.
    var grain_idx: int = slots[0] if sealed else slots[0] % 4
    return {
        "grain":  PALETTE_GRAIN[grain_idx],
        "strap":  PALETTE_STRAP[slots[1]],
        "label":  PALETTE_LABEL[slots[2]],
        "shape":  PALETTE_SHAPE[slots[3]],
        "orient": PALETTE_ORIENT[slots[4]],
        "wear":   PALETTE_WEAR[slots[5]],
        "seal":   seal_value,
    }
