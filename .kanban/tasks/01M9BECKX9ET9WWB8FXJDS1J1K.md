---
assignees:
- claude-code
comments:
- actor: claude-code
  id: 01m9cvv0rw1rxrq9mw7a7cphsn
  text: |-
    ### stuck — waits for the user (2026-12-09)
    Facts so far: the 117 `-Wc++17-extensions` warnings come from mlx-swift's `mlx-generated/metal/*.h` headers (complex.h, utils.h, atomic.h, sort.h, gated_delta_update.h, steel/attn/…). They appear only when a build compiles the Cmlx Metal shaders, which is a cold build of the dependency, for example a new remote copy. Warm builds print only the allowed "missing creator" warning. No source in this repo produces them.

    The decision is the user's, because a CLAUDE.md exception is a person's call:
    (a) record them in CLAUDE.md as an allowed upstream warning, like the "missing creator" one; or
    (b) remove them, through an mlx-swift or toolchain pin, or a build setting this repo can own. A package cannot pass `unsafeFlags` to a dependency's target, so the likely route is an upstream fix or a pin.
    Until then the lanes rerun a cold build warm and report both runs.
  timestamp: 2026-12-09T07:38:41.820732+00:00
- actor: claude-code
  id: 01m9e6j86kd3nrqt8kpw3pydem
  text: |-
    ### answered — a fix, not an exception
    - coordinator (2026-12-09), /tmp/sah-shared/NOTES-for-lanes.md note 40: the user's mlx fork `swissarmyhammer/mlx-swift` `stable` is now 6ba624b (was 42565652); a clean build prints only the allowed "missing creator ... mlx-swift_Cmlx.bundle" line. No CLAUDE.md exception.
    - next: `swift package update mlx-swift` (root and IntegrationTests), ONE cold build, count the warnings, close with the count. Runs after ^tw8zb5y (shared .build).
  timestamp: 2026-12-09T20:05:23.283094+00:00
- actor: claude-code
  id: 01m9egt9b8v00f3xeec8316x9p
  text: |-
    ### test — green (ready to close)
    - evidence: `swift package update mlx-swift` at the root and in IntegrationTests; both Package.resolved files (gitignored) now have mlx-swift 6ba624b30bf0f555660fb08c0e35912f38d9d485. FolderWatch 7239247 and FoundationModelsExtras d694dea did not move. mlx-swift-lm stays fe79df96 (note 40).
    - cold builds in a fresh clone (no .build; the Cmlx default.metallib was built in each):
      - `swift build --build-tests`: exit 0, 1 `warning:` line = the allowed "missing creator for mutated node ... mlx-swift_Cmlx.bundle/Contents/MacOS"; `-Wc++17-extensions`: 0; other warnings: 0.
      - `swift build --build-tests --package-path IntegrationTests`: exit 0, 1 `warning:` line = the allowed missing-creator line; `-Wc++17-extensions`: 0; other warnings: 0.
    - real repo on the new mlx-swift: `swift test` 1373 tests in 118 suites passed, 0 failures, 0 skips, only the allowed warning; `swift test --package-path IntegrationTests` (venv on PATH) 25 tests in 18 suites passed, 0 failures, 0 skips, only the allowed warning.
    - the 117 warnings are gone with the fork's stable 6ba624b. Decision was "fix, not exception": no CLAUDE.md change. Both subtasks ticked, #stuck is answered.
    - note for lanes: the first `swift package update mlx-swift` failed with "failed to unpack tree object ea664f98 ... Submodule 'Source/Cmlx/mlx' cannot checkout new HEAD" because the checkout's submodule repo (.build/checkouts/mlx-swift/.git/modules/submodules/mlx) did not have the fork's new mlx commit. `git --git-dir=<that dir> fetch origin` fixed it, and the update then passed. IntegrationTests needed the same fetch in its own checkout.
    - next: remove #stuck and close ^jds1j1k. Package.resolved changes are gitignored, nothing to commit.
  timestamp: 2026-12-09T23:04:32.360514+00:00
- actor: claude-code
  id: 01m9egtn80tmyhhz7z5qn5zjep
  text: |-
    ### closed — fixed upstream, no exception
    - mlx-swift `stable` 6ba624b in both Package.resolved (gitignored; no repo change). Cold build (fresh clone): `swift build --build-tests` 1 warning = the allowed missing-creator line, 0 `-Wc++17-extensions`, 0 other; IntegrationTests cold build the same. swift test 1373/118, IntegrationTests 25/18, 0 skipped.
    - No code or CLAUDE.md change, so there is nothing to review; done on the evidence above.
    - Note: the first `swift package update mlx-swift` failed ("Submodule 'Source/Cmlx/mlx' cannot checkout new HEAD"); `git --git-dir=.build/checkouts/mlx-swift/.git/modules/submodules/mlx fetch origin` fixed it (also in IntegrationTests).
  timestamp: 2026-12-09T23:04:44.544767+00:00
position_column: done
position_ordinal: ffac80
title: IntegrationTests remote build prints mlx-swift Metal -Wc++17-extensions warnings
---
Seen 2026-12-08 during ^bxvtgrd: `/tmp/sah-build-remote swift test --package-path IntegrationTests` exited 0 with 23 tests passed. It also printed 117 `warning: ... is a C++17 extension [-Wc++17-extensions]` lines. They come from `.build/checkouts/mlx-swift/Source/Cmlx/mlx-generated/metal/*.h` (complex.h, utils.h, atomic.h, sort.h, gated_delta_update.h, steel/attn/...) while the `.metal` shaders compile (build step ~[626/2017], a full Cmlx build on the remote). No project source produced them. The unit run (`swift test` at the root) printed only the allowed missing-creator warning.

CLAUDE.md allows only the mlx-swift_Cmlx "missing creator" warning, so these make a run red when Cmlx is rebuilt from scratch.

- [x] Find out why the remote IntegrationTests build recompiled the Cmlx Metal shaders, and whether every clean build prints these warnings.
- [x] Decide: remove them (a toolchain or mlx-swift pin, or a build setting this repo can own), or record them as an allowed upstream warning in CLAUDE.md as the missing-creator one is. A person decides the CLAUDE.md exception. #build-warning