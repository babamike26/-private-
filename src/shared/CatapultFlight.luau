--!strict
local Flight = {}

Flight.WIND_TIME = 10
Flight.SPACE_AT = 50
Flight.MOON_AT = 85
Flight.SUN_AT = 120
Flight.HEAVEN_AT = 150
Flight.MAX_CRANKS = 200
Flight.MIN_APEX = 0.25
Flight.ORBIT_TIME = 3.2
Flight.HANG_TIME = 1.6
Flight.CHUTE_TIME = 5
Flight.GATES_TIME = 4.4
Flight.CLOUDS = 1.35
Flight.STAGES = { "Over Rome", "Outer space", "Past the Moon", "Around the Sun", "The Heavens" }

function Flight.apex(cranks: number): number
	local n = math.clamp(cranks, 0, Flight.MAX_CRANKS)
	if n <= Flight.SPACE_AT then
		return Flight.MIN_APEX + (2 - Flight.MIN_APEX) * n / Flight.SPACE_AT
	elseif n <= Flight.MOON_AT then
		return 2 + (n - Flight.SPACE_AT) / (Flight.MOON_AT - Flight.SPACE_AT)
	elseif n < Flight.SUN_AT then
		return 3 + (n - Flight.MOON_AT) / (Flight.SUN_AT - Flight.MOON_AT)
	elseif n < Flight.HEAVEN_AT then
		return 4
	end
	return 5
end

function Flight.stage(altitude: number): number
	return math.clamp(math.floor(altitude + 1e-6), 1, 5)
end

function Flight.times(apex: number): (number, number, number, number, number)
	local sling = apex >= 4 and apex < 5
	local orbit = if sling then Flight.ORBIT_TIME else 0
	local hang = if apex >= 5 then Flight.GATES_TIME elseif sling then 0 else Flight.HANG_TIME
	return 2.5 + 2.2 * apex, orbit, hang, 2 + 0.5 * apex, Flight.CHUTE_TIME
end

function Flight.duration(apex: number): number
	local rise, orbit, hang, fall, chute = Flight.times(apex)
	return rise + orbit + hang + fall + chute
end

function Flight.chuteAt(apex: number): number
	return math.min(0.45, apex * 0.6)
end

function Flight.phase(apex: number, t: number): (string, number)
	if t < 0 then
		return "wait", 0
	end
	local rise, orbit, hang, fall, chute = Flight.times(apex)
	local names = { "rise", "orbit", if apex >= 5 then "gates" else "hang", "fall", "chute" }
	for i, length in { rise, orbit, hang, fall, chute } do
		if t < length then
			return names[i], t / length
		end
		t -= length
	end
	return "done", 1
end

function Flight.altitude(apex: number, t: number): number
	local name, x = Flight.phase(apex, t)
	local open = Flight.chuteAt(apex)
	if name == "rise" then
		return apex * (1 - (1 - x) ^ 2.2)
	elseif name == "orbit" or name == "hang" or name == "gates" then
		return apex
	elseif name == "fall" then
		if apex >= 4 and apex < 5 then
			return open + (apex - open) * (1 - x) ^ 1.3
		end
		return open + (apex - open) * (1 - x * x)
	elseif name == "chute" then
		return open * (1 - x) ^ 1.3
	end
	return 0
end

function Flight.bodyHeight(altitude: number): number
	return 650 * (1 - math.exp(-1.4 * math.max(altitude, 0)))
end

function Flight.cameraHeight(altitude: number): number
	local over = math.max(altitude - 1, 0)
	return Flight.bodyHeight(altitude) + 3000 * over * over
end

function Flight.spaceHeight(altitude: number): number
	local over = math.max(altitude - Flight.CLOUDS, 0)
	return 150 + 700 * over * over
end

local EDGE_OF_SPACE = 62
local MOON = 238900
local SUN = 93000000
local LIGHT_YEAR = 5880000000000

function Flight.miles(altitude: number): number
	local a = math.clamp(altitude, 0, 5)
	if a <= 2 then
		return EDGE_OF_SPACE * (a / 2) ^ 2
	elseif a <= 3 then
		return EDGE_OF_SPACE * (MOON / EDGE_OF_SPACE) ^ (a - 2)
	elseif a <= 4 then
		return MOON * (SUN / MOON) ^ (a - 3)
	end
	return SUN * (LIGHT_YEAR / SUN) ^ (a - 4)
end

function Flight.distanceText(altitude: number): string
	local miles = Flight.miles(altitude)
	if miles < 1 then
		return `{math.floor(miles * 5280 / 10 + 0.5) * 10} feet`
	end
	local digits = tostring(math.floor(miles + 0.5))
	local out = ""
	while #digits > 3 do
		out = "," .. string.sub(digits, -3) .. out
		digits = string.sub(digits, 1, -4)
	end
	return digits .. out .. (if digits == "1" and out == "" then " mile" else " miles")
end

return Flight
