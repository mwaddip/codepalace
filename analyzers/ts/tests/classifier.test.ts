// analyzers/ts/tests/classifier.test.ts
import { test } from "node:test";
import assert from "node:assert/strict";
import { classify } from "../src/classifier.js";

test("ts, tsx, js, jsx, mjs, cjs are code", () => {
  for (const f of ["a.ts", "a.tsx", "a.js", "a.jsx", "a.mjs", "a.cjs"]) {
    assert.deepEqual(classify(f), { kind: "code" });
  }
});

test("png/jpg/webp/gif → photo", () => {
  for (const f of ["img.png", "img.jpg", "img.jpeg", "img.webp", "img.gif"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "photo" });
  }
});

test("svg/ico → icon-set", () => {
  assert.deepEqual(classify("icon.svg"), { kind: "painting", category: "icon-set" });
  assert.deepEqual(classify("icon.ico"), { kind: "painting", category: "icon-set" });
});

test("html/tmpl/hbs → poster", () => {
  for (const f of ["page.html", "view.tmpl", "x.hbs"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "poster" });
  }
});

test("sql/graphql/proto → scroll", () => {
  for (const f of ["x.sql", "schema.graphql", "m.proto"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "scroll" });
  }
});

test("json/yaml/yml/toml → plaque", () => {
  for (const f of ["package.json", "config.yaml", "c.yml", "Cargo.toml"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "plaque" });
  }
});

test("md/rst/adoc → tapestry", () => {
  for (const f of ["README.md", "x.rst", "y.adoc"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "tapestry" });
  }
});

test("po/mo → manuscript", () => {
  for (const f of ["de.po", "en.mo"]) {
    assert.deepEqual(classify(f), { kind: "painting", category: "manuscript" });
  }
});

test("unknown extensions → generic painting", () => {
  assert.deepEqual(classify("mystery.xyz"), { kind: "painting", category: "generic" });
  assert.deepEqual(classify("noext"), { kind: "painting", category: "generic" });
});
