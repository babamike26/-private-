--!strict
local PhysicsService = game:GetService("PhysicsService")
local racerGroup = "MazeRaceRacers"
local RS = game:GetService("ReplicatedStorage")
local BotKit = require(RS:WaitForChild("BotKit"))
local TestBots = require(RS:WaitForChild("TestBots"))
local Remotes = require(RS:WaitForChild("Net"):WaitForChild("Remotes"))
local Maze = require(script.Maze)
local Rules = require(script.Rules)
local Looks = require(script.Looks)
local Race = { Name = "Maze Race", Description = "Escape the hungry wall! Grab urns to slow your rivals." }
local V = Vector3.new
local rng = Random.new()
local SKIN = {
	Color3.fromRGB(255, 204, 153),
	Color3.fromRGB(204, 142, 105),
	Color3.fromRGB(160, 106, 72),
	Color3.fromRGB(86, 58, 40),
}
local SHIRTS = {
	Color3.fromRGB(196, 40, 28),
	Color3.fromRGB(13, 105, 172),
	Color3.fromRGB(75, 151, 75),
	Color3.fromRGB(245, 205, 48),
}
local function colorBot(model: Model)
	local colors = model:FindFirstChildOfClass("BodyColors") or Instance.new("BodyColors")
	local skin = SKIN[rng:NextInteger(1, #SKIN)]
	local pants = SHIRTS[rng:NextInteger(1, #SHIRTS)]
	colors.HeadColor3 = skin
	colors.LeftArmColor3 = skin
	colors.RightArmColor3 = skin
	colors.TorsoColor3 = SHIRTS[rng:NextInteger(1, #SHIRTS)]
	colors.LeftLegColor3 = pants
	colors.RightLegColor3 = pants
	colors.Parent = model
end

local function overlaps(pos: Vector3, base: Vector3, size: Vector3): boolean
	return math.abs(pos.X - base.X) < size.X / 2 + 2 and math.abs(pos.Z - base.Z) < size.Z / 2 + 2
end

function Race.Run(ctx: any): { Player }
	local folder = Instance.new("Folder")
	folder.Name = "MazeRace"
	folder.Parent = workspace:FindFirstChild("Arenas") or workspace
	local remote = Instance.new("RemoteEvent")
	remote.Name = "MazeRace"
	local round = BotKit.Round.new({ mode = "MazeRace", folder = folder })
	local racers: { any } = {}
	local players: { [any]: any } = {}
	local hidden: { () -> () } = {}
	local winners: { Player } = {}
	local function send(r: any, kind: string, ...: any)
		if r.player and r.player.Parent then
			TestBots.fireClient(remote, r.player, kind, ...)
		end
	end
	local function release(r: any)
		if r.released then
			return
		end
		r.released = true
		r.glow:Destroy()
		if r.added then
			r.added:Disconnect()
		end
		for part, group in r.groups do
			if part.Parent then
				part.CollisionGroup = group
			end
		end
		if r.root.Parent then
			r.root.Anchored = r.anchored
		end
		if r.hum.Parent then
			r.hum.WalkSpeed = r.speed
		end
	end
	local function leave(r: any)
		r.out = true
		release(r)
		if r.player then
			send(r, "Out")
			ctx.Eliminate(r.player)
		else
			round.remove(r.botHandle)
		end
	end
	local ok, err = pcall(function()
		ctx.SetStatus("Building the maze...")
		local m = Maze.generate(math.random(1, 2147483646))
		local y = ctx.FloorY + 2
		if not PhysicsService:IsCollisionGroupRegistered(racerGroup) then
			PhysicsService:RegisterCollisionGroup(racerGroup)
		end
		PhysicsService:CollisionGroupSetCollidable(racerGroup, racerGroup, false)
		Looks.hide(hidden, m.cols, m.rows)
		local center, gates, urns, eat = Looks.build(folder, m, y)
		local graph = m.graph
		local function cell(pos: Vector3)
			return Maze.cell(m.cols, m.rows, pos.X, pos.Z)
		end
		local function place(r: any, pos: Vector3, id: number)
			r.root.CFrame = CFrame.lookAt(pos, pos + Vector3.zAxis)
			r.root.AssemblyLinearVelocity = Vector3.zero
			r.root.AssemblyAngularVelocity = Vector3.zero
			r.position = pos
			r.cell = id
			r.distance = m.distance[id]
			r.goal = nil
			r.history = { pos }
		end
		local function join(player: any, model: Model, handle: any)
			local root = model:FindFirstChild("HumanoidRootPart")
			local hum = model:FindFirstChildOfClass("Humanoid")
			if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
				return
			end
			local glow = Instance.new("Highlight")
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Enabled = false
			glow.FillTransparency = 0.82
			glow.OutlineTransparency = 0.45
			glow.FillColor = Color3.fromRGB(148, 230, 255)
			glow.Parent = model
			local r: any = {
				player = player,
				bot = not player,
				botHandle = handle,
				ai = not player or TestBots.isBot(player),
				root = root,
				hum = hum,
				glow = glow,
				speed = hum.WalkSpeed,
				anchored = root.Anchored,
				think = 0,
				groups = {},
			}
			table.insert(racers, r)
			local function assign(part: Instance)
				if part:IsA("BasePart") and not r.groups[part] and not r.released then
					r.groups[part] = part.CollisionGroup
					part.CollisionGroup = racerGroup
				end
			end
			r.added = model.DescendantAdded:Connect(assign)
			for _, part in model:GetDescendants() do
				assign(part)
			end
			if player then
				players[player] = r
			end
			root.Anchored = true
		end
		local entrants = ctx.GetAlive()
		local limit, fill = Rules.counts(#entrants)
		if BotKit.Skill.enabled("MazeRace") then
			for i = 1, fill do
				local success, model =
					pcall(BotKit.Body.newCharacter, "Gladiator " .. i, CFrame.new(0, y + 4, m.startZ), folder)
				if success and model then
					colorBot(model)
					local handle = round.add({ body = BotKit.Body.humanoid(model), actions = {} })
					join(nil, model, handle)
				else
					warn("[MazeRace] Bot spawn failed", model)
				end
			end
		end
		for _, p in entrants do
			if ctx.IsAlive(p) and p.Character then
				join(p, p.Character, nil)
			end
		end
		remote.Parent = RS
		local go = workspace:GetServerTimeNow() + Rules.hold
		local front = m.startZ - 10
		local columns = math.min(#racers, m.cols * 3)
		for i, r in racers do
			local slot = (i - 1) % columns
			local pos = V((slot - (columns - 1) / 2) * 6, y + 3.6, m.startZ + math.floor((i - 1) / columns) * 5)
			place(r, pos, assert(cell(pos)))
			send(r, "Wall", go, m.startZ, m.speed, m.cols * 20, y, m.exitZ)
		end
		ctx.SetStatus("The wall is hungry...")
		local gate = Remotes.gate("MazeRace")
		remote.OnServerEvent:Connect(function(p: Player, ...: any)
			local valid, action = gate:check(p, ...)
			if not valid or action ~= "Use" then
				return
			end
			local r = players[p]
			if
				r
				and not r.out
				and not r.finished
				and r.item
				and r.effect ~= "Net"
				and ctx.IsAlive(p)
				and workspace:GetServerTimeNow() >= go
			then
				r.request = true
			end
		end)
		TestBots.setGoal(function(bot: any, pos: Vector3)
			local r = players[bot]
			return if r and not r.out then r.goal or pos else nil
		end)
		local function gatesAt(now: number)
			for _, g in gates do
				local p = g.part
				local occupied = false
				for _, r in racers do
					if
						not r.out
						and (
							overlaps(r.root.Position, g.base, p.Size + V(4, 0, 4))
							or overlaps(r.position, g.base, p.Size)
						)
					then
						occupied = true
						break
					end
				end
				local eaten = g.base.Z + p.Size.Z / 2 <= front
				local closed = not eaten and Rules.gateClosed(now + g.phase, occupied and not p.CanCollide)
				if closed ~= p.CanCollide then
					for _, pair in { { g.a, g.b }, { g.b, g.a } } do
						local list = graph[pair[1]]
						if closed then
							table.remove(list, assert(table.find(list, pair[2])))
						else
							table.insert(list, pair[2])
						end
					end
					p.CanCollide = closed
					g.visual.Position = if closed then g.base else g.open
				end
				g.visual.Transparency = if eaten then 1 else 0
			end
		end
		local function clear(pos: Vector3): boolean
			if not cell(pos) then
				return false
			end
			for _, b in m.walls do
				if overlaps(pos, V(b.x, y, b.z), V(b.sizeX, 24, b.sizeZ)) then
					return false
				end
			end
			for _, g in gates do
				if g.part.CanCollide and overlaps(pos, g.base, g.part.Size) then
					return false
				end
			end
			return true
		end
		local puddles: { any } = {}
		local function use(r: any, now: number)
			local item, targets = Rules.use(r, racers, now)
			if not item then
				return
			end
			send(r, "Item", nil)
			if item == "Tar" or item == "Lasso" then
				local pos = Rules.landing(r.position, r.history, if item == "Tar" then front - 8 else front, clear)
				if item == "Tar" then
					local p = Looks.tar(folder, V(pos.X, y + 0.175, pos.Z))
					table.insert(puddles, { owner = r, part = p, time = now })
				else
					local target: any = targets[1]
					place(target, pos, assert(cell(pos)))
					remote:FireAllClients("Rope", r.root, target.root, Rules.duration.Lasso)
				end
			end
			for _, target in targets do
				send(target, "Debuff", item, (Rules.duration :: any)[item])
				if item == "Net" then
					local root = (target :: any).root
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root.Anchored = true
				end
			end
		end
		local function drive(r: any, now: number)
			if r.item and now >= r.useAt then
				r.request = true
			end
			if now < r.think then
				return
			end
			r.think = now + round.skill.think
			if
				not r.goal
				or (r.position - r.goal).Magnitude < 5
				or not Maze.validMove(graph, r.cell, r.destination, false)
			then
				local nextId = m.towards[r.cell]
				if not nextId then
					return
				end
				local options = graph[r.cell]
				if #options > 1 and math.random() < round.skill.mistake then
					nextId = options[math.random(#options)]
				end
				local after = m.towards[nextId]
				if after and after - nextId == nextId - r.cell then
					nextId = after
				end
				r.destination = nextId
				r.goal = center(nextId) + V(0, 3, 0)
			end
			if r.bot then
				r.hum:MoveTo(r.goal)
			end
		end

		local taken: { [number]: boolean } = {}
		local function track(r: any)
			local pos = r.root.Position
			local id = cell(pos)
			if not id or pos.Y < y + 0.1 or pos.Y > y + 20 or not Maze.validMove(graph, r.cell, id, false) then
				place(r, r.position, r.cell)
			else
				if (pos - r.history[#r.history]).Magnitude > 0.1 then
					table.insert(r.history, pos)
					if #r.history > 70 then
						table.remove(r.history, 1)
					end
				end
				r.position = pos
				r.cell = id
				r.distance = m.distance[id]
			end
			if Rules.caught(r.position.Z, front) then
				leave(r)
			elseif r.cell == m.exit then
				if Rules.finish(r, r.cell, m.exit, limit - #winners) then
					table.insert(winners, r.player)
				end
				leave(r)
			end
		end
		task.wait(math.max(0, go - workspace:GetServerTimeNow()))
		ctx.SetStatus("GO!")
		local statusAt = 0
		while true do
			local now = workspace:GetServerTimeNow() - go
			front = Rules.wallZ(m.startZ, m.speed, now)
			if front >= m.exitZ then
				break
			end
			gatesAt(now)
			eat(front)
			local active: { any } = {}
			local left = 0
			for _, r in racers do
				if r.out then
					continue
				end
				if
					not r.root.Parent
					or r.hum.Health <= 0
					or (r.player and (not ctx.IsAlive(r.player) or ctx.GetRoot(r.player) ~= r.root))
				then
					leave(r)
					continue
				end
				track(r)
				if not r.out then
					table.insert(active, r)
					if r.player then
						left += 1
					end
				end
			end
			if Rules.roundOver(#winners, limit, left, front, m.exitZ) then
				break
			end
			table.sort(active, function(a, b)
				return a.distance < b.distance
			end)
			for i = #puddles, 1, -1 do
				local puddle = puddles[i]
				if now - puddle.time >= Rules.tarLifetime or puddle.part.Position.Z + Rules.tarRadius < front then
					puddle.part:Destroy()
					table.remove(puddles, i)
				end
			end
			for rank, r in active do
				local inTar = false
				for _, puddle in puddles do
					if Rules.tar(puddle.owner, r, puddle.part.Position, now - puddle.time, now) then
						inTar = true
					end
				end
				Rules.update(r, now, inTar)
				if r.root.Anchored and r.effect ~= "Net" then
					r.root.Anchored = false
					if r.bot then
						r.root:SetNetworkOwner(nil)
					end
				end
				r.glow.Enabled = now < (r.immuneUntil or 0)
				r.hum.WalkSpeed = Rules.walkSpeed
					* (if r.bot then round.skill.speed else 1)
					* (if inTar then Rules.tarSpeed else 1)
				local urn = urns[r.cell]
				if
					urn
					and urn.Parent
					and (r.position - urn.Position).Magnitude <= 5
					and Rules.take(r, taken, r.cell, rank, #active, math.random(100))
				then
					urn:Destroy()
					if r.ai then
						r.useAt = now + math.random(1500, 4000) / 1000
					end
					send(r, "Item", r.item)
				end
				if r.ai then
					drive(r, now)
				end
				if now >= statusAt then
					send(r, "State", rank, #active, r.position.Z - front)
				end
			end
			for _, r in active do
				if r.request then
					r.request = false
					use(r, now)
				end
			end
			if now >= statusAt then
				statusAt = now + 0.2
				if now >= 1 then
					ctx.SetStatus("Maze Race | " .. #active .. " racers left")
				end
			end
			task.wait(0.05)
		end
	end)
	TestBots.setGoal(nil)
	if remote.Parent then
		remote:FireAllClients("Clear")
	end
	remote:Destroy()
	for _, r in racers do
		release(r)
	end
	for _, restore in hidden do
		restore()
	end
	round.stop()
	folder:Destroy()
	if not ok then
		warn("[MazeRace] " .. tostring(err))
	end
	return winners
end
return Race
