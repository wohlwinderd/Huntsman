-- Huntsman: UI.lua
-- Theme, fonts, the window builder, movable HUD frames (saved position and
-- scale per character, global lock with a drag overlay, reset), a hand-made
-- slider and checkbox, and the main window.
-- House rules: Escape never closes a Huntsman window (no UISpecialFrames, no
-- EnableKeyboard); everything stays inside its window; text is bold and
-- outlined; Hunter green accents. Secure frames are only moved, shown or
-- hidden out of combat (ns.OutOfCombat).
local _, ns = ...
local C = ns.Compat
local UI = {}
ns.UI = UI

------------------------------------------------------------------------
-- Theme and fonts
------------------------------------------------------------------------
function UI.Accent() return C.ClassColor("HUNTER") end
-- Gold metal accent used on rims, borders and rules. Class colour stays
-- the header / fill accent where it already applied.
function UI.Gold() return 0.86, 0.69, 0.22 end
UI.MEDIA = "Interface\\AddOns\\Huntsman\\Media\\"

local fonts = {}
local FONT_PATH = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local function font(kind)
	if fonts[kind] then return fonts[kind] end
	-- title / header: Friz. arc (ARROWS / ammo count): Friz, a normal
	-- outline and a light shadow. count (food badge): Arial Narrow, a
	-- normal outline and a 1 px shadow (v0.5.20; a thick outline and a 2 px
	-- shadow widened the string to one side and pushed the digit off centre).
	local sizes = { title = 15, header = 13, normal = 12, small = 11, arc = 12, count = 14 }
	local flags = { arc = "OUTLINE", count = "OUTLINE", title = "OUTLINE", header = "OUTLINE" }
	local paths = { arc = "Fonts\\FRIZQT__.TTF", count = "Fonts\\ARIALN.TTF" }
	local fo = CreateFont(ns.NAME .. "Font" .. kind:gsub("^%l", string.upper))
	fo:SetFont(paths[kind] or FONT_PATH, sizes[kind] or 12, flags[kind] or "OUTLINE")
	if kind == "count" then
		fo:SetShadowOffset(1, -1)
		fo:SetShadowColor(0, 0, 0, 1)
	else
		fo:SetShadowOffset(1, -1)
		fo:SetShadowColor(0, 0, 0, 0.8)
	end
	fonts[kind] = fo
	return fo
end
UI.Font = font

