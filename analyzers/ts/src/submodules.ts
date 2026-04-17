// analyzers/ts/src/submodules.ts
import { existsSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import type { ProjectKind } from "./types.js";

const ECOSYSTEM_MANIFESTS = ["package.json", "Cargo.toml", "pyproject.toml", "go.mod"];

function isEcosystemRoot(dir: string): boolean {
  return ECOSYSTEM_MANIFESTS.some((m) => existsSync(join(dir, m)));
}

function hasGitModules(dir: string): boolean {
  return existsSync(join(dir, ".gitmodules"));
}

function hasSubEcosystems(dir: string): boolean {
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    if (!e.isDirectory()) continue;
    if (e.name.startsWith(".") || e.name === "node_modules") continue;
    if (isEcosystemRoot(join(dir, e.name))) return true;
  }
  return false;
}

export function detectProjectKind(dir: string): ProjectKind {
  if (hasGitModules(dir) && hasSubEcosystems(dir)) return "meta";
  const parent = dirname(dir);
  if (parent !== dir && isEcosystemRoot(parent)) return "submodule";
  return "standalone";
}
