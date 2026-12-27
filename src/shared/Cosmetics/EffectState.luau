--!strict
local EffectState = {}
export type Stamp = { frame: CFrame, start: number, index: number }
export type State = {
	trail: string?,
	stamps: { Stamp },
	serial: number,
	previous: Vector3?,
	lastIn: CFrame?,
	lastGrounded: CFrame?,
	ko: string?,
	burst: Stamp?,
	wonAt: number?,
	win: string?,
	pose: Stamp?,
}

function EffectState.new(): State
	return { stamps = {}, serial = 0 }
end

function EffectState.step(
	s: State,
	now: number,
	camera: Vector3,
	feet: CFrame?,
	round: string?,
	trail: string?,
	count: number,
	follow: boolean,
	ko: string?,
	win: string?,
	grounded: CFrame?
)
	local function near(frame: CFrame, range: number?)
		return (frame.Position - camera).Magnitude <= (range or 150)
	end
	if round ~= "won" then
		s.wonAt = nil
	elseif not s.wonAt then
		s.wonAt = now
	end
	if not feet or not win or not s.wonAt or now - s.wonAt >= 5 or not near(feet) then
		s.pose = nil
	elseif s.pose and s.win == win then
		s.pose.frame = feet
	else
		s.pose = { frame = feet, start = s.wonAt, index = 1 }
	end
	s.win = win
	local origin = s.lastGrounded or s.lastIn
	if round == "out" and origin and ko and near(origin, 350) then
		s.ko = ko
		s.burst = { frame = origin, start = now, index = 1 }
	elseif s.burst and (ko ~= s.ko or now - s.burst.start >= 2.5 or not near(s.burst.frame, 350) or round == "in") then
		s.burst = nil
		s.ko = nil
	end
	if round ~= "in" then
		s.lastIn = nil
		s.lastGrounded = nil
	elseif feet then
		s.lastIn = feet
		s.lastGrounded = grounded or s.lastGrounded
	end

	if not feet or not near(feet) then
		trail = nil
	end
	if trail ~= s.trail then
		table.clear(s.stamps)
		s.previous = nil
		s.trail = trail
	end
	if not trail or not feet then
		return
	end
	local stamps = s.stamps
	local last = stamps[#stamps]
	if follow then
		if last then
			last.frame = feet
		else
			table.insert(stamps, { frame = feet, start = now, index = 1 })
		end
		return
	end
	if grounded and (not s.previous or (s.previous - grounded.Position).Magnitude >= 1.5) then
		s.previous = grounded.Position
		s.serial += 1
		table.insert(stamps, { frame = grounded, start = now, index = s.serial })
	end
	for i = #stamps, 1, -1 do
		local stamp = stamps[i]
		if now - stamp.start >= 1.5 or not near(stamp.frame) then
			table.remove(stamps, i)
		end
	end
	while #stamps * count > 20 do
		table.remove(stamps, 1)
	end
end
return EffectState
