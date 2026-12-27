--!strict
local storage = game:GetService("ReplicatedStorage")
local gui = game:GetService("GuiService")
local input = game:GetService("UserInputService")
local starter = game:GetService("StarterGui")
local player = game:GetService("Players").LocalPlayer
local Catalog = require(storage.Cosmetics.Catalog)
local View = require(script.Parent.ShopView)
local remote = storage:WaitForChild("CoinShop") :: RemoteEvent
local rgb = Color3.fromRGB
local gold, pale, dark = rgb(212, 175, 55), rgb(255, 225, 140), rgb(56, 37, 24)
local crimson, brown = rgb(140, 22, 22), rgb(78, 52, 33)
local rarity = {
	Common = rgb(88, 85, 80),
	Uncommon = rgb(86, 114, 63),
	Rare = rgb(59, 85, 142),
	Epic = rgb(115, 52, 91),
	Legendary = rgb(148, 108, 29),
}
local names = {
	Hat = "Hats",
	Back = "Back",
	Pet = "Pets",
	Trail = "Trails",
	KoEffect = "Knockouts",
	WinPose = "Win poses",
	Title = "Titles",
}

local function place(obj: GuiObject, x: number, y: number, w: number, h: number)
	obj.Position = UDim2.fromOffset(x, y)
	obj.Size = UDim2.fromOffset(w, h)
end

local function decorate(obj: GuiObject, parent: Instance, color: Color3)
	obj.BorderSizePixel = 0
	obj.BackgroundColor3 = color
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = obj
	obj.Parent = parent
end

local function edge(obj: GuiObject, color: Color3)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = obj
	return stroke
end

local function caption(obj: TextLabel | TextButton, text: string, size: number)
	obj.Font = Enum.Font.GothamBold
	obj.Text = text
	obj.TextColor3 = Color3.new(1, 1, 1)
	obj.TextWrapped = true
	obj.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.Parent = obj
end

local function label(parent: Instance, text: string, size: number)
	local obj = Instance.new("TextLabel")
	obj.BackgroundTransparency = 1
	caption(obj, text, size)
	obj.Parent = parent
	return obj
end

local function button(parent: Instance, text: string, color: Color3)
	local obj = Instance.new("TextButton")
	decorate(obj, parent, color)
	caption(obj, text, 16)
	return obj
end

local function picture(parent: Instance)
	local image = Instance.new("ImageLabel")
	decorate(image, parent, dark)
	image.ScaleType = Enum.ScaleType.Fit
	local fallback = label(image, "", 21)
	fallback.Size = UDim2.fromScale(0.9, 0.9)
	fallback.Position = UDim2.fromScale(0.05, 0.05)
	return function(item: Catalog.Item)
		image.Image = item.image
		image.BackgroundColor3 = rarity[item.rarity]
		fallback.Text = if item.image == "" then item.name else ""
		return image
	end
end

local screen = Instance.new("ScreenGui")
screen.Name = "ColosseumShop"
screen.ResetOnSpawn = false
screen.DisplayOrder = 20
screen.Parent = player:WaitForChild("PlayerGui")
local hud = button(screen, "Shop", crimson)
hud.TextColor3 = pale
edge(hud, gold)
hud.Position = UDim2.new(0, 12, 0.5, -22)
hud.Size = UDim2.fromOffset(72, 44)
local shade = button(screen, "", Color3.new())
shade.Visible = false
shade.Modal = true
shade.AutoButtonColor = false
shade.Selectable = false
shade.BackgroundTransparency = 0.45
shade.Size = UDim2.fromScale(1, 1)
local panel = Instance.new("Frame")
decorate(panel, shade, brown)
panel.Active = true
panel.SelectionGroup = true
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(1, -20, 1, -20)
local bounds = Instance.new("UISizeConstraint")
bounds.MaxSize = Vector2.new(1154, 660)
bounds.Parent = panel
edge(panel, gold)
local header = Instance.new("Frame")
decorate(header, panel, crimson)
local title = label(header, "The Colosseum shop", 34)
title.Font = Enum.Font.Garamond
title.TextColor3 = pale
title.TextXAlignment = Enum.TextXAlignment.Left
local balance = label(header, "", 20)
decorate(balance, header, rgb(48, 10, 10))
balance.BackgroundTransparency = 0
balance.TextColor3 = pale
local close = button(header, "×", dark)
local closeSize = close:FindFirstChildOfClass("UITextSizeConstraint")
if closeSize then
	closeSize.MaxTextSize = 34
