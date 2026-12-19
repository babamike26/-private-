--!strict
export type Entry = { alive: number, size: number, afloat: boolean, water: number }

local Scoring = {}

function Scoring.score(entry: Entry, maxWater: number): number
	local share = entry.alive / math.max(entry.size, 1)
	local dryness = (maxWater - entry.water) / maxWater
	return (if entry.afloat then 1000 else 0) + share * 10 + dryness * 10
end

function Scoring.pick(entries: { Entry }, maxWater: number): number?
	local best: number? = nil
	local bestScore = -math.huge
	local tie = false
	for index, entry in ipairs(entries) do
		if entry.alive > 0 then
			local score = Scoring.score(entry, maxWater)
			if score > bestScore then
				best, bestScore, tie = index, score, false
			elseif score == bestScore then
				tie = true
			end
		end
	end
	if tie then
		return nil
	end
	return best
end

return Scoring
