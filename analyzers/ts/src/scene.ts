// analyzers/ts/src/scene.ts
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
 * Walk the directory tree once (mirroring collectNodes' room-id logic)
 * to produce file-path → room-id. Used as the roomMap input to the symbol
 * index pass.
 */
function buildRoomMap(
  dir: DirNode,
  rootPath: string,
  minRoomBytes: number
): Map<string, string> {
  const map = new Map<string, string>();

  function visitDir(d: DirNode): void {
    const dispatcher = detectDispatcher(d.path);
    if (dispatcher) {
      for (const c of d.children) {
        if (c.kind !== "dir") continue;
        if (c.path !== dispatcher.subdir) continue;
        for (const f of c.children) {
          if (f.kind !== "file") continue;
          if (classify(f.name).kind !== "code") continue;
          map.set(f.path, relativeId(rootPath, f.path));
        }
      }
      return;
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
    if (thisIsRoom) {
      const roomId = relativeId(rootPath, d.path);
      for (const f of ownCodeFiles) map.set(f.path, roomId);
    }

    for (const c of d.children) {
      if (c.kind !== "dir") continue;
      visitDir(c);
    }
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
      rooms.push(buildSingleFileRoom(f, rootPath, sharedDeps, symIndex));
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

// Like buildRoom but for dispatcher subrooms: one file = one room. Shares
// the same symbol-index plumbing so per-command rooms get their exports,
// shared utilities, and dep entries populated — not the empty placeholders
// the previous version emitted.
function buildSingleFileRoom(
  file: FileNode,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  symIndex: SymbolIndex
): RoomNode {
  const roomId = relativeId(rootPath, file.path);
  const parsed = parseImports([file.path]);
  const p = parsed[0];

  const functions: FunctionEntry[] = [];
  const seenCanonicals = new Set<string>();
  const usedDepNames = new Set<string>();

  for (const imp of p.imports) {
    if (imp.kind === "external") {
      const pkg = externalSpecifierToPackageName(imp.specifier);
      if (pkg) usedDepNames.add(pkg);
    }
  }

  for (const name of p.exports) {
    const c = `${relativeId(rootPath, p.file)}::${name}`;
    if (seenCanonicals.has(c)) continue;
    seenCanonicals.add(c);
    // Every export is assumed called: the analyzer can't see external
    // consumers of a library's public API. Re-exports through index files
    // also don't show up as internal importers. Marking all exports as
    // called avoids falsely tagging the entire public API as "abandoned"
    // (which made almost every uncalled-in-codebase function desaturate).
    // Real dead-code detection belongs to a future analyzer pass.
    functions.push({
      id: name,
      canonical: c,
      bytes: symIndex.canonicalToBytes.get(c) ?? 0,
      called: true,
    });
  }

  for (const imp of p.imports) {
    if (imp.kind !== "local") continue;
    for (const name of imp.names) {
      if (name === "*" || name === "default") continue;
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

  const roomDeps = sharedDeps
    .filter((d) => usedDepNames.has(d.id))
    .map((d) => ({
      ...d,
      used_exports: symIndex.packageUsedSymbols.get(roomId)?.get(d.id)?.size ?? null,
    }));

  const label = file.name.replace(/\.(ts|tsx|js|mjs|cjs)$/, "");
  return {
    kind: "room",
    id: roomId,
    label,
    traits_hash_input: label,
    code_bytes: file.bytes,
    functions,
    deps: roomDeps,
    paintings: [],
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

  // Native functions: this room's own exports.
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
      // Same rationale as buildRoom — every export is assumed called.
      functions.push({
        id: name,
        canonical: c,
        bytes: symIndex.canonicalToBytes.get(c) ?? 0,
        called: true,
      });
    }
  }

  // Imported functions: shared-utility duplication (§3.4/§5.6).
  // For every local import, find any canonical matching `<file>::<name>` whose
  // consumer set includes this room, and emit it as a FunctionEntry here too.
  for (const p of parsed) {
    for (const imp of p.imports) {
      if (imp.kind !== "local") continue;
      for (const name of imp.names) {
        if (name === "*" || name === "default") continue;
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

  // Per-room DepEntry: used_exports comes from the symbol index.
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
