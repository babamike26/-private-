--!strict
-- ArenaCrowd (LocalScript in StarterPlayer > StarterPlayerScripts)
-- Fills the Colosseum seats with a simple crowd that cheers.
--
-- How it works:
--   1. It scans the stands with raycasts (only parts of Lobby.Colosseum) and finds flat places that can see the arena.
--   2. It puts one spectator on each place: a body block, a head ball, two arms, and hair or a laurel wreath
--      (some also wear a toga sash). One spectator per seat step per sector, so wide walkways get one row only.
--   3. It reads ReplicatedStorage.Status (the top status bar text) to know the round state:
--        "Next game in ..." / "Waiting ..."  -> calm
--        "<Game name>! <description>"         -> short cheer, then excited while the round runs
--        "Winner: ..."                         -> long cheer with a wave around the stands
--        "Nobody won this time!"               -> calm
--
-- It runs on each player's own device. The server, GameLoop, ctx and the map are not changed.
-- The spectators are local parts with no collision, no touch and no raycast hits, so mini games do not see them.
--
-- Switches (optional attributes on Workspace, set in Studio; both replicate to clients):
--   CrowdEnabled (boolean)  false hides the crowd. Default true.
--   CrowdDensity (number)   0 to 1, share of the found seats that are filled. Default 0.95 (0.5 on touch devices).
-- The crowd is also capped at MAX_SPECTATORS (MAX_SPECTATORS_TOUCH on touch devices), spread evenly over the stands.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Scan area (see "World layout" in the Developer guide: arena centre is the origin, arena wall at r 220-222,
-- outer wall at r 363).
local INNER_R = 226 -- first radius to scan (just outside the arena wall)
local OUTER_R = 358 -- last radius to scan (just inside the outer wall)
local R_STEP = 1.5 -- radial scan step in studs
local SECTORS = 480 -- angular sectors around the stands (about 3.4 to 4.6 studs between spectators)
local SCAN_TOP_Y = 200 -- rays start here and go down
local MIN_SEAT_Y = 36 -- nothing below the top of the arena wall
local MAX_LAYERS = 4 -- how many roofs / floors to look under at one spot
local HEADROOM = 5.5 -- free space needed above a seat
local MIN_SURFACE = 6 -- a seat surface must be at least this long (skips statues, torches, rails)
local BOX_CLEAR = 45 -- no spectators this close to the lobby spawn (Emperor's Box)
local SIGHT_R = 100 -- a seat must see the point at this radius on its own side of the arena ...
local SIGHT_Y = 12 -- ... at this height
local SCAN_BUDGET = 0.004 -- seconds of scan work per frame
local RESCANS = 3 -- extra scans for sectors that had no parts yet (StreamingEnabled)
local RESCAN_WAIT = 10 -- seconds between scans

local MAX_SPECTATORS = 3000 -- about 5 parts each
local MAX_SPECTATORS_TOUCH = 1000
local DEFAULT_DENSITY = 0.95
local TOUCH_DENSITY = 0.5

-- Spectator shape
local BODY_SIZE = Vector3.new(1.8, 2.2, 1.2)
local HEAD_SIZE = Vector3.new(1.3, 1.3, 1.3)
local ARM_SIZE = Vector3.new(0.5, 1.7, 0.5)
local BODY_Y = 1.1 -- body centre above the seat
local HEAD_Y = 2.75 -- head centre above the seat
local SHOULDER_X = 1.15 -- arm pivot, sideways from the body centre line
local SHOULDER_Y = 2.0 -- arm pivot above the seat
local STAND_UP = 0.9 -- how far a spectator rises when it stands to cheer
local ARM_REST = 0.35 -- arm angle when calm (radians forward from hanging down)
local ARM_UP = 2.75 -- arm angle when cheering (almost straight up)
local SLEEVE_CHANCE = 0.3 -- share of spectators with long sleeves (arms in the tunic colour)
local BALD_CHANCE = 0.12
local LAUREL_CHANCE = 0.12
local SASH_CHANCE = 0.35 -- share of white-toga spectators with a coloured sash

local TUNICS = {
	Color3.fromRGB(236, 229, 211), -- undyed wool
	Color3.fromRGB(214, 200, 170),
	Color3.fromRGB(186, 160, 120),
	Color3.fromRGB(150, 104, 72), -- brown
	Color3.fromRGB(158, 52, 44), -- red
	Color3.fromRGB(122, 42, 52),
	Color3.fromRGB(196, 150, 60), -- ochre
	Color3.fromRGB(86, 110, 80), -- olive
	Color3.fromRGB(72, 96, 140), -- blue
	Color3.fromRGB(240, 240, 236), -- white toga
}
local SKINS = {
	Color3.fromRGB(241, 205, 170),
	Color3.fromRGB(224, 178, 140),
	Color3.fromRGB(198, 148, 110),
	Color3.fromRGB(160, 112, 80),
	Color3.fromRGB(116, 78, 56),
}
local HAIRS = {
	Color3.fromRGB(30, 24, 20), -- black
	Color3.fromRGB(58, 40, 28), -- dark brown
	Color3.fromRGB(96, 64, 40), -- brown
	Color3.fromRGB(150, 110, 60), -- light brown
	Color3.fromRGB(196, 160, 96), -- blond
	Color3.fromRGB(150, 146, 140), -- grey
}
local LAUREL = Color3.fromRGB(96, 128, 52)
local SASHES = {
	Color3.fromRGB(128, 32, 60), -- purple-red
	Color3.fromRGB(158, 52, 44), -- red
	Color3.fromRGB(72, 96, 140), -- blue
}
local TOGA_WHITE = 10 -- index of the white toga in TUNICS

-- Animation
local SLICES_CALM = 6 -- each spectator moves every 6th frame when calm
local SLICES_BUSY = 3 -- every 3rd frame when excited or cheering
local INTRO_CHEER = 3.5 -- seconds
local WIN_CHEER = 7 -- seconds

-- A part that moves with the body (body, head, hair, sash): its CFrame is root * offset.
type Piece = { part: BasePart, offset: CFrame }

type Spectator = {
	pieces: { Piece },
	armL: BasePart,
	armR: BasePart,
	base: CFrame, -- on the seat surface, looking at the arena centre
	phase: number,
	angle: number,
	energy: number, -- 0.5 to 1: how much this one moves
	fan: number, -- 0.3 to 1: how often this one jumps up during a round
	shoulderX: number,
	shoulderY: number,
	armHalf: number, -- half the arm length
}

local player = Players.LocalPlayer
local lobby = Workspace:WaitForChild("Lobby")
local colosseum = lobby:WaitForChild("Colosseum")
local statusValue = ReplicatedStorage:WaitForChild("Status") :: StringValue

local crowdFolder = Instance.new("Folder")
crowdFolder.Name = "ArenaCrowd"

local spectators: { Spectator } = {}
local usedSeats: { [string]: boolean } = {}
local sectorDone: { [number]: boolean } = {}
local rng = Random.new(20261213)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { colosseum }
rayParams.IgnoreWater = true

-- Parts of the Colosseum that are not seats.
local SKIP_ANCESTORS = {
	ViewerBox = true,
	ShopHall = true,
	Floor = true,
	TopBoards = true,
	BannerPoles = true,
	AqueductCascade = true,
	WaterInlets = true,
}

local function isSkipped(part: Instance): boolean
	local current: Instance? = part
	while current and current ~= colosseum do
		if SKIP_ANCESTORS[current.Name] then
			return true
		end
		current = current.Parent
	end
	return false
end

local function isTouchDevice(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function density(): number
	local value = Workspace:GetAttribute("CrowdDensity")
	if type(value) == "number" then
		return math.clamp(value, 0, 1)
	end
	return if isTouchDevice() then TOUCH_DENSITY else DEFAULT_DENSITY
end

local function boxPosition(): Vector3?
	local spawnPoint = lobby:FindFirstChild("LobbySpawn")
	if spawnPoint and spawnPoint:IsA("BasePart") then
		return spawnPoint.Position
	end
	if spawnPoint and spawnPoint:IsA("Model") then
		return spawnPoint:GetPivot().Position
	end
	return nil
end

local function makePart(size: Vector3, color: Color3, shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Size = size
	part.Shape = shape
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	return part
end

-- Arm CFrame. side: -1 left, 1 right. raise: radians forward and up from hanging down. spread: radians outward.
local function armFrame(s: Spectator, root: CFrame, side: number, raise: number, spread: number): CFrame
	return root
		* CFrame.new(side * s.shoulderX, s.shoulderY, 0)
		* CFrame.Angles(raise, 0, side * spread)
		* CFrame.new(0, -s.armHalf, 0)
end

local function addSpectator(seat: Vector3, angle: number)
	local toCentre = Vector3.new(-seat.X, 0, -seat.Z)
	if toCentre.Magnitude < 1 then
		return
	end
	local base = CFrame.lookAt(seat, seat + toCentre)
	local scale = rng:NextNumber(0.9, 1.1)
	local tunicIndex = rng:NextInteger(1, #TUNICS)
	local tunic = TUNICS[tunicIndex]
	local skin = SKINS[rng:NextInteger(1, #SKINS)]
	local pieces: { Piece } = {}

	local function addPiece(name: string, size: Vector3, color: Color3, shape: Enum.PartType, offset: CFrame)
		local part = makePart(size, color, shape)
		part.Name = name
		part.CFrame = base * offset
		part.Parent = crowdFolder
		table.insert(pieces, { part = part, offset = offset })
	end

	local headY = HEAD_Y * scale
	local headR = HEAD_SIZE.X * scale * 0.5
	addPiece("Body", BODY_SIZE * scale, tunic, Enum.PartType.Block, CFrame.new(0, BODY_Y * scale, 0))
	addPiece("Head", HEAD_SIZE * scale, skin, Enum.PartType.Ball, CFrame.new(0, headY, 0))
	if rng:NextNumber() >= BALD_CHANCE then
		-- hair: a flat cap on the top and back of the head
		addPiece(
			"Hair",
			Vector3.new(headR * 2.1, headR * 0.8, headR * 2.1),
			HAIRS[rng:NextInteger(1, #HAIRS)],
			Enum.PartType.Block,
			CFrame.new(0, headY + headR * 0.55, headR * 0.12)
		)
	end
	if rng:NextNumber() < LAUREL_CHANCE then
		-- laurel wreath: a thin ring round the head (cylinder axis turned upright)
		addPiece(
			"Laurel",
			Vector3.new(0.22, headR * 2.15, headR * 2.15),
			LAUREL,
			Enum.PartType.Cylinder,
			CFrame.new(0, headY + headR * 0.3, 0) * CFrame.Angles(0, 0, math.pi / 2)
		)
	end
	if tunicIndex == TOGA_WHITE and rng:NextNumber() < SASH_CHANCE then
		-- sash across the front of the toga, from one shoulder to the other hip
		addPiece(
			"Sash",
			Vector3.new(0.45, BODY_SIZE.Y * scale * 1.1, 0.1),
			SASHES[rng:NextInteger(1, #SASHES)],
			Enum.PartType.Block,
			CFrame.new(0, BODY_Y * scale, -BODY_SIZE.Z * scale * 0.5 - 0.04) * CFrame.Angles(0, 0, 0.6)
		)
	end

	local armColor = if rng:NextNumber() < SLEEVE_CHANCE then tunic else skin
	local armL = makePart(ARM_SIZE * scale, armColor, Enum.PartType.Block)
	armL.Name = "ArmL"
	local armR = makePart(ARM_SIZE * scale, armColor, Enum.PartType.Block)
	armR.Name = "ArmR"
	armL.Parent = crowdFolder
	armR.Parent = crowdFolder

	local spectator: Spectator = {
		pieces = pieces,
		armL = armL,
		armR = armR,
		base = base,
		phase = rng:NextNumber(0, math.pi * 2),
		angle = angle,
		energy = rng:NextNumber(0.5, 1),
		fan = rng:NextNumber(0.3, 1),
		shoulderX = SHOULDER_X * scale,
		shoulderY = SHOULDER_Y * scale,
		armHalf = ARM_SIZE.Y * scale * 0.5,
	}
	armL.CFrame = armFrame(spectator, base, -1, ARM_REST, 0.1)
	armR.CFrame = armFrame(spectator, base, 1, ARM_REST, 0.1)
	table.insert(spectators, spectator)
end

-- Finds the seat surface at one spot: the highest flat Colosseum surface that has headroom and can see the arena.
local function findSeat(x: number, z: number, sight: Vector3): Vector3?
	local topY = SCAN_TOP_Y
	for _ = 1, MAX_LAYERS do
		local hit = Workspace:Raycast(Vector3.new(x, topY, z), Vector3.new(0, MIN_SEAT_Y - topY, 0), rayParams)
		if not hit then
			return nil
		end
		local part = hit.Instance
		local size = part.Size
		local good = hit.Normal.Y > 0.9
			and part.Transparency < 0.5
			and part.CanCollide
			and math.max(size.X, size.Y, size.Z) >= MIN_SURFACE
			and not isSkipped(part)
		if good then
			local seat = hit.Position
			local headPos = seat + Vector3.new(0, HEAD_Y, 0)
			local roof = Workspace:Raycast(seat + Vector3.new(0, 0.2, 0), Vector3.new(0, HEADROOM, 0), rayParams)
			local blocked = Workspace:Raycast(headPos, sight - headPos, rayParams)
			if not roof and not blocked then
				return seat
			end
		end
		topY = hit.Position.Y - 0.5 -- look under this surface
		if topY <= MIN_SEAT_Y then
			return nil
		end
	end
	return nil
end

type Seat = { pos: Vector3, angle: number }

-- Scans one sector from the arena wall outward and adds the seats it finds to "found".
-- Returns true when it saw a Colosseum part (false = that part of the stands is not loaded yet).
local function scanSector(sector: number, box: Vector3?, found: { Seat }): boolean
	local angle = (sector + 0.5) / SECTORS * math.pi * 2
	local cosA, sinA = math.cos(angle), math.sin(angle)
	local sight = Vector3.new(cosA * SIGHT_R, SIGHT_Y, sinA * SIGHT_R)
	local sawParts = false
	local r = INNER_R
	while r <= OUTER_R do
		local x, z = cosA * r, sinA * r
		if
			not sawParts and Workspace:Raycast(Vector3.new(x, SCAN_TOP_Y, z), Vector3.new(0, -SCAN_TOP_Y, 0), rayParams)
		then
			sawParts = true
		end
		local seat = findSeat(x, z, sight)
		if seat then
			local key = sector .. ":" .. math.floor(seat.Y * 2 + 0.5)
			if not usedSeats[key] then
				usedSeats[key] = true
				local nearBox = box ~= nil and (seat - box).Magnitude < BOX_CLEAR
				if not nearBox then
					-- sit a little back from the front edge of the step, with a small sideways shift
					local back = R_STEP * 0.5
					local side = rng:NextNumber(-0.5, 0.5)
					local pos =
						Vector3.new(seat.X + cosA * back - sinA * side, seat.Y, seat.Z + sinA * back + cosA * side)
					table.insert(found, { pos = pos, angle = angle })
				end
			end
		end
		r += R_STEP
	end
	return sawParts
end

local function scan()
	local fill = density()
	local cap = if isTouchDevice() then MAX_SPECTATORS_TOUCH else MAX_SPECTATORS
	local box = boxPosition()
	local order = table.create(SECTORS)
	for i = 0, SECTORS - 1 do
		order[i + 1] = i
	end
	rng:Shuffle(order)
	for pass = 0, RESCANS do
		local found: { Seat } = {}
		local scanned, missing = 0, 0
		local frameStart = os.clock()
		for _, sector in ipairs(order) do
			if not sectorDone[sector] then
				if scanSector(sector, box, found) then
					sectorDone[sector] = true
					scanned += 1
				else
					missing += 1
				end
				if os.clock() - frameStart > SCAN_BUDGET then
					RunService.Heartbeat:Wait()
					frameStart = os.clock()
				end
			end
		end
		-- Fill a random share of the seats of this pass. The cap is shared by sector, so the crowd is even
		-- all the way around and a later pass (parts that loaded late) still gets its share.
		local quota = math.floor(cap * scanned / SECTORS)
		local want = math.min(math.floor(#found * fill), quota)
		rng:Shuffle(found)
		frameStart = os.clock()
		for i = 1, want do
			addSpectator(found[i].pos, found[i].angle)
			if os.clock() - frameStart > SCAN_BUDGET then
				RunService.Heartbeat:Wait()
				frameStart = os.clock()
			end
		end
		if missing == 0 or pass == RESCANS then
			break
		end
		task.wait(RESCAN_WAIT)
	end
end

-- Round state from the status bar text
local roundActive = false
local cheerUntil = 0
local cheerLength = 1
local waveOn = false

local function startsWith(text: string, prefix: string): boolean
	return string.sub(text, 1, #prefix) == prefix
end

local function isLobbyText(text: string): boolean
	return text == ""
		or startsWith(text, "Next game in")
		or startsWith(text, "Waiting")
		or startsWith(text, "No mini games")
end

local function cheer(seconds: number, wave: boolean)
	cheerLength = seconds
	cheerUntil = os.clock() + seconds
	waveOn = wave
end

local function onStatus(text: string)
	if startsWith(text, "Winner:") then
		roundActive = false
		cheer(WIN_CHEER, true)
	elseif startsWith(text, "Nobody won") or isLobbyText(text) then
		roundActive = false
	elseif not roundActive then
		roundActive = true
		cheer(INTRO_CHEER, false)
	end
end

statusValue.Changed:Connect(onStatus)
roundActive = not isLobbyText(statusValue.Value)
	and not startsWith(statusValue.Value, "Winner:")
	and not startsWith(statusValue.Value, "Nobody won")

-- Animation: one BulkMoveTo per frame for a slice of the crowd.
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}
local frame = 0
local excitement = 0 -- smoothed 0 (calm) to 1 (round running)

local function animate(dt: number)
	local count = #spectators
	if count == 0 or crowdFolder.Parent == nil then
		return
	end
	frame += 1
	local now = os.clock()
	local cheerLeft = cheerUntil - now
	-- cheer level: quick rise, smooth fall over the last 1.5 s
	local cheerLevel = 0
	if cheerLeft > 0 then
		cheerLevel = math.min(1, (cheerLength - cheerLeft) / 0.4, cheerLeft / 1.5)
	end
	excitement += ((if roundActive then 1 else 0) - excitement) * math.min(1, dt * 2)

	local slices = if cheerLevel > 0 or excitement > 0.05 then SLICES_BUSY else SLICES_CALM
	local offset = frame % slices
	table.clear(moveParts)
	table.clear(moveFrames)
	local n = 0
	for i = 1 + offset, count, slices do
		local s = spectators[i]
		local e = s.energy
		-- calm: slow breathing sway, hands in the lap
		local rise = 0.04 * math.sin(now * 1.4 + s.phase)
		local lean = 0.03 * math.sin(now * 0.9 + s.phase * 1.7)
		local armL = ARM_REST + 0.05 * math.sin(now * 1.1 + s.phase)
		local armR = armL
		local spread = 0.1
		if excitement > 0.01 then
			-- round running: bounce, lean, shake fists
			local x = excitement * e
			rise += x * 0.45 * math.abs(math.sin(now * 3.2 + s.phase))
			lean += x * 0.12 * math.sin(now * 2.4 + s.phase)
			local pump = 0.5 + 0.5 * math.sin(now * 6 + s.phase * 2)
			armL += x * (0.9 + 0.5 * pump)
			armR += x * (0.9 + 0.5 * (1 - pump))
			-- now and then a fan jumps up with both arms high for a moment
			local burst = math.max(0, math.sin(now * 0.8 * s.fan + s.phase * 3))
			burst = excitement * burst ^ 8
			if burst > 0.01 then
				rise += burst * STAND_UP
				local wave = 0.25 * math.sin(now * 9 + s.phase)
				armL += burst * (ARM_UP - armL + wave)
				armR += burst * (ARM_UP - armR - wave)
				spread += burst * 0.35
			end
		end
		if cheerLevel > 0 then
			local amount = cheerLevel * e
			if waveOn then
				-- a wave that runs around the stands
				amount *= 0.35 + 0.65 * math.max(0, math.sin(s.angle * 2 - now * 2.2))
			end
			local jump = math.max(0, math.sin(now * 7 + s.phase))
			rise += amount * (STAND_UP + 0.9 * jump * jump)
			lean += amount * 0.12 * math.sin(now * 5 + s.phase)
			local wave = 0.3 * math.sin(now * 8 + s.phase)
			armL += amount * (ARM_UP - armL + wave)
			armR += amount * (ARM_UP - armR - wave)
			spread += amount * 0.4
		end
		local cf = s.base * CFrame.new(0, rise, 0) * CFrame.Angles(0, 0, lean)
		for _, piece in s.pieces do
			n += 1
			moveParts[n] = piece.part
			moveFrames[n] = cf * piece.offset
		end
		n += 1
		moveParts[n] = s.armL
		moveFrames[n] = armFrame(s, cf, -1, armL, spread)
		n += 1
		moveParts[n] = s.armR
		moveFrames[n] = armFrame(s, cf, 1, armR, spread)
	end
	Workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function applyEnabled()
	local enabled = Workspace:GetAttribute("CrowdEnabled") ~= false
	crowdFolder.Parent = if enabled then Workspace else nil
end

applyEnabled()
Workspace:GetAttributeChangedSignal("CrowdEnabled"):Connect(applyEnabled)
RunService.Heartbeat:Connect(animate)

-- Wait for the character first, so the place had time to load, then scan.
if not player.Character then
	player.CharacterAdded:Wait()
end
task.wait(2)
scan()
