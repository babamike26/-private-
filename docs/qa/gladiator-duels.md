# QA: Gladiator Duels

Setup: `tools\playtest.ps1 -Mode duels`. ForceGame = `GladiatorDuels`. Test copy: `test-duels.rbxl`.
Optional: `-Attr DuelsBotSkill=Easy` (or Medium, Hard), `-Attr DuelsBots=false` for the training post,
`-Attr DuelsWeapon=Longsword` (or Mace, Spear, Trident, Gladius, Sica, Dolabra, Tuna, Pan, Flail, Whip) to force an
older weapon for a test. Duels pick only gladius and shield.
Answer each item: number + OK or NOT OK (+ note).

## Solo practice (1 player)

1. (bots on) A bot gladiator spawns in a sand ring. You and the bot both have the gladius in the right hand and the shield on the left arm (the Blender models where the place can load them, simple shapes otherwise). The HUD shows "Round 1 of 3   You 0 - 0".
2. The 3-2-1 countdown shows; nobody can move or hit before it ends.
3. Swing: hold left mouse and move the mouse. The sword follows the mouse with weight: it builds up speed, carries on a little past the mouse, and a fast flick swings it much harder than a slow drag. It can be pulled far back over the shoulder for a big swing.
4. The hips and chest turn into a fast swing.
5. Hold right mouse (or F): the shield comes up in front and the sword stays at guard. A hit on the raised shield does no damage and pushes the fighter back a little. After about 8 blocked hits the shield breaks ("Shield broken!").
6. The bot raises its shield when you swing, sometimes too late.
7. Collision: the sword stops on the other fighter's head, torso, arms, legs and shield. It never passes through a limb.
8. Hits: a landed hit shakes the camera. The struck body part is thrown the way the blade travelled, and the fighter rocks back with the feet planted (no lift into the air). Your own blade rebounds after it lands. A very hard hit buries the blade in the body part for a moment, then it pulls free. No blood.
9. Damage: faster swings do far more damage. Head hits do the most, then torso, then arms and legs, hands and feet the least. A hard hit on the sword hand knocks the sword away for a short time; on the shield hand, the shield.
10. Balance: each hit makes the fighter unsteadier for a short time; leg hits most. A normal hit is a stumble. A very hard hit, a hit with no balance left, or a hit while getting up puts the fighter on the ground.
11. Getting up: a fallen fighter lies limp for about 1 second, then struggles up. Hurt legs make it slower. A fighter on the ground can still be hit and cannot attack until up again.
12. Injuries: the body diagram shows each limb part as fine, hurt, broken or gone, with text such as "Left knee broken!". A broken arm hangs; a broken leg limps. A cut on a broken joint severs the limb.
13. No Thrust or Dodge buttons or hints. No damage numbers or parry popups.
14. Rounds: each pairing fights best of 3 bouts. Between bouts the result shows ("You win round 1. 1 - 0") and both fighters come back at full health. The first to 2 wins takes the match ("You win the match! 2 - 0" or "You lose the match.").
15. A bout ends on a knockout, a ring-out, or the time limit (more health wins).

## Bracket (2P, Test > Clients and Servers)

16. (2P) Players are paired into rings; each pair fights its best of 3 at the same time.
17. (2P) The match winner goes through; the loser is eliminated; the champion wins the round.
18. (2P) Odd player out gets a bye and waits at the bye spot.

## End and cleanup

19. After the round: `workspace.Arenas` is empty, the bot is gone, players stand normally (no ragdoll), back in the lobby.
20. Output (Claude checks the log): no errors from GladiatorDuels, Bot, Ragdoll, Weapons, BotKit or GladiatorDuelsClient.
