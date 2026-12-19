--!strict
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local BotKit = require(ReplicatedStorage:WaitForChild("BotKit"))
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local Looks = require(script:WaitForChild("Looks"))
local Rules = require(script:WaitForChild("Rules"))

type Direction = Rules.Direction

type Member = {
	player: any?,
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	ai: boolean,
	stance: Direction?,
	raisedAt: number?,
	stunnedUntil: number,
	thinkAt: number?,
	thinkStance: Direction?,
}

type Slot = {
	offset: Vector3,
	pad: BasePart,
	shield: BasePart,
	look: BasePart?,
	member: Member?,
}

type Team = {
	name: string,
	key: string,
	color: Color3,
	laneZ: number,
	x: number,
	slots: { Slot },
	players: { any },
	staggerUntil: number,
	banner: BasePart,
}

type Volley = {
	dir: Direction,
	warnedAt: number,
	impactAt: number,
	arrowsSent: boolean,
}

local ShieldWall = {}
ShieldWall.Name = "Shield Wall"
ShieldWall.Description =
	"Two legions race to their gates. Step on a glowing slot, then raise your shield FRONT (Q) or OVERHEAD (E) before the arrows land!"

local FLOOR_TOP = 1
local START_X = -150
local GATE_X = START_X + Rules.LANE_LENGTH
local LANE_Z = { -40, -100 }
local LANE_WIDTH = 20
local ARCHER_X = GATE_X + 26
local ARCHER_Y = 12
local JOIN_RADIUS = 2.6
local FLIGHT = 0.6
local BOT_LATE = 0.3

local TEAM_LOOK = {
	{ name = "Crimson Legion", key = "Crimson", color = Color3.fromRGB(176, 38, 38) },
	{ name = "Azure Legion", key = "Azure", color = Color3.fromRGB(38, 92, 176) },
}

local GOLD = Color3.fromRGB(232, 190, 70)
local BRONZE = Color3.fromRGB(150, 100, 50)
local WOOD = Color3.fromRGB(110, 76, 48)
local STONE = Color3.fromRGB(205, 196, 178)

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function buildLane(parent: Instance, team: Team)
	local length = GATE_X - START_X + 30
	local midX = (START_X + GATE_X) / 2
	for _, side in ipairs({ -1, 1 }) do
		part(
			parent,
			"LaneEdge",
			Vector3.new(length, 0.1, 0.8),
			CFrame.new(midX, FLOOR_TOP + 0.05, team.laneZ + side * LANE_WIDTH / 2),
			team.color,
			Enum.Material.Neon
		)
	end
	part(
		parent,
		"FinishLine",
		Vector3.new(1.2, 0.1, LANE_WIDTH),
		CFrame.new(GATE_X + 6, FLOOR_TOP + 0.06, team.laneZ),
		GOLD,
		Enum.Material.Neon
	)
	local gateParts: { BasePart } = {}
	for _, side in ipairs({ -1, 1 }) do
		local pillar = part(
			parent,
			"GatePillar",
			Vector3.new(3, 18, 3),
			CFrame.new(GATE_X + 8, FLOOR_TOP + 9, team.laneZ + side * (LANE_WIDTH / 2 + 1.5)),
			STONE,
			Enum.Material.Marble
		)
		pillar.CanCollide = true
		table.insert(gateParts, pillar)
	end
	local lintel = part(
		parent,
		"GateLintel",
		Vector3.new(4, 3, LANE_WIDTH + 6),
		CFrame.new(GATE_X + 8, FLOOR_TOP + 19.5, team.laneZ),
		STONE,
		Enum.Material.Marble
	)
	table.insert(gateParts, lintel)
	Looks.cover("Gate", parent, CFrame.new(GATE_X + 8, FLOOR_TOP, team.laneZ), gateParts)
	part(
		parent,
		"GateBanner",
		Vector3.new(0.3, 7, 10),
		CFrame.new(GATE_X + 9.8, FLOOR_TOP + 14, team.laneZ),
		team.color,
		Enum.Material.Fabric
	)

	local deck = part(
		parent,
		"ArcherDeck",
		Vector3.new(8, 1, LANE_WIDTH + 4),
		CFrame.new(ARCHER_X, ARCHER_Y - 0.5, team.laneZ),
		WOOD,
		Enum.Material.WoodPlanks
	)
	deck.CanCollide = true
	local towerParts: { BasePart } = { deck }
	for _, side in ipairs({ -1, 1 }) do
		local post = part(
			parent,
			"ArcherPost",
			Vector3.new(1, ARCHER_Y, 1),
			CFrame.new(ARCHER_X, ARCHER_Y / 2, team.laneZ + side * (LANE_WIDTH / 2)),
			WOOD,
			Enum.Material.Wood
		)
		table.insert(towerParts, post)
	end
	Looks.cover("ArcherTower", parent, CFrame.new(ARCHER_X, 0, team.laneZ), towerParts)
	for i = 1, 4 do
		local z = team.laneZ + (i - 2.5) * 4.5
		local base = Vector3.new(ARCHER_X, ARCHER_Y, z)
		local body =
			part(parent, "ArcherBody", Vector3.new(1.4, 3, 1.8), CFrame.new(base + Vector3.new(0, 1.5, 0)), BRONZE)
		local head = part(
			parent,
			"ArcherHead",
			Vector3.new(1.3, 1.3, 1.3),
			CFrame.new(base + Vector3.new(0, 3.7, 0)),
			Color3.fromRGB(234, 184, 146),
			nil,
			Enum.PartType.Ball
		)
		local bow = part(
			parent,
			"ArcherBow",
			Vector3.new(0.3, 3.6, 0.3),
			CFrame.new(base + Vector3.new(-1.1, 2.2, 0)),
			WOOD,
			Enum.Material.Wood
		)
		Looks.cover("Archer", parent, CFrame.new(base), { body, head, bow })
	end
