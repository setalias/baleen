-- Baleen: shared namespace, saved settings, events and commands.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The files:
--   Chat.lua      hides channel messages that carry one of your words
--   Groups.lua    hides group finder listings by playstyle (Carry Offered and the like)
--   Settings.lua  the settings window and the minimap button

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "Baleen"
ns.L, ns.AddLocale = Kit.NewLocale()
local L = ns.L
ns.DB_VERSION = 1
ns.MEDIA = "Interface\\AddOns\\Baleen\\media\\"
-- The painted prism (the kit's badge_BL): minimap button, TOC icon, the other addons' switcher.
ns.ICON = (Kit.BadgeIcon and Kit.BadgeIcon("Baleen")) or "Interface\\Icons\\Spell_Holy_Silence"

local PREFIX = "|cffffd100Baleen:|r "

-- A chat line with the prefix. Only typed commands answer in chat.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- An error, kept for /baleen help (no chat line on its own).
function ns.Fault(text)
	ns.lastError = tostring(text)
end

-- Words hidden until the player changes the list.
ns.STARTER_WORDS = { "wts", "carry", "carries", "selling", "boost", "boosting" }

local DEFAULTS = {
	chatOn = true, -- the chat filter's power button
	words = {}, -- [word] = true (filled with STARTER_WORDS on first login; "Reset page" puts them back)
	wordsSeeded = false,
	channels = {}, -- [kind] = true/false, missing = CHANNEL_DEFAULTS
	hideWords = true, -- hide messages with the words; off with showOnly off too = no chat filtering
	showOnly = false, -- true: the reverse filter, only messages with a showWords word stay (back to false at login)
	showWords = {}, -- [word] = true: the words the reverse filter looks for
	spaced = true, -- also catch "W T S", "w.t.s", "w-t-s"
	recruit = false, -- hide guild recruitment ads (a <Guild Name> tag, or two recruiting words)
	tradeOnly = false, -- in Trade, hide lines that do not look like trading (no link, price or trade word)
	caps = false, -- hide messages written all in capitals
	repeats = false, -- hide the same message from the same player again within 2 minutes
	groupsOn = true, -- the group finder filter's power button
	hideStyles = {}, -- [playstyle value] = true: hidden in the group finder
	hideSaleNotes = true, -- hide listings whose note sells something ("WTS tribute loot 75g")
	noteWords = false, -- hide listings whose note has one of the chat words
	hideIgnored = true, -- hide listings posted by players on the ignore list
	friendsFirst = true, -- listings with friends or guildmates go to the top
	zoneRange = -1, -- Zones.RANGES value: -1 any, 0 same zone, 1-3 zones away, 99 same continent
	hideRoles = {}, -- ["tank"|"healer"|"dps"] = true: players who only play hidden roles, groups that only need them
	hideClasses = {}, -- [class file name] = true: listings by this class hidden (a group's leader, or the player)
	minLevel = 0, -- listings below this level hidden (0 = any; a group's leader, or the player)
	maxLevel = 0, -- listings above this level hidden (0 = any)
	stylesSeeded = false,
	welcomed = false, -- the welcome card was shown (once per account)
	minimapHide = false,
	minimapSwap = false, -- true: left-click shows hidden messages, right-click opens settings
}
for _, w in ipairs(ns.STARTER_WORDS) do
	DEFAULTS.words[w] = true -- Fill only makes an empty table, so these come in through wordsSeeded and Reset page
end
ns.DEFAULTS = DEFAULTS

-- Which channels are filtered when the player has not said.
ns.CHANNEL_DEFAULTS = { trade = true, general = true, lfg = true, services = true, defense = false,
	other = false, say = false, yell = true }

local function Fill(db, defaults)
	for key, value in pairs(defaults) do
		if db[key] == nil or type(db[key]) ~= type(value) then
			db[key] = type(value) == "table" and {} or value
		end
	end
end

-- Loads the saved table. A table from an unknown format is set aside under `previous`.
-- Baleen's test builds were called ChatFilter: their settings come over as they are.
function ns.InitDB()
	if type(BaleenDB) ~= "table" and type(_G.ChatFilterDB) == "table" then
		BaleenDB = _G.ChatFilterDB
	end
	local db = type(BaleenDB) == "table" and BaleenDB or {}
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	Fill(db, DEFAULTS)
	BaleenDB = db
	ns.db = db
	return db
end

-- The first test build was called LFGFilter: bring its words and hidden playstyles over once.
local function TakeOldSettings(db)
	local old = _G.LFGFilterDB
	if type(old) ~= "table" or db.tookOld then
		return
	end
	db.tookOld = true
	if type(old.words) == "table" and not db.wordsSeeded then
		for w, on in pairs(old.words) do
			if type(w) == "string" and on then
				db.words[w] = true
			end
		end
		db.wordsSeeded = true
	end
	if type(old.hide) == "table" and not db.stylesSeeded then
		for v, on in pairs(old.hide) do
			if type(v) == "number" and on then
				db.hideStyles[v] = true
			end
		end
		db.stylesSeeded = true
	end
	if old.chatOn == false then
		db.chatOn = false
	end
end

ns.On = Kit.NewEvents(function(text)
	ns.Fault(text)
end)

ns.On("PLAYER_LOGIN", function()
	if Kit.IsBlocked() then
		return
	end
	local isNew = type(BaleenDB) ~= "table" and type(_G.ChatFilterDB) ~= "table" and type(_G.LFGFilterDB) ~= "table"
	local db = ns.InitDB()
	db.showOnly = false -- the reverse filter is for a search, so every login goes back to what hideWords says
	TakeOldSettings(db)
	if not db.wordsSeeded then
		for _, w in ipairs(ns.STARTER_WORDS) do
			db.words[w] = true
		end
		db.wordsSeeded = true
	end
	ns.Chat.Setup()
	ns.Groups.Setup()
	ns.Settings.Setup()
	ns.Welcome.Setup(isNew)
end)

-- ---------------------------------------------------------------- commands

function ns.Help()
	return {
		"/baleen  " .. L["open or close settings"],
		"/baleen hidden  " .. L["show the messages hidden since login"],
		"/baleen add <word>  |  /baleen remove <word>",
		"/baleen on  |  off  " .. L["turn the chat filter on or off"],
		"/baleen only [word]  " .. L["only show messages with a word, again to go back"],
		"/baleen welcome  " .. L["show the welcome card again"],
	}
end

local COMMANDS = {
	[""] = function()
		ns.Settings.Toggle()
	end,
	hidden = function()
		ns.Chat.ShowHidden()
	end,
	on = function()
		ns.db.chatOn = true
		if not ns.db.showOnly then
			ns.db.hideWords = true -- with both choices off, "on" would still filter nothing
		end
		ns.Print(L["Chat filter on."])
	end,
	off = function()
		ns.db.chatOn = false
		ns.Print(L["Chat filter off."])
	end,
	probe = function()
		if ns.Probe then
			local list = ns.Probe.Take("by hand") or {}
			ns.Print(("probe: %d tainted values saved (/reload to write them)"):format(#list))
		end
	end,
	welcome = function()
		ns.Welcome.Show()
	end,
	help = function()
		for _, line in ipairs(ns.Help()) do
			ns.Print(line)
		end
		if ns.lastError then
			ns.Print("|cff999999" .. ns.lastError .. "|r")
		end
	end,
}

SLASH_BALEEN1 = "/baleen"
SLASH_BALEEN2 = "/chatfilter"
SlashCmdList.BALEEN = function(input)
	if not ns.db then
		return
	end
	local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = (cmd or ""):lower()
	if cmd == "add" or cmd == "remove" then
		local word = ns.Chat.CleanWord(rest)
		if word == "" then
			ns.Print("/baleen " .. cmd .. " <word>")
			return
		end
		ns.db.words[word] = (cmd == "add") or nil
		if cmd == "add" then
			ns.db.hideWords = true
		end
		ns.Print((cmd == "add" and L["Hiding \"%s\"."] or L["No longer hiding \"%s\"."]):format(word))
		if ns.Settings.Refresh then
			ns.Settings.Refresh()
		end
		return
	end
	if cmd == "only" then
		local word = ns.Chat.CleanWord(rest)
		if word ~= "" then
			ns.db.showWords[word] = true
			ns.db.showOnly = true
		else
			ns.db.showOnly = not ns.db.showOnly
		end
		ns.Print(ns.db.showOnly and L["Only showing messages with your words. /baleen only to go back."]
			or ns.db.hideWords and L["Back to hiding messages with your words."] or L["Chat filter off."])
		if ns.Settings.Refresh then
			ns.Settings.Refresh()
		end
		return
	end
	local fn = COMMANDS[cmd] or COMMANDS.help
	fn()
end
