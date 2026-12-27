# Minor errors

This weekly roundup tracks minor errors. Shared bugs go in [GitHub issues labelled known-issue](https://github.com/babamike26/-private-/issues?q=is%3Aissue+label%3Aknown-issue). [#47](https://github.com/babamike26/-private-/issues/47) covers the PlayerModule warning.

## Patterns

| Pattern | Root cause | Errors | Fix | State |
| --- | --- | --- | --- | --- |
| P1 | Old code predates review-grade, which checks only changed files. | 2 | Format files and join repeated branches. | Part fixed |
| P2 | playtest.ps1 line 300 converts JSON true to "True". build-test-copy.luau recognizes only "true". | 1 | Normalize the boolean string. | Open |
| P3 | Test copies keep Studio-only scripts from the old base map. | 1 | Refresh the base map scripts. | Open |
| P4 | Possible Selene library gap (guess). | 1 | Verify the library definition. | Open |
| P5 | CreatorId is a group ID in a group game. | 1 | Owner rule only for a user-owned game. | Fixed (#143, PR #144) |
| P6 | Shop panel layout was not sized around the top strip and sideways phones (guess). | 1 | Adjust the layout. | Open |

## Open errors

| Found | What | Where | Found by | Pattern |
| --- | --- | --- | --- | --- |
| 2026-12-27 | StyLua fails | GameLoop.server and TestBots (core files, left out of PR #145) | PR #133 check | P1 |
| 2026-12-27 | TestBots does not start from the modes file | playtest.ps1 | PR #133 Studio test | P2 |
| 2026-12-27 | TopBoards show no bots | base-map.rbxl | PR #133 Studio test | P3 |
| 2026-12-27 | "Vector3.yAxis has no field Cross" | OlympusBallClient, BurningVillage, OlympusRoll | PR #133 check | P4 |
| 2026-12-27 | Shop: the dark shade misses the top strip, the panel covers part of the round status text, and the preview is small on a phone held sideways | src/client/ShopView.luau | PR #140 Studio test | P6 |

## Closed errors

| Found | What | Where | Found by | Pattern | Closed |
| --- | --- | --- | --- | --- | --- |
| 2026-12-27 | StyLua fails on 13 files | AdminClient, BuildBattleClient, CameraFocusClient, FlagWaver, LavaFX, MedusaClient, FallingTiles, GladiatorGauntlet, MedusaGaze, OlympusRoll, PlagueTouch, RaceToTheEnd, SharkPlatform | PR #133 check | P1 | 2026-12-27 (PR #145) |
| 2026-12-27 | Repeated if branches | BuildBattleClient, FallingTiles | PR #133 check | P1 | 2026-12-27 (PR #145) |
| 2026-12-27 | isAdmin owner rule compares a group ID to a user ID | AdminServer | Shop work | P5 | 2026-12-27 (PR #144) |
