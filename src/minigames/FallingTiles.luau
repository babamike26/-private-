-- FallingTiles (ModuleScript in ServerStorage > MiniGames)
-- Three round layers of Roman mosaic tiles over the lava pit in the middle of the arena.
-- When the round starts, the arena floor slides open to reveal the lava below.
-- Step on a tile and it turns red, shakes and cracks, then crumbles away in a puff of dust.
-- Fall into the lava and you're out. Last one standing wins.
-- (This game is allowed to change the arena floor: it opens the pit doors and closes them again.)

local Debris = game:GetService("Debris")

local FallingTiles = {}
FallingTiles.Name = "Falling Tiles"
FallingTiles.Description = "The floor opens over lava! Tiles crumble after you step on them. Last one standing wins!"

local TIME_LIMIT = 90
local ORIGIN = Vector3.new(0, 56, 0) -- top layer; each layer below sits LAYER_GAP lower (56, 34, 12)
local LAYERS = 3
local LAYER_GAP = 22
local TILE = 5              -- tile size in studs
local BOARD_RADIUS = 50     -- tiles fill a circle this big (the lava pit reaches 109 from the middle)
local FALL_DELAY = 0.6      -- seconds between stepping on a tile and it crumbling (Medium)
local LAVA_Y = -40         -- lava surface in the pit under the arena
local LAVA_TOUCH = LAVA_Y + 4 -- a player's middle is this low when their feet hit the lava
local BURN_TIME = 1.2       -- seconds spent burning in the lava before being taken out
local SPLASH_SOUND = "rbxasset://sounds/splat.wav"
local OUT_HEIGHT = 5        -- fall below this height (lava, or the sand at the edge) and you're out
local DOOR_OPEN_TIME = 4    -- seconds for the floor to slide open
local DOOR_CLOSE_TIME = 3.5

local GOLD = Color3.fromRGB(212, 175, 55)
local RED = Color3.fromRGB(150, 30, 30)
local MARBLE = Color3.fromRGB(236, 231, 220)
local TERRACOTTA = Color3.fromRGB(175, 95, 55)
local LAPIS = Color3.fromRGB(45, 65, 120)
local PORPHYRY = Color3.fromRGB(105, 40, 85) -- imperial purple stone
local WARNING = Color3.fromRGB(255, 60, 40)
local DUST = Color3.fromRGB(222, 192, 140)
local CRACK_SOUND = "rbxasset://sounds/collide.wav"

-- Picks a mosaic color for a tile so the board forms rings and rays
local LAYER_COLORS = {
	{ ring = GOLD, accent = PORPHYRY }, -- top (Y 56)
	{ ring = GOLD, accent = TERRACOTTA }, -- middle (Y 34)
	{ ring = RED, accent = LAPIS }, -- bottom (Y 12)
}

