--!strict
-- BotKit.Brain
-- Utility AI: each action scores itself, the bot runs the highest score.
-- Ideas taken from utility AI (Dave Mark, "Infinite Axis") and behavior-tree "running" status.
--
-- An action:
--   name     unique name
--   score    (bot, now) -> number. 0 or less = not possible now. Keep it cheap: it runs every think tick.
--   enter?   (bot, now) -> ()       called when the action is picked
--   run      (bot, dt, now) -> "running" | "done" | "failed"   called every think tick while active
--   exit?    (bot, now) -> ()       called when another action takes over or the bot stops
--   commit?  seconds the action keeps running before others may interrupt it (default 0)
--
-- The active action gets STICKY added to its score so bots don't flip between two close options.
-- A finished ("done"/"failed") action gets a short cooldown (action.cooldown, default 0.25 s).

export type Status = "running" | "done" | "failed"

export type Action<B> = {
	name: string,
	score: (bot: B, now: number) -> number,
	enter: ((bot: B, now: number) -> ())?,
	run: (bot: B, dt: number, now: number) -> Status,
	exit: ((bot: B, now: number) -> ())?,
	commit: number?,
	cooldown: number?,
}

export type Brain<B> = {
	actions: { Action<B> },
	current: Action<B>?,
	since: number,
	cooldowns: { [string]: number },
	scores: { [string]: number }, -- last scores, for debugging
}

local STICKY = 0.1
local DEFAULT_COOLDOWN = 0.25

local Brain = {}

function Brain.new<B>(actions: { Action<B> }): Brain<B>
	return {
		actions = actions,
		current = nil,
		since = 0,
		cooldowns = {},
		scores = {},
	}
end

local function switch<B>(brain: Brain<B>, bot: B, nextAction: Action<B>?, now: number)
	local current = brain.current
	if current == nextAction then
		return
	end
	if current and current.exit then
		current.exit(bot, now)
	end
	brain.current = nextAction
	brain.since = now
	if nextAction and nextAction.enter then
		nextAction.enter(bot, now)
	end
end

-- pick the best action; `mistake` (0..1) is the chance to take the second best instead
function Brain.choose<B>(brain: Brain<B>, bot: B, now: number, rng: Random?, mistake: number?): Action<B>?
	local current = brain.current
	if current and now - brain.since < (current.commit or 0) then
		return current
	end
	local best: Action<B>? = nil
	local bestScore = 0
	local second: Action<B>? = nil
	local secondScore = 0
	for _, action in ipairs(brain.actions) do
		local score = 0
		if (brain.cooldowns[action.name] or 0) <= now then
			score = action.score(bot, now)
			if action == current and score > 0 then
				score += STICKY
			end
		end
		brain.scores[action.name] = score
		if score > bestScore then
			second, secondScore = best, bestScore
			best, bestScore = action, score
		elseif score > secondScore then
			second, secondScore = action, score
		end
	end
	if second and rng and mistake and mistake > 0 and rng:NextNumber() < mistake then
		return second
	end
	return best
end

-- one think tick: choose, then run the chosen action
function Brain.step<B>(brain: Brain<B>, bot: B, dt: number, now: number, rng: Random?, mistake: number?)
	switch(brain, bot, Brain.choose(brain, bot, now, rng, mistake), now)
	local action = brain.current
	if not action then
		return
	end
	local status = action.run(bot, dt, now)
	if status ~= "running" then
		brain.cooldowns[action.name] = now + (action.cooldown or DEFAULT_COOLDOWN)
		switch(brain, bot, nil, now)
	end
end

-- end the current action (round over, bot removed)
function Brain.stop<B>(brain: Brain<B>, bot: B, now: number)
	switch(brain, bot, nil, now)
end

-- name of the running action, or "idle"
function Brain.describe<B>(brain: Brain<B>): string
	local action = brain.current
	return if action then action.name else "idle"
end

return Brain
