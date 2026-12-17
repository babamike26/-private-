# QA: Gladiator Duels

Setup: `tools\playtest.ps1 -Mode duels`. ForceGame = `GladiatorDuels`. Test copy: `test-duels.rbxl`.
Optional: `-Attr DuelsBotSkill=Easy` (or Medium, Hard), `-Attr DuelsBots=false` for the training post,
`-Attr DuelsWeapon=Longsword` (or Mace, Spear, Trident, Gladius, Sica, Dolabra, Tuna, Pan, Flail, Whip) to force an
older weapon for a test. Duels pick only gladius and shield.
Answer each item: number + OK or NOT OK (+ note).

## Solo practice (1 player)

1. (bots on) "Bot Gladiator" spawns in a sand ring. You and the bot both have a gladius in the right hand and a red shield on the left arm. The HUD says "Gladius and shield".
2. The 3-2-1 countdown shows; nobody can move or hit before it ends.
3. Hold left mouse and flick up: rising slash. Flick down: overhead chop. Flick left or right: side cut that way. Each slash winds up and finishes by itself, with no hard snap back.
4. A slow drag with left mouse held still aims the sword freely.
5. Hold right mouse (or F): the shield comes up in front and the sword stays at guard. You cannot slash while the shield is up.
6. A bot hit on your raised shield does no damage and pushes you back a little. After about 8 blocked hits the shield breaks ("Shield broken!") and you fight with the sword only.
7. The bot raises its shield when you swing, sometimes too late. Your hits on its shield do no damage.
8. Hit zones: head hits do the most damage, then torso, then arms and legs, hands and feet the least. A hard hit on the sword hand knocks the sword away for a short time; on the shield hand it knocks the shield off for a short time. A leg hit slows the fighter.
9. Injuries: the body diagram shows each limb part as fine, hurt, broken or gone, with text such as "Left knee broken!". A broken arm hangs; a broken leg limps. A cut on a broken joint severs the limb, with no blood.
10. No Thrust or Dodge buttons or hints. No damage numbers or parry popups.
11. Win by knockout, and (separate run) by ring-out. Lose to the bot once to see the loss path.
12. At the time limit, the fighter with more health wins.

## Bracket (2P, Test > Clients and Servers)

13. (2P) Players are paired into rings; each pair fights at the same time.
14. (2P) The duel winner goes through; the loser is eliminated; the champion wins the round.
15. (2P) Odd player out gets a bye and waits at the bye spot.

## End and cleanup

16. After the round: `workspace.Arenas` is empty, the bot is gone, players stand normally (no ragdoll), back in the lobby.
17. Output (Claude checks the log): no errors from GladiatorDuels, Bot, Ragdoll, Weapons, BotKit or GladiatorDuelsClient.
