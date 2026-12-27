# Coin cosmetics

Issue #137. Looks for the player: bought with coins, earned, or part of a Robux perk. Data: `src/shared/Cosmetics/Catalog.luau`.

## Decided by J-Rose (Dec 27, 2026)

- Style "Silly Roman": Roman things with a joke. Shop items only; the modes keep the [art bible](../art-bible.md).
- All 57 items in the catalog stay.
- Items show in the lobby and in rounds. They hide where they block the view or give a player away.
- Coins may be sold for Robux, so the best items are earned and have no coin price.

## Defaults, not confirmed

- Prices: Common 40, Uncommon 100, Rare 250, Epic 600. The six Legendary items are earned.
- Sources: `coins`, `earned`, `member` (membership, one a month), `robux` (Senator VIP set).
- Items are looks only. No item changes speed, size, hit boxes or collision.

## Rules for the code

- The server sets `Cosmetic_<Slot>` on the Player to an item id, or "" for none. An id that is not in the catalog
  shows nothing.
- Ids never change and are never reused: saves hold them.
- `image` is "" until the picture is uploaded.
- `big = true` marks a back item that covers much of the view.

## Where items hide (default)

| Mode | Hidden |
| --- | --- |
| Statue Hide | Hat, Back, Pet, Trail, Title |
| Maze Race, Medusa's Gaze | Pet, Trail, big Back |
| Naval Battle, Chariot Race, Ball Sumo, Mount Olympus Ball Roll | Pet, Trail, big Back |
| Gladiator Duels, Shield Wall | Pet, big Back |
| All other modes and the lobby | Nothing |

Knock-out effects and win poses never hide.

## How items are drawn

Each client draws the items of all players near it. The server only says who wears what and how a round goes.

- `GameLoop` sets the ReplicatedStorage attribute `RoundMode` to the module name while a round runs, else "". It sets
  the Player attribute `RoundState`: "in" at the start, "out" when knocked out or dead, "won" for a winner after
  the round, and nil when the next countdown starts. Test bots mirror these changes on their character models.
- `src/shared/Cosmetics/Rules.luau` (pure): `Rules.shows(item, mode)` from the table above.
- Read `ModelAssets.cosmetics_v01[item.id]` directly. Each entry has `mesh`, `texture`, `size` and `center`.
  The vector `center` runs from the anchor to the mesh middle. Anchor hats at the top of the head, backs at the
  middle of the torso's back face and pets at floor level. After applying the offset, turn the mesh half a turn
  about Y to undo the import rotation as Statue Hide does. Missing meshes draw nothing without an error.
  The set is empty until upload. Prop keys are `prop_duckling`, `prop_scroll`, `prop_coin`, `prop_pigeon`,
  `prop_pot`, `prop_thumb`, `prop_lyre`, `prop_horse`, `prop_couch`, `prop_grapes`, `prop_lectern`, `prop_stand`, `prop_trophy`.
- Hat: welded to the Head, scaled with head width / 1.2. Back: welded to the UpperTorso (Torso on R6), scaled with
  torso width / 2. Avatars keep their own accessories.
- Each frame, Hat and Back use the greater of their anchor's Transparency and LocalTransparencyModifier. Title hides while Head.Transparency >= 1.
- Pet: follows 4 studs behind and to the right, hops while it moves, snaps to the player past 40 studs. Not a physics
  object.
- All drawn parts have `Massless` on and `CanCollide`, `CanTouch` and `CanQuery` off. Trails cast no shadow. An item can never
  change a hit, a raycast or a jump.
- Limits: draw knock-outs within 350 studs of the camera and other effects within 150. Allow at most 20 trail pieces for each player and one knock-out effect for
  each player at a time. Remove everything when the player leaves, dies, or takes the item off.
- With a trail or knock-out equipped, cast down from the root to 1.5 studs below the feet, excluding the character
  and respecting CanCollide. Keep the feet orientation and use the hit height for the ground frame.
  Ignore everything under Workspace.Lobby.Colosseum.Floor.LavaPit for trail stamps and knock-out ground positions.
- Following trails stay at the feet. Other trails stamp only on ground hits. Each rose stamp drops two petals
  that lie flat by 0.4 s.
- Knock-outs play for 2.5 s at the last grounded frame while "in". Use the last feet frame if the player
  never touched ground that round. Clear both saved frames on leaving "in".
- Win pose: plays for 5 s around the winner after the round. It never moves or anchors the character.
- Title: a BillboardGui over the head, GothamBold, pale gold text with a dark outline, at most 60 studs away.

## Studio preview

In Studio Play, set the Workspace string attribute `CosmeticPreview` to comma-separated catalog IDs such as
`senator,rose_petals,stick_horse`. All players and test bots wear those items locally. The last valid ID per
slot wins. Other slots keep their equipped items. Clear or remove the attribute to restore normal equipment.
Published games ignore it. Normal visibility limits apply. Knockouts trigger on elimination and poses trigger
on a win. Changing a pose during the five seconds uses the remaining time.

All 57 items have drawing paths across seven slots. Until the mesh set is uploaded, try the title and petal
trail above. Mesh props, including the stick horse, stay invisible.
