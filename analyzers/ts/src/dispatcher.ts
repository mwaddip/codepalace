// analyzers/ts/src/dispatcher.ts
import { existsSync, readdirSync, statSync } from "node:fs";
import { join } from "node:path";
import { parseImports } from "./imports.js";

const INDEX_FILENAMES = ["index.ts", "index.tsx", "index.js", "index.mjs"];
const CONVENTIONAL_SUBDIRS = ["commands", "routes", "handlers", "actions"];
const MIN_DISPATCHED_IMPORTS = 2;

export interface DispatcherResult {
  indexFile: string;
  subdir: string;
  roomFiles: string[];
}

export function detectDispatcher(dir: string): DispatcherResult | null {
  const indexFile = INDEX_FILENAMES.map((n) => join(dir, n)).find((p) => existsSync(p));
  if (!indexFile) return null;

  const entries = readdirSync(dir).filter((e) => statSync(join(dir, e)).isDirectory());
  const conv = entries.filter((e) => CONVENTIONAL_SUBDIRS.includes(e));
  if (conv.length !== 1) return null;

  const subdir = join(dir, conv[0]!);
  const subFiles = readdirSync(subdir)
    .filter((f) => /\.(ts|tsx|js|jsx|mjs|cjs)$/.test(f))
    .map((f) => join(subdir, f));
  if (subFiles.length === 0) return null;

  const [parsed] = parseImports([indexFile]);
  if (!parsed) return null;
  const subdirName = conv[0]!;
  const dispatched = parsed.imports.filter(
    (i) => i.kind === "local" && i.specifier.includes(`/${subdirName}/`)
  );
  if (dispatched.length < MIN_DISPATCHED_IMPORTS) return null;

  return { indexFile, subdir, roomFiles: subFiles };
}
