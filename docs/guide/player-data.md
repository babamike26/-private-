# Player data

GameLoop starts ServerScriptService.PlayerData once. Use addCoins(player, n), spendCoins(player, n) (returns a boolean) and addWin(player). Treat get(player) as read-only. It returns nil outside a player session. isLoaded means loading finished, including temporary play. Rewards earned during loading are added to the loaded totals. Wins and Coins under leaderstats mirror the profile. Table bots use their own stats.

PlayerData stores version 1 by decimal UserId with UpdateAsync. A server and join ID guard writes. Autosaves renew the lock every 120 seconds. Leave and shutdown release it. Another session can claim it after more than 600 seconds. Failed requests retry after 1 and 2 seconds. A failed load or unavailable lock means temporary play until rejoin.

Studio keeps data only for the session unless ServerStorage.SaveInStudio is explicitly true. Use an isolated test experience for persistent QA.
