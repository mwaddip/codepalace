// analyzers/ts/tests/threshold.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { shouldAbsorb } from "../src/threshold.js";

test("directory with code_bytes above threshold is not absorbed", () => {
  assert.equal(shouldAbsorb({ codeBytes: 600, nonTrivialFiles: 1, hasSubHallway: false }, 500), false);
});

test("directory with code_bytes below threshold is absorbed", () => {
  assert.equal(shouldAbsorb({ codeBytes: 100, nonTrivialFiles: 1, hasSubHallway: false }, 500), true);
});

test("directory below threshold with ≥2 non-trivial files stays (per §5.1)", () => {
  assert.equal(shouldAbsorb({ codeBytes: 200, nonTrivialFiles: 2, hasSubHallway: false }, 500), false);
});

test("directory below threshold with sub-hallway stays (per §5.7)", () => {
  assert.equal(shouldAbsorb({ codeBytes: 200, nonTrivialFiles: 1, hasSubHallway: true }, 500), false);
});