end
local preview = Instance.new("Frame")
decorate(preview, panel, rgb(105, 71, 40))
local selected = assert(Catalog.get("centurion_duck"))
local showPicture = picture(preview)
local art = showPicture(selected)
local name = label(preview, "", 20)
local tier = label(preview, "", 15)
tier.TextColor3 = pale
local action = button(preview, "", gold)
local grid = Instance.new("ScrollingFrame")
grid.BackgroundTransparency = 1
grid.BorderSizePixel = 0
grid.ScrollBarThickness = 5
grid.ScrollBarImageColor3 = gold
grid.ScrollingDirection = Enum.ScrollingDirection.Y
grid.Parent = panel
local layout = Instance.new("UIGridLayout")
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.CellPadding = UDim2.fromOffset(10, 10)
layout.Parent = grid
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 4)
pad.PaddingTop = UDim.new(0, 4)
pad.Parent = grid
local tabs: { [string]: TextButton } = {}
type Card = { item: Catalog.Item, button: TextButton, stroke: UIStroke, cost: TextLabel }
local cards: { Card } = {}
local state: View.State? = nil
local pending = false

-- Chat and the player list sit above every ScreenGui and take its clicks.
local covering = { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList }
local hidden: { Enum.CoreGuiType } = {}

local function clearView(open: boolean)
	if open then
		for _, kind in covering do
			if starter:GetCoreGuiEnabled(kind) then
				table.insert(hidden, kind)
				starter:SetCoreGuiEnabled(kind, false)
			end
		end
	else
		for _, kind in hidden do
			starter:SetCoreGuiEnabled(kind, true)
		end
		table.clear(hidden)
	end
end

local function refresh()
	local data = state
	balance.Text = if data and data.loaded then `◉  {data.coins}` else "◉  …"
	for slot, tab in tabs do
		tab.BackgroundColor3 = if slot == selected.slot then gold else dark
		tab.TextColor3 = if slot == selected.slot then dark else pale
	end
	for _, card in cards do
		card.stroke.Enabled = card.item == selected
		card.cost.Text = View.describe(card.item, data)
	end
	showPicture(selected)
	name.Text = selected.name
	tier.Text = selected.rarity
	local _, text, request = View.describe(selected, data)
	local enabled = request ~= nil and not pending
	action.Text = if pending then "…" else text
	action.BackgroundColor3 = if enabled then gold else dark
	action.TextColor3 = if enabled then dark else pale
	action.AutoButtonColor = enabled
end

