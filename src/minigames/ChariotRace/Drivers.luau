--!strict
-- ChariotRace.Drivers (child module of ChariotRace)
-- Bot charioteers on BotKit (ReplicatedStorage.BotKit, see docs/botkit.md). Each bot drives a Chariot through
-- BotKit.Body.custom: moveTo(goal) sets the point the chariot steers at, stop() lifts off the throttle.
-- The chariot simulation is the same for bots and players; difficulty comes only from the skill profile:
--   skill.speed   share of the top speed the bot uses on the straights, and how fast it takes the turns
--   skill.think   seconds between decisions (overtakes, whip, braking points)
--   skill.mistake chance to pick a worse action on purpose
-- Attributes on ServerStorage: ChariotRaceBots = false turns them off, ChariotRaceBotSkill = Easy/Medium/Hard.
--
-- Actions (BotKit score scale):
--   Recover   0.95  wrecked: wait it out
--   Overtake  0.6   a chariot is close ahead in the same lane: pick the side with more room
--   Whip      0.55  whip ready, on a straight, at speed
--   Race      0.5   follow the racing line: inside of the turns, slow to the corner speed before them

local Chariot = require(script.Parent.Chariot)
local Track = require(script.Parent.Track)

local Drivers = {}

Drivers.NAMES = {
	"Diocles",
	"Scorpus",
	"Crescens",
	"Fuscus",
	"Avilius",
	"Thallus",
	"Pompeius",
	"Teres",
	"Lacerta",
	"Calliclianus",
	"Epaphroditus",
	"Polyneices",
}

local LANE_LIMIT = Track.HALF_WIDTH - Chariot.HALF_WIDTH - 1.5
local INSIDE_LINE = -8 -- lane offset bots aim for in the turns
local BRAKE_LEAD = 30 -- studs before a turn where bots slow to their corner speed
local OVERTAKE_RANGE = 30
local SAME_LANE = 8.5

type Chariot = Chariot.Chariot

-- the bot's chariot is kept in bot.memory.chariot
local function chariotOf(bot: any): Chariot
	return bot.memory.chariot :: Chariot
end

local function cornerSpeed(bot: any): number
	return 64 * math.sqrt(bot.skill.speed)
end

local function straightSpeed(bot: any): number
	return Chariot.MAX_SPEED * bot.skill.speed
end

-- steer toward a point ahead in `lane` and hold the planned speed
local function drive(bot: any, lane: number)
	local c = chariotOf(bot)
	local turnAhead = Track.inTurn(c.s, BRAKE_LEAD)
	local inTurn = Track.inTurn(c.s, 0)
	local target = if turnAhead then cornerSpeed(bot) else straightSpeed(bot)
	if inTurn and not Track.inTurn(c.s, 20) then
		target = straightSpeed(bot) -- turn ends just ahead: power out
	end
	if c.speed < target - 1 then
		c.botThrottle = 1
	elseif c.speed > target + 4 then
		c.botThrottle = -0.6
	else
		c.botThrottle = 0.3
	end
	local d = if turnAhead or inTurn then math.min(lane, INSIDE_LINE + math.max(0, lane - INSIDE_LINE) * 0.3) else lane
	local look = 16 + c.speed * 0.4
	bot.body.moveTo(Track.point(c.s + look, math.clamp(d, -LANE_LIMIT, LANE_LIMIT)))
end

-- the closest chariot ahead in the same lane, and how far ahead it is
local function blocker(c: Chariot, everyone: () -> { Chariot }): (Chariot?, number)
	local best: Chariot? = nil
	local bestGap = OVERTAKE_RANGE
	for _, o in ipairs(everyone()) do
		if o ~= c then
			local gap = Track.delta(c.s, o.s)
			if gap > 0 and gap < bestGap and math.abs(o.d - c.d) < SAME_LANE then
				best, bestGap = o, gap
			end
		end
	end
	return best, bestGap
end

-- free room beside the blocker: the side with the most space, or nil
local function passingLane(c: Chariot, b: Chariot, everyone: () -> { Chariot }): number?
	local best: number? = nil
	local bestRoom = 0
	for _, side in ipairs({ -1, 1 }) do
		local lane = b.d + side * 11
		if math.abs(lane) <= LANE_LIMIT then
			local room = LANE_LIMIT - math.abs(lane) + 5
			for _, o in ipairs(everyone()) do
				if o ~= c and o ~= b then
					local gap = Track.delta(c.s, o.s)
					if gap > -10 and gap < OVERTAKE_RANGE + 10 and math.abs(o.d - lane) < SAME_LANE then
						room = -1
					end
				end
			end
			-- prefer the inside going into a turn
			if Track.inTurn(c.s, BRAKE_LEAD) and side < 0 then
				room += 4
			end
			if room > bestRoom then
				best, bestRoom = lane, room
			end
		end
	end
	return best
end

-- adds one bot driving `c` to the BotKit round. everyone(): all chariots in the race.
function Drivers.add(BotKit: any, round: any, c: Chariot, everyone: () -> { Chariot }, isRacing: () -> boolean)
	local body = BotKit.Body.custom({
		model = c.model,
		position = function()
			return if c.model.Parent then c.root.Position else nil
		end,
		velocity = function()
			return Chariot.forwardOf(c.yaw) * c.speed
		end,
		alive = function()
			return c.model.Parent ~= nil
		end,
		moveTo = function(goal: Vector3)
			c.botGoal = goal
		end,
		stop = function()
			c.botThrottle = 0
		end,
		destroy = function()
			-- the race owns the chariot model and destroys it in cleanup
		end,
	})

	local recover = {
		name = "Recover",
		score = function(_bot, now)
			return if Chariot.isWrecked(c, now) then 0.95 else 0
		end,
		run = function(_bot, _dt, now)
			c.botThrottle = 0
			return if Chariot.isWrecked(c, now) then "running" else "done"
		end,
	}
	local overtake = {
		name = "Overtake",
		commit = 0.8,
		score = function(bot, _now)
			if not isRacing() or c.finished then
				return 0
			end
			local b = blocker(c, everyone)
			if not b then
				return 0
			end
			local lane = passingLane(c, b, everyone)
			bot.memory.passLane = lane
			return if lane then 0.6 else 0
		end,
		run = function(bot, _dt, _now)
			local lane = bot.memory.passLane :: number?
			if not lane or not isRacing() then
				return "failed"
			end
			bot.memory.lane = lane
			drive(bot, lane)
			return if blocker(c, everyone) then "running" else "done"
		end,
	}
	local whip = {
		name = "Whip",
		cooldown = 1,
		score = function(_bot, now)
			if not isRacing() or c.finished or now < c.whipReadyAt or Chariot.isWrecked(c, now) then
				return 0
			end
			if Track.inTurn(c.s, 60) or c.speed < 45 then
				return 0
			end
			return 0.55
		end,
		run = function(_bot, _dt, now)
			Chariot.whip(c, now)
			return "done"
		end,
	}
	local race = {
		name = "Race",
		score = function(_bot, _now)
			return if isRacing() then 0.5 else 0
		end,
		run = function(bot, _dt, _now)
			drive(bot, (bot.memory.lane :: number?) or c.d)
			return "running"
		end,
	}

	round.add({
		name = c.name,
		body = body,
		memory = { chariot = c, lane = c.d },
		actions = { recover, overtake, whip, race },
	})
end

return Drivers
