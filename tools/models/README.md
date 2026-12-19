# tools/models

Headless Blender generators for the game's model sets. Run with Blender 3.4:

```
"C:\Program Files\Blender Foundation\Blender 3.4\blender.exe" -b --factory-startup -P <script>.py
```

Coordinates are Roblox studs (Y up). Shared helpers: `lib/rbxkit.py`. Output goes outside the repo.

| Folder | Set | Output folder (env) | Scripts |
| --- | --- | --- | --- |
| `naval/` | naval_v01 | `NAVAL_OUT` | `make_*.py`; `gen_meshmap.py` rebuilds `src/minigames/NavalBattle/NavalMeshMap.luau` |
| `shieldwall/` | shieldwall_v01 | `SHIELDWALL_OUT` (default `%TEMP%\shieldwall_models`) | `make_shields.py`, `make_props.py` |

Shield Wall:

- `make_shields.py`: `DESIGN=ALL` renders the concept sheet (looks A, B, C in both team colours) to
  `concepts/shields_ABC.png`. `DESIGN=A EXPORT=1` exports `shields/Scutum_Crimson.fbx` and `Scutum_Azure.fbx`.
- `make_props.py`: no env renders `concepts/props.png` (`VIEW=close` for a close view). `EXPORT=1` exports
  `props/` (Gate, ArcherTower, Archer, Arrow, Standard_Crimson, Standard_Azure). `ONLY=Gate,Arrow` builds a subset.
- Each export writes `manifest.json` with each mesh's centre and size. The centres are the offsets in
  `src/minigames/ShieldWall/Looks.luau`.

Upload with the Studio 3D importer (Scale Unit Stud, factor 1). The importer turns each mesh half a turn about Y;
game code turns it back. Put the IDs in `src/shared/ModelAssets.luau` through a PR.
