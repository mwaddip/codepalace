// analyzers/ts/src/hash.ts
import { createHash } from "node:crypto";

/** Returns 16 hex chars (first 8 bytes) of SHA-256 of the input. */
export function traitsHash(input: string): string {
  return createHash("sha256").update(input, "utf8").digest("hex").slice(0, 16);
}

/** Returns 8 integer slot values (each 0–15) from the hash. */
export function traitSlots(input: string): number[] {
  const h = traitsHash(input);
  const slots: number[] = [];
  for (let i = 0; i < 8; i++) {
    const hex = h[i * 2];
    if (hex === undefined) throw new Error("unreachable");
    slots.push(parseInt(hex, 16));
  }
  return slots;
}
