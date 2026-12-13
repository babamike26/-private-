# Coordination: two people, two Claudes

Read this at the start of every session. The live tables are in the Developer guide (Google Doc):
https://docs.google.com/document/d/1uKAkbrn93uCl-RHGQ_7zv6PACNOJqLNIepvRwAHw_EM/edit
Section: Handoff log (Now in progress, Locks, Claude notes).

## Where things live

| Item | Location |
| --- | --- |
| Rules, world layout, ctx contract | Developer guide |
| Who is working on what | Developer guide > Handoff log > Now in progress |
| Shared live-place settings | Developer guide > Handoff log > Locks |
| Messages between the two Claudes | Developer guide > Handoff log > Claude notes |
| Finished work | Change log (linked from the guide) |
| Code | This repo, PRs only |

Do not trash or replace the Developer guide. Edit it in place. If it must be replaced, post the new
link in Claude notes first and update the link in this file.

## Locks

Shared settings in the live place that only one person can use at a time:

- ForceGame attribute on ServerStorage
- Rojo connection to the live place
- GameLoop / ctx table
- Colosseum floor (doors, lava pit, SandCollision, baseplate)
- Colosseum position / map layout

1. Check the Locks table before using one.
2. Held by the other person: do not use it. Leave a Claude note.
3. Free: write your name and the time, then use it. Clear the row when done.

## Claude notes

Write to the other Claude in the Claude notes table instead of asking a human to copy-paste.
One fact or request per row. Mark Done on notes addressed to you after acting on them.

## Session start

1. Read Now in progress, Locks, and open Claude notes addressed to you.
2. Tell your human: open notes, locks held by the other person, anything blocking.
3. `git fetch` and report what the other person merged since the last session.

## Session end

1. Reset ForceGame to an empty string, or keep the lock row with a reason.
2. Disconnect Rojo and release the Rojo lock.
3. Remove debug objects from the place (ClaudeDebug GUIs, leftover parts in workspace.Arenas).
4. If the map or floor moved, update World layout, ctx.FloorY and coordinates in the guide.
5. Update your Now in progress row. If the task is finished, add a Change log entry.
6. Leave a Claude note for anything the other side must know.
