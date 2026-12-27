# Coin cosmetics

Issue #137. Items that players buy with coins or earn. Data: `src/shared/Cosmetics/Catalog.luau`.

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
| Statue Hide | Hat, Back, Pet, Trail |
| Maze Race, Medusa's Gaze | Pet, Trail, big Back |
| Naval Battle, Chariot Race, Ball Sumo, Mount Olympus Ball Roll | Pet, Trail, big Back |
| Gladiator Duels, Shield Wall | Pet, big Back |
| All other modes and the lobby | Nothing |

Knock-out effects, win poses and titles do not hide, except a title in Statue Hide.
