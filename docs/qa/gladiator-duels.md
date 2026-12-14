# QA: Gladiator Duels

Setup: `tools\playtest.ps1 -Mode duels`. ForceGame = `GladiatorDuels`. Test copy: `test-duels.rbxl`.
Optional: `-Attr DuelsBotSkill=Easy` (or Medium, Hard), `-Attr DuelsBots=false` for the training post.
Answer each item: number + OK or NOT OK (+ note).

## Solo practice (1 player)

1. (bots on) "Bot Gladiator" spawns in a sand ring with the same weapon as you (gladius or mace).
2. The 3-2-1 countdown shows; nobody can move or hit before it ends.
3. Your weapon follows the mouse (or touch / gamepad) with weight; a fast swing does more damage than a slow one.
4. The bot walks to you and attacks; its hits do damage.
5. Head hits do more damage; an arm hit on the weapon arm drops the weapon for a short time; a leg hit slows.
6. A big hit staggers or knocks down (ragdoll), then the fighter gets up.
7. Parry: a blade that hits the other weapon first does no damage.
8. Win by knockout, and (separate run) by ring-out. Lose to the bot once to see the loss path.
9. At the time limit, the fighter with more health wins.
10. (bots off) The training post appears instead of the bot and can be knocked out in time.

## Bracket (2P, Test > Clients and Servers)

11. (2P) Players are paired into rings; each pair fights at the same time.
12. (2P) The duel winner goes through; the loser is eliminated; the champion wins the round.
13. (2P) Odd player out gets a bye and waits at the bye spot.

## End and cleanup

14. After the round: `workspace.Arenas` is empty, the bot is gone, players stand normally (no ragdoll), back in the lobby.
15. Output (Claude checks the log): no errors from GladiatorDuels, Bot, Ragdoll, Weapons, BotKit or GladiatorDuelsClient.
