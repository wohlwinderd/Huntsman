--[[ RaxxTour-1.0 - an embeddable guided-tour (first-run tutorial) library.
Copyright (C) 2026 Raxxiety

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. This program is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
details: <https://www.gnu.org/licenses/>.

Addon-agnostic: knows nothing about any class or addon. Each addon embeds a
copy; LibStub arbitration keeps the newest MINOR when several are loaded.
See README.md for the API. ]]

local MAJOR, MINOR = "RaxxTour-1.0", 1

-- Tiny LibStub (the public-domain LibStub API, minor 2). Installed only when
-- no LibStub exists or the existing one is older; a newer one is never
-- clobbered.
local G = _G
local LS_MINOR = 2
local LibStub = G.LibStub
if type(LibStub) ~= "table" or (tonumber(LibStub.minor) or 0) < LS_MINOR then
	LibStub = (type(LibStub) == "table") and LibStub or {}
	LibStub.libs = LibStub.libs or {}
	LibStub.minors = LibStub.minors or {}
	LibStub.minor = LS_MINOR
	function LibStub:NewLibrary(major, minor)
		assert(type(major) == "string", "Bad argument #2 to `NewLibrary' (string expected)")
		minor = assert(tonumber((string.match(tostring(minor), "%d+"))), "Minor version must either be a number or contain a number.")
		local oldminor = self.minors[major]
		if oldminor and oldminor >= minor then return nil end
		self.minors[major], self.libs[major] = minor, self.libs[major] or {}
		return self.libs[major], oldminor
	end
	function LibStub:GetLibrary(major, silent)
		if not self.libs[major] and not silent then
			error(("Cannot find a library instance of %q."):format(tostring(major)), 2)
		end
		return self.libs[major], self.minors[major]
	end
	function LibStub:IterateLibraries() return pairs(self.libs) end
	setmetatable(LibStub, { __call = LibStub.GetLibrary })
	G.LibStub = LibStub
end

local lib, oldMinor = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end -- a newer (or the same) copy is already loaded
lib.MAJOR, lib.minor, lib.oldMinor = MAJOR, MINOR, oldMinor
lib.tours = lib.tours or {}
lib.Tour = lib.Tour or {}           -- methods; replaced in place on upgrade
local Tour = lib.Tour
local TourMT = lib.TourMT or { __index = Tour }
lib.TourMT = TourMT
TourMT.__index = Tour

------------------------------------------------------------------------
-- Client helpers (all guarded: the library must not error on any client)
------------------------------------------------------------------------
local function fn(name) local f = G[name]; return type(f) == "function" and f or nil end
local function call(name, ...)
	local f = fn(name)
	if not f then return nil end
	local ok, a, b, c = pcall(f, ...)
	if ok then return a, b, c end
	return nil
end
local function inCombat()
	if call("InCombatLockdown") then return true end
	return call("UnitAffectingCombat", "player") and true or false