local function resize()
	local w, h = panel.AbsoluteSize.X, panel.AbsoluteSize.Y
	if w < 1 or h < 1 then
		return
	end
	local narrow = w < 510 and h >= 420
	local gap = if w > 900 and h > 500 then 18 else 8
	local head = if gap == 18 then 62 else 48
	local money = if narrow then 78 else 120
	place(header, 0, 0, w, head)
	place(title, gap, 3, w - money - 64 - gap, head - 6)
	place(balance, w - money - 56, (head - 36) / 2, money, 36)
	place(close, w - 48, (head - 42) / 2, 42, 42)
	local count = if narrow then 4 else 7
	local tw = math.min(110, (w - gap * 2 + 5) / count - 5)
	for i, slot in Catalog.slots do
		place(tabs[slot], gap + (i - 1) % count * (tw + 5), head + 6 + math.floor((i - 1) / count) * 44, tw, 40)
	end
	local top = head + 8 + (if narrow then 88 else 44) + gap
	local height = h - top - gap
	local pw = if narrow then w - 2 * gap else math.min(270, math.floor(w * 0.29))
	local ph = if narrow then math.min(132, math.floor(height * 0.39)) else height
	place(preview, gap, top, pw, ph)
	local side = narrow or ph < 210
	local imageSize = if side then math.min(ph - 12, math.floor(pw * 0.34)) else math.min(pw - 20, ph - 126)
	local x = if side then imageSize + 12 else 8
	local y = if side then 4 else imageSize + 14
	local bw = pw - x - 8
	place(
		art,
		if side then 6 else (pw - imageSize) / 2,
		if side then (ph - imageSize) / 2 else 10,
		imageSize,
		imageSize
	)
	local line = math.min(30, (ph - y - 50) * 0.56)
	place(name, x, y, bw, line)
	place(tier, x, y + line, bw, math.min(24, ph - y - line - 50))
	place(action, x, math.min(ph - 50, y + 60), bw, 44)
	local gx = if narrow then gap else pw + gap * 2
	local gy = if narrow then top + ph + gap else top
	local gw = w - gx - gap
	place(grid, gx, gy, gw, h - gy - gap)
	local columns = math.clamp(math.floor(gw / 158), 2, 4)
	local cw = math.floor((gw - 14 - 10 * (columns - 1)) / columns)
	local ch = math.clamp(math.floor(cw * 0.96), 136, 192)
	layout.CellSize = UDim2.fromOffset(cw, ch)
	grid.CanvasSize = UDim2.fromOffset(0, math.ceil(#cards / columns) * (ch + 10))
end

local function chooseSlot(slot: Catalog.Slot)
	for _, card in cards do
		card.button:Destroy()
	end
	table.clear(cards)
	grid.CanvasPosition = Vector2.zero
	for i, item in Catalog.items do
		if item.slot ~= slot then
			continue
		end
		if selected.slot ~= slot then
			selected = item
		end
		local tile = button(grid, "", dark)
		tile.LayoutOrder = i
		tile.Name = item.id
		local image = picture(tile)(item)
		image.Position = UDim2.fromOffset(8, 8)
		image.Size = UDim2.new(1, -16, 1, -76)
		local titleLabel = label(tile, item.name, 15)
		titleLabel.Position = UDim2.new(0, 6, 1, -66)
		titleLabel.Size = UDim2.new(1, -12, 0, 28)
		local cost = label(tile, "", 15)
		cost.Position = UDim2.new(0, 6, 1, -38)
		cost.Size = UDim2.new(1, -12, 0, 34)
		cost.TextColor3 = pale
		tile.Activated:Connect(function()
			selected = item
			refresh()
			if gui.SelectedObject == tile then
				gui.SelectedObject = action
			end
		end)
		table.insert(cards, { item = item, button = tile, stroke = edge(tile, pale), cost = cost })
	end
	resize()
	refresh()
end

for _, slot in Catalog.slots do
	local tab = button(panel, names[slot], dark)
	tabs[slot] = tab
	tab.Activated:Connect(function()
		chooseSlot(slot)
	end)
end
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
chooseSlot(selected.slot)

local function setOpen(open: boolean)
	if shade.Visible == open then
		return
	end
	local focus = gui.SelectedObject
	shade.Visible = open
	hud.Visible = not open
	clearView(open)
	if open then
		state = nil
		pending = false
		refresh()
		remote:FireServer("Sync")
		if focus or input:GetLastInputType().Name:match("^Gamepad") then
			gui.SelectedObject = tabs[selected.slot]
		end
	elseif focus and focus:IsDescendantOf(panel) then
		gui.SelectedObject = hud
	end
end

hud.Activated:Connect(function()
	setOpen(true)
end)
close.Activated:Connect(function()
	setOpen(false)
end)
input.InputBegan:Connect(function(key)
	if shade.Visible and key.KeyCode == Enum.KeyCode.ButtonB then
		setOpen(false)
	end
end)
action.Activated:Connect(function()
	if pending or not shade.Visible then
		return
	end
	local _, _, request = View.describe(selected, state)
	if not request then
		return
	end
	pending = true
	refresh()
	if request == "Buy" then
		remote:FireServer("Buy", selected.id)
	else
		remote:FireServer("Equip", selected.slot, if request == "Clear" then "" else selected.id)
	end
end)
remote.OnClientEvent:Connect(function(message: string, data: View.State?)
	if message == "Open" then
		setOpen(true)
	elseif message == "State" and shade.Visible then
		state = data
		pending = false
		refresh()
	end
end)
player:GetAttributeChangedSignal("RoundState"):Connect(function()
	if shade.Visible and player:GetAttribute("RoundState") == "in" then
		setOpen(false)
		if gui.SelectedObject == hud then
			gui.SelectedObject = nil
		end
	end
end)

-- A gated request can be dropped without a reply.
while true do
	task.wait(2)
	local data = state
	if shade.Visible and (pending or not data or not data.loaded) then
		remote:FireServer("Sync")
	end
end
