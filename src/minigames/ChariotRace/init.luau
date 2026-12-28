--!strict
-- ChariotRace (ModuleScript in ServerStorage > MiniGames)
-- A chariot race round the open, water-filled pit in the middle of the arena. Every player drives a two-horse chariot,
-- standing in the car (W/S throttle, A/D steer, Space / ButtonX / the on-screen button cracks the whip). LAPS laps,
-- counter-clockwise from the start line in front of the Emperor's Box. Hit a wall or get rammed in the
-- side too hard and your chariot is wrecked for a few seconds (naufragium). There are no built-in
-- bots: turn on "Test players" in the admin menu and they race too, each in a chariot of their own (Drivers).
-- Test it with ForceGame = "ChariotRace".
--
-- Child modules: Track (course geometry and build), Chariot (model and simulation), Drivers (drives the test players' chariots).
-- Client side: src/client/ChariotRaceClient.client.luau (HUD, whip input, horse and wheel animation).
--
-- Winner: the first player to finish. If no player finishes in TIME_LIMIT, the player furthest ahead wins.
-- Nobody is knocked out: everyone races to the end.
--
-- Player attributes set during the race (read by ChariotRaceClient):
--   ChariotRacing (bool), ChariotLap, ChariotLaps, ChariotPlace, ChariotField, ChariotFinished (place),
--   ChariotWhipReadyAt (workspace:GetServerTimeNow() time), ChariotWhipCooldown (seconds),
--   ChariotStamina (0 .. 100, the horses' wind), ChariotDraft (bool, in a slipstream)
-- Chariot model attribute Horses: "whipped", "tired" or "" (drives the horses' animation on the clients)
-- RemoteEvents in ReplicatedStorage (created here): ChariotRaceWhip, client -> server "crack the whip", no
-- args; ChariotRaceDrive, client -> server throttle and steer (-1 .. 1 each).
--
-- ===== History: the Circus Maximus =====
-- Chariot racing was the most popular sport in Rome. The Circus Maximus, between the Palatine and Aventine
-- hills, held perhaps 150,000 people. A race (missus) was usually seven laps counter-clockwise round the
-- spina, the central barrier, which carried an obelisk, statues and two lap counters: seven eggs and, from
-- 33 BC, seven bronze dolphins, one taken down each lap. The turning posts at each end were the metae.
-- Drivers wrapped the reins round their body, so a crash (naufragium, "shipwreck") could drag them. They
-- raced for four factions: the Reds (Russata), Whites (Albata), Greens (Prasina) and Blues (Veneta).
-- Gaius Appuleius Diocles won 1,462 races in the 2nd century AD; Flavius Scorpus won over 2,000 before dying
-- in a crash at about 27.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local RunService = game:GetService("RunService")

local TestBots = require(ReplicatedStorage:WaitForChild("TestBots"))
local Gatehouses = require(game:GetService("ServerScriptService"):WaitForChild("Gatehouses"))
local Chariot = require(script.Chariot)
local Drivers = require(script.Drivers)
local Track = require(script.Track)

local ChariotRace = {}
ChariotRace.Name = "Chariot Race"
ChariotRace.Description =
	"Race your chariot 3 laps round the pool! W/S to drive, A/D to steer, Space to crack the whip."

local LAPS = 3
local TIME_LIMIT = 150 -- seconds of racing
local FINISH_GRACE = 15 -- seconds the others get to finish after the first player crosses the line
local MAX_TEST_DRIVERS = 10 -- more test players than this watch from the Emperor's Box
local GRID_ROW_MAX = 12 -- chariots side by side on the start line; a bigger field lines up in rows
local GRID_SPACING = 10.5
local GRID_FRONT = -20 -- s of the front row's pivot (the gate is at -8)
local GRID_ROW = 24 -- studs between rows
local RESEAT_EVERY = 0.5
local STATUS_EVERY = 0.5

local function ordinal(n: number): string
	local tens = n % 100
	if tens >= 11 and tens <= 13 then
		return n .. "th"
	end
	local last = n % 10
	return n .. (if last == 1 then "st" elseif last == 2 then "nd" elseif last == 3 then "rd" else "th")
end

local function getRemote(): RemoteEvent
	local remote = ReplicatedStorage:FindFirstChild("ChariotRaceWhip")
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	local r = Instance.new("RemoteEvent")
	r.Name = "ChariotRaceWhip"
	r.Parent = ReplicatedStorage
	return r
end

local function getDriveRemote(): RemoteEvent
	local remote = ReplicatedStorage:FindFirstChild("ChariotRaceDrive")
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	local r = Instance.new("RemoteEvent")
	r.Name = "ChariotRaceDrive"
	r.Parent = ReplicatedStorage
	return r
end

local HUD_ATTRIBUTES = {
	"ChariotRacing",
	"ChariotLap",
	"ChariotLaps",
	"ChariotPlace",
	"ChariotField",
	"ChariotFinished",
	"ChariotWhipReadyAt",
	"ChariotWhipCooldown",
	"ChariotStamina",
	"ChariotDraft",
}

local function setAttr(player: Player, name: string, value: any)
	if player.Parent and player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

type Saved = { humanoid: Humanoid, useJumpPower: boolean, jumpPower: number, jumpHeight: number }

function ChariotRace.Run(ctx: any): { Player }
	local floorY: number = ctx.FloorY or 1.4
	local arenas = workspace:FindFirstChild("Arenas") or workspace
	local old = arenas:FindFirstChild("ChariotRaceArena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Folder")
	arena.Name = "ChariotRaceArena"
	arena.Parent = arenas
	local chariotFolder = Instance.new("Folder")
	chariotFolder.Name = "Chariots"
	chariotFolder.Parent = arena

	local stands = Track.stands()
	local rollFinish: ((to: number, seconds: number) -> ())? = nil
	local moveBraziers: ((to: number, seconds: number) -> ())? = nil
	local moveRing: ((to: number, seconds: number) -> ())? = nil
	local pit = Track.pit(arena, floorY)
	local remote = getRemote()
	local whipGate = Remotes.gate("ChariotRaceWhip")
	local driveRemote = getDriveRemote()
	local driveGate = Remotes.gate("ChariotRaceDrive")
	local chariots: { Chariot.Chariot } = {}
	local byPlayer: { [Player]: Chariot.Chariot } = {}
	local saved: { [Player]: Saved } = {}
	local connections: { RBXScriptConnection } = {}
	local drivers: { Drivers.Driver } = {}
	local racing = false
	local winners: { Player } = {}

	local ok, err = pcall(function()
		local built = Track.build(arena, floorY)
		pit.attach(built.island)
		task.spawn(pit.open, 4)
		-- the plank gate doors are put back before the wall is cut, so they sink with it
		Gatehouses.setCleared(true)
		task.spawn(stands.open, 4)
		rollFinish = built.finish
		moveBraziers = built.braziers
		moveRing = built.ring
		task.delay(3.5, function()
			pcall(built.braziers, 1, 3)
		end)
		local bannerOut = false
		task.delay(2.5, function()
			pcall(built.finish, 1, 3)
			bannerOut = true
		end)

		-- grid: everyone in random order (Studio test players are in ctx.Players too)
		local players = table.clone(ctx.Players) :: { Player }
		for i = #players, 2, -1 do
			local j = math.random(1, i)
			players[i], players[j] = players[j], players[i]
		end
		-- at most MAX_TEST_DRIVERS test players race; the rest go up to the box
		local testDrivers = 0
		for i = #players, 1, -1 do
			if TestBots.isBot(players[i]) then
				testDrivers += 1
				if testDrivers > MAX_TEST_DRIVERS then
					ctx.Eliminate(players[i])
					table.remove(players, i)
				end
			end
		end
		local field = #players
		-- one row across the track while the field fits, so nobody starts behind anyone
		local function slot(i: number): (Vector3, number)
			local row = (i - 1) // GRID_ROW_MAX
			local inRow = math.min(GRID_ROW_MAX, field - row * GRID_ROW_MAX)
			local lane = ((i - 1) % GRID_ROW_MAX - (inRow - 1) / 2) * GRID_SPACING
			local s = GRID_FRONT - row * GRID_ROW
			local pos = Track.point(s, lane)
			local _, tangent = Track.frame(s)
			return pos, Chariot.flatYaw(tangent)
		end

		for i, player in ipairs(players) do
			local pos, yaw = slot(i)
			local faction = Chariot.FACTIONS[(i - 1) % #Chariot.FACTIONS + 1]
			local isBot = TestBots.isBot(player)
			local c = Chariot.new(chariotFolder, floorY, pos, yaw, player.DisplayName, faction.color, isBot)
			c.driver = player
			table.insert(chariots, c)
			byPlayer[player] = c
			if isBot then
				table.insert(drivers, Drivers.new(c))
			end
		end
		-- test players stay put in their chariots: no wandering
		TestBots.setGoal(function(bot: any, pos: Vector3): Vector3?
			bot._stuck = 0
			bot._detourUntil = 0
			return pos
		end)

		-- stand the drivers in their chariots (welded on). Jumping is turned off as well.
		local function seat(player: Player)
			local c = byPlayer[player]
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not c or not c.driver or not character or not humanoid or humanoid.Health <= 0 then
				return
			end
			if not saved[player] then
				saved[player] = {
					humanoid = humanoid,
					useJumpPower = humanoid.UseJumpPower,
					jumpPower = humanoid.JumpPower,
					jumpHeight = humanoid.JumpHeight,
				}
			end
			humanoid.UseJumpPower = true
			humanoid.JumpPower = 0
			humanoid.JumpHeight = 0
			Chariot.mount(c, character)
		end
		for _, player in ipairs(players) do
			setAttr(player, "ChariotLaps", LAPS)
			setAttr(player, "ChariotField", field)
			setAttr(player, "ChariotLap", 1)
			setAttr(player, "ChariotWhipCooldown", Chariot.WHIP_COOLDOWN)
			setAttr(player, "ChariotWhipReadyAt", 0)
			setAttr(player, "ChariotStamina", 100)
			setAttr(player, "ChariotDraft", false)
			seat(player)
			setAttr(player, "ChariotRacing", true)
		end

		-- whip requests: only the seated driver of a chariot in this race, server-side cooldown
		table.insert(
			connections,
			remote.OnServerEvent:Connect(function(player: Player, ...: any)
				local c = byPlayer[player]
				if not whipGate:check(player, ...) or not racing or not c or c.driver ~= player then
					return
				end
				if not Chariot.isRiding(c, player.Character) then
					return
				end
				if Chariot.whip(c, os.clock()) then
					setAttr(player, "ChariotWhipReadyAt", workspace:GetServerTimeNow() + Chariot.WHIP_COOLDOWN)
				end
			end)
		)

		-- throttle and steer from the driver's own client: only for the seated driver of a chariot in this race.
		-- They are wishes, clamped to -1 .. 1 by the gate; speed, turning and position stay on the server.
		table.insert(
			connections,
			driveRemote.OnServerEvent:Connect(function(player: Player, ...: any)
				local valid, throttle, steer = driveGate:check(player, ...)
				local c = byPlayer[player]
				if not valid or not c or c.driver ~= player or c.isBot then
					return
				end
				if not Chariot.isRiding(c, player.Character) then
					return
				end
				c.inThrottle, c.inSteer, c.inputAt = throttle, steer, os.clock()
			end)
		)

		-- the simulation: every chariot, every frame
		local leaderLaps = 0
		local boardName: string? = nil
		local boardSet = false
		local finishOrder: { Chariot.Chariot } = {}
		local firstFinish: number? = nil
		local function ranked(): { Chariot.Chariot }
			local list = table.clone(chariots)
			table.sort(list, function(a: Chariot.Chariot, b: Chariot.Chariot)
				if a.finished ~= b.finished then
					return a.finished
				end
				if a.finished and b.finished then
					return (a.finishTime :: number) < (b.finishTime :: number)
				end
				return a.dist > b.dist
			end)
			return list
		end
		table.insert(
			connections,
			RunService.Heartbeat:Connect(function(dt: number)
				local now = os.clock()
				dt = math.min(dt, 0.1)
				for _, d in ipairs(drivers) do
					if d.chariot.driver then
						Drivers.step(d, chariots, racing, now)
					end
				end
				for _, c in ipairs(chariots) do
					Chariot.draft(c, chariots, now)
					Chariot.step(c, dt, now, not racing)
				end
				for i = 1, #chariots do
					for j = i + 1, #chariots do
						Chariot.collide(chariots[i], chariots[j], now)
					end
				end
				for _, c in ipairs(chariots) do
					Chariot.pose(c, now)
					if racing and not c.finished and c.dist >= LAPS * Track.LENGTH then
						c.finished = true
						c.finishTime = now
						table.insert(finishOrder, c)
						firstFinish = firstFinish or now
						local driver = c.driver
						if driver then
							setAttr(driver, "ChariotFinished", #finishOrder)
							if #winners == 0 then
								table.insert(winners, driver)
							end
						end
					end
				end
				-- the lap boards (fountain and finish banner) follow the leader
				local laps = 0
				local front: Chariot.Chariot? = nil
				for _, c in ipairs(chariots) do
					laps = math.max(laps, math.clamp(math.floor(c.dist / Track.LENGTH), 0, LAPS))
					if not front or c.dist > front.dist then
						front = c
					end
				end
				local name = if front then front.name else nil
				if racing and (laps ~= leaderLaps or name ~= boardName or not boardSet) then
					leaderLaps = laps
					boardName = name
					boardSet = true
					built.setLap(laps + 1, LAPS, name)
				end
			end)
		)

		-- the start waits until the finish line and its banner have rolled all the way out
		local waitUntil = os.clock() + 10
		while not bannerOut and os.clock() < waitUntil do
			ctx.SetStatus("Chariot Race | " .. LAPS .. " laps | Drivers, to the line...")
			task.wait(0.1)
		end

		-- countdown on the grid
		for i = 3, 1, -1 do
			ctx.SetStatus("Chariot Race | " .. LAPS .. " laps | Starts in " .. i .. "...")
			task.wait(1)
		end
		racing = true
		ctx.SetStatus("GO!")

		local start = os.clock()
		local nextReseat, nextStatus = 0, 0
		while true do
			local now = os.clock()
			local alive = ctx.GetAlive() :: { Player }
			-- drivers who left or died: their chariot coasts to a stop and stays on the track as an obstacle
			for player, c in pairs(byPlayer) do
				if c.driver and not ctx.IsAlive(player) then
					c.driver = nil
					c.isBot = false
					Chariot.unseat(c)
					byPlayer[player] = nil
				end
			end
			if #alive == 0 then
				break
			end
			-- end: every player finished, the grace time after the first finish ran out, or the time limit
			local allDone = true
			for _, player in ipairs(alive) do
				local c = byPlayer[player]
				if c and not c.finished then
					allDone = false
				end
			end
			if allDone or (firstFinish and now - firstFinish >= FINISH_GRACE) or now - start >= TIME_LIMIT then
				break
			end
			if now >= nextReseat then
				nextReseat = now + RESEAT_EVERY
				for _, player in ipairs(alive) do
					seat(player)
				end
			end
			if now >= nextStatus then
				nextStatus = now + STATUS_EVERY
				local order = ranked()
				for place, c in ipairs(order) do
					c.place = place
					c.catchUp = if #order > 1 and not c.finished then (place - 1) / (#order - 1) else 0
					local driver = c.driver
					if driver then
						setAttr(driver, "ChariotPlace", place)
						setAttr(driver, "ChariotLap", math.clamp(math.floor(c.dist / Track.LENGTH) + 1, 1, LAPS))
					end
				end
				local leader = order[1]
				local text = "Chariot Race | Lap " .. math.clamp(leaderLaps + 1, 1, LAPS) .. "/" .. LAPS
				if leader then
					text ..= " | 1st: " .. leader.name
				end
				if firstFinish then
					text ..= " | " .. math.ceil(FINISH_GRACE - (now - firstFinish)) .. "s left"
				elseif TIME_LIMIT - (now - start) <= 20 then
					text ..= " | " .. math.ceil(TIME_LIMIT - (now - start)) .. "s left"
				end
				ctx.SetStatus(text)
			end
			for player, c in pairs(byPlayer) do
				if not c.isBot then
					setAttr(player, "ChariotStamina", math.floor(c.stamina * 50 + 0.5) * 2)
					setAttr(player, "ChariotDraft", c.drafting)
				end
			end
			task.wait(0.1)
		end
		racing = false

		-- the race is over: everyone straight out of the chariots and up to the Emperor's Box. A driver's own
		-- client takes its character back when the weld goes and can still put it where the chariot was, so the
		-- move is made a moment after the weld is cut and checked once more.
		local lobby = workspace:FindFirstChild("Lobby")
		local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
		local riders: { Player } = {}
		for _, c in ipairs(chariots) do
			local driver = c.driver
			Chariot.unseat(c)
			if driver then
				setAttr(driver, "ChariotRacing", false)
				table.insert(riders, driver)
			end
			c.botThrottle = 0
			c.inputAt = 0
			c.isBot = true -- nobody is driving now: the empty chariot rolls to a stop
		end
		if viewer and viewer:IsA("BasePart") then
			for pass = 1, 2 do
				task.wait(if pass == 1 then 0.15 else 0.35)
				for _, driver in ipairs(riders) do
					local character = driver.Character
					local root = character and character:FindFirstChild("HumanoidRootPart")
					if
						character
						and root
						and root:IsA("BasePart")
						and not driver:GetAttribute("AdminMode")
						and (root.Position - viewer.Position).Magnitude > 40
					then
						character:PivotTo(viewer.CFrame * CFrame.new(math.random(-16, 16), 3, math.random(-3, 2)))
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
					end
				end
			end
		end

		-- no player finished: the player furthest ahead wins
		if #winners == 0 then
			local best: Chariot.Chariot? = nil
			for player, c in pairs(byPlayer) do
				if ctx.IsAlive(player) and (best == nil or c.dist > best.dist) then
					best = c
				end
			end
			if best and best.driver then
				table.insert(winners, best.driver)
			end
		end
		-- winners must still be in the game
		for i = #winners, 1, -1 do
			if not ctx.IsAlive(winners[i]) then
				table.remove(winners, i)
			end
		end
		local results = {}
		for i, c in ipairs(finishOrder) do
			if i > 3 then
				break
			end
			table.insert(results, ordinal(i) .. " " .. c.name)
		end
		if #results > 0 then
			ctx.SetStatus("Finish: " .. table.concat(results, ", "))
			task.wait(2)
		end
	end)
	if not ok then
		warn("ChariotRace error: " .. tostring(err))
	end

	-- cleanup: drivers out of the chariots first (GameLoop teleports them next), then the course
	racing = false
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	for _, c in ipairs(chariots) do
		Chariot.unseat(c)
	end
	for player, s in pairs(saved) do
		if s.humanoid.Parent then
			s.humanoid.UseJumpPower = s.useJumpPower
			s.humanoid.JumpPower = s.jumpPower
			s.humanoid.JumpHeight = s.jumpHeight
		end
		if player.Parent then
			for _, name in ipairs(HUD_ATTRIBUTES) do
				player:SetAttribute(name, nil)
			end
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("ChariotRacing") ~= nil then
			for _, name in ipairs(HUD_ATTRIBUTES) do
				player:SetAttribute(name, nil)
			end
		end
	end
	for _, c in ipairs(chariots) do
		Chariot.destroy(c)
	end
	-- the fountain sinks and the pit closes while the wall under the seats rises again
	local wallsBack = false
	task.spawn(function()
		-- the braziers drop into their pedestals, then the whole balustrade sinks into the sand with the fountain
		if ok and moveBraziers then
			task.spawn(function()
				pcall(moveBraziers, 0, 1.5)
				if moveRing then
					pcall(moveRing, 0, 2.5)
				end
			end)
		end
		if ok and rollFinish then
			pcall(rollFinish, 0, 2) -- the finish line rolls back under the stands before the wall comes up
		end
		pcall(stands.restore, if ok then 4 else 0)
		wallsBack = true
	end)
	pit.close(if ok then 2 else 0)
	while not wallsBack do
		task.wait()
	end
	arena:Destroy()
	return if ok then winners else {}
end

return ChariotRace
