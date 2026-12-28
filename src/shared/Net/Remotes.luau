--!strict
local Guard = require(script.Parent.Guard)
local Catalog = require(script.Parent.Parent.Cosmetics.Catalog)

local function itemId(value: any): (boolean, any)
	return type(value) == "string" and Catalog.get(value) ~= nil, value
end

local function equipmentId(value: any): (boolean, any)
	if value == "" then
		return true, value
	end
	return itemId(value)
end

export type Action = { args: { Guard.Check }, gap: number }
export type Spec = {
	owner: string,
	madeIn: "code" | "Studio",
	toServer: { [string]: Action }?,
	plain: Action?,
	toClient: { string }?,
}

local Remotes = {}

Remotes.list = {
	AdminRemote = {
		owner = "src/server/AdminServer.server.luau",
		madeIn = "Studio",
		toServer = {
			SetAdminMode = { args = { Guard.boolean }, gap = 0.2 },
			SetTestBots = { args = { Guard.boolean }, gap = 1 },
		},
	},
	BalloonBattle = {
		owner = "src/minigames/BalloonBattle.luau",
		madeIn = "code",
		toServer = {
			Fire = { args = { Guard.point() }, gap = 0.1 },
			Aim = { args = { Guard.number(-1.6, 1.6), Guard.number(-1.6, 1.6) }, gap = 0.08 },
		},
	},
	BuildBattle = {
		owner = "src/minigames/BuildBattle.luau",
		madeIn = "code",
		toServer = {
			Place = { args = { Guard.oneOf("Large", "Small"), Guard.point(), Guard.boolean }, gap = 0.05 },
			Stab = { args = { Guard.direction(0.5, 10) }, gap = 0.1 },
			Throw = { args = { Guard.point() }, gap = 0.1 },
		},
	},
	CatapultLaunch = {
		owner = "src/minigames/CatapultLaunch.luau",
		madeIn = "code",
		toServer = {
			Crank = { args = {}, gap = 0.05 },
		},
		toClient = { "Seat", "Launch", "Clear" },
	},
	CoinShop = {
		owner = "src/server/Shop.server.luau",
		madeIn = "code",
		toServer = {
			Buy = { args = { itemId }, gap = 0.2 },
			Equip = { args = { Guard.oneOf(table.unpack(Catalog.slots)), equipmentId }, gap = 0.2 },
			Sync = { args = {}, gap = 0.5 },
		},
		toClient = { "State", "Open" },
	},
	ChariotRaceWhip = {
		owner = "src/minigames/ChariotRace/init.luau",
		madeIn = "code",
		plain = { args = {}, gap = 0.2 },
	},
	ChariotRaceDrive = {
		owner = "src/minigames/ChariotRace/init.luau",
		madeIn = "code",
		plain = { args = { Guard.number(-1, 1), Guard.number(-1, 1) }, gap = 0.03 },
	},
	TorchThrow = {
		owner = "src/minigames/HotPotatoTorch.luau",
		madeIn = "code",
		plain = { args = { Guard.direction(0.01, 10), Guard.number(0, 1) }, gap = 0.25 },
	},
	ChariotDodge = {
		owner = "src/minigames/ChariotDodge.luau",
		madeIn = "code",
		toServer = {
			Dive = { args = {}, gap = 0.2 },
		},
		toClient = { "Hit", "Dodge" },
	},
	LavaBolt = {
		owner = "src/minigames/LavaRising.luau",
		madeIn = "code",
		toServer = {
			Strike = { args = { Guard.point(), Guard.number(0, 1) }, gap = 0.1 },
		},
		toClient = { "Push" },
	},
	NavalCombat = {
		owner = "src/minigames/NavalBattle/Combat.luau",
		madeIn = "code",
		toServer = {
			Aim = { args = { Guard.direction(0.01, 1e5) }, gap = 0.04 },
			Fire = { args = {}, gap = 0.2 },
		},
		toClient = { "Boom", "Splash", "Crack", "Hit", "Crunch", "Roar", "Thunder", "HitConfirm" },
	},
	MazeRace = {
		owner = "src/minigames/MazeRace/init.luau",
		madeIn = "code",
		toServer = {
			Use = { args = {}, gap = 0.2 },
		},
		toClient = { "State", "Item", "Rope", "Debuff", "Wall", "Out", "Clear" },
	},
	StatueHide = {
		owner = "src/minigames/StatueHide/init.luau",
		madeIn = "code",
		toServer = {
			Strike = { args = {}, gap = 0.1 },
		},
		toClient = { "State", "Swing", "Scrapes", "Crumble", "Stunned", "Caught", "Fade", "Clear" },
	},
	ShieldWall = {
		owner = "src/minigames/ShieldWall/init.luau",
		madeIn = "code",
		toServer = {
			Raise = { args = { Guard.oneOf("Front", "Overhead") }, gap = 0.1 },
		},
		toClient = { "Join", "Locked", "Volley", "Hit" },
	},
	SharkPlatform = {
		owner = "src/minigames/SharkPlatform.luau",
		madeIn = "code",
		toServer = {
			Shove = { args = {}, gap = 0.1 },
		},
		toClient = { "Shoved" },
	},
	GladiatorDuelsEvent = {
		owner = "src/minigames/GladiatorDuels/init.luau",
		madeIn = "code",
		toClient = { "Shove", "Injury", "Hit", "Parry" },
	},
	SpinningCube = {
		owner = "src/minigames/SpinningCube.luau",
		madeIn = "code",
		toServer = {
			Shove = { args = {}, gap = 0.1 },
		},
		toClient = { "Push" },
	},
	LionPit = {
		owner = "src/minigames/LionPit.luau",
		madeIn = "code",
		toServer = {
			Shove = { args = {}, gap = 0.1 },
		},
		toClient = { "Push" },
	},
	MedusaGaze = {
		owner = "src/minigames/MedusaGaze.luau",
		madeIn = "code",
		toClient = { "Petrify" },
	},
	Gauntlet = {
		owner = "src/minigames/GladiatorGauntlet.luau",
		madeIn = "code",
		toClient = { "Push", "Look" },
	},
	CameraFocus = {
		owner = "src/minigames/NavalBattle/init.luau",
		madeIn = "Studio",
		toClient = {},
	},
} :: { [string]: Spec }

