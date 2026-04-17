#!/usr/bin/env -S node --import tsx
// analyzers/ts/src/cli.ts
import { analyze } from "./analyze.js";

const [, , root, ...rest] = process.argv;
if (!root) {
  console.error("usage: codepalace-analyze-ts <codebase-root> [--min-room-bytes N]");
  process.exit(2);
}

let minRoomBytes = 500;
for (let i = 0; i < rest.length; i++) {
  if (rest[i] === "--min-room-bytes") {
    const v = rest[i + 1];
    if (v) minRoomBytes = parseInt(v, 10);
  }
}

const scene = analyze(root, "source", { ecosystem: "typescript", minRoomBytes });
process.stdout.write(JSON.stringify(scene, null, 2) + "\n");
