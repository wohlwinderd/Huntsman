-- Huntsman: Options.lua
-- Esc > Options > AddOns > Huntsman, with Changelog, Commands and About
-- subcategories (same structure as MWAF and QuestRoute). Uses the modern
-- Settings canvas API when present, else InterfaceOptions_AddCategory, else
-- the main window. Controls are hand-made (UI.Check, UI.Slider).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Options = {}
ns.Options = Options

local panel, category
local sub = {}

local function register(frame, name, parentCategory)
	frame.name = name
	if parentCategory then frame.parent = ns.NAME end
	local S = _G.Settings
	if type(S) == "table" and S.RegisterCanvasLayoutCategory then
		if parentCategory and S.RegisterCanvasLayoutSubcategory then
			local ok, cat = pcall(S.RegisterCanvasLayoutSubcategory, parentCategory, frame, name)
			if ok and cat then return cat end
		elseif not parentCategory then
			local ok, cat = pcall(S.RegisterCanvasLayoutCategory, frame, name)
			if ok and cat then
				if S.RegisterAddOnCategory then pcall(S.RegisterAddOnCategory, cat) end
				return cat
			end
		end
	end
	local legacy = _G.InterfaceOptions_AddCategory
	if type(legacy) == "function" then pcall(legacy, frame) end
	return nil
end

local function header(p, titleText, subtitle)
	local title = UI.Text(p, "title")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText(titleText)
	title:SetTextColor(UI.Accent())
	local credit = UI.Text(p, "small")
	credit:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
	ns.Changelog.ApplyCredit(credit)
	local s = UI.Text(p, "small")
	s:SetPoint("TOPLEFT", credit, "BOTTOMLEFT", 0, -2)
	s:SetPoint("RIGHT", p, "RIGHT", -16, 0)
	s:SetText(subtitle or "")
	local rule = p:CreateTexture(nil, "ARTWORK")
	local gr, gg, gb = ns.UI.Gold()
	rule:SetColorTexture(gr, gg, gb, 0.8)
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -6)
	rule:SetPoint("RIGHT", p, "RIGHT", -16, 0)
end

local function textPanel(key, name, titleText, subtitle, getText, parentCategory)
	local p = CreateFrame("Frame", ns.NAME .. name .. "Panel", UIParent)
	p:Hide()
	header(p, titleText, subtitle)
	local scroll = CreateFrame("ScrollFrame", ns.NAME .. name .. "PanelScroll", p, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 16, -72)
	scroll:SetPoint("BOTTOMRIGHT", -32, 16)
	scroll:SetClipsChildren(true)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(580, 100)
	scroll:SetScrollChild(content)
	local body = UI.Text(content, "normal")
	body:SetPoint("TOPLEFT", 0, 0)
	body:SetWidth(570)
	body:SetJustifyV("TOP")
	p:SetScript("OnShow", function()
		body:SetText(getText() or "")
		local h = ns.Compat.Num((body:GetStringHeight())) or 0
		content:SetHeight(math.max(100, h + 8))
	end)
	sub[key] = { panel = p, category = register(p, name, parentCategory) }
	return p
end

-- key, label, tooltip, after (called after the change), column ("right" = under the buttons)
Options.CHECKS = {
	{ "locked", "Lock frames", "Locked frames cannot be dragged. Unlock to show a green box on every Huntsman frame; drag it, or use the mouse wheel over it to scale that frame.",
		function() UI.ApplyAll() end },
	{ "sound", "Sounds", "One switch for every Huntsman sound." },
	{ "quiet", "Quiet mode", "No chat messages unless you type a command. On by default." },
	{ "hideClutter", "Hide combat widgets in cities", "Auto Shot bar, range pill and hawk bars hide in cities and inns. Choose per module below. Nothing hides in dungeons, raids or battlegrounds. On by default.",
		function() UI.RefreshContext() end },
	{ "minimapButton", "Minimap button", "Left-click opens the window, right-click opens the menu.",
		function() ns.MinimapButton.Refresh() end },
	{ "classicPet", "Classic pet bar and Feed button", "Also show the old pet bar and Feed button next to the pet hub. Off by default (the hub replaces them). They always show when the Pet hub module is off.",
		function() ns.RefreshPetLayout() end },
}

-- The Settings canvas is about 600 x 560 at the default UI scale; the main
-- page must fit inside without scrolling (a test checks this).
Options.MAX_WIDTH = 600
Options.MAX_HEIGHT = 560
Options.HIGHLIGHT_MAX_CHARS = 90

local ROW = 22

