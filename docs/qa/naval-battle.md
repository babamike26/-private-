# QA: Naval Battle

Setup: `tools\playtest.ps1 -Mode naval`. ForceGame = `NavalBattle`. Test copy: `test.rbxl`.
Answer each item: number + OK or NOT OK (+ note).

## Flood

1. Cameras turn toward the sluice gates; the chute water, waterfall, splash and mist appear top to bottom.
2. The sluice gates lift; the water surface rises smoothly (no sudden jump at the end); status bar shows "flooding N%".
3. The water stops at full height and does not spill over the arena wall.

## Ships and crew

4. All 4 ships spawn afloat and level; no parts float off or clip into the hull.
5. Each player gets a role (helmsman, gunner or loader) and is placed at that station.
6. (bots on) Empty roles are filled by bots; the status bar shows the crew counts.
7. Ship look: wooden galley, fleet-colour stripe and sail bands, one carved ornament per fleet (Corcyra fan, Corinth stern
   curl, Athens owl, Sparta shields).

## Combat

8. Helmsman: the ship turns and moves with the steering keys.
9. Gunner: click aims the cannon within its arc; a loaded cannon fires; a hit does hull damage and throws players.
10. Loader: hold F at the crate to take a ball, hold F at an empty cannon to load it.
11. Gunner with no loaders: R self-loads in about 5 s.
12. Spear: a hit gives knockback, no ship damage, 3 s cooldown, no friendly fire.
13. A ladder can be climbed by hand from the water.
14. A ship sinks after enough cannon hits.
15. (bots on) No ship sinks in the first 30 s; first sinks about 45 to 50 s into the battle.

## End and cleanup

16. A winning ship is announced (bot-only ships cannot win).
17. The water drains smoothly; gates close; the cascade hides.
18. After the round: `workspace.Arenas` is empty, all bots are gone, players are back in the lobby.
19. Output (Claude checks the log): no errors from NavalBattle, Ship, Combat, Bots or NavalCombatClient.
