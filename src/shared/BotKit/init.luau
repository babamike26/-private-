--!strict
-- BotKit (ModuleScript in ReplicatedStorage, server use only)
-- Shared bot AI for every mini game. See docs/botkit.md for the guide and an example.
--
--   Skill    difficulty profiles and the Bots / BotSkill attributes
--   Brain    utility AI: actions score themselves, the best one runs
--   Body     one movement interface (Humanoid characters, or custom for ships/chariots)
--   Senses   targeting, line of sight, safe ground, aiming helpers
--   Round    spawns, runs and cleans up the bots of one round
--   Actions  ready-made actions for Humanoid bots (wander, chase, flee hazard)
--
-- It lives in ReplicatedStorage (src/shared) because every ModuleScript in ServerStorage.MiniGames is
-- treated as a mini game. Only require it from server code.

local Players = game:GetService("Players")

local BotKit = {
	Skill = require(script.Skill),
	Brain = require(script.Brain),
	Body = require(script.Body),
	Senses = require(script.Senses),
	Round = require(script.Round),
	Actions = require(script.Actions),
}

-- true if `instance` is (part of) a BotKit bot
function BotKit.isBot(instance: Instance?): boolean
	local node = instance
	while node and node ~= workspace do
		if node:GetAttribute("BotKitBot") == true then
			return true
		end
		node = node.Parent
	end
	return false
end

-- living players as Senses targets (team = player.Team, or nil)
function BotKit.playerTargets(players: { Player }?): { any }
	local out = {}
	for _, player in ipairs(players or Players:GetPlayers()) do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
			table.insert(out, { root = root, team = player.Team, model = character })
		end
	end
	return out
end

return BotKit
