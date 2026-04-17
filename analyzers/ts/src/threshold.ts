// analyzers/ts/src/threshold.ts
export interface DirMetrics {
  codeBytes: number;
  nonTrivialFiles: number;
  hasSubHallway: boolean;
}

/** Returns true iff the directory should be absorbed into its parent. */
export function shouldAbsorb(metrics: DirMetrics, minRoomBytes: number): boolean {
  if (metrics.hasSubHallway) return false;
  if (metrics.codeBytes >= minRoomBytes) return false;
  if (metrics.nonTrivialFiles >= 2) return false;
  return true;
}
