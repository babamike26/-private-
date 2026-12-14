-- TopBoardsUpdater (Script inside Workspace > Lobby > Colosseum > TopBoards)
-- Every 2 seconds, refreshes the boards beside the Emperor's Box with the best players in this server.
-- Each board has a "Stat" attribute (Wins or Coins) that says what it ranks by.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Studio-only fake test players (ReplicatedStorage.TestBots) are ranked too, when they are on
local testBotsModule = ReplicatedStorage:FindFirstChild("TestBots")
local TestBots = testBotsModule and require(testBotsModule)
local boardsFolder = script.Parent
local MAX_ROWS = 10
local RANK_COLORS = {
	Color3.fromRGB(255, 215, 0),   -- 1st: gold
	Color3.fromRGB(215, 215, 225), -- 2nd: silver
	Color3.fromRGB(205, 127, 50),  -- 3rd: bronze
}

local function getStat(player, statName)
	local leaderstats = player:FindFirstChild("leaderstats")
	local stat = leaderstats and leaderstats:FindFirstChild(statName)
	return stat and stat.Value or 0
end

local function makeRow(list, order, text, color)
	local row = Instance.new("TextLabel")
	row.Name = "Row"
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0.088, 0)
	row.BackgroundTransparency = 1
	row.Font = Enum.Font.Garamond
	row.TextScaled = true
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextColor3 = color
	row.Text = text
	row.Parent = list
end

local function updateBoard(board)
	local statName = board:GetAttribute("Stat")
	local list = board:FindFirstChild("List", true)
	if not statName or not list then
		return
	end
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end

	local players = if TestBots then TestBots.allPlayers() else Players:GetPlayers()
	table.sort(players, function(a, b)
		return getStat(a, statName) > getStat(b, statName)
	end)

	if #players == 0 then
		makeRow(list, 1, "No gladiators yet...", Color3.new(1, 1, 1))
		return
	end
	for rank = 1, math.min(MAX_ROWS, #players) do
		local player = players[rank]
		local color = RANK_COLORS[rank] or Color3.new(1, 1, 1)
		makeRow(list, rank, rank .. ".  " .. player.DisplayName .. "   " .. getStat(player, statName), color)
	end
end

while true do
	for _, board in ipairs(boardsFolder:GetChildren()) do
		if board:IsA("BasePart") and board:GetAttribute("Stat") then
			updateBoard(board)
		end
	end
	task.wait(2)
end
