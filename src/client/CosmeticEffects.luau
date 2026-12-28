--!strict
local cosmetics = game:GetService("ReplicatedStorage"):WaitForChild("Cosmetics")
local Catalog = require(cosmetics:WaitForChild("Catalog"))
local Rules = require(cosmetics:WaitForChild("Rules"))
local State = require(cosmetics:WaitForChild("EffectState"))
type Effect = {
	count: number,
	follow: boolean?,
	scale: number?,
	distance: ((number) -> number)?,
	shower: Color3?,
	prop: ((number, number) -> string)?,
	setup: ((Part, number) -> ())?,
	pose: (number, number, number, Vector3?) -> (CFrame, number?),
}
local folder = cosmetics:WaitForChild("Effects")
local effects: { [string]: Effect } = {}
for _, item in Catalog.items do
	if item.slot == "Trail" or item.slot == "KoEffect" or item.slot == "WinPose" then
		effects[item.id] = require(folder:WaitForChild(item.id))
	end
end

type Pieces = { [number]: BasePart }
type Track = { state: State.State, groups: { [State.Stamp]: Pieces } }
local tracks: { [Instance]: Track } = {}
local Effects = {}

local function destroy(parts: Pieces)
	for _, part in parts do
		part:Destroy()
	end
end

function Effects.clear(owner: Instance)
	local track = tracks[owner]
	if track then
		for _, parts in track.groups do
			destroy(parts)
		end
		tracks[owner] = nil
	end
end

local function marbleCopy(character: Model, feet: CFrame, stand: BasePart): Model?
	local archivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = archivable
	local head = copy:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		copy:Destroy()
		return nil
	end
	local statue = Instance.new("Model")
	statue.Name = "WinnerStatue"
	local bottom = math.huge
	for _, part in copy:GetDescendants() do
		if not part:IsA("BasePart") or part.Name == "HumanoidRootPart" then
			continue
		end
		local parent = part.Parent
		if parent == copy then
			local cf, size = part.CFrame, part.Size
			local extent = math.abs(cf.RightVector.Y) * size.X
				+ math.abs(cf.UpVector.Y) * size.Y
				+ math.abs(cf.LookVector.Y) * size.Z
			bottom = math.min(bottom, part.Position.Y - extent / 2)
		elseif not parent or not parent:IsA("Accessory") or part:FindFirstChildOfClass("WrapLayer") then
			continue
		end
		for _, child in part:GetChildren() do
			if child:IsA("SpecialMesh") then
				child:ClearAllChildren()
				child.TextureId = ""
				child.VertexColor = Vector3.one
			elseif not child:IsA("DataModelMesh") then
				child:Destroy()
			end
		end
		if part:IsA("MeshPart") then
			part.TextureID = ""
		end
		part.Anchored = true
		part.Massless = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.LocalTransparencyModifier = 0
		part.MaterialVariant = ""
		part.Material = Enum.Material.Marble
		part.Color = Color3.fromRGB(236, 231, 220)
		part.Parent = statue
	end
	copy:Destroy()
	statue.WorldPivot = feet + Vector3.yAxis * (bottom - feet.Y)
	statue.Parent = stand
	return statue
end

local function create(effect: Effect, i: number, n: number, template: (string) -> MeshPart?): BasePart?
	local part: BasePart
	if effect.prop then
		local mesh = template(effect.prop(i, n))
		if not mesh then
			return nil
		end
		part = mesh:Clone()
		if effect.shower and i == 1 then
			local shower = Instance.new("ParticleEmitter")
			shower.Color = ColorSequence.new(effect.shower)
			shower.Size = NumberSequence.new(0.22)
			shower.Speed = NumberRange.new(10, 14)
			shower.SpreadAngle = Vector2.new(50, 50)
			shower.Rotation = NumberRange.new(0, 360)
			shower.RotSpeed = NumberRange.new(-180, 180)
			shower.Acceleration = Vector3.new(0, -24, 0)
			shower.Lifetime = NumberRange.new(1, 1.4)
			shower.Rate = 16
			shower.Parent = part
		end
	else
		local plain = Instance.new("Part")
		plain.TopSurface = Enum.SurfaceType.Smooth
		plain.BottomSurface = Enum.SurfaceType.Smooth
		if effect.setup then
			effect.setup(plain, i)
		end
		part = plain
	end
	part.Size *= effect.scale or 1
	part.Anchored = true
	part.Massless = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function equipped(owner: Instance, slot: string, mode: string, preview: { [string]: string }): string?
	local id = preview[slot] or owner:GetAttribute("Cosmetic_" .. slot)
	local item = if type(id) == "string" then Catalog.get(id) else nil
	return if item and item.slot == slot and Rules.shows(item, mode) then item.id else nil
end

local lavaPit: Instance? = nil

local function getLavaPit(): Instance?
	if not lavaPit or not lavaPit:IsDescendantOf(workspace) then
		local lobby = workspace:FindFirstChild("Lobby")
		local colosseum = lobby and lobby:FindFirstChild("Colosseum")
		local floor = colosseum and colosseum:FindFirstChild("Floor")
		lavaPit = floor and floor:FindFirstChild("LavaPit")
	end
	return lavaPit
