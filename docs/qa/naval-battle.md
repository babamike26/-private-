# QA: Naval Battle

Setup: `tools\playtest.ps1 -Mode naval`. ForceGame = `NavalBattle`. Test copy: `test.rbxl`.
Answer each item: number + OK or NOT OK (+ note).

Test switches (ServerStorage attributes, Studio only), set with `-Attr Name=Value`:

| Attribute | Value | Effect |
| --- | --- | --- |
| `NavalTestRole` | `Marine` | The first player of each crew starts on the open deck with the sword. |
| `NavalTestRole` | `Overboard` | The first player starts in the water near the whirlpool (kraken test). |
| `NavalBots` | `false` | No crew bots. |
| `NavalBotSkill` | `Easy`, `Medium`, `Hard` | Aim of the bot gunners (default `Medium`). |

## Flood

1. Cameras turn toward the sluice gates; the chute water, waterfall, splash and mist appear top to bottom.
2. The sluice gates lift; the water surface rises smoothly (no sudden jump at the end); status bar shows "flooding N%".
3. The water stops at full height and does not spill over the arena wall.

## Ships and whirlpool

4. Two large galleys (Corcyra blue, Corinth red) spawn afloat and level, on opposite sides of the whirlpool; no
   parts float off.
5. The whirlpool is in the centre: a funnel in the water, foam rings that turn, mist. The sky darkens; lightning
   and thunder occur now and then.
5a. Before the ships move (about 7 s): the camera turns to the whirlpool, the water boils, the kraken rises out
    of the pit until its eyes are above the water, opens its beak, roars twice, then sinks back to its place.
6. After the countdown the two ships circle the whirlpool on a fixed track. They stay opposite each other, with
   the kraken between them, starboard guns toward each other.
7. No player is a helmsman. Nobody can sit at the wheel. Players start at the starboard cannons first.
8. Each ship has 6 cannons, 2 masts, a lower deck (hatch ladders), side ladders to the water.
9. (bots on) A bot stands at each cannon that no player took. The status bar shows the crew counts.

## Cannons

10. Seated at a cannon: the barrel and its carriage turn toward the mouse pointer, at a limited speed, inside a
    limited arc. The barrel also moves up and down.
11. The red landing marker shows where the shot goes. Click fires. The shot has a flash, smoke, a sound and recoil.
12. Reload: about 10 s, automatic. The deckhand figure swabs the bore, loads the charge, rams, loads the ball,
    rams, and the cannon runs out. The hint line counts down. The marker is grey until the cannon is loaded.
13. Nobody has to carry cannonballs.

## Damage

14. A cannonball breaks the hull plank that it hits. Wreckage flies off. The ball can continue into the ship.
15. A hole at the waterline or in the lower deck wall sprays water. The hull percentage on the ship label goes down.
16. Lower deck: hold F at a hole on your own ship to patch it. The leak stops.
17. Rails and deck planks break. A player can fall through a broken deck plank to the lower deck.
18. Three hits bring a mast down. The ship is slower after that.
19. A hit on a cannon wrecks that cannon.
20. A flooding ship rides lower and leans toward its holed side. At hull 0% it sinks.
21. A cannonball that hits a player throws the player, usually overboard.

## Swords

22. On foot each player holds a one-handed sword in the right hand. The left arm moves normally.
23. Click swings the sword (three cuts in turn). The blade lags behind the hand (it has weight).
24. A hit on an enemy shoves that enemy away. A faster swing shoves harder. No hit on your own crew.
25. The sword is put away at a seat (helm, cannon) and comes back when the player stands up.
26. Walking, jumping, climbing ladders and swimming still work with the sword out.

## Water and kraken

27. A player in the water is carried round and toward the centre. A warning text shows.
28. The player can swim against the current and climb a side ladder back aboard (own ship or enemy ship).
29. A player who reaches the pit is seized by a tentacle, lifted, dropped into the beak, crunched twice and is out.
30. The kraken body, eyes, beak and the moving tentacles are visible in the pit.
31. About 25 s into the battle, and at intervals after, a tentacle rises beside a ship (status bar warning), then
    strikes the deck: rails and deck planks break there and crew in the way are thrown.
32. A ship that goes close to the centre is struck often.

## End and cleanup

33. The round ends when one crew has nobody left, some seconds after a ship sinks, or at 4:00.
34. The winner is announced (bots cannot win).
35. The water drains smoothly; gates close; the cascade hides; the sky returns to normal.
36. After the round: `workspace.Arenas` is empty, all bots are gone, players are back in the lobby, no sword
    stays on a character.
37. Output (Claude checks the log): no errors from NavalBattle, Ship, Cannon, Combat, Sword, Whirlpool, Kraken,
    Bots or NavalCombatClient.
