// analyzers/ts/src/resolve.ts
import { existsSync, statSync } from "node:fs";
import { dirname, resolve } from "node:path";

const EXTENSIONS = [".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs"];

// Compiled-output extensions that often appear in TS source imports but
// point at a TS source file on disk.
const COMPILED_EXTS = [".js", ".jsx", ".mjs", ".cjs"];

/**
 * Resolve a local import specifier (relative path) to an absolute file path,
 * trying common TS/JS extensions and directory index fallback. Handles the
 * common TS convention where imports write `.js` but the file on disk is
 * `.ts` (or `.tsx`).
 *
 * Returns null for external specifiers or when nothing resolves.
 */
export function resolveLocalSpecifier(fromFile: string, specifier: string): string | null {
  if (!specifier.startsWith(".") && !specifier.startsWith("/")) return null;

  const fromDir = dirname(fromFile);
  const base = resolve(fromDir, specifier);

  if (existsSync(base) && statSync(base).isFile()) return base;

  for (const ext of EXTENSIONS) {
    const candidate = base + ext;
    if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
  }

  // Strip compiled-output extension and retry with source extensions.
  for (const compiled of COMPILED_EXTS) {
    if (!specifier.endsWith(compiled)) continue;
    const stem = specifier.slice(0, -compiled.length);
    const stemBase = resolve(fromDir, stem);
    for (const ext of EXTENSIONS) {
      const candidate = stemBase + ext;
      if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
    }
    break;
  }

  if (existsSync(base) && statSync(base).isDirectory()) {
    for (const ext of EXTENSIONS) {
      const candidate = resolve(base, "index" + ext);
      if (existsSync(candidate) && statSync(candidate).isFile()) return candidate;
    }
  }

  return null;
}
