--!strict
local Storage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Actions = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local player = Players.LocalPlayer
local guiParent = player:WaitForChild("PlayerGui")
local V = Vector3.new
local rgb = Color3.fromRGB
local gold = rgb(255, 218, 138)
local pink = rgb(255, 116, 145)
local dark = rgb(59, 18, 48)
local action = "MazeRaceUse"

local function flat(v: Vector3)
	return V(v.X, 0, v.Z)
end

local Flow = require(Storage:WaitForChild("MazeRace"):WaitForChild("Flow"))
local Sludge = require(script.Parent.MazeSludge)

local function monster(folder: Folder, m: Flow.Layout, cells: { Flow.Cell }, floorY: number)
	local origin = V(0, floorY, 0)
	local function part(size: Vector3, color: Color3, round: boolean)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 1
		p.Reflectance = 0.09
		p.Shape = Enum.PartType.Block
		if round then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Size = size
		p.Color = color
		p.Parent = folder
		return p
	end

	local bodies = Sludge.boxes(m, cells)
	local skins = {}
	for i in bodies do
		skins[i] = part(Vector3.one, pink, false)
	end
	local palette = { pink, rgb(231, 79, 128), rgb(255, 149, 168), rgb(208, 62, 112) }
	local blobs = {}
	for i = 1, Sludge.blobs do
		blobs[i] = part(Vector3.one, palette[1 + i % 4], true)
	end
	local faces = {}
	for i = 1, Sludge.faces do
		local parts = {}
		for j = 1, Sludge.features do
			parts[j] = part(Vector3.one, pink, j > 4)
		end
		faces[i] = parts
	end
	local owners: { [BasePart]: number } = {}
	local moving: { BasePart } = {}
	local frames: { CFrame } = {}
	local function move(p: BasePart, cf: CFrame, size: Vector3, color: Color3, alpha: number?)
		p.Size = size
		p.Color = color
		p.Transparency = alpha or 0
		table.insert(moving, p)
		table.insert(frames, cf)
	end
	local racers: { BasePart } = {}
	local refresh = 0
	local lastTick = -1
	return function(t: number, distance: number, camera: Vector3?)
		local tickIndex = math.floor(t * 10)
		local farUpdate = tickIndex ~= lastTick
		lastTick = tickIndex
		local function update(base: Vector3)
			return farUpdate or (camera ~= nil and (camera - base - V(0, 12, 0)).Magnitude <= 120)
		end
		if t >= refresh then
			refresh = t + 0.25
			table.clear(racers)
			local function add(model: Instance?)
				local root = model and model:FindFirstChild("HumanoidRootPart")
				if
					root
					and root:IsA("BasePart")
					and flat(root.Position).Magnitude <= 208
					and math.abs(root.Position.Y - floorY) < 20
				then
					table.insert(racers, root)
				end
			end
			for _, p in Players:GetPlayers() do
				add(p.Character)
			end
			local arenas = workspace:FindFirstChild("Arenas") or workspace
			local maze = arenas:FindFirstChild("MazeRace")
			if maze then
				for _, child in maze:GetChildren() do
					if child:IsA("Model") then
						add(child)
					end
				end
			end
		end

		table.clear(moving)
		table.clear(frames)
		for i, b in bodies do
			local p = skins[i]
			local c = cells[b.id]
			if not b.waiting and distance <= c[2] then
				continue
			end
			if p.Transparency < 1 and not update(p.Position - V(0, 12, 0)) then
				continue
			end
			local cf, size = Sludge.box(m, c, b, distance, t)
			if cf and size then
				move(p, cf + origin, size, pink:Lerp(palette[2], 0.5 + 0.35 * math.sin(t * 2 - c[2] * 0.13)))
			end
		end
		local fronts: { any } = {}
		local tails: { any } = {}
		for id, c in cells do
			if distance < c[2] or distance >= c[3] + 17 then
				continue
			end
			local cf, w = Sludge.front(m, id, c, math.min(distance, c[3]) - c[2])
			local base = cf.Position + origin
			local list = if distance < c[3] then fronts else tails
			table.insert(list, {
				id = id,
				cf = cf + origin,
				width = w,
				near = update(base),
				range = (base - (camera or origin)).Magnitude,
			})
		end
		table.sort(fronts, function(a, b)
			return a.range < b.range
		end)
		local used = 0
		local function allocate(key: number, near: boolean)
			if used >= #blobs then
				return nil
			end
			used += 1
			local p = blobs[used]
			if not near and owners[p] == key then
				return nil
			end
			owners[p] = key
			return p
		end
		for tier = 0, 4 do
			for _, list in { fronts, tails } do
				for _, f in list do
					local id = f.id
					local c = cells[id]
					if distance - c[2] <= tier * 4 - 1 or distance - c[3] > tier * 4 + 4 then
						continue
					end
					local p = allocate(id * 10 + tier, f.near)
					if p then
						local cf, size = Sludge.blob(m, id, c, distance, t, tier)
						if cf and size then
							move(p, cf + origin, size, palette[1 + (id + tier) % 4])
						else
							p.Transparency = 1
						end
					end
				end
			end
		end
		for i, face in faces do
			local f = fronts[i]
			if not f then
				for _, p in face do
					p.Transparency = 1
				end
				owners[face[1]] = nil
				continue
			end
			local id = f.id
			local phase = t * 3.4 + id * 2.4
			local scale = math.clamp(f.width / 22, 0.32, 1.25)
			for j = 1, 2 do
				local p = allocate(id * 10 + 5 + j, f.near)
				if p then
					local age = (t * 0.85 + j * 0.5 + id * 0.27) % 1
					local diameter = scale * (0.5 + age * 1.6)
					move(
						p,
						f.cf * CFrame.new((j * 2 - 3) * scale * (6 + math.sin(phase)), scale * (7 + age * 11), 5),
						V(diameter, diameter, diameter),
						rgb(255, 196, 209),
						0.25 + 0.75 * age ^ 5
					)
				end
			end
			if not f.near and owners[face[1]] == id then
				continue
			end
			owners[face[1]] = id
			local frame = f.cf
				* CFrame.new(math.sin(phase * 0.46) * scale, 0.55 * math.sin(phase), 0)
				* CFrame.Angles(0, 0, 0.09 * math.cos(phase * 0.65))
			local function pose(x: number, y: number, z: number)
				return frame * CFrame.new(x * scale, y * scale, z * scale)
			end
			local function feature(n: number, cf: CFrame, size: Vector3, color: Color3, hide: boolean?)
				move(face[n], cf, size * scale, color, if hide then 1 else 0)
			end
			local opening = 3 + 1.8 * math.sin(phase * 1.5)
			local mouth = pose(0, 7, 3.5)
			local hide = camera ~= nil and (camera - mouth.Position).Magnitude < 5 * scale + 4
			feature(5, mouth, V(10, opening, 2), dark, hide)
			feature(6, pose(0, 7 - opening * 0.28, 2.5), V(6, 1, 1), palette[2], hide)
			for j = 1, 4 do
				feature(
					j,
					pose((j - 2.5) * 1.55, 6.5 + opening * 0.42, 2.3),
					V(1.25, 1.3, 0.6),
					rgb(255, 245, 205),
					hide
				)
			end
			local target = pose(0, 5, -15)
			local nearest = math.huge
			for _, root in racers do
				local range = (root.Position - frame.Position).Magnitude
				if range < nearest then
					nearest = range
					target = CFrame.new(root.Position)
				end
			end
			local blink = math.max(0, 1 - math.abs((t + id * 0.3) % 3.7 - 0.14) / 0.14)
			for j, s in { -1, 1 } do
				local n = 7 + (j - 1) * 5
				local eye = pose(s * 3, 12 + 0.45 * math.sin(phase + s), 6)
				local gaze = eye:PointToObjectSpace(target.Position)
				gaze = gaze / math.max(0.01, gaze.Magnitude)
				feature(n, eye, V(5, 5, 3.6), rgb(255, 247, 211), blink > 0.9)
				feature(
					n + 1,
					eye * CFrame.new(V(gaze.X + 0.28 * math.sin(phase), gaze.Y + 0.28 * math.cos(phase), -1.7) * scale),
					V(2.3, 2.3, 1),
					dark,
					blink > 0.9
				)
				feature(
					n + 2,
					eye * CFrame.new(0, (1 - blink) * 1.9 * scale, -2 * scale),
					V(5, 1.3 + 3.8 * blink, 1),
					palette[4]
				)
				local shoulder = pose(s * 7, 10, 7).Position
				local hand = pose(s * 8, 7 + 2 * math.sin(phase + s), 1.4 + 2 * math.cos(phase + s))
				local mid = (shoulder + hand.Position) / 2
				local close = camera ~= nil and (camera - mid).Magnitude < 4 + 4 * scale
				feature(
					n + 3,
					CFrame.lookAt(mid, hand.Position),
					V(2, 2, (hand.Position - shoulder).Magnitude / scale + 1),
					palette[2],
					close
				)
				feature(n + 4, hand, V(3, 3, 2), pink, close)
			end
		end
		for i = used + 1, #blobs do
			if not owners[blobs[i]] then
				break
			end
			blobs[i].Transparency = 1
			owners[blobs[i]] = nil
		end
		workspace:BulkMoveTo(moving, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function watch(remote: Instance)
	if remote.Name ~= "MazeRace" or not remote:IsA("RemoteEvent") then
		return
	end
	local event: RemoteEvent = remote
	local active = false
	local oldZoom = player.CameraMaxZoomDistance
	local connections: { RBXScriptConnection } = {}
	local effects: { Instance } = {}
	local function keep<T>(object: T): T
		table.insert(effects, object :: any)
		return object
	end
	local roundConnections: { RBXScriptConnection } = {}
	local wall: Folder? = nil
	local hiddenParts: { [BasePart | Decal]: boolean } = {}
	local function hideRacer(character: Model?)
		for part in hiddenParts do
			if not character or not part:IsDescendantOf(character) then
				part.LocalTransparencyModifier = 0
				hiddenParts[part] = nil
			end
		end
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") or part:IsA("Decal") then
					part.LocalTransparencyModifier = 1
					hiddenParts[part] = true
				end
			end
		end
	end
	local function out()
		hideRacer(nil)
		if active then
			active = false
			Actions:UnbindAction(action)
			player.CameraMaxZoomDistance = oldZoom
		end
		for _, c in connections do
			c:Disconnect()
		end
		for _, obj in effects do
			obj:Destroy()
		end
		table.clear(connections)
		table.clear(effects)
	end
	local function clear()
		out()
		if wall then
			Run:UnbindFromRenderStep(action)
			wall:Destroy()
			wall = nil
		end
		for _, c in roundConnections do
			c:Disconnect()
		end
		table.clear(roundConnections)
	end
	local function strand(a: BasePart, b: BasePart, from: Vector3, to: Vector3, duration: number)
		local first = keep(Instance.new("Attachment"))
		local last = keep(Instance.new("Attachment"))
		first.Position = from
		last.Position = to
		first.Parent = a
		last.Parent = b
		local beam = Instance.new("Beam")
		beam.Attachment0 = first
		beam.Attachment1 = last
		beam.Color = ColorSequence.new(gold)
		beam.Width0 = 0.16
		beam.Width1 = 0.16
		beam.FaceCamera = true
		beam.Parent = first
		task.delay(duration, function()
			first:Destroy()
			last:Destroy()
		end)
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "MazeRace"
	gui.ResetOnSpawn = false
	local status = Instance.new("TextLabel")
	status.AnchorPoint = Vector2.new(0.5, 1)
	status.Position = UDim2.fromScale(0.5, 0.86)
	status.Size = UDim2.fromOffset(278, 34)
	status.BackgroundColor3 = rgb(32, 23, 44)
	status.TextColor3 = gold
	status.Font = Enum.Font.GothamBold
	status.TextSize = 15
	status.BorderSizePixel = 0
	status.Text = "The wall is hungry..."
	status.Parent = gui
	local meter = Instance.new("Frame")
	meter.Position = UDim2.fromScale(0, 1)
	meter.Size = UDim2.fromOffset(0, 5)
	meter.BorderSizePixel = 0
	meter.Parent = status
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0.5, 0)
	button.Position = UDim2.new(0.5, 0, 0.86, 10)
	button.Size = UDim2.fromOffset(200, 44)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 16
	button.TextColor3 = dark
	button.BackgroundColor3 = gold
	button.Visible = false
	button.Parent = gui
	Instance.new("UICorner", button)
	local held = false
	local ready = 0
	local function use()
		local now = workspace:GetServerTimeNow()
		if active and held and now >= ready then
			ready = now + 0.2
			event:FireServer("Use")
		end
	end
	local function start(startTime: number, speed: number, count: number, cells: { Flow.Cell }, y: number)
		local m = Flow.layout(count)
		local folder = Instance.new("Folder")
		wall = folder
		folder.Name = "HungryWall"
		local draw = monster(folder, m, cells, y)
		folder.Parent = workspace
		local function travelled(t: number)
			return math.max(0, t - startTime) * speed
		end
		local function spectate()
			local t = workspace:GetServerTimeNow()
			local camera = workspace.CurrentCamera
			draw(t, travelled(t), if camera then camera.CFrame.Position else nil)
		end
		local character = player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 then
			Run:BindToRenderStep(action, Enum.RenderPriority.Camera.Value + 1, spectate)
			return
		end
		active = true
		oldZoom = player.CameraMaxZoomDistance
		player.CameraMaxZoomDistance = 14
		local camera, root = workspace.CurrentCamera, hum.RootPart
		if camera and root and flat(root.Position).Magnitude > 0 then
			local focus = root.Position + V(0, 1.5, 0)
			camera.CFrame = CFrame.lookAt(focus + flat(focus).Unit * 7 + V(0, 3, 0), focus)
		end
		table.insert(connections, hum.Died:Connect(out))
		table.insert(connections, player.CharacterRemoving:Connect(out))
		keep(gui).Parent = guiParent
		ready = startTime - 10
		table.insert(connections, button.Activated:Connect(use))
		Actions:BindAction(action, function(_, state)
			if not held then
				return Enum.ContextActionResult.Pass
			end
			if state == Enum.UserInputState.Begin then
				use()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.UserInputType.MouseButton1, Enum.KeyCode.E, Enum.KeyCode.ButtonR2)
		local rumble = keep(Instance.new("Sound"))
		rumble.SoundId = "rbxasset://sounds/collide.wav"
		rumble.PlaybackSpeed = 0.28
		rumble.Looped = true
		rumble.Volume = 0
		rumble.Parent = SoundService
		rumble:Play()
		Run:BindToRenderStep(action, Enum.RenderPriority.Camera.Value + 1, function()
			if not active then
				spectate()
				return
			end
			local t = workspace:GetServerTimeNow()
			local front = travelled(t)
			local camera = workspace.CurrentCamera
			local root = hum.RootPart
			local distance = if root then Flow.gap(m, cells, root.Position.X, root.Position.Z, front) else 80
			local fraction = math.clamp(distance / 80, 0, 1)
			meter.Size = UDim2.new(fraction, 0, 0, 5)
			meter.BackgroundColor3 = pink:Lerp(gold, fraction)
			local strength = (1 - fraction) ^ 2
			rumble.Volume = 0.6 * strength
			if camera and strength > 0 then
				camera.CFrame += V(math.noise(t * 19, 1) * strength * 0.22, math.noise(t * 23, 2) * strength * 0.22, 0)
			end
			local head = character and character:FindFirstChild("Head")
			local hide = false
			if camera and head and head:IsA("BasePart") then
				local cf = camera.CFrame
				local position = Sludge.guard(m, cells, front, head.Position, cf.Position)
				if position ~= cf.Position then
					camera.CFrame = cf.Rotation + position
					hide = (camera.CFrame.Position - head.Position).Magnitude <= 4
				end
			end
			hideRacer(if hide then character else nil)
			draw(t, front, if camera then camera.CFrame.Position else nil)
		end)
	end
	table.insert(
		roundConnections,
		event.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any, d: any, e: any)
			if kind == "Wall" and not wall then
				start(a, b, c, d, e)
			elseif kind == "Out" then
				out()
			elseif kind == "Clear" then
				clear()
			elseif not active then
				return
			elseif kind == "State" then
				status.Text = string.format("#%d | %d left | Wall %d studs", a, b, math.max(0, math.round(c)))
			elseif kind == "Item" then
				held = a ~= nil
				button.Visible = held
				button.Text = if held
					then "Use " .. (if a == "Mask" then "Medusa mask" elseif a == "Tar" then "Tar pot" else a) .. " - E / RT"
					else ""
			elseif kind == "Rope" and a and b then
				strand(a, b, Vector3.zero, Vector3.zero, c)
			elseif kind == "Debuff" and a == "Net" then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					for i = 0, 7 do
						local function point(index: number, height: number)
							local angle = index * math.pi / 4
							return V(2 * math.cos(angle), height, 2 * math.sin(angle))
						end
						for _, dir in { -1, 1 } do
							strand(root, root, point(i, -2.5), point(i + dir * 2, 2.5), b)
						end
					end
				end
			elseif kind == "Debuff" and a == "Mask" then
				local blur = keep(Instance.new("BlurEffect"))
				blur.Size = 16
				blur.Parent = Lighting
				local tint = keep(Instance.new("ColorCorrectionEffect"))
				tint.Saturation = -1
				tint.TintColor = rgb(207, 211, 219)
				tint.Parent = Lighting
				task.delay(b, function()
					blur:Destroy()
					tint:Destroy()
				end)
			end
		end)
	)
	table.insert(
		roundConnections,
		event.AncestryChanged:Connect(function()
			if not event.Parent then
				clear()
			end
		end)
	)
	table.insert(roundConnections, script.Destroying:Connect(clear))
end
Storage.ChildAdded:Connect(watch)
for _, existing in Storage:GetChildren() do
	watch(existing)
end
