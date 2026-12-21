-- Huntsman: MinimapButton.lua
-- Standalone button on the minimap rim (no LibDBIcon). Angle saved per
-- character. Left-click toggles the main window; right-click opens a menu.
-- Flipping a toggle keeps the menu open and updates its tick right away; the
-- menu closes on a click outside it, a second right-click on the icon, or
-- picking a window entry (Options, Commands, Stable, window).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local MB = {}
ns.MinimapButton = MB

local SIZE = 32
local ICON = 132162 -- Interface\Icons\Ability_Hunter_BeastCall (file id); a path fallback is set too
local ICON_PATH = "Interface\\Icons\\Ability_Hunter_BeastCall"
local button, menu, catcher

local function angle()
	local a = ns.Data.CharGet("minimapAngle")
	return type(a) == "number" and a or 215
end

function MB.UpdatePosition()
	if not button or not Minimap then return end
	local a = math.rad(angle())
	local mw = Minimap.GetWidth and Minimap:GetWidth() or 140
	if type(mw) ~= "number" or mw <= 0 then mw = 140 end
	local r = mw / 2 + 2
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function cursorAngle()
	if not (Minimap and GetCursorPosition) then return nil end
	local mx, my = Minimap:GetCenter()
	local cx, cy = GetCursorPosition()
	if type(mx) ~= "number" or type(cx) ~= "number" then return nil end
	local s = Minimap:GetEffectiveScale() or 1
	return math.deg(math.atan2(cy / s - my, cx / s - mx))
end

function MB.HideMenu()
	if menu then menu:Hide() end
	if catcher then catcher:Hide() end
end

-- Menu entries: toggles keep the menu open; actions close it.
MB.ENTRIES = {
	{ label = "Lock frames", get = function() return ns.db.locked ~= false end,
		set = function(v) UI.SetLocked(v) end },
	{ label = "Sounds", get = function() return ns.db.sound ~= false end,
		set = function(v) ns.Data.Set("sound", v) end },
	{ label = "Quiet mode", get = function() return ns.db.quiet ~= false end,
		set = function(v) ns.Data.Set("quiet", v) end },
	{ label = "Hide combat widgets in cities", get = function() return ns.db.hideClutter ~= false end,
		set = function(v) ns.Data.Set("hideClutter", v); UI.RefreshContext() end },
	{ label = "Threat window", get = function() return ns.IsModuleWanted("threat") end,
		set = function(v) ns.SetModuleEnabled("threat", v); UI.RefreshMain() end },
	{ label = "Open window", action = function() UI.SetMainShown(true) end },
	{ label = "Reset hub buttons", action = function() if ns.PetHub and ns.PetHub.ResetAngles then ns.PetHub.ResetAngles() end end },
	{ label = "Stable (pet hub)", action = function() if ns.Stable then ns.Stable.Toggle() end end },
	{ label = "Options", action = function() ns.Options.Open() end },
	{ label = "Commands", action = function() ns.Options.Open("commands") end },
	{ label = "Pet training", action = function() if ns.Training then ns.Training.Toggle() end end },
	{ label = "Replay tutorial", action = function() if ns.Tour then ns.Tour.Replay() end end },
}

local function refreshMenu()
	if not menu then return end
	for _, row in ipairs(menu.rows) do
		if row.check then row.check:SetChecked(row.entry.get() and true or false) end
	end
end
MB.RefreshMenu = refreshMenu

