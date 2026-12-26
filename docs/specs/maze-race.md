# Maze Race: spec

Issue #115. Items marked (J-Rose) were settled on Dec 25, 2026 (Pacific). The rest are defaults and can change after a playtest.

Everyone starts at one end of a maze and races to the exit. A wall of flesh chases them. Pickups debuff other racers.

## Files

`src/minigames/MazeRace/` with `init.luau` (round), `Maze.luau` (generator, pure), `Rules.luau` (wall, pickups, winners, pure),
`Looks.luau` (parts and themes); `src/client/MazeRaceClient.client.luau`; `tests/MazeRace/*.spec.luau`; `docs/qa/maze-race.md`;
one entry each in `src/shared/Net/Remotes.luau` and `tools/playtest-modes.json`; a CHANGELOG entry.
`Name = "Maze Race"`. Pure modules use no Roblox services. Do not touch GameLoop, ctx, BotKit, TestBots or the arena floor.

## 1. Maze: new every round, with large variety (J-Rose)

1. Grid of 20-stud cells centred on the arena, walls 3 thick and 24 tall. Racers run toward +Z. Row 1 is the start hall,
   open across its full width. The exit is a gate in the last row. All of it stays inside radius 208.
2. `Maze.generate(seed)` is deterministic. The server picks a new seed each round. The seed chooses:
   - size: 6 to 8 columns by 16 to 18 rows;
   - algorithm: recursive backtracker, Kruskal, Prim, or a backtracker/Prim mix;
   - loops: 20 to 60 percent of dead ends are opened;
   - 0 to 4 open rooms (2x2, 3x2 or 2x3 cells);
   - exit column;
   - 2 to 5 moving gates: a passage that shuts for 2 s, then opens for 4 s, only where another route exists. A gate
     waits to shut until no racer is inside it;
   - theme, one of 5: hedge garden, catacomb, white marble palace, sandstone ruins, bronze labyrinth. The theme sets wall and
     floor material, colour, trim and props (torches, vines, urns, columns). Props never narrow a passage below 10 studs.
3. Fairness, checked before use. Reject and try the next seed (up to 60 tries, then a fixed known-good seed) unless:
   - every cell can reach the exit with every gate closed;
   - the shortest route from the start hall is 22 to 46 cells;
   - a test racer who walks that route in 1.25 times the time it takes at 16 studs/s is never caught by the flesh wall.
4. Merge collinear wall cells into long parts. Target: under 600 parts for the maze.

## 2. Wall of flesh

1. Flat, across the full maze width, moving along +Z. Its front face starts 10 studs behind the start hall and
   waits 10 s after GO. The body is at most 8 studs deep, so it stays inside the arena wall.
2. Constant speed for the round: (exit Z - start Z) / (1.9 x shortest walking time at 16 studs/s), counted after the 10 s
   wait. Walls, props and pickups it
   passes are hidden, so it looks as if it eats the maze.
3. A racer behind its front face is out at once and goes to the Emperor's Box (J-Rose). No second chance.
4. Look (J-Rose): cartoon monster. Pink pulsing flesh, big rolling eyes that follow racers, chomping mouths, reaching arms.
   Creepy and funny. No blood, gore or realistic organs. Plain parts first; `Looks` can swap in meshes later.
5. The server owns its position (start time and speed). Clients draw it from those numbers every frame, with a low rumble and a
   small camera shake that grow as it gets near.

## 3. Pickups

1. Glowing urns, about one per 7 cells, never in the start hall or the last 2 rows. 70 percent are off the shortest route.
   Walk over one to take it. One held at a time. An urn does not come back.
2. Use: click, E, RT or a touch button. The server picks the target; the client sends no target.
3. "Ahead" means fewer route cells to the exit. The nearest racer ahead within 8 route cells is the target.
   Racers who are immune or already debuffed are skipped. No target: the item stays. Tar and mask need no target; the mask
   stays if no racer is in range.
4. Four items (J-Rose):
   - Lasso: pulls the racer ahead to a spot 6 studs behind the user, on the path the user just walked. A rope shows for 0.6 s.
     Never place anyone in a wall or within 8 studs of the flesh wall; if there is no such spot, use the user's own position.
   - Net: roots the target for 2 s.
   - Tar pot: leaves a puddle, 10 studs wide, for 12 s behind the user. Other racers in it move at half speed.
   - Medusa mask: other racers within 40 studs get a stone-grey blurred screen for 3 s. Never fully black.
5. After any debuff ends, that racer is immune to a new one for 4 s, shown by a soft glow. This also stops lasso chains.
6. The item is rolled when the urn is taken, by race place at that moment (percent):

   | Place | Lasso | Net | Tar pot | Medusa mask |
   | --- | --- | --- | --- | --- |
   | Front third | 10 | 15 | 45 | 30 |
   | Middle third | 25 | 25 | 25 | 25 |
   | Back third | 40 | 30 | 10 | 20 |

## 4. Round

1. Teleport everyone to the start hall in rows, held for 5 s ("The wall is hungry..."), then GO.
2. Winners (J-Rose): the first 3 to reach the exit. If the round started with 5 racers or fewer (players, not BotKit bots), only the first.
3. A racer who reaches the exit is safe and goes to the Emperor's Box. The round ends when all winner places are taken, when no player is
   left in the maze, or when the flesh wall reaches the exit. Do not end only because one racer is left: do not use
   `ctx.ShouldContinue`.
4. If all are caught, nobody wins.
5. BotKit bots fill up to 6 racers. They follow the maze route with random wrong turns, take and use pickups, can be targeted, never
   win and never use up a winner place. TestBots get the same route through `TestBots.setGoal`.
6. Status bar: place, racers left, and distance to the wall. On screen: held item and a small wall-distance meter.
7. Client: max zoom 14 during the round so nobody looks over the walls; restored at the end, on death and on teardown.
8. Restore walk speed, anchoring, camera, lighting and hidden floor props after every kind of ending, errors included.

## 5. Server authority

1. One remote, `MazeRace`. To server: `Use`, no arguments, gap 0.2, through `Remotes.gate`. To client: `State`, `Item`, `Rope`,
   `Debuff`, `Wall`, `Out`, `Clear`. On finish or elimination, `Out` releases racer controls, HUD, camera limits and effects. Death does the same locally. The wall keeps moving until round-end `Clear` or remote removal.
2. The server tracks each racer's last valid cell. A racer who appears more than 3 open steps away without a lasso is put back.
   Only a racer whose last valid cell is the exit cell can finish.
3. Use is refused when the sender is out, finished, rooted, holds nothing, or before GO.

## 6. Tests (Lune, no Studio)

- 500 seeds: each result passes the fairness checks, stays in bounds, and the same seed gives the same maze.
- Variety: across 200 seeds all 4 algorithms, all 5 themes and every size appear, and no two layouts are the same.
- Wall timing, target choice, lasso landing spot, immunity, item weights, winners for 1, 5, 6 and 20 racers.
- Cell tracking: a jump through a wall is refused; a lasso move is accepted.
