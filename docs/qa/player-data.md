# Player data QA

1. Run lune run tools/lune/run-tests.luau PlayerData for fake-store checks.
2. In Studio Play with SaveInStudio absent and API access off, earn 2 coins for playing, 10 more and 1 win for winning, and 1 coin per Chariot Dodge dodge. Check TopBoards and bot stats. Restart Play and expect zeros and no store requests.
3. In a separate test experience with SaveInStudio true and API access enabled, earn rewards, wait 120 seconds and check saved totals. Earn more, leave and rejoin. Check both totals and repeat with two clients and server shutdown.
4. Disable API access with saving still enabled. Expect one temporary-play warning per failed load, working rewards and unchanged saved totals after access returns and the player rejoins.
