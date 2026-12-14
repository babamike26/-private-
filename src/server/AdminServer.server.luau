-- AdminServer (Script in ServerScriptService)
-- Decides who is an admin and turns Admin Mode on and off when an admin asks.
-- Players in Admin Mode are skipped by the GameLoop, so they can roam and check things out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- The place owner is always an admin. Add more Roblox usernames here to make them admins too.
local ADMIN_NAMES = {
	"ohBabamiki",
}

local remote = ReplicatedStorage:WaitForChild("AdminRemote")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local function isAdmin(player)
	if player.UserId == game.CreatorId then
		return true
	end
	for _, name in ipairs(ADMIN_NAMES) do
		if string.lower(name) == string.lower(player.Name) then
			return true
		end
	end
	return false
end

local function setup(player)
	player:SetAttribute("IsAdmin", isAdmin(player))
	player:SetAttribute("AdminMode", false)
end
Players.PlayerAdded:Connect(setup)
for _, player in ipairs(Players:GetPlayers()) do
	setup(player)
end

remote.OnServerEvent:Connect(function(player, action, value)
	if not player:GetAttribute("IsAdmin") then
		return -- only admins can use admin features
	end
	if action == "SetAdminMode" then
		player:SetAttribute("AdminMode", value == true)
	elseif action == "SetTestBots" and type(value) == "boolean" then
		TestBots.setEnabled(value) -- does nothing outside Studio
	end
end)
