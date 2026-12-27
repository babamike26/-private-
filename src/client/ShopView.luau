--!strict
local View = {}

export type State = {
	loaded: boolean,
	coins: number,
	owned: { [string]: boolean },
	equipped: { [string]: string },
}

type Item = {
	read id: string,
	read slot: string,
	read source: string,
	read price: number?,
	read earn: { read text: string }?,
}

function View.describe(item: Item, state: State?): (string, string, string?)
	if item.source == "member" or item.source == "robux" then
		return "Coming soon", "Coming soon", nil
	end
	if state and state.loaded and state.owned[item.id] then
		if state.equipped[item.slot] == item.id then
			return "Wearing", "Take off", "Clear"
		end
		return "Owned", "Wear", "Equip"
	end
	if item.earn then
		return item.earn.text, item.earn.text, nil
	end
	local price = assert(item.price, "Coin item without a price")
	local cost = `◉  {price}`
	if not state or not state.loaded then
		return cost, "Loading…", nil
	end
	if state.coins < price then
		local missing = price - state.coins
		return cost, if missing == 1 then "Need 1 more coin" else `Need {missing} more coins`, nil
	end
	return cost, `Buy for {price}  ◉`, "Buy"
end

return View
