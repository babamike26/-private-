-- AdminServer (Script in ServerScriptService)
-- Decides who is an admin and turns Admin Mode on and off when an admin asks.
-- Players in Admin Mode are skipped by the GameLoop, so they can roam and check things out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage:WaitForChild("Net"):WaitForChild("Remotes"))
local AdminRules = require(script.Parent:WaitForChild("AdminRules"))

-- A user owner is an admin. Under group ownership, only the listed names are admins.
local ADMIN_NAMES = {
	"ohBabamiki",
	"MakeNoMistakesPlease",
}

local remote = ReplicatedStorage:WaitForChild("AdminRemote")
local TestBots = require(ReplicatedStorage:WaitForChild("TestBots")) -- Studio-only fake test players

local function isAdmin(player)
	return AdminRules.isAdmin(
		player.UserId,
		player.Name,
		game.CreatorId,
		game.CreatorType == Enum.CreatorType.User,
		ADMIN_NAMES
	)
end

local function setup(player)
	player:SetAttribute("IsAdmin", isAdmin(player))
	player:SetAttribute("AdminMode", false)
end
Players.PlayerAdded:Connect(setup)
for _, player in ipairs(Players:GetPlayers()) do
	setup(player)
end

local gate = Remotes.gate("AdminRemote")
remote.OnServerEvent:Connect(function(player, ...)
	if player:GetAttribute("IsAdmin") ~= true then
		return
	end
	local valid, action, value = gate:check(player, ...)
	if not valid then
		return
	end
	if action == "SetAdminMode" then
		player:SetAttribute("AdminMode", value == true)
	elseif action == "SetTestBots" and type(value) == "boolean" then
		TestBots.setEnabled(value) -- does nothing outside Studio
	end
end)
