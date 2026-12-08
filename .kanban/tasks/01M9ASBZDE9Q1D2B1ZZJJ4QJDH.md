---
assignees:
- claude-code
depends_on:
- 01M9ASC815NC2BN75KW8A7XMG0
- 01M9ASBVNXHZ2ADE5Q39YPD2YH
position_column: todo
position_ordinal: 8a80
title: 'Step 5 (HELD): tell ACPAgent and Multitool when the old code tools go'
---
HELD until the coordinator releases step 5. Part of ^qyba2gf.

At step 5 the host addresses only the one endpoint `sah` and the old direct tools go. This package's consumers of the old tools:
- FoundationModelsACPAgent `Sources/FoundationModelsACPAgent/Tools/ToolCatalog.swift` mounts `CodeContextTools.make(context:)` as the group `code_context` (`tools.code_context.<verb>`), and its skills templates use `codeContext`.
- FoundationModelsMultitool `Sources/FoundationModelsMultitool/MultiTool+ForgivingBindings.swift` names `listSymbol` and `searchSymbol`.

- [ ] Remove `code_search`, `code_navigation`, `code_index` from `CodeContextTools.make` once the generated `code` noun tool is mounted by the host.
- [ ] Send each consumer the list of the old op strings and their new GraphQL field or `code` tool op, before the removal lands on `main`. #cross-repo #tools