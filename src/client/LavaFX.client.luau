-- LavaFX (LocalScript): animates the lava pit under the arena while the floor is open.
-- Crust plates drift, bubbles swell and pop with sparks, embers/haze/flames run, and the glow pulses.
local RunService = game:GetService("RunService")

local function findPit()
	local lobby = workspace:FindFirstChild("Lobby")
	local col = lobby and lobby:FindFirstChild("Colosseum")
	local floor = col and col:FindFirstChild("Floor")
	return floor and floor:FindFirstChild("LavaPit")
end

local pit = findPit()
while not pit do
	task.wait(1)
	pit = findPit()
end
task.wait(1)
local lavaY = pit:GetAttribute("LavaY") or -40

local crusts, bubbles, lights, emitters = {}, {}, {}, {}
for _, c in ipairs(pit:GetChildren()) do
	if c.Name == "Crust" then
		local dir = math.random() < 0.5 and -1 or 1
		table.insert(
			crusts,
			{ part = c, base = c.CFrame, phase = math.random() * 6.28, speed = dir * (0.006 + math.random() * 0.01) }
		)
	elseif c.Name == "Bubble" then
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 80, 10))
		e.LightEmission = 1
		e.Size = NumberSequence.new(0.5, 0.1)
		e.Lifetime = NumberRange.new(0.4, 0.9)
		e.Speed = NumberRange.new(10, 20)
		e.SpreadAngle = Vector2.new(45, 45)
		e.Acceleration = Vector3.new(0, -35, 0)
		e.Rate = 0
		e.Parent = c
		c.Transparency = 1
		table.insert(bubbles, {
			part = c,
			emitter = e,
			start = os.clock() - math.random() * 3,
			life = 2 + math.random() * 2,
			popped = false,
		})
	elseif c.Name == "LavaLight" then
		local l = c:FindFirstChildOfClass("PointLight")
		if l then
			table.insert(lights, l)
		end
	elseif c.Name == "FXEmitter" then
		for _, e in ipairs(c:GetChildren()) do
			if e:IsA("ParticleEmitter") or e:IsA("Fire") then
				table.insert(emitters, e)
			end
		end
	end
end

local open = false
local function setOpen(v)
	open = v
	for _, e in ipairs(emitters) do
		e.Enabled = v
	end
	if not v then
		for _, b in ipairs(bubbles) do
			b.part.Transparency = 1
		end
	end
end
setOpen(pit:GetAttribute("Open") == true)
pit:GetAttributeChangedSignal("Open"):Connect(function()
	setOpen(pit:GetAttribute("Open") == true)
end)

local function respawn(b)
	local a, r = math.random() * 6.283, 10 + math.random() * 90
	b.part.Position = Vector3.new(math.cos(a) * r, lavaY, math.sin(a) * r)
	b.start = os.clock()
	b.life = 1.8 + math.random() * 2.2
	b.popped = false
end

RunService.Heartbeat:Connect(function()
	if not open then
		return
	end
	local t = os.clock()
	for _, c in ipairs(crusts) do
		c.part.CFrame = CFrame.Angles(0, t * c.speed, 0)
			* c.base
			* CFrame.new(0, math.sin(t * 0.8 + c.phase) * 0.12, 0)
			* CFrame.Angles(math.sin(t * 0.6 + c.phase) * 0.03, 0, math.cos(t * 0.5 + c.phase) * 0.03)
	end
	for _, b in ipairs(bubbles) do
		local k = (t - b.start) / b.life
		if k >= 1 then
			if not b.popped then
				b.emitter:Emit(14)
				b.popped = true
				b.part.Transparency = 1
			end
			if k >= 1.3 then
				respawn(b)
			end
		else
			local s = 0.5 + k * 4.5
			b.part.Size = Vector3.new(s, s * 0.7, s)
			b.part.Position = Vector3.new(b.part.Position.X, lavaY + s * 0.15, b.part.Position.Z)
			b.part.Transparency = 0.15
		end
	end
	local pulse = 2.6 + math.sin(t * 1.7) * 0.5 + math.sin(t * 4.3) * 0.2
	for _, l in ipairs(lights) do
		l.Brightness = pulse
	end
end)
