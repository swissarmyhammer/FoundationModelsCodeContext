---
assignees:
- claude-code
position_column: todo
position_ordinal: 8c80
title: IntegrationTests remote build prints mlx-swift Metal -Wc++17-extensions warnings
---
Seen 2026-12-08 during ^bxvtgrd: `/tmp/sah-build-remote swift test --package-path IntegrationTests` exited 0 with 23 tests passed. It also printed 117 `warning: ... is a C++17 extension [-Wc++17-extensions]` lines. They come from `.build/checkouts/mlx-swift/Source/Cmlx/mlx-generated/metal/*.h` (complex.h, utils.h, atomic.h, sort.h, gated_delta_update.h, steel/attn/...) while the `.metal` shaders compile (build step ~[626/2017], a full Cmlx build on the remote). No project source produced them. The unit run (`swift test` at the root) printed only the allowed missing-creator warning.

CLAUDE.md allows only the mlx-swift_Cmlx "missing creator" warning, so these make a run red when Cmlx is rebuilt from scratch.

- [ ] Find out why the remote IntegrationTests build recompiled the Cmlx Metal shaders, and whether every clean build prints these warnings.
- [ ] Decide: remove them (a toolchain or mlx-swift pin, or a build setting this repo can own), or record them as an allowed upstream warning in CLAUDE.md as the missing-creator one is. A person decides the CLAUDE.md exception.