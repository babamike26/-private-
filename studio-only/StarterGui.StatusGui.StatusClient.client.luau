-- StatusClient (LocalScript inside StarterGui > StatusGui)
-- Shows the round status text at the top of the screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local status = ReplicatedStorage:WaitForChild("Status")
local label = script.Parent:WaitForChild("StatusLabel")

local function update()
	label.Text = status.Value
end

status.Changed:Connect(update)
update()
