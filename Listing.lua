-- Listing: the group finder's "list my group" tab remembers what was posted last (dungeons,
-- playstyle, voice chat, roles, new-player friendly) and a "Post again" button posts it again with
-- one click. The tab itself is never written to (that tainted the game's search after posting).

local _, ns = ...

local Listing = {}
ns.Listing = Listing

local function F()
	return _G.LFGListingFrame
end


-- What is on the tab right now, as plain values.
function Listing.Read(frame)
	local view = frame.ActivityView
	local ids = {}
	for id, on in pairs(frame.activities or {}) do
		if on and type(id) == "number" then
			ids[#ids + 1] = id
		end
	end
	table.sort(ids)
	local roles = frame.SoloRoleButtons
	local function Checked(button)
		return button and button.CheckButton and button.CheckButton:GetChecked() and true or false
	end
	local comment = view and view.Comment and view.Comment.EditBox and view.Comment.EditBox:GetText() or ""
	return {
		category = frame.categorySelection,
		activities = ids,
		playstyle = view and view.generalPlaystyle or nil,
		voiceMode = frame.voiceMode,
		newPlayerFriendly = frame.NewPlayerFriendlyButton and Checked(frame.NewPlayerFriendlyButton) or false,
		tank = Checked(roles and roles.Tank),
		healer = Checked(roles and roles.Healer),
		dps = Checked(roles and roles.DPS),
		comment = type(comment) == "string" and comment or "",
	}
end

-- Saves the tab when the player posts or updates a listing.
local function Save()
	local frame = F()
	if not frame then
		return
	end
	local saved = Listing.Read(frame)
	if #saved.activities > 0 and saved.category then
		ns.db.lastListing = saved
	end
end

-- The saved listing's dungeons as one line ("Deadmines, Wailing Caverns"), or nil.
function Listing.Names(saved)
	local names = {}
	for _, id in ipairs(saved.activities or {}) do
		local ok, info = pcall(C_LFGList.GetActivityInfoTable, id)
		local name = ok and type(info) == "table" and (info.fullName or info.shortName)
		if type(name) == "string" then
			names[#names + 1] = name
		end
	end
	return #names > 0 and table.concat(names, ", ") or nil
end

-- True when "Post again" has something to post and nothing is listed now.
function Listing.CanPost()
	local saved = ns.db.lastListing
	return ns.db.rememberListing ~= false and type(saved) == "table" and type(saved.activities) == "table"
		and #saved.activities > 0 and not C_LFGList.HasActiveEntryInfo()
end

-- Posts the last listing again, straight to the game, from the player's click. Nothing is written into
-- the game's listing tab: filling it from addon code tainted the game's own search after posting
-- (ADDON_ACTION_BLOCKED on Search). The game then shows the new listing and searches by itself.
function Listing.Post()
	local saved = ns.db.lastListing
	if not Listing.CanPost() then
		return
	end
	if (saved.tank or saved.healer or saved.dps) and _G.C_LFGListRoles and C_LFGListRoles.SetRoles then
		pcall(C_LFGListRoles.SetRoles, { tank = saved.tank, healer = saved.healer, dps = saved.dps })
	end
	C_LFGList.CreateListing({ -- restricted-ok: runs inside the player's click on Post again
		activityIDs = saved.activities,
		newPlayerFriendly = saved.newPlayerFriendly and true or false,
		generalPlaystyle = saved.playstyle,
		voiceMode = saved.voiceMode,
	})
end

local button

-- Shows "Post again" only when it can post.
function Listing.Update()
	if button then
		button:SetShown(Listing.CanPost())
	end
end

-- The Post again button, left of the game's Post button.
local function MakeButton(frame)
	local Kit = LibStub("ForeverKit-1")
	button = Kit.FlatButton(frame, ns.L["Post again"], 120, function()
		local ok, err = pcall(Listing.Post)
		if not ok then
			ns.Fault(err)
		end
	end)
	button:SetHeight(22)
	if type(frame.PostButton) == "table" then
		button:SetPoint("RIGHT", frame.PostButton, "LEFT", -8, 0)
	else
		button:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -120, 12)
	end
	button:HookScript("OnEnter", function()
		local saved = ns.db.lastListing
		GameTooltip:SetOwner(button, "ANCHOR_TOP")
		GameTooltip:AddLine(ns.L["Post again"])
		local names = type(saved) == "table" and Listing.Names(saved)
		if names then
			GameTooltip:AddLine(names, 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	button:HookScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	Listing.Update()
end

local hooked = false
local function Hook()
	local frame = F()
	if hooked or type(frame) ~= "table" or type(frame.CreateOrUpdateListing) ~= "function" then
		return
	end
	hooked = true
	hooksecurefunc(frame, "CreateOrUpdateListing", function()
		local ok, err = pcall(Save)
		if not ok then
			ns.Fault(err)
		end
	end)
	frame:HookScript("OnShow", Listing.Update)
	MakeButton(frame)
end


function Listing.Setup()
	Hook()
	ns.On("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
		Listing.Update()
	end)
	ns.On("ADDON_LOADED", function(_, name)
		if name == "Blizzard_GroupFinder_VanillaStyle" then
			Hook()
		end
	end)
end
