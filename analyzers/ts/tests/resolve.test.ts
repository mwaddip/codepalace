// analyzers/ts/tests/resolve.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { writeFileSync, mkdirSync } from "node:fs";
import { join, dirname } from "node:path";
import { tmpdir } from "node:os";
import { resolveLocalSpecifier } from "../src/resolve.js";

function scratch(): string {
  const root = join(tmpdir(), `codepalace-resolve-${Date.now()}-${Math.random()}`);
  mkdirSync(root, { recursive: true });
  return root;
}

function writeFile(root: string, rel: string, content = ""): string {
  const abs = join(root, rel);
  mkdirSync(dirname(abs), { recursive: true });
  writeFileSync(abs, content);
  return abs;
}

test("resolveLocalSpecifier: resolves relative import to sibling .ts file", () => {
  const root = scratch();
  const from = writeFile(root, "src/monitor/index.ts");
  writeFile(root, "src/monitor/scanner.ts");
  assert.equal(resolveLocalSpecifier(from, "./scanner"), join(root, "src/monitor/scanner.ts"));
});

test("resolveLocalSpecifier: resolves ../ import across directories", () => {
  const root = scratch();
  const from = writeFile(root, "src/monitor/runner.ts");
  writeFile(root, "src/crypto.ts");
  assert.equal(resolveLocalSpecifier(from, "../crypto"), join(root, "src/crypto.ts"));
});

test("resolveLocalSpecifier: resolves directory to its index.ts", () => {
  const root = scratch();
  const from = writeFile(root, "src/index.ts");
  writeFile(root, "src/utils/index.ts");
  assert.equal(resolveLocalSpecifier(from, "./utils"), join(root, "src/utils/index.ts"));
});

test("resolveLocalSpecifier: tries .tsx/.js/.mjs extensions", () => {
  const root = scratch();
  const from = writeFile(root, "src/app.ts");
  writeFile(root, "src/component.tsx");
  assert.equal(resolveLocalSpecifier(from, "./component"), join(root, "src/component.tsx"));
});

test("resolveLocalSpecifier: returns null for unresolvable specifier", () => {
  const root = scratch();
  const from = writeFile(root, "src/orphan.ts");
  assert.equal(resolveLocalSpecifier(from, "./missing"), null);
});

test("resolveLocalSpecifier: returns null for non-local specifier (external)", () => {
  const root = scratch();
  const from = writeFile(root, "src/app.ts");
  assert.equal(resolveLocalSpecifier(from, "react"), null);
  assert.equal(resolveLocalSpecifier(from, "@noble/curves"), null);
});

test("resolveLocalSpecifier: strips .js suffix to find .ts source", () => {
  const root = scratch();
  const from = writeFile(root, "src/a.ts");
  writeFile(root, "src/b.ts");
  assert.equal(resolveLocalSpecifier(from, "./b.js"), join(root, "src/b.ts"));
});

test("resolveLocalSpecifier: strips .js suffix for nested directory index.ts", () => {
  const root = scratch();
  const from = writeFile(root, "src/app.ts");
  writeFile(root, "src/nft/reference.ts");
  assert.equal(
    resolveLocalSpecifier(from, "./nft/reference.js"),
    join(root, "src/nft/reference.ts")
  );
});