export type Gate = {
	name: string,
	check: (self: Gate, player: any, ...any) -> (boolean, ...any),
}

local function inStudio(): boolean
	local ok, studio = pcall(function()
		return game:GetService("RunService"):IsStudio()
	end)
	return ok and studio == true
end

function Remotes.gate(name: string, clock: (() -> number)?): Gate
	local spec = Remotes.list[name]
	if not spec or not (spec.toServer or spec.plain) then
		error(`Remotes.gate: {name} is not a client-to-server remote in src/shared/Net/Remotes.luau`, 2)
	end
	local now = clock or os.clock
	local studio = inStudio()
	local limiters: { [string]: Guard.Limiter } = {}
	local warned = Guard.limiter(1)

	local function reject(player: any, why: string): boolean
		if studio and warned:allow(player, now()) then
			warn(`[Remotes] {name}: dropped a packet from {tostring(player)} ({why})`)
		end
		return false
	end

	local function admit(player: any, key: string, action: Action, ...: any): (boolean, { any })
		local ok, args = Guard.args(action.args, ...)
		if not ok then
			return reject(player, `bad arguments for {key}`), args
		end
		local limiter = limiters[key]
		if not limiter then
			limiter = Guard.limiter(action.gap)
			limiters[key] = limiter
		end
		return limiter:allow(player, now()), args
	end

	local gate = { name = name }
	function gate.check(_, player: any, ...: any): (boolean, ...any)
		local plain = spec.plain
		if plain then
			local ok, args = admit(player, "", plain, ...)
			if not ok then
				return false
			end
			return true, table.unpack(args, 1, #plain.args)
		end
		local key = ...
		local action = if type(key) == "string" then (spec.toServer :: { [string]: Action })[key] else nil
		if not action then
			return reject(player, "unknown action")
		end
		local ok, args = admit(player, key, action, select(2, ...))
		if not ok then
			return false
		end
		return true, key, table.unpack(args, 1, #action.args)
	end
	return gate :: any
end

return Remotes
