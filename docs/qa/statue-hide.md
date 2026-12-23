# QA for Statue Hide

Run `tools\playtest.ps1 -Mode statuehide` on test-statuehide.rbxl with ForceGame set to StatueHide. Record OK or NOT OK for each step.

1. Play solo. Verify one bot seeks and three bots hide alongside you. Repeat with TestBots and with seven participants for two starting seekers.
2. Check 18 to 42 pedestals on the sand at radii 30, 80 and 130. In solo play expect 11 decoys before claims. Expect 12 decoys at 10 players and 18 at 20. Check 6.5 x 2 x 6.5 pads with tops 1.6 studs above the floor. Verify native mesh sizes, god bases on the top plus offsets, optional Pedestal and part fallback with warnings on failed loads.
3. In two clients, check that seekers freeze and see full black behind the hint for 10 seconds, including the inset and any names. Touch a free pedestal from the side within 4.5 studs on X and Z. Confirm only the owner sees a cyan outline. Leave another hider off a pedestal and check nearest-free placement at light.
4. Inspect the seeker client for character positions, names, attributes or messages that identify occupied statues. Check that unchanged models and the owner camera persist across State updates and compare the appearance of a decoy and a hider.
5. Face away, then toward a statue at 10 studs and beyond. Try click, E, touch and RT. Check light-only strikes, 1 second cooldown, decoy collapse and 3 seconds frozen. Catch a hider and check their new seeker controls.
6. Count six 20-second lights with five 5-second dark breaks. Check up to three surviving decoys relocate and destroyed decoys refill to the starting count each dark. Only a hider repeating the last pedestal gets a 2-second gold glow. Check that decoys and moving hiders never glow.
7. Check time-out rewards surviving human hiders only. Catch all hiders and check only original human seekers win. Verify bots never win.
8. Leave, die and respawn during both phases. Check freed slots, restored character visibility, movement, camera, Lighting, input and arena cleanup through a second round.
9. Check hider names stay hidden from setup through dark releases and return on capture, death or round end.
10. Block a bot with a goal and check it jumps after moving under 1 stud between thinks. Simulate spawn failures and check a warning and skip after three attempts.
11. Inspect starting seekers, BotKit seekers and converts on the server. Check RightHand, Right Arm and root fallback grips, two massless parts with collision, touch and query off, and removal on death, leave and round end. Watch a stationary bot strike repeatedly without jumping.
12. Check accepted hits and misses swing down and back in 0.35 s with one whoosh. Spam during cooldown and verify no extra swings. Listen from different distances for one low smash per hit and three quiet scrapes per dark regardless of claims or hider count.
13. On both clients check dust and falling stone for decoys and captures. Only the fooled seeker should see a small shake and "Wrong statue! Stunned" for 3 s. Only the captured player should see "Caught! Now you hunt" for 2 s, including the final catch.
14. Stand still after dark releases you 8 studs outward from a diagonal pad. Verify no immediate reclaim. Walk back to reclaim and check the next glow. Check romangods_v02 meshes when available.
