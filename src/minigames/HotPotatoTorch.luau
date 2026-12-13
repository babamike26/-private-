--!strict
-- HotPotatoTorch (ModuleScript in ServerStorage > MiniGames)
-- A lit torch floats out over the arena and drifts to a player. Whoever holds it passes it on by
-- touching someone else. The torch is on a hidden fuse: it ticks faster and burns bigger as it gets close,
-- and when it goes off, whoever is holding it is out. The torch then drifts over to the nearest player and
-- the fuse starts again. With a big crowd there are several torches at once. Last one standing wins.
-- The arena floor is not changed: everyone plays on the closed sand.

local RunService = game:GetService("RunService")

local HotPotatoTorch = {}
HotPotatoTorch.Name = "Hot Potato Torch"
HotPotatoTorch.Description = "Don't be holding the torch when it goes off! Touch someone to pass it on."

local PLAYERS_PER_TORCH = 6 -- one torch per this many players still in (at least one)
local FUSE_MIN, FUSE_MAX = 9, 16 -- seconds a torch burns before it goes off (random each time)
local PASS_RANGE = 4.5 -- studs between two players for the torch to pass
local PASS_HEIGHT = 5 -- and at most this far apart up and down
local CATCH_COOLDOWN = 0.75 -- seconds after getting the torch before you can pass it on
local NO_PASS_BACK = 1.5 -- seconds before the torch can go straight back to the player who passed it
local HOLDER_SPEED = 20 -- the holder runs a little faster than everyone else (normal is 16)
local FLY_TIME_MAX = 2.5 -- a drifting torch gives up and jumps to its player after this long
local FLY_PULL = 4 -- how quickly a drifting torch closes in (higher = snappier)
local START_DELAY = 3 -- countdown before the first torches appear
local ROUND_LIMIT = 240 -- safety limit in seconds
local SPAWN_MIN_R, SPAWN_MAX_R = 40, 190 -- players start on the sand between these distances from the centre

local TICK_SOUND = "rbxasset://sounds/electronicpingshort.wav"
local BOOM_SOUND = "rbxasset://sounds/collide.wav"
local WOOD = Color3.fromRGB(95, 62, 35)
local FLAME = Color3.fromRGB(255, 140, 40)

