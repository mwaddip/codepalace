// analyzers/ts/src/deps.ts
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { join } from "node:path";
import { countPackageExports } from "./package-exports.js";
import type { DepEntry } from "./types.js";

interface PackageJson {
  dependencies?: Record<string, string>;
  peerDependencies?: Record<string, string>;
  optionalDependencies?: Record<string, string>;
}

/** Sum of file sizes recursively under a directory. */
function dirBytes(dir: string): number {
  if (!existsSync(dir)) return 0;
  let total = 0;
  const stack = [dir];
  while (stack.length) {
    const d = stack.pop()!;
    for (const e of readdirSync(d, { withFileTypes: true })) {
      const p = join(d, e.name);
      if (e.isDirectory()) stack.push(p);
      else if (e.isFile()) total += statSync(p).size;
    }
  }
  return total;
}

/** Heuristic: a dep is "sealed" if its installed tree contains a .wasm file. */
function isSealed(installedRoot: string): boolean {
  if (!existsSync(installedRoot)) return false;
  const stack = [installedRoot];
  while (stack.length) {
    const d = stack.pop()!;
    for (const e of readdirSync(d, { withFileTypes: true })) {
      if (e.isFile() && e.name.endsWith(".wasm")) return true;
      if (e.isDirectory() && e.name !== "node_modules") stack.push(join(d, e.name));
    }
  }
  return false;
}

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
      used_exports: null,
      total_exports: countPackageExports(installed),
    });
  }
  return out;
}
