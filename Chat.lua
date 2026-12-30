-- Chat: hides channel messages that carry one of the player's words (whole words or parts of words, any case).
-- Uses the game's own chat message filters, so nothing is drawn or replaced. Text the game keeps
-- secret (some instance and combat chat) cannot be read, and is shown as normal.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Chat = {}
ns.Chat = Chat

local LOG_MAX = 200 -- hidden messages kept for "Show hidden messages" (this session only, never saved)
local REPEAT_SECONDS = 120

Chat.log = {} -- { { time, channel, author, text, why }, ... } oldest first
Chat.hiddenCount = 0
Chat.seen = {} -- [channel as chat shows it, "4. World"] = kind: the channels heard this session

local decided = {} -- [lineID] = true/false: one answer per message, though every chat tab asks
local decidedOrder = {}
local lastSeen = {} -- [author .. "\n" .. text] = time it was last shown

-- A word as the list keeps it: trimmed, lower case.
function Chat.CleanWord(word)
	return (tostring(word or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower())
end

local function Escape(c)
	return (c:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

local GAP = "[%s%.%-_%*/|]*" -- what spammers put between letters: "w t s", "w.t.s", "w-t-s"

-- The pattern for a word: whole word only, or anywhere inside a word with part; with spaced,
-- letters may be split by GAP.
function Chat.Pattern(word, spaced, part)
	local parts = {}
	for c in word:gmatch(".") do
		parts[#parts + 1] = Escape(c)
	end
	local body = table.concat(parts, spaced and GAP or "")
	if part then
		return body
	end
	return "%f[%w]" .. body .. "%f[%W]"
end

-- The first word of the list found in text, or nil. A list value of "part" matches inside
-- longer words too ("lockpick" in "lockpicking"); any other true value means the exact word.
function Chat.Match(text, words, spaced)
	local lower = text:lower()
	for word, how in pairs(words) do
		if how and word ~= "" and lower:find(Chat.Pattern(word, spaced, how == "part")) then
			return word
		end
	end
	return nil
end

-- Which kind of channel a message came from ("trade", "general", ... "other").
function Chat.Kind(event, channelName)
	if event == "CHAT_MSG_SAY" then
		return "say"
	elseif event == "CHAT_MSG_YELL" then
		return "yell"
	end
	local name = type(channelName) == "string" and channelName:lower() or ""
	name = name:gsub("^%d+%.%s*", "")
	if name:find("^trade") then
		return "trade"
	elseif name:find("^general") then
		return "general"
	elseif name:find("^lookingforgroup") or name:find("^looking for group") then
		return "lfg"
	elseif name:find("^services") then
		return "services"
	elseif name:find("^localdefense") or name:find("^local defense") then
		return "defense"
	end
	return "other"
end

-- True when the player filters this kind of channel.
function Chat.ChannelOn(kind)
	local v = ns.db.channels[kind]
	if v == nil then
		return ns.CHANNEL_DEFAULTS[kind] == true
	end
	return v == true
end

local function Remember(lineID, hide)
	if lineID == nil then
		return
	end
	decided[lineID] = hide
	decidedOrder[#decidedOrder + 1] = lineID
	if #decidedOrder > 400 then
		decided[table.remove(decidedOrder, 1)] = nil
	end
end

local function Log(kind, author, text, why)
	Chat.hiddenCount = Chat.hiddenCount + 1
	local log = Chat.log
	log[#log + 1] = { time = time(), channel = kind, author = author, text = text, why = why }
	if #log > LOG_MAX then
		table.remove(log, 1)
	end
end

-- Words that mark a Trade line as trading, matched as whole words.
local TRADE_WORDS = {}
for w in ([[wtb wts wtt lfw lf lfm pst tip tips mat mats sell selling sells buy buying buys craft crafting crafter
	crafts enchant enchants enchanting enchanter enchanted chant chants alchemy alch transmute transmutes
	blacksmith blacksmithing bs tailor tailoring lw leatherworking engineer engineering eng jc boe bop recipe
	recipes pattern patterns plans formula schematic cd cooldown price prices cheap offer offers cod each ea
	per stack stacks gold portal portals port ports summon summons summoning lockbox lockboxes lockpick
	lockpicking open opening service services trade trading]]):gmatch("%S+") do
	TRADE_WORDS[w] = true
end

-- True when a Trade line looks like trading: a link (item, recipe, profession), a price ("10g",
-- "5 s", "2k"), or a trade word. Everything else is chatter for "Trade talk only".
function Chat.LooksLikeTrade(text)
	if text:find("|H") then
		return true
	end
	local lower = text:lower()
	if lower:find("%f[%w]%d+%s*[gsck]%f[%A]") or lower:find("%f[%w]%d+%s*gold") then
		return true
	end
	if Chat.Match(lower, TRADE_WORDS, false) then
		return true
	end
	return false
end

-- Words of guild recruitment ads. One alone is normal chat; two make an ad.
local RECRUIT_WORDS = {}
for w in ([[recruit recruits recruiting recruitment guild guilds core progression prog premade premades
	member members roster apply applications discord social casual hardcore raiders join joining invite invites
	trial probationary]]):gmatch("%S+") do
	RECRUIT_WORDS[w] = true
end
local RECRUIT_PHRASES = { "raid team", "raid teams", "pvp team", "looking for", "all classes", "new and returning",
	"guild tab", "guild bank", "guild perks" }

-- True when a line is a guild recruitment ad: a guild tag like <Seal Team Six>, or two recruiting
-- words or phrases.
function Chat.IsRecruitment(text)
	local plain = text:gsub("|H.-|h.-|h", "")
	if plain:find("<%a[%w%s'%-]+>") then
		return true
	end
	local lower = plain:lower()
	local found = 0
	for w in pairs(RECRUIT_WORDS) do
		if lower:find("%f[%w]" .. w .. "%f[%W]") then
			found = found + 1
		end
	end
	for _, phrase in ipairs(RECRUIT_PHRASES) do
		if lower:find(phrase, 1, true) then
			found = found + 1
		end
	end
	return found >= 2
end

-- True when a message shouts: at least 8 letters and none of them lower case. Links, colour codes
-- and textures are left out first, so "LFM [Onyxia's Lair]" still counts as capitals.
function Chat.AllCaps(text)
	local plain = text:gsub("|H.-|h.-|h", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
	local _, upper = plain:gsub("%u", "")
	if upper < 8 then
		return false
	end
	return not plain:find("%l")
end

-- The decision for one message: true hides it. Pure, for the tests.
function Chat.Decide(event, text, author, channelName, now)
	local db = ns.db
	if not db or not db.chatOn then
		return false
	end
	if Kit.IsSecret(text) or Kit.IsSecret(author) or Kit.IsSecret(channelName) then
		return false
	end
	if type(text) ~= "string" then
		return false
	end
	local kind = Chat.Kind(event, channelName)
	if not Chat.ChannelOn(kind) then
		return false
	end
	if db.showOnly then
		-- The reverse filter: keep only messages with a word the player looks for. Not logged.
		return not Chat.Match(text, db.showWords, db.spaced), kind, nil, true
	end
	if not db.hideWords then
		return false -- both choices under "What to filter" are off
	end
	local word = Chat.Match(text, db.words, db.spaced)
	if word then
		return true, kind, word
	end
	if db.recruit and Chat.IsRecruitment(text) then
		return true, kind, L["guild recruitment"]
	end
	if db.tradeOnly and kind == "trade" and not Chat.LooksLikeTrade(text) then
		return true, kind, L["not trade talk"]
	end
	if db.caps and Chat.AllCaps(text) then
		return true, kind, L["all caps"]
	end
	if db.repeats and type(author) == "string" then
		-- Same words, any spacing, case or link colours: "wts [X] 60g" and "wts [X]60g" are one ad.
		local key = author .. "\n" .. text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", "")
			:gsub("|h", ""):gsub("%s+", ""):lower()
		local seen = lastSeen[key]
		lastSeen[key] = now
		if seen and now - seen < REPEAT_SECONDS then
			return true, kind, L["repeat"]
		end
	end
	return false
end

-- The chat filter: (frame, event, text, author, language, channelString, target, flags,
-- zoneChannelID, channelIndex, channelBaseName, languageID, lineID, ...). True hides.
local function Filter(_, event, text, author, _, channelString, _, _, _, _, channelBaseName, _, lineID)
	if Kit.IsSecret(lineID) then
		lineID = nil
	end
	if lineID ~= nil and decided[lineID] ~= nil then
		return decided[lineID]
	end
	local channelName = channelBaseName
	if type(channelName) ~= "string" or channelName == "" then
		channelName = channelString
	end
	if event == "CHAT_MSG_CHANNEL" and type(channelString) == "string" and not Kit.IsSecret(channelString)
		and not Chat.seen[channelString] then
		Chat.seen[channelString] = Chat.Kind(event, channelName)
	end
	local ok, hide, kind, why, quiet = pcall(Chat.Decide, event, text, author, channelName, GetTime())
	hide = ok and hide or false
	if not ok then
		ns.Fault(hide)
	end
	Remember(lineID, hide)
	if hide and not quiet then
		Log(kind, author, text, why)
	end
	return hide
end

local EVENTS = { "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }

function Chat.Setup()
	local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
	if type(add) ~= "function" then
		ns.Fault("no chat filter API")
		return
	end
	for _, e in ipairs(EVENTS) do
		add(e, Filter)
	end
end

local NAMES = { trade = L["Trade"], general = L["General"], lfg = L["LookingForGroup"], services = L["Services"],
	defense = L["LocalDefense"], other = L["Other"], say = L["Say"], yell = L["Yell"] }

-- Every hidden message since login, newest first, in a copyable window.
function Chat.ShowHidden()
	local lines = {}
	for i = #Chat.log, 1, -1 do
		local e = Chat.log[i]
		lines[#lines + 1] = ("%s  [%s] %s: %s   (%s)"):format(date("%H:%M", e.time), NAMES[e.channel] or e.channel,
			tostring(e.author or "?"), e.text, tostring(e.why))
	end
	if #lines == 0 then
		lines[1] = L["Nothing hidden since you logged in."]
	end
	Chat.window = Chat.window or Kit.NewTextWindow("BaleenHidden")
	Chat.window:Show(L["Hidden messages"], table.concat(lines, "\n"))
end
