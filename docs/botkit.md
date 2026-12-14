# BotKit: shared bot AI

`src/shared/BotKit` (ReplicatedStorage.BotKit) gives every mini game the same bot building blocks.
Server use only. It is in `src/shared` because every ModuleScript in `ServerStorage.MiniGames` is
treated as a mini game by GameLoop.

## Parts

| Module | Job |
| --- | --- |
| `Skill` | Easy / Medium / Hard profiles. Reads the `Bots`, `BotSkill`, `<Mode>Bots`, `<Mode>BotSkill` attributes on ServerStorage. |
| `Brain` | Utility AI. Each action scores itself; the highest score runs. The running action gets a small bonus so bots do not flip between two close options. |
| `Body` | One movement interface. `Body.humanoid(model)` for characters; `Body.custom{...}` for welded rigs (Naval crew) and vehicles (chariots). |
| `Senses` | Nearest target, line of sight, safe ground, safe spot, target lead, projectile arc, aim error, vehicle steering. |
| `Round` | Spawns, thinks and cleans up all bots of one round. Bots think at the skill's rate, staggered. |
| `Actions` | Ready-made actions: `fleeHazard`, `chase`, `wander`. |

## Rules for modes

1. Bots are not Players. They never go in `ctx.Players` or `ctx.GetAlive`, never win, never get coins.
2. Every bot model has the attribute `BotKitBot = true`. Use `BotKit.isBot(hitPart)` in hit code.
3. Bots use the same game rules as players (same damage, same cooldowns). Difficulty comes only from the
   skill profile (reaction time, aim error, speed, mistakes).
4. Call `round.stop()` in the mode's cleanup. It removes every bot and its folder.
5. Score scale: 0.9+ survival, 0.5 objective or attack, 0.1 idle. Keep mode actions on this scale.

## ServerStorage attributes

| Attribute | Values | Default |
| --- | --- | --- |
| `Bots` | `false` turns bots off everywhere | on |
| `BotSkill` | `"Easy"`, `"Medium"`, `"Hard"` | `"Medium"` |
| `<Mode>Bots` | `false` turns bots off for one mode, e.g. `DuelsBots` | on |
| `<Mode>BotSkill` | overrides `BotSkill` for one mode, e.g. `DuelsBotSkill` | `BotSkill` |

Naval Battle still reads its own `NavalBots` / `NavalBotSkill` until it moves onto BotKit.

## Example: Humanoid bots in an arena mode

```luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BotKit = require(ReplicatedStorage:WaitForChild("BotKit"))

-- inside the mode's run(ctx):
if BotKit.Skill.enabled("Duels") then
	local round = BotKit.Round.new({ mode = "Duels" })
	local arena = {
		center = arenaCenter,
		radius = 60,
		minY = ctx.FloorY - 5,
		isHazard = function(part) return part.Name == "Lava" end,
	}
	local function everyone()
		local list = BotKit.playerTargets(ctx.GetAlive())
		for _, t in ipairs(round.targets()) do
			table.insert(list, t)
		end
		return list
	end
	for i = 1, botCount do
		local model = BotKit.Body.newCharacter("Bot " .. i, spawnCFrame(i), round.folder)
		round.add({
			body = BotKit.Body.humanoid(model, { walkSpeed = 16 * round.skill.speed }),
			actions = {
				BotKit.Actions.fleeHazard(arena),
				BotKit.Actions.chase({
					targets = everyone,
					range = 80,
					reach = 6,
					attack = function(bot, target) shove(bot.body.model, target.model) end,
				}),
				BotKit.Actions.wander(arena),
			},
		})
	end
	round.start()
	-- in cleanup:
	round.stop()
end
```

## Custom bodies (ships, chariots)

```luau
local body = BotKit.Body.custom({
	model = chariotModel,
	position = function() return chariotModel:GetPivot().Position end,
	moveTo = function(goal)
		setSteer(BotKit.Senses.steer(chariotModel:GetPivot(), goal))
		setThrottle(1)
	end,
	stop = function() setThrottle(0) end,
})
```

## Plan

1. This PR: BotKit modules and this guide. No existing file changes.
2. Next: first mode on BotKit (Gladiator Duels or the chariot race).
3. After PR 12 merges: move Naval Battle crew bots onto BotKit (`Body.custom`, `Senses.solveArc`, `Skill`).
