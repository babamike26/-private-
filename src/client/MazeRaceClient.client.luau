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

local function guardedCameraZ(cameraZ: number, wallZ: number, headZ: number): number
	if headZ < wallZ or cameraZ >= wallZ + 5 then
		return cameraZ
	end
	return math.max(cameraZ, math.min(wallZ + 5, headZ))
end

local function nearCamera(p: BasePart, camera: Vector3?): boolean
	if not camera then
		return false
	end
	local offset = p.CFrame:PointToObjectSpace(camera)
	local half = p.Size * 0.5
	local outside = V(math.abs(offset.X), math.abs(offset.Y), math.abs(offset.Z)) - half
	return outside:Max(Vector3.zero).Magnitude <= 4
end

local function monster(folder: Folder, width: number, floorY: number)
	local function part(size: Vector3, color: Color3, round: boolean)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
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
	local body = part(V(width, 24, 8), pink, false)
	local faces = {}
	for x = 10 - width / 2, width / 2, 20 do
		local rng = Random.new(1 + x + width / 2)
		local lumps = {}
		for row = 0, 3 do
			for col = -1, 1 do
				local size = V(rng:NextNumber(8, 11), rng:NextNumber(7, 10), rng:NextNumber(1.6, 3))
				local shade = rgb(213, 64, 108):Lerp(rgb(255, 150, 167), rng:NextNumber())
				table.insert(lumps, {
					part = part(size, shade, true),
					offset = V(col * 6.6 + rng:NextNumber(-0.5, 0.5), 3 + row * 6 + rng:NextNumber(-0.6, 0.6), 0),
				})
			end
		end
		local teeth = {}
		for i = 1, 4 do
			teeth[i] = part(V(1.3, 1.3, 0.6), rgb(255, 245, 205), false)
		end
		local diameter = rng:NextNumber(4, 5.8)
		local eyes = {}
		for _, side in { -1, 1 } do
			table.insert(eyes, {
				side = side,
				lid = part(V(diameter, 2, 1), rgb(188, 54, 99), true),
				white = part(V(diameter, diameter, 3), rgb(255, 247, 211), true),
				pupil = part(V(2.3, 2.3, 1), dark, true),
				arm = part(V(2, 2, 6), rgb(228, 75, 118), true),
				hand = part(V(3, 3, 2), pink, true),
			})
		end
		table.insert(faces, {
			x = x,
			eyes = eyes,
			lumps = lumps,
			teeth = teeth,
			diameter = diameter,
			eyeY = rng:NextNumber(14, 17),
			blink = rng:NextNumber(2.4, 5),
			delay = rng:NextNumber(0, 2),
			width = rng:NextNumber(9, 12),
			height = rng:NextNumber(4, 6),
			mouth = part(V(10, 4, 1), dark, true),
			tongue = part(V(6, 1, 1), rgb(255, 82, 104), true),
		})
	end
	local racers: { BasePart } = {}
	local refresh = 0
	return function(t: number, z: number, camera: Vector3?)
		if t >= refresh then
			refresh = t + 0.25
			table.clear(racers)
			local function add(model: Instance?)
				local root = model and model:FindFirstChild("HumanoidRootPart")
				if
					root
					and root:IsA("BasePart")
					and math.abs(root.Position.X) <= width / 2
					and root.Position.Z >= z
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
		body.Position = V(0, floorY + 12, z - 4)
		body.Color = pink:Lerp(rgb(224, 68, 116), 0.5 + 0.5 * math.sin(t * 4))
		for _, face in faces do
			local base = V(face.x, floorY, z)
			for _, lump in face.lumps do
				lump.part.Position = base + lump.offset
			end
			local blink = math.max(0, 1 - math.abs((t + face.delay) % face.blink - 0.16) / 0.16)
			local phase = t * 5 + face.x
			local bite = 1 + math.sin(phase)
			local opening = 1.6 + (face.height - 1.6) * bite / 2
			face.mouth.Size = V(face.width, opening, 1)
			face.mouth.Position = base + V(0, 7, 1.55)
			face.tongue.Position = base + V(0, 7 - opening * 0.3, 2)
			local hidden = nearCamera(face.mouth, camera) or nearCamera(face.tongue, camera)
			for i, tooth in face.teeth do
				tooth.Position = base + V((i - 2.5) * face.width * 0.16, 7 + opening * 0.42 - 0.5, 2.3)
				hidden = hidden or nearCamera(tooth, camera)
			end
			local fade = if hidden then 1 else 0
			face.mouth.LocalTransparencyModifier = fade
			face.tongue.LocalTransparencyModifier = fade
			for _, tooth in face.teeth do
				tooth.LocalTransparencyModifier = fade
			end
			local target = base + V(0, 5, 15)
			local nearest = math.huge
			for _, root in racers do
				local d = (root.Position - base).Magnitude
				if d < nearest then
					nearest = d
					target = root.Position
				end
			end
			for _, eye in face.eyes do
				local s = eye.side
				local center = base + V(s * 3, face.eyeY + math.sin(phase + s) * 0.4, 1.4)
				local lidHeight = face.diameter * (0.36 + 0.64 * blink)
				eye.lid.Size = V(face.diameter, lidHeight, 1)
				eye.lid.Position = center + V(0, (face.diameter - lidHeight) / 2, 2)
				local transparency = if blink > 0.9 then 1 else 0
				eye.pupil.Transparency = transparency
				eye.white.Transparency = transparency
				eye.white.Position = center
				local gaze = (target - center).Unit
				eye.pupil.Position = center + V(gaze.X + 0.3 * math.sin(phase), gaze.Y + 0.3 * math.cos(phase), 1.5)
				local shoulder = base + V(s * 8, 10, 1.3)
				local hand = base + V(s * 8, 7 + 2 * math.sin(phase + s), 2.8 + 1.2 * math.cos(phase + s))
				eye.hand.Position = hand
				eye.arm.Size = V(2, 2, (hand - shoulder).Magnitude + 1)
				eye.arm.CFrame = CFrame.lookAt((hand + shoulder) / 2, hand)
				eye.hand.LocalTransparencyModifier = if nearCamera(eye.hand, camera) then 1 else 0
				eye.arm.LocalTransparencyModifier = if nearCamera(eye.arm, camera) then 1 else 0
			end
		end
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
	local function start(go: number, startZ: number, speed: number, width: number, y: number, exitZ: number)
		local folder = Instance.new("Folder")
		wall = folder
		folder.Name = "HungryWall"
		local draw = monster(folder, width, y)
		folder.Parent = workspace
		local function wallZ(t: number)
			return math.min(exitZ, startZ - 10 + math.max(0, t - go - 10) * speed)
		end
		local function spectate()
			local t = workspace:GetServerTimeNow()
			draw(t, wallZ(t), nil)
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
		if camera and root then
			local focus = root.Position + V(0, 1.5, 0)
			camera.CFrame = CFrame.lookAt(focus + V(0, 3, -7), focus)
		end
		table.insert(connections, hum.Died:Connect(out))
		table.insert(connections, player.CharacterRemoving:Connect(out))
		keep(gui).Parent = guiParent
		ready = go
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
			local z = wallZ(t)
			local camera = workspace.CurrentCamera
			local head = character and character:FindFirstChild("Head")
			local hide = false
			if camera and head and head:IsA("BasePart") then
				local cf = camera.CFrame
				local newZ = guardedCameraZ(cf.Position.Z, z, head.Position.Z)
				if newZ > cf.Position.Z then
					camera.CFrame = cf + V(0, 0, newZ - cf.Position.Z)
					hide = (camera.CFrame.Position - head.Position).Magnitude <= 4
				end
			end
			hideRacer(if hide then character else nil)
			draw(t, z, if camera then camera.CFrame.Position else nil)
			local root = hum.RootPart
			local distance = if root then root.Position.Z - z else 80
			local fraction = math.clamp(distance / 80, 0, 1)
			meter.Size = UDim2.new(fraction, 0, 0, 5)
			meter.BackgroundColor3 = pink:Lerp(gold, fraction)
			local strength = (1 - fraction) ^ 2
			rumble.Volume = 0.6 * strength
			if camera and strength > 0 then
				camera.CFrame += V(math.noise(t * 19, 1) * strength * 0.22, math.noise(t * 23, 2) * strength * 0.22, 0)
			end
		end)
	end
	table.insert(
		roundConnections,
		event.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any, d: any, e: any, f: any)
			if kind == "Wall" and not wall then
				start(a, b, c, d, e, f)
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
local existing = Storage:FindFirstChild("MazeRace")
if existing then
	watch(existing)
end
