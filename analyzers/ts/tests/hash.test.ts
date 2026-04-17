// analyzers/ts/tests/hash.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { traitsHash, traitSlots } from "../src/hash.js";

test("traitsHash is stable for the same input", () => {
  assert.equal(traitsHash("foo"), traitsHash("foo"));
});

test("traitsHash differs for different inputs", () => {
  assert.notEqual(traitsHash("foo"), traitsHash("bar"));
});

test("traitsHash returns 16 hex chars (8 bytes)", () => {
  const h = traitsHash("anything");
  assert.match(h, /^[0-9a-f]{16}$/);
});

test("traitSlots returns 8 integers in [0, 15]", () => {
  const slots = traitSlots("example");
  assert.equal(slots.length, 8);
  for (const s of slots) {
    assert.ok(Number.isInteger(s));
    assert.ok(s >= 0 && s <= 15);
  }
});