local function mosaicColor(x, z, layer)
	local d = math.sqrt(x * x + z * z)
	if d < TILE * 1.2 then
		return GOLD
	end
	local ring = math.floor(d / (TILE * 1.5))
	local spoke = math.floor((math.atan2(z, x) + math.pi) / (math.pi / 6))
	-- each layer has its own ring and accent colours: top porphyry, middle terracotta, bottom red and lapis
	local palette = LAYER_COLORS[layer + 1] or LAYER_COLORS[#LAYER_COLORS]
	if ring % 3 == 0 then
		return palette.ring
	end
	if (spoke + ring) % 2 == 0 then
		return MARBLE
	end
	return palette.accent
end

-- ===== The arena floor doors over the lava pit =====
local function getDoors()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local floor = col and col:FindFirstChild("Floor")
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	return doors
end

-- amount 0 = closed, 1 = fully open. The doors first drop, then slide away under the sand.
local function placeDoors(doors, amount)
	for _, door in ipairs(doors) do
		local closed = door:GetAttribute("ClosedPivot")
		local dir = door:GetAttribute("SlideX") or 1
		local drop = math.min(1, amount * 3) * 3.2
		local slide = math.max(0, (amount - 1 / 3) * 1.5) * (door:GetAttribute("SlideDist") or 50)
		door:PivotTo(closed + Vector3.new(dir * slide, -drop, 0))
	end
end

local function setLavaLights(on)
	local floor = workspace.Lobby.Colosseum.Floor
	local pit = floor:FindFirstChild("LavaPit")
	if pit then
		pit:SetAttribute("Open", on)
		for _, l in ipairs(pit:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Enabled = on
			end
		end
	end
end

local function moveDoors(open, seconds)
	local doors = getDoors()
	if open then
		setLavaLights(true)
	end
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		local eased = t * t * (3 - 2 * t)
		placeDoors(doors, open and eased or (1 - eased))
		task.wait(1 / 30)
	end
	if not open then
		setLavaLights(false)
	end
end

-- ===== Tile effects =====
local function dustPuff(position)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.Position = position
	holder.Parent = workspace
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(DUST)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 4) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(0.7, 1.1)
	e.Speed = NumberRange.new(2, 5)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rate = 0
	e.Parent = holder
	e:Emit(10)
	Debris:AddItem(holder, 2)
end

local function crumble(tile, originalColor)
	if tile:GetAttribute("Triggered") then
		return
	end
	tile:SetAttribute("Triggered", true)
	local base = tile.CFrame
	tile.Color = WARNING -- warning: about to drop
	local sound = Instance.new("Sound")
	sound.SoundId = CRACK_SOUND
	sound.Volume = 0.5
	sound.PlaybackSpeed = 0.6 + math.random() * 0.3
	sound.Parent = tile
	sound:Play()
	task.spawn(function()
		-- shake
		local start = os.clock()
		while os.clock() - start < FALL_DELAY and tile.Parent do
			tile.CFrame = base
				* CFrame.new((math.random() - 0.5) * 0.25, 0, (math.random() - 0.5) * 0.25)
				* CFrame.Angles(math.rad((math.random() - 0.5) * 4), 0, math.rad((math.random() - 0.5) * 4))
			task.wait(0.05)
		end
		if not tile.Parent then
			return
		end
		dustPuff(base.Position)
		-- break into 4 falling chunks
		local s = tile.Size
		for cx = -1, 1, 2 do
			for cz = -1, 1, 2 do
				local chunk = Instance.new("Part")
				chunk.Size = Vector3.new(s.X / 2 - 0.15, s.Y, s.Z / 2 - 0.15)
				chunk.CFrame = base * CFrame.new(cx * s.X / 4, 0, cz * s.Z / 4)
				chunk.Color = originalColor:Lerp(WARNING, 0.4)
				chunk.Material = tile.Material
				chunk.CanCollide = false
				chunk.CanQuery = false
				chunk.CanTouch = false
				chunk.Anchored = false
				chunk.Parent = tile.Parent
				pcall(function()
					chunk:SetNetworkOwner(nil)
				end)
				chunk.AssemblyLinearVelocity = Vector3.new(cx * 3, -4, cz * 3)
				chunk.AssemblyAngularVelocity = Vector3.new(math.random(-4, 4), math.random(-4, 4), math.random(-4, 4))
				Debris:AddItem(chunk, 3)
			end
		end
		tile:Destroy()
	end)
end

-- Fiery splash where a player lands in the lava, and sets them on fire
local function lavaSplash(root)
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	holder.Position = Vector3.new(root.Position.X, LAVA_Y + 0.5, root.Position.Z)
	holder.Parent = workspace
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 100), Color3.fromRGB(255, 70, 10))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.8, 0.1)
	sparks.Lifetime = NumberRange.new(0.6, 1.3)
	sparks.Speed = NumberRange.new(22, 40)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	sparks.Parent = holder
	sparks:Emit(50)
	local blob = Instance.new("ParticleEmitter")
	blob.Texture = "rbxasset://textures/particles/fire_main.dds"
	blob.Color = ColorSequence.new(Color3.fromRGB(255, 150, 40), Color3.fromRGB(255, 50, 0))
	blob.LightEmission = 0.8
	blob.Size = NumberSequence.new(4, 9)
	blob.Transparency = NumberSequence.new(0.1, 1)
	blob.Lifetime = NumberRange.new(0.5, 1)
	blob.Speed = NumberRange.new(8, 16)
	blob.SpreadAngle = Vector2.new(70, 70)
	blob.EmissionDirection = Enum.NormalId.Top
	blob.Rate = 0
	blob.Parent = holder
	blob:Emit(20)
	local flash = Instance.new("PointLight")
	flash.Color = Color3.fromRGB(255, 140, 40)
	flash.Range = 30
	flash.Brightness = 6
	flash.Parent = holder
	local sound = Instance.new("Sound")
	sound.SoundId = SPLASH_SOUND
	sound.Volume = 1
	sound.PlaybackSpeed = 0.55
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 2.5)
	local fire = Instance.new("Fire")
	fire.Name = "LavaFire"
	fire.Size = 8
	fire.Heat = 15
	fire.Parent = root
