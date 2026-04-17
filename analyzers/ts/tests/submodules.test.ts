// analyzers/ts/tests/submodules.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { detectProjectKind } from "../src/submodules.js";

test("detectProjectKind: meta project with .gitmodules", () => {
  const root = mkdtempSync(join(tmpdir(), "cp-sub-meta-"));
  try {
    writeFileSync(
      join(root, ".gitmodules"),
      "[submodule \"x\"]\n\tpath = x\n\turl = https://example.com/x\n"
    );
    writeFileSync(join(root, "package.json"), "{\"name\":\"meta\"}");
    mkdirSync(join(root, "x"));
    writeFileSync(join(root, "x", "package.json"), "{\"name\":\"sub\"}");
    assert.equal(detectProjectKind(root), "meta");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("detectProjectKind: submodule when parent has package.json and ecosystem detected", () => {
  const root = mkdtempSync(join(tmpdir(), "cp-sub-child-"));
  try {
    writeFileSync(join(root, "package.json"), "{\"name\":\"parent\"}");
    mkdirSync(join(root, "child"));
    writeFileSync(join(root, "child", "package.json"), "{\"name\":\"child\"}");
    assert.equal(detectProjectKind(join(root, "child")), "submodule");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("detectProjectKind: standalone when no parent project", () => {
  const root = mkdtempSync(join(tmpdir(), "cp-sub-stand-"));
  try {
    writeFileSync(join(root, "package.json"), "{\"name\":\"lonely\"}");
    assert.equal(detectProjectKind(root), "standalone");
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
