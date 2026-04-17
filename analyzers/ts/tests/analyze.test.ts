// analyzers/ts/tests/analyze.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { analyze } from "../src/analyze.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = resolve(here, "fixtures/tiny-project");

test("analyze returns a valid scene for a tiny project", () => {
  const scene = analyze(fixture, "source", { ecosystem: "typescript" });
  assert.equal(scene.version, "1.0");
  assert.equal(scene.project.view, "source");
});

test("analyze throws on unsupported view", () => {
  assert.throws(
    () => analyze(fixture, "shipped", { ecosystem: "typescript" }),
    /shipped/
  );
});

test("analyze is deterministic", () => {
  const a = JSON.stringify(analyze(fixture, "source", { ecosystem: "typescript" }));
  const b = JSON.stringify(analyze(fixture, "source", { ecosystem: "typescript" }));
  assert.equal(a, b);
});
