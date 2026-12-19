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

-- The roles, in the game's order: key, label.
Groups.ROLES = { { "tank", L["Tank"] }, { "healer", L["Healer"] }, { "dps", L["Damage"] } }

-- True when the role filter hides this listing. A solo player shows when they play any shown role; a
-- group shows when it still needs a shown role (no tank, no healer, fewer than 3 damage dealers).
-- Unknown roles never hide.
function Groups.HidesRoles(id, info, who)
	local hide = ns.db.hideRoles
	local wants = {}
	if info.numMembers == 1 then
		local roles = who and who.lfgRoles
		if type(roles) ~= "table" then
			return false
		end
		wants.tank, wants.healer, wants.dps = roles.tank, roles.healer, roles.dps
	else
		local ok, counts = pcall(C_LFGList.GetSearchResultMemberCounts, id)
		if not ok or type(counts) ~= "table" then
			return false
		end
		wants.tank = (counts.TANK or 0) == 0
		wants.healer = (counts.HEALER or 0) == 0
		wants.dps = (counts.DAMAGER or 0) < 3
	end
	if not (wants.tank or wants.healer or wants.dps) then
		return false -- a full group or no roles picked: nothing to judge by
	end
	for _, r in ipairs(Groups.ROLES) do
		if wants[r[1]] == true and not hide[r[1]] then
			return false
		end
	end
	return true
end

-- True when any class, level or role filter is set (skips the per-listing lookups otherwise).
local function PosterFilterOn()
	local db = ns.db
	return next(db.hideClasses) ~= nil or (db.minLevel or 0) > 0 or (db.maxLevel or 0) > 0
		or next(db.hideRoles) ~= nil
end

-- Drops hidden playstyles, classes and levels from the game's freshly sorted results table.
function Groups.Filter(results)
	Groups.hidden = 0
	local db = ns.db
	if not db or not db.groupsOn or type(results) ~= "table" then
		return
	end
	local posters = PosterFilterOn()
	for i = #results, 1, -1 do
		local id = results[i]
		local info = C_LFGList.GetSearchResultInfo(id)
		local hide = info and not info.hasSelf and Groups.IsHidden(info.generalPlaystyle)
		if info and not info.hasSelf and not hide and posters then
			local who = Poster(id, info)
			hide = Groups.HidesPoster(who) or (next(ns.db.hideRoles) ~= nil and Groups.HidesRoles(id, info, who))
		end
		if hide then
			table.remove(results, i)
			Groups.hidden = Groups.hidden + 1
		end
	end
end

-- Shows the last search again with the current filter (no new search is sent).
function Groups.Refresh()
	if LFGBrowseFrame and LFGBrowseFrame:IsShown() and LFGBrowseFrame.UpdateResultList then
		LFGBrowseFrame:UpdateResultList()
	end
end

-- ----------------------------------------------------------------- remembered search

local restoring = false

-- Saves what the player picks in the two dropdowns (not the game's own reset when the window closes).
local function WatchDropdowns()
	local cat, act = LFGBrowseFrame.CategoryDropdown, LFGBrowseFrame.ActivityDropdown
	if type(cat) ~= "table" or type(act) ~= "table" or Groups.watching then
		return
	end
	Groups.watching = true
	hooksecurefunc(cat, "SetValue", function(_, value)
		if not restoring and type(value) == "number" and value > 0 then
			ns.db.lastCategory = value
		end
	end)
	hooksecurefunc(act, "UpdateHeader", function(self)
		if restoring or not LFGBrowseFrame:IsShown() or type(self.selectedValues) ~= "table" then
			return
		end
		local list = {}
		for i, id in ipairs(self.selectedValues) do
			list[i] = id
		end
		ns.db.lastActivities = list
	end)
end

-- When the window opens: the last category and activities come back, and a search runs (this is
-- still the player's click or key press that opened the window).
function Groups.Restore()
	local db = ns.db
	local cat, act = LFGBrowseFrame.CategoryDropdown, LFGBrowseFrame.ActivityDropdown
	if not db.rememberSearch or type(cat) ~= "table" or type(act) ~= "table" or (db.lastCategory or 0) <= 0 then
		return
	end
	restoring = true
	local ok, err = pcall(function()
		if cat:GetValue() ~= db.lastCategory then
			cat:SetValue(db.lastCategory)
		end
		act:ValueReset()
		for _, id in ipairs(db.lastActivities) do
			act:ValueSetSelected(id, true)
		end
		act:SetEnabled(true)
	end)
	restoring = false
	if not ok then
		ns.Fault(err)
		return
	end
	if LFGBrowseFrame.searching ~= true and type(LFGBrowse_DoSearch) == "function" then
		LFGBrowse_DoSearch() -- restricted-ok: runs inside the click or key press that opened the window
	end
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
	local function Apply()
		local n = tonumber(box:GetText()) or 0
		n = math.max(0, math.min(n, Groups.MaxLevel()))
		ns.db[key] = n
		Groups.Changed()
	end
	box:SetScript("OnEnterPressed", function()
		box:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function()
		box:ClearFocus()
	end)
	box:SetScript("OnEditFocusLost", Apply)
	function box.Paint()
		if not box:HasFocus() then
			local n = ns.db[key] or 0
			box:SetText(n > 0 and tostring(n) or "")
		end
	end
	return box
end

-- The checklist under the button: playstyles on the left, classes on the right, a level range under
-- them, Show all and Settings.
local function MakePanel()
	local C = Kit.COLORS
	panel = CreateFrame("Frame", nil, button)
	panel:SetFrameStrata("FULLSCREEN_DIALOG")
	panel:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
	panel:EnableMouse(true)
	Kit.Tex(panel, C.bg or { 0.06, 0.05, 0.1, 0.97 }):SetAllPoints()
	Kit.Outline(panel, C.border)
	panel.boxes = {}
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
	local all = Kit.FlatButton(panel, L["Show all"], 96, Groups.ShowAll)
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
function Groups.Changed()
	if panel then
		for _, cb in ipairs(panel.boxes) do
			cb.Paint()
		end
		for _, box in ipairs(panel.levels) do
			box.Paint()
		end
	end
	Groups.Refresh()
	ButtonText()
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
	button:SetHeight(22)
	local anchor = LFGBrowseFrame.ActivityDropdown or _G.LFGBrowseFrameActivityDropdown
	if anchor then
		button:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
	else
		button:SetPoint("TOPRIGHT", LFGBrowseFrame, "TOPRIGHT", -60, -110)
	end
	WatchDropdowns()
	LFGBrowseFrame:HookScript("OnShow", function()
		local ok, err = pcall(Groups.Restore)
		if not ok then
			ns.Fault(err)
		end
	end)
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
	ns.On("ADDON_LOADED", function(_, name)
		if name == "Blizzard_GroupFinder_VanillaStyle" then
			Hook()
		end
	end)
end
