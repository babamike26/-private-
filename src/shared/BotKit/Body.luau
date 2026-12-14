--!strict
-- BotKit.Body
-- One movement interface for every kind of bot, so actions don't care what the bot is made of.
--
--   Body.humanoid(model, opts)   a character with a Humanoid (Duels, LavaRising, FallingTiles, races on foot)
--   Body.custom(impl)            anything else: Naval crew (welded rigs), chariots (vehicles). The mode supplies
--                                the functions; missing ones do nothing.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")

export type Body = {
	model: Model,
	position: () -> Vector3?, -- nil when the body is gone
	velocity: () -> Vector3,
	alive: () -> boolean,
	moveTo: (goal: Vector3) -> (), -- walk/drive toward goal (call again to change it)
	stop: () -> (),
	face: (point: Vector3) -> (),
	jump: () -> (),
	destroy: () -> (),
}

export type HumanoidOptions = {
	walkSpeed: number?, -- default 16 (player default)
	jumpPower: number?,
	path: boolean?, -- true: use PathfindingService around obstacles (costs more). Default false: straight line.
	agent: { [string]: any }?, -- PathfindingService agent parameters
}

local REPATH_DIST = 6 -- studs the goal must move before a new path is computed
local REPATH_TIME = 1.5 -- seconds before a path is recomputed anyway
local WAYPOINT_REACH = 3

local Body = {}

-- a plain R15 character for a bot (server only, yields). description: optional HumanoidDescription for looks.
function Body.newCharacter(name: string, cf: CFrame, parent: Instance, description: HumanoidDescription?): Model
	local model = Players:CreateHumanoidModelFromDescriptionAsync(
		description or Instance.new("HumanoidDescription"),
		Enum.HumanoidRigType.R15
	)
	model.Name = name
	model:PivotTo(cf)
	model.Parent = parent
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root:SetNetworkOwner(nil) -- the server moves bots; no client should own them
	end
	return model
end

function Body.humanoid(model: Model, opts: HumanoidOptions?): Body
	local options: HumanoidOptions = opts or {}
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	assert(humanoid and root, "BotKit.Body.humanoid needs a Humanoid and a HumanoidRootPart")
	humanoid.WalkSpeed = options.walkSpeed or 16
	if options.jumpPower then
		humanoid.UseJumpPower = true
		humanoid.JumpPower = options.jumpPower
	end

	local goal: Vector3? = nil
	local waypoints: { PathWaypoint } = {}
	local wpIndex = 0
	local pathGoal: Vector3? = nil
	local pathTime = 0
	local computing = false
	local path = if options.path then PathfindingService:CreatePath(options.agent or {}) else nil

	local function alive(): boolean
		return model.Parent ~= nil and humanoid.Health > 0 and root.Parent ~= nil
	end

	local function followPath()
		local wp = waypoints[wpIndex]
		if not wp then
			if goal then
				humanoid:MoveTo(goal)
			end
			return
		end
		if (Vector3.new(wp.Position.X, root.Position.Y, wp.Position.Z) - root.Position).Magnitude < WAYPOINT_REACH then
			wpIndex += 1
			wp = waypoints[wpIndex]
			if not wp then
				return
			end
		end
		if wp.Action == Enum.PathWaypointAction.Jump then
			humanoid.Jump = true
		end
		humanoid:MoveTo(wp.Position)
	end

	local function repath(target: Vector3)
		if computing or not path then
			return
		end
		computing = true
		pathGoal = target
		pathTime = os.clock()
		task.spawn(function()
			local ok = pcall(function()
				(path :: Path):ComputeAsync(root.Position, target)
			end)
			computing = false
			if not alive() or goal ~= target then
				return
			end
			if ok and (path :: Path).Status == Enum.PathStatus.Success then
				waypoints = (path :: Path):GetWaypoints()
				wpIndex = math.min(2, #waypoints)
			else
				waypoints = {} -- no path: walk straight and hope
				wpIndex = 0
			end
			followPath()
		end)
	end

	local body: Body = {
		model = model,
		position = function()
			return if alive() then root.Position else nil
		end,
		velocity = function()
			return root.AssemblyLinearVelocity
		end,
		alive = alive,
		moveTo = function(target: Vector3)
			if not alive() then
				return
			end
			goal = target
			if not path then
				humanoid:MoveTo(target)
				return
			end
			local moved = pathGoal == nil or (target - (pathGoal :: Vector3)).Magnitude > REPATH_DIST
			if moved or os.clock() - pathTime > REPATH_TIME then
				repath(target)
			end
			followPath()
		end,
		stop = function()
			goal = nil
			waypoints = {}
			wpIndex = 0
			if alive() then
				humanoid:MoveTo(root.Position)
			end
		end,
		face = function(point: Vector3)
			if not alive() then
				return
			end
			local flatPoint = Vector3.new(point.X, root.Position.Y, point.Z)
			if (flatPoint - root.Position).Magnitude > 0.1 then
				root.CFrame = CFrame.lookAt(root.Position, flatPoint)
			end
		end,
		jump = function()
			if alive() then
				humanoid.Jump = true
			end
		end,
		destroy = function()
			goal = nil
			model:Destroy()
		end,
	}
	return body
end

export type CustomImpl = {
	model: Model,
	position: () -> Vector3?,
	velocity: (() -> Vector3)?,
	alive: (() -> boolean)?,
	moveTo: ((goal: Vector3) -> ())?,
	stop: (() -> ())?,
	face: ((point: Vector3) -> ())?,
	jump: (() -> ())?,
	destroy: (() -> ())?,
}

-- selene: allow(unused_variable)
local function noop(...: any) end

function Body.custom(impl: CustomImpl): Body
	local model = impl.model
	return {
		model = model,
		position = impl.position,
		velocity = impl.velocity or function()
			return Vector3.zero
		end,
		alive = impl.alive or function()
			return model.Parent ~= nil
		end,
		moveTo = impl.moveTo or noop,
		stop = impl.stop or noop,
		face = impl.face or noop,
		jump = impl.jump or noop,
		destroy = impl.destroy or function()
			model:Destroy()
		end,
	}
end

return Body