type Torch = {
	model: Model,
	stick: BasePart,
	head: BasePart,
	fire: Fire,
	light: PointLight,
	tick: Sound,
	holder: Player?,
	weld: WeldConstraint?,
	fuseStart: number,
	fuse: number,
	nextTick: number,
	caughtAt: number,
	lastGiver: Player?,
	lastGiveAt: number,
	flyingTo: Player?,
	flyStart: number,
	gone: boolean,
}

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- the hand a torch is held in (R15 RightHand, R6 Right Arm), else the root
local function getHand(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	for _, name in ipairs({ "RightHand", "Right Arm" }) do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part
		end
	end
	return getRoot(player)
end

local function makeTorch(parent: Instance, at: Vector3): Torch
	local model = Instance.new("Model")
	model.Name = "Torch"

	local stick = Instance.new("Part")
	stick.Name = "Stick"
	stick.Shape = Enum.PartType.Cylinder
	stick.Size = Vector3.new(2.6, 0.35, 0.35)
	stick.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
	stick.Color = WOOD
	stick.Material = Enum.Material.Wood
	stick.Anchored = true
	stick.CanCollide = false
	stick.CanTouch = false
	stick.CanQuery = false
	stick.Massless = true
	stick.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(0.8, 0.8, 0.8)
	head.CFrame = CFrame.new(at + Vector3.new(0, 1.4, 0))
	head.Color = FLAME
	head.Material = Enum.Material.Neon
	head.Anchored = true
	head.CanCollide = false
	head.CanTouch = false
	head.CanQuery = false
	head.Massless = true
	head.CastShadow = false
	head.Parent = model

	local headWeld = Instance.new("WeldConstraint")
	headWeld.Part0 = stick
	headWeld.Part1 = head
	headWeld.Parent = head

	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 9
	fire.Color = FLAME
	fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
	fire.Parent = head

	local light = Instance.new("PointLight")
	light.Color = FLAME
	light.Range = 10
	light.Brightness = 2
	light.Parent = head

	local tick = Instance.new("Sound")
	tick.SoundId = TICK_SOUND
	tick.Volume = 0.5
	tick.RollOffMaxDistance = 120
	tick.Parent = head

	model.PrimaryPart = stick
	model.Parent = parent

	return {
		model = model,
		stick = stick,
		head = head,
		fire = fire,
		light = light,
		tick = tick,
		holder = nil,
		weld = nil,
		fuseStart = 0,
		fuse = 0,
		nextTick = 0,
		caughtAt = 0,
		lastGiver = nil,
		lastGiveAt = 0,
		flyingTo = nil,
		flyStart = 0,
		gone = false,
	}
end

-- lets go of the torch: it stops following a hand and floats where it is
local function release(torch: Torch)
	if torch.weld then
		torch.weld:Destroy()
		torch.weld = nil
	end
	torch.stick.Anchored = true
	torch.head.Anchored = true
	torch.holder = nil
end

-- puts the torch in a player's hand, standing upright
local function attach(torch: Torch, player: Player): boolean
	local hand = getHand(player)
	if not hand then
		return false
	end
	release(torch)
	local root = getRoot(player)
	local look = root and root.CFrame.LookVector or Vector3.new(0, 0, -1)
	local base = hand.Position + Vector3.new(0, 0.9, 0) + Vector3.new(look.X, 0, look.Z) * 0.3
	torch.stick.Anchored = false
	torch.head.Anchored = false
	torch.model:PivotTo(CFrame.new(base) * CFrame.Angles(0, 0, math.pi / 2))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = torch.stick
	weld.Parent = torch.stick
	torch.weld = weld
	torch.holder = player
	torch.flyingTo = nil
	return true
end

local function boom(position: Vector3, parent: Instance)
	local explosion = Instance.new("Explosion")
	explosion.Position = position
	explosion.BlastRadius = 6
	explosion.BlastPressure = 0 -- looks like an explosion, pushes and breaks nothing
	explosion.DestroyJointRadiusPercent = 0
	explosion.Parent = parent
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.one
	holder.Position = position
	holder.Parent = parent
	local sound = Instance.new("Sound")
	sound.SoundId = BOOM_SOUND
	sound.Volume = 1
	sound.PlaybackSpeed = 0.6
	sound.Parent = holder
	sound:Play()
	task.delay(2, function()
		holder:Destroy()
	end)
end

function HotPotatoTorch.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas")
	local folder = Instance.new("Folder")
	folder.Name = "HotPotatoTorch"
	folder.Parent = arenas or workspace

	local torches: { Torch } = {}
	local savedSpeed: { [Player]: number } = {}
	local out: { [Player]: boolean } = {}
	local winners: { Player } = {}
	local connection: RBXScriptConnection? = nil

	local function holdsTorch(player: Player): boolean
		for _, torch in ipairs(torches) do
			if not torch.gone and (torch.holder == player or torch.flyingTo == player) then
				return true
			end
		end
		return false
	end

	local function alivePlayers(): { Player }
		local list = {}
		for _, player in ipairs(ctx.GetAlive()) do
			if not out[player] and getRoot(player) then
				table.insert(list, player)
			end
		end
		return list
	end

	local function setSpeed(player: Player, holding: boolean)
		local humanoid = getHumanoid(player)
		if not humanoid then
			return
		end
		if savedSpeed[player] == nil then
			savedSpeed[player] = humanoid.WalkSpeed
		end
		humanoid.WalkSpeed = if holding then HOLDER_SPEED else savedSpeed[player]
	end

	-- nearest player still in who isn't holding (or about to get) a torch
	local function nearestFree(from: Vector3, except: Player?): Player?
		local best: Player? = nil
		local bestDist = math.huge
		for _, player in ipairs(alivePlayers()) do
			if player ~= except and not holdsTorch(player) then
				local root = getRoot(player)
				if root then
					local d = (root.Position - from).Magnitude
					if d < bestDist then
						best, bestDist = player, d
					end
				end
			end
		end
		return best
	end

	local function startFuse(torch: Torch, now: number)
		torch.fuseStart = now
		torch.fuse = FUSE_MIN + math.random() * (FUSE_MAX - FUSE_MIN)
		torch.nextTick = now
	end

	-- the torch drifts through the air to a player, then lands in their hand with a fresh fuse
	local function sendTo(torch: Torch, player: Player, now: number)
		release(torch)
		torch.flyingTo = player
		torch.flyStart = now
	end

	local function giveTo(torch: Torch, player: Player, now: number)
		local previous = torch.holder
		if attach(torch, player) then
			if previous then
				setSpeed(previous, false)
				torch.lastGiver = previous
				torch.lastGiveAt = now
			end
			setSpeed(player, true)
			torch.caughtAt = now
		end
	end

	local function removeTorch(torch: Torch)
		if torch.holder then
			setSpeed(torch.holder, false)
		end
		torch.gone = true
		torch.model:Destroy()
	end

	local function wantedTorches(): number
		return math.max(1, math.floor(#alivePlayers() / PLAYERS_PER_TORCH))
	end

	local function activeTorches(): number
		local n = 0
		for _, torch in ipairs(torches) do
			if not torch.gone then
				n += 1
			end
		end
		return n
	end

	local ok, err = pcall(function()
		-- spread everyone out on the sand
		for _, player in ipairs(ctx.Players) do
			if ctx.IsAlive(player) then
				local angle = math.random() * math.pi * 2
				local r = SPAWN_MIN_R + math.random() * (SPAWN_MAX_R - SPAWN_MIN_R)
				local pos = Vector3.new(math.cos(angle) * r, floorY + 3, math.sin(angle) * r)
				ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
			end
		end
		for i = START_DELAY, 1, -1 do
			ctx.SetStatus("The torch is being lit... " .. i)
			task.wait(1)
		end

		-- the first torches rise from the middle of the arena and drift to the nearest players
		local now = os.clock()
		for _ = 1, wantedTorches() do
			local torch = makeTorch(folder, Vector3.new(0, floorY + 10, 0))
			table.insert(torches, torch)
			local target = nearestFree(torch.head.Position, nil)
			if target then
				sendTo(torch, target, now)
			else
				removeTorch(torch)
			end
		end

		local startTime = now
		local done = false
		connection = RunService.Heartbeat:Connect(function(dt: number)
			if done then
				return
			end
			local t = os.clock()
			for _, torch in ipairs(torches) do
				if torch.gone then
					continue
				end

				-- drifting toward a player
				local target = torch.flyingTo
				if target then
					local hand = if ctx.IsAlive(target) and not out[target] then getHand(target) else nil
					if not hand then
						-- that player is gone: pick someone else
						local nextPlayer = nearestFree(torch.head.Position, target)
						if nextPlayer then
							sendTo(torch, nextPlayer, t)
						else
							removeTorch(torch)
						end
						continue
					end
					local goal = hand.Position + Vector3.new(0, 1.5, 0)
					local pos = torch.stick.Position
					local newPos = pos + (goal - pos) * math.min(1, dt * FLY_PULL)
					-- a little bob and spin so it looks alive while it floats
					local spin = CFrame.Angles(0, t * 4, 0)
					torch.model:PivotTo(CFrame.new(newPos) * spin * CFrame.Angles(0, 0, math.pi / 2))
					if (goal - newPos).Magnitude < 2 or t - torch.flyStart > FLY_TIME_MAX then
						giveTo(torch, target, t)
						startFuse(torch, t)
					end
					continue
				end

				local holder = torch.holder
				if not holder or not ctx.IsAlive(holder) or out[holder] or not torch.stick.Parent then
					-- the holder left or the torch fell off: drift to the next player, fuse carries on
					local nextPlayer = nearestFree(torch.head.Position, holder)
					if nextPlayer then
						sendTo(torch, nextPlayer, t)
					else
						removeTorch(torch)
					end
					continue
				end

				-- the fuse: ticks faster and the flame grows as it burns down
				local progress = math.clamp((t - torch.fuseStart) / torch.fuse, 0, 1)
				torch.fire.Size = 3 + progress * 7
				torch.light.Range = 10 + progress * 10
				if t >= torch.nextTick then
					torch.tick.PlaybackSpeed = 1 + progress * 0.8
					torch.tick:Play()
					torch.nextTick = t + (0.9 - progress * 0.78)
				end

				if progress >= 1 then
					-- BOOM: the holder is out, the torch drifts to the nearest player
					local at = torch.head.Position
					boom(at, folder)
					out[holder] = true
					setSpeed(holder, false)
					release(torch)
					ctx.Eliminate(holder)
					ctx.SetStatus(holder.DisplayName .. " was holding the torch!")
					if activeTorches() > wantedTorches() then
						removeTorch(torch) -- fewer players now: fewer torches
					else
						local nextPlayer = nearestFree(at, holder)
						if nextPlayer then
							sendTo(torch, nextPlayer, t)
						else
							removeTorch(torch)
						end
					end
					continue
				end

				-- passing: touch someone without a torch to hand it over
				if t - torch.caughtAt >= CATCH_COOLDOWN then
					local root = getRoot(holder)
					if root then
						for _, other in ipairs(alivePlayers()) do
							if other ~= holder and not holdsTorch(other) then
								local backTooSoon = other == torch.lastGiver and t - torch.lastGiveAt < NO_PASS_BACK
								local otherRoot = getRoot(other)
								if otherRoot and not backTooSoon then
									local d = otherRoot.Position - root.Position
									if
										Vector3.new(d.X, 0, d.Z).Magnitude <= PASS_RANGE
										and math.abs(d.Y) <= PASS_HEIGHT
									then
										giveTo(torch, other, t)
										break
									end
								end
							end
						end
					end
				end
			end
		end)

		-- the round: runs until one player is left (or nobody, in a solo game)
		local nextStatus = 0
		while true do
			task.wait(0.1)
			local alive = alivePlayers()
			local solo = ctx.StartCount < 2
			if (not solo and #alive <= 1) or #alive == 0 then
				break
			end
			if os.clock() - startTime > ROUND_LIMIT then
				break
			end
			if activeTorches() == 0 then
				-- every torch fizzled (players left): light a new one
				local torch = makeTorch(folder, Vector3.new(0, floorY + 10, 0))
				table.insert(torches, torch)
				local target = nearestFree(torch.head.Position, nil)
				if target then
					sendTo(torch, target, os.clock())
				else
					removeTorch(torch)
				end
			end
			if os.clock() >= nextStatus then
				nextStatus = os.clock() + 1
				local names = {}
				for _, torch in ipairs(torches) do
					if not torch.gone and torch.holder then
						table.insert(names, torch.holder.DisplayName)
					end
				end
				local who = if #names > 0 then "Torch: " .. table.concat(names, ", ") else "The torch is on its way..."
				ctx.SetStatus(string.format("%s  |  %d left", who, #alive))
			end
		end
		done = true

		winners = if ctx.StartCount >= 2 then alivePlayers() else {}
		if #winners == 1 then
			ctx.SetStatus(winners[1].DisplayName .. " survived the torch!")
		elseif #winners > 1 then
			ctx.SetStatus("Time's up! The survivors win!")
		else
			ctx.SetStatus("The torch got everyone!")
		end
		task.wait(2)
	end)
	if not ok then
		warn("Hot Potato Torch error: " .. tostring(err))
	end

	-- cleanup: put walk speeds back, remove the torches
	if connection then
		connection:Disconnect()
	end
	for _, torch in ipairs(torches) do
		if not torch.gone then
			removeTorch(torch)
		end
	end
	for player, speed in pairs(savedSpeed) do
		local humanoid = player.Parent and getHumanoid(player)
		if humanoid then
			humanoid.WalkSpeed = speed
		end
	end
	folder:Destroy()

	return winners
end

return HotPotatoTorch