local function buildMenu()
	if menu then return menu end
	menu = CreateFrame("Frame", ns.NAME .. "MinimapMenu", UIParent)
	menu:SetFrameStrata("DIALOG")
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	UI.Skin(menu, 0.95)
	menu.rows = {}
	local y = -6
	for _, e in ipairs(MB.ENTRIES) do
		local row = CreateFrame("Button", nil, menu)
		row:SetPoint("TOPLEFT", 6, y); row:SetPoint("TOPRIGHT", -6, y)
		row:SetHeight(22)
		row.entry = e
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		local r, g, b = UI.Accent()
		hl:SetColorTexture(r, g, b, 0.2)
		local text = UI.Text(row, "normal")
		text:SetPoint("LEFT", e.get and 26 or 6, 0)
		text:SetPoint("RIGHT", -4, 0)
		text:SetWordWrap(false)
		text:SetText(e.label)
		if e.get then
			local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
			cb:SetSize(20, 20)
			cb:SetPoint("LEFT", 2, 0)
			cb:SetScript("OnClick", function(self) e.set(self:GetChecked() and true or false); refreshMenu() end)
			row.check = cb
			row:SetScript("OnClick", function() e.set(not e.get()); refreshMenu() end)
		else
			row:SetScript("OnClick", function() MB.HideMenu(); e.action() end)
		end
		menu.rows[#menu.rows + 1] = row
		y = y - 22
	end
	menu:SetSize(230, -y + 6)
	menu:Hide()
	-- Outside click: GLOBAL_MOUSE_DOWN when the client has it, else a
	-- full-screen catcher behind the menu.
	if not ns.On("GLOBAL_MOUSE_DOWN", "minimapmenu", function()
		if menu:IsShown() and not menu:IsMouseOver() and not (button and button:IsMouseOver()) then MB.HideMenu() end
	end) then
		catcher = CreateFrame("Button", nil, UIParent)
		catcher:SetAllPoints(UIParent)
		catcher:SetFrameStrata("DIALOG")
		catcher:SetFrameLevel(1)
		catcher:RegisterForClicks("AnyUp")
		catcher:SetScript("OnClick", function() MB.HideMenu() end)
		catcher:Hide()
		menu:SetFrameLevel(10)
	end
	return menu
end

function MB.ToggleMenu()
	buildMenu()
	if menu:IsShown() then MB.HideMenu(); return end
	refreshMenu()
	menu:ClearAllPoints()
	menu:SetPoint("TOPRIGHT", button, "BOTTOMLEFT", 0, 0)
	if catcher then catcher:Show() end
	menu:Show()
end

local function create()
	if button or not Minimap then return end
	button = CreateFrame("Button", ns.NAME .. "MinimapButton", Minimap)
	button:SetSize(SIZE, SIZE)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER")
	if not pcall(icon.SetTexture, icon, ICON) then icon:SetTexture(ICON_PATH) end
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local ring = button:CreateTexture(nil, "OVERLAY")
	ring:SetSize(52, 52)
	ring:SetPoint("TOPLEFT")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	-- v0.5.29: the glow texture has a black background, so it must be drawn
	-- with additive blending (as Blizzard's own minimap buttons do with
	-- alphaMode="ADD"). Without it the hover showed a black square.
	local hl = button:CreateTexture(nil, "HIGHLIGHT")
	hl:SetSize(SIZE + 14, SIZE + 14)
	hl:SetPoint("CENTER", button, "CENTER", 0, 0)
	hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	if hl.SetBlendMode then hl:SetBlendMode("ADD") end
	button.highlight = hl
	button:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then MB.ToggleMenu() else MB.HideMenu(); UI.ToggleMain() end
	end)
	button:SetScript("OnDragStart", function(self)
		MB.HideMenu()
		self:SetScript("OnUpdate", function()
			local a = cursorAngle()
			if a then ns.Data.CharSet("minimapAngle", math.floor(a + 0.5)); MB.UpdatePosition() end
		end)
	end)
	button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(ns.NAME, UI.Accent())
		GameTooltip:AddLine("Left-click: window", 1, 1, 1)
		GameTooltip:AddLine("Right-click: menu", 1, 1, 1)
		GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	MB.UpdatePosition()
end

function MB.Refresh()
	if not ns.isHunter then return end
	if ns.db.minimapButton == false then
		if button then button:Hide() end
		MB.HideMenu()
		return
	end
	create()
	if button then button:Show(); MB.UpdatePosition() end
end

function MB.Button() return button end
