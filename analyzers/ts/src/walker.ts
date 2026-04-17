// analyzers/ts/src/walker.ts
import { readdirSync, statSync } from "node:fs";
import { join, basename } from "node:path";

export type DirNode = {
  kind: "dir";
  name: string;
  path: string;
  children: (DirNode | FileNode)[];
};
export type FileNode = {
  kind: "file";
  name: string;
  path: string;
  bytes: number;
};

const DEFAULT_IGNORE = new Set([
  "node_modules",
  ".git",
  ".svn",
  "dist",
  "build",
  ".godot",
  "target",
  "__pycache__",
]);

export interface WalkOptions {
  ignore?: Set<string>;
}

export function walk(root: string, opts: WalkOptions = {}): DirNode {
  const ignore = opts.ignore ?? DEFAULT_IGNORE;
  return walkDir(root, ignore);
}

function walkDir(path: string, ignore: Set<string>): DirNode {
  const entries = readdirSync(path, { withFileTypes: true })
    .filter((e) => !ignore.has(e.name))
    .sort((a, b) => a.name.localeCompare(b.name));
  const children: (DirNode | FileNode)[] = [];
  for (const e of entries) {
    const p = join(path, e.name);
    if (e.isDirectory()) {
      children.push(walkDir(p, ignore));
    } else if (e.isFile()) {
      const s = statSync(p);
      children.push({ kind: "file", name: e.name, path: p, bytes: s.size });
    }
  }
  return { kind: "dir", name: basename(path), path, children };
}
