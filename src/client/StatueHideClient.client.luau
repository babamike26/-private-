--!strict
local Storage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Actions = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local function sound(file: string, speed: number, volume: number)
	local clip = Instance.new("Sound")
	clip.SoundId = "rbxasset://sounds/" .. file
	clip.PlaybackSpeed = speed
	clip.Volume = volume
	clip.Parent = SoundService
	clip:Play()
	Debris:AddItem(clip, 5)
end

local player = Players.LocalPlayer
local action = "StatueHideStrike"

local function watch(remote: Instance)
	if remote.Name ~= "StatueHide" or not remote:IsA("RemoteEvent") then
		return
	end
	local tint = Instance.new("ColorCorrectionEffect")
	tint.TintColor = Color3.fromRGB(131, 155, 216)
	local folder = Instance.new("Folder")
	folder.Name = "StatueHideViews"
	local views: { [number]: Model } = {}
	local gui = Instance.new("ScreenGui")
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	local blackout = Instance.new("Frame")
	blackout.Size = UDim2.fromScale(1, 1)
	blackout.BackgroundColor3 = Color3.new(0, 0, 0)
	blackout.BorderSizePixel = 0
	blackout.Parent = gui
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.fromScale(0.5, 0.89)
	hint.Size = UDim2.new(0.6, 0, 0, 32)
	hint.BackgroundColor3 = Color3.fromRGB(30, 24, 41)
	hint.BackgroundTransparency = 0.2
	hint.TextColor3 = Color3.fromRGB(255, 222, 143)
	hint.TextScaled = true
	hint.ZIndex = 2
	hint.Parent = gui
	local notice: ScreenGui? = nil
	local shaking: RBXScriptConnection? = nil
	local function shake()
		local start = os.clock()
		shaking = RunService.RenderStepped:Connect(function()
			local strength = 1 - (os.clock() - start) / 0.28
			local camera = workspace.CurrentCamera
			if strength <= 0 and shaking then
				shaking:Disconnect()
				shaking = nil
			elseif camera then
				camera.CFrame *= CFrame.Angles(0, 0, math.rad(math.random(-10, 10) * 0.1 * strength))
			end
		end)
	end
	local function flash(text: string, seconds: number)
		if notice then
			notice:Destroy()
		end
		local overlay = Instance.new("ScreenGui")
		overlay.IgnoreGuiInset = true
		overlay.DisplayOrder = gui.DisplayOrder + 1
		local label = hint:Clone()
		label.Text = text
		label.Visible = true
		label.Parent = overlay
		overlay.Parent = gui.Parent
		notice = overlay
		hint.Visible = false
		task.delay(seconds, function()
			overlay:Destroy()
			if notice == overlay then
				notice = nil
				hint.Visible = true
			end
		end)
	end
	local subject: BasePart? = nil
	local function restoreCamera()
		local camera = workspace.CurrentCamera
		if subject and camera and camera.CameraSubject == subject and player.Character then
			camera.CameraSubject = player.Character:FindFirstChildOfClass("Humanoid")
		end
		subject = nil
	end
	local swings: { [AnimationConstraint]: () -> () } = {}
	local function swing(model: Model?)
		local joint = model and model:FindFirstChild("RightShoulder", true)
		if not joint or not joint:IsA("AnimationConstraint") or swings[joint] then
			return
		end
		local base = joint.Transform
		local last: CFrame? = nil
		local elapsed = 0
		local connection: RBXScriptConnection
		local function stop()
			connection:Disconnect()
			swings[joint] = nil
			if joint.Transform == last then
				joint.Transform = base
			end
		end
		swings[joint] = stop
		connection = RunService.PreSimulation:Connect(function(dt)
			elapsed += dt
			local t = elapsed / 0.35
			if t >= 1 or not joint.Parent then
				stop()
				return
			end
			if joint.Transform ~= last then
				base = joint.Transform
			end
			local angle = math.sin(math.pi * t) * math.rad(80)
			joint.Transform = CFrame.Angles(angle, 0, 0) * base
			last = joint.Transform
		end)
	end
	local function reset()
		for _, stop in swings do
			stop()
		end
		if notice then
			notice:Destroy()
			notice = nil
		end
		hint.Visible = true
		if shaking then
			shaking:Disconnect()
			shaking = nil
		end
		tint.Parent = nil
		gui.Parent = nil
		Actions:UnbindAction(action)
		restoreCamera()
		folder:ClearAllChildren()
		table.clear(views)
	end
	local function render(phase: string, seeker: boolean, slot: number?, gods: { number }, pads: { Vector3 })
		local dark = phase == "Dark"
		blackout.Visible = seeker and dark
		tint.Parent = nil
		Actions:UnbindAction(action)
		if not slot then
			restoreCamera()
		end
		for i, model in views do
			if not gods[i] or model.Name ~= tostring(math.abs(gods[i])) then
				model:Destroy()
				views[i] = nil
			end
		end
		if dark then
			tint.Brightness = if seeker then -1 else -0.28
			tint.Parent = Lighting
		end
		if seeker and not dark then
			Actions:BindAction(action, function(_, state)
				if state == Enum.UserInputState.Begin then
					remote:FireServer("Strike")
				end
				return Enum.ContextActionResult.Sink
			end, true, Enum.KeyCode.E, Enum.KeyCode.ButtonR2, Enum.UserInputType.MouseButton1)
			Actions:SetTitle(action, "Strike")
			Actions:SetPosition(action, UDim2.fromScale(0.72, 0.48))
		end
		hint.Text = if seeker
			then (if dark then "Seeker • Wait for daylight" else "Face a statue • Strike with E / click / RT")
			elseif slot then "Hidden • Stay still until dark"
			else "Hide • Step onto an empty pedestal"
		gui.Parent = player:FindFirstChildOfClass("PlayerGui")
		folder.Parent = workspace
		for i, g in gods do
			if g == 0 then
				continue
			end
			local model = views[i]
			if not model then
				local template = remote:FindFirstChild(tostring(math.abs(g)))
				if not template or not template:IsA("Model") then
					continue
				end
				model = template:Clone()
				model.WorldPivot = CFrame.identity
				local pos = pads[i]
				model:PivotTo(CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
				model.Parent = folder
				views[i] = model
			end
			local existing = model:FindFirstChild("Own") or model:FindFirstChild("Glow")
			if existing then
				existing:Destroy()
			end
			if i == slot or g < 0 then
				local mark = Instance.new("Highlight")
				mark.FillColor = Color3.fromRGB(255, 192, 39)
				mark.FillTransparency = if g < 0 then 0.35 else 1
				mark.OutlineColor = if i == slot then Color3.fromRGB(110, 255, 255) else mark.FillColor
				mark.Name = if i == slot then "Own" else "Glow"
				mark.Parent = model
			end
			local camera = workspace.CurrentCamera
			if i == slot and camera and not subject then
				subject = model:FindFirstChildWhichIsA("BasePart")
				camera.CameraSubject = subject
			end
		end
	end
	local removed = player.CharacterRemoving:Connect(reset)
	remote.OnClientEvent:Connect(function(kind: string, a: any, b: any, c: any, d: any, e: any)
		if kind == "State" then
			render(a, b, c, d, e)
		elseif kind == "Clear" then
			reset()
		elseif kind == "Fade" then
			for _, model in views do
				local glow = model:FindFirstChild("Glow")
				if glow then
					glow:Destroy()
				end
				local own = model:FindFirstChild("Own")
				if own and own:IsA("Highlight") then
					own.FillTransparency = 1
				end
			end
		elseif kind == "Swing" then
			sound("swordlunge.wav", 1, 0.4)
			swing(a)
		elseif kind == "Scrapes" then
			for n = 1, 3 do
				task.delay(n * 1.2, function()
					if remote.Parent then
						sound("collide.wav", 0.45, 0.2)
					end
				end)
			end
		elseif kind == "Stunned" then
			flash("Wrong statue! Stunned", a)
			shake()
		elseif kind == "Caught" then
			flash("Caught! Your hammer is ready in 5 s", 5)
		elseif kind == "Crumble" then
			sound("collide.wav", 0.7, 0.65)
			if not views[a] then
				return
			end
			local model = views[a]
			views[a] = nil
			model.Parent = workspace
			local stone = model:FindFirstChildWhichIsA("BasePart")
			if stone then
				local dust = Instance.new("ParticleEmitter")
				dust.Enabled = false
				dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
				dust.Color = ColorSequence.new(Color3.fromRGB(199, 188, 165))
				dust.Lifetime = NumberRange.new(0.35, 0.6)
				dust.Speed = NumberRange.new(3, 7)
				dust.SpreadAngle = Vector2.new(90, 90)
				dust.Transparency = NumberSequence.new(0.5, 1)
				dust.Parent = stone
				dust:Emit(22)
			end
			for _, part in model:GetChildren() do
				if part:IsA("BasePart") then
					part.Anchored = false
					part.AssemblyLinearVelocity = Vector3.new(math.random(-7, 7), 4, math.random(-7, 7))
				end
			end
			Debris:AddItem(model, 0.65)
		end
	end)
	remote.AncestryChanged:Connect(function()
		if not remote.Parent then
			removed:Disconnect()
			reset()
			tint:Destroy()
			folder:Destroy()
			gui:Destroy()
		end
	end)
end
Storage.ChildAdded:Connect(watch)
local existing = Storage:FindFirstChild("StatueHide")
if existing then
	watch(existing)
end
