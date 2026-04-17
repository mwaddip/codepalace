// analyzers/ts/tests/imports.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { parseImports } from "../src/imports.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = resolve(here, "fixtures/imports-basic");

test("parseImports enumerates local and external imports", () => {
  const result = parseImports([
    resolve(fixture, "a.ts"),
    resolve(fixture, "b.ts"),
    resolve(fixture, "c.ts"),
  ]);
  const a = result.find((r) => r.file.endsWith("a.ts"));
  assert.ok(a);
  const localSpecs = a.imports.filter((i) => i.kind === "local").map((i) => i.specifier);
  assert.deepEqual(localSpecs.sort(), ["./b.js", "./c.js"]);
  const externalSpecs = a.imports.filter((i) => i.kind === "external").map((i) => i.specifier);
  assert.deepEqual(externalSpecs, ["node:fs"]);
});

test("parseImports enumerates exported symbols per file", () => {
  const result = parseImports([resolve(fixture, "b.ts")]);
  const b = result[0];
  assert.ok(b);
  assert.deepEqual(b.exports, ["b"]);
});
