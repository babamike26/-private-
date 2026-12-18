# Testing and Studio gotchas

Local test copies and the playtest setup: [playtest.md](../playtest.md). Never test in the live place.

## Manual test in Studio

- In edit mode, set ForceGame to the mode and read the attribute back.
- Play. The status bar shows the mode's name after the 15 s countdown.
- Stop with Shift+F5, clear ForceGame, check that `workspace.Arenas` is empty, then Ctrl+S.
- Two players: Test tab > Clients and Servers > 2 players.

## Gotchas

- Command bar: Ctrl+Enter runs multi-line code; Enter only adds a line. Destroy or CurrentCamera calls show
  "Dangerous Command Detected": click Continue.
- A click that misses the command bar lands in the 3D view; Ctrl+A then selects the whole world.
- CSG unions with holes keep a solid collision hull at Default fidelity. Use plain parts for collision, or
  PreciseConvexDecomposition and test with raycasts.
- Union sizes are rotated bounding boxes: measure surfaces with a raycast.
- Undo after command bar scripts can be partial. Use Version History and "Open local copy" to copy parts back.
- `Players:CreateHumanoidModelFromDescription` does not work in edit mode.
- SurfaceGui text caps at ~100 px: lower PixelsPerStud for big signs.
- StreamingEnabled is on: models that must always exist on clients use ModelStreamingMode = Persistent.
- Download a Copy of the live place triggers a Team Create save.
- Studio has no publish event, so PlaytestGuard cannot block a Publish while ForceGame is set.

## Performance

About 14,000 parts in the world, plus up to ~550 during Lava Rising. Keep new decoration low-detail, reuse
templates, and check on a phone before publishing. Meshes: about 20,000 triangles per model.

## Later (from the checklist)

Saving coins and wins (DataStores), a coin shop, economy balance, a vote-to-kick button, publishing with
`MIN_PLAYERS` = 2.
