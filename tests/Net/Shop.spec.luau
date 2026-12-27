--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

return function(t)
	local expect = t.expect
	local sandbox = t.sandbox()
	local rules = sandbox.require("src/shared/ShopRules.luau")
	local remotes = sandbox.require("src/shared/Net/Remotes.luau")

	local function setup(withCounter)
		local world = roblox.Instance.new("Folder")
		local counter = world
		if withCounter then
			for _, name in { "Lobby", "Colosseum", "ShopHall", "Fixtures", "CounterTop" } do
				local child = roblox.Instance.new(if name == "CounterTop" then "Part" else "Folder")
				child.Name = name
				child.Parent = counter
				counter = child
			end
		end
		local function signal()
			return {
				Connect = function(self, callback)
					self.fire = callback
				end,
			}
		end
		local replies = {}
		local remote = { OnServerEvent = signal() }
		function remote:FireClient(player, action, state)
			table.insert(replies, { player, action, state })
		end
		local prompt = { Triggered = signal() }
		local profiles = {
			alice = { coins = 55, owned = {}, equipped = {}, wins = 12 },
			bob = { coins = 0, owned = {}, equipped = {} },
		}
		local data = {
			get = function(p)
				return profiles[p]
			end,
			isLoaded = function(p)
				return profiles[p] ~= nil
			end,
			buy = function(p, id)
				return rules.buy(profiles[p], true, id)
			end,
			equip = function(p, slot, id)
				return rules.equip(profiles[p], slot, id)
			end,
		}
		local services = { Workspace = world, ReplicatedStorage = { Net = { Remotes = remotes } } }
		luau.load(fs.readFile("src/server/Shop.server.luau"), {
			environment = {
				game = {
					GetService = function(_, name)
						return services[name]
					end,
				},
				script = { Parent = { PlayerData = data } },
				require = function(module)
					return module
				end,
				Instance = {
					new = function(class)
						if class == "RemoteEvent" then
							return remote
						end
						expect(class).toBe("ProximityPrompt")
						return prompt
					end,
				},
			},
		})()
		expect(remote.Name).toBe("CoinShop")
		expect(remote.Parent).toBe(services.ReplicatedStorage)
		expect(prompt.Parent).toBe(if withCounter then counter else nil)
		return remote.OnServerEvent.fire, replies, prompt
	end

	t.test("CoinShop drops forged prices, balances, targets and malformed packets", function()
		local send, replies = setup(false)
		send("alice", "Buy", "pigeon_nest", 0)
		send("alice", "Buy", "unknown")
		send("alice", "Buy", {})
		send("alice", "Equip", "Hat")
		send("alice", "Equip", "Fake", "")
		send("alice", "Sync", "bob")
		send("alice", "Sync", 999)
		send("alice", "Open")
		expect(#replies).toBe(0)
		send("alice", "Sync")
		expect(replies[1][3].coins).toBe(55)
	end)

	t.test("CoinShop sends only the caller's updated shop fields, including after refusal", function()
		local send, replies = setup(false)
		send("alice", "Buy", "pigeon_nest")
		expect(replies[1][1]).toBe("alice")
		expect(replies[1][2]).toBe("State")
		local state = replies[1][3]
		expect(state.loaded).toBe(true)
		expect(state.coins).toBe(15)
		expect(state.owned.pigeon_nest).toBe(true)
		expect(state.wins).toBeNil()
		send("alice", "Equip", "Hat", "pigeon_nest")
		expect(replies[2][3].equipped.Hat).toBe("pigeon_nest")
		send("bob", "Buy", "pigeon_nest")
		expect(replies[3][1]).toBe("bob")
		expect(replies[3][3].owned.pigeon_nest).toBeNil()
		send("bob", "Sync")
		expect(replies[4][1]).toBe("bob")
		expect(replies[4][3].coins).toBe(0)
		send("bob", "Equip", "Hat", "")
		expect(#replies).toBe(5)
	end)

	t.test("counter opens the shop only for the triggering player", function()
		local _, replies, prompt = setup(true)
		expect(prompt.ActionText).toBe("Open shop")
		prompt.Triggered.fire("bob")
		expect(#replies).toBe(1)
		expect(replies[1][1]).toBe("bob")
		expect(replies[1][2]).toBe("Open")
	end)
end
