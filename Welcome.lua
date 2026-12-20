-- Welcome: one small card a few seconds after a player's very first login with Baleen, out of
-- combat. Baleen starts hiding chat at once, so the card says which words it hides and opens the
-- Chat page to change them. Never shown again after that; /baleen welcome shows it.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Welcome = {}
ns.Welcome = Welcome

local DELAY = 6 -- seconds after login
local GOLD = "|cfff2c259"
local MARK_W, MARK_H = 109, 30 -- media/banner on the card (it uses 929x256 of 1024x256)
local PAD, LINE = 14, 17
local MAX_WORDS = 8 -- words named on the card; more read as "and N more"
local BG, WASH = { 0.045, 0.045, 0.06, 0.97 }, { 0.35, 0.3, 0.62 }

local card, fadeIn, fadeOut

-- A texture that is tint on the left and clear on the right.
local function Fade(parent, tint, alpha, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, 1)
	t:SetTexture(Kit.MEDIA .. "fade")
	t:SetVertexColor(tint[1], tint[2], tint[3], alpha)
	return t
end

-- An alpha animation on frame, or nil where the client has none.
local function Alpha(frame, from, to, seconds, smoothing, done)
	local group = frame.CreateAnimationGroup and frame:CreateAnimationGroup()
	if type(group) ~= "table" then
		return nil
	end
	local a = group:CreateAnimation("Alpha")
	a:SetFromAlpha(from)
	a:SetToAlpha(to)
	a:SetDuration(seconds)
	a:SetSmoothing(smoothing)
	group:SetScript("OnFinished", done)
	return group
end

local function Close()
	if fadeOut and card:IsShown() then
		fadeOut:Play()
	elseif card then
		card:Hide()
	end
end

-- The hidden words, starter words first in their own order, then the rest A to Z.
function Welcome.WordsText()
	local words, seen = {}, {}
	for _, w in ipairs(ns.STARTER_WORDS) do
		if ns.db.words[w] then
			words[#words + 1], seen[w] = w, true
		end
	end
	local rest = {}
	for w, on in pairs(ns.db.words) do
		if on and not seen[w] and type(w) == "string" then
			rest[#rest + 1] = w
		end
	end
	table.sort(rest)
	for _, w in ipairs(rest) do
		words[#words + 1] = w
	end
	if #words == 0 then
		return nil
	end
	local shown = {}
	for i = 1, math.min(#words, MAX_WORDS) do
		shown[i] = words[i]
	end
	local text = GOLD .. table.concat(shown, ", ") .. "|r"
	if #words > MAX_WORDS then
		text = L["%s and %d more"]:format(text, #words - MAX_WORDS)
	end
	return text
end

-- The card's lines, top to bottom.
function Welcome.Lines()
	local lines = {}
	local words = Welcome.WordsText()
	if words then
		lines[#lines + 1] = L["Baleen is already hiding chat messages with these words:"]
		lines[#lines + 1] = words
	else
		lines[#lines + 1] = L["Baleen hides chat messages with words you pick."]
	end
	lines[#lines + 1] = L["In the group finder it hides %scarry|r runs and sales in group notes."]:format(GOLD)
	lines[#lines + 1] = L["Add or remove words, or turn any of it off, in %ssettings|r."]:format(GOLD)
	return lines
end

-- Builds the card: the painted name on a soft wash with a gold left edge, a gold hairline that
-- fades out, the lines, and one gold button that opens the words. A small X or Escape closes it.
local function Build()
	local C = Kit.COLORS
	card = CreateFrame("Frame", "BaleenWelcome", UIParent)
	card:SetPoint("TOP", UIParent, "TOP", 0, -140)
	card:SetFrameStrata("DIALOG")
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", card.StartMoving)
	card:SetScript("OnDragStop", card.StopMovingOrSizing)
	if UISpecialFrames then
		table.insert(UISpecialFrames, "BaleenWelcome")
	end
	Kit.Tex(card, BG):SetAllPoints()
	Kit.Outline(card, { C.border[1], C.border[2], C.border[3], 0.6 })
	local wash = Fade(card, WASH, 0.22)
	wash:SetPoint("TOPLEFT", 1, -1)
	wash:SetPoint("BOTTOMLEFT", 1, 1)
	local edge = Kit.Tex(card, C.gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)

	local mark = card:CreateTexture(nil, "ARTWORK")
	mark:SetTexture(ns.MEDIA .. "banner")
	mark:SetTexCoord(0, 929 / 1024, 0, 1)
	mark:SetSize(MARK_W, MARK_H)
	mark:SetPoint("TOPLEFT", PAD - 4, -4)
	local headH = 4 + MARK_H + 3
	local rule = Fade(card, C.gold, 0.55, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", PAD, -headH)
	rule:SetPoint("TOPRIGHT", -PAD, -headH)

	local close = CreateFrame("Button", nil, card)
	close:SetSize(28, 28) -- the X stays small; the click area is the whole corner
	close:SetPoint("TOPRIGHT", 0, 0)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(8, 8)
	x:SetPoint("CENTER", 1, 1)
	x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	close:SetScript("OnEnter", function()
		x:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	close:SetScript("OnLeave", function()
		x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	close:SetScript("OnClick", Close)

	card.lines = {}
	for i = 1, 4 do
		local line = Kit.Text(card, 11, C.text)
		line:SetWordWrap(false)
		card.lines[i] = line
	end
	card.headH = headH

	card.edit = Kit.PrimaryButton(card, L["Edit words"], 110, function()
		card:Hide()
		ns.Settings.Open("chat")
	end)
	card.edit:SetHeight(22)
	card.edit:SetPoint("BOTTOMRIGHT", -PAD + 4, 8)

	fadeIn = Alpha(card, 0, 1, 0.4, "OUT", function()
		card:SetAlpha(1)
	end)
	fadeOut = Alpha(card, 1, 0, 0.3, "IN", function()
		card:Hide()
		card:SetAlpha(1)
	end)
	card:Hide()
end

-- Fills the lines (the words can change between shows) and sizes the card to the longest.
local function Fill()
	local y, widest = card.headH + 10, PAD + MARK_W + 120
	local lines = Welcome.Lines()
	for i, line in ipairs(card.lines) do
		local text = lines[i]
		line:SetShown(text ~= nil)
		if text then
			-- The word list sits under the line that introduces it, a little further in.
			local left = PAD + ((i == 2 and #lines == 4) and 10 or 0)
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", left, -y)
			line:SetText(text)
			widest = math.max(widest, left + math.ceil(tonumber((line:GetStringWidth())) or 300) + PAD + 4)
			y = y + LINE + ((i == 2 and #lines == 4) and 4 or 0)
		end
	end
	card:SetSize(widest, y + 6 + 22 + 8)
end

-- Shows the card and marks it seen.
function Welcome.Show()
	if not card then
		Build()
	end
	Fill()
	ns.db.welcomed = true
	card:Show()
	if fadeIn then
		card:SetAlpha(0)
		fadeIn:Play()
	end
	return card
end

-- True when this player has not had the card yet.
function Welcome.Due()
	return ns.db and not ns.db.welcomed
end

-- isNew: the saved settings did not exist before this login. Players who already had Baleen
-- before the card existed never get it on their own.
function Welcome.Setup(isNew)
	if not isNew then
		ns.db.welcomed = true
	end
	if not Welcome.Due() or not (C_Timer and C_Timer.After) then
		return
	end
	local function Try()
		if not Welcome.Due() then
			return
		end
		if Kit.InCombat() then
			C_Timer.After(5, Try)
			return
		end
		Welcome.Show()
	end
	C_Timer.After(DELAY, Try)
end
