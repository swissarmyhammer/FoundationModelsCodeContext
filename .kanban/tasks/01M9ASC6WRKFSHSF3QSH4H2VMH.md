---
assignees:
- claude-code
position_column: doing
position_ordinal: '80'
title: 'GATE: the coordinator releases step 3 for CodeContext'
---
A gate, not work. It stays in `doing` so that /finish does not pick it up, and the step 3 tasks depend on it. Move it to done only when the coordinator says step 3 is released for this package (it needs the Extras step 1 ids). Part of ^qyba2gf.