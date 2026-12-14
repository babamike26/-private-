--!strict
-- BotKit.Skill
-- Difficulty profiles shared by every mode. A mode reads the fields it needs and ignores the rest.
--
-- ServerStorage attributes (read when a round starts):
--   BotSkill = "Easy" | "Medium" | "Hard"          default for every mode (default "Medium")
--   <Mode>BotSkill = "Easy" | "Medium" | "Hard"    overrides BotSkill for one mode, e.g. DuelsBotSkill
--   Bots = false                                   turns bots off in every mode
--   <Mode>Bots = false                             turns bots off in one mode, e.g. DuelsBots

local ServerStorage = game:GetService("ServerStorage")

export type Profile = {
	name: string,
	think: number, -- seconds between brain decisions
	reactMin: number, -- seconds before the bot reacts to something new
	reactMax: number,
	aimYaw: number, -- aim error, degrees either way
	aimPitch: number,
	lead: number, -- how much of a moving target's travel the bot allows for (0..1)
	speed: number, -- movement multiplier (1 = player speed)
	mistake: number, -- chance (0..1) per decision to pick a worse action on purpose
	hazardMargin: number, -- studs the bot keeps away from edges and hazards
}

local Skill = {}

Skill.Profiles = {
	Easy = {
		name = "Easy",
		think = 0.35,
		reactMin = 0.9,
		reactMax = 1.8,
		aimYaw = 8,
		aimPitch = 4,
		lead = 0,
		speed = 0.8,
		mistake = 0.2,
		hazardMargin = 3,
	},
	Medium = {
		name = "Medium",
		think = 0.2,
		reactMin = 0.45,
		reactMax = 1,
		aimYaw = 4,
		aimPitch = 2,
		lead = 0.5,
		speed = 0.92,
		mistake = 0.08,
		hazardMargin = 5,
	},
	Hard = {
		name = "Hard",
		think = 0.12,
		reactMin = 0.2,
		reactMax = 0.45,
		aimYaw = 1.5,
		aimPitch = 0.8,
		lead = 1,
		speed = 1,
		mistake = 0.02,
		hazardMargin = 7,
	},
} :: { [string]: Profile }

-- profile for a mode (mode = attribute prefix such as "Duels" or "Naval"; nil = global only)
function Skill.read(mode: string?): Profile
	local name = if mode then ServerStorage:GetAttribute(mode .. "BotSkill") else nil
	if type(name) ~= "string" then
		name = ServerStorage:GetAttribute("BotSkill")
	end
	return Skill.Profiles[if type(name) == "string" then name else "Medium"] or Skill.Profiles.Medium
end

-- false if bots are turned off globally or for this mode
function Skill.enabled(mode: string?): boolean
	if ServerStorage:GetAttribute("Bots") == false then
		return false
	end
	if mode and ServerStorage:GetAttribute(mode .. "Bots") == false then
		return false
	end
	return true
end

-- random reaction delay for this profile
function Skill.react(profile: Profile, rng: Random): number
	return rng:NextNumber(profile.reactMin, profile.reactMax)
end

return Skill