function UI.Text(parent, kind, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFontObject(font(kind or "normal"))
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	return fs
end

-- Dark rounded panel with a thin gold border (corner + edge art).
-- Safe to call once; a second call is a no-op.
function UI.Skin(f, alpha)
	if f.corners then return end
	local cr = 8
	local h = f.GetHeight and f:GetHeight() or 0
	if type(h) == "number" and h > 0 and h < 28 then cr = math.max(4, math.floor(h / 3)) end
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", cr, -cr)
	bg:SetPoint("BOTTOMRIGHT", -cr, cr)
	bg:SetColorTexture(0.055, 0.05, 0.04, alpha or 0.94)
	local function corner(point, tc)
		local tex = f:CreateTexture(nil, "BORDER")
		tex:SetTexture(UI.MEDIA .. "panel-corner")
		tex:SetSize(cr, cr)
		tex:SetPoint(point)
		if tc and tex.SetTexCoord then tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
		return tex
	end
	-- Texture is the top-left corner; the others are flipped.
	local corners = {
		corner("TOPLEFT"),
		corner("TOPRIGHT", { 1, 0, 0, 1 }),
		corner("BOTTOMLEFT", { 0, 1, 1, 0 }),
		corner("BOTTOMRIGHT", { 1, 1, 0, 0 }),
	}
	local function edge(tex, a, b, w, hgt, tc)
		local e = f:CreateTexture(nil, "BORDER")
		e:SetTexture(UI.MEDIA .. tex)
		e:SetPoint(a[1], f, a[1], a[2], a[3])
		e:SetPoint(b[1], f, b[1], b[2], b[3])
		if w then e:SetWidth(w) end
		if hgt then e:SetHeight(hgt) end
		if tc and e.SetTexCoord then e:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
		return e
	end
	local edges = {
		edge("panel-edge-h", { "TOPLEFT", cr, 0 }, { "TOPRIGHT", -cr, 0 }, nil, cr),
		edge("panel-edge-h", { "BOTTOMLEFT", cr, 0 }, { "BOTTOMRIGHT", -cr, 0 }, nil, cr, { 0, 1, 1, 0 }),
		edge("panel-edge-v", { "TOPLEFT", 0, -cr }, { "BOTTOMLEFT", 0, cr }, cr, nil),
		edge("panel-edge-v", { "TOPRIGHT", 0, -cr }, { "BOTTOMRIGHT", 0, cr }, cr, nil, { 1, 0, 0, 1 }),
	}
	f.bg, f.edges, f.corners, f.cornerSize = bg, edges, corners, cr
end

------------------------------------------------------------------------
-- Window: skinned frame with title, credit, accent bar and an X button.
-- Draggable by the header. Not in UISpecialFrames, so Escape leaves it open.
------------------------------------------------------------------------
function UI.Window(name, title, w, h, onClose)
	local f = CreateFrame("Frame", ns.NAME .. name, UIParent)
	f:SetSize(w, h)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:Hide()
	UI.Skin(f)
	local r, g, b = UI.Accent()
	-- Hunter-green header wash and a thin gold rule under the title block.
	local wash = f:CreateTexture(nil, "ARTWORK")
	wash:SetColorTexture(0.10, 0.20, 0.07, 0.55)
	wash:SetPoint("TOPLEFT", 8, -8)
	wash:SetPoint("TOPRIGHT", -8, -8)
	wash:SetHeight(36)
	local rule = f:CreateTexture(nil, "ARTWORK")
	local gr, gg, gb = UI.Gold()
	rule:SetColorTexture(gr, gg, gb, 0.85)
	rule:SetPoint("TOPLEFT", 10, -46)
	rule:SetPoint("TOPRIGHT", -10, -46)
	rule:SetHeight(1)
	f.headerWash, f.headerRule = wash, rule
	local header = CreateFrame("Frame", nil, f)
	header:SetPoint("TOPLEFT", 0, 0); header:SetPoint("TOPRIGHT", -28, 0)
	header:SetHeight(42)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function() f:StartMoving() end)
	header:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		UI.SavePosition(f)
	end)
	f.title = UI.Text(f, "title")
	f.title:SetPoint("TOPLEFT", 10, -9)
	f.title:SetPoint("RIGHT", f, "RIGHT", -32, 0)
	f.title:SetText(title)
	f.title:SetTextColor(r, g, b, 1)
	f.credit = UI.Text(f, "small")
	f.credit:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -2)
	ns.Changelog.ApplyCredit(f.credit)
	f.credit:SetTextColor(0.75, 0.75, 0.75, 1)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", 2, 2)
	close:SetScript("OnClick", function() f:Hide(); if onClose then onClose() end end)
	f.close = close
	-- Body: everything goes in here, clipped so nothing hangs outside.
	local body = CreateFrame("Frame", nil, f)
	body:SetPoint("TOPLEFT", 10, -48)
	body:SetPoint("BOTTOMRIGHT", -10, 10)
	body:SetClipsChildren(true)
	f.body = body
	f.saveId = "win:" .. name
	return f
end

function UI.SavePosition(f)
	if not f or not f.saveId then return end
	local point, _, relPoint, x, y = f:GetPoint(1)
	if type(x) ~= "number" or C.IsSecret(x) then return end
	local st = ns.Data.FrameState(f.saveId)
	st.point, st.relPoint = point, relPoint
	st.x, st.y = math.floor(x + 0.5), math.floor(y + 0.5)
end

function UI.RestorePosition(f, dPoint, dX, dY)
	local st = ns.Data.PeekFrameState(f.saveId)
	f:ClearAllPoints()
	if st.point and type(st.x) == "number" then
		f:SetPoint(st.point, UIParent, st.relPoint or st.point, st.x, st.y)
	else
		f:SetPoint(dPoint or "CENTER", UIParent, dPoint or "CENTER", dX or 0, dY or 0)
	end
end