end
lib.InCombat = inCombat
local function now() return tonumber((call("GetTime"))) or 0 end
local function playerLevel() return tonumber((call("UnitLevel", "player"))) end
local function safe(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, r = pcall(f, ...)
	if ok then return r end
	return nil
end
local function shownFrame(f)
	if type(f) ~= "table" then return false end
	local vis = f.IsVisible
	if type(vis) ~= "function" then return false end
	local ok, v = pcall(vis, f)
	return ok and v and true or false
end

lib.DEFAULT_THEME = {
	accent = { 1.00, 0.82, 0.00 },          -- title / header line
	gold = { 0.86, 0.69, 0.22 },            -- panel border
	highlight = { 1.00, 0.82, 0.20 },       -- pulsing highlight
	background = { 0.05, 0.05, 0.04, 0.94 },
	text = { 1, 1, 1 },
	muted = { 0.75, 0.75, 0.75 },
	font = nil,                             -- nil = STANDARD_TEXT_FONT
	rim = nil,                              -- texture drawn around the target (nil = square border)
	glow = nil,                             -- soft glow behind the rim (ADD blend), optional
	arrow = "Interface\\Buttons\\UI-MicroStream-Yellow", -- points down at the target
	arrowSize = 32,
}
local function mergeTheme(t)
	local out = {}
	for k, v in pairs(lib.DEFAULT_THEME) do out[k] = v end
	for k, v in pairs(type(t) == "table" and t or {}) do out[k] = v end
	return out
end

------------------------------------------------------------------------
-- lib:New(addonName, opts) -> tour
------------------------------------------------------------------------
function lib:New(addonName, opts)
	assert(type(addonName) == "string" and addonName ~= "", "RaxxTour:New(addonName, opts): addonName required")
	opts = type(opts) == "table" and opts or {}
	local t = setmetatable({
		name = addonName,
		opts = opts,
		theme = mergeTheme(opts.theme),
		key = opts.key or "tourDone",
		version = tonumber(opts.version) or 1,
		steps = {},
		active = {},
		pos = 0,
		state = "idle", -- idle | showing | paused | pending
	}, TourMT)
	lib.tours[#lib.tours + 1] = t
	if type(opts.slash) == "table" and #opts.slash > 0 then t:RegisterSlash(opts.slash) end
	return t
end

function lib:GetTours() return self.tours end

------------------------------------------------------------------------
-- Saved flag
------------------------------------------------------------------------
function Tour:DB()
	local db = self.opts.db
	if type(db) == "function" then db = safe(db, self) end
	return type(db) == "table" and db or nil
end
function Tour:IsDone()
	local db = self:DB()
	if not db then return false end
	local v = db[self.key]
	if v == true then return true end
	return (tonumber(v) or 0) >= self.version
end
function Tour:MarkDone()
	local db = self:DB()
	if db then db[self.key] = self.version end
end
function Tour:Reset()
	local db = self:DB()
	if db then db[self.key] = nil end
	self:Hide()
	self.state = "idle"
end

------------------------------------------------------------------------
-- Steps. Accepts both shapes:
--   { title, text, target = frame | function, side, arrow, note, pre, onShow, onHide }
--   Lorekeeper pages: { id, title, body, icon, anchor = "key", minLevel, tips, verified }
-- `anchor` is a target KEY resolved by opts.resolve(key, tour); `side` is
-- where the arrow sits relative to the target (TOP, BOTTOM, LEFT, RIGHT).
------------------------------------------------------------------------
local function normalize(s, i)
	local out = {}
	for k, v in pairs(s) do out[k] = v end
	out.id = out.id or ("step" .. i)
	out.text = out.text or out.body or ""
	out.title = out.title or ""
	return out
end
function Tour:SetSteps(list)
	self.steps = {}
	for i, s in ipairs(type(list) == "table" and list or {}) do
		if type(s) == "table" then self.steps[#self.steps + 1] = normalize(s, i) end
	end
	return #self.steps
end
function Tour:GetSteps() return self.steps end

function Tour:StepWanted(s)
	if s.minLevel then
		local lvl = playerLevel()
		if lvl and lvl < tonumber(s.minLevel) then return false end
	end
	if type(s.pre) == "function" then
		local ok, r = pcall(s.pre, self, s)
		if ok and r == false then return false end
	end
	return true
end

function Tour:ResolveTarget(s)
	local f = s.target
	if type(f) == "function" then f = safe(f, self, s) end
	if f == nil and type(s.anchor) == "string" and type(self.opts.resolve) == "function" then
		f = safe(self.opts.resolve, s.anchor, self, s)
	end
	if type(f) ~= "table" then return nil end
	if not shownFrame(f) then return nil end
	return f
end

------------------------------------------------------------------------
-- Frames (built lazily, on first show)
------------------------------------------------------------------------
local function tex(parent, layer, c)
	local t = parent:CreateTexture(nil, layer)
	if c then t:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end
	return t
end
local function fontString(parent, size, flags, theme, color)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	local path = theme.font or G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	local ok, r = pcall(fs.SetFont, fs, path, size, flags or "")
	if not ok or r == false then pcall(fs.SetFont, fs, G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "") end
	if color then fs:SetTextColor(color[1], color[2], color[3], 1) end
	fs:SetJustifyH("LEFT")
	return fs
end
local function button(parent, text, w, onClick)
	local b = G.CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w, 22)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

Tour.WIDTH = 360
function Tour:Build()
	if self.panel then return self.panel end
	local th, o = self.theme, self.opts
	local p = G.CreateFrame("Frame", nil, G.UIParent)
	self.panel = p
	local W = tonumber(o.width) or Tour.WIDTH
	p:SetSize(W, 180)
	p:SetFrameStrata(o.strata or "DIALOG")
	p:SetClampedToScreen(true)
	p:SetClipsChildren(true)
	p:SetMovable(true)
	p:EnableMouse(true)
	p:RegisterForDrag("LeftButton")
	p:SetScript("OnDragStart", function(f) f:StartMoving() end)
	p:SetScript("OnDragStop", function(f)
		f:StopMovingOrSizing()
		local pt, _, rel, x, y = f:GetPoint(1)
		if type(x) == "number" then self.home = { pt, rel, x, y } end
	end)
	p:Hide()
	p.bg = tex(p, "BACKGROUND", th.background); p.bg:SetAllPoints(p)
	local gold = th.gold
	local function edge(a1, a2, w, h)
		local e = tex(p, "BORDER", { gold[1], gold[2], gold[3], 1 })
		e:SetPoint(a1); e:SetPoint(a2)
		if w then e:SetWidth(w) end
		if h then e:SetHeight(h) end
		return e
	end
	p.edges = { edge("TOPLEFT", "TOPRIGHT", nil, 2), edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2),
		edge("TOPLEFT", "BOTTOMLEFT", 2, nil), edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil) }
	local ac = th.accent
	p.rule = tex(p, "ARTWORK", { ac[1], ac[2], ac[3], 0.9 })
	p.rule:SetPoint("TOPLEFT", 10, -30); p.rule:SetPoint("TOPRIGHT", -10, -30); p.rule:SetHeight(1)
	p.icon = p:CreateTexture(nil, "ARTWORK")
	p.icon:SetSize(20, 20); p.icon:SetPoint("TOPLEFT", 10, -6); p.icon:Hide()
	p.title = fontString(p, 14, "OUTLINE", th, ac)
	p.title:SetPoint("TOPLEFT", 12, -9); p.title:SetPoint("RIGHT", p, "RIGHT", -70, 0)
	p.title:SetWordWrap(false)
	p.counter = fontString(p, 11, "", th, th.muted)
	p.counter:SetPoint("TOPRIGHT", -12, -11); p.counter:SetJustifyH("RIGHT")
	p.body = fontString(p, 12, "", th, th.text)
	p.body:SetPoint("TOPLEFT", 14, -38); p.body:SetWidth(W - 28)
	p.body:SetWordWrap(true); p.body:SetJustifyV("TOP")
	p.note = fontString(p, 11, "", th, th.muted)
	p.note:SetWidth(W - 28); p.note:SetWordWrap(true)
	p.back = button(p, o.backText or "Back", 70, function() self:Back() end)
	p.back:SetPoint("BOTTOMLEFT", 10, 10)
	p.next = button(p, o.nextText or "Next", 80, function() self:Next() end)
	p.next:SetPoint("BOTTOMRIGHT", -10, 10)
	p.skip = button(p, o.skipText or "Skip tutorial", 110, function() self:Skip() end)
	p.skip:SetPoint("BOTTOM", p, "BOTTOM", 0, 10)
	-- Escape: "none" (default) leaves the key alone; "skip" skips the tour;
	-- "close" hides it until the next Start (not marked done).
	local esc = o.escape or "none"
	if esc == "skip" or esc == "close" then
		p:EnableKeyboard(true)
		p:SetScript("OnKeyDown", function(f, key)
			if key == "ESCAPE" then
				pcall(f.SetPropagateKeyboardInput, f, false)
				if esc == "skip" then self:Skip() else self:Hide(); self.state = "idle" end
			else
				pcall(f.SetPropagateKeyboardInput, f, true)
			end
		end)
	end
	-- Highlight + arrow, separate so they can sit on any frame.
	local h = G.CreateFrame("Frame", nil, G.UIParent)
	self.highlight = h
	h:SetFrameStrata(o.strata or "DIALOG")
	h:EnableMouse(false)
	h:Hide()
	local hc = th.highlight
	if th.glow then
		h.glow = h:CreateTexture(nil, "BACKGROUND")
		h.glow:SetTexture(th.glow); h.glow:SetPoint("TOPLEFT", -10, 10); h.glow:SetPoint("BOTTOMRIGHT", 10, -10)
		pcall(h.glow.SetBlendMode, h.glow, "ADD")
		h.glow:SetVertexColor(hc[1], hc[2], hc[3], 1)
	end
	if th.rim then
		h.rim = h:CreateTexture(nil, "ARTWORK")
		h.rim:SetTexture(th.rim); h.rim:SetAllPoints(h)
		h.rim:SetVertexColor(hc[1], hc[2], hc[3], 1)
	else
		h.edges = {}
		for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
			local t2 = tex(h, "ARTWORK", { hc[1], hc[2], hc[3], 1 })
			t2:SetPoint(e[1]); t2:SetPoint(e[2])
			if e[3] then t2:SetWidth(e[3]) end
			if e[4] then t2:SetHeight(e[4]) end
			h.edges[#h.edges + 1] = t2
		end
	end
	local a = G.CreateFrame("Frame", nil, G.UIParent)
	self.arrow = a
	a:SetFrameStrata(o.strata or "DIALOG")
	a:SetSize(th.arrowSize, th.arrowSize)
	a:Hide()
	a.tex = a:CreateTexture(nil, "OVERLAY")
	a.tex:SetAllPoints(a)
	a.tex:SetTexture(th.arrow)
	a.tex:SetVertexColor(hc[1], hc[2], hc[3], 1)
	h.t = 0
	h:SetScript("OnUpdate", function(f, elapsed)
		f.t = (f.t or 0) + (tonumber(elapsed) or 0)
		f:SetAlpha(0.55 + 0.45 * math.abs(math.sin(f.t * 3)))
		if a.side then
			local d = 4 * math.sin(f.t * 5)
			local dx, dy = 0, 0
			if a.side == "TOP" then dy = d elseif a.side == "BOTTOM" then dy = -d elseif a.side == "LEFT" then dx = -d else dx = d end
			a:ClearAllPoints()
			a:SetPoint(a.rtPoint, a.rtTo, a.rtRel, a.rtX + dx, a.rtY + dy)
		end
	end)
	-- Combat: hide while fighting, resume after. Never touches secure frames.
	local ev = G.CreateFrame("Frame")
	self.events = ev
	ev:RegisterEvent("PLAYER_REGEN_DISABLED")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", function(_, e)
		if e == "PLAYER_REGEN_DISABLED" then self:OnCombatStart() else self:OnCombatEnd() end
	end)
	return p
