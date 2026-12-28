--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")
local AssetService = game:GetService("AssetService")

local cosmetics = ReplicatedStorage:WaitForChild("Cosmetics")
local Catalog = require(cosmetics:WaitForChild("Catalog"))
local Rules = require(cosmetics:WaitForChild("Rules"))
local Effects = require(script.Parent:WaitForChild("CosmeticEffects"))
local assets = require(ReplicatedStorage:WaitForChild("ModelAssets")).cosmetics_v01
local turn = CFrame.Angles(0, math.pi, 0)
local templates: { [string]: MeshPart } = {}
local requested: { [string]: boolean } = {}

local function getTemplate(id: string): MeshPart?
	local asset = assets[id]
	if not asset or not asset.center or not asset.mesh or asset.mesh == "" then
		return nil
	end
	if not requested[id] then
		requested[id] = true
		task.spawn(function()
			for attempt = 1, 3 do
				if attempt > 1 then
					task.wait(5)
				end
				local ok, mesh = pcall(function()
					return AssetService:CreateMeshPartAsync(
						asset.mesh,
						{ CollisionFidelity = Enum.CollisionFidelity.Box }
					)
				end)
				if not ok then
					continue
				end
				mesh.Name = id
				mesh.Size = asset.size
				mesh.Massless = true
				mesh.CanCollide = false
				mesh.CanTouch = false
				mesh.CanQuery = false
				if asset.texture then
					mesh.TextureID = asset.texture
				end
				pcall(function()
					ContentProvider:PreloadAsync({ mesh })
				end)
				templates[id] = mesh
				return
			end
			warn("Failed to load cosmetic mesh after 3 attempts: " .. id)
		end)
	end
	return templates[id]
end

local function title(head: BasePart, name: string): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Adornee = head
	gui.Size = UDim2.fromOffset(260, 28)
	gui.StudsOffsetWorldSpace = Vector3.yAxis * (head.Size.Y / 2 + 2)
	gui.MaxDistance = 60
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 16
	text.TextColor3 = Color3.fromRGB(255, 225, 140)
	text.TextStrokeColor3 = Color3.fromRGB(40, 25, 20)
	text.TextStrokeTransparency = 0
	text.Text = name
	text.Parent = gui
	gui.Parent = head
	return gui
end

local function follow(pet: MeshPart, root: BasePart, center: Vector3): (number) -> ()
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { root.Parent :: Model }
	params.RespectCanCollide = true
	local position: Vector3? = nil
	local phase = 0
	return function(dt)
		local target = root.CFrame:PointToWorldSpace(Vector3.new(2, 0, 4))
		local hit = workspace:Raycast(target + Vector3.yAxis * 2, -Vector3.yAxis * 20, params)
		local goal = Vector3.new(target.X, if hit then hit.Position.Y else root.Position.Y - 3, target.Z)
		local current = position or goal
		if (current - root.Position).Magnitude > 40 then
			current = goal
		end
		local distance = (goal - current).Magnitude
		local nextPos = current:Lerp(goal, 1 - math.exp(-9 * dt))
		position = nextPos
		phase += dt * 12
		local hop = math.abs(math.sin(phase)) * math.min(distance, 1) * 0.45
		local _, yaw = root.CFrame:ToOrientation()
		pet.CFrame = CFrame.new(nextPos + Vector3.yAxis * hop) * CFrame.Angles(0, yaw, 0) * CFrame.new(center) * turn
	end
end

type Drawing = {
	id: string,
	anchor: BasePart,
	size: Vector3,
	object: Instance,
	update: ((number) -> ())?,
}
local active: { [Instance]: { [string]: Drawing } } = {}

