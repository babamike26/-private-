--!strict
export type Direction = "Front" | "Overhead"

local Rules = {}

Rules.TIME_LIMIT = 120
Rules.FORM_UP = 6
Rules.LANE_LENGTH = 300
Rules.FULL_SPEED = 4
Rules.STUN = 3
Rules.STAGGER = 1.5
Rules.WARN_START = 2.5
Rules.WARN_END = 1.2
Rules.VOLLEY_GAP_MIN = 11
Rules.VOLLEY_GAP_MAX = 14
Rules.FIRST_VOLLEY = 6
Rules.SLOT_SPACING = 5
Rules.MAX_SLOTS = 9
Rules.MIN_SLOTS = 2
Rules.TIE_MARGIN = 0.01

function Rules.teamSize(participants: number): number
	return math.clamp(math.ceil(participants / 2), Rules.MIN_SLOTS, Rules.MAX_SLOTS)
end

function Rules.bench<T>(list: { T }): ({ T }, { T })
	local kept = table.clone(list)
	local benched = {}
	while #kept > Rules.MAX_SLOTS * 2 do
		table.insert(benched, table.remove(kept))
	end
	return kept, benched
end

function Rules.split<T>(list: { T }): ({ T }, { T })
	local a, b = {}, {}
	for i, item in ipairs(list) do
		table.insert(if i % 2 == 1 then a else b, item)
	end
	return a, b
end

function Rules.slotOffsets(count: number): { Vector3 }
	local cols = math.min(count, 3)
	local rows = math.ceil(count / 3)
	local out = {}
	for i = 1, count do
		local row = math.ceil(i / cols)
		local col = (i - 1) % cols + 1
		local inRow = if row == rows then count - (rows - 1) * cols else cols
		local x = ((rows + 1) / 2 - row) * Rules.SLOT_SPACING
		local z = (col - (inRow + 1) / 2) * Rules.SLOT_SPACING
		table.insert(out, Vector3.new(x, 0, z))
	end
	return out
end

function Rules.warnTime(progress: number): number
	local p = math.clamp(progress, 0, 1)
	return Rules.WARN_START + (Rules.WARN_END - Rules.WARN_START) * p
end

function Rules.speed(slots: number, ready: number, staggered: boolean): number
	if staggered or slots <= 0 then
		return 0
	end
	return Rules.FULL_SPEED * math.clamp(ready, 0, slots) / slots
end

function Rules.isHit(stance: Direction?, volley: Direction): boolean
	return stance ~= volley
end

-- only a raise made after the warning began counts for that volley
function Rules.stanceFor(stance: Direction?, raisedAt: number?, warnedAt: number): Direction?
	if stance and raisedAt and raisedAt >= warnedAt then
		return stance
	end
	return nil
end

function Rules.nextDirection(history: { Direction }, roll: number): Direction
	local n = #history
	if n >= 2 and history[n] == history[n - 1] then
		return if history[n] == "Front" then "Overhead" else "Front"
	end
	return if roll < 0.5 then "Front" else "Overhead"
end

function Rules.leader(progressA: number, progressB: number): number
	if math.abs(progressA - progressB) <= Rules.TIE_MARGIN then
		return 0
	end
	return if progressA > progressB then 1 else 2
end

return Rules
