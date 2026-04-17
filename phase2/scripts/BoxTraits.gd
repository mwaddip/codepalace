# Box trait derivation: SHA-256 of dep.id → 8 trait slot indices.
# Mirrors analyzers/ts/src/hash.ts byte-for-byte. Pure functions.
extends RefCounted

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
