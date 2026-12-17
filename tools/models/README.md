# tools/models

Blender scripts that build the game's 3D models (agreed with ohBabamiki, Dec 16: the scripts are the source,
there are no .blend files). Run them headless with Blender 3.4+, one Blender process at a time:

    blender -b --factory-startup -P tools/models/naval/make_hull.py

- `lib/rbxkit.py`: shared helpers (Roblox-to-Blender axes, 1 unit = 1 stud FBX export, painted materials,
  texture bake, manifest JSON). Same code as the factory copy (`roblox-assets/lib/rbxkit.py`); keep them in step.
- `naval/`: one script per part of the Naval Battle model set `naval_v01`. Outputs go under `$NAVAL_OUT`
  (default `~/Documents/roblox-assets/naval`), never into the repo: `ship/` (hull, masts and sails),
  `ship/debris/`, `ship/fittings/` (`ship/fittings_<Look>/` for other looks), `ship/looks/`, `cannon/`, `crew/`
  and `kraken/` (concept variants go to `kraken/concepts/<VARIANT>/`). Each writes FBX files,
  `<Name>_color.png` textures, a manifest JSON and a preview PNG.
- `gen_meshmap.py`: regenerates `src/minigames/NavalBattle/NavalMeshMap.luau` from the manifests:

      python tools/models/gen_meshmap.py <NAVAL_OUT folder>
      stylua src/minigames/NavalBattle/NavalMeshMap.luau

  It needs `make_hull.py`, `make_debris.py` and `make_masts.py` to have run into that folder. With unchanged
  scripts the result is the same as the file in main.

Environment variables (all optional): `NAVAL_OUT` (output folder), `SAMPLES` (preview render samples; use 8
for a quick test), `WEAR` (painted wear and grime in rbxkit; default 1, 0 = clean), `LOOK` (make_fittings:
Roman, Greek, Pirate or Royal; make_masts: preview look), `VARIANT`, `CURL_SIGN`, `PREVIEW_NAME` (make_kraken), `TGT`, `CAM`, `PREVIEW_NAME` (make_hull preview camera).

How a set gets into the game: export the FBX files, import them in Studio (Scale Unit Stud, factor 1) and
upload them as Open Use assets; the game loads each mesh by asset ID from `src/shared/ModelAssets.luau`
(keyed by set, then mesh name). Change the IDs through a normal pull request. Exports are also kept in the
shared Drive folder Inbox/<set>_vNN. If you change the geometry of a mesh that is already uploaded, upload it
again and update its ID and size in ModelAssets.

Claim a script in the Developer guide's Locks table before you edit someone else's script.
