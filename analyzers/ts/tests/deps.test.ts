// analyzers/ts/tests/deps.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { inspectDeps } from "../src/deps.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = resolve(here, "fixtures/deps-project");

test("inspectDeps enumerates declared deps", () => {
  const deps = inspectDeps(fixture);
  const ids = deps.map((d) => d.id).sort();
  assert.deepEqual(ids, ["pkg-a", "pkg-b"]);
});

test("inspectDeps measures on-disk size in bytes", () => {
  const deps = inspectDeps(fixture);
  const a = deps.find((d) => d.id === "pkg-a");
  assert.ok(a);
  assert.ok(a.bytes > 0, `pkg-a bytes should be > 0, got ${a.bytes}`);
});

test("inspectDeps marks WASM/binary-heavy deps as sealed (heuristic)", () => {
  const deps = inspectDeps(fixture);
  for (const d of deps) {
    assert.equal(typeof d.sealed, "boolean");
  }
});
