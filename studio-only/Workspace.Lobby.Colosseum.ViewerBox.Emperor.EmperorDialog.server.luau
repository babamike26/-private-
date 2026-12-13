-- EmperorDialog (Script inside the Emperor model)
-- Players can click the speech bubble above the Emperor to talk to him.
-- He has several conversations. Each time someone finishes talking to him
-- (or after a while with nobody talking), he switches to the next one.
-- To add or change lines, edit the CONVERSATIONS list below.
-- Each choice has: you = what the player says, him = what the Emperor answers,
-- and optional more = follow-up choices after his answer.

local head = script.Parent:WaitForChild("Head")
local SWITCH_AFTER = 45 -- seconds with nobody talking before he switches conversation

local CONVERSATIONS = {
	{
		greeting = "Ave, citizen! Welcome to my Colosseum. Have you come to win glory?",
		choices = {
			{ you = "How do I win?", him = "Survive the games! Be the last one standing, or the first to the finish, and you earn Wins and Coins." },
			{ you = "Who are you?", him = "I am the Emperor! Ruler of Rome and host of Baba's Mini Games.",
				more = {
					{ you = "Is that crown real gold?", him = "Pure gold laurel! Only the finest for your Emperor." },
				} },
			{ you = "I must go, Emperor.", him = "Go forth and make Rome proud!" },
		},
	},
	{
		greeting = "Ah, another challenger! The crowd is restless today.",
		choices = {
			{ you = "What games are there?", him = "Falling Tiles, Lava Rising, and the Race to the End. More are coming soon!" },
			{ you = "Where can I watch?", him = "From my box, of course. Or take the stairs down to the Spectator Gallery.",
				more = {
					{ you = "Can I sit on your throne?", him = "Ha! Only an Emperor may sit here. Win enough games and we shall see..." },
				} },
			{ you = "I'm ready to fight!", him = "That's the spirit! Wait for the next round to begin." },
		},
	},
	{
		greeting = "Bow before your Emperor! ...I jest. What brings you to my box?",
		choices = {
			{ you = "What are coins for?", him = "Gather them now. Soon you will spend them on rewards fit for a Roman." },
			{ you = "Any tips for the games?", him = "On the tiles, keep moving! On the tower, climb fast! In the race, never touch the red." },
			{ you = "Long live the Emperor!", him = "Ha! I like you. May fortune favor you in the arena." },
		},
	},
}

local dialog = Instance.new("Dialog")
dialog.Name = "EmperorDialog"
dialog.Purpose = Enum.DialogPurpose.Help
dialog.Tone = Enum.DialogTone.Friendly
dialog.ConversationDistance = 30
dialog.GoodbyeChoiceActive = true
dialog.GoodbyeDialog = "Goodbye."
dialog.Parent = head

local function addChoices(parent, choices)
	for i, c in ipairs(choices) do
		local choice = Instance.new("DialogChoice")
		choice.Name = "Choice" .. i
		choice.UserDialog = c.you
		choice.ResponseDialog = c.him
		choice.GoodbyeChoiceActive = true
		choice.GoodbyeDialog = "Thank you, Emperor."
		choice.Parent = parent
		if c.more then
			addChoices(choice, c.more)
		end
	end
end

local current = 0
local function nextConversation()
	if dialog.InUse then
		return -- never switch while someone is talking to him
	end
	current = current % #CONVERSATIONS + 1
	local convo = CONVERSATIONS[current]
	for _, child in ipairs(dialog:GetChildren()) do
		child:Destroy()
	end
	dialog.InitialPrompt = convo.greeting
	addChoices(dialog, convo.choices)
end
nextConversation()

-- Switch to the next conversation when someone finishes talking to him
dialog:GetPropertyChangedSignal("InUse"):Connect(function()
	if not dialog.InUse then
		task.wait(1)
		nextConversation()
	end
end)

-- ...or after a while if nobody talks to him
while true do
	task.wait(SWITCH_AFTER)
	nextConversation()
end
