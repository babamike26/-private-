# Maze Race QA

Run `tools\playtest.ps1 -Mode mazerace` on `test-mazerace.rbxl` with ForceGame set to MazeRace. Record pass or fail, racer count and device for each step.

1. Play solo and repeat with TestBots and multiple clients. Check BotKit fills to six. Watch TestBots aim two cells ahead on straight runs and turn at corners. Verify bots take and use urns and can be targeted.
2. Repeat across five themes. Count maze parts (target below 600), check build stalls, clear passages at least 10 studs wide, hidden floor props and reachable exit. Time gates shut for 2 seconds and open for 4. Stand inside to delay closing.
3. Check the 5-second hold, GO and 10-second wait. Compare both clients at the start and exit. The wall starts 10 studs behind the hall, moves toward +Z and consumes scenery. Check pulsing pink skin, tracking eyes, chomps, reaching arms, increasing rumble and subtle shake. Crossing behind the face immediately sends a racer to the Box.
4. Check place, remaining count, wall distance and meter. Try zooming beyond 14. Take one urn, walk over another, then use click, E, RT and the touch button separately. Check one use per press, no urn respawn, no use while rooted and item retained without a valid target.
5. Check nearest eligible target up to eight route cells ahead. Watch a 0.6-second rope and safe lasso landing 6 studs back around a corner. Check the net holds for 2 seconds. Walk through a 10-stud tar patch for half speed, owner exempt, gone after 12 seconds. Compare mask at 39 and 41 studs for 3 seconds of grey blur with visibility. Check 4 seconds of immunity glow after each effect.
6. Try a jump across more than three open steps and an invalid exit. Check correction and no reward. Verify one winner with 1 or 5 players and three with 6 or 20. Bots take no slots. Check the last racer can continue, all caught means no winner, and wall arrival ends play.
7. Finish, die, disconnect, remove the remote and force an interrupted round during a debuff. Check original zoom, camera, Lighting, controls, speed, anchoring and floor props return. Verify no leftover HUD, sounds, maze, bots or effects next round.
