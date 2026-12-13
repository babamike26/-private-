--!strict
-- NavalBattle (ModuleScript in ServerStorage > MiniGames)
-- WORK IN PROGRESS: so far this only plays the flood (and the drain afterwards). There is no gameplay yet,
-- so every round ends with no winner. Test it with the ServerStorage attribute ForceGame = "NavalBattle".
--
-- ===== History: the naumachia =====
-- A naumachia was a staged sea battle put on as a show. Augustus dug a huge basin across the Tiber for one
-- in 2 BC (a re-enactment of Athenians against Persians), and Claudius staged one on the Fucine Lake in AD 52.
-- At the opening of the Colosseum in AD 80, Emperor Titus held 100 days of games. Cassius Dio, writing about
-- a century later, says Titus suddenly filled the arena with water and staged a sea fight between the
-- "Corcyraeans" and the "Corinthians" (the Greek naval rivals whose clash in 433 BC led into the
-- Peloponnesian War). Dio adds that horses and bulls, trained to swim, were led into the water too.
-- Suetonius puts Titus's sea fight in Augustus's old basin instead, so historians still argue about how
-- much of it happened inside the arena. The poet Martial, who was there, writes about the arena turning
-- into a sea and back into dry land, faster than seems likely. The fighters were usually prisoners of war
-- or condemned criminals, split into two fleets named after famous navies of the past.
-- Nobody knows for sure how the arena was flooded: one idea is that water was brought in from a nearby
-- aqueduct. Domitian later built the underground rooms (the hypogeum) under the arena floor, which ended
-- floods in the Colosseum; after that, sea battles moved to a separate basin.
-- In this game, the water arrives the way the theory says: down the aqueduct cascade and out of the
-- sluice gates in the arena wall.
--
-- Gameplay ideas to pick from next: two fleets, Corcyra (blue) against Corinth (red); small biremes with a
-- bronze ram on the bow; boarding planks; swimming horses and bulls as hazards; the last ship afloat wins.
--
-- ===== The flood (uses the hidden water system already in the map; see the developer guide) =====
-- 1. The cascade: ChuteWater segments in Lobby.Colosseum.AqueductCascade light up from the top down,
--    then the Waterfall parts, Splash and Mist emitters.
-- 2. The sluice gates (Lobby.Colosseum.WaterInlets.SluiceGate) lift, and WaterStream + WaterPour start.
-- 3. AqueductCascade.FloodWater appears and rises from its floor level FLOOD_DEPTH studs, capped just under the arena wall top.
-- Cleanup runs everything backwards and puts every part, emitter and attribute back exactly as it was.
-- The pit doors stay closed: the water floods over the sand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NavalBattle = {}
NavalBattle.Name = "Naval Battle"
NavalBattle.Description = "By order of the Emperor, the Colosseum floods for a sea battle! (Work in progress)"

local CHUTE_STEP = 0.2 -- seconds between chute segments lighting up (the water running down the stands)
local FADE_TIME = 0.5 -- seconds for a water part to fade in or out
local GATE_TIME = 1.8 -- seconds for a sluice gate to lift or drop
local FILL_TIME = 24 -- seconds for the arena to fill to full depth
local HOLD_TIME = 6 -- seconds of full arena before the round ends (placeholder until there's gameplay)
local DRAIN_TIME = 8 -- seconds for the water to drain away after the round
local UPDATE_RATE = 10 -- water level updates per second (server side, as the guide suggests)
-- Heights are relative to the map, not absolute: the Colosseum has been moved since the guide was written,
-- so FloodWater's MaxY/FloorY attributes are out of date and are not used.
local FLOOD_DEPTH = 32 -- studs the water rises above its starting level (the sand)
local WALL_MARGIN = 1 -- the water stops at least this far below the top of the arena wall
local GATE_TO_WALL_TOP = 12 -- fallback: the wall top is this far above the sluice gates (24 -> 36 in the guide)
local FALLBACK_WALL_HEIGHT = 34 -- last fallback: wall top above the water's starting level
local DEFAULT_SHOW_MATERIAL = Enum.Material.Glass
local DEFAULT_SHOW_TRANSPARENCY = 0.25

type SavedPart = { part: BasePart, material: Enum.Material, transparency: number }
type SavedEmitter = { emitter: ParticleEmitter, enabled: boolean }
type Gate = { part: BasePart, closed: CFrame, open: CFrame, wasOpen: any }

-- ===== finding the water system =====
local function getColosseum(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	return lobby and lobby:FindFirstChild("Colosseum")
end

local function partsNamed(root: Instance?, name: string): { BasePart }
	local list = {}
	if root then
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == name then
				table.insert(list, d)
			end
		end
	end
	return list
end

local function emittersNamed(root: Instance?, name: string): { ParticleEmitter }
	local list = {}
	if root then
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("ParticleEmitter") and d.Name == name then
				table.insert(list, d)
			end
		end
	end
	return list
end

-- ===== showing and hiding water parts (remembers how they looked so cleanup can put them back) =====
local saved: { SavedPart } = {}
local savedEmitters: { SavedEmitter } = {}

local function showMaterialOf(part: BasePart): Enum.Material
	local value = part:GetAttribute("ShowMaterial")
	if typeof(value) == "EnumItem" then
		return value :: any
	elseif type(value) == "string" then
		local ok, material = pcall(function()
			return (Enum.Material :: any)[value]
		end)
		if ok and material then
			return material
		end
	end
	return DEFAULT_SHOW_MATERIAL
end

local function showTransparencyOf(part: BasePart): number
	local value = part:GetAttribute("ShowTransparency")
	return if type(value) == "number" then value else DEFAULT_SHOW_TRANSPARENCY
end

local function showPart(part: BasePart)
	table.insert(saved, { part = part, material = part.Material, transparency = part.Transparency })
	part.Material = showMaterialOf(part)
	part.Transparency = 1
	TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = showTransparencyOf(part) }):Play()
