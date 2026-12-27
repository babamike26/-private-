--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Net.Remotes)
local PlayerData = require(script.Parent.PlayerData)

local remote = Instance.new("RemoteEvent")
remote.Name = "CoinShop"
local gate = Remotes.gate("CoinShop")
remote.OnServerEvent:Connect(function(player: Player, ...: any)
	local valid, action, a, b = gate:check(player, ...)
	if not valid then
		return
	end
	if action == "Buy" then
		PlayerData.buy(player, a)
	elseif action == "Equip" then
		PlayerData.equip(player, a, b)
	end
	local data = PlayerData.get(player)
	if data then
		remote:FireClient(player, "State", {
			loaded = PlayerData.isLoaded(player),
			coins = data.coins,
			owned = data.owned,
			equipped = data.equipped,
		})
	end
end)
remote.Parent = ReplicatedStorage

local counter: Instance = game:GetService("Workspace")
for _, name in { "Lobby", "Colosseum", "ShopHall", "Fixtures", "CounterTop" } do
	local child = counter:FindFirstChild(name)
	if not child then
		return
	end
	counter = child
end
if counter:IsA("BasePart") or counter:IsA("Model") then
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Open shop"
	prompt.Triggered:Connect(function(player)
		remote:FireClient(player, "Open")
	end)
	prompt.Parent = counter
end
