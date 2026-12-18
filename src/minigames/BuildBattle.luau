--!strict
-- BuildBattle (ModuleScript in ServerStorage > MiniGames)
-- Team game: Red against Blue. Everyone starts on the arena sand, split into two halves by a tall rope net
-- across the middle (the X = 0 line). The glass barrier from Lava Rising rises around the arena so nobody
-- can build their way out.
--   1. Build (BUILD_TIME s): each player has a Large Stone and a Small Stone tool (LARGE_LIMIT / SMALL_LIMIT
--      blocks each) and places blocks on their own half to build cover. Spears do nothing yet.
--   2. The net drops. Fight (FIGHT_TIME s): spears stab (click) and throw (E), unlimited. A hit from an enemy
--      takes 1 of a player's 3 hits; at 0 they're out (to the Emperor's Box). Spears break enemy blocks:
--      small blocks take SMALL_HP hits, large blocks LARGE_HP.
--   3. The round ends when one team has nobody left, or at the time limit. The team with more players left
--      wins; its surviving players are the winners. A tie: everyone still standing wins.
-- Meant for 6+ players a team (MIN_TEAM_SIZE); for now it stays in the rotation at any player count.
-- Controls and the build preview are in StarterPlayerScripts.BuildBattleClient. The server checks every
-- request: phase, team side, reach, limits, overlap, cooldowns.
-- Remote: ReplicatedStorage.BuildBattle (made for the round, removed after)
--   ("Place", kind: "Large"|"Small", position: Vector3, turned: boolean)
--   ("Stab", dir: Vector3)   ("Throw", aimPoint: Vector3)
-- Player attributes for the client: BBTeam ("Red"/"Blue"), BBHits (hits left), BBPhase on the remote.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local BuildBattle = {}
BuildBattle.Name = "Build & Battle"
BuildBattle.Description = "Red vs Blue! Build a fort with stone blocks, then the net drops and the spears fly!"
BuildBattle.MinTeamSize = 6 -- not enforced yet (the game stays in the rotation at any player count)

local REMOTE_NAME = "BuildBattle"
local TOOL_ATTR = "BuildBattleTool"

-- timing
local GLASS_RISE = 4
local BUILD_TIME = 60
local NET_DROP_TIME = 2.5
local FIGHT_TIME = 150

-- blocks
local GRID = 2
local LARGE_SIZE = Vector3.new(8, 4, 4)
local SMALL_SIZE = Vector3.new(4, 4, 4)
local LARGE_LIMIT = 10
local SMALL_LIMIT = 20
local LARGE_HP = 5
local SMALL_HP = 2
local BUILD_REACH = 32 -- studs from the player's root to the block
local BUILD_R = 200 -- every corner of a block stays inside this radius
local BUILD_TOP = 40 -- blocks can't go higher than this above the sand
local NET_GAP = 2 -- blocks keep this far from the net line

-- spears
local HITS = 3
local STAB_RANGE = 8
local STAB_COOLDOWN = 0.5
local THROW_COOLDOWN = 0.9
local THROW_SPEED = 110
local THROW_GRAVITY = 35
local THROW_LIFE = 3
local HIT_FLASH = 0.25

-- arena
local SAND_TOP = 1.0
local GLASS_DROP = 127 -- same as Lava Rising: the glass waits this far down
local NET_H = 80
local NET_HALF = 216

local TEAMS = {
	{ name = "Red", color = Color3.fromRGB(200, 40, 40), side = -1 },
	{ name = "Blue", color = Color3.fromRGB(40, 90, 210), side = 1 },
}

local STONE_LARGE = Color3.fromRGB(150, 142, 128)
local STONE_SMALL = Color3.fromRGB(128, 120, 108)
local ROPE = Color3.fromRGB(150, 120, 80)
local WOOD = Color3.fromRGB(120, 84, 48)
local BRONZE = Color3.fromRGB(176, 120, 60)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function animatePivot(model: Model, from: CFrame, to: CFrame, seconds: number)
	local t0 = os.clock()
	while model.Parent do
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local e = k * k * (3 - 2 * k)
		model:PivotTo(from:Lerp(to, e))
		if k >= 1 then
			break
		end
		task.wait()
	end
end

-- Snap a block centre to the build grid: sides land on even studs, the bottom sits on the sand or on a
-- 2-stud step above it. The client uses the same rule, so the preview matches what the server places.
local function snap(pos: Vector3, size: Vector3): Vector3
	local function axis(v: number, len: number): number
		local half = len / 2
		return math.floor((v - half) / GRID + 0.5) * GRID + half
	end
	local y0 = SAND_TOP + size.Y / 2
	local y = y0 + math.max(0, math.floor((pos.Y - y0) / GRID + 0.5) * GRID)
	return Vector3.new(axis(pos.X, size.X), y, axis(pos.Z, size.Z))
end

-- ===== tools =====
local function makeSpear(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Spear"
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Click to stab, E to throw"
	tool:SetAttribute(TOOL_ATTR, "Spear")
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.35, 0.35, 7)
	handle.Color = WOOD
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	local tip = Instance.new("WedgePart")
	tip.Name = "Tip"
	tip.Size = Vector3.new(0.35, 0.6, 1)
	tip.Color = BRONZE
	tip.Material = Enum.Material.Metal
	tip.CanCollide = false
	tip.Massless = true
	tip.CFrame = handle.CFrame * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0)
	tip.Parent = tool
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = tip
	weld.Parent = tip
	tool.Grip = CFrame.new(0, 0, 0.8)
	return tool
