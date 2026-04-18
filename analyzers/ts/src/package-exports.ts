// analyzers/ts/src/package-exports.ts
import { existsSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { Project } from "ts-morph";

interface PackageJsonEntry {
  main?: string;
  module?: string;
  exports?: Record<string, unknown> | string;
}

function resolveEntryFile(packageRoot: string, pkg: PackageJsonEntry): string | null {
  const candidates: string[] = [];
  if (pkg.module) candidates.push(pkg.module);
  if (pkg.main) candidates.push(pkg.main);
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
