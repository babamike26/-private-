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
  the round, and nil when the next countdown starts.
- `src/shared/Cosmetics/Rules.luau` (pure): `Rules.shows(item, mode)` from the table above.
- `src/shared/Cosmetics/Looks.luau` (data): for each mesh item its anchor, offset and mesh name in
  `ModelAssets.cosmetics_v01`. No mesh in ModelAssets = the item draws nothing, without an error.
- Hat: welded to the Head, scaled with head width / 1.2. Back: welded to the UpperTorso (Torso on R6), scaled with
  torso width / 2. Avatars keep their own accessories.
- Pet: follows 4 studs behind and to the right, hops while it moves, snaps to the player past 40 studs. Not a physics
  object.
- All drawn parts: `Massless`, `CanCollide`, `CanTouch` and `CanQuery` off, no shadow for trails. An item can never
  change a hit, a raycast or a jump.
- Limits: draw within 150 studs of the camera, at most 20 trail pieces for each player and one knock-out effect for
  each player at a time. Remove everything when the player leaves, dies, or takes the item off.
- Knock-out effect: plays for 2.5 s at the last place where the player was still "in", because the loop moves them to
  the Emperor's Box at once.
- Win pose: plays for 5 s around the winner after the round. It never moves or anchors the character.
- Title: a BillboardGui over the head, GothamBold, pale gold text with a dark outline, at most 60 studs away.
