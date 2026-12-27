--!strict

local AdminRules = {}

function AdminRules.isAdmin(
	userId: number,
	name: string,
	creatorId: number,
	ownedByUser: boolean,
	adminNames: { string }
): boolean
	if ownedByUser and userId == creatorId then
		return true
	end
	local username = string.lower(name)
	for _, adminName in adminNames do
		if username == string.lower(adminName) then
			return true
		end
	end
	return false
end

return AdminRules