end

-- Arrow placement: side = where the arrow sits; it points at the target.
local ARROW = {
	TOP = { "BOTTOM", "TOP", 0, 4, 0 },
	BOTTOM = { "TOP", "BOTTOM", 0, -4, math.pi },
	LEFT = { "RIGHT", "LEFT", -4, 0, -math.pi / 2 },
	RIGHT = { "LEFT", "RIGHT", 4, 0, math.pi / 2 },
}
function Tour:PlaceHighlight(target, s)
	local h, a = self.highlight, self.arrow
	if not target then h:Hide(); a:Hide(); a.side = nil; return end
	local pad = tonumber(s.pad) or 6
	h:ClearAllPoints()
	h:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
	h:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
	h:Show()
	if s.arrow == false then a:Hide(); a.side = nil; return end
	local side = ARROW[s.side] and s.side or "TOP"
	local d = ARROW[side]
	a.side, a.rtPoint, a.rtTo, a.rtRel, a.rtX, a.rtY = side, d[1], h, d[2], d[3], d[4]
	a:ClearAllPoints()
	a:SetPoint(d[1], h, d[2], d[3], d[4])
	pcall(a.tex.SetRotation, a.tex, d[5])
	a:Show()
end

function Tour:PlacePanel(centered)
	local p = self.panel
	p:ClearAllPoints()
	if centered then
		p:SetPoint("CENTER", G.UIParent, "CENTER", 0, 0)
	else
		local hm = self.home or self.opts.point or { "CENTER", "CENTER", 0, 180 }
		p:SetPoint(hm[1], G.UIParent, hm[2] or hm[1], hm[3] or 0, hm[4] or 0)
	end
