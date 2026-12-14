# QA: <Mode name>

Setup: `tools\playtest.ps1 -Mode <mode>`. ForceGame = `<ModuleName>`. Test copy: `<test copy>.rbxl`.
Answer each item: number + OK or NOT OK (+ note).

## Start

1. Round starts after the intermission and the status bar shows the mode name.
2. Players are moved to the start positions; nobody falls through the floor.

## Play

3. <one item per feature: what to do, what OK looks like>

## End and cleanup

4. A winner is announced (or "no winner" when that is expected).
5. After the round: `workspace.Arenas` is empty, the floor and pit doors are back, players are back in the lobby.
6. Output (Claude checks the log): no errors from the mode's scripts.
