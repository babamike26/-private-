--!strict
-- Roblox does not draw see-through parts, particles or explosions that are behind a part with the Glass
-- material. The panes of the Emperor's Box and the gallery under it are Glass, so from inside the box a
-- shockwave, smoke, water or a glow in the arena simply was not there. The panes get a plain see-through
-- material instead when the server starts (same colour, same transparency, same collisions).
local NEAR_BOX = 90 -- studs around the viewing spot: the box and the gallery under it

local lobby = workspace:WaitForChild("Lobby", 30)
local viewer = lobby and lobby:FindFirstChild("ViewerSpot", true)
if lobby and viewer and viewer:IsA("BasePart") then
	local at = viewer.Position
	local changed = 0
	for _, d in ipairs(lobby:GetDescendants()) do
		if
			d:IsA("BasePart")
			and d.Material == Enum.Material.Glass
			and d.Transparency > 0
			and d:GetAttribute("ShowMaterial") == nil
			and (d.Position - at).Magnitude <= NEAR_BOX
		then
			d.Material = Enum.Material.SmoothPlastic
			d:SetAttribute("WasGlass", true)
			changed += 1
		end
	end
	print(("[BoxGlass] %d glass panes near the Emperor's Box now let effects show through"):format(changed))
end
