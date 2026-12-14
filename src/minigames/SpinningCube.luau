--!strict
-- SpinningCube (ModuleScript in ServerStorage > MiniGames)
-- A huge stone cube hangs over the arena centre on an axle. Everyone starts on its top face. The pit doors
-- swing open underneath (lava below). The cube starts turning slowly around its horizontal axle and speeds up
-- over the round: keep running to stay on top as the faces roll over. Fall into the pit and you're out.
-- Last player standing wins; at the time limit everyone still up wins.
-- The cube is a real physics part turned by a HingeConstraint motor, so its surface carries players with it.
-- It belongs to the server (network owner) so everyone sees it turn the same way.
-- The pit doors open like Chariot Dodge's trap doors (code copied from ChariotDodge) and close in cleanup,
-- ending exactly at ClosedPivot.

local SpinningCube = {}
SpinningCube.Name = "Spinning Cube"
SpinningCube.Description = "Everyone's on top of a giant spinning cube over the lava pit! Keep running or fall in!"

-- round
local COUNTDOWN = 3
local DOOR_TIME = 2.5
local ROUND_LIMIT = 120
local SPIN_START = 0.15 -- radians per second at the start (the top face moves at about 2 studs a second)
local SPIN_END = 1.6 -- after RAMP_TIME (about 24 studs a second at the edge: faster than a player can run)
local RAMP_TIME = 100
local REVERSE_EVERY = 25 -- the spin changes direction this often (it slows to a stop and back up first)
local REVERSE_TIME = 2 -- seconds to slow down and speed back up the other way
local OUT_BELOW = -30 -- a player whose root drops below this has fallen into the pit (lava at -40)
local CHECK_RATE = 10

-- the cube
local SIZE = 30
local CENTER = Vector3.new(0, 36, 0) -- top face at 51, well above the arena wall's lower seats
local STONE = Color3.fromRGB(196, 178, 146)
local STONE_DARK = Color3.fromRGB(150, 132, 104)
local GOLD = Color3.fromRGB(212, 170, 60)


-- ===== pit doors =====
local function getFloor(): Instance?
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	return col and col:FindFirstChild("Floor")
end

local function getDoors(): { Model }
	local floor = getFloor()
	local doors = {}
	if floor then
		for _, name in ipairs({ "PitDoorA", "PitDoorB" }) do
			local door = floor:FindFirstChild(name)
			if door and door:IsA("Model") and door:GetAttribute("ClosedPivot") then
				table.insert(doors, door)
			end
		end
	end
	return doors
end

local function setPitOpen(on: boolean)
	local floor = getFloor()
	local pit = floor and floor:FindFirstChild("LavaPit")
	if pit then
		pit:SetAttribute("Open", on)
		for _, l in ipairs(pit:GetDescendants()) do
			if l:IsA("PointLight") then
				l.Enabled = on
			end
		end
	end
end

-- ===== trap-door doors (this game only) =====
-- Each door half is hinged on its outer edge (at the pit wall): the centre seam drops open, the door
-- swings down flat against the wall, then sinks into the lava. amount: 0 = closed,
-- 0..0.5 = swinging down, 0.5..1 = sinking. Closing plays it backwards and ends exactly at ClosedPivot.
type DoorInfo = { door: Model, closed: CFrame, hinge: CFrame, axis: Vector3 }

