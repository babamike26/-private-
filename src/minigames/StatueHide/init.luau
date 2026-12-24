--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BotKit = require(ReplicatedStorage:WaitForChild("BotKit"))
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local Rules = require(script.Rules)
local Looks = require(script.Looks)

local StatueHide = {}
StatueHide.Name = "Statue Hide"
StatueHide.Description = "Hide among the gods in darkness. Seekers, strike the impostors in daylight!"

local TweenService = game:GetService("TweenService")
local swingInfo = TweenInfo.new(0.175, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true)

local function equip(m: any)
	local hand = m.model:FindFirstChild("RightHand") or m.model:FindFirstChild("Right Arm") or m.root
	local hammer = Instance.new("Model")
	hammer.Name = "StatueHammer"
	local function piece(name: string, size: Vector3, material: Enum.Material, color: Color3)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Material = material
		part.Color = color
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Parent = hammer
		return part
	end
	local handle = piece("Handle", Vector3.new(0.25, 3, 0.25), Enum.Material.Wood, Color3.fromRGB(120, 74, 38))
	local head = piece("Head", Vector3.new(0.95, 1, 1.8), Enum.Material.Slate, Color3.fromRGB(125, 122, 117))
	local grip = Instance.new("Weld")
	grip.Part0 = hand
	grip.Part1 = handle
	grip.C0 = if hand == m.root
		then CFrame.new(1.5, 0.5, -1)
		else CFrame.new(0, if hand.Name == "Right Arm" then -hand.Size.Y * 0.4 else 0, -0.9) * CFrame.Angles(
			-math.pi / 2,
			0,
			0
		)
	grip.Parent = handle
	local joint = Instance.new("Weld")
	joint.Part0 = handle
	joint.Part1 = head
	joint.C0 = CFrame.new(0, 1.4, 0)
	joint.Parent = head
	hammer.Parent = m.model
	m.hammer = hammer
	local shoulder = m.model:FindFirstChild("RightShoulder", true) or m.model:FindFirstChild("Right Shoulder", true)
	if shoulder and shoulder:IsA("Motor6D") then
		m.shoulder = shoulder
		m.rest = shoulder.C0
		local pivot = CFrame.new(m.rest.Position)
		local raised = pivot * CFrame.Angles(math.rad(80), 0, 0) * m.rest.Rotation
		m.swing = TweenService:Create(shoulder, swingInfo, { C0 = raised })
	end
end

local function unequip(m: any)
	if m.hammer then
		m.hammer:Destroy()
		m.hammer = nil
		if m.swing then
			m.swing:Cancel()
			if m.shoulder.Parent then
				m.shoulder.C0 = m.rest
			end
			m.swing:Destroy()
			m.swing = nil
		end
	end
end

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

local function shuffle(list: { any })
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function live(ctx: any, m: any)
	return m.root.Parent
		and m.model.Parent
		and m.hum.Health > 0
		and (not m.player or (ctx.IsAlive(m.player) and m.player.Character == m.model))
end

local function release(m: any, pos: Vector3?, stillHiding: boolean?)
	if not stillHiding and m.hum.Parent then
		m.hum.DisplayDistanceType = m.display
	end
	if not m.root.Parent then
		return
	end
	if pos and m.model.Parent then
		m.model:PivotTo(CFrame.new(pos + Vector3.yAxis * 3))
	end
	m.root.Anchored = m.anchored
	for item, value in m.saved do
		if item.Parent then
			item.Transparency = value
		end
	end
	table.clear(m.saved)
end

local function park(m: any)
	m.root.Anchored = true

	for _, p in m.model:GetDescendants() do
		if p:IsA("BasePart") or p:IsA("Decal") then
			m.saved[p] = p.Transparency
			p.Transparency = 1
		end
	end
	-- A transparent character left inside a statue would replicate its location.
	m.model:PivotTo(CFrame.new(0, -40, 0))
end

