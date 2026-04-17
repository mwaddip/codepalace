// analyzers/ts/tests/walker.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { walk } from "../src/walker.js";

function makeTree(): string {
  const root = mkdtempSync(join(tmpdir(), "cp-walker-"));
  mkdirSync(join(root, "src"));
  mkdirSync(join(root, "node_modules"));
  mkdirSync(join(root, ".git"));
  writeFileSync(join(root, "src", "a.ts"), "export const a = 1;\n");
  writeFileSync(join(root, "src", "b.ts"), "export const b = 2;\n");
  writeFileSync(join(root, "package.json"), "{}\n");
  writeFileSync(join(root, "node_modules", "should_skip.js"), "x\n");
  writeFileSync(join(root, ".git", "HEAD"), "x\n");
  return root;
}

test("walk returns directory tree, skipping node_modules and .git by default", () => {
  const root = makeTree();
  try {
    const tree = walk(root);
    assert.equal(tree.kind, "dir");
    assert.equal(tree.name, root.split("/").pop());
    const names = tree.children.map((c) => c.name).sort();
    assert.deepEqual(names, ["package.json", "src"]);
    const src = tree.children.find((c) => c.name === "src");
    assert.ok(src && src.kind === "dir");
    assert.deepEqual(
      src.children.map((c) => c.name).sort(),
      ["a.ts", "b.ts"]
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("walk records file bytes", () => {
  const root = makeTree();
  try {
    const tree = walk(root);
    const src = tree.children.find((c) => c.name === "src");
    if (!src || src.kind !== "dir") throw new Error();
    const a = src.children.find((c) => c.name === "a.ts");
    assert.ok(a && a.kind === "file");
    assert.equal(a.bytes, Buffer.byteLength("export const a = 1;\n", "utf8"));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
