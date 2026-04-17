// analyzers/ts/src/scene.ts
import { basename, relative } from "node:path";
import { walk, type DirNode, type FileNode } from "./walker.js";
import { classify } from "./classifier.js";
import { detectDispatcher } from "./dispatcher.js";
import { shouldAbsorb } from "./threshold.js";
import { inspectDeps } from "./deps.js";
import { detectProjectKind } from "./submodules.js";
import { parseImports } from "./imports.js";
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

export function buildScene(rootPath: string, view: View, opts: BuildOptions): Scene {
  if (view !== "source") {
    throw new Error(`This frontend only supports view="source"; got "${view}"`);
  }
  const minRoomBytes = opts.minRoomBytes ?? 500;
  const tree = walk(rootPath);
  const deps = inspectDeps(rootPath);
  const kind = detectProjectKind(rootPath);

  const rootHallway = buildHallway(tree, rootPath, deps, minRoomBytes);

  return {
    version: "1.0",
    scale: {
      bytes_per_voxel: 100,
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
  minRoomBytes: number
): HallwayNode {
  const children: (RoomNode | SubHallwayNode)[] = [];
  for (const child of dir.children) {
    if (child.kind !== "dir") continue;
    children.push(...collectNodes(child, rootPath, sharedDeps, minRoomBytes));
  }
  return {
    kind: "hallway",
    id: relativeId(rootPath, dir.path),
    label: dir.name,
    traits_hash_input: dir.name,
    children,
  };
}

/**
 * Recursively classify a directory and its descendants into a flat list of
 * rooms and sub-hallways (§5.1: "each subdirectory is independently classified";
 * §6.2 example shows descendants flattened into root hallway children).
 *
 * - Dispatcher dirs emit one sub-hallway and stop recursing into subdirs.
 * - Non-dispatcher dirs may emit a room for their own loose code (§5.1 step 3)
 *   AND recurse into their subdirs to collect deeper rooms/sub-hallways.
 */
function collectNodes(
  dir: DirNode,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  minRoomBytes: number
): (RoomNode | SubHallwayNode)[] {
  const dispatcher = detectDispatcher(dir.path);
  if (dispatcher) {
    return [buildSubHallway(dir, dispatcher, rootPath, sharedDeps, minRoomBytes)];
  }

  const out: (RoomNode | SubHallwayNode)[] = [];

  const codeFiles = collectCodeFiles(dir);
  const codeBytes = codeFiles.reduce((s, f) => s + f.bytes, 0);
  const nonTrivial = codeFiles.filter((f) => f.bytes > 80).length;

  if (!shouldAbsorb({ codeBytes, nonTrivialFiles: nonTrivial, hasSubHallway: false }, minRoomBytes)) {
    out.push(buildRoom(dir, rootPath, sharedDeps));
  }

  for (const child of dir.children) {
    if (child.kind !== "dir") continue;
    out.push(...collectNodes(child, rootPath, sharedDeps, minRoomBytes));
  }

  return out;
}

function buildSubHallway(
  dir: DirNode,
  dispatcher: NonNullable<ReturnType<typeof detectDispatcher>>,
  rootPath: string,
  sharedDeps: ReturnType<typeof inspectDeps>,
  minRoomBytes: number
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
  sharedDeps: ReturnType<typeof inspectDeps>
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
  const usedDepNames = new Set<string>();
  const parsed = parseImports(codeFiles.map((f) => f.path));
  for (const p of parsed) {
    for (const imp of p.imports) {
      if (imp.kind !== "external") continue;
      const pkg = externalSpecifierToPackageName(imp.specifier);
      if (pkg) usedDepNames.add(pkg);
    }
    for (const name of p.exports) {
      functions.push({
        id: name,
        canonical: `${relativeId(rootPath, p.file)}::${name}`,
        bytes: Math.ceil(
          (codeFiles.find((f) => f.path === p.file)?.bytes ?? 0) /
            Math.max(1, p.exports.length)
        ),
        called: true,
      });
    }
  }
  const roomDeps = sharedDeps.filter((d) => usedDepNames.has(d.id));
  return {
    kind: "room",
    id: relativeId(rootPath, dir.path),
    label: dir.name,
    traits_hash_input: dir.name,
    code_bytes: codeFiles.reduce((s, f) => s + f.bytes, 0),
    functions,
    deps: roomDeps,
    paintings,
  };
}

/**
 * Map an external import specifier to the package name used as key in
 * package.json. Scoped packages keep `@scope/name`; unscoped keep the
 * first path segment. `node:*` and local paths return null.
 */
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
