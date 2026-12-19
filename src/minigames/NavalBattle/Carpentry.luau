--!strict
local Carpentry = {}

Carpentry.PLANKS = 6

export type Hole = { row: number, x: number, z: number }

function Carpentry.pick(holes: { Hole }, x: number, z: number): number?
	local best: number? = nil
	local bestRow, bestDist = math.huge, math.huge
	for i, hole in ipairs(holes) do
		local dist = math.sqrt((hole.x - x) ^ 2 + (hole.z - z) ^ 2)
		if hole.row < bestRow or (hole.row == bestRow and dist < bestDist) then
			best, bestRow, bestDist = i, hole.row, dist
		end
	end
	return best
end

return Carpentry
