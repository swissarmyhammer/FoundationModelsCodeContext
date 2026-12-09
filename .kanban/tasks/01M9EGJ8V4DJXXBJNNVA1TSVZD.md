---
assignees:
- claude-code
position_column: todo
position_ordinal: '9080'
title: A model's startLanguageServers never installs a missing server; only a person's start or the host's session start installs (and autoInstall is required)
---
Split from ^y95cqq7 so it does not wait for the Extras window (it needs no new Extras API). Coordinator's corrected ruling (2026-12-09), row 12 of /tmp/sah-shared/model-change-table.md: an install from the network (npm -g, brew, pipx, go) is the grant of a capability.

- [ ] Thread the caller kind from the doors: `CodeContextGraph.execute/subscribe(..., viewer:)` today ignore the viewer (`viewer _`) and make an empty `CodeContextGraphContext()`. Carry "a person (viewer) calls" into the context and on to the `start lsp` operation / `LspSupervisor` start. A call with no viewer (a model run, root or child) is a model.
- [ ] A model's start NEVER installs: for each missing server (daemon state `.notFound`, LSP/LspSupervisor.swift:315) it answers the server by name, with a correction: a person can install it, or it installs at the next session start when the person's `autoInstall` setting is on. Installed but stopped servers start as today.
- [ ] An install happens only (a) at the session's start by the host under the person's `autoInstall` setting (the CodeContext start the host makes), or (b) when a PERSON (viewer) runs start and the setting is on.
- [ ] Remove the safety defaults: `LspAutoInstall.init(isEnabled:)` (LSP/ServerInstaller.swift:180) gets no default; `autoInstall:` has no default on CodeContext.init (CodeContext.swift:266, :1499), CodeContextManager.init (:155, :512), LspSupervisor.init (:165, :695). The host states it from the person's setting (ACPAgent already passes `settings.autoInstall`, Tools/CodeContextLease.swift:254). A named break for ACPAgent: send it the lines.
- [ ] Tests: a model's start with a missing server calls the installer 0 times and names the server in its answer; a person's start installs when the setting is on, and not when it is off; the host's session start under the setting installs as today.
- [ ] Full run, review, merge, ids to the coordinator and foundationmodelsacpagent-76. #cross-repo #security