std = "lua51"
max_line_length = 120
exclude_files = { "tools/**", ".luacheckrc", "Libs/LibStub/**", "Libs/ForeverKit/**" }

-- Globals the addon defines.
globals = {
	"BaleenDB",
	"SLASH_BALEEN1",
	"SLASH_BALEEN2",
	"SlashCmdList",
}

-- Game API the addon reads.
read_globals = {
	"LibStub",
	"issecurevariable",
	"GetCVarBool",
	"UnitLevel",
	"C_FriendList",
	"C_Map",
	"GetRealZoneText",
	"C_Timer",
	"UISpecialFrames",
	"ChatFilterDB",
	"LFGFilterDB",
	"C_LFGList",
	"C_LFGListRoles",
	"GameTooltip",
	"ChatFrameUtil",
	"ChatFrame_AddMessageEventFilter",
	"CreateFrame",
	"DEFAULT_CHAT_FRAME",
	"GetGeneralPlaystyleString",
	"GetMaxPlayerLevel",
	"GetTime",
	"LFGBrowseFrame",
	"LFGBrowseFrameActivityDropdown",
	"LFGBrowseUtil_SortSearchResults",
	"LFGUtil_GetFilteredActivities",
	"LFGListingActivityView_OnPlayStyleSelectedInternal",
	"LFGListingActivityView_UpdateActivities",
	"LFGListingFrame",
	"UIParent",
	"date",
	"hooksecurefunc",
	"strtrim",
	"time",
	"wipe",
}

files["tests/**"] = { std = "+busted", globals = { "_G" }, read_globals = {} }
files["tests/**"].ignore = { "211", "212", "213" }
files["tests/**"].max_line_length = false
files["Locales/**"] = { max_line_length = false }
