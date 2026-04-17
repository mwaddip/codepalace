// analyzers/ts/src/analyze.ts
import { buildScene } from "./scene.js";
import { validateScene } from "./validator.js";
import type { Scene, View, Ecosystem } from "./types.js";

export interface AnalyzeOptions {
  ecosystem: Ecosystem;
  minRoomBytes?: number;
}

export function analyze(root: string, view: View, opts: AnalyzeOptions): Scene {
  if (view !== "source") {
    throw new Error(`analyzer-ts supports view="source" only; got "${view}"`);
  }
  const scene = buildScene(root, view, opts);
  const errors = validateScene(scene);
  if (errors.length > 0) {
    throw new Error(`scene failed validation:\n${errors.join("\n")}`);
  }
  return scene;
}
