// analyzers/ts/src/validator.ts
import type { Scene, Node } from "./types.js";

const VALID_VIEWS = ["source", "shipped"];
const VALID_ECOSYSTEMS = ["typescript", "rust", "python", "go", "mixed"];
const VALID_KINDS = ["standalone", "submodule", "meta"];

export function validateScene(scene: Scene): string[] {
  const errors: string[] = [];

  if (scene.version !== "1.0") errors.push(`version must be "1.0"`);

  if (!scene.project) {
    errors.push("project is required");
  } else {
    if (!VALID_VIEWS.includes(scene.project.view))
      errors.push(`project.view must be "source" or "shipped"`);
    if (!VALID_ECOSYSTEMS.includes(scene.project.ecosystem))
      errors.push(`project.ecosystem invalid`);
    if (!VALID_KINDS.includes(scene.project.kind))
      errors.push(`project.kind invalid`);
  }

  if (!scene.root) {
    errors.push("root is required");
    return errors;
  }

  const ids = new Set<string>();
  const roomIds = new Set<string>();
  function visit(node: Node, parentKind: Node["kind"] | null): void {
    if (ids.has(node.id)) errors.push(`duplicate id: ${node.id}`);
    ids.add(node.id);
    if (!node.traits_hash_input) errors.push(`${node.id}: traits_hash_input required`);

    if (node.kind === "room") {
      roomIds.add(node.id);
    } else if (node.kind === "super-hallway") {
      for (const child of node.children) {
        if (child.kind !== "hallway")
          errors.push(`super-hallway ${node.id} may only contain hallways`);
        visit(child, node.kind);
      }
    } else if (node.kind === "hallway" || node.kind === "sub-hallway") {
      for (const child of node.children) visit(child, node.kind);
    }
  }
  visit(scene.root, null);

  for (const d of scene.doors) {
    if (!roomIds.has(d.from)) errors.push(`door from unknown room: ${d.from}`);
    if (!roomIds.has(d.to)) errors.push(`door to unknown room: ${d.to}`);
  }
  return errors;
}