end

local function hidePart(part: BasePart)
	for _, s in ipairs(saved) do
		if s.part == part then
			TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
			task.delay(FADE_TIME, function()
				part.Material = s.material
				part.Transparency = s.transparency
			end)
			return
		end
	end
end

local function setEmitters(list: { ParticleEmitter }, on: boolean)
	for _, e in ipairs(list) do
		if on then
			table.insert(savedEmitters, { emitter = e, enabled = e.Enabled })
		end
		e.Enabled = on
	end
end

-- puts every part and emitter back to how it was before the round (instantly)
local function restoreAll()
	for _, s in ipairs(saved) do
		if s.part.Parent then
			s.part.Material = s.material
			s.part.Transparency = s.transparency
		end
	end
	for _, s in ipairs(savedEmitters) do
		s.emitter.Enabled = s.enabled
	end
	table.clear(saved)
	table.clear(savedEmitters)
end

-- ===== the flood surface =====
-- FloodWater is a big flat cylinder. This finds which of its axes points up, keeps its bottom where it is,
-- and stretches it upwards so the surface sits at the level asked for.
-- world Y of the highest point of a part, whatever its rotation
local function topY(part: BasePart): number
	local cf, s = part.CFrame, part.Size
	return cf.Position.Y
		+ (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
end

-- top of the arena wall: the Lobby.Colosseum.Walls "Podium" parts, else sluice gates + GATE_TO_WALL_TOP
local function findWallTop(colosseum: Instance?, gates: { Gate }, startLevel: number): number
	local walls = colosseum and colosseum:FindFirstChild("Walls")
	local best: number? = nil
	if walls then
		for _, d in ipairs(walls:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "Podium" then
				local y = topY(d)
				if not best or y > best then
					best = y
				end
			end
		end
	end
	if best then
		return best
	end
	for _, gate in ipairs(gates) do
		local y = gate.closed.Position.Y + GATE_TO_WALL_TOP
		if not best or y > best then
			best = y
		end
	end
	if best then
		return best
	end
	warn("Naval Battle: arena wall not found, using a fallback height")
	return startLevel + FALLBACK_WALL_HEIGHT
end

local function makeFlood(flood: BasePart)
	local cf = flood.CFrame
	local size = flood.Size
	local rotation = cf - cf.Position
	local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
	local up = 1
	for i, v in ipairs(axes) do
		if math.abs(v.Y) > math.abs(axes[up].Y) then
			up = i
		end
	end
	local thickness = if up == 1 then size.X elseif up == 2 then size.Y else size.Z
	local bottom = cf.Position.Y - thickness / 2
	local startLevel = cf.Position.Y + thickness / 2

	local function setLevel(y: number)
		local h = math.max(thickness, y - bottom)
		flood.Size = if up == 1
			then Vector3.new(h, size.Y, size.Z)
			elseif up == 2 then Vector3.new(size.X, h, size.Z)
			else Vector3.new(size.X, size.Y, h)
		flood.CFrame = CFrame.new(cf.Position.X, bottom + h / 2, cf.Position.Z) * rotation
	end

	local function reset()
		flood.Size = size
		flood.CFrame = cf
	end

	return startLevel, setLevel, reset
end

-- moves the water level from one height to another over some seconds, with smooth easing
local function animateLevel(
	setLevel: (number) -> (),
	from: number,
	to: number,
	seconds: number,
	onStep: ((number) -> ())?
)
	local steps = math.max(1, math.floor(seconds * UPDATE_RATE))
	for i = 1, steps do
		local t = i / steps
		local e = t * t * (3 - 2 * t)
		setLevel(from + (to - from) * e)
		if onStep then
			onStep(t)
		end
		task.wait(1 / UPDATE_RATE)
	end
end

function NavalBattle.Run(ctx: any): { Player }
	local colosseum = getColosseum()
	local cascade = colosseum and colosseum:FindFirstChild("AqueductCascade")
	local inlets = colosseum and colosseum:FindFirstChild("WaterInlets")
	local floodPart = cascade and cascade:FindFirstChild("FloodWater")
	if not (floodPart and floodPart:IsA("BasePart")) then
		warn("Naval Battle: Lobby.Colosseum.AqueductCascade.FloodWater not found, skipping the round")
		return {}
	end
	local flood: BasePart = floodPart

	-- chutes light up from the top of the stands downwards, like water running down
	local chutes = partsNamed(cascade, "ChuteWater")
	table.sort(chutes, function(a, b)
		return a.Position.Y > b.Position.Y
	end)
	local waterfalls = partsNamed(cascade, "Waterfall")
	local streams = partsNamed(inlets, "WaterStream")
	local splashes = emittersNamed(cascade, "Splash")
	local mist = emittersNamed(cascade, "Mist")
	local pours = emittersNamed(inlets, "WaterPour")

	-- sluice gates lift straight up by their own height, into the wall
	local gates: { Gate } = {}
	local focus = Vector3.zero
	for _, part in ipairs(partsNamed(inlets, "SluiceGate")) do
		local lift = part.Size.Y + 0.5
		table.insert(gates, {
			part = part,
			closed = part.CFrame,
			open = part.CFrame + Vector3.new(0, lift, 0),
			wasOpen = part:GetAttribute("Open"),
		})
		focus += part.Position
	end
	focus = if #gates > 0 then focus / #gates else flood.Position

	local startLevel, setLevel, resetFlood = makeFlood(flood)
	local wallTop = findWallTop(colosseum, gates, startLevel)
	local maxLevel = math.min(startLevel + FLOOD_DEPTH, wallTop - WALL_MARGIN)
	local level = startLevel

	-- everyone watches from the Emperor's Box: turn their cameras toward the water coming in
	local cameraFocus = ReplicatedStorage:FindFirstChild("CameraFocus")
	if cameraFocus and cameraFocus:IsA("RemoteEvent") then
		for _, player in ipairs(ctx.Players) do
			cameraFocus:FireClient(player, focus)
		end
	end

	local ok, err = pcall(function()
		ctx.SetStatus("By order of the Emperor, the arena will become a sea!")

		-- 1. water arrives from the aqueduct and runs down the stands
		for _, chute in ipairs(chutes) do
			showPart(chute)
			task.wait(CHUTE_STEP)
		end
		for _, fall in ipairs(waterfalls) do
			showPart(fall)
		end
		setEmitters(splashes, true)
		setEmitters(mist, true)

		-- 2. the sluice gates in the arena wall open
		ctx.SetStatus("Open the sluice gates!")
		for _, gate in ipairs(gates) do
			gate.part:SetAttribute("Open", true)
			TweenService:Create(gate.part, TweenInfo.new(GATE_TIME, Enum.EasingStyle.Sine), { CFrame = gate.open })
				:Play()
		end
		task.wait(GATE_TIME * 0.6)
		for _, stream in ipairs(streams) do
			showPart(stream)
		end
		setEmitters(pours, true)

		-- 3. the arena fills
		showPart(flood)
		animateLevel(
			function(y)
				level = y
				setLevel(y)
			end,
			startLevel,
			maxLevel,
			FILL_TIME,
			function(t)
				ctx.SetStatus(string.format("The Colosseum is flooding... %d%%", math.floor(t * 100)))
			end
		)

		-- the inflow stops once it's full
		setEmitters(pours, false)
		for _, stream in ipairs(streams) do
			hidePart(stream)
		end

		ctx.SetStatus("The arena is a sea! (Ships and gameplay coming soon)")
		task.wait(HOLD_TIME)
	end)
	if not ok then
		warn("Naval Battle error: " .. tostring(err))
	end

	-- reset after everyone has been moved back to the box: stop the water, close the gates, drain
	task.delay(0.5, function()
		local drained, drainErr = pcall(function()
			setEmitters(pours, false)
			setEmitters(splashes, false)
			setEmitters(mist, false)
			for _, stream in ipairs(streams) do
				hidePart(stream)
			end
			for i = #chutes, 1, -1 do
				hidePart(chutes[i])
			end
			for _, fall in ipairs(waterfalls) do
				hidePart(fall)
			end
			for _, gate in ipairs(gates) do
				TweenService
					:Create(gate.part, TweenInfo.new(GATE_TIME, Enum.EasingStyle.Sine), { CFrame = gate.closed })
					:Play()
			end
			animateLevel(setLevel, level, startLevel, DRAIN_TIME)
			hidePart(flood)
			task.wait(FADE_TIME + 0.1)
		end)
		if not drained then
			warn("Naval Battle cleanup error: " .. tostring(drainErr))
		end
		-- whatever happened above, everything ends exactly as it started
		resetFlood()
		for _, gate in ipairs(gates) do
			gate.part.CFrame = gate.closed
			gate.part:SetAttribute("Open", gate.wasOpen)
		end
		restoreAll()
	end)

	return {}
end

return NavalBattle