function StatueHide.Run(ctx: any): { Player }
	local folder = Instance.new("Folder")
	folder.Name = "StatueHide"
	folder.Parent = workspace:FindFirstChild("Arenas") or workspace
	local remote = Instance.new("RemoteEvent")
	remote.Name = "StatueHide"
	local round = BotKit.Round.new({ mode = "StatueHide", folder = folder })
	local members: { any } = {}
	local byPlayer: { [any]: any } = {}
	local pads: { Vector3 } = {}
	local gods: { number } = {}
	local owners: { [number]: any } = {}
	local phase = "Setup"
	local deadline = 0
	local winners = {}
	local function send(m: any)
		if not m.ai and (phase == "Light" or phase == "Dark") then
			TestBots.fireClient(
				remote,
				m.player,
				"State",
				phase,
				m.seeker,
				m.slot,
				if phase == "Dark" and m.seeker then {} else gods,
				pads
			)
		end
	end
	local function broadcast()
		for _, m in members do
			send(m)
		end
	end
	local function nearestFree(m: any, skip: number?)
		local best, dist = nil, math.huge
		for i, pos in pads do
			if i ~= skip and gods[i] == 0 then
				local d = (pos - m.root.Position).Magnitude
				if d < dist then
					best, dist = i, d
				end
			end
		end
		return best
	end
	local function claim(m: any, i: number)
		m.slot = i
		owners[i] = m
		gods[i] = rng:NextInteger(1, 6)
		park(m)
	end
	local function strike(m: any)
		local now = os.clock()
		if
			phase ~= "Light"
			or now >= deadline
			or not m
			or not m.seeker
			or not live(ctx, m)
			or now < m.ready
			or now < m.stun
		then
			return
		end
		m.ready = now + Rules.cooldown
		if m.ai then
			m.goal = nil
			m.lookUntil = nil
			m.think = now + rng:NextNumber(2, 4)
		end
		if m.swing and m.swing.PlaybackState ~= Enum.PlaybackState.Playing then
			m.swing:Play()
		end
		remote:FireAllClients("Swing", m.model)
		local targets = {}
		for i, god in gods do
			if god ~= 0 then
				targets[i] = pads[i] + Vector3.yAxis * 3
			end
		end
		local i = Rules.target(m.root.Position, m.root.CFrame.LookVector, targets)
		if not i then
			return
		end
		local h = owners[i]
		if h and not live(ctx, h) then
			return
		end
		owners[i] = nil
		gods[i] = 0
		remote:FireAllClients("Crumble", i)
		if h then
			h.slot = nil
			h.seeker = true
			h.goal = nil
			release(h, pads[i])
			equip(h)
			if not h.ai then
				for _, other in members do
					if not other.seeker and live(ctx, other) then
						TestBots.fireClient(remote, h.player, "Caught")
						break
					end
				end
			end
			h.ready = now + 5
		else
			m.stun = now + Rules.stun
			m.root.Anchored = true
			if not m.ai then
				TestBots.fireClient(remote, m.player, "Stunned", Rules.stun)
			end
		end
		broadcast()
	end
	local function add(player: any, model: any, seeker: boolean)
		local root = model and model:FindFirstChild("HumanoidRootPart")
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			return
		end
		local m = {
			player = player,
			model = model,
			root = root,
			hum = hum,
			ai = not player or TestBots.isBot(player),
			first = seeker,
			seeker = seeker,
			ready = 0,
			stun = 0,
			think = 0,
			saved = {},
			anchored = root.Anchored,
			display = hum.DisplayDistanceType,
		}
		table.insert(members, m)
		if seeker then
			equip(m)
		else
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		if player then
			byPlayer[player] = m
		end
	end
	local startDecoys = 0
	local function setup()
		Looks.prepare()
		Looks.publish(remote)
		remote.Parent = ReplicatedStorage
		local players = table.clone(ctx.GetAlive())
		shuffle(players)
		local seekers, botSeekers, bots, count, decoys = Rules.counts(#players, BotKit.Skill.enabled("StatueHide"))
		startDecoys = decoys
		for n = 1, botSeekers + bots do
			local name = "Gladiator " .. n
			for attempt = 1, 3 do
				local ok, model = pcall(BotKit.Body.newCharacter, name, CFrame.new(0, ctx.FloorY + 4, 0), folder)
				if ok and model then
					colorBot(model)
					round.add({
						body = BotKit.Body.humanoid(model, { walkSpeed = 16 * round.skill.speed }),
						actions = {},
					})
					add(nil, model, n <= botSeekers)
					break
				end
				local partial = folder:FindFirstChild(name)
				if partial then
					partial:Destroy()
				end
				if attempt == 3 then
					warn("[StatueHide] Skipping " .. name .. " after 3 spawn attempts: " .. tostring(model))
				end
			end
		end
		for n, p in players do
			if ctx.IsAlive(p) then
				add(p, p.Character, n <= seekers)
			end
		end
		pads = Rules.layout(count, ctx.FloorY + 1.6)
		for index, pos in pads do
			Looks.pad(folder, pos).Name = tostring(index)
			gods[index] = if index <= decoys then rng:NextInteger(1, 6) else 0
		end
		shuffle(gods)
		for n, m in members do
			local a = 2 * math.pi * n / #members
			m.model:PivotTo(
				CFrame.new(
					Vector3.new(math.cos(a), 0, math.sin(a)) * (if m.seeker then 10 else 50)
						+ Vector3.yAxis * (ctx.FloorY + 4)
				)
			)
		end
		TestBots.setGoal(function(bot: any, pos: Vector3)
			local m = byPlayer[bot]
			return if m and m.goal and not m.lookUntil then pads[m.goal] else pos
		end)
		local gate = Remotes.gate("StatueHide")
		remote.OnServerEvent:Connect(function(player: Player, ...: any)
			local valid, action = gate:check(player, ...)
			if valid and action == "Strike" then
				strike(byPlayer[player])
			end
		end)
	end

	local function dark()
		remote:FireAllClients("Scrapes")
		for _, m in members do
			m.goal = nil
			m.lookUntil = nil
			m.previous = m.slot
			if m.seeker then
				m.root.Anchored = true
			elseif m.slot then
				local i = m.slot
				owners[i] = nil
				gods[i] = 0
				m.slot = nil
				release(m, Rules.releasePoint(pads[i]), true)
			end
		end
		local full, empty = {}, {}
		for i, g in gods do
			gods[i] = math.abs(g)
			table.insert(if g == 0 then empty else full, i)
		end
		shuffle(full)
		shuffle(empty)
		Rules.refill(gods, empty, startDecoys, function()
			return rng:NextInteger(1, 6)
		end)
		for n = 1, math.min(Rules.moves, #full, #empty) do
			gods[empty[n]] = gods[full[n]]
			gods[full[n]] = 0
		end
	end
	local function light()
		for _, m in members do
			m.goal = nil
			if m.seeker then
				m.root.Anchored = os.clock() < m.stun
			elseif not m.slot then
				local i = nearestFree(m)
				if i then
					claim(m, i)
				end
			end
		end
		for i, g in gods do
			local m = owners[i]
			if g ~= 0 and m and m.previous == i then
				gods[i] = -g
			end
		end
		task.delay(Rules.glow, function()
			if phase == "Light" then
				for i, g in gods do
					gods[i] = math.abs(g)
				end
				remote:FireAllClients("Fade")
			end
		end)
	end

	local function step(m: any, now: number)
		if m.seeker then
			if phase ~= "Light" or now < m.stun then
				return
			end
			if m.lookUntil and gods[m.goal] ~= 0 then
				if now >= m.lookUntil and now >= m.ready then
					m.root.Anchored = false
					strike(m)
				end
				return
			end
			m.lookUntil = nil
			m.root.Anchored = false
		elseif m.slot or phase ~= "Dark" then
			return
		else
			local i = nearestFree(m)
			if i then
				local d = m.root.Position - pads[i]
				if Rules.inRange(d) then
					claim(m, i)
					m.goal = nil
					broadcast()
					return
				end
			end
		end
		if not m.ai or now < m.think or now < m.ready then
			return
		end
		m.think = now + round.skill.think
		local i = m.goal
		if not m.seeker then
			i = nearestFree(m, m.previous)
		elseif not i or gods[i] == 0 then
			i = Rules.chooseGoal(m.root.Position, pads, gods, function(limit)
				return rng:NextInteger(1, limit)
			end)
		end
		m.goal = i
		if not i then
			return
		end
		local delta = pads[i] + Vector3.yAxis * 3 - m.root.Position
		if m.seeker and delta.Magnitude <= Rules.reach then
			m.lookUntil = now + rng:NextNumber(1.5, 3)
			m.root.Anchored = true
			m.hum:MoveTo(m.root.Position)
			local aim = Vector3.new(delta.X, 0, delta.Z)
			if aim.Magnitude > 0.01 then
				m.root.CFrame = CFrame.lookAt(m.root.Position, m.root.Position + aim)
			end
			m.lastPosition = nil
		else
			if m.lastPosition and (m.root.Position - m.lastPosition).Magnitude < 1 then
				m.hum.Jump = true
			end
			m.lastPosition = m.root.Position
			m.hum:MoveTo(pads[i])
		end
	end

	local function prune()
		local hiding, seeking, participants = 0, 0, 0
		for n = #members, 1, -1 do
			local m = members[n]
			if not live(ctx, m) then
				unequip(m)
				if m.slot then
					owners[m.slot] = nil
					gods[m.slot] = 0
				end
				if m.player then
					byPlayer[m.player] = nil
					if m.player.Parent then
						TestBots.fireClient(remote, m.player, "Clear")
					end
				end
				release(m, if m.slot then pads[m.slot] else nil)
				table.remove(members, n)
				broadcast()
			else
				if m.player then
					participants += 1
				end
				if m.seeker then
					seeking += 1
				else
					hiding += 1
				end
			end
		end
		return hiding, seeking, participants
	end
	local ok, err = pcall(function()
		setup()
		local stepIndex = 1
		local last = -1
		while true do
			local hiding, seeking, participants = prune()
			if participants == 0 or hiding == 0 or seeking == 0 then
				break
			end
			local now = os.clock()
			if now >= deadline then
				local duration
				phase, duration = Rules.phase(stepIndex)
				if phase == "End" then
					break
				end
				stepIndex += 1
				deadline = now + duration
				if phase == "Dark" then
					dark()
				else
					light()
				end
				broadcast()
			end
			local seconds = math.ceil(deadline - now)
			if seconds ~= last then
				last = seconds
				ctx.SetStatus(
					string.format(
						"Statue Hide | %s %d/6 | %ds | %d hiding",
						phase,
						math.floor(stepIndex / 2),
						seconds,
						hiding
					)
				)
			end
			for _, m in members do
				step(m, now)
			end
			task.wait(0.05)
		end
		winners = Rules.winners(members)
	end)
	phase = "End"
	TestBots.setGoal(nil)
	if remote.Parent then
		remote:FireAllClients("Clear")
	end
	remote:Destroy()
	for _, m in members do
		unequip(m)
		release(m, if m.slot then pads[m.slot] else nil)
	end
	round.stop()
	folder:Destroy()
	if not ok then
		warn("[StatueHide] " .. tostring(err))
	end
	return winners
end
return StatueHide
