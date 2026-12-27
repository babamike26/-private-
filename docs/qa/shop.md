# Coin shop QA

Use Studio Play with two clients and disposable save data. Repeat on a touch device in portrait and landscape and with a controller.

1. Open Shop at mid-left and close with the cross. Trigger Open shop at the ShopHall counter. Only the activating client should open. With the counter absent the HUD should still work.
2. Browse Hats, Back, Pets, Trails, Knockouts, Win poses and Titles. Scroll to the last card. Check the highlighted item, preview and price agree. Empty images show the name on the rarity colour. Check the two-row tabs on a portrait phone.
3. Use controller UI navigation and A to select a tab, card and action. B closes. Mouse and touch should reach the same actions.
4. With 249 coins select Centurion Duck. Expect Need 1 more coin and no purchase. With 250 coins reopen and buy once. Expect 0 coins and Wear. Wear sets Cosmetic_Pet to centurion_duck. Take off clears it. Check the second player stays unchanged. Wear again and rejoin to verify persistence.
5. Check Cerberus Pup shows Win 3 rounds in a row. Load a save with streak 3 and confirm Wear appears. Check Trojan Pony and Senator show Coming soon and never request payment.
6. Open during the countdown. The shop should close when the round starts. Chat and the player list hide while the shop is open and come back after. Once you are out, open the shop again: it should stay open for the rest of the round. Verify controller focus releases and movement works.

7. Win 3 rounds in a row and expect Cerberus Pup to unlock without a rejoin. A lost round resets the streak. A round that ends with a script error does not count.