local function build()
	if panel then return panel end
	panel = CreateFrame("Frame", ns.NAME .. "OptionsPanel", UIParent)
	panel:Hide()
	header(panel, ns.NAME .. " v" .. ns.VERSION, "Hunter tools for WoW: Forever.  " .. ns.SLASH[1] .. " help")
	panel.checks = {}
	local y = -80
	-- General switches on the left, frame scale on the right.
	for _, c in ipairs(Options.CHECKS) do
		local key, after = c[1], c[4]
		local cb = UI.Check(panel, c[2], c[3], function(on)
			ns.Data.Set(key, on)
			if after then after() end
			UI.RefreshMain()
			if ns.MinimapButton.RefreshMenu then ns.MinimapButton.RefreshMenu() end
		end)
		local right = c[5] == "right"
		-- Right-column switches sit under the buttons (the page must fit).
		cb:SetPoint("TOPLEFT", right and 310 or 16, y)
		cb.label:ClearAllPoints()
		cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
		cb.label:SetWidth(250)
		cb.label:SetWordWrap(false)
		cb.key = key
		panel.checks[#panel.checks + 1] = cb
		if not right then y = y - 20 end
	end
	local scale = UI.Slider(panel, "Frame scale", 0.5, 2, 0.05, function(v) UI.SetGlobalScale(v) end)
	scale:SetPoint("TOPLEFT", 310, -84)
	panel.scale = scale
	y = y - 8

	local function section(text)
		local t = UI.Text(panel, "title")
		t:SetPoint("TOPLEFT", 16, y)
		t:SetText(text)
		t:SetTextColor(UI.Accent())
		y = y - 18
		return t
	end

	section("Modules")
	panel.modules = {}
	-- Two columns so the page fits without scrolling (rows a little tighter
	-- since later versions added more modules).
	local MROW = 16
	local top = y
	for i, id in ipairs(ns.moduleOrder) do
		local m = ns.modules[id]
		local label = m.name .. (m.planned and "  (soon)" or "")
		local cb = UI.Check(panel, label, m.desc, function(on) ns.SetModuleEnabled(id, on); UI.RefreshMain() end)
		local col = (i - 1) % 2
		cb:SetSize(MROW, MROW) -- boxes as tall as the rows: no overlap
		cb:SetPoint("TOPLEFT", 16 + col * 290, top - math.floor((i - 1) / 2) * MROW)
		cb.label:ClearAllPoints()
		cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
		cb.label:SetWidth(250)
		cb.label:SetWordWrap(false)
		cb.id = id
		panel.modules[#panel.modules + 1] = cb
	end
	y = top - math.ceil(#ns.moduleOrder / 2) * MROW - 4

	-- Per-module "hide in cities" (needs the Hide combat widgets switch).
	section("Hide in cities")
	panel.cityHide = {}
	top = y
	local n = 0
	for _, id in ipairs(ns.moduleOrder) do
		local m = ns.modules[id]
		if m.cityLabel and not m.planned then
			n = n + 1
			local cb = UI.Check(panel, m.cityLabel, "Hide " .. m.cityLabel .. " in cities and inns while \"Hide combat widgets in cities\" is on.",
				function(on) ns.SetHidesInCities(id, on) end)
			local col = (n - 1) % 4
			cb:SetPoint("TOPLEFT", 16 + col * 145, top - math.floor((n - 1) / 4) * ROW)
			cb.label:ClearAllPoints()
			cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
			cb.label:SetWidth(112)
			cb.label:SetWordWrap(false)
			cb.id = id
			panel.cityHide[#panel.cityHide + 1] = cb
		end
	end
	y = top - math.ceil(n / 4) * ROW - 8

	-- Buttons sit in the right column under the scale slider.
	local reset = UI.Button(panel, "Reset frame positions", 170, function() UI.ResetAll(); panel.scale:SetValue(1) end)
	reset:SetPoint("TOPLEFT", 310, -132)
	local resetHub = UI.Button(panel, "Reset hub buttons", 170, function()
		if ns.PetHub and ns.PetHub.ResetAngles then ns.PetHub.ResetAngles() end
	end)
	resetHub:SetPoint("TOPLEFT", reset, "BOTTOMLEFT", 0, -6)
	panel.resetHub = resetHub
	local open = UI.Button(panel, "Open " .. ns.NAME .. " window", 170, function()
		Options.ClosePanel()
		UI.SetMainShown(true)
	end)
	open:SetPoint("TOPLEFT", resetHub, "BOTTOMLEFT", 0, -6)

	-- What's new: a few short lines for the newest version, and a button to
	-- the full changelog (its own scrolling page).
	local latestTitle = UI.Text(panel, "normal")
	latestTitle:SetPoint("TOPLEFT", 20, y)
	latestTitle:SetTextColor(UI.Accent())
	panel.latestTitle = latestTitle
	local full = UI.Button(panel, "Full changelog", 120, function() Options.Open("changelog") end)
	full:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -20, y + 3)
	panel.fullChangelog = full
	local replay = UI.Button(panel, "Replay tutorial", 120, function() if ns.Tour then ns.Tour.Replay() end end)
	replay:SetPoint("RIGHT", full, "LEFT", -6, 0)
	panel.replayTutorial = replay
	y = y - 18
	panel.latest = {}
	local r = ns.Changelog.releases[1]
	local lines = (r and (r.highlights or r.notes)) or {}
	for i = 1, math.min(#lines, 5) do
		local fs = UI.Text(panel, "small")
		fs:SetPoint("TOPLEFT", 28, y)
		fs:SetWidth(Options.MAX_WIDTH - 60)
		fs:SetWordWrap(false)
		panel.latest[i] = fs
		y = y - 14
	end
	panel.contentBottom = -y + 8

	panel:SetScript("OnShow", function()
		for _, cb in ipairs(panel.checks) do cb:SetChecked(ns.db[cb.key] ~= false) end
		for _, cb in ipairs(panel.modules) do
			local m = ns.modules[cb.id]
			cb:SetChecked(ns.IsModuleWanted(cb.id))
			cb:SetEnabled(not m.planned)
			cb.label:SetTextColor(m.planned and 0.5 or 1, m.planned and 0.5 or 1, m.planned and 0.5 or 1, 1)
		end
		for _, cb in ipairs(panel.cityHide) do cb:SetChecked(ns.HidesInCities(cb.id)) end
		panel.scale:SetValue(tonumber(ns.db.scale) or 1)
		local rel = ns.Changelog.releases[1]
		latestTitle:SetText(rel and ("What's new in v" .. rel.version) or "")
		local hl = (rel and (rel.highlights or rel.notes)) or {}
		for i, fs in ipairs(panel.latest) do fs:SetText(hl[i] and ("- " .. hl[i]) or "") end
	end)
	category = register(panel, ns.NAME)
	textPanel("changelog", "Changelog", ns.NAME .. " changelog", "Newest first.  " .. ns.SLASH[1] .. " changelog",
		function() return ns.Changelog.Text() end, category)
	local tp = textPanel("training", "Pet Training", "Pet Training", "Ability ranks for each of your pets.  " .. ns.SLASH[1] .. " pets",
		function() return ns.Training and ns.Training.Text() or "" end, category)
	local openTraining = UI.Button(tp, "Open Pet Training", 140, function()
		Options.ClosePanel()
		if ns.Training then ns.Training.Open() end
	end)
	openTraining:SetPoint("TOPRIGHT", tp, "TOPRIGHT", -20, -16)
	tp.openTraining = openTraining
	textPanel("commands", "Commands", ns.NAME .. " commands", ns.SLASH[1] .. " help prints this list in chat.",
		function() return ns.Commands.Text() end, category)
	textPanel("about", "About", "About " .. ns.NAME, "Who made it, version and license.",
		function() return ns.Changelog.AboutText() end, category)
	return panel
end

function Options.Init()
	local ok, err = pcall(build)
	if not ok then ns.Debug("options panel failed:", err) end
end

-- Settings.OpenToCategory / InterfaceOptionsFrame_OpenToCategory (and
-- SettingsPanel:Close) are protected in combat. pcall does not stop the
-- ADDON_ACTION_BLOCKED popup (OpenSettingsPanel), so we never call them
-- while InCombatLockdown is set: we tell you, queue the open, and do it
-- when combat ends.
local pending -- nil, true (main page), or a subcategory key
function Options.ClosePanel()
	if C.InCombat() then return false end
	local SP = _G.SettingsPanel
	if SP and SP.Close then pcall(SP.Close, SP) end
	return true
end

function Options.Open(which)
	if C.InCombat() then
		local first = pending == nil
		pending = which or true
		ns.OutOfCombat("options:open", function()
			local w = pending
			pending = nil
			if w == true then w = nil end
			Options.Open(w)
		end)
		if first then ns.Print("Settings will open after combat.") end
		return false
	end
	pending = nil
	pcall(build)
	local cat = category
	if which and sub[which] then cat = sub[which].category end
	local S = _G.Settings
	if cat and type(S) == "table" and S.OpenToCategory then
		local id = (cat.GetID and cat:GetID()) or cat.ID or cat
		if pcall(S.OpenToCategory, id) then return true end
	end
	local legacy = _G.InterfaceOptionsFrame_OpenToCategory
	if type(legacy) == "function" then
		local p = (which and sub[which] and sub[which].panel) or panel
		if pcall(legacy, p) then pcall(legacy, p); return true end
	end
	UI.SetMainShown(true)
	return false
end

function Options.Panel(which) if which then return sub[which] and sub[which].panel end return panel end
