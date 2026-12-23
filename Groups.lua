-- Groups: hides group finder listings by playstyle ("Carry Offered" and the like), class and level, in the game's own
-- Looking For Group window. The window's result list is trimmed right after the game sorts it.
-- A Filter button sits in the Looking For Group window with its own checklist (the same choices as
-- the settings window's Group finder page). Only our own frames are drawn: Blizzard's shared dropdown
-- menu is never used, because opening it from addon code tainted the game's menus ("secret boolean"
-- errors in Menu.lua).

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Groups = {}
ns.Groups = Groups

local MAX_STYLE = 10 -- playstyle values looked for (the game's docs list 1-4)
Groups.hidden = 0

-- The game's name for a playstyle value, or nil.
function Groups.Label(style)
	if type(GetGeneralPlaystyleString) ~= "function" then
		return nil
	end
	local ok, label = pcall(GetGeneralPlaystyleString, style)
	if ok and type(label) == "string" and label ~= "" then
		return label
	end
	return nil
end

-- Every playstyle this client knows: { { value, label }, ... }, "none set" first.
function Groups.Styles()
	local list = { { value = 0, label = L["No playstyle set"] } }
	for v = 1, MAX_STYLE do
		local label = Groups.Label(v)
		if label then
			list[#list + 1] = { value = v, label = label }
		end
	end
	return list
end

function Groups.IsHidden(style)
	return ns.db.hideStyles[style or 0] == true
end

-- First time the labels can be read: hide carry listings, show the rest.
local function SeedCarry()
	local db = ns.db
	if db.stylesSeeded then
		return
	end
	local found = false
	for v = 1, MAX_STYLE do
		local label = Groups.Label(v)
		if label then
			found = true
			if label:lower():find("carry", 1, true) then
				db.hideStyles[v] = true
			end
		end
	end
	db.stylesSeeded = found
end

-- The classes a listing can show, in the game's order. Labels come from the game when it has them.
Groups.CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_NAMES = { WARRIOR = L["Warrior"], PALADIN = L["Paladin"], HUNTER = L["Hunter"], ROGUE = L["Rogue"],
	PRIEST = L["Priest"], SHAMAN = L["Shaman"], MAGE = L["Mage"], WARLOCK = L["Warlock"], DRUID = L["Druid"] }

-- A class's name in the player's language, in its class colour.
function Groups.ClassLabel(class)
	local names = _G.LOCALIZED_CLASS_NAMES_MALE
	local name = type(names) == "table" and type(names[class]) == "string" and names[class] or CLASS_NAMES[class]
	local colors = _G.RAID_CLASS_COLORS
	local c = type(colors) == "table" and colors[class]
	if type(c) == "table" and type(c.colorStr) == "string" then
		return "|c" .. c.colorStr .. name .. "|r"
	end
	return name
end

-- The highest level a character can reach (60 when the game does not say).
function Groups.MaxLevel()
	if type(GetMaxPlayerLevel) == "function" then
		local ok, level = pcall(GetMaxPlayerLevel)
		if ok and type(level) == "number" and level > 0 then
			return level
		end
	end
	return 60
end

-- Who a listing is about: the player for a solo listing, else the group's leader. { class, level } or nil.
local function Poster(id, info)
	local ok, who
	if info.numMembers == 1 and C_LFGList.GetSearchResultPlayerInfo then
		ok, who = pcall(C_LFGList.GetSearchResultPlayerInfo, id, 1)
	elseif C_LFGList.GetSearchResultLeaderInfo then
		ok, who = pcall(C_LFGList.GetSearchResultLeaderInfo, id)
	end
	if ok and type(who) == "table" then
		return who
	end
	return nil
end

-- True when the class and level filters hide this poster. Unknown class or level never hides.
function Groups.HidesPoster(who)
	if not who then
		return false
	end
	local db = ns.db
	local class, level = who.classFilename, who.level
	if type(class) == "string" and not Kit.IsSecret(class) and db.hideClasses[class] then
		return true
	end
	if type(level) == "number" and not Kit.IsSecret(level) then
		if (db.minLevel or 0) > 0 and level < db.minLevel then
			return true
		end
		if (db.maxLevel or 0) > 0 and level > db.maxLevel then
			return true
		end
	end
	return false
end

-- Words in a group note that mean the run is for sale.
local SALE_WORDS = {}
for w in ([[wts selling sell sells sale buyer buyers carry carries carrying boost boosting boosts tribute
	gdkp]]):gmatch("%S+") do
	SALE_WORDS[w] = true
end

-- True when a listing's note sells something: a sale word, or a price like "75g" or "45 gold".
function Groups.SaleNote(comment)
	if type(comment) ~= "string" or comment == "" or Kit.IsSecret(comment) then
		return false
	end
	local lower = comment:lower()
	if lower:find("%f[%w]%d+%s*g%f[%A]") or lower:find("%f[%w]%d+%s*gold") or lower:find("%f[%w]%d+%s*k%s*g") then
		return true
	end
	for w in pairs(SALE_WORDS) do
		if lower:find("%f[%w]" .. w .. "%f[%W]") then
			return true
		end
	end
	return false
end

-- The roles, in the game's order: key, label.
Groups.ROLES = { { "tank", L["Tank"] }, { "healer", L["Healer"] }, { "dps", L["Damage"] } }

-- True when the role filter hides this listing. A solo player shows only when they signed up for a
-- shown role; a group shows only when it has an open spot for a shown role (the game's own
-- TANK_REMAINING / HEALER_REMAINING / DAMAGER_REMAINING counts). Anything else is hidden.
function Groups.HidesRoles(id, info, who)
	local hide = ns.db.hideRoles
	local wants = {}
	if info.numMembers == 1 then
		local roles = who and who.lfgRoles
		if type(roles) ~= "table" then
			return true
		end
		wants.tank, wants.healer, wants.dps = roles.tank == true, roles.healer == true, roles.dps == true
	else
		local ok, counts = pcall(C_LFGList.GetSearchResultMemberCounts, id)
		if not ok or type(counts) ~= "table" then
			return false -- the game gave nothing to judge by
		end
		local function Open(remaining, have, need)
			if type(counts[remaining]) == "number" then
				return counts[remaining] > 0
			end
			return (counts[have] or 0) < need -- older counts without the _REMAINING fields: a 5-player group
		end
		wants.tank = Open("TANK_REMAINING", "TANK", 1)
		wants.healer = Open("HEALER_REMAINING", "HEALER", 1)
		wants.dps = Open("DAMAGER_REMAINING", "DAMAGER", 3)
	end
	for _, r in ipairs(Groups.ROLES) do
		if wants[r[1]] and not hide[r[1]] then
			return false
		end
	end
	return true
end

-- True when any filter needs the poster's own record (class, level, role, distance).
local function PosterFilterOn()
	local db = ns.db
	return next(db.hideClasses) ~= nil or (db.minLevel or 0) > 0 or (db.maxLevel or 0) > 0
		or next(db.hideRoles) ~= nil or (db.zoneRange or -1) >= 0
end

-- The words for a distance setting (Zones.RANGES value).
function Groups.RangeLabel(range)
	if range == 0 then
		return L["Same zone"]
	elseif range == 1 then
		return L["Up to 1 zone away"]
	elseif type(range) == "number" and range > 1 and range < 99 then
		return L["Up to %d zones away"]:format(range)
	elseif range == 99 then
		return L["Same continent"]
	end
	return L["Any distance"]
end

-- Moves the distance setting one step along Zones.RANGES.
function Groups.StepRange(delta)
	local list = ns.Zones.RANGES
	local at = 1
	for i, v in ipairs(list) do
		if v == ns.db.zoneRange then
			at = i
		end
	end
	at = math.max(1, math.min(#list, at + delta))
	ns.db.zoneRange = list[at]
end

-- True when the note carries one of the player's chat words.
function Groups.NoteHasWord(comment)
	if type(comment) ~= "string" or Kit.IsSecret(comment) or comment == "" then
		return false
	end
	return ns.Chat.Match(comment, ns.db.words, ns.db.spaced) ~= nil
end

-- True when the listing's leader (or the solo player) is on the ignore list.
function Groups.Ignored(info)
	local name = info.leaderName
	if type(name) ~= "string" or Kit.IsSecret(name) or name == "" or type(C_FriendList) ~= "table"
		or type(C_FriendList.IsIgnored) ~= "function" then
		return false
	end
	local ok, ignored = pcall(C_FriendList.IsIgnored, name)
	return ok and ignored == true
end

-- True when a friend or guildmate is in the listing.
local function Known(info)
	local n = 0
	for _, key in ipairs({ "numBNetFriends", "numCharFriends", "numGuildMates" }) do
		local v = info[key]
		if type(v) == "number" and not Kit.IsSecret(v) then
			n = n + v
		end
	end
	return n > 0
end

-- True when the listing goes: playstyle, notes, ignore list, then the poster's class, level,
-- role and distance.
local function Hides(id, info, posters, here)
	local db = ns.db
	if info.hasSelf then
		return false
	end
	if Groups.IsHidden(info.generalPlaystyle)
		or (db.hideSaleNotes ~= false and Groups.SaleNote(info.comment))
		or (db.noteWords and Groups.NoteHasWord(info.comment))
		or (db.hideIgnored ~= false and Groups.Ignored(info)) then
		return true
	end
	if not posters then
		return false
	end
	local who = Poster(id, info)
	return Groups.HidesPoster(who)
		or (next(db.hideRoles) ~= nil and Groups.HidesRoles(id, info, who))
		or (who ~= nil and ns.Zones.TooFar(who.areaName, db.zoneRange, here))
end

-- Drops hidden listings from the game's freshly sorted results table, then moves listings with
-- friends or guildmates up (after the player's own).
function Groups.Filter(results)
	Groups.hidden = 0
	local db = ns.db
	if not db or not db.groupsOn or type(results) ~= "table" then
		return
	end
	local posters = PosterFilterOn()
	local here = (db.zoneRange or -1) >= 0 and ns.Zones.Player() or nil
	local own, known, rest = {}, {}, {}
	for i = 1, #results do
		local id = results[i]
		local info = C_LFGList.GetSearchResultInfo(id)
		if type(info) ~= "table" then
			rest[#rest + 1] = id
		elseif Hides(id, info, posters, here) then
			Groups.hidden = Groups.hidden + 1
		elseif info.hasSelf then
			own[#own + 1] = id
		elseif db.friendsFirst ~= false and Known(info) then
			known[#known + 1] = id
		else
			rest[#rest + 1] = id
		end
	end
	local n = 0
	for _, list in ipairs({ own, known, rest }) do
		for _, id in ipairs(list) do
			n = n + 1
			results[n] = id
		end
	end
	for i = #results, n + 1, -1 do
		results[i] = nil
	end
end

-- ----------------------------------------------------------------- searching
-- Baleen never writes into the game's group finder (its dropdowns, its result list): addon writes
-- there tainted the game's own search after posting a group (ADDON_ACTION_BLOCKED on Search). Our
-- searches go straight to the game from the player's own click; the game shows the results itself.

-- The search the window shows: its own dropdowns when set, else the last one Baleen ran or saw.
function Groups.CurrentSearch()
	local cat = LFGBrowseFrame and LFGBrowseFrame.CategoryDropdown
	local act = LFGBrowseFrame and LFGBrowseFrame.ActivityDropdown
	local category = type(cat) == "table" and cat.GetValue and cat:GetValue() or 0
	if type(category) == "number" and category > 0 then
		local list = {}
		for i, id in ipairs(type(act) == "table" and type(act.selectedValues) == "table" and act.selectedValues or {}) do
			list[i] = id
		end
		return category, list
	end
	return Groups.lastCategory or ns.db.lastCategory or 0, Groups.lastActivities or ns.db.lastActivities or {}
end

-- Every activity in a category the player's level suits, like the game's own list. Built here from
-- the C API on purpose: the game's Lua helper keeps a settings cache, and filling that cache from
-- addon code tainted the game's own search after posting (ADDON_ACTION_BLOCKED on Search).
function Groups.Activities(category)
	local ok, all = pcall(C_LFGList.GetAvailableActivities, category)
	if not ok or type(all) ~= "table" then
		return {}
	end
	local anyLevel = type(GetCVarBool) == "function" and GetCVarBool("disableSuggestedLevelActivityFilter")
	local level = UnitLevel("player")
	local list = {}
	for _, id in ipairs(all) do
		local keep = true
		if not anyLevel and type(level) == "number" then
			local fine, info = pcall(C_LFGList.GetActivityInfoTable, id)
			if fine and type(info) == "table" then
				local low, high = info.minLevelSuggestion or 0, info.maxLevelSuggestion or 0
				keep = not ((low > 0 and low > level) or (high > 0 and high < level))
			end
		end
		if keep then
			list[#list + 1] = id
		end
	end
	return list
end

-- Sends a search to the game. Only from a click or key press (the game requires one).
function Groups.Search(category, activities)
	if type(category) ~= "number" or category <= 0 or not C_LFGList.Search then -- restricted-ok: existence check
		return
	end
	local ids = {}
	for i, id in ipairs(activities or {}) do
		ids[i] = id
	end
	if #ids == 0 then
		ids = Groups.Activities(category)
	end
	Groups.lastCategory, Groups.lastActivities = category, ids
	C_LFGList.Search(category, 0, 0, nil, false, nil, ids) -- restricted-ok: only called from a click
end

-- Applies a filter change: searches again from the player's click, so the list shows it.
function Groups.Refresh()
	if LFGBrowseFrame and LFGBrowseFrame:IsShown() then
		local category, activities = Groups.CurrentSearch()
		local ok, err = pcall(Groups.Search, category, activities)
		if not ok then
			ns.Fault(err)
		end
	end
end

-- Saves what the game's two dropdowns show, for Search again. Read only, and only from our own
-- event and the window closing: no hooks on the game's dropdowns.
function Groups.Remember()
	if ns.db.groupsOn == false then
		return
	end
	local cat = LFGBrowseFrame and LFGBrowseFrame.CategoryDropdown
	local act = LFGBrowseFrame and LFGBrowseFrame.ActivityDropdown
	local category = type(cat) == "table" and type(cat.GetValue) == "function" and cat:GetValue() or 0
	if type(category) ~= "number" or category <= 0 then
		return
	end
	local list = {}
	for i, id in ipairs(type(act) == "table" and type(act.selectedValues) == "table" and act.selectedValues or {}) do
		list[i] = id
	end
	ns.db.lastCategory, ns.db.lastActivities = category, list
end

-- The "Search again" button's tooltip text: the remembered dungeons.
function Groups.LastSearchText()
	local names = {}
	for _, id in ipairs(ns.db.lastActivities or {}) do
		local ok, info = pcall(C_LFGList.GetActivityInfoTable, id)
		local name = ok and type(info) == "table" and (info.fullName or info.shortName)
		if type(name) == "string" then
			names[#names + 1] = name
		end
	end
	return #names > 0 and table.concat(names, ", ") or nil
end

-- ----------------------------------------------------------------- the Filter button

local button, panel

-- The button's text: "Filter", or how many listings the last search hid.
local function ButtonText()
	if not button then
		return
	end
	local on = ns.db.groupsOn ~= false
	button.label:SetText((on and Groups.hidden > 0) and L["Filter (%d hidden)"]:format(Groups.hidden) or L["Filter"])
end

-- Puts every group finder filter back to showing everything.
function Groups.ShowAll()
	wipe(ns.db.hideStyles)
	wipe(ns.db.hideClasses)
	wipe(ns.db.hideRoles)
	ns.db.minLevel, ns.db.maxLevel = 0, 0
	ns.db.zoneRange = -1
	Groups.Changed()
end

-- A small number box for the panel's level row: empty means any level.
local function LevelBox(parent, key)
	local C = Kit.COLORS
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(40, 22)
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(3)
	box:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 12, "")
	box:SetTextColor(C.text[1], C.text[2], C.text[3])
	box:SetJustifyH("CENTER")
	Kit.Tex(box, C.row):SetAllPoints()
	Kit.Outline(box, C.border)
	local function Apply(quiet)
		local n = tonumber(box:GetText()) or 0
		n = math.max(0, math.min(n, Groups.MaxLevel()))
		if ns.db[key] ~= n then
			ns.db[key] = n
			Groups.Changed(quiet)
		end
	end
	box:SetScript("OnEnterPressed", function()
		Apply(false) -- the key press lets the new search through
		box:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function()
		box:ClearFocus()
	end)
	box:SetScript("OnEditFocusLost", function()
		Apply(true)
	end)
	function box.Paint()
		if not box:HasFocus() then
			local n = ns.db[key] or 0
			box:SetText(n > 0 and tostring(n) or "")
		end
	end
	return box
end

-- The checklist under the button: playstyles on the left, classes on the right, a level range under
-- them, Select all and Settings. A small X closes it, and so does a click anywhere outside it.
local function MakePanel()
	local C = Kit.COLORS
	panel = CreateFrame("Frame", nil, button)
	Groups.panel = panel -- for tests
	panel:SetFrameStrata("FULLSCREEN_DIALOG")
	panel:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
	panel:EnableMouse(true)
	Kit.Tex(panel, C.bg or { 0.06, 0.05, 0.1, 0.97 }):SetAllPoints()
	Kit.Outline(panel, C.border)
	panel.boxes = {}
	local close = CreateFrame("Button", nil, panel)
	close:SetSize(28, 28) -- the X stays small; the click area is the whole corner
	close:SetPoint("TOPRIGHT", 0, 0)
	local mark = close:CreateTexture(nil, "ARTWORK")
	mark:SetTexture(Kit.MEDIA .. "close")
	mark:SetSize(9, 9)
	mark:SetPoint("CENTER", 1, 1)
	mark:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	close:SetScript("OnEnter", function()
		mark:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	close:SetScript("OnLeave", function()
		mark:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	close:SetScript("OnClick", function()
		panel:Hide()
	end)
	panel.close = close -- for tests
	-- A click outside the panel (and outside the Filter button, which toggles it) closes it.
	local watcher = CreateFrame("Frame")
	watcher:SetScript("OnEvent", function()
		if panel:IsShown() and not panel:IsMouseOver() and not button:IsMouseOver() then
			panel:Hide()
		end
	end)
	panel:SetScript("OnShow", function()
		watcher:RegisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	panel:SetScript("OnHide", function()
		watcher:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	panel.watcher = watcher -- for tests
	local function Title(text, x)
		local fs = Kit.Text(panel, 12, C.gold)
		fs:SetPoint("TOPLEFT", x, -10)
		fs:SetText(text)
	end
	local function Box(x, y, label, get, set)
		local cb = Kit.Checkbox(panel, get, set)
		cb:SetPoint("TOPLEFT", x, y)
		local fs = Kit.Text(panel, 12, C.text)
		fs:SetPoint("LEFT", cb, "RIGHT", 8, 0)
		fs:SetText(label)
		panel.boxes[#panel.boxes + 1] = cb
	end
	Title(L["Playstyle"], 12)
	local y = -30
	for _, st in ipairs(Groups.Styles()) do
		local value = st.value
		Box(12, y, st.label, function()
			return not Groups.IsHidden(value)
		end, function(show)
			ns.db.hideStyles[value] = (not show) or nil
			Groups.Changed()
		end)
		y = y - 24
	end
	y = y - 8
	local roleTitle = Kit.Text(panel, 12, C.gold)
	roleTitle:SetPoint("TOPLEFT", 12, y)
	roleTitle:SetText(L["Role"])
	y = y - 20
	for _, r in ipairs(Groups.ROLES) do
		local key = r[1]
		Box(12, y, r[2], function()
			return not ns.db.hideRoles[key]
		end, function(show)
			ns.db.hideRoles[key] = (not show) or nil
			Groups.Changed()
		end)
		y = y - 24
	end
	local left = y
	Title(L["Class"], 210)
	y = -30
	for _, class in ipairs(Groups.CLASSES) do
		Box(210, y, Groups.ClassLabel(class), function()
			return not ns.db.hideClasses[class]
		end, function(show)
			ns.db.hideClasses[class] = (not show) or nil
			Groups.Changed()
		end)
		y = y - 24
	end
	y = math.min(y, left) - 6
	Box(12, y, L["Hide sales in group notes"], function()
		return ns.db.hideSaleNotes ~= false
	end, function(on)
		ns.db.hideSaleNotes = on and true or false
		Groups.Changed()
	end)
	y = y - 24
	Box(12, y, L["Hide notes with my chat words"], function()
		return ns.db.noteWords == true
	end, function(on)
		ns.db.noteWords = on and true or false
		Groups.Changed()
	end)
	y = y - 24
	Box(12, y, L["Hide players I ignore"], function()
		return ns.db.hideIgnored ~= false
	end, function(on)
		ns.db.hideIgnored = on and true or false
		Groups.Changed()
	end)
	y = y - 24
	Box(12, y, L["Friends and guild first"], function()
		return ns.db.friendsFirst ~= false
	end, function(on)
		ns.db.friendsFirst = on and true or false
		Groups.Changed()
	end)
	y = y - 32
	-- Distance: < Up to 2 zones away > (own buttons, no menus)
	local dist = Kit.Text(panel, 12, C.gold)
	dist:SetPoint("TOPLEFT", 12, y - 4)
	dist:SetText(L["Distance"])
	local range = Kit.Text(panel, 12, C.text)
	local function Step(text, delta)
		local b = Kit.FlatButton(panel, text, 24, function()
			Groups.StepRange(delta)
			range:SetText(Groups.RangeLabel(ns.db.zoneRange))
			Groups.Changed()
		end)
		b:SetHeight(22)
		return b
	end
	local back, forward = Step("<", -1), Step(">", 1)
	back:SetPoint("TOPLEFT", 70, y)
	range:SetPoint("LEFT", back, "RIGHT", 10, 0)
	range:SetWidth(150)
	forward:SetPoint("LEFT", range, "RIGHT", 10, 0)
	panel.range = range
	range:SetText(Groups.RangeLabel(ns.db.zoneRange))
	y = y - 34
	local level = Kit.Text(panel, 12, C.gold)
	level:SetPoint("TOPLEFT", 12, y - 4)
	level:SetText(L["Level"])
	panel.levels = { LevelBox(panel, "minLevel"), LevelBox(panel, "maxLevel") }
	panel.levels[1]:SetPoint("TOPLEFT", 70, y)
	local to = Kit.Text(panel, 12, C.dim)
	to:SetPoint("LEFT", panel.levels[1], "RIGHT", 8, 0)
	to:SetText(L["to"])
	panel.levels[2]:SetPoint("LEFT", to, "RIGHT", 8, 0)
	local hint = Kit.Text(panel, 11, C.dim)
	hint:SetPoint("LEFT", panel.levels[2], "RIGHT", 10, 0)
	hint:SetText(L["empty = any"])
	y = y - 34
	local all = Kit.FlatButton(panel, L["Select all"], 96, Groups.ShowAll)
	all:SetHeight(22)
	all:SetPoint("TOPLEFT", 12, y)
	local more = Kit.FlatButton(panel, L["Settings"], 96, function()
		panel:Hide()
		ns.Settings.Open("groups")
	end)
	more:SetHeight(22)
	more:SetPoint("LEFT", all, "RIGHT", 8, 0)
	panel:SetSize(380, -y + 34)
	panel:Hide()
end

-- Brings the checklist, the button and the settings window up to date, and the list too.
-- quiet: no new search (for changes that may not come from a click, like a slider drag or a box
-- losing focus; the game only allows a search inside a click or key press).
function Groups.Changed(quiet)
	if panel then
		for _, cb in ipairs(panel.boxes) do
			cb.Paint()
		end
		for _, box in ipairs(panel.levels) do
			box.Paint()
		end
		panel.range:SetText(Groups.RangeLabel(ns.db.zoneRange))
	end
	if not quiet then
		Groups.Refresh()
	end
	ButtonText()
	if Groups.ShowAgain then
		Groups.ShowAgain()
	end
	if ns.Settings.Refresh then
		ns.Settings.Refresh()
	end
end

local function TogglePanel()
	if not panel then
		MakePanel()
	end
	if panel:IsShown() then
		panel:Hide()
	else
		for _, cb in ipairs(panel.boxes) do
			cb.Paint()
		end
		for _, box in ipairs(panel.levels) do
			box.Paint()
		end
		panel:Show()
	end
end

-- The Filter button, inside the window under the activity dropdown (right edges lined up).
local function MakeButton()
	if button or not LFGBrowseFrame then
		return
	end
	button = Kit.FlatButton(LFGBrowseFrame, L["Filter"], 150, TogglePanel)
	Groups.filterButton = button -- for tests
	button:SetHeight(22)
	local anchor = LFGBrowseFrame.ActivityDropdown or _G.LFGBrowseFrameActivityDropdown
	if anchor then
		button:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
	else
		button:SetPoint("TOPRIGHT", LFGBrowseFrame, "TOPRIGHT", -60, -110)
	end
	-- Search again: the last category and dungeons, searched from this click.
	local again = Kit.FlatButton(LFGBrowseFrame, L["Search again"], 120, function()
		local ok, err = pcall(Groups.Search, ns.db.lastCategory, ns.db.lastActivities)
		if not ok then
			ns.Fault(err)
		end
	end)
	again:SetHeight(22)
	again:SetPoint("RIGHT", button, "LEFT", -8, 0)
	again:HookScript("OnEnter", function()
		GameTooltip:SetOwner(again, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Search again"])
		local names = Groups.LastSearchText()
		if names then
			GameTooltip:AddLine(names, 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	again:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	-- With group filtering off, Baleen steps out of the window: no Filter or Search again button
	-- (for players who filter with another addon).
	local function ShowAgain()
		local on = ns.db.groupsOn ~= false
		button:SetShown(on)
		again:SetShown(on and ns.db.rememberSearch ~= false and (ns.db.lastCategory or 0) > 0)
	end
	Groups.ShowAgain = ShowAgain
	LFGBrowseFrame:HookScript("OnShow", ShowAgain)
	LFGBrowseFrame:HookScript("OnHide", Groups.Remember)
	ShowAgain()
	button:HookScript("OnHide", function()
		if panel then
			panel:Hide()
		end
	end)
	ButtonText()
end
Groups.ButtonText = ButtonText

local hooked = false
local function Hook()
	SeedCarry()
	local ok, err = pcall(MakeButton)
	if not ok then
		ns.Fault(err)
	end
	if hooked or type(LFGBrowseUtil_SortSearchResults) ~= "function" then
		return
	end
	hooksecurefunc("LFGBrowseUtil_SortSearchResults", function(results)
		local fine, why = pcall(Groups.Filter, results)
		if not fine then
			ns.Fault(why)
		end
		ButtonText()
	end)
	hooked = true
end

function Groups.Setup()
	Hook()
	ns.On("LFG_LIST_SEARCH_RESULTS_RECEIVED", function()
		pcall(Groups.Remember)
		if Groups.ShowAgain then
			Groups.ShowAgain()
		end
	end)
	ns.On("ADDON_LOADED", function(_, name)
		if name == "Blizzard_GroupFinder_VanillaStyle" then
			Hook()
		end
	end)
end
