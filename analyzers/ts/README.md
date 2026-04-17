# @codepalace/analyzer-ts

TypeScript source-view analyzer for CodePalace. Reads a TypeScript codebase and emits a v1 `scene.json` per `docs/superpowers/specs/2026-04-17-codepalace-palace-model-design.md`.

## Install

```bash
cd analyzers/ts
npm install
```

## Run

```bash
npm run analyze -- /path/to/codebase > scene.json
```

## Test

```bash
npm test
```

End-to-end tests against `blockhost-engine-cardano` run only if `BLOCKHOST_CARDANO_PATH` points at that codebase (default: `/home/mwaddip/projects/blockhost/blockhost-engine-cardano`).
