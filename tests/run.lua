-- Baleen tests. Run from the repository root:  lua5.1 tests/run.lua
package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, e, what)
	if a ~= e then error(("%s: expected %s, got %s"):format(what or "value", tostring(e), tostring(a)), 2) end
end
local function Chat(event, text, author, channel, lineID)
	local hide = false
	for _, fn in ipairs(Mock.chatFilters[event] or {}) do
		if fn({}, event, text, author or "Someone", "", channel or "2. Trade - City", "", "", 0, 2, channel or "Trade - City", 0, lineID) then hide = true end
	end
	return hide
end

test("starter words hide trade spam, keep normal lines", function()
	Mock.Login(Mock.DefaultState())
	eq(Chat("CHAT_MSG_CHANNEL", "WTS Strat carry 50g", nil, nil, 1), true, "wts")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM Strat need heals", nil, nil, 2), false, "normal")
	eq(Chat("CHAT_MSG_CHANNEL", "carrying on", nil, nil, 3), false, "part of a word")
	eq(Chat("CHAT_MSG_CHANNEL", "W T S boost", nil, nil, 4), true, "spaced")
	eq(Chat("CHAT_MSG_CHANNEL", "w.t.s gear", nil, nil, 5), true, "dotted")
end)

test("spaced spellings off: only the plain word", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.spaced = false
	ns.db.words = { wts = true }
	eq(Chat("CHAT_MSG_CHANNEL", "w t s", nil, nil, 1), false, "spaced")
	eq(Chat("CHAT_MSG_CHANNEL", "wts", nil, nil, 2), true, "plain")
end)

test("channels: LocalDefense off by default, Say off, Yell and Trade on", function()
	local ns = Mock.Login(Mock.DefaultState())
	eq(Chat("CHAT_MSG_CHANNEL", "wts", nil, "LocalDefense - Elwynn", 1), false, "defense")
	eq(Chat("CHAT_MSG_SAY", "wts", nil, "", 2), false, "say")
	eq(Chat("CHAT_MSG_YELL", "Selling Fiery 5g/Crusader 20g, my mats", nil, "", 5), true, "sales yell")
	ns.db.channels.trade = false
	eq(Chat("CHAT_MSG_CHANNEL", "wts", nil, nil, 3), false, "trade turned off")
	eq(ns.Chat.Kind("CHAT_MSG_CHANNEL", "4. LookingForGroup"), "lfg", "lfg kind")
end)

test("one message counted once though every tab asks", function()
	local ns = Mock.Login(Mock.DefaultState())
	Chat("CHAT_MSG_CHANNEL", "wts x", nil, nil, 9)
	Chat("CHAT_MSG_CHANNEL", "wts x", nil, nil, 9)
	eq(ns.Chat.hiddenCount, 1, "count")
end)

test("repeats hidden only when asked", function()
	local ns = Mock.Login(Mock.DefaultState())
	eq(Chat("CHAT_MSG_CHANNEL", "LFM DM", "Bob", nil, 1), false, "first")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM DM", "Bob", nil, 2), false, "repeat, off")
	ns.db.repeats = true
	eq(Chat("CHAT_MSG_CHANNEL", "LFM DM2", "Bob", nil, 3), false, "first")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM DM2", "Bob", nil, 4), true, "repeat, on")
end)

test("power off shows everything", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.chatOn = false
	eq(Chat("CHAT_MSG_CHANNEL", "wts", nil, nil, 1), false, "off")
end)

