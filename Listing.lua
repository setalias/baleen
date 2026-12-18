-- Listing: the group finder's "list my group" tab remembers what was posted last (dungeons,
-- playstyle, voice chat, roles, new-player friendly, and the "more about your group" note) and
-- fills it in again when the tab opens. Saved when the player posts; filled only when no listing
-- is active and nothing has been picked yet, so it never overwrites what the player is doing.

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

-- Fills the tab from the last posting.
function Listing.Fill()
	local frame, saved = F(), ns.db.lastListing
	if not ns.db.rememberListing or type(saved) ~= "table" or not saved.category then
		return
	end
	local picked = frame.IsAnyActivitySelected and frame:IsAnyActivitySelected()
	if C_LFGList.HasActiveEntryInfo() or frame.dirty or picked then
		return
	end
	local view = frame.ActivityView
	frame:SetCategorySelection(saved.category)
	for _, id in ipairs(saved.activities or {}) do
		frame:SetActivity(id, true, false, true)
	end
	if view then
		if saved.playstyle and type(LFGListingActivityView_OnPlayStyleSelectedInternal) == "function" then
			LFGListingActivityView_OnPlayStyleSelectedInternal(view, saved.playstyle)
			if view.PlayStyleDropdown and view.PlayStyleDropdown.GenerateMenu then
				view.PlayStyleDropdown:GenerateMenu()
			end
		end
		if saved.voiceMode ~= nil and view.VoiceChatDropdown then
			frame.voiceMode = saved.voiceMode
			if view.VoiceChatDropdown.GenerateMenu then
				view.VoiceChatDropdown:GenerateMenu()
			end
		end
		if ns.db.rememberNote and saved.comment and saved.comment ~= "" and view.Comment and view.Comment.EditBox then
			view.Comment.EditBox:SetText(saved.comment)
		end
		if type(LFGListingActivityView_UpdateActivities) == "function" then
			LFGListingActivityView_UpdateActivities(view)
		end
	end
	local roles = frame.SoloRoleButtons
	if roles and (saved.tank or saved.healer or saved.dps) then
		for key, button in pairs({ tank = roles.Tank, healer = roles.Healer, dps = roles.DPS }) do
			if button and button.CheckButton then
				button.CheckButton:SetChecked(saved[key] and true or false)
			end
		end
	end
	if frame.NewPlayerFriendlyButton and frame.NewPlayerFriendlyButton.CheckButton then
		frame.NewPlayerFriendlyButton.CheckButton:SetChecked(saved.newPlayerFriendly and true or false)
	end
	frame:SetDirty(true)
	frame:UpdatePostButtonEnableState()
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
	frame:HookScript("OnShow", function()
		local ok, err = pcall(Listing.Fill)
		if not ok then
			ns.Fault(err)
		end
	end)
end


function Listing.Setup()
	Hook()
	ns.On("ADDON_LOADED", function(_, name)
		if name == "Blizzard_GroupFinder_VanillaStyle" then
			Hook()
		end
	end)
end
