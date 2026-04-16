# codepalace

> Working title — `codeshed` and `clutterhouse` are also candidates. The metaphor argues for the latter; the joke argues for the former.

A spatial visualizer for code bloat. Each module is a **room**; function calls are **furniture**; external dependencies are **unopened moving boxes** stacked in the corner. WASM blobs are **sealed crates** you cannot see inside. You walk through the rooms and see, instead of read, where the weight lives.

Existing tools (`cargo bloat`, `webpack-bundle-analyzer`, treemaps, dependency graphs) give you an outside view of your code. CodePalace puts you inside.

**Status:** Idea phase. No code yet. See [CLAUDE.md](CLAUDE.md) for the vision, design directions, implementation thoughts, and the constraint that this project is not allowed to ship a WASM blob (because that would defeat its own point).