------------------------------------------------------------------------
-- Movable HUD frames (for modules). UI.RegisterMovable(frame, id, opts)
-- opts: label, point, x, y (defaults), hideWith (module id whose "hide in
-- cities" setting applies),
-- secure (only touch out of combat).
-- preview(frame, on): draw sample content while unlocked with nothing real
-- to show, so every frame can be seen and dragged.
-- Modules call UI.SetWanted(frame, true/false) instead of Show/Hide.
-- Position is applied only on register, lock/unlock, scale and reset; never
-- from SetWanted (v0.3.2 bug: frames that call SetWanted from OnUpdate snapped
-- back to their saved spot every frame, so they could not be dragged).
------------------------------------------------------------------------
UI.movables = {}
local movableOrder = {}

function UI.IsUnlocked() return ns.db ~= nil and ns.db.locked == false end

local function position(m)
	if m.dragging then return end
	local f = m.frame
	local st = ns.Data.PeekFrameState(m.id)
	f:ClearAllPoints()
	if st.point and type(st.x) == "number" then
		f:SetPoint(st.point, UIParent, st.relPoint or st.point, st.x, st.y)
	else
		f:SetPoint(m.point or "CENTER", UIParent, m.point or "CENTER", m.x or 0, m.y or 0)
	end
	local sc = (tonumber(ns.db.scale) or 1) * (tonumber(st.scale) or 1)
	f:SetScale(math.max(0.3, math.min(3, sc)))
end

local function visibility(m)
	local f = m.frame
	local off = m.disabled ~= nil and m.disabled() and true or false
	local unlocked = UI.IsUnlocked() and not off
	local hiddenHere = m.hideWith ~= nil and ns.HidesInCities(m.hideWith) and ns.ClutterHiddenHere()
	local show = not off and (unlocked or (m.wanted and not hiddenHere))
	if m.overlay then m.overlay:SetShown(unlocked) end
	local pv = unlocked and not m.wanted
	if m.preview and pv ~= m.previewOn then
		m.previewOn = pv
		pcall(m.preview, f, pv)
	end
	if f:IsShown() ~= (show and true or false) then f:SetShown(show and true or false) end
end

local function both(m) position(m); visibility(m) end
local TAGS = { [position] = "pos", [visibility] = "vis", [both] = "all" }

-- Secure frames are only touched out of combat (queued, one entry per kind).
local function run(m, fn)
	if m.secure then ns.OutOfCombat("movable:" .. m.id .. ":" .. TAGS[fn], function() fn(m) end) else fn(m) end
end

local function apply(m) run(m, both) end
UI.ApplyMovable = apply

local function makeOverlay(m)
	local f = m.frame
	local o = CreateFrame("Frame", nil, f)
	o:SetAllPoints()
	o:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
	o:EnableMouse(true)
	o:RegisterForDrag("LeftButton")
	local r, g, b = UI.Accent()
	local t = o:CreateTexture(nil, "OVERLAY")
	t:SetAllPoints()
	t:SetColorTexture(r, g, b, 0.35)
	-- The label sits on a tab above the frame, so it never covers the content.
	local tab = CreateFrame("Frame", nil, o)
	tab:SetPoint("BOTTOM", o, "TOP", 0, 1) -- centred above the frame
	tab:SetSize(90, 14)
	local tt = tab:CreateTexture(nil, "BACKGROUND")
	tt:SetAllPoints()
	tt:SetColorTexture(0, 0, 0, 0.75)
	local label = UI.Text(tab, "small")
	label:SetPoint("CENTER", 0, 0)
	if label.SetJustifyH then label:SetJustifyH("CENTER") end
	label:SetText(m.label or m.id)
	label:SetTextColor(r, g, b, 1)
	local lw = C.Num((label.GetStringWidth and label:GetStringWidth())) or 0
	if lw > 0 then tab:SetWidth(lw + 8) end
	o.label, o.tab = label, tab
	o:SetScript("OnDragStart", function()
		if m.secure and C.InCombat() then return end
		m.dragging = true
		f:SetMovable(true)
		f:StartMoving()
	end)
	o:SetScript("OnDragStop", function()
		if not m.dragging then return end
		f:StopMovingOrSizing()
		m.dragging = false
		local point, _, relPoint, x, y = f:GetPoint(1)
		if type(x) == "number" and not C.IsSecret(x) and type(y) == "number" and not C.IsSecret(y) then
			local st = ns.Data.FrameState(m.id)
			st.point, st.relPoint, st.x, st.y = point, relPoint, math.floor(x + 0.5), math.floor(y + 0.5)
		end
		-- Re-anchor to the saved spot (UIParent), so later updates keep it.
		run(m, position)
	end)
	-- Mouse wheel over the box changes this frame's own scale.
	o:EnableMouseWheel(true)
	o:SetScript("OnMouseWheel", function(_, delta)
		local st = ns.Data.FrameState(m.id)
		st.scale = math.max(0.5, math.min(2, (tonumber(st.scale) or 1) + (delta > 0 and 0.05 or -0.05)))
		apply(m)
	end)
	o:Hide()
	m.overlay = o
end

function UI.RegisterMovable(frame, id, opts)
	if not frame or type(id) ~= "string" or UI.movables[id] then return nil end
	local m = { frame = frame, id = "hud:" .. id, wanted = false }
	for k, v in pairs(opts or {}) do m[k] = v end
	m.id = "hud:" .. id
	UI.movables[id] = m
	movableOrder[#movableOrder + 1] = id
	frame:SetClampedToScreen(true)
	frame.huntsmanMovable = m
	makeOverlay(m)
	if ns.ready then apply(m) end
	return m
end

-- Visibility only; never moves the frame. Cheap to call every frame.
function UI.SetWanted(frame, wanted)
	local m = frame and frame.huntsmanMovable
	if not m then
		for _, id in ipairs(movableOrder) do
			if UI.movables[id].frame == frame then m = UI.movables[id]; break end
		end
	end
	if not m then return end
	wanted = wanted and true or false
	if m.wanted == wanted and m.applied then return end
	m.wanted = wanted
	m.applied = true
	run(m, visibility)
end

function UI.ApplyAll()
	for _, id in ipairs(movableOrder) do apply(UI.movables[id]) end
end
UI.RefreshContext = UI.ApplyAll

function UI.SetLocked(locked)
	ns.Data.Set("locked", locked and true or false)
	UI.ApplyAll()
	ns.Fire(ns.NAME:upper() .. "_LOCK_CHANGED", locked and true or false)
	UI.RefreshMain()
end

function UI.SetGlobalScale(n)
	n = tonumber(n)
	if not n then return end
	n = math.max(0.5, math.min(2, math.floor(n * 20 + 0.5) / 20))
	ns.Data.Set("scale", n)
	UI.ApplyAll()
end

function UI.ResetAll()
	if ns.chardb then
		for _, id in ipairs(movableOrder) do ns.chardb.frames[UI.movables[id].id] = nil end
	end
	ns.Data.Set("scale", 1)
	UI.ApplyAll()
end

function UI.MovableCount() return #movableOrder end

------------------------------------------------------------------------
-- On-screen notices (never chat). One movable line near the top of the
-- screen that fades out. Each key is throttled (default 5 minutes), so a
-- repeated problem shows once, not every bag update.
------------------------------------------------------------------------
local notice
local lastNotice = {}
UI.NOTICE_SECONDS = 8

local function buildNotice()
	if notice then return notice end
	notice = CreateFrame("Frame", ns.NAME .. "Notice", UIParent)
	notice:SetSize(420, 44)
	notice:SetFrameStrata("HIGH")
	UI.Skin(notice, 0.94)
	local text = UI.Text(notice, "title")
	text:SetPoint("TOPLEFT", 10, -6); text:SetPoint("BOTTOMRIGHT", -10, 6)
	text:SetJustifyH("CENTER")
	text:SetJustifyV("MIDDLE")
	notice.text = text
	notice:SetScript("OnUpdate", function(self)
		if not self.until_ then return end
		local left = self.until_ - C.Now()
		if left <= 0 then
			self.until_ = nil
			UI.SetWanted(self, false)
		elseif left < 1.5 then
			self:SetAlpha(left / 1.5)
		end
	end)
	UI.RegisterMovable(notice, "notice", { label = "Notices", point = "TOP", x = 0, y = -160,
		preview = function(f, on)
			if on then f.text:SetText("Huntsman notices show here"); f:SetAlpha(1) elseif not f.until_ then f.text:SetText("") end
		end })
	return notice
end

-- opts: throttle (seconds), sound (SOUNDKIT key or id; played only if the
-- global sound switch is on), force (ignore throttle). Returns true if shown.
function UI.Notice(key, text, opts)
	if not ns.isHunter or not ns.ready then return false end
	opts = opts or {}
	local now = C.Now()
	local throttle = tonumber(opts.throttle) or 300
	if not opts.force and lastNotice[key] and now - lastNotice[key] < throttle then return false end
	lastNotice[key] = now
	local f = buildNotice()
	local r, g, b = UI.Accent()
	f.text:SetTextColor(r, g, b, 1)
	f.text:SetText(text)
	f:SetAlpha(1)
	f.until_ = now + UI.NOTICE_SECONDS
	f.key = key
	UI.SetWanted(f, true)
	if opts.sound then ns.Sound(opts.sound) end
	return true
end

function UI.EnsureNotice() return buildNotice() end

function UI.ClearNoticeThrottle(key) lastNotice[key] = nil end
-- Hide the notice line now if it is showing this key.
function UI.DismissNotice(key)
	if notice and notice.key == key and notice.until_ then
		notice.until_ = nil
		UI.SetWanted(notice, false)
		return true
	end
	return false
end
function UI.NoticeFrame() return notice end

------------------------------------------------------------------------
-- Status bar with a dark track and left / right text (Auto Shot, hawks).
------------------------------------------------------------------------
function UI.Bar(parent, w, h)
	-- Pill-shaped metal track: cylindrical end caps, a stretchable mid
	-- section, and a tintable fill (class colour by default).
	h = h or 14
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetSize(w or 180, h)
	local capL = bar:CreateTexture(nil, "BACKGROUND")
	capL:SetTexture(UI.MEDIA .. "bar-cap")
	capL:SetSize(h, h)
	capL:SetPoint("LEFT")
	local capR = bar:CreateTexture(nil, "BACKGROUND")
	capR:SetTexture(UI.MEDIA .. "bar-cap")
	capR:SetSize(h, h)
	capR:SetPoint("RIGHT")
	if capR.SetTexCoord then capR:SetTexCoord(1, 0, 0, 1) end
	local mid = bar:CreateTexture(nil, "BACKGROUND")
	mid:SetTexture(UI.MEDIA .. "bar-mid")
	mid:SetPoint("LEFT", capL, "RIGHT", -2, 0)
	mid:SetPoint("RIGHT", capR, "LEFT", 2, 0)
	mid:SetHeight(h)
	bar:SetStatusBarTexture(UI.MEDIA .. "bar-fill")
	local r, g, b = UI.Accent()
	bar:SetStatusBarColor(r, g, b, 1)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local left = UI.Text(bar, "small")
	left:SetPoint("LEFT", 8, 0); left:SetPoint("RIGHT", bar, "CENTER", 20, 0)
	left:SetJustifyH("LEFT"); left:SetWordWrap(false)
	local right = UI.Text(bar, "small")
	right:SetPoint("RIGHT", -8, 0)
	right:SetJustifyH("RIGHT"); right:SetWordWrap(false)
	bar.left, bar.right = left, right
	bar.capL, bar.capR, bar.track = capL, capR, mid
	bar.fillFile = UI.MEDIA .. "bar-fill"
	return bar
end

------------------------------------------------------------------------
-- Hand-made controls (no UIDropDownMenu, no OptionsSliderTemplate).
------------------------------------------------------------------------
function UI.Check(parent, label, tip, onClick)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(24, 24)
	local fs = UI.Text(parent, "normal")
	fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
	fs:SetPoint("RIGHT", parent, "RIGHT", -6, 0)
	fs:SetText(label)
	cb.label = fs
	cb:SetScript("OnClick", function(self) if onClick then onClick(self:GetChecked() and true or false) end end)
	if tip then
		cb:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(tip, 1, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	return cb
end

-- Plain Slider widget with our own track, thumb and value text.
function UI.Slider(parent, label, minV, maxV, step, onChange)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(240, 40)
	local title = UI.Text(holder, "normal")
	title:SetPoint("TOPLEFT", 0, 0)
	title:SetText(label)
	local value = UI.Text(holder, "normal")
	value:SetPoint("TOPRIGHT", 0, 0)
	value:SetJustifyH("RIGHT")
	local s = CreateFrame("Slider", nil, holder)
	s:SetOrientation("HORIZONTAL")
	s:SetPoint("TOPLEFT", 0, -18); s:SetPoint("TOPRIGHT", 0, -18)
	s:SetHeight(14)
	s:SetMinMaxValues(minV, maxV)
	s:SetValueStep(step)
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	s:EnableMouse(true)
	local track = s:CreateTexture(nil, "BACKGROUND")
	track:SetColorTexture(0.2, 0.2, 0.2, 0.9)
	track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
	local thumb = s:CreateTexture(nil, "OVERLAY")
	local r, g, b = UI.Accent()
	thumb:SetColorTexture(r, g, b, 1)
	thumb:SetSize(10, 14)
	s:SetThumbTexture(thumb)
	local quiet = false
	s:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v / step + 0.5) * step
		value:SetText(string.format(step < 1 and "%.2f" or "%d", v))
		if not quiet and onChange then onChange(v) end
	end)
	function holder:SetValue(v)
		quiet = true
		s:SetValue(v)
		value:SetText(string.format(step < 1 and "%.2f" or "%d", v))
		quiet = false
	end
	holder.slider = s
	return holder
end

function UI.Button(parent, text, w, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w or 100, 22)
	b:SetText(text)
	b:SetScript("OnClick", function() if onClick then onClick() end end)
	return b
end

------------------------------------------------------------------------
-- Main window: module list with toggles, lock and shortcuts.
------------------------------------------------------------------------
local main
local rows = {}

local function buildMain()
	if main then return main end
	main = UI.Window("Main", ns.NAME, 330, 400, function() ns.Data.CharSet("shown", false) end)
	local body = main.body
	local intro = UI.Text(body, "small")
	intro:SetPoint("TOPLEFT", 0, 0); intro:SetPoint("TOPRIGHT", 0, 0)
	intro:SetText("Modules. Grey ones are coming in a later version.")
	intro:SetTextColor(0.8, 0.8, 0.8, 1)
	local y = -18
	for _, id in ipairs(ns.moduleOrder) do
		local m = ns.modules[id]
		local cb = UI.Check(body, m.name, m.desc, function(on)
			ns.SetModuleEnabled(id, on)
			UI.RefreshMain()
		end)
		cb:SetPoint("TOPLEFT", 0, y)
		rows[id] = cb
		y = y - 24
	end
	local lock = UI.Button(body, "Unlock frames", 120, function() UI.SetLocked(ns.db.locked == false) end)
	lock:SetPoint("BOTTOMLEFT", 0, 0)
	main.lockBtn = lock
	local opts = UI.Button(body, "Options", 90, function() ns.Options.Open() end)
	opts:SetPoint("LEFT", lock, "RIGHT", 6, 0)
	main:SetHeight(math.max(220, 48 + 18 + (#ns.moduleOrder * 24) + 40))
	UI.RestorePosition(main, "CENTER", 0, 60)
	main:SetScript("OnShow", function() UI.RefreshMain() end)
	return main
end

function UI.RefreshMain()
	if not main or not main:IsShown() then return end
	for id, cb in pairs(rows) do
		local m = ns.modules[id]
		cb:SetChecked(ns.IsModuleWanted(id))
		cb:SetEnabled(not m.planned)
		if m.planned then cb.label:SetTextColor(0.5, 0.5, 0.5, 1) else cb.label:SetTextColor(1, 1, 1, 1) end
	end
	if main.lockBtn then main.lockBtn:SetText(ns.db.locked == false and "Lock frames" or "Unlock frames") end
end

function UI.SetMainShown(show)
	if not ns.isHunter then return end
	buildMain()
	main:SetShown(show and true or false)
	ns.Data.CharSet("shown", show and true or false)
end

function UI.ToggleMain()
	buildMain()
	UI.SetMainShown(not main:IsShown())
end

function UI.MainFrame() return main end
