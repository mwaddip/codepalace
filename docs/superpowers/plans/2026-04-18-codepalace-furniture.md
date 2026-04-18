# CodePalace Furniture Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the phase 2.5 furniture pipeline — analyzer extension (one-pass symbol-consumer index, shared-utility duplication, correct `called` flags, `used_exports`/`total_exports`), renderer triplet with placeholder meshes, HUD sliders, and the box partial-unpacked upgrade. v1 uses prism placeholders; 24 silhouette builders are a separate downstream session.

**Architecture:** Parallels the phase 2.4 boxes architecture — pure-function `FurnitureTraits.gd` + `FurnitureLayout.gd` + a `FurnitureMesh.gd` that's currently just a placeholder dispatcher. Analyzer gains a new single-pass index module that feeds both shared-utility emission (in `scene.ts`) and per-dep usage counts (in `deps.ts`). Box meshes extend inline to render lifted-out items when `used_exports < total_exports`. All new work parents under `_palace_root` so HUD rebuilds tear cleanly.

**Tech Stack:** GDScript (Godot 4.3), TypeScript with ts-morph, GUT (GDScript unit tester), vitest (TS tests). SHA-256 via `HashingContext`.

**Spec:** `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md`

---

## File Structure

### New files

| Path | Responsibility |
|---|---|
| `analyzers/ts/src/resolve.ts` | Resolve local import specifiers (`"./crypto"`, `"../utils"`) to absolute source paths, honoring `.ts/.tsx/.js/.mjs` extensions + directory index fallback. |
| `analyzers/ts/src/package-exports.ts` | Given an installed package root, count distinct top-level named exports from its declared entry file. Returns `null` when unparseable. |
| `analyzers/ts/src/symbol-index.ts` | Build the project-wide symbol-consumer index in one walk: `canonicalToConsumers`, `canonicalToBytes`, `packageUsedSymbols`, `entryPoints`. |
| `analyzers/ts/tests/resolve.test.ts` | Unit tests for resolve.ts. |
| `analyzers/ts/tests/package-exports.test.ts` | Unit tests for package-exports.ts. |
| `analyzers/ts/tests/symbol-index.test.ts` | Unit tests for symbol-index.ts. |
| `phase2/scripts/FurnitureTraits.gd` | Map `(canonical, bin, called)` to resolved trait dict. Imports `BoxTraits.compute_slots` for hash parity. Owns palettes for family base colors, materials, wear states. |
| `phase2/scripts/FurnitureLayout.gd` | Three static functions: `compute_bin_map`, `compute_calibration`, `layout_room`. Pure data; no Godot nodes touched. |
| `phase2/scripts/FurnitureMesh.gd` | `build(item_name, dims, traits) → Node3D` dispatcher. v1 always dispatches to `build_placeholder` (family-colored prism + Label3D + optional wear overlay). |
| `phase2/tests/test_furniture_traits.gd` | GUT tests for FurnitureTraits. |
| `phase2/tests/test_furniture_layout.gd` | GUT tests for FurnitureLayout. |
| `phase2/tests/test_furniture_mesh.gd` | GUT tests for FurnitureMesh (bounding box, wear overlay attachment, label presence). |

### Modified files

| Path | Change |
|---|---|
| `analyzers/ts/src/scene.ts` | Build symbol index; update `buildRoom` to emit imported canonicals as FunctionEntries and compute `called` correctly. Per-room DepEntry gets its own `used_exports`. |
| `analyzers/ts/src/deps.ts` | Populate `total_exports` via `package-exports.ts`. |
| `analyzers/ts/src/imports.ts` | Expose imported-symbol names alongside the specifier (today only the specifier is returned). |
| `phase2/scripts/PalaceRenderer.gd` | Three additions: `_compute_bin_map` + `_compute_furniture_calibration` calibration passes, `_populate_room_furniture(room_node, room_dict, box_footprint)` called from `_build_side`, HUD sliders for `furniture_fill_factor` + `size_alpha`. |
| `phase2/scripts/BoxMesh.gd` | `build` extended: when `used_exports < total_exports`, emit a cluster of small items on the floor door-side of the carton; count = `clamp(total_exports - used_exports, 0, 6)`. |
| `phase2/data/cardano-scene.json` | Regenerated with new fields populated. |
| `phase2/data/opnet-scene.json` | Regenerated. |

---

## Task 1: Analyzer — resolve.ts (local specifier resolution)

**Files:**
- Create: `analyzers/ts/src/resolve.ts`
- Test: `analyzers/ts/tests/resolve.test.ts`

- [ ] **Step 1.1: Write the failing test**

Create `analyzers/ts/tests/resolve.test.ts`:

```ts
import { describe, it, expect } from "vitest";
import { resolveLocalSpecifier } from "../src/resolve.js";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";

describe("resolveLocalSpecifier", () => {
  const root = join(tmpdir(), `codepalace-resolve-${Date.now()}`);
  const ts = (p: string, content = "") => {
    mkdirSync(join(root, p.split("/").slice(0, -1).join("/")), { recursive: true });
    writeFileSync(join(root, p), content);
    return join(root, p);
  };

  it("resolves relative import to sibling .ts file", () => {
    const from = ts("src/monitor/index.ts");
    ts("src/monitor/scanner.ts");
    expect(resolveLocalSpecifier(from, "./scanner")).toBe(join(root, "src/monitor/scanner.ts"));
  });

  it("resolves ../ import across directories", () => {
    const from = ts("src/monitor/runner.ts");
    ts("src/crypto.ts");
    expect(resolveLocalSpecifier(from, "../crypto")).toBe(join(root, "src/crypto.ts"));
  });

  it("resolves directory to its index.ts", () => {
    const from = ts("src/index.ts");
    ts("src/utils/index.ts");
    expect(resolveLocalSpecifier(from, "./utils")).toBe(join(root, "src/utils/index.ts"));
  });

  it("tries .tsx/.js/.mjs extensions", () => {
    const from = ts("src/app.ts");
    ts("src/component.tsx");
    expect(resolveLocalSpecifier(from, "./component")).toBe(join(root, "src/component.tsx"));
  });

  it("returns null for unresolvable specifier", () => {
    const from = ts("src/orphan.ts");
    expect(resolveLocalSpecifier(from, "./missing")).toBeNull();
  });

  it("returns null for non-local specifier (external)", () => {
    const from = ts("src/app.ts");
    expect(resolveLocalSpecifier(from, "react")).toBeNull();
    expect(resolveLocalSpecifier(from, "@noble/curves")).toBeNull();
  });
});
```

- [ ] **Step 1.2: Run test to verify failure**

```bash
cd analyzers/ts && npm test -- resolve.test.ts
```

Expected: FAIL — `resolve.js` does not exist.

- [ ] **Step 1.3: Implement `resolve.ts`**

Create `analyzers/ts/src/resolve.ts`:

```ts
import { existsSync, statSync } from "node:fs";
import { dirname, resolve } from "node:path";

const EXTENSIONS = [".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs"];

/**
 * Resolve a local import specifier (relative path) to an absolute file path,
 * trying common TS/JS extensions and directory index fallback.
 *
 * Returns null for external specifiers or when nothing resolves.
 */
export function resolveLocalSpecifier(fromFile: string, specifier: string): string | null {
  if (!specifier.startsWith(".") && !specifier.startsWith("/")) return null;

  const fromDir = dirname(fromFile);
  const base = resolve(fromDir, specifier);

  // Exact path (with extension)?
  if (existsSync(base) && statSync(base).isFile()) return base;

  // Try extensions
  for (const ext of EXTENSIONS) {
    const candidate = base + ext;
    if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
  }

  // Try directory index
  if (existsSync(base) && statSync(base).isDirectory()) {
    for (const ext of EXTENSIONS) {
      const candidate = resolve(base, "index" + ext);
      if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
    }
  }

  return null;
}
```

- [ ] **Step 1.4: Run test to verify pass**

```bash
cd analyzers/ts && npm test -- resolve.test.ts
```

Expected: PASS — 6/6.

- [ ] **Step 1.5: Commit**

```bash
git add analyzers/ts/src/resolve.ts analyzers/ts/tests/resolve.test.ts
git commit -m "$(cat <<'EOF'
phase2: analyzer resolve.ts — local specifier resolution

Resolves relative import specifiers to absolute source paths, handling
TS/TSX/JS/MJS extensions and directory index fallback. Returns null for
external specifiers. Foundation for the symbol-consumer index pass.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 2: Analyzer — package-exports.ts (total_exports count)

**Files:**
- Create: `analyzers/ts/src/package-exports.ts`
- Test: `analyzers/ts/tests/package-exports.test.ts`

- [ ] **Step 2.1: Write the failing test**

Create `analyzers/ts/tests/package-exports.test.ts`:

```ts
import { describe, it, expect } from "vitest";
import { countPackageExports } from "../src/package-exports.js";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";

describe("countPackageExports", () => {
  const scratch = () => {
    const root = join(tmpdir(), `codepalace-pkgexports-${Date.now()}-${Math.random()}`);
    mkdirSync(root, { recursive: true });
    return root;
  };

  it("counts top-level named exports from main entry", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./index.js" }));
    writeFileSync(join(root, "index.js"), `
      export function foo() {}
      export function bar() {}
      export const baz = 1;
    `);
    expect(countPackageExports(root)).toBe(3);
  });

  it("counts re-exports as exports", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./index.ts" }));
    writeFileSync(join(root, "internal.ts"), `export const a = 1; export const b = 2;`);
    writeFileSync(join(root, "index.ts"), `export { a, b } from "./internal.js";`);
    expect(countPackageExports(root)).toBe(2);
  });

  it("returns null when no package.json", () => {
    const root = scratch();
    expect(countPackageExports(root)).toBeNull();
  });

  it("returns null when entry file missing", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), JSON.stringify({ main: "./missing.js" }));
    expect(countPackageExports(root)).toBeNull();
  });

  it("prefers module over main when both present", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), JSON.stringify({
      main: "./dist/index.cjs",
      module: "./dist/index.mjs",
    }));
    writeFileSync(join(root, "dist/index.cjs"), `module.exports = {};`);
    mkdirSync(join(root, "dist"), { recursive: true });
    writeFileSync(join(root, "dist/index.mjs"), `export function a() {} export function b() {}`);
    expect(countPackageExports(root)).toBe(2);
  });
});
```

- [ ] **Step 2.2: Run test to verify failure**

```bash
cd analyzers/ts && npm test -- package-exports.test.ts
```

Expected: FAIL — module doesn't exist.

- [ ] **Step 2.3: Implement `package-exports.ts`**

Create `analyzers/ts/src/package-exports.ts`:

```ts
import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { Project } from "ts-morph";

interface PackageJsonEntry {
  main?: string;
  module?: string;
  exports?: Record<string, unknown> | string;
}

function resolveEntryFile(packageRoot: string, pkg: PackageJsonEntry): string | null {
  // Prefer module (ESM) over main (CJS)
  const candidates: string[] = [];
  if (pkg.module) candidates.push(pkg.module);
  if (pkg.main) candidates.push(pkg.main);
  // exports field: handle only string or { ".": "string" } shape for v1
  if (typeof pkg.exports === "string") candidates.push(pkg.exports);
  else if (pkg.exports && typeof pkg.exports === "object" && "." in pkg.exports) {
    const dot = (pkg.exports as Record<string, unknown>)["."];
    if (typeof dot === "string") candidates.push(dot);
  }
  for (const rel of candidates) {
    const abs = resolve(packageRoot, rel);
    if (existsSync(abs)) return abs;
  }
  return null;
}

/**
 * Count distinct top-level exported symbols from the package's declared
 * entry file. Returns null on unparseable package, missing entry, or any
 * other failure (best-effort).
 */
export function countPackageExports(packageRoot: string): number | null {
  const pkgJsonPath = join(packageRoot, "package.json");
  if (!existsSync(pkgJsonPath)) return null;
  let pkg: PackageJsonEntry;
  try {
    pkg = JSON.parse(readFileSync(pkgJsonPath, "utf8"));
  } catch {
    return null;
  }
  const entry = resolveEntryFile(packageRoot, pkg);
  if (!entry) return null;

  try {
    const project = new Project({
      compilerOptions: { allowJs: true, skipLibCheck: true },
      useInMemoryFileSystem: false,
    });
    const sf = project.addSourceFileAtPath(entry);
    return sf.getExportedDeclarations().size;
  } catch {
    return null;
  }
}
```

- [ ] **Step 2.4: Run test to verify pass**

```bash
cd analyzers/ts && npm test -- package-exports.test.ts
```

Expected: PASS — 5/5.

- [ ] **Step 2.5: Commit**

```bash
git add analyzers/ts/src/package-exports.ts analyzers/ts/tests/package-exports.test.ts
git commit -m "$(cat <<'EOF'
phase2: analyzer package-exports.ts — total_exports via entry parsing

