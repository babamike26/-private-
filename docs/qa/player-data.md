# Player data QA

1. Run lune run tools/lune/run-tests.luau PlayerData for fake-store checks.
2. In Studio Play with SaveInStudio absent and API access off, earn 2 coins for playing, 10 more and 1 win for winning, and 1 coin per Chariot Dodge dodge. Check TopBoards and bot stats. Restart Play and expect zeros and no store requests.
3. In a separate test experience with SaveInStudio true and API access enabled, earn rewards, wait 120 seconds and check saved totals. Earn more, leave and rejoin. Check both totals and repeat with two clients and server shutdown.
4. Hold the test account's lock in another server or disable API access with saving enabled. Check for one warning, zero starting stats, working rewards, isLoaded false and denied spending. Check retry gaps of 3, 5, 10 and then 30 seconds repeatedly. Release the lock or restore access during play. Verify both totals merge once, leaderstats refresh and spending works.
5. Release the old lock just before leave or shutdown during a retry wait. Verify one final claim, saved combined totals and a cleared lock. Repeat with the lock held and verify no writes. With a stalled store, time shutdown and expect at most about 20 seconds.
6. Force another owner before autosave. Clear that lock after the warning. Verify spending stays disabled and the old session never reclaims or saves, even on leave. In memory-only Play, verify immediate loading and spending.
