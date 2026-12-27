--!strict
local Rules = {}

local hideTrails: { [string]: boolean } = {
	MazeRace = true,
	MedusaGaze = true,
	NavalBattle = true,
	ChariotRace = true,
	BallSumo = true,
	OlympusRoll = true,
}

function Rules.shows(item: { slot: string, big: boolean? }, mode: string): boolean
	local slot = item.slot
	if mode == "StatueHide" then
		return slot == "KoEffect" or slot == "WinPose"
	end
	if hideTrails[mode] or mode == "GladiatorDuels" or mode == "ShieldWall" then
		return slot ~= "Pet" and not (slot == "Back" and item.big) and not (slot == "Trail" and hideTrails[mode])
	end
	return true
end

function Rules.preview(studio: boolean, value: unknown, lookup: (string) -> { slot: string }?): { [string]: string }
	local slots = {}
	if studio and type(value) == "string" then
		for id in string.gmatch(value, "[^,%s]+") do
			local item = lookup(id)
			if item then
				slots[item.slot] = id
			end
		end
	end
	return slots
end

return Rules
