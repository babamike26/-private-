# Maze Race: spec

Issue #115, round version issue #125. Items marked (J-Rose) were settled on Dec 25, 2026 (Pacific). The rest are defaults and can change after a playtest.

Everyone races through a round maze that fills the arena (J-Rose). They start at the outer edge and race to the exit in the
centre. A ring of flesh closes in behind them from all sides. Pickups debuff other racers.

## Files

`src/minigames/MazeRace/` with `init.luau` (round), `Maze.luau` (generator, pure), `Rules.luau` (wall, pickups, winners, pure),
`Looks.luau` (parts and themes); `src/client/MazeRaceClient.client.luau`; `tests/MazeRace/*.spec.luau`; `docs/qa/maze-race.md`;
one entry each in `src/shared/Net/Remotes.luau` and `tools/playtest-modes.json`; a CHANGELOG entry.
`Name = "Maze Race"`. Pure modules use no Roblox services. Do not touch GameLoop, ctx, BotKit, TestBots or the arena floor.

## 1. Maze: new every round, with large variety (J-Rose)

1. Round (polar) maze centred on the world origin, outer radius 208, so it fills the arena floor. Angles use `math.atan2(z, x)`.
   The centre room, radius 28, is the exit. Around it lie 8, 9 or 10 rings of equal width (22.5, 20 or 18 studs). Walls are
   3 thick and 24 tall.
2. Cells per ring: 8 in the first ring. Each next ring keeps the count or doubles it. It doubles when a cell would be longer
   than 32 studs on its inner arc. A cell links to its two neighbours in the ring, to one cell inward, and to one or two
   cells outward.
3. `Maze.generate(seed)` is deterministic. The server picks a new seed each round. The seed chooses:
   - ring count: 8, 9 or 10;
   - algorithm: recursive backtracker, Kruskal, Prim, or a backtracker/Prim mix;
   - loops: 20 to 60 percent of dead ends are opened;
   - 0 to 4 open rooms: 2 or 3 neighbour cells in a ring, joined with the cells outward of them;
   - 1 to 3 doors from the first ring into the centre room;
   - 2 to 5 moving gates: a passage that shuts for 2 s, then opens for 4 s, only where another route exists. A gate
     waits to shut until no racer is inside it;
   - the start spots (rule 5);
   - theme, one of 5: hedge garden, catacomb, white marble palace, sandstone ruins, bronze labyrinth. The theme sets wall and
     floor material, colour, trim and props (torches, vines, urns, columns). Props never narrow a passage below 10 studs.
4. Route length is in studs, measured along the path a racer walks: along the arc at the middle of the ring, and through the
   middle of an opening between rings. Shortest routes come from Dijkstra from the centre room, not from counting cells.
5. Start spots are cells of the outermost ring whose shortest routes differ by at most 8 percent, so every start is fair.
   There are at least 5 spots and they lie in at least 3 quarters of the circle. Use the
   largest set that fits; on a tie, the one with the longest routes. Racers are spread evenly over its spots.
6. Fairness, checked before use. Reject and try again (up to 200 tries, then a fixed known-good seed). The round seed
   picks ring count, algorithm and theme once and every try keeps them, so rejects do not make all rounds alike. A maze passes when:
   - every cell can reach the exit with every gate closed;
   - the start spots of rule 5 exist, and their shortest routes are 380 to 900 studs;
   - from every start spot, a test racer who walks the route in 1.25 times the time it takes at 16 studs/s is never caught.
7. Curved walls are straight parts, at most 8 degrees each, and at most 0.5 studs off the true arc. Neighbour parts meet with
   no gap and no flicker. Radial walls are merged along their length. The floor is one flat disc. Target: under 1,000 parts.
   Build in small batches so the server does not stall.
8. A tall soft beam of light stands in the centre room, visible above the walls from everywhere, so racers know which way to go.

## 2. Wall of flesh

1. A closed ring around the maze that shrinks toward the centre. Its inner face starts at radius 210, 2 studs outside the
   maze, and waits 10 s after GO. The body is 8 studs deep, so at the start it fills the space up to the arena wall. The outer
   wall of the maze is solid but fully transparent, so the flesh is in view from the start.