-- World-space bounds of a model (its own bounding box can be turned sideways when the parts are rotated).
local function worldBounds(model: Model): (Vector3, Vector3)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local c, sz, cf = p.Position, p.Size, p.CFrame
			local e = Vector3.new(
				(math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z) / 2,
				(math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2,
				(math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z) / 2
			)
			mn = mn:Min(c - e)
			mx = mx:Max(c + e)
		end
	end
	return mn, mx
end

local function doorInfos(): { DoorInfo }
	local infos = {}
	for _, door in ipairs(getDoors()) do
		local closed = door:GetAttribute("ClosedPivot") :: CFrame
		door:PivotTo(closed)
		local mn, mx = worldBounds(door)
		-- this half lies on the side its centre points to; the hinge is its farthest edge on that side
		local centre = (mn + mx) / 2
		local out = Vector3.new(centre.X, 0, centre.Z)
		out = out.Magnitude > 0.1 and out.Unit or Vector3.new(1, 0, 0)
		local reach = -math.huge
		for _, x in ipairs({ mn.X, mx.X }) do
			for _, z in ipairs({ mn.Z, mx.Z }) do
				reach = math.max(reach, out:Dot(Vector3.new(x, 0, z)))
			end
		end
		local hingePos = out * reach + Vector3.new(0, mx.Y, 0)
		table.insert(infos, { door = door, closed = closed, hinge = CFrame.new(hingePos), axis = out:Cross(Vector3.yAxis) })
	end
	return infos
end

local function placeTrapDoors(infos: { DoorInfo }, amount: number)
	for _, d in ipairs(infos) do
		local swing = math.clamp(amount * 2, 0, 1)
		local sink = math.clamp(amount * 2 - 1, 0, 1)
		-- hinged on the outer edge, a positive angle about (out x up) drops the seam (measured in Studio)
		local rot = d.hinge * CFrame.fromAxisAngle(d.axis, math.rad(90) * (swing * swing)) * d.hinge:Inverse()
		d.door:PivotTo((rot * d.closed) - Vector3.new(0, 70 * sink * sink, 0))
	end
end

local function moveTrapDoors(infos: { DoorInfo }, open: boolean, seconds: number)
	local steps = math.max(1, math.floor(seconds * 30))
	for i = 1, steps do
		local t = i / steps
		placeTrapDoors(infos, open and t or (1 - t))
		task.wait(1 / 30)
	end
	if not open then
		for _, d in ipairs(infos) do
			d.door:PivotTo(d.closed)
		end
	end
end

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- the cube: a sandstone block with gold-trimmed edges, darker stone panels on its faces, and a bronze
-- axle sticking out of each end. Everything is welded to the cube itself.
local function buildCube(parent: Instance): (Model, Part, Part)
	local model = Instance.new("Model")
	model.Name = "Cube"
	local cube = block(model, "CubeBody", Vector3.one * SIZE, CFrame.new(CENTER), STONE, Enum.Material.Sandstone)
	cube.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.9, 0, 1, 1) -- grippy, no bounce
	local h = SIZE / 2
	-- gold trim along the 12 edges (no collision: the faces stay flat to run on)
	local t = 0.8
	for _, axis in ipairs({ "X", "Y", "Z" }) do
		for _, a in ipairs({ -1, 1 }) do
			for _, b in ipairs({ -1, 1 }) do
				local size, pos
				if axis == "X" then
					size, pos = Vector3.new(SIZE + 0.2, t, t), Vector3.new(0, a * h, b * h)
				elseif axis == "Y" then
					size, pos = Vector3.new(t, SIZE + 0.2, t), Vector3.new(a * h, 0, b * h)
				else
					size, pos = Vector3.new(t, t, SIZE + 0.2), Vector3.new(a * h, b * h, 0)
				end
				local p = block(model, "Trim", size, CFrame.new(CENTER + pos), GOLD, Enum.Material.Metal)
				p.CanCollide = false
			end
		end
	end
	-- a darker panel inset on each of the four faces that roll (no collision)
	for _, f in ipairs({
		{ Vector3.new(0, h, 0), Vector3.new(SIZE - 8, 0.2, SIZE - 8) },
		{ Vector3.new(0, -h, 0), Vector3.new(SIZE - 8, 0.2, SIZE - 8) },
		{ Vector3.new(0, 0, h), Vector3.new(SIZE - 8, SIZE - 8, 0.2) },
		{ Vector3.new(0, 0, -h), Vector3.new(SIZE - 8, SIZE - 8, 0.2) },
	}) do
		local p = block(model, "Panel", f[2], CFrame.new(CENTER + f[1] * 1.005), STONE_DARK, Enum.Material.Sandstone)
		p.CanCollide = false
		p.CanQuery = false
	end
	-- axle stubs on the two ends (the cube turns around the X axis)
	for _, s in ipairs({ -1, 1 }) do
		local p = block(model, "AxleCap", Vector3.new(3, 5, 5), CFrame.new(CENTER + Vector3.new(s * (h + 1.5), 0, 0)) * CFrame.Angles(0, 0, 0), Color3.fromRGB(150, 95, 50), Enum.Material.Metal)
		p.Shape = Enum.PartType.Cylinder
		p.CanCollide = false
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= cube then
			local w = Instance.new("WeldConstraint")
			w.Part0 = cube
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
	-- the fixed axle the cube turns on (invisible, anchored, inside the cube)
	local axle = block(model, "Axle", Vector3.new(2, 2, 2), CFrame.new(CENTER), STONE, Enum.Material.Metal)
	axle.Transparency = 1
	axle.CanCollide = false
	axle.CanQuery = false
	model.PrimaryPart = cube
	model.Parent = parent
	return model, cube, axle
