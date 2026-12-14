--!strict
-- BotKit.Actions
-- Ready-made actions for bots with a Body (mostly Humanoid bots). Each function returns a new action,
-- so a mode can mix them with its own. Score ranges used here (keep mode actions on the same scale):
--   0.9+   survival (get off a hazard)
--   0.5    attack / objective
--   0.1    idle filler (wander)

local Brain = require(script.Parent.Brain)
local Round = require(script.Parent.Round)
local Senses = require(script.Parent.Senses)

type Bot = Round.Bot
type Action = Brain.Action<Bot>

local Actions = {}

export type ArenaOptions = {
	center: Vector3,
	radius: number,
	isHazard: ((BasePart) -> boolean)?, -- true for parts the bot must not stand on (lava, falling tiles)
	minY: number?, -- ground below this height counts as unsafe (pit, water)
}

local function ignoreList(bot: Bot): { Instance }
	return { bot.body.model }
end

-- Move to safe ground when the ground under the bot (or just ahead) is unsafe. Score 0.95.
function Actions.fleeHazard(arena: ArenaOptions): Action
	return {
		name = "FleeHazard",
		commit = 0.6,
		score = function(bot)
			local pos = bot.body.position()
			if not pos then
				return 0
			end
			local ahead = pos + Senses.flat(bot.body.velocity()) * 0.4
			local ignore = ignoreList(bot)
			if
				Senses.isSafe(pos, ignore, arena.isHazard, arena.minY)
				and Senses.isSafe(ahead, ignore, arena.isHazard, arena.minY)
			then
				return 0
			end
			return 0.95
		end,
		enter = function(bot)
			local pos = bot.body.position()
			if not pos then
				return
			end
			local spot = Senses.safeSpot(
				arena.center,
				arena.radius - bot.skill.hazardMargin,
				ignoreList(bot),
				bot.rng,
				12,
				arena.isHazard,
				pos
			)
			bot.memory.fleeSpot = spot
		end,
		run = function(bot)
			local spot = bot.memory.fleeSpot :: Vector3?
			local pos = bot.body.position()
			if not spot or not pos then
				return "failed"
			end
			bot.body.moveTo(spot)
			if (Senses.flat(spot - pos)).Magnitude < 3 then
				return "done"
			end
			return "running"
		end,
		exit = function(bot)
			bot.memory.fleeSpot = nil
		end,
	}
end

export type ChaseOptions = {
	targets: () -> { Senses.Target }, -- who to chase (e.g. BotKit.playerTargets + round.targets)
	range: number, -- only chase targets this close
	reach: number, -- distance at which `attack` is called
	attack: ((bot: Bot, target: Senses.Target, now: number) -> ())?, -- the mode's hit/shove/throw
	cooldown: number?, -- seconds between attacks (default 1); the skill's reaction delay is added
	score: number?, -- default 0.5
}

-- Walk to the nearest target and attack when in reach.
function Actions.chase(opts: ChaseOptions): Action
	local base = opts.score or 0.5
	return {
		name = "Chase",
		score = function(bot)
			local pos = bot.body.position()
			if not pos then
				return 0
			end
			local target, dist = Senses.nearest(pos, opts.targets(), opts.range, bot.team)
			bot.memory.chaseTarget = target
			if not target then
				return 0
			end
			-- closer targets are a bit more attractive
			return base + 0.1 * (1 - dist / opts.range)
		end,
		run = function(bot, _dt, now)
			local target = bot.memory.chaseTarget :: Senses.Target?
			local pos = bot.body.position()
			if not target or not target.root.Parent or not pos then
				return "failed"
			end
			local aim = target.root.Position
			bot.body.moveTo(aim)
			if (aim - pos).Magnitude <= opts.reach then
				bot.body.face(aim)
				local ready = (bot.memory.nextAttack or 0) :: number
				if opts.attack and now >= ready then
					opts.attack(bot, target, now)
					bot.memory.nextAttack = now
						+ (opts.cooldown or 1)
						+ bot.rng:NextNumber(bot.skill.reactMin, bot.skill.reactMax)
				end
			end
			return "running"
		end,
		exit = function(bot)
			bot.body.stop()
		end,
	}
end

-- Walk to random safe spots in the arena. Low score: runs only when nothing else wants to.
function Actions.wander(arena: ArenaOptions): Action
	return {
		name = "Wander",
		cooldown = 0.5,
		score = function()
			return 0.1
		end,
		enter = function(bot)
			local pos = bot.body.position()
			bot.memory.wanderSpot = Senses.safeSpot(
				arena.center,
				arena.radius - bot.skill.hazardMargin,
				ignoreList(bot),
				bot.rng,
				6,
				arena.isHazard,
				nil
			) or pos
			bot.memory.wanderUntil = os.clock() + bot.rng:NextNumber(2, 5)
		end,
		run = function(bot, _dt, now)
			local spot = bot.memory.wanderSpot :: Vector3?
			local pos = bot.body.position()
			if not spot or not pos then
				return "failed"
			end
			bot.body.moveTo(spot)
			if (Senses.flat(spot - pos)).Magnitude < 3 or now > (bot.memory.wanderUntil :: number) then
				return "done"
			end
			return "running"
		end,
	}
end

return Actions
