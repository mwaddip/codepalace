// analyzers/ts/tests/validator.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { validateScene } from "../src/validator.js";
import type { Scene } from "../src/types.js";

function minimalValid(): Scene {
  return {
    version: "1.0",
    scale: {
      bytes_per_voxel: 5000,
      min_voxels_per_item: 1,
      room_height_voxels: 24,
      walking_padding_voxels: 2,
      min_room_bytes: 500,
    },
    project: { name: "p", ecosystem: "typescript", kind: "standalone", view: "source" },
    root: {
      kind: "hallway",
      id: "p",
      label: "p",
      traits_hash_input: "p",
      children: [
        {
          kind: "room",
          id: "p/r",
          label: "r",
          traits_hash_input: "r",
          code_bytes: 1000,
          functions: [],
          deps: [],
          paintings: [],
        },
      ],
    },
    doors: [],
  };
}

test("validateScene accepts a minimal valid scene", () => {
  const errors = validateScene(minimalValid());
  assert.deepEqual(errors, []);
});

test("validateScene rejects missing project.view", () => {
  const s = minimalValid() as unknown as Record<string, any>;
  delete s.project.view;
  const errors = validateScene(s as Scene);
  assert.ok(errors.some((e) => e.includes("project.view")));
});

test("validateScene rejects duplicate ids", () => {
  const s = minimalValid();
  if (s.root.kind === "hallway") {
    s.root.children.push({ ...(s.root.children[0] as any) });
  }
  const errors = validateScene(s);
  assert.ok(errors.some((e) => e.includes("duplicate id")));
});

test("validateScene rejects unknown door targets", () => {
  const s = minimalValid();
  s.doors.push({ from: "p/r", to: "p/missing", label: "?" });
  const errors = validateScene(s);
  assert.ok(errors.some((e) => e.includes("door") && e.includes("p/missing")));
});
