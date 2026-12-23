-- Probe (test builds only, never packaged): when the game's listing reacts to a post, records which
-- of the group finder's values are marked as tainted, and by whom, into BaleenDB.probe. Read from
-- the SavedVariables file after a /reload. /baleen probe records one by hand.

local _, ns = ...

local Probe = {}
ns.Probe = Probe

local function Check(list, label, t, key)
	if type(t) ~= "table" or type(issecurevariable) ~= "function" then
		return
	end
	local ok, secure, by = pcall(issecurevariable, t, key)
	if ok and not secure then
		list[#list + 1] = label .. "." .. tostring(key) .. " by " .. tostring(by)
	end
end

local function Scan(list, label, t, depth)
	if type(t) ~= "table" or type(issecurevariable) ~= "function" then
		return
	end
	for k, v in pairs(t) do
		if type(k) == "string" or type(k) == "number" then
			Check(list, label, t, k)
			if depth > 0 and type(v) == "table" and type(k) == "string" and not k:find("^_") then
				Scan(list, label .. "." .. k, v, depth - 1)
			end
		end
	end
end

function Probe.Take(why)
	local list = {}
	local B, L = _G.LFGBrowseFrame, _G.LFGListingFrame
	Scan(list, "LFGBrowseFrame", B, 1)
	Scan(list, "LFGListingFrame", L, 1)
	Scan(list, "CVarCallbackRegistry", _G.CVarCallbackRegistry, 1)
	Scan(list, "C_LFGList", _G.C_LFGList, 0)
	if type(issecurevariable) == "function" then
		for k in pairs(_G) do
			if type(k) == "string" then
				local ok, secure, by = pcall(issecurevariable, k)
				if ok and not secure and by == "Baleen" then
					list[#list + 1] = "_G." .. k
				end
			end
		end
	end
	local db = ns.db
	if not db then
		return
	end
	db.probe = type(db.probe) == "table" and db.probe or {}
	table.insert(db.probe, 1, { why = why, at = time and time() or 0, tainted = list })
	while #db.probe > 10 do
		table.remove(db.probe)
	end
	return list
end

ns.On("LFG_LIST_ACTIVE_ENTRY_UPDATE", function()
	pcall(Probe.Take, "listing updated")
end)
