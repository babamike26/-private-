# QA checklists

One file per mode. Claude puts the mode's checklist in the "ready to play" notice. The tester answers each
item with its number and OK or NOT OK (plus a short note for NOT OK), for example:

    1 OK, 2 OK, 3 NOT OK ship 2 floats above the water, 4 OK

Claude reads the Studio log (tools/playtest.ps1 -Action Logs) for the "Output" items; the tester does not copy
Output lines.

Rules:

1. Keep each item to one thing the tester can see or do. Say what "OK" looks like.
2. Number the items. Do not renumber old items in the middle of a test series; add new ones at the end.
3. Mark items that need 2 players with (2P) and items that need bots on or off with (bots on) / (bots off).
4. When a feature changes, update its checklist in the same pull request.
5. New mode: copy `_template.md` to `<mode-name>.md` and add the mode to `tools/playtest-modes.json`.

| Mode | File | ForceGame |
| --- | --- | --- |
| Naval Battle | naval-battle.md | NavalBattle |
| Gladiator Duels | gladiator-duels.md | GladiatorDuels |
| Arena crowd (not a mode) | arena-crowd.md | FallingTiles |
