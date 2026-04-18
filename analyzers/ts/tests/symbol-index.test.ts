// analyzers/ts/tests/symbol-index.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { buildSymbolIndex } from "../src/symbol-index.js";

function scratch(): string {
  const root = join(tmpdir(), `codepalace-symidx-${Date.now()}-${Math.random()}`);
  mkdirSync(root, { recursive: true });
  return root;
}

test("buildSymbolIndex: records shared utility consumers", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), "{}");
  mkdirSync(join(root, "src/crypto"), { recursive: true });
  mkdirSync(join(root, "src/monitor"), { recursive: true });
  mkdirSync(join(root, "src/admin"), { recursive: true });
  writeFileSync(join(root, "src/crypto/index.ts"), `export function decrypt() {}`);
  writeFileSync(join(root, "src/monitor/index.ts"), `import { decrypt } from "../crypto";`);
  writeFileSync(join(root, "src/admin/index.ts"), `import { decrypt } from "../crypto";`);

  const roomMap = new Map<string, string>([
    [join(root, "src/crypto/index.ts"), "src/crypto"],
    [join(root, "src/monitor/index.ts"), "src/monitor"],
    [join(root, "src/admin/index.ts"), "src/admin"],
  ]);
  const index = buildSymbolIndex(root, roomMap);

  const consumers = index.canonicalToConsumers.get("src/crypto/index.ts::decrypt");
  assert.ok(consumers);
  assert.deepEqual([...consumers].sort(), ["src/admin", "src/monitor"]);
});

test("buildSymbolIndex: marks dead exports with empty consumer set", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), "{}");
  mkdirSync(join(root, "src/monitor"), { recursive: true });
  writeFileSync(join(root, "src/monitor/index.ts"), `export function dead() {}`);
  const roomMap = new Map([[join(root, "src/monitor/index.ts"), "src/monitor"]]);
  const index = buildSymbolIndex(root, roomMap);
  assert.equal(index.canonicalToConsumers.has("src/monitor/index.ts::dead"), true);
  assert.equal(index.canonicalToConsumers.get("src/monitor/index.ts::dead")?.size, 0);
});

test("buildSymbolIndex: counts external package usage per room, dedup by symbol", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), JSON.stringify({
    dependencies: { "@noble/hashes": "1.0.0" }
  }));
  mkdirSync(join(root, "node_modules/@noble/hashes"), { recursive: true });
  writeFileSync(join(root, "node_modules/@noble/hashes/package.json"), JSON.stringify({ main: "./index.js" }));
  writeFileSync(join(root, "node_modules/@noble/hashes/index.js"), `export const sha256 = 1; export const sha512 = 2;`);
  mkdirSync(join(root, "src/monitor"), { recursive: true });
  writeFileSync(join(root, "src/monitor/index.ts"), `
    import { sha256 } from "@noble/hashes";
    import { sha256 as h } from "@noble/hashes";
  `);

  const roomMap = new Map([[join(root, "src/monitor/index.ts"), "src/monitor"]]);
  const index = buildSymbolIndex(root, roomMap);
  const monitorPkgs = index.packageUsedSymbols.get("src/monitor");
  assert.ok(monitorPkgs);
  const noble = monitorPkgs.get("@noble/hashes");
  assert.ok(noble);
  assert.deepEqual([...noble], ["sha256"]);
});

test("buildSymbolIndex: flags package entry-point canonicals", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), JSON.stringify({
    bin: { mytool: "./cli.ts" }
  }));
  writeFileSync(join(root, "cli.ts"), `export function main() {}`);
  const roomMap = new Map([[join(root, "cli.ts"), "cli"]]);
  const index = buildSymbolIndex(root, roomMap);
  assert.equal(index.entryPoints.has("cli.ts::main"), true);
});

test("buildSymbolIndex: records canonical-to-bytes for shared-utility sizing", () => {
  const root = scratch();
  writeFileSync(join(root, "package.json"), "{}");
  mkdirSync(join(root, "src/crypto"), { recursive: true });
  const content = `export function decrypt() {}\nexport function encrypt() {}\n`;
  writeFileSync(join(root, "src/crypto/index.ts"), content);
  const roomMap = new Map([[join(root, "src/crypto/index.ts"), "src/crypto"]]);
  const index = buildSymbolIndex(root, roomMap);
  const expected = Math.ceil(content.length / 2);
  assert.equal(index.canonicalToBytes.get("src/crypto/index.ts::decrypt"), expected);
  assert.equal(index.canonicalToBytes.get("src/crypto/index.ts::encrypt"), expected);
});
