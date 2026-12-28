--!strict
-- ChariotRace.Drivers (child module of ChariotRace)
-- Drives the chariots of Studio test players (the admin menu's "Test players", src/shared/TestBots.luau).
-- There are no other bots in the race. A test player sits in the chariot like a real player; this module sets
-- the chariot's botThrottle and botGoal, so the simulation and the rules are the same for both.
--
-- Each driver gets a pace (share of its chariot's top speed, 90% to 100%) and a favourite lane when the race is
-- set up, so the field spreads out. Every THINK seconds a driver looks for a chariot close ahead in its lane and pulls out to the
-- side with more room; it cracks the whip when it is ready and the chariot is at speed.

local Chariot = require(script.Parent.Chariot)
local Track = require(script.Parent.Track)

local Drivers = {}

local LANE_LIMIT = Track.HALF_WIDTH - Chariot.HALF_WIDTH - 1.5
local OVERTAKE_RANGE = 30
local SAME_LANE = 8.5
local THINK = 0.25

type Chariot = Chariot.Chariot
export type Driver = {
	chariot: Chariot,
	pace: number, -- share of the top speed
	home: number, -- favourite lane (offset from the centre line)
	lane: number,
	nextThink: number,
	passUntil: number,
	whipChance: number,
}

function Drivers.new(c: Chariot): Driver
	return {
		chariot = c,
		pace = 0.9 + math.random() * 0.1,
		home = (-0.85 + math.random() * 1.15) * LANE_LIMIT,
		lane = c.d,
		nextThink = 0,
		passUntil = 0,
		whipChance = 0.25 + math.random() * 0.5,
	}
end

-- the closest chariot ahead in the same lane
local function blocker(c: Chariot, everyone: { Chariot }): Chariot?
	local best: Chariot? = nil
	local bestGap = OVERTAKE_RANGE
	for _, o in ipairs(everyone) do
		if o ~= c then
			local gap = Track.delta(c.s, o.s)
			if gap > 0 and gap < bestGap and math.abs(o.d - c.d) < SAME_LANE then
				best, bestGap = o, gap
			end
		end
	end
	return best
end

-- free room beside the blocker: the side with the most space, or nil
local function passingLane(c: Chariot, b: Chariot, everyone: { Chariot }): number?
	local best: number? = nil
	local bestRoom = 0
	for _, side in ipairs({ -1, 1 }) do
		local lane = b.d + side * 11
		if math.abs(lane) <= LANE_LIMIT then
			local room = LANE_LIMIT - math.abs(lane) + 5
			for _, o in ipairs(everyone) do
				if o ~= c and o ~= b then
					local gap = Track.delta(c.s, o.s)
					if gap > -10 and gap < OVERTAKE_RANGE + 10 and math.abs(o.d - lane) < SAME_LANE then
						room = -1
					end
				end
			end
			if side < 0 then
				room += 2 -- the inside is the shorter way round
			end
			if room > bestRoom then
				best, bestRoom = lane, room
			end
		end
	end
	return best
end

-- once a frame for every test player's chariot
function Drivers.step(d: Driver, everyone: { Chariot }, racing: boolean, now: number)
	local c = d.chariot
	if not racing or Chariot.isWrecked(c, now) then
		c.botThrottle = 0
		c.botGoal = Track.point(c.s + 30, c.d)
		return
	end
	if now >= d.nextThink then
		d.nextThink = now + THINK
		local b = blocker(c, everyone)
		if b then
			local lane = passingLane(c, b, everyone)
			if lane then
				d.lane = lane
				d.passUntil = now + 1.5
			end
		elseif now >= d.passUntil then
			d.lane += math.clamp(d.home - d.lane, -3, 3) -- drift back to the favourite lane
		end
		-- the whip only with wind to spare, so a test player's team tires like a player's
		if
			not c.finished
			and now >= c.whipReadyAt
			and c.speed > 40
			and c.stamina > 0.55
			and math.random() < d.whipChance * THINK
		then
			Chariot.whip(c, now)
		end
	end
	local target = Chariot.topSpeed(c, now) * d.pace
	local b = blocker(c, everyone)
	if b and now >= d.passUntil and Track.delta(c.s, b.s) < 14 then
		target = math.min(target, b.speed) -- boxed in: hold station, don't ram
	end
	if c.speed < target - 1 then
		c.botThrottle = 1
	elseif c.speed > target + 4 then
		c.botThrottle = -0.6
	else
		c.botThrottle = 0.3
	end
	local look = 16 + c.speed * 0.4
	c.botGoal = Track.point(c.s + look, math.clamp(d.lane, -LANE_LIMIT, LANE_LIMIT))
end

return Drivers