end

local requested: { [string]: boolean } = {}
local function preload(id: string?, template: (string) -> MeshPart?)
	if not id or requested[id] then
		return
	end
	requested[id] = true
	local effect = effects[id]
	local prop = effect.prop
	if not prop then
		return
	end
	local names: { [string]: boolean } = {}
	for i = 1, effect.count do
		names[prop(i, 1)] = true
	end
	if id == "senator_scrolls" then
		names[prop(1, 3)] = true
	end
	for name in names do
		template(name)
	end
end

function Effects.update(
	owner: Instance,
	character: Model?,
	camera: Vector3,
	mode: string,
	now: number,
	template: (string) -> MeshPart?,
	assets: any,
	preview: { [string]: string }
)
	local trail = equipped(owner, "Trail", mode, preview)
	local ko = equipped(owner, "KoEffect", mode, preview)
	local win = equipped(owner, "WinPose", mode, preview)
	preload(trail, template)
	preload(ko, template)
	preload(win, template)
	local round = owner:GetAttribute("RoundState")
	if not trail and not ko and round ~= "won" then
		Effects.clear(owner)
		return
	end
	local track: Track = tracks[owner] or { state = State.new(), groups = {} }
	tracks[owner] = track
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local feet: CFrame? = nil
	local grounded: CFrame? = nil
	if
		character
		and character:IsDescendantOf(workspace)
		and root
		and root:IsA("BasePart")
		and hum
		and hum.Health > 0
	then
		local _, yaw = root.CFrame:ToOrientation()
		local height = root.Size.Y / 2 + hum.HipHeight
		local leg = character:FindFirstChild("Left Leg")
		if leg and leg:IsA("BasePart") then
			height += leg.Size.Y
		end
		feet = CFrame.new(root.Position - Vector3.yAxis * height) * CFrame.Angles(0, yaw, 0)
		if trail or ko then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local pit = getLavaPit()
			params.FilterDescendantsInstances = if pit then { character, pit } else { character }
			params.RespectCanCollide = true
			local hit = workspace:Raycast(root.Position, -Vector3.yAxis * (height + 1.5), params)
			if hit then
				grounded = feet + Vector3.yAxis * (hit.Position.Y - feet.Y)
			end
		end
	end
	local state = track.state
	local style = if trail then effects[trail] else nil
	State.step(
		state,
		now,
		camera,
		feet,
		round,
		trail,
		if style then style.count else 1,
		style ~= nil and style.follow == true,
		ko,
		win,
		grounded
	)
	for stamp, parts in track.groups do
		if stamp ~= state.burst and stamp ~= state.pose and not table.find(state.stamps, stamp) then
			destroy(parts)
			track.groups[stamp] = nil
		end
	end

	local function render(stamp: State.Stamp, effect: Effect, fade: number)
		local parts: Pieces = track.groups[stamp] or {}
		track.groups[stamp] = parts
		local age = now - stamp.start
		local headTop: Vector3? = nil
		for i = 1, effect.count do
			if effect == effects.own_statue and i == 2 and not headTop then
				continue
			end
			local part = parts[i] or create(effect, i, stamp.index, template)
			if not part then
				continue
			end
			parts[i] = part
			local base = if effect.distance then State.frameBack(state.path, effect.distance(i)) else stamp.frame
			local pose, alpha = effect.pose(age, i, stamp.index, headTop)
			local frame = base * pose
			if effect.prop then
				frame *= CFrame.new(assets[part.Name].center * (effect.scale or 1)) * CFrame.Angles(0, math.pi, 0)
			end
			part.CFrame = frame
			if effect == effects.own_statue and i == 1 and character then
				local statue = part:FindFirstChild("WinnerStatue") or marbleCopy(character, stamp.frame, part)
				if statue and statue:IsA("Model") then
					statue:PivotTo(stamp.frame * pose + Vector3.yAxis * (frame.Y + part.Size.Y / 2 - stamp.frame.Y))
					local head = statue:FindFirstChild("Head")
					if head and head:IsA("BasePart") then
						headTop = stamp.frame:PointToObjectSpace(head.Position + Vector3.yAxis * head.Size.Y / 2)
					end
					for _, piece in statue:GetChildren() do
						if piece:IsA("BasePart") then
							piece.Transparency = math.max(piece.Transparency, math.clamp(fade, 0, 1))
						end
					end
				end
			end
			part.Transparency = math.clamp(math.max(alpha or 0, fade), 0, 1)
			if not part.Parent then
				part.Parent = workspace
				local emitter = part:FindFirstChildOfClass("ParticleEmitter")
				if emitter then
					emitter:Emit(6)
				end
			end
		end
	end
	if style then
		for _, stamp in state.stamps do
			render(stamp, style, if style.follow then 0 else (now - stamp.start - 1) * 2)
		end
	end
	if state.burst and ko then
		render(state.burst, effects[ko], (now - state.burst.start - 2) * 2)
	end
	if state.pose and win then
		render(state.pose, effects[win], (now - state.pose.start - 4.5) * 2)
	end
end
return Effects
