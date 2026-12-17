# tools/models

Blender scripts that build the game's 3D models (agreed with ohBabamiki, Dec 16: the scripts are the source,
there are no .blend files). Run them headless with Blender 3.4+, one Blender process at a time:

    blender -b --factory-startup -P tools/models/naval/make_hull.py

- `lib/rbxkit.py`: shared helpers (Roblox-to-Blender axes, 1 unit = 1 stud FBX export, painted materials,
  texture bake, manifest JSON). Keep it the same as the factory copy (`roblox-assets/lib/rbxkit.py`).
- `naval/`: one script per Naval Battle model set (set `naval_v01`). Outputs go to `$NAVAL_OUT` (default
  `~/Documents/roblox-assets/naval/<set>`), never into the repo. Each set writes FBX files, `<Name>_color.png`
  textures, a manifest JSON and a preview PNG.
- `gen_meshmap.py`: regenerates `src/minigames/NavalBattle/NavalMeshMap.luau` from the manifests.

Environment variables (all optional): `NAVAL_OUT` (output folder), `SAMPLES` (preview render samples; use 8
for a quick test), `LOOK` (make_fittings: Roman, Greek, Pirate or Royal; make_masts: preview look),
`VARIANT`, `CURL_SIGN`, `PREVIEW_NAME` (make_kraken), `TGT`, `CAM`, `PREVIEW_NAME` (make_hull preview camera).

Order: `make_hull.py` first (it writes `ship/manifest_hull.json`), then `make_debris.py` and `make_masts.py`
before `gen_meshmap.py`. The other scripts are independent.

How a set gets into the game: export the FBX files, import them in Studio (Scale Unit Stud, factor 1) and
upload them as Open Use assets; the game loads each mesh by asset ID from `src/shared/ModelAssets.luau`
(keyed by set, then mesh name). Change the IDs through a normal pull request. Exports are also kept in the
shared Drive folder Inbox/<set>_vNN. If you change the geometry of a mesh that is already uploaded, upload it
again and update its ID and size in ModelAssets.

Claim a script in the Developer guide's Locks table before you edit someone else's script.
