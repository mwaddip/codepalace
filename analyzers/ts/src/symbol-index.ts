// analyzers/ts/src/symbol-index.ts
import { readFileSync, existsSync, statSync, readdirSync } from "node:fs";
import { join, relative } from "node:path";
import { parseImports } from "./imports.js";
import { resolveLocalSpecifier } from "./resolve.js";
import { classify } from "./classifier.js";

export interface SymbolIndex {
  canonicalToConsumers: Map<string, Set<string>>;
  canonicalToBytes: Map<string, number>;
  packageUsedSymbols: Map<string, Map<string, Set<string>>>;
  entryPoints: Set<string>;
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

  // Pass 1: register all exports with zero consumers and per-export byte share.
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

  // Pass 2: add importing room to each imported canonical's consumer set.
  for (const p of parsedAll) {
    const importerRoom = roomMap.get(p.file);
    if (!importerRoom) continue;
    for (const imp of p.imports) {
      if (imp.kind === "local") {
        const resolved = resolveLocalSpecifier(p.file, imp.specifier);
        if (!resolved) continue;
        for (const name of imp.names) {
          if (name === "*") continue;
          const c = canonical(rootPath, resolved, name);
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
