# QA: Naval Battle

Setup: `tools\playtest.ps1 -Mode naval`. ForceGame = `NavalBattle`. Test copy: `test.rbxl`.
Answer each item: number + OK or NOT OK (+ note).

Test switches (ServerStorage attributes, Studio only), set with `-Attr Name=Value`:

| Attribute | Value | Effect |
| --- | --- | --- |
| `NavalTestRole` | `Marine` | The first player of each crew starts on the open deck as a deckhand (no cannon). |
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
7. No player is a helmsman. Nobody can sit at the wheel. Players start at the cannons first; a player without a
   cannon starts on the port side of the deck as a deckhand.
8. Each ship has 3 cannons, all on the starboard side (toward the kraken). The port side has a full rail and no
   cannons. Each ship has 2 masts, a tall lower deck (hatch ladders) and side ladders to the water.
9. (bots on) A bot stands at each cannon that no player took. The status bar shows the crew counts.

## Cannons

10. Seated at a cannon: the barrel and its carriage turn toward the mouse pointer, at a limited speed, inside a
    limited arc. The barrel also moves up and down.
11. A faint, see-through arc shows the path of the shot from the muzzle to the red landing marker. Click fires.
    The shot has a flash, smoke, a sound and recoil.
12. Reload: about 10 s. There is no stand-in figure. The player's own character leaves the seat, walks to the
    muzzle (swab), the powder keg, the muzzle (charge, ram), the shot rack, the muzzle (ball, ram), then sits down
    again at the loaded cannon. The ramrod, charge and ball move with the character. The hint line counts down.
12a. A player who walks away during the reload gives up the cannon. The reload still ends; the bot returns.
12b. A bot gunner's figure walks the same drill at its cannon.
13. Nobody has to carry cannonballs. The arc and the marker are grey until the cannon is loaded.
13a. After a shot the red marker stays where you aimed and fades over 3 s. A hit shows "HIT!" (or "MAST HIT!",
     "CANNON WRECKED!", "MAN OVERBOARD!") in the middle of the screen with a sound, only for the shooter.

## Damage

14. A cannonball breaks the hull plank that it hits. Wreckage flies off. The ball can continue into the ship.
14a. Each hit on wood shows sparks, wood chips, flying splinters, and smoke and dust that stay for about 2 s.
15. A hole at the waterline or in the lower deck wall sprays water. The hull percentage on the ship label goes down.
16. Lower deck: hold F at a hole on your own ship to patch it. The leak stops. The lower deck has a planked
    floor, lanterns and 12 studs of headroom. A waterline hole shows at floor level; other holes are higher on
    the wall.
17. Rails and deck planks break. A player can fall through a broken deck plank to the lower deck.
18. Three hits bring a mast down. The ship is slower after that.
19. A hit on a cannon wrecks that cannon.
20. A flooding ship rides lower and leans toward its holed side. At hull 0% it sinks.
21. A cannonball that hits a player throws the player, usually overboard.
22. Broken planks and a fallen mast float as wreckage, lying flat on the water, and drift with the current.
    Flying wreckage passes through players. A large piece becomes solid only after it lands, and you can stand
    on it. A fallen mast topples, then lies on the water (it does not stand up again).
23. Models: the ships show the Blender meshes (hull planks with weathered paint, masts, broken plank shapes).
    Needs meshes the test account may load (Open Use or the same owner); without them the ships keep plain parts.
24. Sounds: cannon boom, wood hits and breaks, splashes, kraken roar and bite, thunder. Looped waves play during
    the battle; a whirlpool roar gets louder near the centre. No music.
25. Camera shake: cannon fire, hits, kraken attacks and thunder shake the camera, more when closer.

## Water and kraken

27. A player in the water is carried round and toward the centre. A warning text shows.
28. The player can swim against the current and climb a side ladder back aboard.
29. A player who reaches the pit is seized by a tentacle, lifted, dropped into the beak, crunched twice and is out.
30. The kraken has a hooked beak of two curved mandibles (amber at the root, black at the tip, like a squid's
    beak), a ring of fleshy lobes round it, a brow over each eye and dark blotches on the head. The tentacles
    are smooth: no visible steps or gaps at the joints.
31. About 25 s into the battle, and at intervals after, a tentacle rises beside a ship (status bar warning), then
    strikes the deck: rails and deck planks break there and crew in the way are thrown.
32. (Not applicable on the fixed track.)

## End and cleanup

33. The round ends when one crew has nobody left, some seconds after a ship sinks, or at 4:00.
34. The winner is announced (bots cannot win).
35. The water drains smoothly; gates close; the cascade hides; the sky returns to normal.
36. After the round: `workspace.Arenas` is empty, all bots are gone, players are back in the lobby.
37. Output (Claude checks the log): no errors from NavalBattle, Ship, Cannon, Combat, Whirlpool, Kraken,
    Bots, NavalCombatClient, NavalAssets or Flotsam; no `[NavalSound] could not load` and no
    `[NavalAssets] ... failed` lines (the `[NavalAssets] naval_v01: N meshes ready` line shows the count).
