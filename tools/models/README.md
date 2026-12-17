# tools/models

Blender scripts that build the game's 3D models (agreed with ohBabamiki, Dec 16: the scripts are the source,
there are no .blend files). Run them headless with Blender 3.4+:

    blender -b --factory-startup -P tools/models/naval/make_hull.py

- `lib/rbxkit.py`: shared helpers (Roblox-to-Blender axes, 1 unit = 1 stud FBX export, painted materials,
  texture bake, manifest JSON).
- `naval/`: one script per Naval Battle model set. Outputs go to `$NAVAL_OUT` (default
  `~/Documents/roblox-assets/naval/<set>`), never into the repo. Each set writes FBX files, `<Name>_color.png`
  textures, a manifest JSON and a preview PNG.
- `gen_meshmap.py`: regenerates `src/minigames/NavalBattle/NavalMeshMap.luau` from the manifests.

Exports go to the shared Drive folder Inbox/<set>_vNN; only ohBabamiki imports them into
ServerStorage.Assets (see the Developer guide). Claim a script in the Developer guide's Locks table before
editing it.
