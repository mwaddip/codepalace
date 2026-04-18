// analyzers/ts/tests/package-exports.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { countPackageExports } from "../src/package-exports.js";

function scratch(): string {
  const root = join(tmpdir(), `codepalace-pkgexports-${Date.now()}-${Math.random()}`);
  mkdirSync(root, { recursive: true });
  return root;
}

test("countPackageExports: counts top-level named exports from main entry", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./index.js" }));
  writeFileSync(join(root, "index.js"), `
    export function foo() {}
    export function bar() {}
    export const baz = 1;
  `);
  assert.equal(countPackageExports(root), 3);
});

test("countPackageExports: counts re-exports as exports", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./index.ts" }));
  writeFileSync(join(root, "internal.ts"), `export const a = 1; export const b = 2;`);
  writeFileSync(join(root, "index.ts"), `export { a, b } from "./internal.js";`);
  assert.equal(countPackageExports(root), 2);
});

test("countPackageExports: returns null when no package.json", () => {
  const root = scratch();
  assert.equal(countPackageExports(root), null);
});

test("countPackageExports: returns null when entry file missing", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./missing.js" }));
  assert.equal(countPackageExports(root), null);
});

test("countPackageExports: prefers module over main when both present", () => {
  const root = scratch();
  mkdirSync(join(root, "dist"), { recursive: true });
  writeFileSync(join(root, "package.json"), JSON.stringify({
    main: "./dist/index.cjs",
    module: "./dist/index.mjs",
  }));
  writeFileSync(join(root, "dist/index.cjs"), `module.exports = {};`);
  writeFileSync(join(root, "dist/index.mjs"), `export function a() {} export function b() {}`);
  assert.equal(countPackageExports(root), 2);
});
