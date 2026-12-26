# Maze Race: spec

Issue #115, round version #125, filling flesh #129. Items marked (J-Rose) were settled on Dec 25 and 26, 2026 (Pacific). The rest are defaults and can change after a playtest.

Everyone races through a round maze that fills the arena (J-Rose). They start together at one side and race to the exit on the
far side. The flesh starts behind them and fills the maze gradually (J-Rose). It does not close in as a ring: J-Rose rejected that,
"Yours is like a battle royale circle". Pickups debuff other racers.

## Files

`src/minigames/MazeRace/` with `init.luau` (round), `Maze.luau` (generator, pure), `Rules.luau` (wall, pickups, winners, pure),
`Looks.luau` (parts and themes); `src/client/MazeRaceClient.client.luau`; `tests/MazeRace/*.spec.luau`; `docs/qa/maze-race.md`;
one entry each in `src/shared/Net/Remotes.luau` and `tools/playtest-modes.json`; a CHANGELOG entry.
`Name = "Maze Race"`. Pure modules use no Roblox services. Do not touch GameLoop, ctx, BotKit, TestBots or the arena floor.

## 1. Maze: new every round, with large variety (J-Rose)

1. Round (polar) maze centred on the world origin, outer radius 208, so it fills the arena floor. Angles use `math.atan2(z, x)`.
   The centre room, radius 28, is an open crossroad. Around it lie 8, 9 or 10 rings of equal width (22.5, 20 or 18 studs). Walls are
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
   - where the start room lies (rule 5);
   - theme, one of 5: hedge garden, catacomb, white marble palace, sandstone ruins, bronze labyrinth. The theme sets wall and
     floor material, colour, trim and props (torches, vines, urns, columns). Props never narrow a passage below 10 studs.
4. Route length is in studs, measured along the path a racer walks: along the arc at the middle of the ring, and through the
   middle of an opening between rings. Shortest routes come from Dijkstra from the exit, not from counting cells.
5. Start and exit:
   - The start room is 4 neighbour cells of the outermost ring with no walls between them. It has 2 or 3 openings into the maze.
     Its middle is at least 20 degrees away from the arena gates (0, 180 and 270 degrees).
   - All racers start in the start room, side by side in rows, facing the centre.
   - The exit is 2 joined cells of the outermost ring, with their middle within 30 degrees of the point opposite the start room.
     The maze picks that spot at random. The exit has 1 or 2 openings.
6. Fairness, checked before use. Reject and try again (up to 200 tries, then a fixed known-good seed). The round seed
   picks ring count, algorithm and theme once and every try keeps them, so rejects do not make all rounds alike. A maze passes when:
   - every cell can reach the exit with every gate closed;
   - the shortest route from the start room to the exit, with every gate closed, is 550 to 950 studs;
   - a test racer who walks that route in 1.25 times the time it takes at 16 studs/s is never caught, also when the flesh
     goes through the gates.
7. Curved walls are straight parts, at most 8 degrees each, and at most 0.5 studs off the true arc. Neighbour parts meet with
   no gap and no flicker. Radial walls are merged along their length. The floor is one flat disc. Target: under 1,000 parts.
   Build in small batches so the server does not stall.
8. A tall soft beam of light stands in the exit, visible above the walls from everywhere, so racers know which way to go.

## 2. Wall of flesh

1. It starts behind the racers, in the space between the start room and the arena wall. The outer wall of the start room is solid
   but fully transparent, so racers see the flesh from the start. It waits 10 s after GO. Then it pours into the start room and from
   there through the corridors: along every path, around corners, into every dead end, through the centre room, up to the exit.
   Behind its front all the space between the walls is flesh, up to just under the wall tops. The walls stay.
2. Flow, a pure module that server and client share (`src/shared/MazeRace/Flow.luau`), no Roblox services:
   - Each cell has an entry side and a start and an end distance. The start room cells fill from their outer side, all at once,
     from distance 0. Any other cell starts to fill when the first of its open neighbours is full, from the side of that
     neighbour. Its length is the ring width when the flesh comes from another ring, the arc at the middle of the ring when
     it comes from the side, and the diameter for the centre room, which a flat front crosses.
   - The flesh treats every gate as open. A gate goes away when the flesh reaches it, and not on top of a racer.
   - `fill(cell, distance)` gives 0 to 1. `inside(x, z, distance)` tells if a point is in the flesh, by the exact front in that
     cell. `gap(x, z, distance)` gives the studs along the flow from the front to a point.
3. Speed: constant for the round. It reaches the exit in 1.9 times the shortest route at 16 studs/s, counted after the 10 s wait.
   The distance at a time t is a plain formula, so the client needs only the start time and the speed.
   A racer inside the flesh is out at once and goes to the Emperor's Box (J-Rose). No second chance. A wrong turn can trap a racer: that is meant.