end

function SpinningCube.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("SpinningCube")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "SpinningCube"
	folder.Parent = arenas

	local _model, cube, axle = buildCube(folder)
	-- hinge along the X axis (an attachment's hinge axis is its own X direction)
	local a0 = Instance.new("Attachment")
	a0.Name = "AxleAttachment"
	a0.Parent = axle
	local a1 = Instance.new("Attachment")
	a1.Name = "CubeAttachment"
	a1.Parent = cube
	local hinge = Instance.new("HingeConstraint")
	hinge.Name = "CubeMotor"
	hinge.Attachment0 = a0
	hinge.Attachment1 = a1
	hinge.ActuatorType = Enum.ActuatorType.Motor
	hinge.MotorMaxTorque = 1e12
	hinge.MotorMaxAcceleration = 50
	hinge.AngularVelocity = 0
	hinge.Parent = cube

	-- everyone on the top face, spread out
	local players = ctx.Players :: { Player }
	local n = #players
	local cols = math.max(1, math.ceil(math.sqrt(n)))
	for i, player in ipairs(players) do
		local r = (i - 1) // cols
		local c = (i - 1) % cols
		local span = SIZE - 8
		local x = -span / 2 + span * (if cols > 1 then c / (cols - 1) else 0.5)
		local rows = math.max(1, math.ceil(n / cols))
		local z = -span / 2 + span * (if rows > 1 then r / (rows - 1) else 0.5)
		local pos = CENTER + Vector3.new(x, SIZE / 2 + 3.5, z)
		ctx.Teleport(player, CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1)))
	end

	local doors = doorInfos()
	local winners: { Player } = {}
	local ok, err = pcall(function()
		-- the pit opens underneath while everyone finds their feet (the cube is still)
		setPitOpen(true)
		task.spawn(moveTrapDoors, doors, true, DOOR_TIME)
		for i = COUNTDOWN, 1, -1 do
			ctx.SetStatus("The pit is opening below you! The cube starts turning in " .. i)
			task.wait(1)
		end
		cube.Anchored = false
		pcall(function()
			cube:SetNetworkOwner(nil) -- the server turns it, so it looks the same for everyone
		end)
		local t0 = os.clock()
		local dir = 1
		local nextReverse = REVERSE_EVERY
		local reversing: number? = nil -- when the current reverse started
		local flipped = false
		while true do
			local t = os.clock() - t0
			if t > ROUND_LIMIT then
				break
			end
			local speed = SPIN_START + (SPIN_END - SPIN_START) * math.clamp(t / RAMP_TIME, 0, 1)
			-- every so often the spin slows to a stop and speeds back up the other way
			if not reversing and t >= nextReverse then
				reversing = t
				flipped = false
				nextReverse += REVERSE_EVERY
			end
			local k = 1
			if reversing then
				local p = (t - reversing) / REVERSE_TIME
				if p >= 1 then
					reversing = nil
				else
					if p >= 0.5 and not flipped then
						dir = -dir
						flipped = true
					end
					k = math.abs(1 - p * 2) -- 1 -> 0 (stopped, turns round) -> 1
				end
			end
			hinge.AngularVelocity = dir * speed * k

			local left = 0
			for _, player in ipairs(ctx.GetAlive()) do
				local root = ctx.GetRoot(player)
				if root and root.Position.Y < OUT_BELOW then
					ctx.SetStatus(player.Name .. " fell into the lava!")
					ctx.Eliminate(player)
				else
					left += 1
				end
			end
			local need = if (ctx.StartCount or n) >= 2 then 2 else 1
			if left < need then
				break
			end
			local msg = if reversing then "It's changing direction!" else "Keep running on top!"
			ctx.SetStatus(string.format("%s | %d left | %ds", msg, left, math.max(0, math.ceil(ROUND_LIMIT - t))))
			task.wait(1 / CHECK_RATE)
		end
		for _, p in ipairs(ctx.GetAlive()) do
			table.insert(winners, p)
		end
	end)
	if not ok then
		warn("Spinning Cube error: " .. tostring(err))
	end
	hinge.AngularVelocity = 0

	-- after everyone has been moved out: remove the cube, close the pit
	task.delay(0.5, function()
		folder:Destroy()
		moveTrapDoors(doors, false, 3)
		setPitOpen(false)
	end)
	return winners
end

return SpinningCube
