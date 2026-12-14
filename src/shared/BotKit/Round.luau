--!strict
-- BotKit.Round
-- Owns the bots of one round: spawns them into a folder, runs their brains on Heartbeat and cleans up.
-- Bots think at their skill's rate, staggered so they don't all think on the same frame.
-- Bots are never Players: they don't appear in ctx.Players / ctx.GetAlive, can't win and get no coins.
-- Every bot model gets the attribute BotKitBot = true (use BotKit.isBot to check a hit model).

local RunService = game:GetService("RunService")

local Body = require(script.Parent.Body)
local Brain = require(script.Parent.Brain)
local Senses = require(script.Parent.Senses)
local Skill = require(script.Parent.Skill)

export type Bot = {
	id: number,
	name: string,
	team: any?,
	body: Body.Body,
	brain: Brain.Brain<Bot>,
	skill: Skill.Profile,
	rng: Random,
	memory: { [string]: any }, -- per-bot scratch space for the mode's actions
	alive: boolean,
	nextThink: number,
	lastThink: number,
}

export type BotSpec = {
	name: string?,
	team: any?,
	body: Body.Body,
	actions: { Brain.Action<Bot> },
	memory: { [string]: any }?,
	skill: Skill.Profile?, -- default: the round's skill
}

export type Options = {
	mode: string?, -- attribute prefix for Skill.read / Skill.enabled, e.g. "Duels"
	folder: Instance?, -- bot models are parented here (default: a new folder in workspace)
	skill: Skill.Profile?, -- default: Skill.read(mode)
	onRemoved: ((bot: Bot, reason: string) -> ())?,
	-- optional per-tick hook (runs before brains), e.g. to refresh a shared target list
	beforeThink: ((now: number) -> ())?,
}

export type Round = {
	skill: Skill.Profile,
	folder: Instance,
	add: (spec: BotSpec) -> Bot,
	remove: (bot: Bot, reason: string?) -> (),
	start: () -> (),
	stop: () -> (),
	bots: () -> { Bot },
	aliveCount: () -> number,
	targets: () -> { Senses.Target },
}

local Round = {}

function Round.new(opts: Options?): Round
	local options: Options = opts or {}
	local skill = options.skill or Skill.read(options.mode)
	local ownsFolder = options.folder == nil
	local folder: Instance
	if options.folder then
		folder = options.folder
	else
		local f = Instance.new("Folder")
		f.Name = "BotKit_" .. (options.mode or "Bots")
		f.Parent = workspace
		folder = f
	end

	local list: { Bot } = {}
	local nextId = 0
	local connection: RBXScriptConnection? = nil
	local round: Round

	local function remove(bot: Bot, reason: string?)
		if not bot.alive then
			return
		end
		bot.alive = false
		Brain.stop(bot.brain, bot, os.clock())
		local index = table.find(list, bot)
		if index then
			table.remove(list, index)
		end
		if options.onRemoved then
			options.onRemoved(bot, reason or "removed")
		end
		bot.body.destroy()
	end

	local function step()
		local now = os.clock()
		if options.beforeThink then
			options.beforeThink(now)
		end
		-- iterate a copy: actions may remove bots
		for _, bot in ipairs(table.clone(list)) do
			if bot.alive and not bot.body.alive() then
				remove(bot, "died")
			elseif bot.alive and now >= bot.nextThink then
				local dt = now - bot.lastThink
				bot.lastThink = now
				bot.nextThink = now + bot.skill.think
				local ok, err = pcall(Brain.step, bot.brain, bot, dt, now, bot.rng, bot.skill.mistake)
				if not ok then
					warn("[BotKit] " .. bot.name .. " " .. Brain.describe(bot.brain) .. ": " .. tostring(err))
					Brain.stop(bot.brain, bot, now)
				end
			end
		end
	end

	round = {
		skill = skill,
		folder = folder,
		add = function(spec: BotSpec): Bot
			nextId += 1
			local botSkill = spec.skill or skill
			local rng = Random.new()
			local now = os.clock()
			local bot: Bot = {
				id = nextId,
				name = spec.name or ("Bot " .. nextId),
				team = spec.team,
				body = spec.body,
				brain = Brain.new(spec.actions),
				skill = botSkill,
				rng = rng,
				memory = spec.memory or {},
				alive = true,
				nextThink = now + rng:NextNumber(0, botSkill.think), -- stagger
				lastThink = now,
			}
			local model = spec.body.model
			model:SetAttribute("BotKitBot", true)
			model:SetAttribute("BotKitId", bot.id)
			if model.Parent == nil then
				model.Parent = folder
			end
			table.insert(list, bot)
			return bot
		end,
		remove = remove,
		start = function()
			if connection then
				return
			end
			connection = RunService.Heartbeat:Connect(step)
		end,
		stop = function()
			if connection then
				connection:Disconnect()
				connection = nil
			end
			for _, bot in ipairs(table.clone(list)) do
				remove(bot, "round over")
			end
			if ownsFolder then
				folder:Destroy()
			end
		end,
		bots = function()
			return table.clone(list)
		end,
		aliveCount = function()
			return #list
		end,
		-- living bots as Senses targets (for bots that fight other bots)
		targets = function()
			local out: { Senses.Target } = {}
			for _, bot in ipairs(list) do
				local model = bot.body.model
				local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					table.insert(out, { root = root, team = bot.team, model = model })
				end
			end
			return out
		end,
	}
	return round
end

return Round
