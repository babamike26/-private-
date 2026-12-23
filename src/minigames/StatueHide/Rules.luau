--!strict
local Rules = { reach = 10, cooldown = 1, stun = 3, glow = 2, moves = 3 }

function Rules.counts(players: number, fill: boolean)
	local seekers = math.max(1, math.ceil(players / 6))
	local botSeekers = if players == 1 and fill then 1 else 0
	local hiding = players - seekers + botSeekers
	local bots = if fill then math.max(0, 4 - hiding) else 0
	local total = hiding + bots
	local pads = math.clamp(total * 3, 18, 42)
	return seekers - botSeekers,
		botSeekers,
		bots,
		pads,
		math.min(math.round(pads * 0.6), math.max(0, pads - total - math.ceil(total / 2)))
end

function Rules.releasePoint(pad: Vector3)
	return pad + Vector3.new(pad.X, 0, pad.Z).Unit * 8
end

function Rules.inRange(d: Vector3)
	return math.abs(d.X) <= 4.5 and math.abs(d.Z) <= 4.5 and math.abs(d.Y) <= 5
end

function Rules.refill(gods: { number }, empty: { number }, target: number, randomGod: () -> number)
	for _ = #gods - #empty + 1, target do
		local i = table.remove(empty)
		if not i then
			break
		end
		gods[i] = randomGod()
	end
end

function Rules.phase(step: number)
	if step > 12 then
		return "End", 0
	end
	if step % 2 == 0 then
		return "Light", 20
	end
	return "Dark", if step == 1 then 10 else 5
end

function Rules.target(origin: Vector3, facing: Vector3, targets: { [number]: Vector3 }): number?
	local best, distance = nil, math.huge
	for i, pos in targets do
		local delta = pos - origin
		local d = delta.Magnitude
		if d <= Rules.reach and d < distance and (d == 0 or delta:Dot(facing) >= 0.5 * d) then
			best, distance = i, d
		end
	end
	return best
end

function Rules.winners(members: { any }): { any }
	local caughtAll = true
	for _, m in members do
		if not m.seeker then
			caughtAll = false
		end
	end
	local result = {}
	for _, m in members do
		if not m.ai and (not m.seeker or (caughtAll and m.first)) then
			table.insert(result, m.player)
		end
	end
	return result
end

return Rules