4. Look (J-Rose): cartoon monster. Pink pulsing flesh, big rolling eyes that follow racers, chomping mouths, reaching arms.
   Creepy and funny. No blood, gore or realistic organs. Plain parts first; `Looks` can swap in meshes later.
5. Client look: the filled part of a cell is made of box parts of at most 8 degrees each, 23.5 studs high, that grow with the front.
   They stay inside the walls (they may enter a wall by half its thickness, never the next corridor). At most 600 body parts
   when the whole maze is full, all with no collision and no query. Parts of full cells do not move any more.
   Every moving front has uneven pink lumps. The 10 fronts nearest to the camera each carry one face (eyes, mouth, arms), scaled to
   the corridor width, looking the way the flesh moves. Faces come from a pool. A front within 120 studs of the camera moves every frame, the
   others 10 times per second. From the stands and from above, the pink spreads through the maze.
6. The server owns the start time, the speed and who is caught. Low rumble and a small camera shake grow as the front gets near.
   Urns and tar that the flesh covers go away.
## 3. Pickups

1. Glowing urns, about one per 7 cells, never in the start room, the exit or the centre room. 70 percent are off the
   shortest route.
   Walk over one to take it. One held at a time. An urn does not come back.
2. Use: click, E, RT or a touch button. The server picks the target; the client sends no target.
3. "Ahead" means a shorter route to the exit. Net and Lasso target the nearest eligible racer ahead by route distance, within 160 route studs and 80 studs in a straight line on X/Z.
   Racers who are immune or already debuffed are skipped. No target: the item stays. Tar and mask need no target; the mask
   stays if no racer is in range.
4. Four items (J-Rose):
   - Lasso: pulls the racer ahead to a spot 6 studs behind the user, on the path the user just walked. A rope shows for 0.6 s.
     Never place anyone in a wall or where the flesh comes within 1.5 s; if there is no such spot, use the user's own position.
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

1. Teleport everyone to the start room, facing the centre, held for 5 s ("The wall is hungry..."), then GO.
2. Winners (J-Rose): the first 3 to reach the exit. If the round started with 5 racers or fewer (players, not BotKit bots), only the first.
3. A racer who reaches the exit is safe and goes to the Emperor's Box. The round ends when all winner places are taken, when no player is
   left in the maze, or when the flesh reaches the exit cells. Do not end only because one racer is left: do not use
   `ctx.ShouldContinue`.
4. If all are caught, nobody wins.
5. BotKit bots fill up to 6 racers. They follow the maze route through the middle of each opening, with random wrong turns, take and use pickups, can be targeted, never
   win and never use up a winner place. TestBots get the same route through `TestBots.setGoal`.
6. Status bar: place, racers left, and distance to the wall. On screen: held item and a small wall-distance meter.
7. Client: max zoom 14 during the round so nobody looks over the walls. The camera starts behind the racer, facing the centre. It never
   goes into the flesh: on the line from the head to the camera it stops 1 stud before the first point inside the flesh. Its
   aim does not change and looking back stays free. The racer's own character is hidden on that client while the camera is within
   4 studs of the head for that reason. All restored at the end, on death and on teardown.
8. Restore walk speed, anchoring, camera, lighting and hidden floor props after every kind of ending, errors included.

## 5. Server authority

1. One remote, `MazeRace`. To server: `Use`, no arguments, gap 0.2, through `Remotes.gate`. To client: `State`, `Item`, `Rope`,
   `Debuff`, `Wall`, `Out`, `Clear`. On finish or elimination, `Out` releases racer controls, HUD, camera limits and effects. Death does the same locally. The wall keeps moving until round-end `Clear` or remote removal.
2. The server tracks each racer's last valid cell. A racer who appears more than 3 open steps away without a lasso is put back.
   Only a racer whose last valid cell is an exit cell can finish.
3. Use is refused when the sender is out, finished, rooted, holds nothing, or before GO.

## 6. Tests (Lune, no Studio)

- Wall parts against the graph, 300 seeds, by geometry only: a wall lies between two neighbour cells exactly when they have no link,
  the start room and the exit are open inside, and no wall part leaves a gap a racer could pass.
- 500 seeds: each result passes the fairness checks, stays in bounds, and the same seed gives the same maze.
- Variety: across 200 seeds all 4 algorithms, all 5 themes and every ring count appear, and no two layouts are the same.
- Flow, 200 seeds: every cell fills once, a cell never fills before a neighbour is full, no cell starts late, `inside` agrees with
  `fill` on a grid of points, the front reaches the exit at the planned time, and full body boxes never reach into the next corridor.
- Flow timing, target choice, lasso landing spot, immunity, item weights, winners for 1, 5, 6 and 20 racers.
- Cell tracking: a jump through a wall is refused; a lasso move is accepted.