test("group finder: carry hidden by default, own listing kept", function()
	local s = Mock.DefaultState()
	s.results = { [10] = { generalPlaystyle = 4 }, [11] = { generalPlaystyle = 2 }, [12] = { generalPlaystyle = 4, hasSelf = true }, [13] = {} }
	local ns = Mock.Login(s)
	local r = { 10, 11, 12, 13 }
	LFGBrowseUtil_SortSearchResults(r) -- the game's sort, with our hook after it
	eq(table.concat(r, ","), "12,11,13", "results (own listing on top)")
	eq(ns.Groups.hidden, 1, "hidden")
	ns.db.groupsOn = false
	r = { 10, 11 }
	ns.Groups.Filter(r)
	eq(#r, 2, "off")
end)

test("settings from the LFGFilter test build come over", function()
	local s = Mock.DefaultState()
	s.oldDB = { words = { lfm = true }, hide = { [2] = true } }
	local ns = Mock.Login(s)
	eq(ns.db.words.lfm, true, "word")
	eq(ns.db.words.wts, nil, "old list replaces the starter words")
	eq(ns.db.hideStyles[2], true, "style")
	eq(ns.db.hideStyles[4], nil, "no carry seeding over the old choice")
end)

test("settings window builds every page", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.Settings.Open("chat")
	ns.Settings.Open("groups")
	assert(ns.Settings.pages, "pages")
	ns.Chat.ShowHidden()
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("welcome card: first login only, names the words, opens the Chat page", function()
	local state = Mock.DefaultState()
	state.savedDB = nil
	local ns = Mock.Login(state)
	eq(ns.db.welcomed, false, "not yet")
	Mock.RunTimers()
	eq(ns.db.welcomed, true, "shown after the delay")
	local card = _G.BaleenWelcome
	assert(card and card:IsShown(), "card shown")
	local words = ns.Welcome.WordsText()
	assert(words:find("wts, carry"), words)
	card.edit:GetScript("OnClick")(card.edit)
	eq(card:IsShown(), false, "card closed")
	eq(ns.Settings.window.current, "chat", "Chat page open")
	-- someone who had Baleen before the card existed never gets it on their own
	local old = Mock.DefaultState()
	old.savedDB = { version = ns.DB_VERSION, wordsSeeded = true, words = { wts = true } }
	local ns2 = Mock.Login(old)
	eq(ns2.db.welcomed, true, "existing player marked seen")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("adding a word to show turns show only on and says so; a hide word turns it back", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.Settings.Open("chat")
	local page = ns.Settings.window.pages.chat
	local edits, rowsOf = {}, {}
	for _, item in ipairs(page.items) do
		local c = item.control
		if c and type(c.GetScript) == "function" and c:GetScript("OnEnterPressed") then
			edits[#edits + 1] = c
			rowsOf[#rowsOf + 1] = item.frame
		end
	end
	eq(#edits, 2, "two word boxes")
	local function Type(box, text)
		box:SetText(text)
		box:GetScript("OnEnterPressed")(box)
	end
	Type(edits[2], "onyxia")
	eq(ns.db.showWords.onyxia, true, "show word added")
	eq(ns.db.showOnly, true, "switched to show only")
	eq(rowsOf[1]:IsShown(), false, "hide list folded away")
	ns.db.showOnly = false
	ns.Settings.window:Refresh()
	eq(rowsOf[1]:IsShown(), true, "hide list back")
	Type(edits[1], "gdkp")
	eq(ns.db.words.gdkp, true, "hide word added")
	eq(ns.db.showOnly, false, "back to hiding")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("zones: steps between zones, other continent, unknown", function()
	local ns = Mock.Login(Mock.DefaultState())
	local Z = ns.Zones
	eq(Z.Steps(1429, 1429), 0, "same")
	eq(Z.Steps(1429, 1436), 1, "Elwynn to Westfall")
	eq(Z.Steps(1436, 1434), 2, "Westfall to Stranglethorn")
	eq(Z.Steps(1429, 1411), math.huge, "other continent")
	eq(Z.Steps(1429, 9999), nil, "unknown")
	-- every neighbour link goes both ways
	for id, z in pairs(Z.MAP) do
		for _, n in ipairs(z[2]) do
			local back = false
			for _, m in ipairs(Z.MAP[n][2]) do
				back = back or m == id
			end
			assert(back, id .. " -> " .. n .. " has no way back")
		end
	end
end)

test("group finder: distance, ignore list, note words, friends first", function()
	local s = Mock.DefaultState()
	s.results = {
		[1] = { numMembers = 1, leaderName = "Near", leader = { areaName = "Westfall" } },
		[2] = { numMembers = 1, leaderName = "Far", leader = { areaName = "Stranglethorn Vale" } },
		[3] = { numMembers = 1, leaderName = "Nobody", leader = { areaName = "Deadmines" } },
		[4] = { numMembers = 2, leaderName = "Pal", numGuildMates = 1, leader = { areaName = "Durotar" } },
		[5] = { numMembers = 2, leaderName = "Rude", leader = {} },
		[6] = { numMembers = 2, leaderName = "Seller", comment = "chill run, no drama", leader = {} },
	}
	local ns = Mock.Login(s)
	local names = { [1429] = "Elwynn Forest", [1436] = "Westfall", [1434] = "Stranglethorn Vale", [1411] = "Durotar" }
	_G.C_Map = {
		GetMapInfo = function(id) return names[id] and { name = names[id] } end,
		GetBestMapForUnit = function() return 1429 end,
	}
	_G.C_FriendList = { IsIgnored = function(name) return name == "Rude" end }
	local r = { 1, 2, 3, 4, 5, 6 }
	ns.Groups.Filter(r)
	eq(table.concat(r, ","), "4,1,2,3,6", "ignored gone, guild first")
	ns.db.noteWords = true
	ns.db.words.drama = true
	ns.db.zoneRange = 1
	r = { 1, 2, 3, 4, 5, 6 }
	ns.Groups.Filter(r)
	eq(table.concat(r, ","), "1,3", "too far and other continent gone, unknown kept, note word gone")
	ns.db.zoneRange = 99
	r = { 1, 2, 3, 4 }
	ns.Groups.Filter(r)
	eq(table.concat(r, ","), "1,2,3", "same continent")
	eq(ns.Groups.RangeLabel(2), "Up to 2 zones away", "label")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("Reset page on Chat brings the starter words back, keeps added words", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.words.wts = nil
	ns.db.words.carry = nil
	ns.db.words.gdkp = true
	ns.Settings.Open("chat")
	local win = ns.Settings.window
	assert(win, "window")
	win:ResetPage()
	eq(ns.db.words.wts, true, "wts back")
	eq(ns.db.words.carry, true, "carry back")
	eq(ns.db.words.gdkp, true, "own word kept")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("all caps: off by default, hides shouting when on", function()
	local ns = Mock.Login(Mock.DefaultState())
	eq(Chat("CHAT_MSG_YELL", "CAN SOMEONE CALL ME A GOOD BOY, PLEASE", nil, "", 31), false, "off by default")
	ns.db.caps = true
	eq(Chat("CHAT_MSG_YELL", "CAN SOMEONE CALL ME A GOOD BOY, PLEASE", nil, "", 32), true, "shouting hidden")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM |cffffffff|Hitem:1|h[Onyxia's Lair]|h|r NEED HEALS", nil, nil, 33), true, "link ignored")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM BRD", nil, nil, 34), false, "too short to shout")
	eq(Chat("CHAT_MSG_CHANNEL", "LFM BRD need heals", nil, nil, 35), false, "mixed case kept")
	eq(Chat("CHAT_MSG_CHANNEL", "ok 123 !!!", nil, nil, 36), false, "no capitals")
end)

test("exact word or part of a word, per word", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.words.lockpick = true
	eq(Chat("CHAT_MSG_CHANNEL", "LF lockpicking", nil, nil, 41), false, "exact skips longer words")
	ns.db.words.lockpick = "part"
	eq(Chat("CHAT_MSG_CHANNEL", "LF lockpicking", nil, nil, 42), true, "part catches lockpicking")
	eq(Chat("CHAT_MSG_CHANNEL", "free lockpicks", nil, nil, 43), true, "part catches lockpicks")
	ns.Settings.Open("chat")
	ns.Settings.window:ResetPage()
	eq(ns.db.words.lockpick, "part", "own word kept as it is")
	ns.db.words.wts = "part"
	ns.Settings.window.undo = nil
	ns.Settings.window:ResetPage()
	eq(ns.db.words.wts, true, "starter word back to exact")
end)

test("trade talk only: keeps trading, hides chatter, Trade only", function()
	local ns = Mock.Login(Mock.DefaultState())
	eq(Chat("CHAT_MSG_CHANNEL", "scrub", nil, nil, 51), false, "off by default")
	ns.db.tradeOnly = true
	eq(Chat("CHAT_MSG_CHANNEL", "scrub", nil, nil, 52), true, "chatter hidden")
	eq(Chat("CHAT_MSG_CHANNEL", "thats true though", nil, nil, 53), true, "chatter hidden 2")
	eq(Chat("CHAT_MSG_CHANNEL", "my only mental illness is believing I'm Terry Bradshaw", nil, nil, 54), true, "long chatter")
	eq(Chat("CHAT_MSG_CHANNEL", "deth rolls 10g pst", nil, nil, 55), false, "price kept")
	eq(Chat("CHAT_MSG_CHANNEL", "|cffffd000|Htrade:1|h[Enchanting]|h|r LFW 65sp", nil, nil, 56), false, "link kept")
	eq(Chat("CHAT_MSG_CHANNEL", "anyone doing arcanite transmute?", nil, nil, 57), false, "trade word kept")
	eq(Chat("CHAT_MSG_CHANNEL", "need 2k gold for mount", nil, nil, 58), false, "2k kept")
	eq(Chat("CHAT_MSG_CHANNEL", "scrub", nil, "General - City", 59), false, "General untouched")
	eq(ns.Chat.log[#ns.Chat.log].why, "not trade talk", "logged with its reason")
end)

test("guild recruitment: tag or two words, off by default, beats trade talk", function()
	local ns = Mock.Login(Mock.DefaultState())
	local ad = "<Seal Team Six> Legendary OG PvP Guild: We're looking to recruit skilled players for premade teams. PST!"
	eq(Chat("CHAT_MSG_CHANNEL", ad, nil, nil, 61), false, "off by default")
	ns.db.recruit = true
	ns.db.tradeOnly = true
	eq(Chat("CHAT_MSG_CHANNEL", ad, nil, nil, 62), true, "tagged ad hidden")
	eq(ns.Chat.log[#ns.Chat.log].why, "guild recruitment", "reason")
	eq(Chat("CHAT_MSG_CHANNEL", "Casual guild recruiting all classes for MC", nil, nil, 63), true, "words ad hidden")
	eq(Chat("CHAT_MSG_CHANNEL", "anyone know a good guild? buying linen 1g", nil, nil, 64), false, "one word stays")
end)

test("group finder: class and level filters, unknown kept, Show all clears", function()
	local s = Mock.DefaultState()
	s.results = {
		[1] = { generalPlaystyle = 1, numMembers = 1, leader = { classFilename = "MAGE", level = 60 } },
		[2] = { generalPlaystyle = 1, numMembers = 3, leader = { classFilename = "PRIEST", level = 40 } },
		[3] = { generalPlaystyle = 1, numMembers = 2, leader = { classFilename = "WARRIOR", level = 58 } },
		[4] = { generalPlaystyle = 1, numMembers = 2 },
	}
	local ns = Mock.Login(s)
	ns.db.hideClasses.MAGE = true
	ns.db.minLevel = 50
	local results = { 1, 2, 3, 4 }
	ns.Groups.Filter(results)
	eq(#results, 2, "mage and level 40 hidden")
	eq(results[1], 3, "warrior 58 kept")
	eq(results[2], 4, "unknown kept")
	ns.db.maxLevel = 55
	results = { 1, 2, 3, 4 }
	ns.Groups.Filter(results)
	eq(#results, 1, "58 above 55 hidden")
	ns.Groups.ShowAll()
	results = { 1, 2, 3, 4 }
	ns.Groups.Filter(results)
	eq(#results, 4, "show all")
	ns.Settings.Open("groups")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("misses from Org: repeats with other spacing, guild ad without a tag, channels heard", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.repeats, ns.db.recruit = true, true
	ns.db.words.wts = nil
	local link = "|cffa335ee|Hitem:1|h[Kang the Decapitator]|h|r"
	eq(Chat("CHAT_MSG_CHANNEL", "wts " .. link .. " 60g", "Rakuri", nil, 71), false, "first shown")
	eq(Chat("CHAT_MSG_CHANNEL", "wts " .. link .. "60g", "Rakuri", nil, 72), true, "same ad, other spacing")
	local ad = "PrettyPinkPonies is a one man guild looking for a second man (or woman). I got one guild tab."
	eq(Chat("CHAT_MSG_CHANNEL", ad, "Ransyd", nil, 73), true, "guild ad without a tag")
	eq(ns.Chat.seen["2. Trade - City"], "trade", "channel heard")
end)

test("group finder: role filter, healers and groups with a healer spot open only", function()
	local s = Mock.DefaultState()
	s.results = {
		[1] = { generalPlaystyle = 1, numMembers = 1, leader = { lfgRoles = { dps = true } } },
		[2] = { generalPlaystyle = 1, numMembers = 1, leader = { lfgRoles = { tank = true, healer = true } } },
		[3] = { generalPlaystyle = 1, numMembers = 3, leader = {},
			counts = { TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 1 } },
		[4] = { generalPlaystyle = 1, numMembers = 4, leader = {},
			counts = { TANK_REMAINING = 1, HEALER_REMAINING = 0, DAMAGER_REMAINING = 0 } },
		[5] = { generalPlaystyle = 1, numMembers = 1, leader = {} },
		[6] = { generalPlaystyle = 1, numMembers = 5, leader = {},
			counts = { TANK_REMAINING = 0, HEALER_REMAINING = 0, DAMAGER_REMAINING = 0 } },
		[7] = { generalPlaystyle = 1, numMembers = 2, leader = {}, counts = { TANK = 1, HEALER = 0, DAMAGER = 1 } },
	}
	local ns = Mock.Login(s)
	ns.db.hideRoles.dps = true
	ns.db.hideRoles.tank = true -- looking for healers only
	local results = { 1, 2, 3, 4, 5, 6, 7 }
	ns.Groups.Filter(results)
	eq(table.concat(results, ","), "2,3,7", "healers and groups with a healer spot only")
end)

test("group finder: sale notes hidden whatever the playstyle", function()
	local s = Mock.DefaultState()
	s.results = {
		[1] = { generalPlaystyle = 2, numMembers = 2, comment = "WTS Tribute Chest Loot. 75g all weapons. 45 gold for all other items" },
		[2] = { generalPlaystyle = 2, numMembers = 2, comment = "chill run, need heals" },
		[3] = { generalPlaystyle = 2, numMembers = 2 },
	}
	local ns = Mock.Login(s)
	local results = { 1, 2, 3 }
	ns.Groups.Filter(results)
	eq(table.concat(results, ","), "2,3", "sale note hidden by default")
	ns.db.hideSaleNotes = false
	results = { 1, 2, 3 }
	ns.Groups.Filter(results)
	eq(#results, 3, "off shows it")
end)

test("Filter button in the group finder, in step with the settings", function()
	local s = Mock.DefaultState()
	s.results = { [10] = { generalPlaystyle = 4 }, [11] = { generalPlaystyle = 2 } }
	local ns = Mock.Login(s)
	_G.LFGBrowseFrame = CreateFrame("Frame", "LFGBrowseFrame")
	_G.LFGBrowseFrame.UpdateResultList = function() end
	Mock.Fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
	assert(not ns.lastError, tostring(ns.lastError))
	ns.db.hideStyles[2] = true
	ns.Groups.Changed()
	local r = { 10, 11 }
	LFGBrowseUtil_SortSearchResults(r)
	eq(#r, 0, "both hidden")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("ChatFilter test build settings come over", function()
	local s = Mock.DefaultState()
	s.cfDB = { version = 1, words = { lfm = true }, wordsSeeded = true }
	local ns = Mock.Login(s)
	eq(ns.db.words.lfm, true, "word")
	eq(ns.db.words.wts, nil, "no starter words over the old list")
end)

test("group finder: Baleen never searches or touches the dropdowns; power off hides the button", function()
	_G.LFGBrowseFrame = nil
	local ns = Mock.Login(Mock.DefaultState())
	local F = CreateFrame("Frame", "LFGBrowseFrame")
	_G.LFGBrowseFrame = F
	F.UpdateResultList = function() end
	local cat = { v = 0 }
	function cat:SetValue(v) self.v = v end
	function cat:GetValue() return self.v end
	local act = { selectedValues = {} }
	function act:UpdateHeader() end
	F.CategoryDropdown, F.ActivityDropdown = cat, act
	local setValue, updateHeader = cat.SetValue, act.UpdateHeader
	local searched = false
	_G.C_LFGList.Search = function() searched = true end -- restricted-ok: mock
	_G.LFGUtil_GetFilteredActivities = function() error("the game's helper must not be called") end
	Mock.Fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
	F:Show()
	local script = F:GetScript("OnShow")
	if script then script(F) end
	eq(rawget(cat, "SetValue"), setValue, "no hook on the game's dropdown")
	eq(rawget(act, "UpdateHeader"), updateHeader, "no hook on the game's dropdown")
	ns.db.hideStyles[2] = true
	ns.Groups.Changed()
	ns.Groups.ShowAll()
	Mock.Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	Mock.Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
	eq(searched, false, "never searched")
	eq(cat:GetValue(), 0, "dropdown untouched")
	local filterButton = ns.Groups.filterButton
	assert(filterButton, "Filter button made")
	filterButton:GetScript("OnClick")(filterButton)
	local panel = rawget(ns.Groups, "panel")
	assert(panel, "panel made")
	eq(panel:IsShown(), true, "panel open")
	panel.close:GetScript("OnClick")(panel.close)
	eq(panel:IsShown(), false, "X closes it")
	filterButton:GetScript("OnClick")(filterButton)
	panel.watcher:GetScript("OnEvent")(panel.watcher, "GLOBAL_MOUSE_DOWN")
	eq(panel:IsShown(), false, "a click outside closes it")
	ns.db.groupsOn = false
	ns.Groups.Changed()
	eq(filterButton:IsShown(), false, "group filtering off: no Filter button")
	ns.db.groupsOn = true
	ns.Groups.Changed()
	eq(filterButton:IsShown(), true, "back on")
	assert(not ns.lastError, tostring(ns.lastError))
end)

test("listing tab: Baleen never posts or adds anything there (posting from addon code taints the game's search)", function()
	local F = CreateFrame("Frame", "LFGListingFrame")
	function F:CreateOrUpdateListing() end
	_G.LFGListingFrame = F
	local created = false
	_G.C_LFGList.CreateListing = function() created = true end -- restricted-ok: test mock
	Mock.Login(Mock.DefaultState())
	Mock.Fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
	F:CreateOrUpdateListing()
	Mock.Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
	eq(created, false, "no listing created by the addon")
	eq(rawget(F, "Baleen"), nil, "nothing written on the frame")
end)
test("show only: keeps messages with a show word, hide list untouched, back to hiding at login", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.showWords.onyxia = true
	ns.db.showOnly = true
	eq(Chat("CHAT_MSG_CHANNEL", "LFM Onyxia need heals", nil, nil, 21), false, "match shows")
	eq(Chat("CHAT_MSG_CHANNEL", "anyone up for a chat", nil, nil, 22), true, "no match hidden")
	eq(Chat("CHAT_MSG_CHANNEL", "O N Y X I A tonight", nil, nil, 23), false, "spaced match")
	eq(ns.Chat.hiddenCount, 0, "reverse filter not logged")
	eq(ns.db.words.wts, true, "hide list kept")
	eq(Chat("CHAT_MSG_SAY", "anything", nil, "", 24), false, "say still off")
	ns.db.showOnly = false
	eq(Chat("CHAT_MSG_CHANNEL", "wts stuff", nil, nil, 25), true, "back to hiding")
	SlashCmdList.BALEEN("only mc")
	eq(ns.db.showOnly, true, "/baleen only word turns it on")
	eq(ns.db.showWords.mc, true, "word added")
	SlashCmdList.BALEEN("only")
	eq(ns.db.showOnly, false, "/baleen only again goes back")
end)

test("what to filter: both choices can be unticked, and then nothing is hidden", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	ns.db.recruit, ns.db.caps = true, true
	ns.Settings.Open("chat")
	local page = ns.Settings.window.pages.chat
	local checks = {}
	for _, item in ipairs(page.items) do
		if item.check then
			checks[#checks + 1] = item.check
		end
	end
	local hide, show = checks[1], checks[2]
	local function Click(c)
		c:GetScript("OnClick")(c)
	end
	local function State(h, s, what)
		eq(ns.db.hideWords == true and not ns.db.showOnly, h, what .. " (hide)")
		eq(ns.db.showOnly, s, what .. " (show)")
	end
	State(true, false, "start")
	Click(hide)
	State(false, false, "hide unticked")
	eq(Chat("CHAT_MSG_CHANNEL", "wts stuff", nil, nil, 901), false, "word passes")
	eq(Chat("CHAT_MSG_CHANNEL", "SELLING ALL BOOSTS", nil, nil, 902), false, "caps pass")
	Click(show)
	State(false, true, "show ticked")
	Click(show)
	State(false, false, "show unticked")
	Click(hide)
	State(true, false, "hide ticked")
	eq(Chat("CHAT_MSG_CHANNEL", "wts stuff", nil, nil, 903), true, "hidden again")
	Click(show)
	State(false, true, "show takes over")
	Click(show)
	State(false, false, "unticking show does not tick hide")
	SlashCmdList.BALEEN("on")
	State(true, false, "/baleen on")
	-- off stays off at the next login
	ns.db.hideWords = false
	state.savedDB = ns.db
	local ns2 = Mock.Login(state)
	eq(ns2.db.hideWords, false, "remembered")
	-- Reset page brings hiding back, also from show only
	ns2.Settings.Open("chat")
	ns2.db.showOnly = true
	ns2.Settings.window.pages.chat:ResetToDefaults()
	eq(ns2.db.hideWords, true, "reset: hide")
	eq(ns2.db.showOnly, false, "reset: show")
	assert(not ns.lastError, tostring(ns.lastError))
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
