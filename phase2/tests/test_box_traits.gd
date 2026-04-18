extends GutTest

var T

func before_each():
    T = load("res://scripts/BoxTraits.gd").new()

# --- traits_hash ---

func test_hash_is_stable():
    assert_eq(T.traits_hash("foo"), T.traits_hash("foo"))

func test_hash_differs_for_different_inputs():
    assert_ne(T.traits_hash("foo"), T.traits_hash("bar"))

func test_hash_returns_16_hex_chars():
    var h = T.traits_hash("anything")
    assert_eq(h.length(), 16)
    assert_true(h.is_valid_hex_number(), "should be valid hex")

# Parity fixtures: values computed via
#   node -e "console.log(crypto.createHash('sha256').update(s,'utf8').digest('hex').slice(0,16))"
# These pin GDScript output to TS analyzer output exactly.

func test_hash_matches_ts_for_at_noble_curves():
    assert_eq(T.traits_hash("@noble/curves"), "8731790030dfc67e")

func test_hash_matches_ts_for_cmttk():
    assert_eq(T.traits_hash("cmttk"), "df9510a5c6243ca3")

func test_hash_matches_ts_for_blockfrost():
    assert_eq(T.traits_hash("@blockfrost/blockfrost-js"), "d02052afb3c99438")

func test_hash_matches_ts_for_foo():
    assert_eq(T.traits_hash("foo"), "2c26b46b68ffc68f")

# --- traits_slots ---

func test_slots_returns_8_integers():
    var slots = T.traits_slots("example")
    assert_eq(slots.size(), 8)
    for s in slots:
        assert_true(s is int)
        assert_gte(s, 0)
        assert_lte(s, 15)

func test_slots_match_ts_for_at_noble_curves():
    assert_eq(T.traits_slots("@noble/curves"), [8, 3, 7, 0, 3, 13, 12, 7])

func test_slots_match_ts_for_cmttk():
    assert_eq(T.traits_slots("cmttk"), [13, 9, 1, 10, 12, 2, 3, 10])

func test_slots_match_ts_for_blockfrost():
    assert_eq(T.traits_slots("@blockfrost/blockfrost-js"), [13, 2, 5, 10, 11, 12, 9, 3])

func test_slots_match_ts_for_foo():
    assert_eq(T.traits_slots("foo"), [2, 2, 11, 6, 6, 15, 12, 8])

func test_slots_match_ts_for_bar():
    assert_eq(T.traits_slots("bar"), [15, 13, 2, 2, 13, 10, 6, 15])

# --- palette tables ---

func test_all_palettes_are_size_16():
    # Spec §8.2 / §10.3: every palette must be exactly 16 entries
    # so the slot index can be used directly without modulo.
    assert_eq(T.PALETTE_GRAIN.size(), 16)
    assert_eq(T.PALETTE_STRAP.size(), 16)
    assert_eq(T.PALETTE_LABEL.size(), 16)
    assert_eq(T.PALETTE_SHAPE.size(), 16)
    assert_eq(T.PALETTE_ORIENT.size(), 16)
    assert_eq(T.PALETTE_WEAR.size(), 16)
    assert_eq(T.PALETTE_SEAL.size(), 16)

func test_grain_palette_includes_cardboard_and_wood():
    var has_cardboard := false
    var has_wood := false
    for entry in T.PALETTE_GRAIN:
        if String(entry).begins_with("cardboard"):
            has_cardboard = true
        if String(entry) in ["pine", "oak-light", "oak-dark", "walnut", "mahogany"]:
            has_wood = true
    assert_true(has_cardboard, "palette must have at least one cardboard variant")
    assert_true(has_wood, "palette must have at least one wood variant")

func test_seal_palette_has_open_and_taped_only_for_v1():
    # v1 supports open / taped. sealed-WASM is forced via override (see task 4),
    # not selected by hash. partially-open is reserved for future.
    for entry in T.PALETTE_SEAL:
        assert_true(entry in ["open", "taped"],
            "v1 PALETTE_SEAL must contain only 'open' or 'taped', got: %s" % entry)

func test_shape_palette_has_cube_first():
    # Slot 4 == 0 should resolve to a cube so the most common visual is a normal moving box.
    assert_true(String(T.PALETTE_SHAPE[0].name).begins_with("cube"),
        "PALETTE_SHAPE[0] should be a cube variant; got: %s" % T.PALETTE_SHAPE[0].name)

# --- traits_for (composition + sealed override) ---

func test_traits_for_returns_dictionary_with_all_slots():
    var t = T.traits_for("@noble/curves", false)
    var keys = ["grain", "strap", "label", "shape", "orient", "wear", "seal"]
    for k in keys:
        assert_true(t.has(k), "traits dict missing key: %s" % k)

func test_traits_for_resolves_via_palette():
    # Slots for "@noble/curves" are [8, 3, 7, 0, 3, 13, 12, 7].
    # Open boxes constrain grain to cardboard (slots[0] % 4 == 0 → "cardboard-light").
    var t = T.traits_for("@noble/curves", false)
    assert_eq(t.grain, T.PALETTE_GRAIN[0])
    assert_eq(t.strap, T.PALETTE_STRAP[3])
    assert_eq(t.label, T.PALETTE_LABEL[7])
    assert_eq(t.shape, T.PALETTE_SHAPE[0])
    assert_eq(t.orient, T.PALETTE_ORIENT[3])
    assert_eq(t.wear, T.PALETTE_WEAR[13])
    assert_eq(t.seal, T.PALETTE_SEAL[12])

func test_open_box_grain_is_always_cardboard():
    # Every non-sealed dep should land on a cardboard variant regardless of hash.
    for dep_id in ["foo", "bar", "example", "@noble/curves", "cmttk", "js-yaml", "react"]:
        var t = T.traits_for(dep_id, false)
        assert_true(String(t.grain).begins_with("cardboard") or t.grain == "kraft",
            "open box '%s' grain should be cardboard/kraft; got: %s" % [dep_id, t.grain])

func test_traits_for_is_deterministic():
    var a = T.traits_for("cmttk", false)
    var b = T.traits_for("cmttk", false)
    assert_eq(a, b)

func test_sealed_true_forces_seal_to_sealed_wasm():
    var t = T.traits_for("@noble/curves", true)
    assert_eq(t.seal, "sealed-WASM")

func test_sealed_true_leaves_other_slots_hash_driven():
    # Sealed crates use the full 16-entry grain palette so wood tones can show.
    var t = T.traits_for("@noble/curves", true)
    assert_eq(t.grain, T.PALETTE_GRAIN[8])  # slots[0] == 8 → "mahogany"
    assert_eq(t.shape, T.PALETTE_SHAPE[0])

func test_sealed_false_seal_comes_from_palette():
    var t = T.traits_for("@noble/curves", false)
    assert_eq(t.seal, "open")
    assert_ne(t.seal, "sealed-WASM")

func test_empty_dep_id_returns_valid_traits():
    var t = T.traits_for("", false)
    assert_true(t.has("grain"))
