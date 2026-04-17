// analyzers/ts/tests/scene.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { buildScene } from "../src/scene.js";
import { validateScene } from "../src/validator.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = resolve(here, "fixtures/tiny-project");

test("buildScene produces a valid v1 scene for a tiny project", () => {
  const scene = buildScene(fixture, "source", { ecosystem: "typescript" });
  const errors = validateScene(scene);
  assert.deepEqual(errors, [], errors.join("\n"));
});

test("buildScene emits one hallway with at least one room", () => {
  const scene = buildScene(fixture, "source", { ecosystem: "typescript" });
  assert.ok(scene.root.kind === "hallway" || scene.root.kind === "super-hallway");
  let roomCount = 0;
  function count(node: any): void {
    if (node.kind === "room") roomCount++;
    if (node.children) for (const c of node.children) count(c);
  }
  count(scene.root);
  assert.ok(roomCount >= 1, "expected at least one room");
});

test("buildScene is deterministic (same input → same output)", () => {
  const a = JSON.stringify(buildScene(fixture, "source", { ecosystem: "typescript" }));
  const b = JSON.stringify(buildScene(fixture, "source", { ecosystem: "typescript" }));
  assert.equal(a, b);
});