end

local function slotCFrame(team: Team, slot: Slot): CFrame
	return CFrame.new(Vector3.new(team.x, FLOOR_TOP, team.laneZ) + slot.offset)
end

local function shieldCFrame(base: CFrame, member: Member?, now: number): CFrame
	if not member or now < member.stunnedUntil then
		return base * CFrame.new(0.3, 0.9, 1.9) * CFrame.Angles(0, 0, math.rad(-70))
	elseif member.stance == "Front" then
		return base * CFrame.new(1.7, 3.1, 0)
	elseif member.stance == "Overhead" then
		return base * CFrame.new(0.2, 6.2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
	return base * CFrame.new(0.2, 2.6, 1.7) * CFrame.Angles(0, math.rad(90), 0)
end

local function rootHeight(member: Member): number
	return member.humanoid.HipHeight + member.root.Size.Y / 2
end

function ShieldWall.Run(ctx: any): { Player }
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("ShieldWall")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShieldWall"
	folder.Parent = arenas
	local arrows = Instance.new("Folder")
	arrows.Name = "Arrows"
	arrows.Parent = folder

	local oldRemote = ReplicatedStorage:FindFirstChild("ShieldWall")
	if oldRemote then
		oldRemote:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "ShieldWall"
	remote:SetAttribute("Phase", "FormUp")
	remote.Parent = ReplicatedStorage

	local rng = Random.new()
	local participants = table.clone(ctx.Players :: { any })
	for i = #participants, 2, -1 do
		local j = rng:NextInteger(1, i)
		participants[i], participants[j] = participants[j], participants[i]
	end
	local benched: { any }
	participants, benched = Rules.bench(participants)
	local groupA, groupB = Rules.split(participants)
	local size = Rules.teamSize(#participants)

	local teams: { Team } = {}
	local memberOf: { [any]: Member } = {}
	for i, group in ipairs({ groupA, groupB }) do
		local team: Team = {
			name = TEAM_LOOK[i].name,
			key = TEAM_LOOK[i].key,
			color = TEAM_LOOK[i].color,
			laneZ = LANE_Z[i],
			x = START_X,
			slots = {},
			players = group,
			staggerUntil = 0,
			banner = nil :: any,
		}
		buildLane(folder, team)
		for _, offset in ipairs(Rules.slotOffsets(size)) do
			local pad = part(
				folder,
				"Slot",
				Vector3.new(0.2, 4, 4),
				CFrame.new(),
				GOLD,
				Enum.Material.Neon,
				Enum.PartType.Cylinder
			)
			local shield =
				part(folder, "Scutum", Vector3.new(0.5, 4.4, 3), CFrame.new(), team.color, Enum.Material.Wood)
			shield.CanQuery = true
			local boss = part(
				shield,
				"Boss",
				Vector3.new(0.4, 0.9, 0.9),
				CFrame.new(),
				GOLD,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
			local weld = Instance.new("WeldConstraint")
			boss.Anchored = false
			boss.Massless = true
			weld.Part0 = shield
			weld.Part1 = boss
			weld.Parent = boss
			local look = Looks.attach("Scutum_" .. team.key, shield)
			table.insert(team.slots, { offset = offset, pad = pad, shield = shield, look = look, member = nil })
		end
		team.banner = part(folder, "Standard", Vector3.new(0.3, 4, 3), CFrame.new(), team.color, Enum.Material.Fabric)
		Looks.attach("Standard_" .. team.key, team.banner)
		table.insert(teams, team)
	end
	Looks.preload("Arrow")

	local function place(now: number)
		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}
		for _, team in ipairs(teams) do
			local back = -math.huge
			for _, slot in ipairs(team.slots) do
				local base = slotCFrame(team, slot)
				back = math.max(back, -slot.offset.X)
				table.insert(parts, slot.pad)
				table.insert(cframes, base * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)))
				slot.pad.Color = if slot.member then team.color else GOLD
				slot.pad.Transparency = if slot.member then 0.6 else 0.15
				local member = slot.member
				local shown = if member then 0 else 1
				local look = slot.look
				if look then
					look.Transparency = shown
				end
				slot.shield.Transparency = if look then 1 else shown
				local boss = slot.shield:FindFirstChild("Boss") :: BasePart?
				if boss then
					boss.Transparency = slot.shield.Transparency
				end
				table.insert(parts, slot.shield)
				table.insert(cframes, shieldCFrame(base, member, now))
				if member then
					local at = base.Position + Vector3.new(0, rootHeight(member), 0)
					member.model:PivotTo(CFrame.lookAt(at, at + Vector3.xAxis))
				end
			end
			table.insert(parts, team.banner)
			table.insert(
				cframes,
				CFrame.new(team.x - back - Rules.SLOT_SPACING * 0.8, FLOOR_TOP + 8, team.laneZ)
					* CFrame.Angles(0, math.rad(90), 0)
			)
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end

	local function lock(slot: Slot, member: Member)
		slot.member = member
		member.root.Anchored = true
		member.stance = nil
		member.raisedAt = nil
		if member.player then
			memberOf[member.player] = member
			TestBots.fireClient(remote, member.player, "Locked", true)
		end
	end

	local function release(member: Member)
		if member.root.Parent then
			member.root.Anchored = false
		end
		if member.player then
			memberOf[member.player] = nil
			TestBots.fireClient(remote, member.player, "Locked", false)
		end
	end

	local function memberFor(player: any): Member?
		local root = ctx.GetRoot(player)
		local model = root and root.Parent
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if not root or not model or not model:IsA("Model") or not humanoid or humanoid.Health <= 0 then
			return nil
		end
		return {
			player = player,
			model = model,
			root = root,
			humanoid = humanoid,
			ai = TestBots.isBot(player),
			stance = nil,
			raisedAt = nil,
			stunnedUntil = 0,
		}
	end

	for _, player in ipairs(benched) do
		TestBots.fireClient(remote, player, "Join", false)
		ctx.Eliminate(player)
	end
	for _, team in ipairs(teams) do
		for i, player in ipairs(team.players) do
			TestBots.fireClient(remote, player, "Join", true)
			local spot = Vector3.new(START_X - 16 - rng:NextNumber(0, 6), FLOOR_TOP + 4, team.laneZ + (i % 5 - 2) * 3)
			ctx.Teleport(player, CFrame.lookAt(spot, spot + Vector3.xAxis))
		end
	end
	task.wait(0.2)
	for _, team in ipairs(teams) do
		local free = 1
		for _, player in ipairs(team.players) do
			if TestBots.isBot(player) and free <= #team.slots then
				local member = memberFor(player)
				if member then
					lock(team.slots[free], member)
					free += 1
				end
			end
		end
	end

	local phase = "FormUp"
	local botRound: any = nil
	if BotKit.Skill.enabled("ShieldWall") then
		botRound = BotKit.Round.new({ mode = "ShieldWall", folder = folder })
		local function freeSlot(team: Team): Slot?
			for s = #team.slots, 1, -1 do
				if not team.slots[s].member then
					return team.slots[s]
				end
			end
			return nil
		end
		local function spawnBot(team: Team, name: string)
			for _ = 1, 3 do
				local start = freeSlot(team)
				if phase == "Over" or not start then
					return
				end
				local ok, model =
					pcall(BotKit.Body.newCharacter, name, slotCFrame(team, start) + Vector3.new(0, 3, 0), folder)
				if ok then
					local slot = freeSlot(team)
					local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
					local humanoid = model:FindFirstChildOfClass("Humanoid")
					if phase == "Over" or not slot or not root or not humanoid then
						model:Destroy()
						return
					end
					botRound.add({ body = BotKit.Body.humanoid(model), actions = {} })
					lock(slot, {
						player = nil,
						model = model,
						root = root,
						humanoid = humanoid,
						ai = true,
						stance = nil,
						raisedAt = nil,
						stunnedUntil = 0,
					})
					return
				end
				warn("Shield Wall: bot load failed, retrying: " .. tostring(model))
				task.wait(0.5)
			end
		end
		for t, team in ipairs(teams) do
			for b = 1, #team.slots - #team.players do
				task.spawn(spawnBot, team, `Legionary {t}-{b}`)
			end
		end
		botRound.start()
	end

	local gate = Remotes.gate("ShieldWall")
	remote.OnServerEvent:Connect(function(player: Player, ...: any)
		local valid, action, dir = gate:check(player, ...)
		if not valid or action ~= "Raise" or phase ~= "March" or not ctx.IsAlive(player) then
			return
		end
		local member = memberOf[player]
		if not member or os.clock() < member.stunnedUntil then
			return
		end
		member.stance = dir
		member.raisedAt = os.clock()
	end)

	local function joinWaiting()
		for _, team in ipairs(teams) do
			for _, player in ipairs(team.players) do
				if memberOf[player] or not ctx.IsAlive(player) then
					continue
				end
				local root = ctx.GetRoot(player)
				if not root then
					continue
				end
				for _, slot in ipairs(team.slots) do
					if not slot.member then
						local d = slotCFrame(team, slot).Position - root.Position
						if Vector3.new(d.X, 0, d.Z).Magnitude <= JOIN_RADIUS then
							local member = memberFor(player)
							if member then
								lock(slot, member)
							end
							break
						end
					end
				end
			end
		end
	end

	local function dropLost()
		for _, team in ipairs(teams) do
			for _, slot in ipairs(team.slots) do
				local member = slot.member
				if
					member
					and (
						not member.model.Parent
						or not member.root.Parent
						or member.humanoid.Health <= 0
						or (member.player and not ctx.IsAlive(member.player))
					)
				then
					release(member)
					slot.member = nil
				end
			end
		end
	end

	local function progress(team: Team): number
		return (team.x - START_X) / Rules.LANE_LENGTH
	end

	local function arrow(from: Vector3, to: Vector3)
		local look = Looks.place("Arrow", arrows, CFrame.lookAt(from, to))
		local a: BasePart = look
			or part(
				arrows,
				"Arrow",
				Vector3.new(0.15, 0.15, 3),
				CFrame.lookAt(from, to),
				Color3.fromRGB(90, 60, 35),
				Enum.Material.Wood
			)
		a.CanQuery = false
		TweenService:Create(
			a,
			TweenInfo.new(FLIGHT, Enum.EasingStyle.Linear),
			{ CFrame = CFrame.lookAt(to, to + (to - from)) * (if look then Looks.TURN else CFrame.identity) }
		):Play()
		Debris:AddItem(a, FLIGHT + 0.25)
	end

	local function sendArrows(volley: Volley)
		for _, team in ipairs(teams) do
			for _, slot in ipairs(team.slots) do
				local base = slotCFrame(team, slot)
				local ahead = Vector3.new(Rules.FULL_SPEED * FLIGHT, 0, 0)
				local member = slot.member
				local guarded = member and member.stance == volley.dir and os.clock() >= member.stunnedUntil
				local target = if guarded and member
					then shieldCFrame(base, member, os.clock()).Position + ahead
					else base.Position + Vector3.new(0, 3, 0) + ahead
				local from = if volley.dir == "Front"
					then Vector3.new(ARCHER_X, ARCHER_Y + 2.5, team.laneZ + rng:NextNumber(-8, 8))
					else target + Vector3.new(-18 + rng:NextNumber(-4, 4), 60, rng:NextNumber(-6, 6))
				arrow(from, target)
			end
			for _ = 1, 4 do
				local hit = Vector3.new(
					team.x + rng:NextNumber(-12, 18),
					FLOOR_TOP + 0.6,
					team.laneZ + rng:NextNumber(-LANE_WIDTH / 2, LANE_WIDTH / 2)
				)
				local from = if volley.dir == "Front"
					then Vector3.new(ARCHER_X, ARCHER_Y + 2.5, team.laneZ)
					else hit + Vector3.new(-18, 60, 0)
				arrow(from, hit)
			end
		end
	end

	local function resolve(volley: Volley, now: number): number
		local hits = 0
		for _, team in ipairs(teams) do
			for _, slot in ipairs(team.slots) do
				local member = slot.member
				if not member or now < member.stunnedUntil then
					continue
				end
				local stance = Rules.stanceFor(member.stance, member.raisedAt, volley.warnedAt)
				if Rules.isHit(stance, volley.dir) then
					hits += 1
					member.stunnedUntil = now + Rules.STUN
					member.stance = nil
					team.staggerUntil = now + Rules.STAGGER
					if member.player then
						TestBots.fireClient(remote, member.player, "Hit", Rules.STUN)
					end
				end
			end
		end
		return hits
	end

	local function thinkBots(volley: Volley, now: number)
		local profile = BotKit.Skill.read("ShieldWall")
		for _, team in ipairs(teams) do
			for _, slot in ipairs(team.slots) do
				local member = slot.member
				if member and member.ai then
					member.thinkAt = now + BotKit.Skill.react(profile, rng) + BOT_LATE
					member.thinkStance = if rng:NextNumber() < profile.mistake * 2
						then (if volley.dir == "Front" then "Overhead" else "Front")
						else volley.dir
				end
			end
		end
	end

	local function stepBots(now: number)
		for _, team in ipairs(teams) do
			for _, slot in ipairs(team.slots) do
				local member = slot.member
				if member and member.ai and member.thinkAt and now >= member.thinkAt then
					member.thinkAt = nil
					if now >= member.stunnedUntil then
						member.stance = member.thinkStance
						member.raisedAt = now
					end
				end
			end
		end
	end

	local winners: { Player } = {}
	local ok, err = pcall(function()
		place(os.clock())
		local formUpEnd = os.clock() + Rules.FORM_UP
		while os.clock() < formUpEnd and ctx.ShouldContinue() do
			dropLost()
			joinWaiting()
			place(os.clock())
			ctx.SetStatus(
				string.format("Shield Wall | Step on a glowing slot! March in %d", math.ceil(formUpEnd - os.clock()))
			)
			RunService.Heartbeat:Wait()
		end

		phase = "March"
		remote:SetAttribute("Phase", "March")
		local marchStart = os.clock()
		local nextVolley = marchStart + Rules.FIRST_VOLLEY
		local history: { Direction } = {}
		local volley: Volley? = nil
		local flash: string? = nil
		local flashUntil = 0
		local finished: Team? = nil
		local last = os.clock()

		while ctx.ShouldContinue() and not finished do
			local now = os.clock()
			local dt = math.min(now - last, 0.1)
			last = now
			if now - marchStart >= Rules.TIME_LIMIT then
				break
			end
			dropLost()
			joinWaiting()

			if not volley and now >= nextVolley then
				local lead = math.max(progress(teams[1]), progress(teams[2]))
				local dir = Rules.nextDirection(history, rng:NextNumber())
				table.insert(history, dir)
				local warn = Rules.warnTime(lead)
				volley = { dir = dir, warnedAt = now, impactAt = now + warn, arrowsSent = false }
				for _, team in ipairs(teams) do
					for _, slot in ipairs(team.slots) do
						if slot.member then
							slot.member.stance = nil
						end
					end
				end
				remote:FireAllClients("Volley", dir, warn)
				thinkBots(volley :: Volley, now)
			end

			local v = volley
			if v then
				stepBots(now)
				if not v.arrowsSent and now >= v.impactAt - FLIGHT then
					v.arrowsSent = true
					sendArrows(v)
				end
				if now >= v.impactAt then
					local hits = resolve(v, now)
					flash = if hits == 0
						then "Every shield held!"
						elseif hits == 1 then "1 legionary hit!"
						else string.format("%d legionaries hit!", hits)
					flashUntil = now + 1.5
					volley = nil
					nextVolley = now + rng:NextNumber(Rules.VOLLEY_GAP_MIN, Rules.VOLLEY_GAP_MAX)
				end
			end

			for _, team in ipairs(teams) do
				local ready = 0
				for _, slot in ipairs(team.slots) do
					if slot.member and now >= slot.member.stunnedUntil then
						ready += 1
					end
				end
				team.x = math.min(team.x + Rules.speed(#team.slots, ready, now < team.staggerUntil) * dt, GATE_X)
				if team.x >= GATE_X and not finished then
					finished = team
				end
			end
			place(now)

			local left = math.max(0, math.ceil(Rules.TIME_LIMIT - (now - marchStart)))
			local lineText = string.format(
				"%s %d%% | %s %d%% | %ds",
				teams[1].name,
				math.floor(progress(teams[1]) * 100),
				teams[2].name,
				math.floor(progress(teams[2]) * 100),
				left
			)
			if volley then
				ctx.SetStatus(string.format("ARROWS! Shields %s! | %s", string.upper(volley.dir), lineText))
			elseif flash and now < flashUntil then
				ctx.SetStatus(flash .. " | " .. lineText)
			else
				ctx.SetStatus("Shield Wall | " .. lineText)
			end
			RunService.Heartbeat:Wait()
		end

		local winner: Team? = finished
		if not winner then
			local lead = Rules.leader(progress(teams[1]), progress(teams[2]))
			winner = if lead == 0 then nil else teams[lead]
		end
		for _, team in ipairs(teams) do
			if winner == nil or winner == team then
				for _, player in ipairs(team.players) do
					if ctx.IsAlive(player) then
						table.insert(winners, player)
					end
				end
			end
		end
		ctx.SetStatus(if winner then winner.name .. " reaches the gate first!" else "The legions tie!")
	end)
	if not ok then
		warn("Shield Wall error: " .. tostring(err))
	end

	phase = "Over"
	remote:SetAttribute("Phase", "Over")
	for _, team in ipairs(teams) do
		for _, slot in ipairs(team.slots) do
			local member = slot.member
			if member then
				release(member)
				slot.member = nil
			end
		end
	end
	if botRound then
		botRound.stop()
	end
	task.delay(0.5, function()
		remote:Destroy()
		folder:Destroy()
	end)
	return winners
end

return ShieldWall