2. Constant speed for the round: (210 - 28) / (1.9 x the longest start-spot route at 16 studs/s), counted after the 10 s wait. The
   ring stops at the centre room. Walls, props, urns and floor decoration it passes are hidden, so it looks as if it eats the
   maze.
3. A racer whose distance from the centre is more than the radius of the inner face is out at once and goes to the Emperor's Box (J-Rose). No second chance.
4. Look (J-Rose): cartoon monster. Pink pulsing flesh, big rolling eyes that follow racers, chomping mouths, reaching arms.
   Creepy and funny. No blood, gore or realistic organs. Plain parts first; `Looks` can swap in meshes later.
5. Ring look: 64 body pieces with uneven pink lumps close the circle at every radius, and 24 faces sit at equal angles. When
   faces would be closer than 18 studs, every second one is hidden, and so on. At most 560 parts. Pieces within 120 studs of the
   camera move every frame, the others 10 times per second.
6. The server owns its position (start time and speed). Clients draw it from those numbers every frame, with a low rumble and a
   small camera shake that grow as it gets near.

## 3. Pickups

1. Glowing urns, about one per 7 cells, never in a start spot or in the 2 rings next to the centre. 70 percent are off the
   shortest routes of all start spots.
   Walk over one to take it. One held at a time. An urn does not come back.
2. Use: click, E, RT or a touch button. The server picks the target; the client sends no target.
3. "Ahead" means a shorter route to the exit. Net and Lasso target the nearest eligible racer ahead by route distance, within 160 route studs and 80 studs in a straight line on X/Z.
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

1. Teleport everyone to the start spots, facing the centre, held for 5 s ("The wall is hungry..."), then GO.
2. Winners (J-Rose): the first 3 to reach the exit. If the round started with 5 racers or fewer (players, not BotKit bots), only the first.
3. A racer who reaches the exit is safe and goes to the Emperor's Box. The round ends when all winner places are taken, when no player is
   left in the maze, or when the flesh wall reaches the exit. Do not end only because one racer is left: do not use
   `ctx.ShouldContinue`.
4. If all are caught, nobody wins.
5. BotKit bots fill up to 6 racers. They follow the maze route through the middle of each opening, with random wrong turns, take and use pickups, can be targeted, never
   win and never use up a winner place. TestBots get the same route through `TestBots.setGoal`.
6. Status bar: place, racers left, and distance to the wall. On screen: held item and a small wall-distance meter.
7. Client: max zoom 14 during the round so nobody looks over the walls. The camera starts behind the racer,
   facing the centre, and is kept at least 5 studs inside the ring when the flesh is close, but never pushed
   past the racer's head. The racer's own character is hidden on that client while the camera is that close. All restored at the end, on death and on teardown.
8. Restore walk speed, anchoring, camera, lighting and hidden floor props after every kind of ending, errors included.

## 5. Server authority

1. One remote, `MazeRace`. To server: `Use`, no arguments, gap 0.2, through `Remotes.gate`. To client: `State`, `Item`, `Rope`,
   `Debuff`, `Wall`, `Out`, `Clear`. On finish or elimination, `Out` releases racer controls, HUD, camera limits and effects. Death does the same locally. The wall keeps moving until round-end `Clear` or remote removal.
2. The server tracks each racer's last valid cell. A racer who appears more than 3 open steps away without a lasso is put back.
   Only a racer whose last valid cell is the centre room can finish.
3. Use is refused when the sender is out, finished, rooted, holds nothing, or before GO.

## 6. Tests (Lune, no Studio)

- Wall parts against the graph, 300 seeds, by geometry only: a wall lies between two neighbour cells exactly when they have no link,
  every door to the centre is open, and no wall part leaves a gap a racer could pass.
- 500 seeds: each result passes the fairness checks, stays in bounds, and the same seed gives the same maze.
- Variety: across 200 seeds all 4 algorithms, all 5 themes and every ring count appear, and no two layouts are the same.
- Wall timing, target choice, lasso landing spot, immunity, item weights, winners for 1, 5, 6 and 20 racers.
- Cell tracking: a jump through a wall is refused; a lasso move is accepted.
