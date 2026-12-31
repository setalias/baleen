-- Baleen's settings window (the kit's) and its minimap button.
-- Pages: Chat (words, channels, hidden messages, minimap) and Group finder (playstyles).

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

local win

-- The part of media/banner.tga (1024x256) the art uses; cut by ForeverKit's tools/make-banner.py.
local BANNER_W, BANNER_H = 929, 256

-- ----------------------------------------------------------------- the word list

-- Every hidden word as a row with a Remove button. Kit rows and buttons, no Blizzard menus.
-- key: the db table of words ("words" hides, "showWords" is the reverse filter's).
-- enabled() (optional) greys the rows out while its mode is off.
local function WordList(page, key, enabled)
	local C = Kit.COLORS
	local rows, words = {}, {}
	local function Row(i)
		if rows[i] then
			return rows[i]
		end
		local r = CreateFrame("Frame", nil, page.content)
		r:SetHeight(26)
		Kit.Tex(r, C.row):SetAllPoints()
		r.word = Kit.Text(r, 13, C.text)
		r.word:SetPoint("LEFT", 12, 0)
		r.remove = Kit.FlatButton(r, L["Remove"], 76, function()
			if r.value then
				ns.db[key][r.value] = nil
				page.window:Refresh()
			end
		end)
		r.remove:SetHeight(20)
		r.remove:SetPoint("RIGHT", -6, 0)
		-- "Exact match" and "Contains" as plain words in the middle of the row: the one in use
		-- white, the other grey. A click picks one.
		local function Choice(text, value)
			local b = CreateFrame("Button", nil, r)
			b.fs = Kit.Text(b, 11, C.dim)
			b.fs:SetPoint("CENTER")
			b.fs:SetText(text)
			local w = b.fs:GetStringWidth()
			b:SetSize((type(w) == "number" and w or 60) + 12, 20)
			b:SetScript("OnClick", function()
				if r.value then
					ns.db[key][r.value] = value
					page.window:Refresh()
				end
			end)
			b:SetScript("OnEnter", function()
				if not b.on then
					b.fs:SetTextColor(0.85, 0.85, 0.85)
				end
			end)
			b:SetScript("OnLeave", function()
				b.Paint()
			end)
			function b.Paint()
				local c = b.on and { 1, 1, 1 } or C.dim
				b.fs:SetTextColor(c[1], c[2], c[3])
			end
			return b
		end
		r.exact = Choice(L["Exact match"], true)
		r.part = Choice(L["Contains"], "part")
		r.exact:SetPoint("RIGHT", r, "CENTER", -4, 0)
		r.part:SetPoint("LEFT", r, "CENTER", 4, 0)
		rows[i] = r
		return r
	end
	-- What "Reset page" compares: the words, in order.
	page.probes[#page.probes + 1] = function()
		local list = {}
		for w, how in pairs(ns.db[key]) do
			list[#list + 1] = w .. (how == "part" and "*" or "")
		end
		table.sort(list)
		return table.concat(list, " ")
	end
	page:Add({
		refresh = function()
			wipe(words)
			for w in pairs(ns.db[key]) do
				words[#words + 1] = w
			end
			table.sort(words)
			for i, w in ipairs(words) do
				local r = Row(i)
				r.value = w
				r.word:SetText(Kit.EscapeText(w))
				local part = ns.db[key][w] == "part"
				r.exact.on, r.part.on = not part, part
				r.exact.Paint()
				r.part.Paint()
				local active = not enabled or enabled()
				r:SetAlpha(active and 1 or 0.4)
				r.remove:SetEnabled(active)
				r.exact:SetEnabled(active)
				r.part:SetEnabled(active)
			end
			for i = #words + 1, #rows do
				rows[i]:Hide()
				rows[i].value = nil
			end
		end,
		collapse = function()
			for _, r in ipairs(rows) do
				r:Hide()
			end
		end,
		place = function(y)
			for i = 1, #words do
				local r = rows[i]
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 0, -y)
				r:SetPoint("TOPRIGHT", 0, -y)
				r:Show()
				y = y + 28
			end
			return y + 4
		end,
	})
end

-- A small gold note beside a row's control that fades away after a few seconds.
local function Toast(item, text)
	local r = item and item.frame
	if not r then
		return
	end
	local C = Kit.COLORS
	local t = rawget(r, "baleenToast")
	if not t then
		t = CreateFrame("Frame", nil, r)
		t:SetFrameLevel((r:GetFrameLevel() or 1) + 20)
		Kit.Tex(t, { 0.05, 0.05, 0.07, 0.95 }):SetAllPoints()
		Kit.Outline(t, { C.gold[1], C.gold[2], C.gold[3], 0.6 })
		t.fs = Kit.Text(t, 11, C.gold)
		t.fs:SetPoint("CENTER")
		r.baleenToast = t
	end
	t.fs:SetText(text)
	local w = t.fs:GetStringWidth()
	t:SetSize((type(w) == "number" and w or 220) + 20, 22)
	t:ClearAllPoints()
	if item.control then
		t:SetPoint("RIGHT", item.control, "LEFT", -12, 0)
	else
		t:SetPoint("RIGHT", r, "RIGHT", -200, 0)
	end
	t:SetAlpha(1)
	t:Show()
	local left = 3.5
	t:SetScript("OnUpdate", function(self, dt)
		left = left - (dt or 0)
		if left <= 0 then
			self:Hide()
			self:SetScript("OnUpdate", nil)
		elseif left < 0.6 then
			self:SetAlpha(left / 0.6)
		end
	end)
end
Settings.Toast = Toast -- for tests

-- Adding a word to one list turns its mode on (the other list greys out) and says so.
local function Switch(page, item, showOnly)
	local changed = (ns.db.showOnly == true) ~= showOnly or not (showOnly or ns.db.hideWords)
	ns.db.showOnly = showOnly
	if not showOnly then
		ns.db.hideWords = true
	end
	page.window:Refresh()
	if changed and showOnly and page.whatItem and C_Timer then
		-- The hide list folded away: bring the two choices into view above the show list.
		C_Timer.After(0.05, function()
			if page.whatItem.y then
				page:ScrollTo(page.whatItem.y)
			end
		end)
	end
	if changed then
		Toast(item, showOnly and L["Switched to showing only these words"] or L["Switched back to hiding your words"])
	end
end

-- ----------------------------------------------------------------- pages

local CHANNELS = {
	{ "trade", L["Trade"] },
	{ "general", L["General"] },
	{ "lfg", L["LookingForGroup"] },
	{ "services", L["Services"] },
	{ "defense", L["LocalDefense"] },
	{ "other", L["Other channels (custom and world)"] },
	{ "say", L["Say"] },
	{ "yell", L["Yell"] },
}

local function BuildChat(page)
	page:Section(L["Hidden messages"])
	local count = page:Text("", 12, Kit.COLORS.text)
	page:Add({
		refresh = function()
			count.fs:SetText(L["Hidden since you logged in: %d"]:format(ns.Chat.hiddenCount))
		end,
		place = function(y)
			return y
		end,
	})
	page:Buttons({ { L["Show hidden messages"], 190, function()
		ns.Chat.ShowHidden()
	end } })

	local function Hiding()
		return ns.db.hideWords == true and not ns.db.showOnly
	end
	local function Showing()
		return ns.db.showOnly == true
	end
	-- "Reset page" must see hideWords while show only covers it.
	page.probes[#page.probes + 1] = function()
		return ns.db.hideWords
	end
	-- One or neither can be on. Neither: chat is left alone.
	page.whatItem = page:Section(L["What to filter"])
	page:Check(L["Hide messages with these words"], L["The usual way: ads with your words go away."], Hiding, function(v)
		ns.db.hideWords = v and true or false
		ns.db.showOnly = false
		page.window:Refresh()
	end)
	page:Check(L["Only show messages with these words"], L["For a quick search. Your hide list stays as it is."],
		Showing, function(v)
			ns.db.showOnly = v and true or false
			if not v then
				ns.db.hideWords = false -- unticked means off, not back to hiding
			end
			page.window:Refresh()
		end)

	page:Section(L["Words to hide"], L["any case"])
	local paused = page:Text(L["Paused while only showing your words."], 12)
	local pausedPlace = paused.place
	paused.place = function(y, width)
		if ns.db.showOnly then
			paused.fs:Show()
			return pausedPlace(y, width)
		end
		paused.fs:Hide()
		return y
	end
	local hideFrom = #page.items + 1
	local hideEdit
	hideEdit = page:Edit(L["Add a word"], L["Type it and press Enter."], function()
		return ""
	end, function(text)
		local w = ns.Chat.CleanWord(text)
		if w ~= "" then
			ns.db.words[w] = true
			Switch(page, hideEdit, false)
		end
	end, 170, 40)
	WordList(page, "words", Hiding)
	page:Check(L["Catch spaced spellings"], L["Also hides \"W T S\", \"w.t.s\" and \"w-t-s\"."], function()
		return ns.db.spaced == true
	end, function(v)
		ns.db.spaced = v and true or false
	end)
	page:Check(L["Hide guild recruitment"], L["Ads with a <Guild Name> tag or two recruiting words."], function()
		return ns.db.recruit == true
	end, function(v)
		ns.db.recruit = v and true or false
	end, Hiding)
	page:Check(L["Trade talk only"], L["In Trade, hide chatter with no item link, price or trade word."], function()
		return ns.db.tradeOnly == true
	end, function(v)
		ns.db.tradeOnly = v and true or false
	end, Hiding)
	page:Check(L["Hide messages in all caps"], L["Shouting in capitals, like \"SELLING ALL BOOSTS\"."], function()
		return ns.db.caps == true
	end, function(v)
		ns.db.caps = v and true or false
	end, Hiding)
	page:Check(L["Hide repeated messages"], L["The same message from the same player again within 2 minutes."],
		function()
			return ns.db.repeats == true
		end, function(v)
			ns.db.repeats = v and true or false
		end, Hiding)

	-- While show only is on, everything under "Words to hide" folds away, so the two "What to
	-- filter" choices sit right above the show list.
	for i = hideFrom, #page.items do
		local it = page.items[i]
		local place = it.place
		it.place = function(y, width)
			if ns.db.showOnly then
				if it.collapse then
					it.collapse()
				elseif it.frame then
					it.frame:Hide()
				end
				return y
			end
			if it.frame then
				it.frame:Show()
			end
			return place(y, width)
		end
	end

	page:Section(L["Words to show"], L["only these get through"])
	local showEdit
	showEdit = page:Edit(L["Add a word"], L["Type it and press Enter."], function()
		return ""
	end, function(text)
		local w = ns.Chat.CleanWord(text)
		if w ~= "" then
			ns.db.showWords[w] = true
			Switch(page, showEdit, true)
		end
	end, 170, 40)
	WordList(page, "showWords", Showing)

	page:Section(L["Channels"], L["where Baleen filters"])
	local labels = {}
	for _, c in ipairs(CHANNELS) do
		local kind = c[1]
		labels[kind] = c[2]
		page:Check(c[2], nil, function()
			return ns.Chat.ChannelOn(kind)
		end, function(v)
			ns.db.channels[kind] = v and true or false
		end)
	end
	-- The channel numbers chat shows, and which row above each one follows.
	local seen = page:Text("", 12, Kit.COLORS.dim)
	page:Add({
		refresh = function()
			local list = {}
			for name, kind in pairs(ns.Chat.seen) do
				list[#list + 1] = ("%s  >  %s"):format(Kit.EscapeText(name), labels[kind] or kind)
			end
			table.sort(list)
			seen.fs:SetText(#list > 0 and (L["Your channels:"] .. "\n" .. table.concat(list, "\n")) or "")
		end,
		place = function(y)
			return y
		end,
	})

	page:Section(L["Minimap"])
	page:Check(L["Show the minimap button"], nil, function()
		return not ns.db.minimapHide
	end, function(v)
		ns.db.minimapHide = not v
		Settings.UpdateMinimap()
	end)
	page:Check(L["Swap the minimap button's clicks"], nil, function()
		return ns.db.minimapSwap == true
	end, function(v)
		ns.db.minimapSwap = v and true or false
	end)
end

local function BuildGroups(page)
	page:Section(L["Playstyle"])
	local status = page:Text("", 12, Kit.COLORS.text)
	page:Add({
		refresh = function()
			status.fs:SetText(L["Hidden in the last search: %d"]:format(ns.Groups.hidden))
		end,
		place = function(y)
			return y
		end,
	})
	for _, s in ipairs(ns.Groups.Styles()) do
		local value = s.value
		page:Check(s.label, nil, function()
			return not ns.Groups.IsHidden(value)
		end, function(v)
			ns.db.hideStyles[value] = (not v) or nil
			ns.Groups.Changed()
		end)
	end
	local saleNote = L["Groups that say Relaxed but sell loot or runs in their note (WTS, 75g)."]
	page:Check(L["Hide sales in group notes"], saleNote, function()
			return ns.db.hideSaleNotes ~= false
		end, function(v)
			ns.db.hideSaleNotes = v and true or false
			ns.Groups.Changed()
		end)
	page:Check(L["Hide notes with my chat words"], L["Groups whose note has a word from your Chat list."], function()
			return ns.db.noteWords == true
		end, function(v)
			ns.db.noteWords = v and true or false
			ns.Groups.Changed()
		end)
	page:Check(L["Hide players I ignore"], L["Listings by anyone on your ignore list."], function()
			return ns.db.hideIgnored ~= false
		end, function(v)
			ns.db.hideIgnored = v and true or false
			ns.Groups.Changed()
		end)
	page:Check(L["Friends and guild first"], L["Groups with a friend or guildmate go to the top."], function()
			return ns.db.friendsFirst ~= false
		end, function(v)
			ns.db.friendsFirst = v and true or false
			ns.Groups.Changed()
		end)
	page:Section(L["Distance"], L["where the player, or a group's leader, is now"])
	local ranges = ns.Zones.RANGES
	local far = L["Zones from where you stand. Players in a dungeon or a zone Baleen doesn't know stay."]
	page:Slider(L["How far away"], far,
		1, #ranges, 1, function()
			for i, v in ipairs(ranges) do
				if v == ns.db.zoneRange then
					return i
				end
			end
			return 1
		end, function(i)
			ns.db.zoneRange = ranges[i] or -1
			ns.Groups.Changed(true)
		end, function(i)
			return ns.Groups.RangeLabel(ranges[i])
		end)
	page:Section(L["Role"], L["players who play it, groups that need it"])
	for _, r in ipairs(ns.Groups.ROLES) do
		local key = r[1]
		page:Check(r[2], nil, function()
			return not ns.db.hideRoles[key]
		end, function(v)
			ns.db.hideRoles[key] = (not v) or nil
			ns.Groups.Changed()
		end)
	end
	page:Section(L["Class"], L["the player, or a group's leader"])
	for _, class in ipairs(ns.Groups.CLASSES) do
		page:Check(ns.Groups.ClassLabel(class), nil, function()
			return not ns.db.hideClasses[class]
		end, function(v)
			ns.db.hideClasses[class] = (not v) or nil
			ns.Groups.Changed()
		end)
	end
	page:Section(L["Level"], L["the player, or a group's leader"])
	local function Any(v)
		return v > 0 and tostring(v) or L["Any"]
	end
	page:Slider(L["Lowest level"], nil, 0, ns.Groups.MaxLevel(), 1, function()
		return ns.db.minLevel or 0
	end, function(v)
		ns.db.minLevel = v
		ns.Groups.Changed(true)
	end, Any)
	page:Slider(L["Highest level"], nil, 0, ns.Groups.MaxLevel(), 1, function()
		return ns.db.maxLevel or 0
	end, function(v)
		ns.db.maxLevel = v
		ns.Groups.Changed(true)
	end, Any)
	page:Buttons({ { L["Select all"], 110, ns.Groups.ShowAll } })
end

local function Pages()
	return {
		{ group = "Baleen" }, -- the window's own heading, not shown
		{ key = "chat", icon = ns.MEDIA .. "page-chat",
		label = L["Chat"], subtitle = L["Hide channel messages with words you pick."], build = BuildChat,
			power = {
				name = L["Chat filtering"],
				get = function()
					return ns.db.chatOn ~= false
				end,
				set = function(on)
					ns.db.chatOn = on and true or false
				end,
			} },
		{ key = "groups", icon = ns.MEDIA .. "page-groups",
		label = L["Group finder"], subtitle = L["Hide listings by playstyle in Looking For Group."],
			build = BuildGroups,
			tick = function(page)
				page:Refresh()
			end,
			power = {
				name = L["Group filtering"],
				get = function()
					return ns.db.groupsOn ~= false
				end,
				set = function(on)
					ns.db.groupsOn = on and true or false
					ns.Groups.Changed()
				end,
			} },
	}
end

-- ----------------------------------------------------------------- the window

function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "BaleenSettings",
			boxes = true,
			db = function()
				return ns.db
			end,
			defaults = ns.DEFAULTS,
			onReset = function()
				ns.Groups.Changed()
			end,
			header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
				texHeight = 256 },
			pages = Pages(),
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "Baleen",
		})
		Settings.pages, Settings.window = win.pages, win -- for tests
	end
	return win
end

function Settings.Open(key)
	Settings.Window():Open(key)
end

function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

function Settings.Toggle()
	if Settings.IsShown() then
		win:Close()
	else
		Settings.Open()
	end
end

-- Reloads the open page (after a slash command changed something).
function Settings.Refresh()
	if win and win:IsShown() then
		win:Refresh()
	end
end

-- ----------------------------------------------------------------- minimap button

local function FillTooltip(tooltip)
	tooltip:AddLine("Baleen")
	tooltip:AddLine(L["Hidden since you logged in: %d"]:format(ns.Chat.hiddenCount), 1, 1, 1)
	if ns.db.showOnly then
		tooltip:AddLine(L["Only showing messages with your words."], 1, 0.82, 0)
	end
	local swap = ns.db.minimapSwap == true
	tooltip:AddLine(swap and L["Left-click: hidden messages"] or L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(swap and L["Right-click: settings"] or L["Right-click: hidden messages"], 0.7, 0.7, 0.7)
end

function Settings.Click(button)
	if (button == "RightButton") ~= (ns.db.minimapSwap == true) then
		ns.Chat.ShowHidden()
	else
		Settings.Toggle()
	end
end

function Settings.UpdateMinimap()
	if Settings.minimap then
		Settings.minimap:Update()
	end
end

function Settings.Setup()
	Kit.RegisterSuite({ key = "Baleen", title = "Baleen", icon = ns.ICON, badge = "BL",
		open = function()
			Settings.Open()
		end, window = function()
			return Settings.Window()
		end })
	Settings.minimap = Kit.NewMinimapButton({
		name = "Baleen",
		icon = ns.ICON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
