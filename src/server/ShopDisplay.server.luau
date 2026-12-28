--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Cosmetics"):WaitForChild("Catalog"))

local SHOW_TIME = 9
local GOLD = Color3.fromRGB(212, 175, 55)
local TEXT = Color3.fromRGB(255, 240, 200)

local fixtures: Instance? = workspace
for _, name in { "Lobby", "Colosseum", "ShopHall", "Fixtures" } do
	fixtures = fixtures and fixtures:FindFirstChild(name)
end
if not fixtures then
	return
end

local slots: { BasePart } = {}
for _, child in fixtures:GetChildren() do
	if child:IsA("BasePart") and string.match(child.Name, "^DisplaySlot%d+$") then
		table.insert(slots, child)
	end
end
table.sort(slots, function(a, b)
	return (tonumber(string.match(a.Name, "%d+")) or 0) < (tonumber(string.match(b.Name, "%d+")) or 0)
end)

local goods = {}
for _, item in Catalog.items do
	if item.source == "coins" and item.price then
		table.insert(goods, item)
	end
end
if #slots == 0 or #goods == 0 then
	return
end

local function label(parent: Instance, name: string, pos: UDim2, size: UDim2, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = pos
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.Garamond
	l.TextScaled = true
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.4
	l.Parent = parent
	return l
end

local cards: { { picture: ImageLabel, name: TextLabel, price: TextLabel } } = {}
for i, slot in slots do
	local gui = Instance.new("BillboardGui")
	gui.Name = "ShopDisplay"
	gui.Size = UDim2.fromScale(4.6, 6)
	gui.StudsOffset = Vector3.new(0, 1.4, 0)
	gui.MaxDistance = 110
	gui.LightInfluence = 0.3
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.Size = UDim2.fromScale(1, 0.72)
	picture.BackgroundTransparency = 1
	picture.ScaleType = Enum.ScaleType.Fit
	picture.Parent = gui
	cards[i] = {
		picture = picture,
		name = label(gui, "ItemName", UDim2.fromScale(0, 0.72), UDim2.fromScale(1, 0.15), TEXT),
		price = label(gui, "Price", UDim2.fromScale(0, 0.87), UDim2.fromScale(1, 0.13), GOLD),
	}
	gui.Parent = slot
end

local first = 0
while true do
	for i, card in cards do
		local item = goods[(first + i - 1) % #goods + 1]
		card.picture.Image = item.image
		card.name.Text = item.name
		card.price.Text = `{item.price} coins`
	end
	first = (first + #cards) % #goods
	task.wait(SHOW_TIME)
end