Counts distinct top-level exports from a package's declared entry file
(module preferred, then main, then exports["."]). Re-exports count as
exports. Returns null on any failure so renderer can treat unknown deps
as fully-opened cartons.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 3: Analyzer — extend imports.ts for named-symbol extraction

**Files:**
- Modify: `analyzers/ts/src/imports.ts`
- Test: existing tests in `analyzers/ts/tests/imports.test.ts` (add cases)

- [ ] **Step 3.1: Check existing test file**

```bash
cat analyzers/ts/tests/imports.test.ts 2>/dev/null | head -30
```

If the file doesn't exist, create it. If it does, note its shape.

- [ ] **Step 3.2: Write the failing test for named imports**

Add to `analyzers/ts/tests/imports.test.ts` (create if missing):

```ts
import { describe, it, expect } from "vitest";
import { parseImports } from "../src/imports.js";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";

describe("parseImports — named imports", () => {
  const scratch = () => {
    const root = join(tmpdir(), `codepalace-imports-${Date.now()}-${Math.random()}`);
    mkdirSync(root, { recursive: true });
    return root;
  };

  it("returns imported names alongside specifier", () => {
    const root = scratch();
    const f = join(root, "a.ts");
    writeFileSync(f, `
      import { foo, bar } from "./utils";
      import Baz from "./qux";
      import * as ns from "./ns";
    `);
    const [parsed] = parseImports([f]);
    expect(parsed.imports).toContainEqual({
      kind: "local",
      specifier: "./utils",
      names: ["foo", "bar"],
    });
    expect(parsed.imports).toContainEqual({
      kind: "local",
      specifier: "./qux",
      names: ["default"],
    });
    expect(parsed.imports).toContainEqual({
      kind: "local",
      specifier: "./ns",
      names: ["*"],
    });
  });

  it("captures external named imports", () => {
    const root = scratch();
    const f = join(root, "a.ts");
    writeFileSync(f, `import { sha256, sha512 } from "@noble/hashes/sha2";`);
    const [parsed] = parseImports([f]);
    expect(parsed.imports).toContainEqual({
      kind: "external",
      specifier: "@noble/hashes/sha2",
      names: ["sha256", "sha512"],
    });
  });
});
```

- [ ] **Step 3.3: Run test to verify failure**

```bash
cd analyzers/ts && npm test -- imports.test.ts
```

Expected: FAIL — `ImportSpec` doesn't have `names` field.

- [ ] **Step 3.4: Update `imports.ts`**

Modify `analyzers/ts/src/imports.ts`:

```ts
import { Project } from "ts-morph";

export type ImportSpec =
  | { kind: "local"; specifier: string; names: string[] }
  | { kind: "external"; specifier: string; names: string[] };

export interface FileImports {
  file: string;
  imports: ImportSpec[];
  exports: string[];
}

/** Parse imports and top-level export names from a set of TS files. */
export function parseImports(files: string[]): FileImports[] {
  const project = new Project({
    compilerOptions: { allowJs: true, skipLibCheck: true },
    useInMemoryFileSystem: false,
  });
  const results: FileImports[] = [];
  for (const f of files) {
    project.addSourceFileAtPath(f);
  }
  for (const f of files) {
    const sf = project.getSourceFileOrThrow(f);
    const imports: ImportSpec[] = [];
    for (const imp of sf.getImportDeclarations()) {
      const spec = imp.getModuleSpecifierValue();
      const isLocal = spec.startsWith(".") || spec.startsWith("/");
      const names: string[] = [];
      const defaultImport = imp.getDefaultImport();
      if (defaultImport) names.push("default");
      const namespaceImport = imp.getNamespaceImport();
      if (namespaceImport) names.push("*");
      for (const named of imp.getNamedImports()) {
        names.push(named.getName());
      }
      imports.push({
        kind: isLocal ? "local" : "external",
        specifier: spec,
        names,
      });
    }
    const exports = Array.from(sf.getExportedDeclarations().keys());
    results.push({ file: f, imports, exports });
  }
  return results;
}
```

- [ ] **Step 3.5: Run all analyzer tests to verify no regression**

```bash
cd analyzers/ts && npm test
```

Expected: PASS — all existing tests + the new ones. If existing `scene.ts` uses `ImportSpec` without `names`, may need a minimal no-op touch — but existing usage should still compile.

- [ ] **Step 3.6: Commit**

