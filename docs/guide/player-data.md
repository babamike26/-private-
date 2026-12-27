# Player data

GameLoop starts ServerScriptService.PlayerData once. Use addCoins(player, n), spendCoins(player, n) (returns a boolean) and addWin(player). Treat get(player) as read-only. It returns nil outside a player session. isLoaded is true while the session owns the lock or runs without a store. spendCoins returns false for unloaded players. Rewards earned during loading are added to the loaded totals. Wins and Coins under leaderstats mirror the profile. Table bots use their own stats.

Shop data stays at version 1. Old saves default to empty owned (id -> true), equipped (slot -> id) and modeWins (mode module name -> win count) maps and streak 0. The server sets Cosmetic_<Slot> on the Player for every catalog slot, with "" for empty.

buy(player, id) returns true only for a new coin item affordable at its catalog price. equip(player, slot, id) returns true for an owned item matching the slot or "" to clear a valid slot. Both require a loaded session. Table bots ignore shop and round calls.

Call finishRound(player, mode, won) once per participant. A win increments modeWins and streak. A loss resets streak to 0. Keep calling addWin once per winner for total wins. ShopRules grants permanent items on load, total win changes and round results. The modes rule counts distinct modes with positive wins. Before a successful claim, round results are replayed in order once against saved progress, including on a final claim at leave.

PlayerData stores version 1 by decimal UserId with UpdateAsync. A server and join ID guard writes. Autosaves renew the lock every 120 seconds. Leave and shutdown release it. Another session can claim it after more than 600 seconds. The initial claim and saves retry request errors after 1 and 2 seconds.

On a failed or refused claim, players can earn from zero immediately. The server warns once and retries after 3 s, 5 s, 10 s and then every 30 s. Success adds session earnings to stored Coins and Wins once and refreshes leaderstats. Leave and shutdown cancel the wait and try one final claim before saving and releasing. Without a claim, no earnings are written. Shutdown waits up to about 20 s for parallel saves.

If a save detects lost ownership, the profile already includes stored totals. That visit stays temporary with spending disabled and never claims again.

Studio keeps data only for the session unless ServerStorage.SaveInStudio is explicitly true. Use an isolated test experience for persistent QA.