end

local function makeBlockTool(kind: string, left: number): Tool
	local tool = Instance.new("Tool")
	tool.Name = string.format("%s Stone (%d)", kind, left)
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = "Click to place, R to turn"
	tool:SetAttribute(TOOL_ATTR, kind)
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = if kind == "Large" then Vector3.new(2, 1, 1) else Vector3.new(1, 1, 1)
	handle.Color = if kind == "Large" then STONE_LARGE else STONE_SMALL
	handle.Material = Enum.Material.Slate
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	return tool
end

local function removeTools(player: Player)
	for _, holder in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
		if holder then
			for _, t in ipairs(holder:GetChildren()) do
				if t:IsA("Tool") and t:GetAttribute(TOOL_ATTR) then
					t:Destroy()
				end
			end
		end
	end
end

-- ===== the net =====
local function buildNet(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "Net"
	local midY = SAND_TOP + NET_H / 2
	-- the invisible wall that actually stops players (and spears) during the build
	local root =
		part(model, "NetWall", Vector3.new(2, NET_H, NET_HALF * 2), CFrame.new(0, midY, 0), ROPE, Enum.Material.Fabric)
	root.Transparency = 1
	root.CanCollide = true
	root.CanQuery = true
	-- rope lattice
	for z = -NET_HALF, NET_HALF, 8 do
		part(model, "Rope", Vector3.new(0.35, NET_H, 0.35), CFrame.new(0, midY, z), ROPE, Enum.Material.Fabric)
	end
	for y = SAND_TOP + 4, SAND_TOP + NET_H, 8 do
		part(model, "Rope", Vector3.new(0.35, 0.35, NET_HALF * 2), CFrame.new(0, y, 0), ROPE, Enum.Material.Fabric)
	end
	part(
		model,
		"TopRope",
		Vector3.new(0.8, 0.8, NET_HALF * 2),
		CFrame.new(0, SAND_TOP + NET_H, 0),
		ROPE,
		Enum.Material.Fabric
	)
	-- weld to the wall so moving the wall moves the whole net as one part on clients
	for _, d in ipairs(model:GetChildren()) do
		if d:IsA("BasePart") and d ~= root then
			local w = Instance.new("WeldConstraint")
			w.Part0 = root
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
			d.Massless = true
		end
	end
	model.PrimaryPart = root
	model.Parent = parent
	return model
end

function BuildBattle.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("BuildBattle")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "BuildBattle"
	folder.Parent = arenas
	local blockFolder = Instance.new("Folder")
	blockFolder.Name = "Blocks"
	blockFolder.Parent = folder
	local spearFolder = Instance.new("Folder")
	spearFolder.Name = "Spears"
	spearFolder.Parent = folder
	local floorY: number = ctx.FloorY or 1.4

	local oldRemote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = REMOTE_NAME
	remote:SetAttribute("Phase", "Starting")
	remote:SetAttribute("Grid", GRID)
	remote:SetAttribute("SandTop", SAND_TOP)
	remote:SetAttribute("BuildR", BUILD_R)
	remote:SetAttribute("BuildTop", BUILD_TOP)
	remote:SetAttribute("BuildReach", BUILD_REACH)
	remote:SetAttribute("NetGap", NET_GAP)
	remote:SetAttribute("LargeSize", LARGE_SIZE)
	remote:SetAttribute("SmallSize", SMALL_SIZE)
	remote.Parent = ReplicatedStorage

	local phase = "Starting" -- Starting | Build | Fight | Over
	local function setPhase(p: string)
		phase = p
		remote:SetAttribute("Phase", p)
	end

	-- ===== teams =====
	local teamOf: { [Player]: any } = {}
	local hits: { [Player]: number } = {}
	local out: { [Player]: boolean } = {}
	local placed: { [Player]: { Large: number, Small: number } } = {}
	local lastStab: { [Player]: number } = {}
	local lastThrow: { [Player]: number } = {}
	local highlights: { Highlight } = {}

	local shuffled = table.clone(ctx.Players)
	for i = #shuffled, 2, -1 do
		local j = math.random(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	for i, player in ipairs(shuffled) do
		local team = TEAMS[(i - 1) % 2 + 1]
		teamOf[player] = team
		hits[player] = HITS
		placed[player] = { Large = 0, Small = 0 }
		player:SetAttribute("BBTeam", team.name)
		player:SetAttribute("BBHits", HITS)
		-- start on your own half, facing the net
		local x = team.side * (40 + math.random() * 100)
		local zMax = math.sqrt(math.max(0, 170 ^ 2 - x * x))
		local z = (math.random() * 2 - 1) * zMax
		local pos = Vector3.new(x, floorY + 3.5, z)
		ctx.Teleport(player, CFrame.lookAt(pos, Vector3.new(0, pos.Y, z)))
		-- team colour outline (hidden behind walls, so it doesn't give away hiding spots)
		if player.Character then
			local h = Instance.new("Highlight")
			h.Name = "BuildBattleTeam"
			h.FillColor = team.color
			h.FillTransparency = 0.8
			h.OutlineColor = team.color
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Parent = player.Character
			table.insert(highlights, h)
		end
	end

	local function teamName(player: Player): string
		local t = teamOf[player]
		return if t then t.name else "?"
	end

	local function knockOut(player: Player)
		if out[player] or not ctx.IsAlive(player) then
			return
		end
		out[player] = true
		removeTools(player)
		ctx.Eliminate(player)
	end

	local function flash(player: Player)
		local c = player.Character
		local h = c and c:FindFirstChild("BuildBattleTeam")
		if h and h:IsA("Highlight") then
			local team = teamOf[player]
			h.FillColor = Color3.new(1, 1, 1)
			h.FillTransparency = 0.2
			task.delay(HIT_FLASH, function()
				if h.Parent and team then
					h.FillColor = team.color
					h.FillTransparency = 0.8
				end
			end)
		end
	end

	local function hurt(victim: Player, by: Player)
		if phase ~= "Fight" or out[victim] or teamOf[victim] == teamOf[by] or not ctx.IsAlive(victim) then
			return
		end
		hits[victim] = (hits[victim] or HITS) - 1
		victim:SetAttribute("BBHits", hits[victim])
		flash(victim)
		if hits[victim] <= 0 then
			ctx.SetStatus(string.format("%s (%s) was speared by %s!", victim.Name, teamName(victim), by.Name))
			knockOut(victim)
		end
	end

	local function damageBlock(block: BasePart, by: Player)
		if phase ~= "Fight" or block:GetAttribute("BBTeam") == teamName(by) then
			return
		end
		local hp = ((block:GetAttribute("BBHp") :: any) or 1) - 1
		block:SetAttribute("BBHp", hp)
		if hp <= 0 then
			block:Destroy()
		else
			-- darker as it cracks
			local full = if block:GetAttribute("BBKind") == "Large" then LARGE_HP else SMALL_HP
			local base = if block:GetAttribute("BBKind") == "Large" then STONE_LARGE else STONE_SMALL
			block.Color = base:Lerp(Color3.fromRGB(60, 55, 50), 1 - hp / full)
		end
	end

	-- which player a part belongs to (a character part)
	local function playerFromPart(p: Instance): Player?
		local model = p:FindFirstAncestorOfClass("Model")
		while model do
			local pl = TestBots.playerFromCharacter(model)
			if pl then
				return pl
			end
			model = model:FindFirstAncestorOfClass("Model")
		end
		return nil
	end

	-- ===== building =====
	local function blockOk(player: Player, kind: string, center: Vector3, size: Vector3): boolean
		local team = teamOf[player]
		local root = ctx.GetRoot(player)
		if not (team and root) then
			return false
		end
		if (root.Position - center).Magnitude > BUILD_REACH then
			return false
		end
		-- own half only, clear of the net, inside the build circle, below the height limit
		local halfX, halfZ = size.X / 2, size.Z / 2
		if team.side < 0 and center.X + halfX > -NET_GAP then
			return false
		end
		if team.side > 0 and center.X - halfX < NET_GAP then
			return false
		end
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local cx, cz = center.X + sx * halfX, center.Z + sz * halfZ
				if cx * cx + cz * cz > BUILD_R * BUILD_R then
					return false
				end
			end
		end
		if center.Y + size.Y / 2 > SAND_TOP + BUILD_TOP then
			return false
		end
		-- nothing in the way (other blocks, players)
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		local include: { Instance } = { blockFolder }
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(include, p.Character)
			end
		end
		params.FilterDescendantsInstances = include
		local hits2 = workspace:GetPartBoundsInBox(CFrame.new(center), size - Vector3.new(0.2, 0.2, 0.2), params)
		return #hits2 == 0
	end

	local function place(player: Player, kind: any, pos: any, turned: any)
		if phase ~= "Build" or out[player] or not ctx.IsAlive(player) then
			return
		end
		if (kind ~= "Large" and kind ~= "Small") or typeof(pos) ~= "Vector3" or type(turned) ~= "boolean" then
			return
		end
		if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then
			return -- NaN
		end
		local count = placed[player]
		local limit = if kind == "Large" then LARGE_LIMIT else SMALL_LIMIT
		if not count or count[kind] >= limit then
			return
		end
		local size = if kind == "Large" then LARGE_SIZE else SMALL_SIZE
		if turned then
			size = Vector3.new(size.Z, size.Y, size.X)
		end
		local center = snap(pos, size)
		if not blockOk(player, kind, center, size) then
			return
		end
		local team = teamOf[player]
		local b = part(
			blockFolder,
			kind .. "Block",
			size,
			CFrame.new(center),
			if kind == "Large" then STONE_LARGE else STONE_SMALL,
			Enum.Material.Slate
		)
		b.CanCollide = true
		b.CanQuery = true
		b:SetAttribute("BBTeam", team.name)
		b:SetAttribute("BBKind", kind)
		b:SetAttribute("BBHp", if kind == "Large" then LARGE_HP else SMALL_HP)
		-- a thin team-coloured stripe on top so you can tell whose wall it is
		local stripe = part(
			b,
			"Stripe",
			Vector3.new(size.X - 0.4, 0.1, size.Z - 0.4),
			CFrame.new(center + Vector3.new(0, size.Y / 2 + 0.05, 0)),
			team.color,
			Enum.Material.SmoothPlastic
		)
		stripe.Transparency = 0.5
		count[kind] += 1
		-- update the tool's name with what's left
		for _, holder in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			if holder then
				for _, t in ipairs(holder:GetChildren()) do
					if t:IsA("Tool") and t:GetAttribute(TOOL_ATTR) == kind then
						t.Name = string.format("%s Stone (%d)", kind, limit - count[kind])
					end
				end
			end
		end
	end

	-- ===== spears =====
	local function head(player: Player): BasePart?
		local c = player.Character
		local h = c and c:FindFirstChild("Head")
		return if h and h:IsA("BasePart") then h else nil
	end

	local function stab(player: Player, dir: any)
		if phase ~= "Fight" or out[player] or not ctx.IsAlive(player) or typeof(dir) ~= "Vector3" then
			return
		end
		local now = os.clock()
		if lastStab[player] and now - lastStab[player] < STAB_COOLDOWN then
			return
		end
		lastStab[player] = now
		local h = head(player)
		if not h or dir.Magnitude < 0.5 then
			return
		end
		dir = dir.Unit
		local from = h.Position
		-- enemies in front, in reach
		local best: Player? = nil
		local bestD = math.huge
		for _, other in ipairs(ctx.GetAlive()) do
			if teamOf[other] ~= teamOf[player] and not out[other] then
				local r = ctx.GetRoot(other)
				if r then
					local off = r.Position - from
					local d = off.Magnitude
					if d < STAB_RANGE and d > 0.01 and off.Unit:Dot(dir) > 0.45 and d < bestD then
						best, bestD = other, d
					end
				end
			end
		end
		-- a block in the way is hit instead (if it's closer)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { blockFolder }
		local hit = workspace:Raycast(from, dir * STAB_RANGE, params)
		if hit and hit.Instance:IsA("BasePart") and (hit.Distance < bestD) then
			local b = hit.Instance
			if b.Name == "Stripe" and b.Parent and b.Parent:IsA("BasePart") then
				b = b.Parent :: BasePart
			end
			damageBlock(b, player)
		elseif best then
			hurt(best, player)
		end
	end

	type Flying = { part: BasePart, pos: Vector3, vel: Vector3, by: Player, born: number }
	local flying: { Flying } = {}

	local function throw(player: Player, aim: any)
		if phase ~= "Fight" or out[player] or not ctx.IsAlive(player) or typeof(aim) ~= "Vector3" then
			return
		end
		local now = os.clock()
		if lastThrow[player] and now - lastThrow[player] < THROW_COOLDOWN then
			return
		end
		local h = head(player)
		if not h or aim.X ~= aim.X then
			return
		end
		lastThrow[player] = now
		local from = h.Position + Vector3.new(0, 1, 0)
		local to = aim - from
		local dist = to.Magnitude
		if dist < 1 then
			return
		end
		-- aim a little high so the spear drops onto the target
		local flightTime = dist / THROW_SPEED
		local vel = to.Unit * THROW_SPEED + Vector3.new(0, 0.5 * THROW_GRAVITY * flightTime, 0)
		local s = part(
			spearFolder,
			"ThrownSpear",
			Vector3.new(0.35, 0.35, 6),
			CFrame.lookAt(from, from + vel),
			WOOD,
			Enum.Material.Wood
		)
		local tip = part(
			s,
			"Tip",
			Vector3.new(0.4, 0.4, 0.9),
			CFrame.lookAt(from, from + vel) * CFrame.new(0, 0, -3.3),
			BRONZE,
			Enum.Material.Metal
		)
		local w = Instance.new("WeldConstraint")
		w.Part0 = s
		w.Part1 = tip
		w.Parent = tip
		tip.Anchored = false
		tip.Massless = true
		table.insert(flying, { part = s, pos = from, vel = vel, by = player, born = now })
	end

	local gate = Remotes.gate(REMOTE_NAME)
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		local valid, action, a, b, c = gate:check(player, ...)
		if not valid or not teamOf[player] then
			return
		end
		if action == "Place" then
			place(player, a, b, c)
		elseif action == "Stab" then
			stab(player, a)
		elseif action == "Throw" then
			throw(player, a)
		end
	end)

	local stepConn = RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		for i = #flying, 1, -1 do
			local f = flying[i]
			local newVel = f.vel - Vector3.new(0, THROW_GRAVITY * dt, 0)
			local step = (f.vel + newVel) * 0.5 * dt
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local skip: { Instance } = { spearFolder }
			if f.by.Character then
				table.insert(skip, f.by.Character)
			end
			params.FilterDescendantsInstances = skip
			local hit = workspace:Raycast(f.pos, step, params)
			if hit then
				local victim = playerFromPart(hit.Instance)
				if victim then
					hurt(victim, f.by)
					f.part:Destroy()
				else
					local blk = hit.Instance
					if blk.Name == "Stripe" and blk.Parent and blk.Parent:IsA("BasePart") then
						blk = blk.Parent
					end
					if blk:IsA("BasePart") and blk.Parent == blockFolder then
						damageBlock(blk, f.by)
					end
					-- stick where it hit for a moment
					f.part.CFrame = CFrame.lookAt(hit.Position - step.Unit * 2, hit.Position + step.Unit)
					Debris:AddItem(f.part, 2)
				end
				table.remove(flying, i)
			elseif now - f.born > THROW_LIFE then
				f.part:Destroy()
				table.remove(flying, i)
			else
				f.pos += step
				f.vel = newVel
				f.part.CFrame = CFrame.lookAt(f.pos, f.pos + newVel)
			end
		end
	end)

	-- ===== the round =====
	local assets = ServerStorage:FindFirstChild("MiniGameAssets")
	local glassSrc = assets and assets:FindFirstChild("LavaBarrier")
	local glass: Model? = nil
	local glassUp, glassDown = CFrame.new(), CFrame.new()
	if glassSrc and glassSrc:IsA("Model") then
		local g = glassSrc:Clone()
		glassUp = g:GetPivot()
		glassDown = glassUp - Vector3.new(0, GLASS_DROP, 0)
		g:PivotTo(glassDown)
		g.Parent = folder
		glass = g
	else
		warn("Build & Battle: ServerStorage.MiniGameAssets.LavaBarrier not found, no glass this round")
	end
	local net = buildNet(folder)
	local netUp = net:GetPivot()

	local winners: { Player } = {}
	local ok, err = pcall(function()
		if glass then
			task.spawn(animatePivot, glass, glassDown, glassUp, GLASS_RISE)
		end
		for i = 3, 1, -1 do
			ctx.SetStatus("You're on your team's side of the net... building starts in " .. i)
			task.wait(1)
		end
		-- 1. build
		for _, player in ipairs(ctx.Players) do
			if ctx.IsAlive(player) then
				local backpack = player:FindFirstChildOfClass("Backpack")
				if backpack then
					makeBlockTool("Large", LARGE_LIMIT).Parent = backpack
					makeBlockTool("Small", SMALL_LIMIT).Parent = backpack
					makeSpear().Parent = backpack
				end
			end
		end
		setPhase("Build")
		local t0 = os.clock()
		while os.clock() - t0 < BUILD_TIME and ctx.ShouldContinue() do
			ctx.SetStatus(
				string.format(
					"BUILD! Place stone blocks on your side (R turns them) | Net drops in %ds",
					math.ceil(BUILD_TIME - (os.clock() - t0))
				)
			)
			task.wait(0.25)
		end
		-- 2. the net drops; block tools are put away
		setPhase("Fight")
		for _, player in ipairs(ctx.Players) do
			for _, holder in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
				if holder then
					for _, t in ipairs(holder:GetChildren()) do
						if
							t:IsA("Tool")
							and (t:GetAttribute(TOOL_ATTR) == "Large" or t:GetAttribute(TOOL_ATTR) == "Small")
						then
							t:Destroy()
						end
					end
				end
			end
		end
		local netRoot = net.PrimaryPart
		if netRoot then
			netRoot.CanCollide = false
			netRoot.CanQuery = false
		end
		task.spawn(function()
			animatePivot(net, netUp, netUp - Vector3.new(0, NET_H + 2, 0), NET_DROP_TIME)
			net:Destroy()
		end)
		-- 3. fight
		local f0 = os.clock()
		local startRed, startBlue = 0, 0
		for _, p in ipairs(ctx.Players) do
			if teamName(p) == "Red" then
				startRed += 1
			else
				startBlue += 1
			end
		end
		while ctx.ShouldContinue() do
			local t = os.clock() - f0
			local red, blue = 0, 0
			for _, p in ipairs(ctx.GetAlive()) do
				if not out[p] then
					if teamName(p) == "Red" then
						red += 1
					else
						blue += 1
					end
				end
			end
			-- a team that started with players and has none left has lost
			if (startRed > 0 and red == 0) or (startBlue > 0 and blue == 0) or t > FIGHT_TIME then
				break
			end
			ctx.SetStatus(
				string.format(
					"FIGHT! Click to stab, E to throw | Red %d - Blue %d | %ds",
					red,
					blue,
					math.max(0, math.ceil(FIGHT_TIME - t))
				)
			)
			task.wait(0.25)
		end
		-- who won: the team with more players left; a tie means everyone still standing wins
		local red, blue = {}, {}
		for _, p in ipairs(ctx.GetAlive()) do
			if not out[p] then
				table.insert(if teamName(p) == "Red" then red else blue, p)
			end
		end
		if #red > #blue then
			winners = red
			ctx.SetStatus("RED team wins!")
		elseif #blue > #red then
			winners = blue
			ctx.SetStatus("BLUE team wins!")
		else
			for _, p in ipairs(red) do
				table.insert(winners, p)
			end
			for _, p in ipairs(blue) do
				table.insert(winners, p)
			end
		end
	end)
	if not ok then
		warn("Build & Battle error: " .. tostring(err))
	end
	setPhase("Over")

	-- after everyone has been moved out: take the tools and colours away, lower the glass, clear the arena
	task.delay(0.5, function()
		stepConn:Disconnect()
		for _, player in ipairs(ctx.Players) do
			if player.Parent then
				removeTools(player)
				player:SetAttribute("BBTeam", nil)
				player:SetAttribute("BBHits", nil)
			end
		end
		for _, h in ipairs(highlights) do
			h:Destroy()
		end
		remote:Destroy()
		if glass and glass.Parent then
			animatePivot(glass, glass:GetPivot(), glassDown, 4)
		end
		folder:Destroy()
	end)
	return winners
end

return BuildBattle