local function draw(item: Catalog.Item, anchor: BasePart): Drawing?
	local slot = item.slot
	local object: Instance
	local update: ((number) -> ())? = nil
	if slot == "Title" then
		local gui = title(anchor, item.name)
		object = gui
		update = function()
			gui.Enabled = anchor.Transparency < 1
		end
	else
		local template = getTemplate(item.id)
		if not template then
			return nil
		end
		local center = assets[item.id].center :: Vector3
		local part = template:Clone()
		if slot == "Pet" then
			part.Anchored = true
			local step = follow(part, anchor, center)
			step(0)
			update = step
		else
			local hat = slot == "Hat"
			local scale = anchor.Size.X / (if hat then 1.2 else 2)
			local face = if hat then Vector3.yAxis * anchor.Size.Y / 2 else Vector3.zAxis * anchor.Size.Z / 2
			part.Size *= scale
			part.Anchored = false
			part.CFrame = anchor.CFrame * CFrame.new(face + center * scale) * turn
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = anchor
			weld.Part1 = part
			weld.Parent = part
			update = function()
				part.Transparency = math.max(anchor.Transparency, anchor.LocalTransparencyModifier)
			end
		end
		part.Parent = workspace
		object = part
	end
	return { id = item.id, anchor = anchor, size = anchor.Size, object = object, update = update }
end

local function clear(player: Instance)
	local drawings = active[player]
	if drawings then
		for _, drawing in drawings do
			drawing.object:Destroy()
		end
		active[player] = nil
	end
end

local preview: { [string]: string } = {}
local bots: { [Model]: boolean } = {}
if RunService:IsStudio() then
	local function readPreview()
		preview = Rules.preview(true, workspace:GetAttribute("CosmeticPreview"), Catalog.get)
	end
	workspace:GetAttributeChangedSignal("CosmeticPreview"):Connect(readPreview)
	readPreview()
	local function register(child: Instance)
		if child:IsA("Model") and child:GetAttribute("TestBot") == true then
			bots[child] = true
		end
	end
	workspace.ChildAdded:Connect(register)
	workspace.ChildRemoved:Connect(function(child)
		if child:IsA("Model") and bots[child] then
			bots[child] = nil
			clear(child)
			Effects.clear(child)
		end
	end)
	for _, child in workspace:GetChildren() do
		register(child)
	end
end

local function refresh(player: Instance, character: Model?, camera: Camera, mode: string)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not character
		or not character:IsDescendantOf(workspace)
		or not humanoid
		or humanoid.Health <= 0
		or not root
		or not root:IsA("BasePart")
		or (root.Position - camera.CFrame.Position).Magnitude > 150
	then
		clear(player)
		return
	end
	local drawings = active[player] or {}
	active[player] = drawings
	for _, slot in { "Hat", "Back", "Pet", "Title" } do
		local id = preview[slot] or player:GetAttribute("Cosmetic_" .. slot)
		local item = if type(id) == "string" then Catalog.get(id) else nil
		local anchor = if slot == "Pet"
			then root
			elseif slot == "Back" then character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
			else character:FindFirstChild("Head")
		local visible = item and item.slot == slot and Rules.shows(item, mode)
		local old = drawings[slot]
		if
			old
			and (
				not visible
				or old.id ~= id
				or old.anchor ~= anchor
				or old.size ~= old.anchor.Size
				or not old.object.Parent
			)
		then
			old.object:Destroy()
			drawings[slot] = nil
		end
		if visible and item and anchor and anchor:IsA("BasePart") and not drawings[slot] then
			drawings[slot] = draw(item, anchor)
		end
	end
end

Players.PlayerRemoving:Connect(function(player)
	clear(player)
	Effects.clear(player)
end)
local elapsed = 0.1
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	local camera = workspace.CurrentCamera
	if camera then
		local now = os.clock()
		local mode = ReplicatedStorage:GetAttribute("RoundMode") or ""
		local function update(player: Instance, character: Model?)
			Effects.update(player, character, camera.CFrame.Position, mode, now, getTemplate, assets, preview)
			if elapsed >= 0.1 then
				refresh(player, character, camera, mode)
			end
		end
		for _, player in Players:GetPlayers() do
			update(player, player.Character)
		end
		for bot in bots do
			update(bot, bot)
		end
		if elapsed >= 0.1 then
			elapsed = 0
		end
	end
	for _, drawings in active do
		for _, drawing in drawings do
			if drawing.update then
				drawing.update(dt)
			end
		end
	end
end)