end

------------------------------------------------------------------------
-- Flow
------------------------------------------------------------------------
function Tour:Count() return #self.active end
function Tour:Index() return self.pos end
function Tour:Current() return self.active[self.pos] end
function Tour:IsShown() return self.panel ~= nil and self.panel:IsShown() and true or false end
function Tour:State() return self.state end

local function closeSettings()
	if inCombat() then return end
	for _, n in ipairs({ "SettingsPanel", "InterfaceOptionsFrame" }) do
		local f = G[n]
		if type(f) == "table" and shownFrame(f) then
			if fn("HideUIPanel") then pcall(G.HideUIPanel, f) end
			if shownFrame(f) and type(f.Close) == "function" then pcall(f.Close, f) end
			if shownFrame(f) and type(f.Hide) == "function" then pcall(f.Hide, f) end
		end
	end
end
lib.CloseSettings = closeSettings

-- Start(force): returns true (shown), "deferred" (in combat: shows after),
-- or false (already done, or no step wanted).
function Tour:Start(force)
	if not force and self:IsDone() then return false end
	if not inCombat() then closeSettings() end
	safe(self.opts.onStart, self, force and true or false)
	self.active = {}
	for _, s in ipairs(self.steps) do if self:StepWanted(s) then self.active[#self.active + 1] = s end end
	if #self.active == 0 then return false end
	self:Build()
	self.pos = 1
	self.shownStep = nil
	return self:Go(1, 1)
end

-- Show active step i; `dir` (1 / -1) is used to skip steps whose pre now fails.
function Tour:Go(i, dir)
	dir = dir or 1
	while self.active[i] and not self:StepWanted(self.active[i]) do
		table.remove(self.active, i)
		if dir < 0 then i = i - 1 end
	end
	if #self.active == 0 then return self:Finish() end
	if i < 1 then return self:Go(1, 1) end
	if i > #self.active then return self:Finish() end
	self.pos = i
	if inCombat() and self.opts.combat ~= "ignore" then
		-- Defer the whole step (onHide of the old one, onShow of this one).
		self.state = "pending"
		self.panel:Hide(); self.highlight:Hide(); self.arrow:Hide()
		return "deferred"
	end
	self:LeaveStep()
	local s = self.active[i]
	safe(s.onShow, self, s)
	self.shownStep = s
	self:Render()
	return true
end

function Tour:LeaveStep()
	local old = self.shownStep
	self.shownStep = nil
	if old then safe(old.onHide, self, old) end
end

function Tour:Render()
	local p, s = self.panel, self.active[self.pos]
	if not (p and s) then return end
	local target = self:ResolveTarget(s)
	self.target = target
	p.title:SetText(s.title or "")
	if s.icon then
		pcall(p.icon.SetTexture, p.icon, s.icon); p.icon:Show()
		p.title:ClearAllPoints(); p.title:SetPoint("TOPLEFT", 36, -9); p.title:SetPoint("RIGHT", p, "RIGHT", -70, 0)
	else
		p.icon:Hide()
		p.title:ClearAllPoints(); p.title:SetPoint("TOPLEFT", 12, -9); p.title:SetPoint("RIGHT", p, "RIGHT", -70, 0)
	end
	local body = s.text or ""
	if type(s.tips) == "table" and #s.tips > 0 then
		local lines = {}
		for _, tip in ipairs(s.tips) do lines[#lines + 1] = "- " .. tostring(tip) end
		body = body .. "\n\n" .. table.concat(lines, "\n")
	end
	p.body:SetText(body)
	local bodyH = tonumber((p.body:GetStringHeight())) or 12
	local note = ""
	if not target and (s.target ~= nil or s.anchor ~= nil) then
		note = s.note or self.opts.missingNote or "That part isn't on screen right now."
	end
	p.note:SetText(note)
	p.note:ClearAllPoints()
	p.note:SetPoint("TOPLEFT", p.body, "BOTTOMLEFT", 0, -6)
	local noteH = note ~= "" and ((tonumber((p.note:GetStringHeight())) or 12) + 6) or 0
	p:SetHeight(math.max(120, 38 + bodyH + noteH + 46))
	p.counter:SetText(self.pos .. " / " .. #self.active)
	if self.pos <= 1 then p.back:Disable() else p.back:Enable() end
	p.next:SetText(self.pos >= #self.active and (self.opts.finishText or "Finish") or (self.opts.nextText or "Next"))
	self.centered = target == nil
	self:PlacePanel(self.centered)
	self:PlaceHighlight(target, s)
	p:Show()
	self.state = "showing"
	safe(self.opts.onStep, self, self.pos, s, target)
end

function Tour:Next()
	if self.pos >= #self.active then return self:Finish() end
	return self:Go(self.pos + 1, 1)
end
function Tour:Back()
	if self.pos <= 1 then return false end
	return self:Go(self.pos - 1, -1)
end
function Tour:Refresh() if self.state == "showing" then self:Render() end end

function Tour:Hide()
	if self.panel then self.panel:Hide() end
	if self.highlight then self.highlight:Hide() end
	if self.arrow then self.arrow:Hide(); self.arrow.side = nil end
end

local function stop(self, reason)
	self:MarkDone()
	self:Hide()
	if inCombat() and self.opts.combat ~= "ignore" then
		self.state = "closing" -- run the last onHide after combat
	else
		self:LeaveStep()
		self.state = "idle"
	end
	safe(self.opts.onDone, self, reason)
	return true
end
function Tour:Skip() return stop(self, "skip") end
function Tour:Finish() return stop(self, "finish") end

function Tour:OnCombatStart()
	if self.opts.combat == "ignore" then return end
	if self.state == "showing" then
		self:Hide()
		self.state = "paused"
	end
end
function Tour:OnCombatEnd()
	if self.opts.combat == "ignore" then return end
	if self.state == "paused" then
		self:Render()
	elseif self.state == "pending" then
		self:Go(self.pos, 1)
	elseif self.state == "closing" then
		self:LeaveStep()
		self.state = "idle"
	end
end

-- Optional slash commands: "" replays, "reset" clears the done flag.
function Tour:HandleSlash(msg)
	msg = tostring(msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "reset" then self:Reset(); return "reset" end
	return self:Start(true)
end
function Tour:RegisterSlash(list)
	local key = ("RAXXTOUR_" .. self.name):upper():gsub("[^%w_]", "_")
	local cmds = G.SlashCmdList
	if type(cmds) ~= "table" then return end
	for i, s in ipairs(list) do G["SLASH_" .. key .. i] = s end
	cmds[key] = function(msg) self:HandleSlash(msg) end
end

-- Re-attach existing tours to the (possibly upgraded) methods.
for _, t in ipairs(lib.tours) do setmetatable(t, TourMT) end
