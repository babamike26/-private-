# QA: Shield Wall

Setup: `tools\playtest.ps1 -Mode shieldwall`. ForceGame = `ShieldWall`. Test copy: `test-shieldwall.rbxl`.
Answer each item: number + OK or NOT OK (+ note).

## Start

1. Round starts after the intermission and the status bar shows "Shield Wall | Step on a glowing slot!".
2. Two lanes on the arena floor (red and blue edges), each with a stone gate and an archer deck at the +X end.
3. Players appear behind their formation. Test players lock into slots by themselves. Legionary bots fill the
   remaining slots within a few seconds.
4. Walk onto a gold slot: you snap into it, the slot turns team colour, a shield appears, and the hint shows
   "Q = FRONT  E = OVERHEAD". The other team's slots do not take you.

## Play

5. After 6 s the formations march toward the gates. A formation with an empty slot moves slower.
6. About 6 s later the first volley: a red "ARROWS AHEAD! FRONT [Q]" or blue "ARROWS ABOVE! OVERHEAD [E]" banner
   with a shrinking bar. Arrows fly from the archer deck (front) or from the sky (overhead).
7. Press the matching key before the bar empties: your shield moves (front or over your head) and you are not hit.
8. Press the wrong key, or none: "HIT! Stunned", small camera shake, shield lowered for 3 s, and the whole
   formation stops for 1.5 s.
9. A key pressed before the banner does not count. Keys do nothing while stunned.
10. Warnings get shorter as the leading formation nears its gate (2.5 s at the start, 1.2 s at the gate).
11. Never three volleys in a row from the same direction.
12. Mobile: Front and Up touch buttons appear after you lock in. Controller: L1 front, R1 overhead.
13. Bots sometimes raise late or wrong near the end; they do not block every volley.

## End and cleanup

14. First formation through its gate wins: its human players get the win. At 120 s, the formation further along
    wins; within 1% it is a tie and both teams' players win. Bots never appear as winners.
15. After the round: players can move again and are back in the lobby; `workspace.Arenas.ShieldWall` and
    `ReplicatedStorage.ShieldWall` are gone; no bot models are left.
16. Reset your character during the round: your slot turns gold again and the formation slows; no errors.
17. Output (Claude checks the log): no errors from ShieldWall or ShieldWallClient.