end

function FallingTiles.Run(ctx)
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("FallingTilesArena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Model")
	arena.Name = "FallingTilesArena"
	arena.Parent = arenas

	-- Build the three round mosaic boards
	local active = false
	local spots = {}
	for layer = 0, LAYERS - 1 do
		for x = -BOARD_RADIUS, BOARD_RADIUS, TILE do
			for z = -BOARD_RADIUS, BOARD_RADIUS, TILE do
				if math.sqrt(x * x + z * z) <= BOARD_RADIUS then
					local color = mosaicColor(x, z, layer)
					local tile = Instance.new("Part")
					tile.Name = "Tile"
					tile.Anchored = true
					tile.Size = Vector3.new(TILE - 0.25, 1, TILE - 0.25)
					tile.Position = ORIGIN + Vector3.new(x, -layer * LAYER_GAP, z)
					tile.Color = color
					tile.Material = Enum.Material.Marble
					tile.TopSurface = Enum.SurfaceType.Smooth
					tile.BottomSurface = Enum.SurfaceType.Smooth
					tile.Parent = arena
					if layer == 0 and math.sqrt(x * x + z * z) <= BOARD_RADIUS - TILE then
						table.insert(spots, tile.Position)
					end
					local triggered = false
					tile.Touched:Connect(function(hit)
						if not active or triggered then
							return
						end
						if not hit.Parent or not hit.Parent:FindFirstChildOfClass("Humanoid") then
							return
						end
						triggered = true
						crumble(tile, color)
					end)
				end
			end
		end
	end

	-- Put players on random tiles of the top board
	for _, player in ipairs(ctx.Players) do
		local spot = spots[math.random(1, #spots)]
		ctx.Teleport(player, CFrame.new(spot + Vector3.new(0, 5, 0)))
	end

	-- Open the arena floor to reveal the lava during the countdown
	task.spawn(moveDoors, true, DOOR_OPEN_TIME)
	for i = 3, 1, -1 do
		ctx.SetStatus("The floor is opening... " .. i)
		task.wait(1)
	end
	active = true
	local burning = {}
	local roundOver = false

	local ok, err = pcall(function()
		local timeLeft = TIME_LIMIT
		while timeLeft > 0 and ctx.ShouldContinue() do
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				-- also crumble the tile under anyone standing still
				if root then
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Include
					params.FilterDescendantsInstances = { arena }
					local hit = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params)
					if hit and hit.Instance.Name == "Tile" then
						crumble(hit.Instance, hit.Instance.Color)
					end
				end
				if not root then
					ctx.Eliminate(player)
				elseif burning[player] then
					-- already in the lava; taken out when the burn finishes
				elseif root.Position.Y < LAVA_TOUCH then
					burning[player] = true
					lavaSplash(root)
					task.delay(BURN_TIME, function()
						local f = root:FindFirstChild("LavaFire")
						if f then f:Destroy() end
						if not roundOver and ctx.IsAlive(player) then
							ctx.Eliminate(player)
						end
					end)
				elseif root.Position.Y < OUT_HEIGHT and Vector2.new(root.Position.X, root.Position.Z).Magnitude > 105 then
					ctx.Eliminate(player) -- landed on the sand outside the pit
				end
			end
			ctx.SetStatus("Falling Tiles | " .. #ctx.GetAlive() .. " left | " .. math.ceil(timeLeft) .. "s")
			task.wait(0.25)
			timeLeft -= 0.25
		end
	end)
	if not ok then
		warn("Falling Tiles error: " .. tostring(err))
	end

	roundOver = true
	local winners = {}
	for _, p in ipairs(ctx.GetAlive()) do
		if not burning[p] then
			table.insert(winners, p)
		end
	end
	arena:Destroy()
	-- Close the floor again once everyone has been moved back to the box
	task.delay(0.5, moveDoors, false, DOOR_CLOSE_TIME)
	return winners
end

return FallingTiles
