// analyzers/ts/src/classifier.ts
import { extname } from "node:path";
import type { PaintingCategory } from "./types.js";

export type Classification =
  | { kind: "code" }
  | { kind: "painting"; category: PaintingCategory };

const CODE_EXT = new Set([".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs"]);
const PHOTO_EXT = new Set([".png", ".jpg", ".jpeg", ".webp", ".gif"]);
const ICON_EXT = new Set([".svg", ".ico"]);
const POSTER_EXT = new Set([".html", ".htm", ".tmpl", ".hbs", ".njk", ".ejs"]);
const SCROLL_EXT = new Set([".sql", ".graphql", ".proto"]);
const PLAQUE_EXT = new Set([".json", ".yaml", ".yml", ".toml"]);
const TAPESTRY_EXT = new Set([".md", ".rst", ".adoc"]);
const MANUSCRIPT_EXT = new Set([".po", ".mo"]);

export function classify(filename: string): Classification {
  const ext = extname(filename).toLowerCase();
  if (CODE_EXT.has(ext)) return { kind: "code" };
  if (PHOTO_EXT.has(ext)) return { kind: "painting", category: "photo" };
  if (ICON_EXT.has(ext)) return { kind: "painting", category: "icon-set" };
  if (POSTER_EXT.has(ext)) return { kind: "painting", category: "poster" };
  if (SCROLL_EXT.has(ext)) return { kind: "painting", category: "scroll" };
  if (PLAQUE_EXT.has(ext)) return { kind: "painting", category: "plaque" };
  if (TAPESTRY_EXT.has(ext)) return { kind: "painting", category: "tapestry" };
  if (MANUSCRIPT_EXT.has(ext)) return { kind: "painting", category: "manuscript" };
  return { kind: "painting", category: "generic" };
}
