--!strict
local Catalog = require(script.Parent.Cosmetics.Catalog)
local Shop = { slots = Catalog.slots }

function Shop.buy(data: any, loaded: boolean, id: string): boolean
	local item = Catalog.get(id)
	if not loaded or not item or item.source ~= "coins" or data.owned[id] then
		return false
	end
	local price = item.price
	if not price or data.coins < price then
		return false
	end
	data.coins -= price
	data.owned[id] = true
	return true
end

function Shop.equip(data: any, slot: string, id: string): boolean
	if id == "" then
		if not table.find(Catalog.slots, slot) then
			return false
		end
		data.equipped[slot] = nil
		return true
	end
	local item = Catalog.get(id)
	if not item or item.slot ~= slot or data.owned[id] ~= true then
		return false
	end
	data.equipped[slot] = id
	return true
end

function Shop.grant(data: any)
	local modes = 0
	for _, wins in data.modeWins do
		if wins > 0 then
			modes += 1
		end
	end
	for _, item in Catalog.items do
		local earn = item.earn
		if item.source == "earned" and earn then
			local progress = if earn.kind == "modes"
				then modes
				elseif earn.kind == "modeWins" then data.modeWins[earn.mode] or 0
				else data[earn.kind]
			if progress >= earn.count then
				data.owned[item.id] = true
			end
		end
	end
end

function Shop.finishRound(data: any, mode: string, won: boolean)
	if won then
		data.modeWins[mode] = (data.modeWins[mode] or 0) + 1
		data.streak += 1
	else
		data.streak = 0
	end
	Shop.grant(data)
end

return Shop
