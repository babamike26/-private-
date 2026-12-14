-- RaceToTheEnd (ModuleScript in ServerStorage > MiniGames)
-- A short obby. First to touch the golden pad wins. Falling or touching red sends you back to the start.

local TestBots = require(game:GetService("ReplicatedStorage"):WaitForChild("TestBots")) -- Studio-only fake test players

local Race = {}
Race.Name = "Race to the End"
Race.Description = "First to the golden pad wins! Touch the sand or the red and you go back to the start."

local TIME_LIMIT = 90
local ORIGIN = Vector3.new(0, 10, 115) -- low course across the arena floor; touching the sand sends you back
local PLATFORMS = 16

local function makePart(parent, name, size, position, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function Race.Run(ctx)
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("RaceArena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Model")
	arena.Name = "RaceArena"
	arena.Parent = arenas

	local start = makePart(arena, "Start", Vector3.new(24, 2, 24), ORIGIN, Color3.fromRGB(80, 170, 255))
	local barrier = makePart(arena, "StartBarrier", Vector3.new(24, 12, 1), ORIGIN + Vector3.new(0, 7, -12), Color3.fromRGB(255, 255, 255), Enum.Material.ForceField)
	barrier.Transparency = 0.5

	local function sendToStart(player)
		local spot = start.Position + Vector3.new(math.random(-8, 8), 5, math.random(-4, 8))
		ctx.Teleport(player, CFrame.new(spot))
	end

	-- The course runs toward -Z so players start out facing it
	-- Build the course: platforms going forward with small gaps, side shifts and height changes
	local rng = Random.new()
	local z = 12
	local y = 0
	local cooldown = {}
	for i = 1, PLATFORMS do
		local gap = rng:NextNumber(3, 6)
		local size = rng:NextInteger(6, 9)
		z += gap + size / 2
		y = math.clamp(y + rng:NextInteger(-1, 1), -4, 8)
		local x = rng:NextInteger(-4, 4)
		local platform = makePart(arena, "Step" .. i, Vector3.new(size, 1, size), ORIGIN + Vector3.new(x, y, -z), Color3.fromHSV(i / PLATFORMS, 0.55, 1))
		z += size / 2

		-- Every 4th platform gets a red strip you have to jump over
		if i % 4 == 0 then
			local kill = makePart(arena, "KillBrick", Vector3.new(size, 0.4, 1.5), platform.Position + Vector3.new(0, 0.7, 0), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
			kill.CanCollide = false
			kill.Touched:Connect(function(hit)
				local player = TestBots.playerFromCharacter(hit.Parent)
				if player and ctx.IsAlive(player) and not cooldown[player] then
					cooldown[player] = true
					sendToStart(player)
					task.delay(1, function()
						cooldown[player] = nil
					end)
				end
			end)
		end
	end

	local finish = makePart(arena, "Finish", Vector3.new(20, 2, 20), ORIGIN + Vector3.new(0, y, -(z + 15)), Color3.fromRGB(60, 60, 70))
	local pad = makePart(arena, "FinishPad", Vector3.new(10, 0.4, 10), finish.Position + Vector3.new(0, 1.2, 0), Color3.fromRGB(255, 215, 0), Enum.Material.Neon)
	pad.CanCollide = false

	local winner = nil
	pad.Touched:Connect(function(hit)
		if winner then
			return
		end
		local player = TestBots.playerFromCharacter(hit.Parent)
		if player and ctx.IsAlive(player) then
			winner = player
		end
	end)

	for _, player in ipairs(ctx.Players) do
		sendToStart(player)
	end
	for i = 3, 1, -1 do
		ctx.SetStatus("Race starts in " .. i .. "...")
		task.wait(1)
	end
	barrier:Destroy()
	ctx.SetStatus("GO!")

	local timeLeft = TIME_LIMIT
	while timeLeft > 0 and not winner and #ctx.GetAlive() > 0 do
		for _, player in ipairs(ctx.GetAlive()) do
			local root = ctx.GetRoot(player)
			if root and root.Position.Y < ORIGIN.Y - 5 then -- touched the sand
				sendToStart(player)
			end
		end
		if timeLeft < TIME_LIMIT - 1 then
			ctx.SetStatus("Race to the End | " .. math.ceil(timeLeft) .. "s")
		end
		task.wait(0.1)
		timeLeft -= 0.1
	end

	arena:Destroy()
	if winner then
		return { winner }
	end
	return {}
end

return Race
