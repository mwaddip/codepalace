// analyzers/ts/tests/imports.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { writeFileSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { parseImports } from "../src/imports.js";

const here = dirname(fileURLToPath(import.meta.url));
const fixture = resolve(here, "fixtures/imports-basic");

function scratch(): string {
  const root = join(tmpdir(), `codepalace-imports-${Date.now()}-${Math.random()}`);
  mkdirSync(root, { recursive: true });
  return root;
}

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

test("parseImports: returns imported names alongside specifier", () => {
  const root = scratch();
  const f = join(root, "a.ts");
  writeFileSync(f, `
    import { foo, bar } from "./utils.js";
    import Baz from "./qux.js";
    import * as ns from "./ns.js";
  `);
  const [parsed] = parseImports([f]);
  assert.ok(parsed);

  const utils = parsed.imports.find((i) => i.specifier === "./utils.js");
  assert.ok(utils);
  assert.equal(utils.kind, "local");
  assert.deepEqual(utils.names.sort(), ["bar", "foo"]);

  const qux = parsed.imports.find((i) => i.specifier === "./qux.js");
  assert.ok(qux);
  assert.deepEqual(qux.names, ["default"]);

  const ns = parsed.imports.find((i) => i.specifier === "./ns.js");
  assert.ok(ns);
  assert.deepEqual(ns.names, ["*"]);
});

test("parseImports: captures external named imports", () => {
  const root = scratch();
  const f = join(root, "a.ts");
  writeFileSync(f, `import { sha256, sha512 } from "@noble/hashes/sha2";`);
  const [parsed] = parseImports([f]);
  assert.ok(parsed);
  const hashes = parsed.imports.find((i) => i.specifier === "@noble/hashes/sha2");
  assert.ok(hashes);
  assert.equal(hashes.kind, "external");
  assert.deepEqual(hashes.names.sort(), ["sha256", "sha512"]);
});

test("parseImports: fixture a.ts has expected names on each import", () => {
  const result = parseImports([resolve(fixture, "a.ts")]);
  const a = result[0];
  assert.ok(a);
  const b = a.imports.find((i) => i.specifier === "./b.js");
  assert.ok(b);
  assert.deepEqual(b.names, ["b"]);
  const c = a.imports.find((i) => i.specifier === "./c.js");
  assert.ok(c);
  assert.deepEqual(c.names, ["*"]);
  const fs = a.imports.find((i) => i.specifier === "node:fs");
  assert.ok(fs);
  assert.deepEqual(fs.names, ["default"]);
});
