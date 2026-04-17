// analyzers/ts/src/types.ts
// v1 scene.json types. Mirrors §6.3 of the palace model design spec.

export type View = "source" | "shipped";
export type Ecosystem = "typescript" | "rust" | "python" | "go" | "mixed";
export type ProjectKind = "standalone" | "submodule" | "meta";

export interface Scene {
  version: "1.0";
  scale: Scale;
  project: ProjectInfo;
  root: HallwayNode | SuperHallwayNode;
  doors: DoorEdge[];
}

export interface Scale {
  bytes_per_voxel: number;
  min_voxels_per_item: number;
  room_height_voxels: number;
  walking_padding_voxels: number;
  min_room_bytes: number;
}

export interface ProjectInfo {
  name: string;
  ecosystem: Ecosystem;
  kind: ProjectKind;
  view: View;
}

export type Node = SuperHallwayNode | HallwayNode | SubHallwayNode | RoomNode;

export interface SuperHallwayNode {
  kind: "super-hallway";
  id: string;
  label: string;
  traits_hash_input: string;
  children: HallwayNode[];
}

export interface HallwayNode {
  kind: "hallway";
  id: string;
  label: string;
  traits_hash_input: string;
  children: (RoomNode | SubHallwayNode)[];
}

export interface SubHallwayNode {
  kind: "sub-hallway";
  id: string;
  label: string;
  traits_hash_input: string;
  children: RoomNode[];
}

export interface RoomNode {
  kind: "room";
  id: string;
  label: string;
  traits_hash_input: string;
  code_bytes: number;
  functions: FunctionEntry[];
  deps: DepEntry[];
  paintings: PaintingEntry[];
}

export interface FunctionEntry {
  id: string;
  canonical: string;
  bytes: number;
  called: boolean;
}

export interface DepEntry {
  id: string;
  label: string;
  bytes: number;
  sealed: boolean;
  used_exports: number | null;
  total_exports: number | null;
}

export type PaintingCategory =
  | "photo"
  | "icon-set"
  | "poster"
  | "scroll"
  | "plaque"
  | "tapestry"
  | "manuscript"
  | "generic";

export interface PaintingEntry {
  id: string;
  category: PaintingCategory;
  bytes: number;
  canonical?: string;
}

export interface DoorEdge {
  from: string;
  to: string;
  label: string;
}
