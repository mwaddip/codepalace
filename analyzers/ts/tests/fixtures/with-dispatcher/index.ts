import { alpha } from "./commands/alpha.js";
import { beta } from "./commands/beta.js";
import { gamma } from "./commands/gamma.js";
export function main(arg: string) {
  if (arg === "a") return alpha();
  if (arg === "b") return beta();
  if (arg === "c") return gamma();
}