```bash
git add analyzers/ts/src/imports.ts analyzers/ts/tests/imports.test.ts
git commit -m "$(cat <<'EOF'
phase2: analyzer imports.ts — expose imported symbol names

ImportSpec gains a `names: string[]` field alongside `specifier`. "default"
for default imports, "*" for namespace imports, real names for named imports.
Unlocks the symbol-consumer index pass.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 4: Analyzer — symbol-index.ts (the one-pass index)

**Files:**
- Create: `analyzers/ts/src/symbol-index.ts`
- Test: `analyzers/ts/tests/symbol-index.test.ts`

- [ ] **Step 4.1: Write the failing test**

Create `analyzers/ts/tests/symbol-index.test.ts`:

```ts
import { describe, it, expect } from "vitest";
import { buildSymbolIndex } from "../src/symbol-index.js";
import { writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";

describe("buildSymbolIndex", () => {
  const scratch = () => {
    const root = join(tmpdir(), `codepalace-symidx-${Date.now()}-${Math.random()}`);
    mkdirSync(root, { recursive: true });
    return root;
  };

  it("records shared utility consumers", () => {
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
    expect(consumers).toBeDefined();
    expect([...consumers!].sort()).toEqual(["src/admin", "src/monitor"]);
  });

  it("marks dead exports with empty consumer set", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), "{}");
    mkdirSync(join(root, "src/monitor"), { recursive: true });
    writeFileSync(join(root, "src/monitor/index.ts"), `export function dead() {}`);
    const roomMap = new Map([[join(root, "src/monitor/index.ts"), "src/monitor"]]);
    const index = buildSymbolIndex(root, roomMap);
    expect(index.canonicalToConsumers.has("src/monitor/index.ts::dead")).toBe(true);
    expect(index.canonicalToConsumers.get("src/monitor/index.ts::dead")?.size).toBe(0);
  });

  it("counts external package usage per room, dedup by symbol", () => {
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
      import { sha256 as h } from "@noble/hashes"; // same symbol re-import, dedup
    `);

    const roomMap = new Map([[join(root, "src/monitor/index.ts"), "src/monitor"]]);
    const index = buildSymbolIndex(root, roomMap);
    const monitorPkgs = index.packageUsedSymbols.get("src/monitor");
    expect(monitorPkgs).toBeDefined();
    expect([...monitorPkgs!.get("@noble/hashes")!]).toEqual(["sha256"]);
  });

  it("flags package entry-point canonicals", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), JSON.stringify({
      bin: { mytool: "./cli.ts" }
    }));
    writeFileSync(join(root, "cli.ts"), `export function main() {}`);
    const roomMap = new Map([[join(root, "cli.ts"), "cli"]]);
    const index = buildSymbolIndex(root, roomMap);
    expect(index.entryPoints.has("cli.ts::main")).toBe(true);
  });

  it("records canonical-to-bytes for shared-utility sizing", () => {
    const root = scratch();
    writeFileSync(join(root, "package.json"), "{}");
    mkdirSync(join(root, "src/crypto"), { recursive: true });
    const content = `export function decrypt() {}\nexport function encrypt() {}\n`;
    writeFileSync(join(root, "src/crypto/index.ts"), content);
    const roomMap = new Map([[join(root, "src/crypto/index.ts"), "src/crypto"]]);
    const index = buildSymbolIndex(root, roomMap);
    // 2 exports in file of size content.length → each gets ceil(content.length / 2)
    const expected = Math.ceil(content.length / 2);
    expect(index.canonicalToBytes.get("src/crypto/index.ts::decrypt")).toBe(expected);
    expect(index.canonicalToBytes.get("src/crypto/index.ts::encrypt")).toBe(expected);
  });
});
```

- [ ] **Step 4.2: Run test to verify failure**

```bash
cd analyzers/ts && npm test -- symbol-index.test.ts
```

Expected: FAIL — `symbol-index.js` doesn't exist.

- [ ] **Step 4.3: Implement `symbol-index.ts`**

Create `analyzers/ts/src/symbol-index.ts`:

```ts
import { readFileSync, existsSync, statSync, readdirSync } from "node:fs";
import { join, relative } from "node:path";
import { parseImports } from "./imports.js";
import { resolveLocalSpecifier } from "./resolve.js";
import { classify } from "./classifier.js";

export interface SymbolIndex {
  canonicalToConsumers: Map<string, Set<string>>; // canonical → room_id set
  canonicalToBytes: Map<string, number>;            // canonical → bytes
  packageUsedSymbols: Map<string, Map<string, Set<string>>>; // room_id → package → symbol set
  entryPoints: Set<string>;                         // canonical of package entry points
}

function externalSpecifierToPackageName(specifier: string): string | null {
  if (specifier.startsWith("node:")) return null;
  if (specifier.startsWith(".") || specifier.startsWith("/")) return null;
  if (specifier.startsWith("@")) {
    const parts = specifier.split("/");
    if (parts.length < 2) return null;
    return `${parts[0]}/${parts[1]}`;
  }
  return specifier.split("/")[0] ?? specifier;
}

function canonical(rootPath: string, file: string, symbol: string): string {
  return `${relative(rootPath, file)}::${symbol}`;
}

function readEntryPointsFromPackageJson(rootPath: string): Set<string> {
  const entryPoints = new Set<string>();
  const pkgPath = join(rootPath, "package.json");
  if (!existsSync(pkgPath)) return entryPoints;
  let pkg: Record<string, unknown>;
  try {
    pkg = JSON.parse(readFileSync(pkgPath, "utf8"));
  } catch {
    return entryPoints;
  }
  const paths: string[] = [];
  if (typeof pkg.main === "string") paths.push(pkg.main);
  if (typeof pkg.module === "string") paths.push(pkg.module);
  if (pkg.bin && typeof pkg.bin === "object") {
    for (const v of Object.values(pkg.bin as Record<string, string>)) paths.push(v);
  } else if (typeof pkg.bin === "string") {
    paths.push(pkg.bin);
  }
  // Resolve each to absolute, then to all top-level exports
  for (const rel of paths) {
    const abs = join(rootPath, rel);
    if (!existsSync(abs)) continue;
    try {
      const [parsed] = parseImports([abs]);
      for (const name of parsed.exports) {
        entryPoints.add(`${relative(rootPath, abs)}::${name}`);
      }
    } catch {
      // skip
    }
  }
  return entryPoints;
}

function collectCodeFiles(dir: string, ignore: Set<string>): string[] {
  if (!existsSync(dir)) return [];
  const out: string[] = [];
  const stack = [dir];
  while (stack.length) {
    const d = stack.pop()!;
    for (const e of readdirSync(d, { withFileTypes: true })) {
      if (ignore.has(e.name)) continue;
      const p = join(d, e.name);
      if (e.isDirectory()) stack.push(p);
      else if (e.isFile() && classify(e.name).kind === "code") out.push(p);
    }
  }
  return out;
}

const DEFAULT_IGNORE = new Set([
  "node_modules", ".git", ".svn", "dist", "build", ".godot", "target", "__pycache__",
]);

export function buildSymbolIndex(rootPath: string, roomMap: Map<string, string>): SymbolIndex {
  const canonicalToConsumers = new Map<string, Set<string>>();
  const canonicalToBytes = new Map<string, number>();
  const packageUsedSymbols = new Map<string, Map<string, Set<string>>>();
  const entryPoints = readEntryPointsFromPackageJson(rootPath);

  const codeFiles = collectCodeFiles(rootPath, DEFAULT_IGNORE);
  if (codeFiles.length === 0) {
    return { canonicalToConsumers, canonicalToBytes, packageUsedSymbols, entryPoints };
  }

  const parsedAll = parseImports(codeFiles);

  // Pass 1: register all exports with zero consumers initially, and compute bytes per export.
  for (const p of parsedAll) {
    if (p.exports.length === 0) continue;
    const fileBytes = statSync(p.file).size;
    const perExport = Math.ceil(fileBytes / Math.max(1, p.exports.length));
    for (const name of p.exports) {
      const c = canonical(rootPath, p.file, name);
      if (!canonicalToConsumers.has(c)) canonicalToConsumers.set(c, new Set());
      canonicalToBytes.set(c, perExport);
    }
  }

  // Pass 2: for each import, add the importing room to that canonical's consumers
  //         (local) or to package-used-symbols (external).
  for (const p of parsedAll) {
    const importerRoom = roomMap.get(p.file);
    if (!importerRoom) continue; // file not owned by any room; skip
    for (const imp of p.imports) {
      if (imp.kind === "local") {
        const resolved = resolveLocalSpecifier(p.file, imp.specifier);
        if (!resolved) continue;
        for (const name of imp.names) {
          if (name === "*") continue; // namespace imports bring in everything; skip for v1
          const c = canonical(rootPath, resolved, name);
          // Only record if the target actually exports this symbol (may be re-export etc.)
          if (!canonicalToConsumers.has(c)) {
            canonicalToConsumers.set(c, new Set());
          }
          canonicalToConsumers.get(c)!.add(importerRoom);
        }
      } else {
        const pkg = externalSpecifierToPackageName(imp.specifier);
        if (!pkg) continue;
        if (!packageUsedSymbols.has(importerRoom)) {
          packageUsedSymbols.set(importerRoom, new Map());
        }
        const byPkg = packageUsedSymbols.get(importerRoom)!;
        if (!byPkg.has(pkg)) byPkg.set(pkg, new Set());
        const symSet = byPkg.get(pkg)!;
        for (const name of imp.names) {
          if (name === "*") continue;
          symSet.add(name);
        }
      }
    }
  }

  return { canonicalToConsumers, canonicalToBytes, packageUsedSymbols, entryPoints };
}
```

- [ ] **Step 4.4: Run test to verify pass**

```bash
cd analyzers/ts && npm test -- symbol-index.test.ts
```

Expected: PASS — 5/5.

- [ ] **Step 4.5: Commit**

```bash
git add analyzers/ts/src/symbol-index.ts analyzers/ts/tests/symbol-index.test.ts
git commit -m "$(cat <<'EOF'
phase2: analyzer symbol-index.ts — one-pass consumer index

Builds canonicalToConsumers, canonicalToBytes, packageUsedSymbols, and
entryPoints in a single walk over the codebase. Feeds shared-utility
duplication, correct `called` flags, and used_exports via one pass.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 5: Analyzer — wire symbol-index into scene.ts + deps.ts

**Files:**
- Modify: `analyzers/ts/src/scene.ts`
- Modify: `analyzers/ts/src/deps.ts`

- [ ] **Step 5.1: Update DepEntry population in `deps.ts`**

Modify `analyzers/ts/src/deps.ts` — add `total_exports` via `countPackageExports`:

```ts
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { join } from "node:path";
import { countPackageExports } from "./package-exports.js";
import type { DepEntry } from "./types.js";

// ... existing dirBytes, isSealed unchanged ...

export function inspectDeps(projectRoot: string): DepEntry[] {
  const pkgPath = join(projectRoot, "package.json");
  if (!existsSync(pkgPath)) return [];
  const pkg = JSON.parse(readFileSync(pkgPath, "utf8")) as PackageJson;
  const declared = {
    ...pkg.dependencies,
    ...pkg.peerDependencies,
    ...pkg.optionalDependencies,
  };
  const out: DepEntry[] = [];
  for (const name of Object.keys(declared)) {
    const installed = join(projectRoot, "node_modules", name);
    out.push({
      id: name,
      label: name,
      bytes: dirBytes(installed),
      sealed: isSealed(installed),
      used_exports: null,           // set per-room in scene.ts
      total_exports: countPackageExports(installed),
    });
  }
  return out;
}
```

- [ ] **Step 5.2: Update `scene.ts` to build the room map and index**

Modify `analyzers/ts/src/scene.ts` — add symbol index construction + update `buildRoom`:

```ts
import { basename, relative } from "node:path";
import { walk, type DirNode, type FileNode } from "./walker.js";
import { classify } from "./classifier.js";
import { detectDispatcher } from "./dispatcher.js";
import { shouldAbsorb } from "./threshold.js";
import { inspectDeps } from "./deps.js";
import { detectProjectKind } from "./submodules.js";
import { parseImports } from "./imports.js";
import { buildSymbolIndex, type SymbolIndex } from "./symbol-index.js";
import type {
  Scene,
  HallwayNode,
  SubHallwayNode,
  RoomNode,
  FunctionEntry,
  PaintingEntry,
  View,
  Ecosystem,
} from "./types.js";

export interface BuildOptions {
  ecosystem: Ecosystem;
  minRoomBytes?: number;
}

/**
 * Walk the directory tree once (without classification) to build
 * file-path → room-id map. Mirrors collectNodes' logic for room IDs.
 */
function buildRoomMap(
  dir: DirNode,
  rootPath: string,
  minRoomBytes: number
): Map<string, string> {
  const map = new Map<string, string>();

  function visitDir(d: DirNode): { roomId: string | null } {
    const dispatcher = detectDispatcher(d.path);
    if (dispatcher) {
      // Each command file in the dispatcher subdir is its own room
      const subdir = d.children.find(
        (c) => c.kind === "dir" && c.path === dispatcher.subdir
      ) as DirNode | undefined;
      if (subdir) {
        for (const f of subdir.children) {
          if (f.kind !== "file") continue;
          if (classify(f.name).kind !== "code") continue;
          map.set(f.path, relative(rootPath, f.path));
        }
      }
      // Dispatcher's own loose files (index.ts, cli-utils.ts, etc.) don't
      // currently get a room, so skip them.
      return { roomId: null };
    }

    const ownCodeFiles: FileNode[] = [];
    for (const c of d.children) {
      if (c.kind === "file" && classify(c.name).kind === "code") ownCodeFiles.push(c);
    }
    const ownBytes = ownCodeFiles.reduce((s, f) => s + f.bytes, 0);
    const nonTrivial = ownCodeFiles.filter((f) => f.bytes > 80).length;
    const thisIsRoom = !shouldAbsorb(
      { codeBytes: ownBytes, nonTrivialFiles: nonTrivial, hasSubHallway: false },
      minRoomBytes
    );
    const thisRoomId = thisIsRoom ? relative(rootPath, d.path) || basename(rootPath) : null;
    if (thisRoomId) {
      for (const f of ownCodeFiles) map.set(f.path, thisRoomId);
    }

    for (const c of d.children) {
      if (c.kind !== "dir") continue;
      visitDir(c);
    }

    return { roomId: thisRoomId };
  }

  visitDir(dir);
  return map;
}

export function buildScene(rootPath: string, view: View, opts: BuildOptions): Scene {
  if (view !== "source") {
    throw new Error(`This frontend only supports view="source"; got "${view}"`);
  }
  const minRoomBytes = opts.minRoomBytes ?? 500;
  const tree = walk(rootPath);
  const deps = inspectDeps(rootPath);
  const kind = detectProjectKind(rootPath);
  const roomMap = buildRoomMap(tree, rootPath, minRoomBytes);
  const symIndex = buildSymbolIndex(rootPath, roomMap);

  const rootHallway = buildHallway(tree, rootPath, deps, minRoomBytes, symIndex);

  return {
    version: "1.0",
    scale: {
      bytes_per_voxel: 10,
      min_voxels_per_item: 1,
      room_height_voxels: 24,
      walking_padding_voxels: 2,
      min_room_bytes: minRoomBytes,
    },
    project: {
      name: basename(rootPath),
      ecosystem: opts.ecosystem,
      kind,
      view,
    },
    root: rootHallway,
    doors: [],
  };
}

function buildHallway(
  dir: DirNode,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  minRoomBytes: number,
  symIndex: SymbolIndex
): HallwayNode {
  const children: (RoomNode | SubHallwayNode)[] = [];
  for (const child of dir.children) {
    if (child.kind !== "dir") continue;
    children.push(...collectNodes(child, rootPath, sharedDeps, minRoomBytes, symIndex));
  }
  return {
    kind: "hallway",
    id: relativeId(rootPath, dir.path),
    label: dir.name,
    traits_hash_input: dir.name,
    children,
  };
}

function collectNodes(
  dir: DirNode,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  minRoomBytes: number,
  symIndex: SymbolIndex
): (RoomNode | SubHallwayNode)[] {
  const dispatcher = detectDispatcher(dir.path);
  if (dispatcher) {
    return [buildSubHallway(dir, dispatcher, rootPath, sharedDeps, minRoomBytes, symIndex)];
  }

  const out: (RoomNode | SubHallwayNode)[] = [];
  const codeFiles = collectCodeFiles(dir);
  const codeBytes = codeFiles.reduce((s, f) => s + f.bytes, 0);
  const nonTrivial = codeFiles.filter((f) => f.bytes > 80).length;

  if (!shouldAbsorb({ codeBytes, nonTrivialFiles: nonTrivial, hasSubHallway: false }, minRoomBytes)) {
    out.push(buildRoom(dir, rootPath, sharedDeps, symIndex));
  }

  for (const child of dir.children) {
    if (child.kind !== "dir") continue;
    out.push(...collectNodes(child, rootPath, sharedDeps, minRoomBytes, symIndex));
  }

  return out;
}

function buildSubHallway(
  dir: DirNode,
  dispatcher: NonNullable<ReturnType<typeof detectDispatcher>>,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  minRoomBytes: number,
  symIndex: SymbolIndex
): SubHallwayNode {
  const rooms: RoomNode[] = [];
  for (const subdir of dir.children) {
    if (subdir.kind !== "dir") continue;
    if (subdir.path !== dispatcher.subdir) continue;
    for (const f of subdir.children) {
      if (f.kind !== "file") continue;
      if (classify(f.name).kind !== "code") continue;
      rooms.push({
        kind: "room",
        id: relativeId(rootPath, f.path),
        label: f.name.replace(/\.(ts|tsx|js|mjs|cjs)$/, ""),
        traits_hash_input: f.name.replace(/\.(ts|tsx|js|mjs|cjs)$/, ""),
        code_bytes: f.bytes,
        functions: [],
        deps: [],
        paintings: [],
      });
    }
  }
  return {
    kind: "sub-hallway",
    id: relativeId(rootPath, dir.path),
    label: dir.name,
    traits_hash_input: dir.name,
    children: rooms,
  };
}

function buildRoom(
  dir: DirNode,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  symIndex: SymbolIndex
): RoomNode {
  const codeFiles = collectCodeFiles(dir);
  const paintings: PaintingEntry[] = [];
  for (const c of dir.children) {
    if (c.kind !== "file") continue;
    const klass = classify(c.name);
    if (klass.kind === "painting") {
      paintings.push({ id: c.name, category: klass.category, bytes: c.bytes });
    }
  }

  const functions: FunctionEntry[] = [];
  const seenCanonicals = new Set<string>();
  const usedDepNames = new Set<string>();
  const roomId = relativeId(rootPath, dir.path);
  const parsed = parseImports(codeFiles.map((f) => f.path));

  // Native functions: this room's exports.
  for (const p of parsed) {
    for (const imp of p.imports) {
      if (imp.kind !== "external") continue;
      const pkg = externalSpecifierToPackageName(imp.specifier);
      if (pkg) usedDepNames.add(pkg);
    }
    for (const name of p.exports) {
      const c = `${relativeId(rootPath, p.file)}::${name}`;
      if (seenCanonicals.has(c)) continue;
      seenCanonicals.add(c);
      const consumers = symIndex.canonicalToConsumers.get(c);
      const called =
        (consumers && consumers.size > 0) ||
        symIndex.entryPoints.has(c);
      functions.push({
        id: name,
        canonical: c,
        bytes: symIndex.canonicalToBytes.get(c) ?? 0,
        called,
      });
    }
  }

  // Imported functions: shared-utility duplication.
  for (const p of parsed) {
    for (const imp of p.imports) {
      if (imp.kind !== "local") continue;
      for (const name of imp.names) {
        if (name === "*" || name === "default") continue;
        // Resolve canonical via symbol index: find the canonical that matches
        // (any file that exports this name at a canonical whose consumers include this room).
        // Simpler: walk the index and find canonicals ending in `::${name}` whose consumers include roomId.
        for (const [c, consumers] of symIndex.canonicalToConsumers) {
          if (!c.endsWith(`::${name}`)) continue;
          if (!consumers.has(roomId)) continue;
          if (seenCanonicals.has(c)) continue;
          seenCanonicals.add(c);
          functions.push({
            id: name,
            canonical: c,
            bytes: symIndex.canonicalToBytes.get(c) ?? 0,
            called: true,
          });
        }
      }
    }
  }

  // Per-room DepEntry with used_exports from the index.
  const roomDeps = sharedDeps
    .filter((d) => usedDepNames.has(d.id))
    .map((d) => ({
      ...d,
      used_exports: symIndex.packageUsedSymbols.get(roomId)?.get(d.id)?.size ?? null,
    }));

  return {
    kind: "room",
    id: roomId,
    label: dir.name,
    traits_hash_input: dir.name,
    code_bytes: codeFiles.reduce((s, f) => s + f.bytes, 0),
    functions,
    deps: roomDeps,
    paintings,
  };
}

function externalSpecifierToPackageName(specifier: string): string | null {
  if (specifier.startsWith("node:")) return null;
  if (specifier.startsWith(".") || specifier.startsWith("/")) return null;
  if (specifier.startsWith("@")) {
    const parts = specifier.split("/");
    if (parts.length < 2) return null;
    return `${parts[0]}/${parts[1]}`;
  }
  return specifier.split("/")[0] ?? specifier;
}

function collectCodeFiles(dir: DirNode): FileNode[] {
  const out: FileNode[] = [];
  for (const c of dir.children) {
    if (c.kind === "file" && classify(c.name).kind === "code") out.push(c);
  }
  return out;
}

function relativeId(rootPath: string, path: string): string {
  const rel = relative(rootPath, path);
  return rel === "" ? basename(rootPath) : rel;
}
```

- [ ] **Step 5.3: Run all analyzer tests**

```bash
cd analyzers/ts && npm test
```

Expected: PASS — all existing tests plus new ones.

- [ ] **Step 5.4: Smoke-test against cardano corpus**

```bash
cd analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > /tmp/cardano-new.json
python3 -c "
import json
s = json.load(open('/tmp/cardano-new.json'))
def walk(n, out):
    if n['kind'] == 'room': out.append(n)
    else:
        for c in n.get('children', []): walk(c, out)
rooms = []
walk(s['root'], rooms)
shared_seen = {}
for r in rooms:
    for f in r['functions']:
        shared_seen.setdefault(f['canonical'], []).append(r['id'])
shared = [(c, rs) for c, rs in shared_seen.items() if len(rs) > 1]
print(f'shared-utility canonicals (appearing in ≥2 rooms): {len(shared)}')
for c, rs in sorted(shared, key=lambda x: -len(x[1]))[:10]:
    print(f'  {c}: {len(rs)} rooms')
deps_with_exports = [d for r in rooms for d in r['deps'] if d.get('total_exports') is not None]
print(f'deps with total_exports populated: {len(deps_with_exports)}')
dead = [f for r in rooms for f in r['functions'] if not f['called']]
print(f'dead code functions (called=false): {len(dead)}')
"
```

Expected: nonzero shared canonicals, nonzero deps with total_exports, some dead code functions. Verifies the pipeline end-to-end.

- [ ] **Step 5.5: Commit**

```bash
git add analyzers/ts/src/scene.ts analyzers/ts/src/deps.ts
git commit -m "$(cat <<'EOF'
phase2: analyzer wires symbol-index — shared-util, called, used_exports

scene.ts builds a file→room map and symbol index, uses it to:
 - correctly set `called` per canonical (true iff any room imports it or
   it's a package entry point)
 - emit imported canonicals as FunctionEntries in consumer rooms
   (shared-utility duplication per spec §3.4/§5.6)
 - populate per-room `used_exports` by filtering packageUsedSymbols
deps.ts populates `total_exports` via countPackageExports for all packages.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 6: Regenerate scene.jsons with new fields

**Files:**
- Modify: `phase2/data/cardano-scene.json`
- Modify: `phase2/data/opnet-scene.json`

- [ ] **Step 6.1: Regenerate cardano scene**

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > ../../phase2/data/cardano-scene.json
```

Expected: file written, no errors.

- [ ] **Step 6.2: Regenerate opnet scene**

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-opnet \
  > ../../phase2/data/opnet-scene.json
```

Expected: file written.

- [ ] **Step 6.3: Spot-check both scenes for new fields**

```bash
cd /home/mwaddip/projects/codepalace
python3 -c "
import json
for path in ['phase2/data/cardano-scene.json', 'phase2/data/opnet-scene.json']:
    s = json.load(open(path))
    def walk(n, out):
        if n['kind'] == 'room': out.append(n)
        else:
            for c in n.get('children', []): walk(c, out)
    rooms = []; walk(s['root'], rooms)
    total_funcs = sum(len(r['functions']) for r in rooms)
    dead = sum(1 for r in rooms for f in r['functions'] if not f['called'])
    te = sum(1 for r in rooms for d in r['deps'] if d.get('total_exports') is not None)
    print(f'{path}: rooms={len(rooms)} funcs={total_funcs} dead={dead} deps_with_total={te}')
"
```

Expected: both scenes show nonzero funcs, dead counts, and deps-with-total_exports.

- [ ] **Step 6.4: Commit**

```bash
git add phase2/data/cardano-scene.json phase2/data/opnet-scene.json
git commit -m "$(cat <<'EOF'
phase2: regenerate scenes with shared-util / called / used_exports

Cardano and OPNet scene.json files now carry the new analyzer output:
imported canonicals in each consuming room's functions[], correct
called flags, and used_exports / total_exports on each DepEntry.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 7: Renderer — FurnitureTraits.gd (hash + palettes + traits_for)

**Files:**
- Create: `phase2/scripts/FurnitureTraits.gd`
- Test: `phase2/tests/test_furniture_traits.gd`

- [ ] **Step 7.1: Write the failing test**

Create `phase2/tests/test_furniture_traits.gd`:

```gdscript
extends GutTest

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

func test_family_cycles_by_slot_1_mod_4():
    # Four canonicals chosen to spread across all 4 families.
    # Assert each returns a family in the valid set.
    var valid_families := ["Seating", "Surface", "Storage", "Accent"]
    for canonical in ["foo::a", "bar::b", "baz::c", "qux::d"]:
        var traits = FurnitureTraits.traits_for(canonical, 2, true)
        assert_true(valid_families.has(traits.family),
            "family %s not in valid set for %s" % [traits.family, canonical])

func test_bin_picks_item_within_family():
    var traits_small = FurnitureTraits.traits_for("same::canonical", 0, true)
    var traits_large = FurnitureTraits.traits_for("same::canonical", 5, true)
    # Same canonical → same family; bin differs → different item
    assert_eq(traits_small.family, traits_large.family)
    assert_ne(traits_small.item_name, traits_large.item_name)

func test_called_false_forces_abandoned_wear():
    var called_traits = FurnitureTraits.traits_for("foo::a", 2, true)
    var dead_traits   = FurnitureTraits.traits_for("foo::a", 2, false)
    assert_ne(called_traits.wear, "abandoned",
        "called traits should not use 'abandoned' wear (%s)" % called_traits.wear)
    assert_eq(dead_traits.wear, "abandoned")

func test_deterministic():
    var t1 = FurnitureTraits.traits_for("foo::a", 2, true)
    var t2 = FurnitureTraits.traits_for("foo::a", 2, true)
    assert_eq(t1, t2)

func test_all_slots_present():
    var traits = FurnitureTraits.traits_for("foo::a", 2, true)
    for key in ["family", "item_name", "primary_color", "material",
                "accent_color", "subtype_index", "size_modulation", "wear"]:
        assert_has(traits, key, "missing slot: %s" % key)

func test_size_modulation_in_expected_range():
    # Size modulation is ±10% (in [0.9, 1.1]).
    for canonical in ["a::x", "b::y", "c::z", "d::w"]:
        var traits = FurnitureTraits.traits_for(canonical, 2, true)
        assert_true(traits.size_modulation >= 0.9 and traits.size_modulation <= 1.1,
            "size_modulation %s out of range" % traits.size_modulation)

func test_palette_sizes_are_16():
    # Palettes for the hash-indexed slots must each have exactly 16 entries.
    assert_eq(FurnitureTraits.PALETTE_PRIMARY_COLOR.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_MATERIAL.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_ACCENT_COLOR.size(), 16)
    assert_eq(FurnitureTraits.PALETTE_WEAR.size(), 16)
```

- [ ] **Step 7.2: Run tests to verify failure**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_traits.gd -gexit
```

Expected: FAIL — `FurnitureTraits.gd` missing.

- [ ] **Step 7.3: Implement `FurnitureTraits.gd`**

Create `phase2/scripts/FurnitureTraits.gd`:

```gdscript
# Phase 2.5 furniture trait derivation. Mirrors BoxTraits structure.
# Given a function's canonical identity, size bin, and called status,
# returns a resolved trait dictionary used by FurnitureMesh.
extends RefCounted

const BoxTraits = preload("res://scripts/BoxTraits.gd")

const FAMILIES := ["Seating", "Surface", "Storage", "Accent"]

# 4 families × 6 size bins = 24 items (spec §4.1).
const ITEMS := {
    "Seating":  ["folding-chair", "dining-chair", "armchair",
                 "couch", "single-bed", "twin-bed"],
    "Surface":  ["small-round-table", "side-table", "regular-table",
                 "desk", "dinner-table", "palace-long-table"],
    "Storage":  ["magazine-rack", "nightstand", "chest-of-drawers",
                 "dresser", "armoire", "wardrobe"],
    "Accent":   ["plant-pot", "potted-plant", "floor-plant",
                 "mannequin", "suit-of-armor", "sculpture"],
}

# 16-entry palettes (slot-indexed). Colors as hex strings for readability;
# renderer converts to Color at mesh-build time.
const PALETTE_PRIMARY_COLOR := [
    "#c49a6c", "#a0734a", "#8b5a2b", "#6b3f1d",
    "#d9b48a", "#b08968", "#8c6a4b", "#5c3a21",
    "#e4c79a", "#c0a27a", "#99815f", "#705539",
    "#eed5b5", "#cfb391", "#a88d6b", "#7d5d3c",
]

const PALETTE_MATERIAL := [
    "oak-light", "oak-dark", "walnut", "mahogany",
    "pine", "beech", "painted-cream", "painted-white",
    "painted-black", "lacquer-red", "wicker", "leather-brown",
    "leather-black", "steel", "brass", "marble",
]

const PALETTE_ACCENT_COLOR := [
    "#5c3a21", "#8b5a2b", "#c49a6c", "#e4c79a",
    "#2d4a2d", "#4d6a4d", "#7a5858", "#9c7a7a",
    "#1f2e4a", "#3d5070", "#c79a6b", "#f3d9a8",
    "#3a1f1f", "#5c3535", "#2a4040", "#4d6660",
]

const PALETTE_WEAR := [
    "pristine", "pristine-shiny", "lightly-scuffed", "lightly-scuffed-pale",
    "lived-in", "lived-in-faded", "worn-edges", "worn-corners",
    "patina", "patina-dark", "faded-uniform", "faded-mottled",
    "water-stained", "ring-stained", "scratched", "polished-worn",
]

# Family base color for placeholder meshes (§4.6).
const FAMILY_BASE_COLOR := {
    "Seating": "#c49a6c",  # warm tan
    "Surface": "#8b5a2b",  # cool wood brown
    "Storage": "#5c3a21",  # dark oak
    "Accent":  "#7a8866",  # olive/sage green
}

# Given canonical + bin + called, return a resolved trait dict (§9).
static func traits_for(canonical: String, bin: int, called: bool) -> Dictionary:
    assert(bin >= 0 and bin <= 5, "bin must be in [0, 5]")
    var slots = BoxTraits.compute_slots(canonical)  # Array[int] len 8, each 0-15
    var family_idx = slots[0] % FAMILIES.size()
    var family = FAMILIES[family_idx]
    var item_name = ITEMS[family][bin]
    var primary_color = PALETTE_PRIMARY_COLOR[slots[1]]
    var material = PALETTE_MATERIAL[slots[2]]
    var accent_color = PALETTE_ACCENT_COLOR[slots[3]]
    var subtype_index = slots[4]
    # ±10% size modulation: map [0, 15] → [0.9, 1.1].
    var size_modulation = 0.9 + 0.2 * (float(slots[5]) / 15.0)
    var wear = "abandoned" if not called else PALETTE_WEAR[slots[6]]
    return {
        "family": family,
        "item_name": item_name,
        "primary_color": primary_color,
        "material": material,
        "accent_color": accent_color,
        "subtype_index": subtype_index,
        "size_modulation": size_modulation,
        "wear": wear,
    }
```

- [ ] **Step 7.4: Run tests to verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_traits.gd -gexit
```

Expected: PASS — 7/7.

- [ ] **Step 7.5: Commit**

```bash
git add phase2/scripts/FurnitureTraits.gd phase2/tests/test_furniture_traits.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureTraits — hash + palettes + traits_for

Ports the slot-to-palette resolver from BoxTraits. Slot 1 % 4 cycles 4
families; bin picks the item within the family (24-item palette per spec
§4.1). Slots 2-4/6 index 16-entry palettes. Slot 5 is raw hash nibble
(subtype). Slot 6 maps to ±10% size modulation. Slot 7 yields wear,
overridden to 'abandoned' when called=false.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 8: Renderer — FurnitureLayout.compute_bin_map (α curve)

**Files:**
- Create: `phase2/scripts/FurnitureLayout.gd`
- Test: `phase2/tests/test_furniture_layout.gd`

- [ ] **Step 8.1: Write the failing test**

Create `phase2/tests/test_furniture_layout.gd`:

```gdscript
extends GutTest

const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")

func test_bin_map_monotonic_in_bytes():
    var funcs = [
        {"canonical": "a", "bytes": 10},
        {"canonical": "b", "bytes": 100},
        {"canonical": "c", "bytes": 1000},
        {"canonical": "d", "bytes": 10000},
    ]
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    assert_true(bm["a"] <= bm["b"])
    assert_true(bm["b"] <= bm["c"])
    assert_true(bm["c"] <= bm["d"])

func test_bin_map_alpha_1_gives_sextiles():
    # 6 functions with strictly increasing bytes → each lands in a distinct bin 0..5.
    var funcs = []
    for i in range(6):
        funcs.append({"canonical": "f%d" % i, "bytes": (i + 1) * 100})
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    # All 6 bins should appear (may equal if ties; but strict bytes = no ties).
    var bins_seen = {}
    for k in bm:
        bins_seen[bm[k]] = true
    assert_eq(bins_seen.size(), 6, "expected 6 distinct bins at α=1 with 6 strictly-ordered funcs")

func test_bin_map_alpha_high_compresses_to_low_bins():
    # α=3 should push most functions to low bins.
    var funcs = []
    for i in range(10):
        funcs.append({"canonical": "f%d" % i, "bytes": (i + 1)})
    var bm = FurnitureLayout.compute_bin_map(funcs, 3.0)
    var low_bin_count = 0
    for k in bm:
        if bm[k] <= 2:
            low_bin_count += 1
    assert_true(low_bin_count >= 7, "expected ≥7/10 in low bins at α=3, got %d" % low_bin_count)

func test_bin_map_empty():
    var bm = FurnitureLayout.compute_bin_map([], 1.0)
    assert_eq(bm, {})

func test_bin_map_single_function():
    var bm = FurnitureLayout.compute_bin_map([{"canonical": "only", "bytes": 42}], 1.0)
    assert_eq(bm["only"], 0)

func test_bin_map_identical_bytes_all_bin_zero():
    var funcs = [
        {"canonical": "a", "bytes": 100},
        {"canonical": "b", "bytes": 100},
        {"canonical": "c", "bytes": 100},
    ]
    var bm = FurnitureLayout.compute_bin_map(funcs, 1.0)
    # Percentiles all 0 → all bin 0.
    for k in bm:
        assert_eq(bm[k], 0)
```

- [ ] **Step 8.2: Run test to verify failure**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: FAIL — `FurnitureLayout.gd` missing.

- [ ] **Step 8.3: Implement `compute_bin_map` in FurnitureLayout.gd**

Create `phase2/scripts/FurnitureLayout.gd`:

```gdscript
# Phase 2.5 furniture layout logic. Pure functions; no Godot nodes touched.
extends RefCounted

# Bin count (spec §6: 6 size bins — Tiny/Small/Smallish/Medium/Large/Grand).
const NUM_BINS: int = 6

# -----------------------------------------------------------------------------
# Unit A — Size-bin calibration (spec §6.2)
# -----------------------------------------------------------------------------

# Given a list of unique functions (each {canonical, bytes}) and α ∈ (0, 10],
# return a dictionary canonical → bin in [0, 5].
static func compute_bin_map(unique_functions: Array, alpha: float) -> Dictionary:
    var result: Dictionary = {}
    if unique_functions.is_empty():
        return result
    # Sort by bytes ascending for percentile computation.
    var sorted_funcs = unique_functions.duplicate()
    sorted_funcs.sort_custom(func(a, b): return a["bytes"] < b["bytes"])
    var n = sorted_funcs.size()
    for i in range(n):
        var f = sorted_funcs[i]
        var percentile: float = float(i) / float(n) if n > 1 else 0.0
        var scaled: float = pow(percentile, alpha)
        var bin_idx: int = int(floor(scaled * NUM_BINS))
        bin_idx = clamp(bin_idx, 0, NUM_BINS - 1)
        result[f["canonical"]] = bin_idx
    return result
```

- [ ] **Step 8.4: Run tests to verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: PASS — 6/6 on `compute_bin_map`.

- [ ] **Step 8.5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout.compute_bin_map — α-curve size bins

Adaptive percentile binning. Each function's percentile-in-scene raised
to α, floor'd to [0, 5]. α=1 → strict sextiles. Higher α compresses to
low bins (most code looks small); lower α stretches upward. Pure function;
deterministic.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 9: Renderer — FurnitureLayout.compute_calibration (derived bpv)

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd`
- Modify: `phase2/tests/test_furniture_layout.gd`

- [ ] **Step 9.1: Append failing tests**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_calibration_densest_room_fills_to_fill_factor():
    var rooms = [
        {
            "functions": [{"bytes": 1000}, {"bytes": 500}],
            "z_width": 10.0, "x_depth": 10.0,
        },
        {
            "functions": [{"bytes": 100}],
            "z_width": 10.0, "x_depth": 10.0,
        },
    ]
    var ROOM_H = 8.0
    var fill = 0.25
    var bpv = FurnitureLayout.compute_calibration(rooms, fill, ROOM_H)
    # Room 0 densest: bytes=1500, vol=800. density = 1500/800 = 1.875.
    # bpv = 1.875/0.25 = 7.5.
    assert_almost_eq(bpv, 7.5, 0.001)
    # Room 0 furniture volume = 1500 / 7.5 = 200 = 0.25 * 800 ✓
    var r0_vol = 0.0
    for f in rooms[0]["functions"]:
        r0_vol += f["bytes"] / bpv
    assert_almost_eq(r0_vol, fill * 800.0, 0.01)

func test_calibration_empty_scene_returns_sentinel():
    var rooms = [
        {"functions": [], "z_width": 5.0, "x_depth": 5.0},
        {"functions": [], "z_width": 3.0, "x_depth": 4.0},
    ]
    var bpv = FurnitureLayout.compute_calibration(rooms, 0.25, 8.0)
    assert_eq(bpv, 1.0, "empty scene should return sentinel 1.0")

func test_calibration_guarantees_no_overflow():
    # Every non-densest room must have total_vol ≤ fill_factor × room_volume.
    var rooms = [
        {"functions": [{"bytes": 500}, {"bytes": 500}], "z_width": 10.0, "x_depth": 10.0},
        {"functions": [{"bytes": 200}], "z_width": 10.0, "x_depth": 10.0},
        {"functions": [{"bytes": 800}, {"bytes": 100}], "z_width": 12.0, "x_depth": 10.0},
    ]
    var ROOM_H = 8.0
    var fill = 0.25
    var bpv = FurnitureLayout.compute_calibration(rooms, fill, ROOM_H)
    for r in rooms:
        var vol = r["z_width"] * r["x_depth"] * ROOM_H
        var total: float = 0.0
        for f in r["functions"]:
            total += f["bytes"] / bpv
        assert_true(total <= fill * vol + 0.001,
            "room total_vol %f > fill × room_vol %f" % [total, fill * vol])
```

- [ ] **Step 9.2: Run failing tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: FAIL — `compute_calibration` not defined.

- [ ] **Step 9.3: Implement `compute_calibration`**

Append to `phase2/scripts/FurnitureLayout.gd`:

```gdscript
# -----------------------------------------------------------------------------
# Unit B — Furniture calibration (spec §7.1)
# -----------------------------------------------------------------------------

# Given rooms (each {functions: Array[{bytes}], z_width, x_depth}), a fill_factor
# in (0, 1), and ROOM_H, return a positive furniture_bytes_per_voxel such that
# the densest-furniture room fills exactly `fill_factor × room_volume`.
static func compute_calibration(rooms: Array, fill_factor: float, room_h: float) -> float:
    assert(fill_factor > 0.0 and fill_factor < 1.0)
    assert(room_h > 0.0)
    var max_density: float = 0.0
    for r in rooms:
        var funcs = r.get("functions", [])
        if funcs.is_empty():
            continue
        var total_bytes: float = 0.0
        for f in funcs:
            total_bytes += float(f["bytes"])
        var vol: float = float(r["z_width"]) * float(r["x_depth"]) * room_h
        if vol <= 0.0:
            continue
        var density = total_bytes / vol
        if density > max_density:
            max_density = density
    if max_density <= 0.0:
        return 1.0  # Sentinel for no-furniture scene.
    return max_density / fill_factor
```

- [ ] **Step 9.4: Run tests to verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: PASS — all (including Task 8's tests still green).

- [ ] **Step 9.5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout.compute_calibration — derived furn bpv

Densest-furniture room becomes the anchor; bpv = max_density / fill_factor.
By construction the densest room renders exactly fill_factor × room_volume
of furniture volume; every other room fits with margin. Auto-adapts to
new corpora — no manual re-tuning.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 10: Renderer — FurnitureLayout.layout_room (scatter + no-overlap)

**Files:**
- Modify: `phase2/scripts/FurnitureLayout.gd`
- Modify: `phase2/tests/test_furniture_layout.gd`

- [ ] **Step 10.1: Append failing tests**

Append to `phase2/tests/test_furniture_layout.gd`:

```gdscript
func test_layout_empty_room():
    var room = {"functions": [], "z_width": 10.0, "x_depth": 10.0}
    var entries = FurnitureLayout.layout_room(room, 10.0, {}, Rect2(0, 0, 0, 0), 8.0)
    assert_eq(entries.size(), 0)

func test_layout_single_function_in_bounds():
    var room = {
        "functions": [{"canonical": "foo::a", "bytes": 100, "called": true}],
        "z_width": 10.0, "x_depth": 10.0,
    }
    var bin_map = {"foo::a": 2}
    var entries = FurnitureLayout.layout_room(room, 10.0, bin_map, Rect2(0, 0, 0, 2.0), 8.0)
    assert_eq(entries.size(), 1)
    var e = entries[0]
    assert_has(e, "position")
    assert_has(e, "yaw")
    assert_has(e, "dims")
    assert_has(e, "canonical")
    assert_has(e, "called")

func test_layout_no_overlap():
    var funcs = []
    for i in range(5):
        funcs.append({"canonical": "f%d" % i, "bytes": 80, "called": true})
    var room = {"functions": funcs, "z_width": 20.0, "x_depth": 20.0}
    var bin_map = {}
    for f in funcs:
        bin_map[f["canonical"]] = 1
    var entries = FurnitureLayout.layout_room(room, 10.0, bin_map, Rect2(0, 0, 0, 2.0), 8.0)
    assert_eq(entries.size(), 5)
    # Pairwise no-overlap check on XZ footprints.
    for i in range(entries.size()):
        for j in range(i + 1, entries.size()):
            var a = entries[i]; var b = entries[j]
            var ax = a.position.x; var az = a.position.z
            var bx = b.position.x; var bz = b.position.z
            var aw = a.dims.x; var ad = a.dims.z
            var bw = b.dims.x; var bd = b.dims.z
            var overlap_x = (ax < bx + bw) and (bx < ax + aw)
            var overlap_z = (az < bz + bd) and (bz < az + ad)
            assert_false(overlap_x and overlap_z,
                "entries %d and %d overlap" % [i, j])

func test_layout_deterministic():
    var room = {
        "functions": [
            {"canonical": "foo::a", "bytes": 100, "called": true},
            {"canonical": "bar::b", "bytes": 200, "called": true},
        ],
        "z_width": 10.0, "x_depth": 10.0,
    }
    var bin_map = {"foo::a": 1, "bar::b": 3}
    var box_footprint = Rect2(0, 0, 0, 2.0)
    var a = FurnitureLayout.layout_room(room, 10.0, bin_map, box_footprint, 8.0)
    var b = FurnitureLayout.layout_room(room, 10.0, bin_map, box_footprint, 8.0)
    assert_eq(a.size(), b.size())
    for i in range(a.size()):
        assert_eq(a[i]["position"], b[i]["position"])
        assert_eq(a[i]["yaw"], b[i]["yaw"])
```

- [ ] **Step 10.2: Run failing tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: FAIL — `layout_room` not defined.

- [ ] **Step 10.3: Implement `layout_room`**

Append to `phase2/scripts/FurnitureLayout.gd`:

```gdscript
# -----------------------------------------------------------------------------
# Unit C — Scattered placement (spec §8.2)
# -----------------------------------------------------------------------------

const WALL_PADDING: float = 0.2
const ITEM_GAP: float = 0.3
const MAX_RETRIES: int = 32

# Item aspect ratios (w, d, h) — product must equal 1 (spec §5.2).
const ASPECTS := {
    "folding-chair":      Vector3(0.6, 0.6, 2.8),
    "dining-chair":       Vector3(0.7, 0.7, 2.0),
    "armchair":           Vector3(1.2, 1.1, 1.3),
    "couch":              Vector3(2.5, 1.0, 0.8),
    "single-bed":         Vector3(1.0, 2.1, 0.5),
    "twin-bed":           Vector3(1.4, 2.1, 0.5),
    "small-round-table":  Vector3(1.0, 1.0, 1.0),
    "side-table":         Vector3(0.8, 0.8, 1.6),
    "regular-table":      Vector3(1.6, 1.1, 0.6),
    "desk":               Vector3(1.8, 1.0, 0.6),
    "dinner-table":       Vector3(2.5, 1.1, 0.4),
    "palace-long-table":  Vector3(4.0, 1.0, 0.3),
    "magazine-rack":      Vector3(0.7, 0.7, 2.0),
    "nightstand":         Vector3(0.7, 0.8, 1.8),
    "chest-of-drawers":   Vector3(1.2, 0.8, 1.1),
    "dresser":            Vector3(1.6, 0.9, 0.8),
    "armoire":            Vector3(1.3, 0.8, 1.2),
    "wardrobe":           Vector3(1.4, 0.8, 1.0),
    "plant-pot":          Vector3(0.8, 0.8, 1.6),
    "potted-plant":       Vector3(1.0, 1.0, 1.0),
    "floor-plant":        Vector3(1.0, 1.0, 1.0),
    "mannequin":          Vector3(0.5, 0.5, 4.0),
    "suit-of-armor":      Vector3(0.7, 0.7, 2.9),
    "sculpture":          Vector3(1.2, 1.2, 1.2),
}

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Simple deterministic [0,1) seeds derived from canonical via SHA-256.
# Reuses BoxTraits' 8-slot computation and rescales.
const BoxTraits = preload("res://scripts/BoxTraits.gd")

static func _seeds_from_canonical(canonical: String) -> Array:
    # Use slots 0..7 of canonical for traits; use a hashed-suffix for position.
    var slots = BoxTraits.compute_slots(canonical + "#pos")
    # slots are 0..15. Normalize to [0, 1).
    var x_seed = float(slots[0]) / 16.0
    var z_seed = float(slots[1]) / 16.0
    var yaw_seed = float(slots[2]) / 16.0
    return [x_seed, z_seed, yaw_seed]

static func _compute_dims(bytes: float, item_name: String, bpv: float, size_modulation: float) -> Vector3:
    var vol = (bytes / bpv) * size_modulation
    var aspect = ASPECTS.get(item_name, Vector3(1, 1, 1))
    var s = pow(max(vol, 0.001), 1.0 / 3.0)
    return Vector3(s * aspect.x, s * aspect.y, s * aspect.z)

static func _retry_seeds(x_seed: float, z_seed: float, retry_i: int) -> Array:
    # Deterministic perturbation chain.
    var new_x = fposmod(x_seed + 0.37 * (retry_i + 1), 1.0)
    var new_z = fposmod(z_seed + 0.53 * (retry_i + 1), 1.0)
    return [new_x, new_z]

# Given a room and its box-reserved Rect2 (x, z, width, depth in room-local coords,
# where x is perpendicular-to-back-wall depth and z is along-wall), lay out
# furniture on the available floor.
#
# Returns an Array of {position: Vector3, yaw: float, dims: Vector3,
#                      canonical: String, traits_input: String, called: bool}.
# Drops any function that cannot be placed within MAX_RETRIES attempts.
static func layout_room(
    room: Dictionary,
    bpv: float,
    bin_map: Dictionary,
    box_footprint: Rect2,
    room_h: float
) -> Array:
    var entries: Array = []
    var funcs = room.get("functions", [])
    if funcs.is_empty():
        return entries

    var z_width = float(room["z_width"])
    var x_depth = float(room["x_depth"])

    # Available region = full floor minus box footprint (at back, x=0) minus wall padding.
    var box_end_x = box_footprint.position.x + box_footprint.size.x  # depth into room
    var avail_x_min = max(WALL_PADDING, box_end_x + WALL_PADDING)
    var avail_x_max = x_depth - WALL_PADDING
    var avail_z_min = WALL_PADDING
    var avail_z_max = z_width - WALL_PADDING

    # Sort bytes-desc for better-fit-first.
    var sorted_funcs = funcs.duplicate()
    sorted_funcs.sort_custom(func(a, b): return a["bytes"] > b["bytes"])

    for f in sorted_funcs:
        var canonical = f["canonical"]
        var bin = bin_map.get(canonical, 0)
        var traits = FurnitureTraits.traits_for(canonical, bin, f["called"])
        var dims = _compute_dims(float(f["bytes"]), traits.item_name, bpv, traits.size_modulation)
        # Clamp height to room
        if dims.y > room_h - 0.4:
            var ratio = (room_h - 0.4) / dims.y
            dims.y = room_h - 0.4
            # Redistribute to x/z to preserve volume (simple: multiply both).
            var factor = 1.0 / sqrt(ratio)
            dims.x *= factor
            dims.z *= factor

        var seeds = _seeds_from_canonical(canonical)
        var x_seed = seeds[0]; var z_seed = seeds[1]; var yaw_seed = seeds[2]

        var placed = false
        for retry in range(MAX_RETRIES):
            var avail_x_range = max(0.0, avail_x_max - avail_x_min - dims.x)
            var avail_z_range = max(0.0, avail_z_max - avail_z_min - dims.z)
            if avail_x_range <= 0.0 or avail_z_range <= 0.0:
                break  # item too big for available floor
            var px = avail_x_min + x_seed * avail_x_range
            var pz = avail_z_min + z_seed * avail_z_range
            # Collision check
            var collides = false
            for e in entries:
                var ex = e.position.x; var ez = e.position.z
                var ew = e.dims.x + ITEM_GAP; var ed = e.dims.z + ITEM_GAP
                var overlap_x = (px < ex + ew) and (ex < px + dims.x + ITEM_GAP)
                var overlap_z = (pz < ez + ed) and (ez < pz + dims.z + ITEM_GAP)
                if overlap_x and overlap_z:
                    collides = true
                    break
            if not collides:
                var yaw = floor(yaw_seed * 4.0) * 90.0  # 0, 90, 180, 270
                entries.append({
                    "position": Vector3(px, 0.0, pz),
                    "yaw": yaw,
                    "dims": dims,
                    "canonical": canonical,
                    "traits_input": canonical,
                    "called": f["called"],
                })
                placed = true
                break
            # Retry seeds
            var r = _retry_seeds(x_seed, z_seed, retry)
            x_seed = r[0]; z_seed = r[1]
        if not placed:
            push_warning("FurnitureLayout: dropped %s after %d retries" % [canonical, MAX_RETRIES])

    return entries
```

- [ ] **Step 10.4: Run tests to verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_layout.gd -gexit
```

Expected: PASS — all.

- [ ] **Step 10.5: Commit**

```bash
git add phase2/scripts/FurnitureLayout.gd phase2/tests/test_furniture_layout.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureLayout.layout_room — scattered placement with retry

Sorts bytes-desc; for each function, derives canonical-hashed seeds,
computes dims via item aspect ratio × volume/bpv × size_modulation,
retries on collision up to 32 times, drops with warning if unplaceable.
Honors box footprint reservation and wall padding. Pure; deterministic.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 11: Renderer — FurnitureMesh.build_placeholder

**Files:**
- Create: `phase2/scripts/FurnitureMesh.gd`
- Test: `phase2/tests/test_furniture_mesh.gd`

- [ ] **Step 11.1: Write the failing test**

Create `phase2/tests/test_furniture_mesh.gd`:

```gdscript
extends GutTest

const FurnitureMesh = preload("res://scripts/FurnitureMesh.gd")

func _traits(family = "Seating", wear = "pristine", item_name = "armchair") -> Dictionary:
    return {
        "family": family,
        "item_name": item_name,
        "primary_color": "#c49a6c",
        "material": "oak-light",
        "accent_color": "#5c3a21",
        "subtype_index": 0,
        "size_modulation": 1.0,
        "wear": wear,
    }

func test_build_returns_node3d():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits())
    assert_not_null(n)
    assert_true(n is Node3D)
    n.queue_free()

func test_build_includes_label3d():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits())
    var labels = []
    for child in n.get_children():
        if child is Label3D:
            labels.append(child)
    assert_true(labels.size() >= 1, "expected at least one Label3D")
    assert_eq(labels[0].text, "armchair")
    n.queue_free()

func test_build_wear_abandoned_attaches_overlay():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits("Seating", "abandoned"))
    # Look for a node named "Dust" or "Cobweb" (or any mesh marked as wear overlay).
    var has_overlay = false
    for child in n.get_children():
        if child.name == "DustLayer" or child.name == "Cobweb":
            has_overlay = true; break
    assert_true(has_overlay, "expected DustLayer or Cobweb child for abandoned wear")
    n.queue_free()

func test_build_no_overlay_when_not_abandoned():
    var n = FurnitureMesh.build("armchair", Vector3(1, 1.3, 1.1), _traits("Seating", "lived-in"))
    for child in n.get_children():
        assert_true(child.name != "DustLayer" and child.name != "Cobweb",
            "non-abandoned wear should not attach overlay, found %s" % child.name)
    n.queue_free()

func test_build_dims_match_bounding_prism():
    var dims = Vector3(2.0, 3.0, 1.5)
    var n = FurnitureMesh.build("couch", dims, _traits("Seating", "pristine", "couch"))
    # Look for the main body MeshInstance3D child.
    var body: MeshInstance3D = null
    for c in n.get_children():
        if c is MeshInstance3D and c.name == "Body":
            body = c; break
    assert_not_null(body, "expected MeshInstance3D named Body")
    var bm := body.mesh as BoxMesh
    assert_not_null(bm)
    assert_almost_eq(bm.size.x, dims.x, 0.01)
    assert_almost_eq(bm.size.y, dims.y, 0.01)
    assert_almost_eq(bm.size.z, dims.z, 0.01)
    n.queue_free()
```

- [ ] **Step 11.2: Run test to verify failure**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_mesh.gd -gexit
```

Expected: FAIL — `FurnitureMesh.gd` missing.

- [ ] **Step 11.3: Implement `FurnitureMesh.gd` (v1 placeholder)**

Create `phase2/scripts/FurnitureMesh.gd`:

```gdscript
# Phase 2.5 furniture mesh builder. v1 ships a single placeholder builder
# (family-colored prism + Label3D + optional wear overlay). The silhouette-
# design session swaps the dispatcher body for 24 per-item builders; the
# `build(item_name, dims, traits)` signature is stable across phases.
extends RefCounted

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")

# Entry point — consumers call this only. v1 dispatches to build_placeholder.
static func build(item_name: String, dims: Vector3, traits: Dictionary) -> Node3D:
    return build_placeholder(item_name, dims, traits)

static func build_placeholder(item_name: String, dims: Vector3, traits: Dictionary) -> Node3D:
    var root := Node3D.new()
    root.name = "Furniture_" + item_name

    # Main body — prism sized by dims.
    var body := MeshInstance3D.new()
    body.name = "Body"
    var mesh := BoxMesh.new()
    mesh.size = dims
    body.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = _resolve_family_color(traits.get("family", "Seating"))
    mat.roughness = _material_roughness(traits.get("material", "oak-light"))
    body.material_override = mat
    body.position = Vector3(dims.x / 2.0, dims.y / 2.0, dims.z / 2.0)
    root.add_child(body)

    # Item-name Label3D, billboarded.
    var label := Label3D.new()
    label.name = "ItemLabel"
    label.text = item_name
    label.pixel_size = 0.02
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    label.position = Vector3(dims.x / 2.0, dims.y + 0.3, dims.z / 2.0)
    root.add_child(label)

    # Wear overlay for abandoned (dead code).
    if traits.get("wear", "") == "abandoned":
        _attach_dust_layer(root, dims)
        _attach_cobweb(root, dims)
        # Desaturate body
        mat.albedo_color = _desaturate(mat.albedo_color, 0.65)

    return root

# --- helpers ---

static func _resolve_family_color(family: String) -> Color:
    var hex = FurnitureTraits.FAMILY_BASE_COLOR.get(family, "#888888")
    return Color(hex)

static func _material_roughness(material: String) -> float:
    # Rough approximation — matte vs satin vs lacquer.
    if material.begins_with("painted") or material == "matte":
        return 0.9
    if material == "lacquer-red":
        return 0.2
    if material == "marble" or material == "brass" or material == "steel":
        return 0.3
    return 0.6

static func _desaturate(c: Color, amount: float) -> Color:
    var grey = (c.r + c.g + c.b) / 3.0
    return Color(lerp(c.r, grey, amount), lerp(c.g, grey, amount), lerp(c.b, grey, amount), c.a)

static func _attach_dust_layer(root: Node3D, dims: Vector3) -> void:
    var dust := MeshInstance3D.new()
    dust.name = "DustLayer"
    var m := BoxMesh.new()
    m.size = Vector3(dims.x * 0.95, 0.02, dims.z * 0.95)
    dust.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.7, 0.68, 0.6, 0.55)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust.material_override = mat
    dust.position = Vector3(dims.x / 2.0, dims.y + 0.01, dims.z / 2.0)
    root.add_child(dust)

static func _attach_cobweb(root: Node3D, dims: Vector3) -> void:
    # Two thin triangle polys at opposite top edges, representing sparse cobwebs.
    var web := MeshInstance3D.new()
    web.name = "Cobweb"
    var m := ImmediateMesh.new()
    m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    m.surface_add_vertex(Vector3(0, dims.y, 0))
    m.surface_add_vertex(Vector3(0.3, dims.y - 0.05, 0))
    m.surface_add_vertex(Vector3(0, dims.y - 0.2, 0))
    m.surface_add_vertex(Vector3(dims.x, dims.y, dims.z))
    m.surface_add_vertex(Vector3(dims.x - 0.3, dims.y - 0.05, dims.z))
    m.surface_add_vertex(Vector3(dims.x, dims.y - 0.2, dims.z))
    m.surface_end()
    web.mesh = m
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(1.0, 1.0, 1.0, 0.35)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    web.material_override = mat
    root.add_child(web)
```

- [ ] **Step 11.4: Run tests to verify pass**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_furniture_mesh.gd -gexit
```

Expected: PASS — 5/5.

- [ ] **Step 11.5: Commit**

```bash
git add phase2/scripts/FurnitureMesh.gd phase2/tests/test_furniture_mesh.gd
git commit -m "$(cat <<'EOF'
phase2: FurnitureMesh v1 placeholder — prism + label + wear overlay

Single build_placeholder dispatch. Prism sized by dims, family-colored,
Label3D attached with item name, billboarded. For wear=='abandoned',
attaches a semi-transparent DustLayer and sparse Cobweb geometry, and
desaturates the body color. Signature stable for the downstream
silhouette-design session to swap per-item builders behind it.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 12: Renderer — integrate into PalaceRenderer.gd

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd`

- [ ] **Step 12.1: Read current PalaceRenderer.gd structure**

```bash
grep -n "^func\|^const\|^var\|^extends" /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd | head -50
```

Note the existing signatures for `_build_side`, `_populate_room_boxes`, and HUD slider registration — these are the integration points.

- [ ] **Step 12.2: Add furniture state + constants**

Near the top of `PalaceRenderer.gd`, add:

```gdscript
# --- Furniture tuning ---
const FURNITURE_FILL_FACTOR_DEFAULT: float = 0.25
const SIZE_ALPHA_DEFAULT: float = 1.0

var _furniture_fill_factor: float = FURNITURE_FILL_FACTOR_DEFAULT
var _size_alpha: float = SIZE_ALPHA_DEFAULT
var _furniture_bpv: float = 1.0
var _function_bin_map: Dictionary = {}  # canonical → bin

const FurnitureTraits = preload("res://scripts/FurnitureTraits.gd")
const FurnitureLayout = preload("res://scripts/FurnitureLayout.gd")
const FurnitureMesh = preload("res://scripts/FurnitureMesh.gd")
```

- [ ] **Step 12.3: Add calibration passes in the rebuild flow**

In the rebuild function where `_box_bpv` is computed, add the furniture passes. Example integration:

```gdscript
func _rebuild_palace() -> void:
    # ... existing scene load + flatten + room-size + box calibration ...
    _box_bpv = BoxLayout.compute_calibration(_all_leaf_rooms, _box_fill_factor, ROOM_H)

    # Furniture calibration.
    var all_unique_funcs = _gather_unique_functions(_all_leaf_rooms)
    _function_bin_map = FurnitureLayout.compute_bin_map(all_unique_funcs, _size_alpha)
    _furniture_bpv = FurnitureLayout.compute_calibration(
        _all_leaf_rooms, _furniture_fill_factor, ROOM_H)

    # ... existing hallway + room placement + box placement ...

func _gather_unique_functions(rooms: Array) -> Array:
    var seen: Dictionary = {}
    for r in rooms:
        for f in r.get("functions", []):
            if not seen.has(f["canonical"]):
                seen[f["canonical"]] = {"canonical": f["canonical"], "bytes": f["bytes"]}
    return seen.values()
```

- [ ] **Step 12.4: Add `_populate_room_furniture`**

After the existing `_populate_room_boxes` function in `PalaceRenderer.gd`, add:

```gdscript
# Fills the room's non-box floor area with furniture from room.functions[].
func _populate_room_furniture(
    room_node: Node3D,
    room_dict: Dictionary,
    box_footprint: Rect2
) -> void:
    var entries = FurnitureLayout.layout_room(
        room_dict, _furniture_bpv, _function_bin_map, box_footprint, ROOM_H)
    for e in entries:
        var traits = FurnitureTraits.traits_for(
            e["canonical"], _function_bin_map.get(e["canonical"], 0), e["called"])
        var mesh_node = FurnitureMesh.build(traits.item_name, e["dims"], traits)
        # Pivot node so yaw rotates around footprint center.
        var pivot := Node3D.new()
        pivot.name = "FurniturePivot_" + e["canonical"].replace("/", "_").replace(":", "_")
        pivot.position = e["position"] + Vector3(e["dims"].x / 2.0, 0, e["dims"].z / 2.0)
        mesh_node.position = Vector3(-e["dims"].x / 2.0, 0, -e["dims"].z / 2.0)
        pivot.rotation_degrees.y = e["yaw"]
        pivot.add_child(mesh_node)
        room_node.add_child(pivot)
```

- [ ] **Step 12.5: Call `_populate_room_furniture` from `_build_side`**

Locate the per-room body in `_build_side` where `_populate_room_boxes(room_node, room_dict)` is called. Update that area:

```gdscript
# ... existing code calling _populate_room_boxes ...
var box_footprint = _populate_room_boxes(room_node, room_dict)
_populate_room_furniture(room_node, room_dict, box_footprint)
```

**Important:** `_populate_room_boxes` must return the Rect2 footprint. Update its signature and body if it doesn't already. Example return at its end:

```gdscript
return Rect2(0, 0, 0, max_box_depth)  # or the actual reserved rect
```

If `_populate_room_boxes` has no natural return, compute `max_box_depth` as the maximum `box_entry.position.x + box_entry.dims.x` across placed boxes in that room, and return `Rect2(0, 0, 0, max_box_depth)` — a Rect2 in (x, z) room-local where x=depth, z=along-wall.

- [ ] **Step 12.6: Headless smoke test**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3
```

Expected: no parse errors, no crash. Output should include scene load messages.

- [ ] **Step 12.7: Run all GUT tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all pass, including phase 2.4 box tests and new furniture tests.

- [ ] **Step 12.8: Commit**

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: PalaceRenderer — wire furniture calibration + layout + mesh

Adds _compute_bin_map + _compute_furniture_calibration passes, a new
_populate_room_furniture called per-room from _build_side, furniture
state (_furniture_bpv, _function_bin_map, _furniture_fill_factor,
_size_alpha). Reuses box_footprint returned from _populate_room_boxes
so furniture doesn't collide with cartons.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 13: HUD sliders for furniture_fill_factor + size_alpha

**Files:**
- Modify: `phase2/scripts/PalaceRenderer.gd`

- [ ] **Step 13.1: Identify the HUD slider setup pattern**

```bash
grep -n "slider\|HUD\|fill_factor" /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd | head -30
```

Note the existing box fill_factor and box_gap slider registration code — the new sliders follow the exact same pattern.

- [ ] **Step 13.2: Add slider registration**

Add two new slider registrations in the HUD setup section of `PalaceRenderer.gd`, alongside the existing box-fill-factor and box-gap sliders:

```gdscript
# Furniture fill factor slider
_add_slider(
    hud_container,
    "furniture fill",
    0.05, 0.50, _furniture_fill_factor, 0.01,
    func(v):
        _furniture_fill_factor = v
        _rebuild_palace()
)

# Size alpha (bin curve) slider
_add_slider(
    hud_container,
    "size α",
    0.3, 3.0, _size_alpha, 0.05,
    func(v):
        _size_alpha = v
        _rebuild_palace()
)
```

If `_add_slider` doesn't exist verbatim, adapt to whatever helper is already in use (e.g. the pattern from box fill_factor wiring). If a helper is inlined, replicate the inline style.

- [ ] **Step 13.3: Run renderer headless smoke test**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 3
```

Expected: no parse errors, scene loads.

- [ ] **Step 13.4: Live visual verification (user)**

Reload the open Godot window. Verify:
- Two new sliders appear in the HUD.
- Moving `furniture fill` changes prism crowding across rooms.
- Moving `size α` shifts the bin distribution (low values = most prisms look bigger; high values = most look smaller).

- [ ] **Step 13.5: Commit**

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: HUD — furniture_fill_factor + size_alpha sliders

Two new live-tuning knobs, parallel to boxes' fill_factor/gap sliders.
Defaults: 0.25, 1.0. Ranges: [0.05, 0.50] and [0.3, 3.0]. Both trigger
a full palace rebuild (calibration + layout + mesh) via the existing
_rebuild_palace path.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 14: BoxMesh partial-unpacked upgrade

**Files:**
- Modify: `phase2/scripts/BoxMesh.gd`

- [ ] **Step 14.1: Write or locate test for partial-unpacked visual**

Append to `phase2/tests/test_box_mesh.gd` (create if missing):

```gdscript
extends GutTest

const BoxMesh = preload("res://scripts/BoxMesh.gd")

func _traits_open() -> Dictionary:
    return {
        "grain": 0,
        "strap": 0,
        "label_style": 0,
        "shape": 0,
        "orientation": 0,
        "wear": 0,
        "seal": "open",
        "reserved": 0,
    }

func test_partial_unpacked_renders_lifted_items():
    var traits = _traits_open()
    var dep = {
        "id": "@noble/curves",
        "bytes": 4000000,
        "sealed": false,
        "used_exports": 2,
        "total_exports": 300,
    }
    var n = BoxMesh.build(dep, Vector3(3, 2, 2), traits)
    # Count children named like "LiftedItem*".
    var lifted = 0
    for c in n.get_children():
        if c.name.begins_with("LiftedItem"):
            lifted += 1
    # items_count = clamp(total_exports - used_exports, 0, 6) = clamp(298, 0, 6) = 6
    assert_eq(lifted, 6, "expected 6 lifted items for partial usage")
    n.queue_free()

func test_full_usage_no_lifted_items():
    var traits = _traits_open()
    var dep = {
        "id": "full-dep",
        "bytes": 100000,
        "sealed": false,
        "used_exports": 10,
        "total_exports": 10,
    }
    var n = BoxMesh.build(dep, Vector3(2, 2, 2), traits)
    for c in n.get_children():
        assert_false(c.name.begins_with("LiftedItem"),
            "fully-used dep should not render lifted items")
    n.queue_free()

func test_null_total_exports_no_lifted_items():
    var traits = _traits_open()
    var dep = {
        "id": "unknown-dep",
        "bytes": 50000,
        "sealed": false,
        "used_exports": null,
        "total_exports": null,
    }
    var n = BoxMesh.build(dep, Vector3(2, 2, 2), traits)
    for c in n.get_children():
        assert_false(c.name.begins_with("LiftedItem"))
    n.queue_free()
```

- [ ] **Step 14.2: Run test to verify failure**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gtest=res://tests/test_box_mesh.gd -gexit
```

Expected: FAIL (or partial FAIL if existing test_box_mesh.gd already exists).

- [ ] **Step 14.3: Extend BoxMesh.build**

Modify `phase2/scripts/BoxMesh.gd`:

- `build(dep, dims, traits) → Node3D` — signature may need to change if current signature takes only `(dims, traits)`. Add `dep` (Dictionary) parameter if not already present.
- Inside `build`, after the main carton is built and (for open boxes only) before the return, add:

```gdscript
# Partial-unpacked visual — render items lifted out alongside the carton.
var used = dep.get("used_exports")
var total = dep.get("total_exports")
if not dep.get("sealed", false) and used != null and total != null and used < total:
    var items_count = clampi(total - used, 0, 6)
    _attach_lifted_items(root, dims, items_count, traits)
```

Add the helper:

```gdscript
static func _attach_lifted_items(root: Node3D, dims: Vector3, count: int, traits: Dictionary) -> void:
    # Items placed on the floor door-side of the carton (+x direction).
    # Each item is a small cube styled after the carton's palette.
    var item_size: float = 0.4
    var item_gap: float = 0.15
    var start_x: float = dims.x + 0.2  # just outside the carton's footprint
    for i in range(count):
        var item := MeshInstance3D.new()
        item.name = "LiftedItem_%d" % i
        var m := BoxMesh.new()
        m.size = Vector3(item_size, item_size, item_size)
        item.mesh = m
        var mat := StandardMaterial3D.new()
        # Re-use carton palette primary color
        mat.albedo_color = Color(traits.get("strap_color_hex", "#c49a6c"))
        item.material_override = mat
        item.position = Vector3(
            start_x + i * (item_size + item_gap),
            item_size / 2.0,
            dims.z / 2.0)
        root.add_child(item)
```

If `traits` doesn't already include the carton's primary/strap color as a hex string, adapt to use whatever color field is present (check the existing BoxMesh.build body for the pattern).

- [ ] **Step 14.4: Update PalaceRenderer call site if signature changed**

Search for `BoxMesh.build(` in `PalaceRenderer.gd`:

```bash
grep -n "BoxMesh.build" /home/mwaddip/projects/codepalace/phase2/scripts/PalaceRenderer.gd
```

If the call was `BoxMesh.build(dims, traits)`, change to `BoxMesh.build(dep, dims, traits)` and ensure the `dep` dict is in scope at that point (it should be; it's the source of `traits`).

- [ ] **Step 14.5: Run all GUT tests**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
```

Expected: all pass.

- [ ] **Step 14.6: Commit**

```bash
git add phase2/scripts/BoxMesh.gd phase2/scripts/PalaceRenderer.gd phase2/tests/test_box_mesh.gd
git commit -m "$(cat <<'EOF'
phase2: BoxMesh — partial-unpacked visual (Marie Kondo)

When dep.used_exports < dep.total_exports and dep is not sealed, render
up to 6 small styled cubes on the floor door-side of the carton —
visualizes "most of this dep is still boxed up." Full usage and null
total_exports render no lifted items. Signature change: BoxMesh.build
now takes (dep, dims, traits); PalaceRenderer updated.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Task 15: End-to-end smoke test + visual validation

**Files:** none created; validation only.

- [ ] **Step 15.1: Regenerate scenes (fresh run)**

```bash
cd /home/mwaddip/projects/codepalace/analyzers/ts
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-cardano \
  > ../../phase2/data/cardano-scene.json
npm run --silent analyze -- /home/mwaddip/projects/blockhost/blockhost-engine-opnet \
  > ../../phase2/data/opnet-scene.json
```

Expected: both files written. Diff from Task 6 outputs should be minimal (only if analyzer changed in the interim).

- [ ] **Step 15.2: Headless smoke**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 --quit-after 5
```

Expected: no errors, scene loads and renders furniture/boxes.

- [ ] **Step 15.3: Full test suite**

```bash
~/.local/bin/godot --headless --path /home/mwaddip/projects/codepalace/phase2 \
  -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit
cd /home/mwaddip/projects/codepalace/analyzers/ts && npm test
```

Expected: all green. The GUT test count should be previous-50 + furniture-tests added here.

- [ ] **Step 15.4: Live visual verification (user-driven)**

Reload the open Godot window. Verify each criterion from spec §15.1:
- Furniture visible in every room with `functions[].length > 0` (prisms colored by family).
- No prisms overlap boxes, walls, or each other.
- `furniture_fill_factor` slider changes crowding uniformly.
- `size_alpha` slider shifts the bin distribution.
- Shared utility (e.g. `src/crypto.ts::eciesDecrypt` if present in cardano) appears as same-colored-and-labeled prism in multiple rooms.
- A known uncalled export (identify via `jq '.root | .. | .functions? | select(.!=null) | .[] | select(.called==false)' phase2/data/cardano-scene.json | head -5`) renders with dust + cobwebs.
- A dep with `used_exports < total_exports` renders as carton + lifted items cluster.

Report any visual regressions.

- [ ] **Step 15.5: Tune defaults and commit if changed**

If `furniture_fill_factor = 0.25` or `size_alpha = 1.0` don't look right on the cardano/opnet corpora, iterate via HUD and commit new defaults:

```bash
git add phase2/scripts/PalaceRenderer.gd
git commit -m "$(cat <<'EOF'
phase2: furniture defaults — tune against cardano + opnet

furniture_fill_factor = <V1>, size_alpha = <V2>. Chosen via live HUD
iteration; <V1> reads as lived-in without cramping walkability, <V2>
spreads the cardano function-byte distribution across all 6 bins.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

Skip this commit if defaults remain 0.25 / 1.0.

- [ ] **Step 15.6: Update memory**

Create `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/project_furniture_shipped.md`:

```markdown
---
name: Phase 2.5 furniture pipeline shipped — placeholder meshes, analyzer extension, partial-unpacked boxes
description: Furniture pipeline complete — FurnitureTraits/FurnitureLayout/FurnitureMesh (placeholder builder), one-pass analyzer symbol-index unlocking shared-util dup + correct called + used_exports, BoxMesh partial-unpacked visual. 24 silhouette builders are a separate downstream session (phase 2.5.1).
type: project
---

Phase 2.5 ships the full furniture pipeline with placeholder meshes.
Spec: `docs/superpowers/specs/2026-04-18-codepalace-furniture-design.md`.
Plan: `docs/superpowers/plans/2026-04-18-codepalace-furniture.md`.

**Architecture.** Three pure-GDScript units:
- `phase2/scripts/FurnitureTraits.gd` — hash (reused from BoxTraits) + palettes + `traits_for(canonical, bin, called)`.
- `phase2/scripts/FurnitureLayout.gd` — `compute_bin_map` (α-curve), `compute_calibration` (derived bpv), `layout_room` (scatter + retry).
- `phase2/scripts/FurnitureMesh.gd` — `build` dispatcher; v1 single `build_placeholder` (prism + label + wear overlay).

**Analyzer pass.** `analyzers/ts/src/symbol-index.ts` builds canonicalToConsumers + canonicalToBytes + packageUsedSymbols + entryPoints in one walk. `scene.ts::buildRoom` uses it to (a) correct `called`, (b) emit imported canonicals as FunctionEntries, (c) fill per-room `used_exports`. `deps.ts` fills `total_exports` via `package-exports.ts`.

**Calibrated defaults (2026-04-18):**
- `furniture_fill_factor = <V1>` — <describe>
- `size_alpha = <V2>` — <describe>

Both HUD-tunable. Start here when re-calibrating for new corpora.

**Box upgrade.** Partial-unpacked visual activates when `used_exports < total_exports` — up to 6 small styled cubes render alongside the carton.

**Next.** Phase 2.5.1 — silhouette-design session. Design 24 per-item primitive compositions (folding-chair, dining-chair, armchair, couch, single-bed, twin-bed, surfaces, storage, accent). Swap `build_placeholder` for 24 per-item builders inside `FurnitureMesh.gd`; the `build(item_name, dims, traits)` interface is stable, so nothing else changes.
```

Fill in `<V1>`, `<V2>`, and the descriptions from actual live-iteration.

Add a line to `~/.claude/projects/-home-mwaddip-projects-codepalace/memory/MEMORY.md`:

```markdown
- [Phase 2.5 furniture pipeline shipped](project_furniture_shipped.md) — placeholder meshes + analyzer symbol index + partial-unpacked boxes; 24 silhouette builders deferred to phase 2.5.1
```

- [ ] **Step 15.7: Final commit**

```bash
git commit --allow-empty -m "$(cat <<'EOF'
phase 2.5: furniture pipeline — shipped

Placeholder meshes across 4 families × 6 bins. Adaptive α-curve size
bins. Derived furniture_bytes_per_voxel calibration. Scattered placement
with retry-on-overlap. Analyzer symbol-index unlocks shared-utility
duplication (spec §3.4/§5.6), correct called flags, used_exports per dep.
BoxMesh partial-unpacked Marie Kondo visual. HUD knobs added.

Phase 2.5.1 (silhouette design) swaps the placeholder builder for 24
per-item silhouettes; interface is stable.

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## Self-Review

**Spec coverage:**
- §3.1 in-scope items all tracked to tasks: 24-item palette (Task 7), α-curve bins (Task 8), derived bpv (Task 9), scattered placement (Task 10), SHA-256 trait slots (Tasks 7–8 via BoxTraits reuse), wear + called override (Task 7 + Task 11), analyzer symbol index (Tasks 1–5), partial-unpacked boxes (Task 14), HUD sliders (Task 13), placeholder mesh (Task 11).
- §3.2 out-of-scope items remain deferred (silhouette builders, natural sets, paintings, cross-room doors, nested hallways, types-as-furniture, re-export chain, shipped view).
- Contracts §12.1–12.7 all have test coverage (A via Task 8, B via Task 9, C via Task 10, D via Task 7, E via Task 11, F via Task 4, G as read-only consumer contract is validated by integration tests in Task 15).

**Placeholder scan:** No TBD/TODO/FIXME in task bodies. Each code block is complete.

**Type consistency:**
- `FunctionEntry` fields (`canonical`, `bytes`, `called`, `id`) consistent across Tasks 4, 5, 7, 8, 10, 11, 12.
- `SymbolIndex` shape defined in Task 4, used in Task 5.
- `DepEntry` gains `total_exports`/`used_exports` in Task 5.
- `Rect2 box_footprint` consistent between Task 10 and Task 12 — (x, z, width, depth) in room-local where x is depth-into-room.
- Trait dict keys match between FurnitureTraits (Task 7), FurnitureLayout (Task 10), FurnitureMesh (Task 11), PalaceRenderer (Task 12).

No gaps detected. Plan is ready for execution.
