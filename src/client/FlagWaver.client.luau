-- FlagWaver (LocalScript in StarterPlayer > StarterPlayerScripts)
-- Makes the tall red banners on top of the Colosseum billow and ripple like cloth in the wind.
-- Each banner hangs from a crossbar and is made of 8 stacked pieces. Every frame, each piece
-- bends a little more than the one above it, so waves roll down the banner.
-- It runs on each player's own device, so it is smooth and costs the server nothing.

local RunService = game:GetService("RunService")

local SEGMENTS = 8         -- pieces per banner (must match how the banners were built)
local STRIPE_SEG = 2       -- which piece the gold stripe sits on
local WAVE_SPEED = 2.0     -- how fast the waves roll down the banner
local BILLOW = 0.11        -- how much the banner billows in and out (bigger = windier)
local SWAY = 0.035         -- how much it sways side to side

local poles = workspace:WaitForChild("Lobby"):WaitForChild("Colosseum"):WaitForChild("BannerPoles")

local flags = {}
local function collectFlags()
	flags = {}
	for _, flag in ipairs(poles:GetChildren()) do
		if flag:IsA("Model") and flag.Name == "Flag" then
			local hinge = flag:FindFirstChild("Hinge")
			local segs = {}
			local ok = hinge ~= nil
			for k = 1, SEGMENTS do
				segs[k] = flag:FindFirstChild("Seg" .. k)
				if not segs[k] then
					ok = false
					break
				end
			end
			if ok then
				table.insert(flags, {
					hinge = hinge.CFrame,
					segs = segs,
					stripe = flag:FindFirstChild("Stripe"),
					phase = flag:GetAttribute("Phase") or 0,
					length = segs[1].Size.Y - 0.15,
				})
			end
		end
	end
end
collectFlags()
poles.DescendantAdded:Connect(function()
	task.defer(collectFlags)
end)

local parts, cframes = {}, {}
RunService.RenderStepped:Connect(function()
	local t = os.clock()
	table.clear(parts)
	table.clear(cframes)
	for _, flag in ipairs(flags) do
		local cf = flag.hinge
		for k = 1, SEGMENTS do
			-- lower pieces move more, so the bottom of the banner flows the most
			local strength = 0.35 + k / SEGMENTS
			local billow = BILLOW * math.sin(t * WAVE_SPEED - k * 0.75 + flag.phase) * strength
			local sway = SWAY * math.sin(t * WAVE_SPEED * 0.6 - k * 0.5 + flag.phase * 1.7) * strength
			cf = cf * CFrame.Angles(billow, 0, sway)
			local center = cf * CFrame.new(0, -flag.length / 2, 0)
			table.insert(parts, flag.segs[k])
			table.insert(cframes, center)
			if k == STRIPE_SEG and flag.stripe then
				table.insert(parts, flag.stripe)
				table.insert(cframes, center)
			end
			cf = cf * CFrame.new(0, -flag.length, 0)
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
