---
assignees:
- claude-code
position_column: doing
position_ordinal: '8180'
title: 'GATE: the coordinator releases step 5 for CodeContext'
---
A gate, not work. It stays in `doing` so that /finish does not pick it up, and the step 5 task depends on it. Move it to done only when the coordinator says step 5 is released (the host and the app move to the one endpoint `sah`). Part of ^qyba2gf.