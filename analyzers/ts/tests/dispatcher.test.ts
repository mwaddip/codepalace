// analyzers/ts/tests/dispatcher.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { detectDispatcher } from "../src/dispatcher.js";

const here = dirname(fileURLToPath(import.meta.url));

test("detects dispatcher: index.ts + commands/ with N≥2 imports", () => {
  const root = resolve(here, "fixtures/with-dispatcher");
  const result = detectDispatcher(root);
  assert.ok(result);
  assert.equal(result.indexFile, resolve(root, "index.ts"));
  assert.equal(result.subdir, resolve(root, "commands"));
  assert.equal(result.roomFiles.length, 3);
});

test("no dispatcher when subdir is not a conventional name", () => {
  const root = resolve(here, "fixtures/no-dispatcher");
  const result = detectDispatcher(root);
  assert.equal(result, null);
});
