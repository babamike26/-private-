--!strict
-- PlaytestGuard: local Studio plugin. Not synced by Rojo, never in the live place.
-- Installed by tools/playtest.ps1 into %LOCALAPPDATA%\Roblox\Plugins\PlaytestGuard.lua.
--
-- 1. Test copies (any place that is not the live place): when Play stops, it clears the test attributes on
--    ServerStorage (ForceGame, Bots, BotSkill, <Mode>Bots, <Mode>BotSkill, NavalTestRole). The toolbar button
--    "Keep settings" turns this off until the place is closed. "Clear now" clears them at once.
-- 2. Live place (PlaceId 123046126540152): it does not clear anything by itself. When a test attribute is set,
--    it opens a warning panel before you can forget it, with a "Clear" button. Studio has no publish event,
--    so the panel cannot stop a Publish: it stays open until the attributes are cleared.
--
-- How it sees Play stop: the plugin also runs in the Play server. There it writes a heartbeat to a plugin
-- setting every 2 s. The edit copy reads the setting every second; when the heartbeat stops, Play has ended.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local LIVE_PLACE_ID = 123046126540152
local BEAT_KEY = "PlaytestGuard_PlayBeat"
local BEAT_EVERY = 2
local BEAT_STALE = 6

-- Keep in sync with tools/lune/build-test-copy.luau.
local function isTestAttribute(name: string): boolean
	return name == "ForceGame"
		or name == "NavalTestRole"
		or string.match(name, "Bots$") ~= nil
		or string.match(name, "BotSkill$") ~= nil
end

local function setTestAttributes(): { string }
	local found = {}
	for name, value in ServerStorage:GetAttributes() do
		if isTestAttribute(name) and value ~= "" then
			table.insert(found, `{name}={tostring(value)}`)
		end
	end
	table.sort(found)
	return found
end

local function clearTestAttributes(reason: string)
	local cleared = setTestAttributes()
	for name in ServerStorage:GetAttributes() do
		if isTestAttribute(name) then
			ServerStorage:SetAttribute(name, nil)
		end
	end
	if #cleared > 0 then
		print(`[PlaytestGuard] {reason}: cleared {table.concat(cleared, ", ")}`)
	end
end

-- Play server: heartbeat only.
if RunService:IsRunning() then
	if RunService:IsServer() then
		task.spawn(function()
			while true do
				plugin:SetSetting(BEAT_KEY, os.time())
				task.wait(BEAT_EVERY)
			end
		end)
	end
	return
end

if not RunService:IsEdit() then
	return
end

local isLive = game.PlaceId == LIVE_PLACE_ID
local toolbar = plugin:CreateToolbar("Playtest Guard")

if not isLive then
	local keep = false
	local keepButton = toolbar:CreateButton(
		"Keep settings",
		"Do not clear ForceGame and bot attributes when Play stops (until this place is closed)",
		""
	)
	keepButton.ClickableWhenViewportHidden = true
	keepButton.Click:Connect(function()
		keep = not keep
		keepButton:SetActive(keep)
		print(`[PlaytestGuard] Keep settings after Play: {if keep then "ON" else "OFF"}`)
	end)

	local clearButton = toolbar:CreateButton("Clear now", "Clear ForceGame and bot attributes on ServerStorage now", "")
	clearButton.ClickableWhenViewportHidden = true
	clearButton.Click:Connect(function()
		clearTestAttributes("Clear now")
		clearButton:SetActive(false)
	end)

	local wasPlaying = false
	task.spawn(function()
		while true do
			local beat = plugin:GetSetting(BEAT_KEY)
			local playing = type(beat) == "number" and os.time() - beat <= BEAT_STALE
			if wasPlaying and not playing then
				if keep then
					print("[PlaytestGuard] Play stopped. Keep settings is ON, attributes not cleared.")
				else
					clearTestAttributes("Play stopped")
				end
			end
			wasPlaying = playing
			task.wait(1)
		end
	end)
	return
end

-- Live place: warning panel.
local widget = plugin:CreateDockWidgetPluginGui(
	"PlaytestGuardLiveWarning",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, true, 420, 170, 360, 150)
)
widget.Title = "Playtest Guard: LIVE PLACE"

local frame = Instance.new("Frame")
frame.Size = UDim2.fromScale(1, 1)
frame.BackgroundColor3 = Color3.fromRGB(90, 20, 20)
frame.Parent = widget

local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -20, 1, -60)
label.Position = UDim2.fromOffset(10, 10)
label.BackgroundTransparency = 1
label.TextColor3 = Color3.new(1, 1, 1)
label.TextWrapped = true
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
label.Font = Enum.Font.SourceSansBold
label.TextSize = 16
label.Parent = frame

local clear = Instance.new("TextButton")
clear.Size = UDim2.fromOffset(160, 34)
clear.Position = UDim2.new(0, 10, 1, -44)
clear.Text = "Clear them now"
clear.Font = Enum.Font.SourceSansBold
clear.TextSize = 16
clear.Parent = frame
clear.Activated:Connect(function()
	clearTestAttributes("Live place")
end)

local function refresh()
	local found = setTestAttributes()
	if #found == 0 then
		widget.Enabled = false
		return
	end
	label.Text = "Test settings are set in the LIVE place:\n"
		.. table.concat(found, ", ")
		.. "\n\nDo not Publish with these set. Keep them only if you hold the ForceGame lock in the Developer guide."
	widget.Enabled = true
	warn(`[PlaytestGuard] LIVE place has test settings: {table.concat(found, ", ")}`)
end

ServerStorage.AttributeChanged:Connect(function(name)
	if isTestAttribute(name) then
		refresh()
	end
end)
refresh()
