--!strict
local Rules = {
	hold = 5,
	walkSpeed = 16,
	waypointRadius = 5,
	pullRange = 80,
	wallDepth = 8,
	wallStart = 210,
	exitRadius = 28,
	outerRadius = 208,
	wallDelay = 10,
	tarRadius = 5,
	tarLifetime = 12,
	tarSpeed = 0.5,
	duration = { Lasso = 0.6, Net = 2, Mask = 3 },
	immunity = 4,
}

function Rules.reached(distance: number, crossing: boolean, cell: number, destination: number): boolean
	return distance <= Rules.waypointRadius or (crossing and cell == destination)
end

function Rules.wallSpeed(longest: number): number
	return (Rules.wallStart - Rules.exitRadius) / (1.9 * longest / Rules.walkSpeed)
end

function Rules.wallRadius(speed: number, elapsed: number): number
	return math.max(Rules.exitRadius, Rules.wallStart - math.max(0, elapsed - Rules.wallDelay) * speed)
end

function Rules.caught(radius: number, front: number): boolean
	return radius > front
end

function Rules.gateClosed(elapsed: number, occupied: boolean): boolean
	return elapsed >= 0 and elapsed % 6 < 2 and not occupied
end

function Rules.counts(players: number): (number, number)
	return if players <= 5 then 1 else 3, math.max(0, 6 - players)
end

function Rules.roundOver(winners: number, limit: number, playersLeft: number, front: number): boolean
	return winners >= limit or playersLeft == 0 or front <= Rules.exitRadius
end

local weights = { { 10, 25, 70 }, { 25, 50, 75 }, { 40, 70, 80 } }
function Rules.roll(place: number, total: number, percentile: number): string
	local third = math.floor((place - 1) * 3 / total) + 1
	local cut = weights[third]
	if percentile <= cut[1] then
		return "Lasso"
	elseif percentile <= cut[2] then
		return "Net"
	elseif percentile <= cut[3] then
		return "Tar"
	end
	return "Mask"
end

export type Racer = {
	position: Vector3,
	distance: number,
	bot: boolean?,
	out: boolean?,
	finished: boolean?,
	item: string?,
	effect: string?,
	endsAt: number?,
	immuneUntil: number?,
}

function Rules.finish(r: Racer, cell: number, exit: number, placesLeft: number): boolean
	if r.out or r.finished or cell ~= exit then
		return false
	end
	r.finished = true
	return not r.bot and placesLeft > 0
end

function Rules.take(
	r: Racer,
	taken: { [number]: boolean },
	cell: number,
	place: number,
	total: number,
	percentile: number
): boolean
	if taken[cell] or r.item or r.out or r.finished then
		return false
	end
	taken[cell] = true
	r.item = Rules.roll(place, total, percentile)
	return true
end

function Rules.update(r: Racer, now: number, inTar: boolean)
	if not r.effect then
		return
	end
	local stop = r.endsAt
	if r.effect == "Tar" and not inTar then
		stop = now
	end
	if stop and now >= stop then
		r.effect = nil
		r.endsAt = nil
		r.immuneUntil = stop + Rules.immunity
	end
end

local function eligible(user: Racer, r: Racer, now: number): boolean
	return user ~= r and not r.out and not r.finished and not r.effect and now >= (r.immuneUntil or 0)
end

function Rules.tar(user: Racer, r: Racer, center: Vector3, age: number, now: number): boolean
	local d = r.position - center
	if age < 0 or age >= Rules.tarLifetime or d.X * d.X + d.Z * d.Z > Rules.tarRadius ^ 2 then
		return false
	end
	if eligible(user, r, now) then
		r.effect = "Tar"
	end
	return user ~= r and r.effect == "Tar"
end

function Rules.targets(user: Racer, racers: { Racer }, now: number): { Racer }
	local result: { Racer } = {}
	local nearest = math.huge
	for _, r in racers do
		if not eligible(user, r, now) then
			continue
		end
		if user.item == "Mask" then
			if (user.position - r.position).Magnitude <= 40 then
				table.insert(result, r)
			end
		elseif user.item == "Net" or user.item == "Lasso" then
			local gap = user.distance - r.distance
			local delta = user.position - r.position
			if gap > 0 and gap <= 160 and gap < nearest and delta.X ^ 2 + delta.Z ^ 2 <= Rules.pullRange ^ 2 then
				nearest = gap
				result[1] = r
			end
		end
	end
	return result
end

function Rules.use(user: Racer, racers: { Racer }, now: number): (string?, { Racer })
	local item = user.item
	if not item or now < 0 or user.out or user.finished or user.effect == "Net" then
		return nil, {}
	end
	local targets = Rules.targets(user, racers, now)
	if item ~= "Tar" and #targets == 0 then
		return nil, {}
	end
	for _, r in targets do
		r.effect = item
		r.endsAt = now + (Rules.duration :: { [string]: number })[item]
	end
	user.item = nil
	return item, targets
end

function Rules.landing(position: Vector3, history: { Vector3 }, front: number, clear: (Vector3) -> boolean): Vector3
	local remaining = 6
	local from = position
	for i = #history, 1, -1 do
		local delta = history[i] - from
		if delta.Magnitude >= remaining then
			local point = from + delta.Unit * remaining
			if math.sqrt(point.X ^ 2 + point.Z ^ 2) <= front - 8 and clear(point) then
				return point
			end
			break
		end
		remaining -= delta.Magnitude
		from = history[i]
	end
	return position
end

return Rules
