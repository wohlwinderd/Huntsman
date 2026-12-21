-- Huntsman: Modules/PetHub.lua  (module id "hub", on by default)
-- The pet hub: one round, movable frame.
-- * Rings: an inner ring of your pet's XP, filling clockwise from the top
--   (empty with no pet, full at max level), and (v0.5.11+) an outer ring of
--   your movement speed, matching the character sheet, scaled by race.
--   Both rings are smooth continuous arcs (no ticks): XP is green-to-gold
--   with a glowing tip; speed is gold/amber. Hover for XP, level, training
--   points and speed.
-- * Face (centre): the game's own pet happiness faces (Forever's
--   PetFrameHappiness atlases), a grey paw or Call/Revive icon with no pet,
--   and Revive when the pet is dead. Round glow on hover, no square anywhere.
--   The face IS a Feed button: same food choice and same "no food" notice as
--   the Feed module (Feed.Attach), cleared by the same secure combat driver,
--   so it never feeds in combat.
-- * Round group buttons outside the ring (glossy icons, beveled gold rims,
--   glass highlight, circular cooldown swipe) open flyouts of your spells:
--   Aspects, Tracking, Pet, and Stable. Flyouts open sideways
--   (left-side buttons to the left, right-side to the right) with no box. Opening and closing is a
--   secure snippet (SecureHandlerClickTemplate), so it works in combat. The
--   contents are rebuilt only out of combat (SPELLS_CHANGED and friends).
--   Only spells you know are shown, cast by name (your highest rank).
--   Groups with no known spell are hidden.
-- No combat log. Spell ids are rank 1 on Forever (Everfor, build 71037).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Hub = {}
ns.PetHub = Hub

local OWNER = "module:hub"
Hub.SIZE = 220 -- room for a 6 o'clock food badge inside the frame
Hub.RING_R = 52
Hub.SEGMENTS = 40
Hub.SPEED_R = 64          -- just outside the XP ring
Hub.SPEED_SWIPE = 3600    -- cooldown period used to reveal the speed arc
Hub.SPEED_SPARK_SIZE = 22
Hub.XP_SWIPE = 3600
Hub.XP_SPARK_SIZE = 18
-- About 70% of the inner disc (inside the XP ring), leaving a clear
-- band for ARROWS / the ammo count. v0.5.15–0.5.17 used 88 and filled
-- the well edge to edge, which crowded the arc text.
Hub.FACE = 70
Hub.BTN = 30
Hub.BTN_R = 88
Hub.FOOD_BADGE = 28     -- gold-rimmed food-count badge, at 6 o'clock
Hub.FOOD_BADGE_Y = 90   -- centre of the badge (down); clears the speed ring art
-- v0.5.20: the badge digits. Declan's v0.5.19 shot (rim centre x 165.2,
-- face centre 166) had the "6" centred at x 161.5: about 3.7 px LEFT, and
-- level vertically (0.5 px high). The rim art is symmetric (btn-rim centroid
-- 31.5, 31.5 of 64), so the frame was right and the text was off. A
-- FontString's width includes the outline padding (and shadow) but the
-- glyph is drawn from the left, so centring the box puts the ink left by
-- half the padding. Hub.CenterCount measures that padding (width("6") minus
-- the advance width("66") - width("6")) and shifts right by half of it.
Hub.FOOD_BADGE_TEXT_Y = 0
Hub.FLY_BTN = 28
Hub.FLY_MAX = 8

-- angle: degrees, 0 = right, 90 = top.
-- preferred: clock position used to assign even spacing among visible
-- buttons (v0.5.12: Traps is not a hub button; trap timers stay a module).
-- angle starts as preferred and is rewritten by Hub.LayoutShown.
Hub.GROUPS = {
	{ id = "aspects", label = "Aspects", preferred = 162, angle = 162, spells = { 13165, 13163, 5118, 13159, 13161, 20043 } },
	{ id = "tracking", label = "Tracking", preferred = 90, angle = 90, spells = { 1494, 19883, 19884, 19885, 19880, 19878, 19882, 19879 } },
	{ id = "pet", label = "Pet", preferred = 180, angle = 180, spells = { 883, 2641, 982, 136, 6991, 1515, 1462, 1002 } },
	-- Not spells: one portrait per remembered pet (Stable module). Plain
	-- buttons with tooltips; clicking does nothing.
	{ id = "stable", label = "Stable", preferred = 234, angle = 234, spells = {}, kind = "stable" },
}

-- v0.5.1: our own round art (Media/*.tga, drawn by dev/make_media.py).
-- v0.5.14: the centre face uses the game's happiness art. Forever 1.60.1
-- FrameXML (Blizzard_FrameXML/PetHappiness.lua, PetFrameHappinessTemplate)
-- does not use Interface\\PetPaperDollFrame\\UI-PetHappiness or the
-- classic 3-face texcoords (happy 0..0.1875, content 0.1875..0.375,
-- unhappy 0.375..0.5625, vertical 0..0.359375) — those do not appear in
-- this client's PetFrame. It calls SetAtlas: Happy=UI-PetHappiness,
-- Neutral=UI-PetNeutral, Mad=UI-PetMad. We do the same.
Hub.MEDIA = "Interface\\AddOns\\Huntsman\\Media\\"
Hub.FACE_ATLAS = {
	happy = "UI-PetHappiness",
	content = "UI-PetNeutral",
	unhappy = "UI-PetMad",
}
Hub.FACES = {
	happy = { atlas = Hub.FACE_ATLAS.happy, text = "Happy" },
	content = { atlas = Hub.FACE_ATLAS.content, text = "Content" },
	unhappy = { atlas = Hub.FACE_ATLAS.unhappy, text = "Unhappy" },
}
Hub.PAW = Hub.MEDIA .. "face-none"
Hub.DISC = Hub.MEDIA .. "disc"
Hub.GLOW = Hub.MEDIA .. "glow"
Hub.RING_TRACK = Hub.MEDIA .. "ring-track"
Hub.RING_GLOW = Hub.MEDIA .. "ring-glow"
Hub.RING_TICK = Hub.MEDIA .. "ring-tick" -- kept for the unused BuildRing helper
-- v0.5.13: smooth gold speed arc (no ticks). Baked gradient in speed-fill;
-- these tints are for the glow, spark and the dim track.
Hub.SPEED_COLOR = { 1, 0.72, 0.15 }
Hub.SPEED_TRACK_COLOR = { 0.16, 0.14, 0.10 }
Hub.SPEED_FILL = Hub.MEDIA .. "speed-fill"
Hub.SPEED_TRACK = Hub.MEDIA .. "speed-track"
Hub.SPEED_GLOW = Hub.MEDIA .. "speed-glow"
Hub.SPEED_SPARK = Hub.MEDIA .. "speed-spark"
-- v0.5.14: smooth XP arc (green-to-gold) and glossy button chrome.
Hub.XP_COLOR = { 0.45, 0.85, 0.25 }
Hub.XP_TRACK_COLOR = { 0.10, 0.14, 0.08 }
Hub.XP_FILL = Hub.MEDIA .. "xp-fill"
Hub.XP_TRACK = Hub.MEDIA .. "xp-track"
Hub.XP_GLOW = Hub.MEDIA .. "xp-glow"
Hub.XP_SPARK = Hub.MEDIA .. "xp-spark"
Hub.FACE_GLOSS = Hub.MEDIA .. "face-gloss"
Hub.FACE_VIGNETTE = Hub.MEDIA .. "face-vignette"
Hub.FACE_ATLAS_SCALE = 1.28 -- game happiness atlases have padding; overscale into the mask
Hub.BTN_RIM = Hub.MEDIA .. "btn-rim"
Hub.BTN_GLOSS = Hub.MEDIA .. "btn-gloss"
Hub.BTN_SHADOW = Hub.MEDIA .. "btn-shadow"
-- Game texture for the Stable hub button (never the current pet's portrait).
Hub.STABLE_SPELL = 62757 -- Call Stabled Pet (mainline id; looked up at runtime)
Hub.STABLE_TEXTURE = "Interface\\Minimap\\Tracking\\StableMaster"
Hub.FACE_FILE = "Interface\\PetPaperDollFrame\\UI-PetHappiness" -- classic sheet; not used by Forever FrameXML
Hub.ANGLE_SNAP = 5 -- degrees, when dragging a group button around the ring
Hub.BORDER = Hub.MEDIA .. "btn-rim" -- was MiniMap-TrackingBorder; our own rim
Hub.MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local mdb
local hub
local lastUsed = {} -- group id -> spell name

------------------------------------------------------------------------
-- Pure helpers (tests call these)
------------------------------------------------------------------------
-- Ring fill 0..1 and its state: "empty" (no pet), "max", "xp", "unknown".
function Hub.Fill(hasPet, cur, max)
	if not hasPet then return 0, "empty" end
	if max == 0 then return 1, "max" end
	if type(cur) ~= "number" or type(max) ~= "number" or max < 0 then return 0, "unknown" end
	return math.max(0, math.min(1, cur / max)), "xp"
end

function Hub.LitSegments(frac, n)
	n = n or Hub.SEGMENTS
	return math.max(0, math.min(n, math.floor((frac or 0) * n + 1e-6)))
end

-- Segment i (1..n) centre angle in degrees: clockwise from the top.
function Hub.SegmentAngle(i, n)
	n = n or Hub.SEGMENTS
	return 90 - (i - 0.5) * 360 / n
end

function Hub.FaceState(hasPet, happiness)
	if not hasPet then return "none" end
	if happiness == 3 then return "happy" elseif happiness == 2 then return "content" elseif happiness == 1 then return "unhappy" end
	return "unknown"
end

-- Flyout direction from a button angle (0 = right, 90 = top). Diagonals
-- pick the dominant axis; an exact 45° tie prefers horizontal.
function Hub.DirectionFromAngle(angle)
	local rad = math.rad(angle or 0)
	local x, y = math.cos(rad), math.sin(rad)
	-- A tiny epsilon so exact 45° diagonals stay horizontal despite float noise.
	if math.abs(x) + 1e-8 >= math.abs(y) then
		return x < 0 and "left" or "right"
	end
	return y < 0 and "down" or "up"
end

-- "left" / "right" / "up" / "down" from the setting, else from the angle.
function Hub.Direction(group, setting)
	if setting == "left" or setting == "right" or setting == "up" or setting == "down" then
		return setting
	end
	return Hub.DirectionFromAngle(group.angle or 0)
end

function Hub.SnapAngle(ang, step)
	step = step or Hub.ANGLE_SNAP
	ang = (ang or 0) % 360
	if step <= 0 then return ang end
	return (math.floor(ang / step + 0.5) * step) % 360
end

-- Angle from a hub centre to a cursor point (or the live cursor).
function Hub.CursorAngle(frame, mx, my)
	if not frame or not frame.GetCenter then return nil end
	local cx, cy = frame:GetCenter()
	if mx == nil or my == nil then
		local get = _G.GetCursorPosition
		if type(get) ~= "function" then return nil end
		mx, my = get()
		local scale = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
		if type(scale) == "number" and scale > 0 then mx, my = mx / scale, my / scale end
	end
	if type(cx) ~= "number" or type(mx) ~= "number" then return nil end
	local ang = math.deg(math.atan2(my - cy, mx - cx))
	if ang < 0 then ang = ang + 360 end
	return Hub.SnapAngle(ang)
end

-- If the chosen flyout would run off the screen, flip to the opposite
-- side, then try the other axis. originX/Y and sizes are in UI units.
function Hub.ClampFlyoutDir(dir, originX, originY, long, short, screenW, screenH, margin)
	margin = margin or 8
	if type(originX) ~= "number" or type(screenW) ~= "number" then return dir end
	local function ok(d)
		if d == "right" then return originX + long < screenW - margin
		elseif d == "left" then return originX - long > margin
		elseif d == "up" then return originY + long < screenH - margin
		elseif d == "down" then return originY - long > margin
		end
		return true
	end
	if ok(dir) then return dir end
	local opp = { left = "right", right = "left", up = "down", down = "up" }
	if opp[dir] and ok(opp[dir]) then return opp[dir] end
	if dir == "left" or dir == "right" then
		local upOk, downOk = ok("up"), ok("down")
		if upOk and not downOk then return "up" end
		if downOk and not upOk then return "down" end
		if upOk and downOk then
			return (screenH - originY >= originY) and "up" or "down"
		end
	else
		local leftOk, rightOk = ok("left"), ok("right")
		if leftOk and not rightOk then return "left" end
		if rightOk and not leftOk then return "right" end
		if leftOk and rightOk then
			return (screenW - originX >= originX) and "right" or "left"
		end
	end
	return dir
end

function Hub.KnownGroupIds()
	local t = {}
	for _, g in ipairs(Hub.GROUPS) do t[g.id] = true end
	return t
end

-- Saved angles for groups that no longer exist (e.g. the retired Stings &
-- Mark button, or the old Traps button) are dropped; other ids are kept.
function Hub.GetSavedAngles()
	local t = ns.Data and ns.Data.CharGet and ns.Data.CharGet("hubAngles")
	if type(t) ~= "table" then return {} end
	local known = Hub.KnownGroupIds()
	local out, dirty = {}, false
	for k, v in pairs(t) do
		if known[k] and type(v) == "number" then
			out[k] = v
		else
			dirty = true
		end
	end
	if dirty and ns.Data and ns.Data.CharSet then ns.Data.CharSet("hubAngles", out) end
	return out
end

function Hub.SaveAngle(id, angle)
	if not id or type(angle) ~= "number" or not ns.Data or not ns.Data.CharSet then return end
	local copy = {}
	for k, v in pairs(Hub.GetSavedAngles()) do copy[k] = v end
	copy[id] = Hub.SnapAngle(angle)
	ns.Data.CharSet("hubAngles", copy)
end

function Hub.ResetAngles()
	if C.InCombat() then return false end
	if ns.Data and ns.Data.CharSet then ns.Data.CharSet("hubAngles", {}) end
	for _, g in ipairs(Hub.GROUPS) do
		g.angle = g.preferred or g.angle
	end
	Hub.LayoutShown(Hub.shownGroups)
	return true
end

-- Even angles around the hub, clockwise from a start that keeps a gap at
-- 270° so no button sits on the food-count badge.
function Hub.EvenAngles(n)
	if not n or n < 1 then return {} end
	local step = 360 / n
	local function pack(start)
		local t = {}
		for i = 1, n do t[i] = (start - (i - 1) * step) % 360 end
		return t
	end
	local function clearsBadge(angs)
		for _, a in ipairs(angs) do
			local d = math.abs(((a - 270 + 180) % 360) - 180)
			if d < 28 then return false end
		end
		return true
	end
	if clearsBadge(pack(90)) then return pack(90) end
	if n == 4 or n == 2 then return pack(45) end
	for k = 1, n * 2 do
		local angs = pack((90 - k * (step / 2)) % 360)
		if clearsBadge(angs) then return angs end
	end
	return pack(45)
end

-- Place visible group buttons at even angles, keeping their relative clock order.
function Hub.LayoutShown(shown)
	shown = shown or Hub.shownGroups or {}
	local n = #shown
	if n == 0 then return end
	local order = {}
	for i, g in ipairs(shown) do order[i] = g end
	local function clock(g)
		return (90 - (g.preferred or g.angle or 0)) % 360
	end
	table.sort(order, function(a, b)
		local ca, cb = clock(a), clock(b)
		if ca == cb then return (a.id or "") < (b.id or "") end
		return ca < cb
	end)
	local saved = Hub.GetSavedAngles()
	local angs = Hub.EvenAngles(n)
	for i, g in ipairs(order) do
		if type(saved[g.id]) == "number" then
			g.angle = Hub.SnapAngle(saved[g.id])
		else
			g.angle = angs[i]
		end
		Hub.PlaceButton(g)
	end
end

function Hub.PlaceButton(g)
	if not g or not g.button or not hub then return end
	if C.InCombat() then return end
	g.button:ClearAllPoints()
	local rad = math.rad(g.angle or 0)
	g.button:SetPoint("CENTER", hub, "CENTER", math.cos(rad) * Hub.BTN_R, math.sin(rad) * Hub.BTN_R)
	if g.list and g.flyout and Hub.LayoutFlyout then
		Hub.LayoutFlyout(g, math.min(#g.list, Hub.FLY_MAX))
	end
end

-- Known spells of a group, once per name: { id, name, bookID, icon }.
-- The Stable group lists remembered pets: { key, pet, name, icon, active }.
function Hub.Contents(group)
	local out, seen = {}, {}
	if group.kind == "stable" then
		if not (ns.Stable and ns.IsModuleWanted("stable")) then return out end
		for _, e in ipairs(ns.Stable.Sorted()) do
			local p = e.p
			if type(p) == "table" then
				out[#out + 1] = { key = e.key, pet = p, name = C.Str(p.name) or "?", active = p.active and true or false,
					icon = C.Num(p.icon) or C.Str(p.icon) or Hub.PAW }
			end
		end
		return out
	end
	for _, id in ipairs(group.spells) do
		if C.SpellKnown(id) then
			local name = C.SpellName(id)
			if name and not seen[name] then
				seen[name] = true
				local book = C.SpellBookID(name) or id
				out[#out + 1] = { id = id, name = name, bookID = book, icon = C.SpellIcon(book) or C.SpellIcon(id) }
			end
		end
	end
	return out
end

-- Which group a spell belongs to (by name, any rank).
function Hub.GroupOf(spellID)
	local n = type(spellID) == "number" and C.SpellName(spellID) or nil
	if not n then return nil end
	for _, g in ipairs(Hub.GROUPS) do
		for _, id in ipairs(g.spells) do
			if C.SpellName(id) == n then return g, n end
		end
	end
	return nil
end

-- Game texture for the Stable hub button: Call Stabled Pet if the client
-- knows it, else the minimap Stable Master icon. Never a pet portrait.
function Hub.StableIcon()
	local icon = C.SpellIcon("Call Stabled Pet") or C.SpellIcon(Hub.STABLE_SPELL)
	if icon then return icon, "Stable" end
	return Hub.STABLE_TEXTURE, "Stable"
end

-- Representative spell used when nothing is active in a group (game texture).
Hub.REPRESENTATIVE = { aspects = 13165, tracking = 1494, pet = 883 }

-- The icon a group button shows, always a game texture (C_Spell.GetSpellTexture
-- / GetSpellTexture, or the client's tracking texture). Never our Media art.
-- Aspects / tracking: the active one; else the last one used; else the
-- representative spell. Stable: Hub.StableIcon, not the current pet.
function Hub.GroupIcon(g)
	if g.kind == "stable" then return Hub.StableIcon() end
	local list = g.list or {}
	local byName = {}
	for _, e in ipairs(list) do if e.name then byName[e.name] = e end end
	local function tex(e, fallback)
		if not e then return fallback end
		return C.SpellIcon(e.bookID or e.id or e.name) or e.icon or fallback
	end
	if g.id == "aspects" then
		local auras = C.Auras("player", "HELPFUL")
		for _, a in ipairs(auras) do
			if a.name and byName[a.name] then return tex(byName[a.name]), a.name end
		end
	elseif g.id == "tracking" then
		local name, trackTex = C.ActiveTracking()
		if name and byName[name] then return tex(byName[name], trackTex), name end
		if trackTex then return trackTex, name end
	end
	local last = lastUsed[g.id]
	if last and byName[last] then return tex(byName[last]), last end
	if list[1] then return tex(list[1]), list[1].name end
	local rep = Hub.REPRESENTATIVE[g.id]
	if rep then return C.SpellIcon(rep), C.SpellName(rep) end
	return nil
end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
local function round(b, size, icon)
	b:SetSize(size, size)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetPoint("CENTER")
	-- Subtler rim (v0.5.15): the icon fills more of the well so the spell art reads.
	t:SetSize(size * 0.80, size * 0.80)
	if b.CreateMaskTexture then
		local m = b:CreateMaskTexture()
		if m then
		m:SetAllPoints(t)
		m:SetTexture(Hub.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		t:AddMaskTexture(m)
		end
	end
	if icon then t:SetTexture(icon) end
	local sh = b:CreateTexture(nil, "ARTWORK")
	sh:SetTexture(Hub.BTN_SHADOW)
	sh:SetAllPoints()
	local gl = b:CreateTexture(nil, "OVERLAY")
	gl:SetTexture(Hub.BTN_GLOSS)
	gl:SetAllPoints()
	if gl.SetBlendMode then gl:SetBlendMode("ADD") end
	local ring = b:CreateTexture(nil, "OVERLAY")
	ring:SetSize(size, size)
	ring:SetPoint("CENTER")
	ring:SetTexture(Hub.BTN_RIM)
	b.icon, b.rim, b.gloss, b.inner = t, ring, gl, sh
	b.glow = Hub.Glow(b, size, 1.08)
	if b.glow and b.glow.SetVertexColor then b.glow:SetVertexColor(1, 0.82, 0.40, 0.45) end
	return t
end

-- Red-ring a circular button (unhappy face, missing aspect, etc.).
function Hub.SetButtonWarn(b, on)
	if not b or not b.rim then return end
	if on then
		b.rim:SetVertexColor(0.95, 0.18, 0.12, 1)
		b.rim:Show()
		b.warn = true
	else
		b.rim:SetVertexColor(1, 1, 1, 1)
		b.warn = false
	end
end

-- Aspects with no aspect up is a warning; tracking off is a choice, not a warning.
function Hub.GroupWarn(g)
	if not g or g.id ~= "aspects" then return false end
	if not g.list or #g.list == 0 then return false end
	local byName = {}
	for _, e in ipairs(g.list) do if e.name then byName[e.name] = true end end
	for _, a in ipairs(C.Auras("player", "HELPFUL")) do
		if a.name and byName[a.name] then return false end
	end
	return true
end

-- Round hover glow (our own soft circle, additive): never a square.
function Hub.Glow(b, size, scale)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetSize(size * (scale or 1.15), size * (scale or 1.15))
	hl:SetPoint("CENTER")
	hl:SetTexture(Hub.GLOW)
	if hl.SetBlendMode then hl:SetBlendMode("ADD") end
	return hl
end

Hub.GROUP_SNIPPET = [[
	if IsShiftKeyDown and IsShiftKeyDown() then return end
	local fly = self:GetFrameRef("flyout")
	if fly:IsShown() then fly:Hide() return end
	local i = 1
	local o = self:GetFrameRef("other1")
	while o do
		o:Hide()
		i = i + 1
		o = self:GetFrameRef("other" .. i)
	end
	fly:Show()
]]

-- Size the face artwork to fill the inner disc. Atlas faces have padding,
-- so they are overscaled into a circular mask the size of the face button.
function Hub.FitFaceArt(tex, kind)
	if not tex then return end
	local scale = (kind == "atlas") and Hub.FACE_ATLAS_SCALE or 1
	if tex.ClearAllPoints then tex:ClearAllPoints() end
	tex:SetSize(Hub.FACE * scale, Hub.FACE * scale)
	tex:SetPoint("CENTER")
end

local function setFace(tex, state)
	local f = Hub.FACES[state]
	tex:SetDesaturated(false)
	if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
	if f and f.atlas then
		if tex.SetAtlas then tex:SetAtlas(f.atlas) end
		Hub.FitFaceArt(tex, "atlas")
	else
		tex:SetTexture(Hub.PAW)
		Hub.FitFaceArt(tex, "paw")
	end
	tex.state = state
end
Hub.SetFace = setFace

local function spellTooltip(self)
	local e = self.entry
	if not e then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, e.bookID or e.id) then
		GameTooltip:Show()
		return
	end
	GameTooltip:SetText(e.name, UI.Accent())
	GameTooltip:Show()
end

local function buildGroup(g)
	local b = CreateFrame("Button", nil, hub, "SecureHandlerClickTemplate")
	round(b, Hub.BTN)
	local a = math.rad(g.angle)
	b:SetPoint("CENTER", hub, "CENTER", math.cos(a) * Hub.BTN_R, math.sin(a) * Hub.BTN_R)
	b:SetFrameLevel((hub:GetFrameLevel() or 1) + 4)
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("_onclick", Hub.GROUP_SNIPPET)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(g.label, UI.Accent())
		local _, name = Hub.GroupIcon(g)
		if name then GameTooltip:AddLine(name, 1, 1, 1) end
		GameTooltip:AddLine("Click to open (" .. #(g.list or {}) .. " spells).", 0.8, 0.8, 0.8)
		GameTooltip:AddLine("Shift-drag around the ring to move (out of combat).", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:RegisterForDrag("LeftButton")
	-- v0.5.26: the follow-the-cursor script exists only while a drag is going on
	-- (it used to run on every button every frame).
	local function followCursor(self)
		if C.InCombat() then self.dragging = false; self:SetScript("OnUpdate", nil); return end
		local ang = Hub.CursorAngle(hub)
		if ang then
			g.angle = ang
			Hub.PlaceButton(g)
		end
	end
	b:SetScript("OnDragStart", function(self)
		if C.InCombat() then return end
		if C.Call(C.Fn("IsShiftKeyDown")) ~= true then return end
		self.dragging = true
		if GameTooltip.Hide then GameTooltip:Hide() end
		self:SetScript("OnUpdate", followCursor)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
		if not self.dragging then return end
		self.dragging = false
		if not C.InCombat() then Hub.SaveAngle(g.id, g.angle or 0) end
	end)
	-- No box: the flyout frame has no textures, just the round buttons.
	local fly = CreateFrame("Frame", nil, hub, "SecureHandlerStateTemplate")
	fly:SetFrameStrata("HIGH")
	fly:Hide()
	fly.buttons = {}
	b:SetFrameRef("flyout", fly)
	b:Hide()
	g.button, g.flyout = b, fly
end

------------------------------------------------------------------------
-- Ammo around the inside of the ring (v0.5.1)
------------------------------------------------------------------------
-- v0.5.2 layout: the ammo TYPE curves along the top of the band between the
-- face and the XP ring (centred at 12 o'clock) and the COUNT along the bottom
-- (centred at 6 o'clock, reading left to right, not upside down). Glyphs are
-- spaced by their measured widths so they never overlap.
Hub.RING_IN = Hub.RING_R - 2.5   -- inner edge of the XP segments
Hub.AMMO_R = 42                  -- mid-band between the smaller face and the XP ring
-- v0.5.19: Friz Quadrata (Fonts\\FRIZQT__.TTF) with a normal outline and
-- a light shadow, in a soft gold. The type label is 1 pt smaller than the
-- count. Size is still picked by fitting, starting at 12 / 11. (v0.5.4
-- used Arial Narrow with a thick outline, and tried 12..9 thick then plain.)
-- On Forever, Friz 13 pt thick measured B = 16.7 px; advances are still
-- measured as width("BB") - width("B") so letters are spaced evenly.
Hub.AMMO_LABEL_FONT = "Fonts\\FRIZQT__.TTF"
Hub.AMMO_COUNT_FONT = "Fonts\\FRIZQT__.TTF"
Hub.AMMO_FONT_PATH = Hub.AMMO_COUNT_FONT
Hub.AMMO_COLOR = { 1, 0.90, 0.58 }  -- soft gold; low ammo stays red
-- { count size, flags, label size }. Label is always a step smaller.
Hub.AMMO_TRIES = {
	{ 12, "OUTLINE", 11 }, { 11, "OUTLINE", 10 },
	{ 10, "OUTLINE", 9 }, { 9, "OUTLINE", 8 },
}
Hub.AMMO_FONT = 12               -- largest count size tried
Hub.AMMO_PAD = 1.5               -- even tracking (advances, not padded widths)
-- Glyph box height: capitals and digits are about 0.72 em, plus the outline.
function Hub.CapHeight(size, flags)
	return size * 0.72 + (flags == "THICKOUTLINE" and 2 or 1)
end
Hub.AMMO_CAP = Hub.CapHeight(Hub.AMMO_FONT, "OUTLINE")
Hub.AMMO_SPAN = 140              -- neither arc covers more than this (v0.5.4: was 170)
Hub.AMMO_MAX = 12                -- glyphs per arc

-- Text and colour for the ring: type "BULLETS" and count "1379" (soft gold),
-- red below the low threshold (v0.5.9, default 250) and at 0; nil when you
-- use no ammo.
-- Returns full text, colour, top text, bottom text.
Hub.AMMO_RED = { 1, 0.25, 0.25 }
function Hub.AmmoText()
	if not (ns.Ammo and C.AmmoNeeded()) then return nil end
	local n, _, _, kind = ns.Ammo.Count()
	local low = C.Num((ns.ModuleDB("ammo") or {}).low) or 250
	local red, gold = Hub.AMMO_RED, Hub.AMMO_COLOR
	if not n then return "NO AMMO", red, "NO AMMO", "0" end
	local top = string.upper(kind or "Ammo")
	local text = top .. " " .. n
	if n == 0 then return text, red, top, "0" end
	if n < low then return text, red, top, tostring(n) end
	return text, gold, top, tostring(n)
end

-- Single-glyph string widths for Friz Quadrata at 13 pt with a thick outline,
-- calibrated to Forever (GetStringWidth("B") = 16.7). A one-letter string
-- carries the outline's padding (about 4 px thick, 2 px plain) on top of the
-- letter's advance, which is why letters spaced by it looked so far apart in
-- v0.5.3. The advance is measured as width("BB") - width("B").
Hub.FRIZ13 = setmetatable({ [" "] = 6, A = 17, B = 16.7, C = 16.5, D = 17.5, E = 15.5, I = 8.5, L = 14.5, M = 20.5, N = 18, O = 18, R = 16.8, S = 15, T = 15, U = 17.5, W = 22,
	["0"] = 14, ["1"] = 10.5, ["2"] = 14, ["3"] = 14, ["4"] = 14.5, ["5"] = 14, ["6"] = 14, ["7"] = 13.5, ["8"] = 14, ["9"] = 14, a = 13 }, { __index = function() return 16 end })
Hub.OUTLINE_PAD = { THICKOUTLINE = 4, OUTLINE = 2 }
-- Approximate advance (no outline padding).
function Hub.ApproxWidth(ch, size, flags)
	local base = Hub.FRIZ13[ch] - (ch == " " and 0 or Hub.OUTLINE_PAD.THICKOUTLINE)
	local w = base * (size or 13) / 13
	if flags == "OUTLINE" and ch ~= " " then w = w - 1 end
	return w
end
Hub.APPROX = setmetatable({}, { __index = function(_, ch) return Hub.ApproxWidth(ch, 13, "THICKOUTLINE") end })

local widthCache = {}
-- v0.5.20: SetFont's result is checked. FontString:SetFont returns false
-- (or leaves GetFont() empty) when the file cannot be used; the glyph then
-- has no font and draws as nothing or a dot. Try the wanted font, then the
-- client's standard font, then Arial Narrow (the v0.5.18 font that worked).
-- Returns the path that took, or nil.
Hub.FONT_FALLBACKS = { _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF" }
local function trySetFont(fs, path, size, flags)
	local ok, res = pcall(fs.SetFont, fs, path, size, flags)
	if not ok or res == false then return false end
	if fs.GetFont then
		local ok2, got = pcall(fs.GetFont, fs)
		if ok2 and (got == nil or got == "") then return false end
	end
	return true
end
function Hub.SetFontSafe(fs, size, flags, path)
	if not (fs and fs.SetFont) then return nil end
	local want = path or Hub.AMMO_FONT_PATH
	if trySetFont(fs, want, size, flags) then fs.huntsmanFont = want; return want end
	for _, alt in ipairs(Hub.FONT_FALLBACKS) do
		if alt ~= want and trySetFont(fs, alt, size, flags) then fs.huntsmanFont = alt; return alt end
	end
	-- Last resort: the addon's own font object (always valid).
	if fs.SetFontObject then pcall(fs.SetFontObject, fs, UI.Font("arc")) end
	fs.huntsmanFont = "fontobject"
	return nil
end
local function setFont(fs, size, flags, path) return Hub.SetFontSafe(fs, size, flags, path) end
local function measureAt(ch, size, flags, path)
	size, flags = size or Hub.AMMO_FONT, flags or "OUTLINE"
	local key = (path or Hub.AMMO_FONT_PATH) .. size .. flags .. ch
	if widthCache[key] then return widthCache[key] end
	local fs = hub and hub.ammoMeasure
	local w
	if fs and fs.GetStringWidth then
		setFont(fs, size, flags, path)
		local function sw(t)
			fs:SetText(t)
			local ok, v = pcall(fs.GetStringWidth, fs)
			return ok and C.Num(v) or nil
		end
		-- Advance: the second copy of a letter adds exactly its advance
		-- (the outline padding is counted once per string).
		local a, b
		if ch == " " then a, b = sw("a a"), sw("aa") else a, b = sw(ch .. ch), sw(ch) end
		w = (a and b) and (a - b) or nil
		if w and w <= 0 then w = b end
	end
	if not w or w <= 0 then return Hub.ApproxWidth(ch, size, flags) end -- not loaded yet: don't cache
	widthCache[key] = w
	return w
end
local function measure(ch) return measureAt(ch) end
Hub.MeasureGlyph = measureAt
-- Raw GetStringWidth of a string at a size (debug only).
function Hub.RawWidth(text, size, flags)
	local fs = hub and hub.ammoMeasure
	if not (fs and fs.GetStringWidth) then return nil end
	setFont(fs, size, flags)
	fs:SetText(text)
	local ok, v = pcall(fs.GetStringWidth, fs)
	return ok and C.Num(v) or nil
end
function Hub.ClearWidths() for k in pairs(widthCache) do widthCache[k] = nil end; if hub then hub.ammoSigOn = nil end end

-- Glyph layout on an arc. opts: r, center (90 = top, 270 = bottom), width
-- (function ch -> px), h (box height), pad, rotate (tangent glyphs; false =
-- upright). Reads left to right in both places: clockwise on the top, anti-
-- clockwise on the bottom, so the bottom text is not upside down.
-- Returns entries { ch, angle, x, y, w, h, rot } and the arc span in degrees.
function Hub.ArcLayout(text, opts)
	opts = opts or {}
	local r = opts.r or Hub.AMMO_R
	local center = opts.center or 90
	local width = opts.width or measure
	local h = opts.h or Hub.AMMO_CAP
	local pad = opts.pad or Hub.AMMO_PAD
	local rotate = opts.rotate ~= false
	local bottom = math.cos(math.rad(center - 90)) < 0
	local chars = {}
	for ch in tostring(text or ""):gmatch(".") do
		if #chars < Hub.AMMO_MAX then chars[#chars + 1] = ch end
	end
	local n = #chars
	local out = {}
	if n == 0 then return out, 0 end
	local ws, total = {}, 0
	for i = 1, n do ws[i] = width(chars[i]); total = total + ws[i] end
	total = total + pad * (n - 1)
	-- Spacing is measured on the edge nearest the centre (the glyph bottoms on
	-- top, the glyph tops on the bottom), so boxes never touch there.
	local rIn = rotate and math.max(r - h / 2, 1) or r
	local s = -total / 2
	for i = 1, n do
		local mid = s + ws[i] / 2
		s = s + ws[i] + pad
		local e = { ch = chars[i], w = ws[i], h = h }
		if rotate then
			local da = math.deg(mid / rIn)
			e.angle = bottom and (center + da) or (center - da)
			local rad = math.rad(e.angle)
			e.x, e.y = math.cos(rad) * r, math.sin(rad) * r
			e.rot = math.rad(bottom and (e.angle - 270) or (e.angle - 90))
		else
			-- Upright: spaced along x (so no overlap) on a gentle arc: a circle
			-- twice as wide as the band's, touching it at 12 / 6 o'clock.
			local x = mid
			local rv = r * (opts.bend or 2)
			local yy = r - (rv - math.sqrt(math.max(rv * rv - x * x, 0)))
			e.x, e.y = x, bottom and -yy or yy
			e.angle = math.deg(math.atan2 and math.atan2(e.y, e.x) or math.atan(e.y, e.x))
			e.rot = 0
		end
		out[i] = e
	end
	local span = math.abs(out[1].angle - out[n].angle)
	return out, span
end

-- Corners of one glyph box (rotated around its centre).
function Hub.GlyphCorners(e)
	local c, s = math.cos(e.rot or 0), math.sin(e.rot or 0)
	local pts = {}
	for _, d in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
		local dx, dy = d[1] * e.w / 2, d[2] * e.h / 2
		pts[#pts + 1] = { e.x + dx * c - dy * s, e.y + dx * s + dy * c }
	end
	return pts
end

local function project(pts, ax, ay)
	local lo, hi = math.huge, -math.huge
	for _, p in ipairs(pts) do
		local v = p[1] * ax + p[2] * ay
		if v < lo then lo = v end
		if v > hi then hi = v end
	end
	return lo, hi
end

-- Separating-axis test for two glyph boxes (true = they overlap).
function Hub.BoxesOverlap(a, b)
	local A, B = Hub.GlyphCorners(a), Hub.GlyphCorners(b)
	for _, P in ipairs({ A, B }) do
		for i = 1, 2 do
			local p1, p2 = P[i], P[i + 1]
			local ax, ay = -(p2[2] - p1[2]), p2[1] - p1[1]
			local alo, ahi = project(A, ax, ay)
			local blo, bhi = project(B, ax, ay)
			if ahi <= blo or bhi <= alo then return false end
		end
	end
	return true
end

-- Does a layout fit cleanly: no two glyphs overlap, every corner inside the
-- band (clear of the face and the XP ring), arc not too long.
function Hub.LayoutProblems(layout, span, others)
	local all = {}
	-- Spaces draw nothing, so only visible glyphs are checked.
	for _, e in ipairs(layout) do if e.ch ~= " " then all[#all + 1] = e end end
	for _, e in ipairs(others or {}) do if e.ch ~= " " then all[#all + 1] = e end end
	for i = 1, #all do
		for j = i + 1, #all do
			if Hub.BoxesOverlap(all[i], all[j]) then return "overlap " .. all[i].ch .. "/" .. all[j].ch end
		end
	end
	for _, e in ipairs(all) do
		for _, p in ipairs(Hub.GlyphCorners(e)) do
			local d = math.sqrt(p[1] * p[1] + p[2] * p[2])
			if d < Hub.FACE / 2 + 2 then return "touches face" end
			if d > Hub.RING_IN - 1 then return "touches ring" end
		end
	end
	if (span or 0) > Hub.AMMO_SPAN then return "too long" end
	return nil
end

function Hub.CanRotate()
	local fs = hub and hub.ammoMeasure
	return fs ~= nil and type(fs.SetRotation) == "function"
end

-- Both arcs, with rotation if the client has FontString:SetRotation (and you
-- did not turn it off), else upright glyphs.
function Hub.AmmoLayout(top, bottom, rotate, width, h, pad, widthBottom, hBottom)
	local tl, ts = Hub.ArcLayout(top, { center = 90, rotate = rotate, width = width, h = h, pad = pad })
	if not rotate and Hub.LayoutProblems(tl, ts) then
		-- Upright glyphs on a wide word: close them up and bend the ends in.
		for _, try in ipairs({ { 0.5, 1.6 }, { 0.25, 1.3 }, { 0, 1.1 } }) do
			tl, ts = Hub.ArcLayout(top, { center = 90, rotate = false, pad = math.min(try[1], pad or try[1]), bend = try[2], width = width, h = h })
			if not Hub.LayoutProblems(tl, ts) then break end
		end
	end
	local bl, bs = Hub.ArcLayout(bottom, { center = 270, rotate = rotate, width = widthBottom or width, h = hBottom or h, pad = pad })
	return tl, bl, ts, bs
end

-- Biggest font that fits both arcs cleanly. Glyphs along the arc first (when
-- the client can rotate text and you did not turn it off), then upright.
-- Returns tl, bl, ts, bs, countSize, flags, rotate, problem, labelSize.
function Hub.FitAmmo(top, bottom, canRotate, widthAt)
	widthAt = widthAt or measureAt
	local modes = canRotate and { true, false } or { false }
	local last
	for _, rotate in ipairs(modes) do
		for _, try in ipairs(Hub.AMMO_TRIES) do
			local size, flags, labelSize = try[1], try[2], try[3] or math.max(try[1] - 1, 8)
			do
				local wLabel = function(ch) return widthAt(ch, labelSize, flags) end
				local wCount = function(ch) return widthAt(ch, size, flags) end
				local hLabel, hCount = Hub.CapHeight(labelSize, flags), Hub.CapHeight(size, flags)
				local tl, bl, ts, bs = Hub.AmmoLayout(top, bottom, rotate, wLabel, hLabel, Hub.AMMO_PAD, wCount, hCount)
				local problem = Hub.LayoutProblems(tl, ts, bl) or Hub.LayoutProblems(bl, bs)
				if not problem then return tl, bl, ts, bs, size, flags, rotate, nil, labelSize end
				last = { tl, bl, ts, bs, size, flags, rotate, problem, labelSize }
			end
		end
	end
	return unpack(last)
end

local function placeArc(pool, layout, col, size, flags, path)
	for i, fs in ipairs(pool) do
		local e = layout[i]
		if e then
			setFont(fs, size, flags, path)
			fs:ClearAllPoints()
			-- v0.5.19 boxed each glyph to its advance and cap height. Both are
			-- smaller than the rendered string (outline padding, line height),
			-- so the client truncated every letter to an ellipsis: dots. A
			-- width / height of 0 lets the FontString size itself to the text.
			if fs.SetWidth then fs:SetWidth(0) end
			if fs.SetHeight then fs:SetHeight(0) end
			if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
			if fs.SetWordWrap then fs:SetWordWrap(false) end
			if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
			if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0.8) end
			fs:SetPoint("CENTER", hub.ringHit, "CENTER", e.x, e.y)
			fs:SetText(e.ch)
			fs:SetTextColor(col[1], col[2], col[3], 1)
			if fs.SetRotation then pcall(fs.SetRotation, fs, e.rot or 0) end
			fs:Show()
		else
			fs:Hide()
		end
	end
end

-- Optical centring for the food count: half the measured outline padding,
-- clamped to 0..3 px. Anchor stays CENTER to CENTER.
function Hub.CountNudge(fs)
	if not (fs and fs.GetStringWidth and fs.GetText) then return 0 end
	local text = fs:GetText()
	if type(text) ~= "string" or text == "" then return 0 end
	local function sw(s)
		fs:SetText(s)
		local ok, v = pcall(fs.GetStringWidth, fs)
		return ok and C.Num(v) or nil
	end
	local one, two = sw(text), sw(text .. text)
	fs:SetText(text)
	if not (one and two) or one <= 0 then return 0 end
	local pad = one - (two - one)
	if pad <= 0 then return 0 end
	return math.min(pad / 2, 3)
end
function Hub.CenterCount(badge)
	local fs = badge and badge.count
	if not fs then return end
	local dx = Hub.CountNudge(fs)
	fs:ClearAllPoints()
	fs:SetPoint("CENTER", badge, "CENTER", dx, Hub.FOOD_BADGE_TEXT_Y)
	badge.countNudge = dx
end

function Hub.DrawAmmo()
	if not hub or not hub.ammoTop then return end
	local text, col, top, bottom
	if ns.AmmoOnHub() then text, col, top, bottom = Hub.AmmoText() end
	if not text and UI.IsUnlocked() and ns.AmmoOnHub() then text, col, top, bottom = "BULLETS 1379", Hub.AMMO_COLOR, "BULLETS", "1379" end -- sample
	local m = ns.ModuleDB("hub") or {}
	-- v0.5.26: the arc text is laid out again only when its inputs change (it
	-- used to be rebuilt on every hub redraw: glyph measuring and SetText per letter).
	local canRotate = Hub.CanRotate() and m.ammoRotate ~= false
	if hub.ammoSigOn and hub.ammoSigText == text and hub.ammoSigCol == col and hub.ammoSigRot == canRotate then return end
	hub.ammoSigOn, hub.ammoSigText, hub.ammoSigCol, hub.ammoSigRot = true, text, col, canRotate
	local tl, bl, ts, bs, size, flags, rotate, problem, labelSize = Hub.FitAmmo(top or "", bottom or "", canRotate)
	if problem and text then
		-- Nothing fitted (should not happen): never draw overlapping glyphs;
		-- keep the count, drop the type (it is in the ring tooltip).
		tl, ts = {}, 0
		bl, bs = Hub.ArcLayout(bottom or "", { center = 270, rotate = rotate, width = function(ch) return measureAt(ch, 9, "OUTLINE") end, h = Hub.CapHeight(9, "OUTLINE") })
		size, flags, labelSize = 9, "OUTLINE", 8
	end
	local gold = col or Hub.AMMO_COLOR
	placeArc(hub.ammoTop, tl, gold, labelSize or ((size or 12) - 1), flags, Hub.AMMO_LABEL_FONT)
	placeArc(hub.ammoBottom, bl, gold, size, flags, Hub.AMMO_COUNT_FONT)
	hub.ammoText = text
	hub.ammoInfo = { top = #tl > 0 and top or nil, bottom = bottom, rotate = rotate, topSpan = ts, bottomSpan = bs, problem = text and problem or nil, size = size, flags = flags, labelSize = labelSize }
end

-- One line for /huntsman debug.
function Hub.AmmoDebug()
	local i = hub and hub.ammoInfo or {}
	local fs = hub and hub.ammoMeasure
	return "FontString:SetRotation " .. (fs and type(fs.SetRotation) == "function" and "yes" or "no") ..
		", glyphs " .. (i.rotate and "along the arc" or "upright") ..
		", font " .. tostring(i.size) .. " " .. tostring(i.flags) ..
		", file " .. tostring(hub and hub.ammoBottom and hub.ammoBottom[1] and hub.ammoBottom[1].huntsmanFont or "?") ..
		", top \"" .. (i.top or "(hidden)") .. "\" " .. string.format("%.0f", i.topSpan or 0) .. " deg" ..
		", bottom \"" .. (i.bottom or "(none)") .. "\" " .. string.format("%.0f", i.bottomSpan or 0) .. " deg" ..
		", 13 thick: B " .. string.format("%.1f", Hub.RawWidth("B", 13, "THICKOUTLINE") or 0) .. " BB " .. string.format("%.1f", Hub.RawWidth("BB", 13, "THICKOUTLINE") or 0) ..
		(i.size and (", advance of B at " .. i.size .. " " .. string.format("%.1f", measureAt("B", i.size, i.flags))) or "") ..
		(i.problem and (", problem: " .. i.problem) or ", fits")
end

-- Stable portrait tooltip: the whole roster record (Stable.Describe).
function Hub.PortraitLines(e)
	if not e or not e.pet then return {} end
	local text = ns.Stable and ns.Stable.Describe(e.pet) or tostring(e.name)
	local lines = {}
	for l in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
	return lines
end

local function portraitTooltip(self)
	local lines = Hub.PortraitLines(self.entry)
	if #lines == 0 then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(lines[1], 1, 1, 1)
	for i = 2, #lines do GameTooltip:AddLine(lines[i], 1, 1, 1, true) end
	GameTooltip:Show()
end

local function portraitButton(g, i)
	local fly = g.flyout
	local sb = fly.buttons[i]
	if sb then return sb end
	sb = CreateFrame("Button", nil, fly)
	round(sb, Hub.FLY_BTN)
	-- Active pet: a class-coloured ring behind the portrait.
	local mark = sb:CreateTexture(nil, "BACKGROUND")
	mark:SetSize(Hub.FLY_BTN * 1.25, Hub.FLY_BTN * 1.25)
	mark:SetPoint("CENTER")
	mark:SetTexture(Hub.GLOW)
	mark:SetVertexColor(UI.Accent())
	mark:Hide()
	sb.mark = mark
	sb:SetScript("OnEnter", portraitTooltip)
	sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	fly.buttons[i] = sb
	return sb
end

local function flyButton(g, i)
	if g.kind == "stable" then return portraitButton(g, i) end
	local fly = g.flyout
	local sb = fly.buttons[i]
	if sb then return sb end
	sb = CreateFrame("Button", nil, fly, "SecureActionButtonTemplate")
	round(sb, Hub.FLY_BTN)
	sb:RegisterForClicks("AnyUp", "AnyDown")
	local cd = CreateFrame("Cooldown", nil, sb, "CooldownFrameTemplate")
	cd:SetAllPoints(sb.icon)
	if cd.SetDrawEdge then cd:SetDrawEdge(false) end
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	if cd.SetUseCircularEdge then cd:SetUseCircularEdge(true) end
	if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.7) end
	sb.cooldown = cd
	sb:SetScript("OnEnter", spellTooltip)
	sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Clicking a spell closes the flyout (secure wrapper, works in combat).
	local wrap = C.Fn("SecureHandlerWrapScript")
	if wrap then pcall(wrap, sb, "OnClick", fly, "return nil, true", "owner:Hide()") end
	fly.buttons[i] = sb
	return sb
end

local function layoutFlyout(g, n)
	local fly, b = g.flyout, g.button
	local dir = Hub.Direction(g, mdb and mdb.flyout or "auto")
	local step, pad = Hub.FLY_BTN + 4, 4
	local long = n * step + pad
	local short = Hub.FLY_BTN + pad * 2
	if hub and hub.GetCenter and b then
		local hx, hy = hub:GetCenter()
		if type(hx) == "number" then
			local rad = math.rad(g.angle or 0)
			local ox = hx + math.cos(rad) * Hub.BTN_R
			local oy = hy + math.sin(rad) * Hub.BTN_R
			local sw = _G.GetScreenWidth and _G.GetScreenWidth()
			local sh = _G.GetScreenHeight and _G.GetScreenHeight()
			if type(sw) == "number" and type(sh) == "number" then
				dir = Hub.ClampFlyoutDir(dir, ox, oy, long + Hub.BTN / 2 + 4, short, sw, sh)
			end
		end
	end
	fly:ClearAllPoints()
	if dir == "left" then
		fly:SetPoint("RIGHT", b, "LEFT", -2, 0); fly:SetSize(long, short)
	elseif dir == "up" then
		fly:SetPoint("BOTTOM", b, "TOP", 0, 2); fly:SetSize(short, long)
	elseif dir == "down" then
		fly:SetPoint("TOP", b, "BOTTOM", 0, -2); fly:SetSize(short, long)
	else
		fly:SetPoint("LEFT", b, "RIGHT", 2, 0); fly:SetSize(long, short)
	end
	for i = 1, n do
		local sb = fly.buttons[i]
		sb:ClearAllPoints()
		local o = pad + (i - 1) * step + Hub.FLY_BTN / 2
		if dir == "left" then sb:SetPoint("CENTER", fly, "RIGHT", -o, 0)
		elseif dir == "up" then sb:SetPoint("CENTER", fly, "BOTTOM", 0, o)
		elseif dir == "down" then sb:SetPoint("CENTER", fly, "TOP", 0, -o)
		else sb:SetPoint("CENTER", fly, "LEFT", o, 0) end
	end
	g.dir = dir
end
Hub.LayoutFlyout = layoutFlyout

-- Rebuild every flyout from the spells you know. Out of combat only (queued).
function Hub.Rebuild()
	if not hub then return end
	ns.OutOfCombat("hub:rebuild", function()
		local shown = {}
		for _, g in ipairs(Hub.GROUPS) do
			g.list = Hub.Contents(g)
			local n = math.min(#g.list, Hub.FLY_MAX)
			for i = 1, n do
				local e, sb = g.list[i], flyButton(g, i)
				sb.entry = e
				if g.kind == "stable" then
					sb.mark:SetShown(e.active)
				else
					sb:SetAttribute("type", "spell")
					sb:SetAttribute("spell", e.name)
				end
				if e.icon then sb.icon:SetTexture(e.icon) end
				sb:Show()
			end
			for i = n + 1, #g.flyout.buttons do
				local sb = g.flyout.buttons[i]
				sb.entry = nil
				if g.kind ~= "stable" then sb:SetAttribute("type", nil); sb:SetAttribute("spell", nil) end
				sb:Hide()
			end
			if n > 0 then
				layoutFlyout(g, n)
				g.button:Show()
				shown[#shown + 1] = g
			else
				g.flyout:Hide()
				g.button:Hide()
			end
		end
		-- Each group button can close the others' flyouts.
		for _, g in ipairs(Hub.GROUPS) do
			local k = 0
			for _, o in ipairs(Hub.GROUPS) do
				if o ~= g then k = k + 1; g.button:SetFrameRef("other" .. k, o.flyout) end
			end
		end
		Hub.shownGroups = shown
		Hub.LayoutShown(shown)
		for _, g in ipairs(shown) do
			layoutFlyout(g, math.min(#g.list, Hub.FLY_MAX))
		end
		Hub.UpdateIcons()
		Hub.UpdateCooldowns()
	end)
end

function Hub.UpdateIcons()
	for _, g in ipairs(Hub.GROUPS) do
		if g.button and g.list and #g.list > 0 then
			local icon, iconName = Hub.GroupIcon(g)
			if icon and g.button.icon.lastTex ~= icon then g.button.icon.lastTex = icon; g.button.icon:SetTexture(icon) end
			g.iconName = iconName
			Hub.SetButtonWarn(g.button, Hub.GroupWarn(g))
		end
	end
end

function Hub.UpdateCooldowns()
	for _, g in ipairs(Hub.GROUPS) do
		if g.flyout and g.kind ~= "stable" then
			for _, sb in ipairs(g.flyout.buttons) do
				if sb.entry and sb.cooldown then
					local start, dur = C.SpellCooldownRaw(sb.entry.name)
					local running = start and dur and dur > 1.5
					-- only touch the swipe when the cooldown itself changed
					if running then
						if sb.cdStart ~= start or sb.cdDur ~= dur then sb.cdStart, sb.cdDur = start, dur; sb.cooldown:SetCooldown(start, dur) end
					elseif sb.cdStart ~= false then
						sb.cdStart, sb.cdDur = false, nil
						if sb.cooldown.Clear then sb.cooldown:Clear() end
					end
				end
			end
		end
	end
end

-- Last clean values for the current pet: if the game hides them (secret
-- in combat), the ring and face keep the last known state.
local last = {}
Hub.last = last
------------------------------------------------------------------------
-- v0.5.5: no pet? The face calls or revives it.
------------------------------------------------------------------------
Hub.CALL_PET, Hub.REVIVE_PET, Hub.DISMISS_PET = 883, 982, 2641

-- v0.5.10: Ctrl-right-click = release (abandon) the pet. Permanent, so it
-- always asks first: the game's own "ABANDON_PET" confirm when the client
-- has it, else Huntsman's Yes / No popup; only Yes calls PetAbandon().
-- Out of combat, with a pet out; otherwise nothing happens.
Hub.release = {} -- for debug: last result and which confirm was used
function Hub.CanRelease()
	return C.HasPet() and C.Fn("PetAbandon") ~= nil
end
function Hub.ReleaseConfirmed()
	if C.InCombat() or not C.HasPet() then Hub.release.result = "accepted, but in combat / no pet: nothing"; return false end
	local f = C.Fn("PetAbandon")
	if not f then return false end
	local ok = pcall(f)
	Hub.release.result = ok and "released" or "PetAbandon failed"
	return ok
end
function Hub.ReleaseClick()
	if C.InCombat() then Hub.release.result = "in combat: ignored"; return "combat" end
	if not Hub.CanRelease() then Hub.release.result = "no pet: ignored"; return "nopet" end
	local dialogs = _G.StaticPopupDialogs
	local show = C.Fn("StaticPopup_Show")
	if type(dialogs) ~= "table" or not show then Hub.release.result = "no popup on this client: not released"; return "nopopup" end
	if type(dialogs.ABANDON_PET) == "table" then
		Hub.release.confirm, Hub.release.result = "game ABANDON_PET", "asked"
		show("ABANDON_PET")
		return "game"
	end
	if not dialogs.HUNTSMAN_RELEASE_PET then
		dialogs.HUNTSMAN_RELEASE_PET = {
			text = "Release %s? This is permanent: the pet is gone for good.",
			button1 = _G.YES or "Yes", button2 = _G.NO or "No",
			OnAccept = function() Hub.ReleaseConfirmed() end,
			timeout = 0, whileDead = false, hideOnEscape = true, showAlert = true,
		}
	end
	Hub.release.confirm, Hub.release.result = "Huntsman popup", "asked"
	local name = C.Str(C.Call(C.Fn("UnitName"), "pet")) or "your pet"
	show("HUNTSMAN_RELEASE_PET", name)
	return "own"
end

-- v0.5.8: right-click = Dismiss Pet, only with a pet out ([pet]). Empty
-- (but set) when not known, so a right-click never falls back to the
-- left-click macro.
function Hub.DismissMacro(dismiss)
	if not dismiss then return "" end
	return "/cast [pet] " .. dismiss
end

-- The face macro, from its parts (all optional):
--   call / revive: spell names you know; dead: your pet is dead (out of
--   sight too); feed: "/cast Feed Pet\n/use bag slot".
-- [@pet,dead] is a dead pet you can still see; [nopet] covers no pet out,
-- and also a dead pet that is gone, where only the dead flag can tell.
-- Feeding never runs in combat: /stopmacro [combat] guards it.
function Hub.FaceMacro(call, revive, dead, feed)
	local m = ""
	if call and revive then m = "/cast [@pet,dead] " .. revive .. "; [nopet] " .. (dead and revive or call)
	elseif call then m = "/cast [nopet] " .. call
	elseif revive then m = "/cast [@pet,dead][nopet] " .. revive end
	if feed then m = (m ~= "" and (m .. "\n") or "") .. "/stopmacro [nopet][@pet,dead][combat]\n" .. feed end
	return m
end

-- Same composition in the secure environment, so a pet that dies in combat
-- switches the face to Revive Pet without any insecure attribute change.
-- State: dead (a dead pet unit), none (no pet unit), alive.
Hub.PETSTATE_SNIPPET = [[
	local dead = self:GetAttribute("huntsman-petdead")
	if newstate == "dead" then dead = 1 elseif newstate == "alive" then dead = nil end
	self:SetAttribute("huntsman-petdead", dead)
	local c, r, f = self:GetAttribute("huntsman-call"), self:GetAttribute("huntsman-revive"), self:GetAttribute("huntsman-feed")
	local m = ""
	if c and r then
		m = "/cast [@pet,dead] " .. r .. "; [nopet] " .. (dead and r or c)
	elseif c then
		m = "/cast [nopet] " .. c
	elseif r then
		m = "/cast [@pet,dead][nopet] " .. r
	end
	if f then
		if m ~= "" then m = m .. "\n" end
		m = m .. "/stopmacro [nopet][@pet,dead][combat]\n" .. f
	end
	self:SetAttribute("macrotext", m)
	if m ~= "" then self:SetAttribute("type", "macro") else self:SetAttribute("type", nil) end
]]
Hub.PETSTATE_COND = "[@pet,dead] dead; [nopet] none; alive"

-- Name of a pet spell you know, or nil.
local function knownName(id)
	if C.SpellKnown(id) ~= true then return nil end
	local n = C.SpellNameRank(id)
	return n
end

-- Is your pet dead? true / false. With a pet unit, the unit says. With none,
-- only a death we actually saw counts (v0.5.7): the pet unit dead
-- (UNIT_HEALTH / UNIT_PET), or the game's "Your pet is dead" error after a
-- Call Pet. No pet out and nothing seen = alive, so the face calls it.
-- (v0.5.5-0.5.6 also treated "Revive Pet usable" as dead; on Forever it is
-- usable with any dismissed pet, so the face wrongly offered Revive Pet.)
-- Saved as chardb.petDied; the old petDead key is dropped on load.
function Hub.PetDead()
	local cdb = ns.chardb
	if C.HasPet() then
		local d = C.IsDead("pet") == true
		if cdb then cdb.petDied = d or nil end
		return d
	end
	return (cdb and cdb.petDied) == true
end

function Hub.SetPetDead(v)
	if ns.chardb then ns.chardb.petDied = v and true or nil end
	Hub.UpdateFaceAction()
	Hub.Draw()
end

-- What a click does with no pet: "call", "revive" or nil; and the spell name.
function Hub.SummonAction()
	local call, revive = knownName(Hub.CALL_PET), knownName(Hub.REVIVE_PET)
	if Hub.PetDead() then
		if revive then return "revive", revive end
		return nil
	end
	if call then return "call", call end
	if revive then return "revive", revive end
	return nil
end

-- Writes the face's secure attributes. Out of combat only (queued).
function Hub.UpdateFaceAction()
	if not hub or not hub.face then return end
	ns.OutOfCombat("hub:faceaction", function()
		local face = hub.face
		local call, revive = knownName(Hub.CALL_PET), knownName(Hub.REVIVE_PET)
		local dead = Hub.PetDead()
		local feed
		if ns.Feed and ns.IsModuleWanted("feed") and C.HasPet() then
			local food = ns.Feed.Current()
			if food and food.bag and food.slot then feed = "/cast " .. (C.SpellNameRank(6991) or "Feed Pet") .. "\n/use " .. food.bag .. " " .. food.slot end
		end
		face:SetAttribute("huntsman-call", call)
		face:SetAttribute("huntsman-revive", revive)
		face:SetAttribute("huntsman-feed", feed)
		face:SetAttribute("huntsman-petdead", dead and 1 or nil)
		local m = Hub.FaceMacro(call, revive, dead, feed)
		face:SetAttribute("macrotext", m ~= "" and m or nil)
		face:SetAttribute("type", m ~= "" and "macro" or nil)
		face.macro = m
		local dismiss = knownName(Hub.DISMISS_PET)
		face:SetAttribute("type2", "macro")
		face:SetAttribute("macrotext2", Hub.DismissMacro(dismiss))
		face.macro2 = Hub.DismissMacro(dismiss)
		-- v0.5.10: Shift-left-click = Growl autocast fix only (never feeds;
		-- empty but set when there is nothing to do, so it never falls back
		-- to the feed click). Ctrl-right-click = release (asks first, see
		-- Hub.ReleaseClick); its secure action is empty so it never dismisses.
		local growl = ns.Growl and ns.Growl.ShiftMacro and ns.Growl.ShiftMacro() or ""
		face:SetAttribute("shift-type1", "macro")
		face:SetAttribute("shift-macrotext1", growl)
		face.shiftMacro = growl
		face:SetAttribute("ctrl-type2", "macro")
		face:SetAttribute("ctrl-macrotext2", "")
	end)
end

local function petSnapshot()
	local s = { has = C.HasPet() }
	if not s.has then for k in pairs(last) do last[k] = nil end; return s end
	s.name = C.Str(C.Call(C.Fn("UnitName"), "pet"))
	if s.name and last.name and s.name ~= last.name then for k in pairs(last) do last[k] = nil end end
	last.name = s.name or last.name
	s.level = C.Num((C.Call(C.Fn("UnitLevel"), "pet")))
	s.cur, s.max = C.PetXP()
	s.happiness, s.damagePct, s.loyaltyRate = C.PetHappiness()
	s.loyalty = C.PetLoyalty()
	s.tpTotal, s.tpUsed = C.PetTrainingPoints()
	for _, k in ipairs({ "level", "cur", "max", "happiness", "damagePct", "loyaltyRate", "loyalty", "tpTotal", "tpUsed" }) do
		if s[k] ~= nil then last[k] = s[k] else s[k] = last[k] end
	end
	return s
end
Hub.Snapshot = petSnapshot

function Hub.AddAmmoLines()
	if not (ns.AmmoOnHub() and ns.Ammo and ns.Ammo.TooltipLines) then return end
	for i, l in ipairs(ns.Ammo.TooltipLines()) do GameTooltip:AddLine(l, i == 1 and 1 or 0.8, i == 1 and 1 or 0.8, i == 1 and 1 or 0.8, true) end
end

function Hub.RingTooltip(self)
	local s = petSnapshot()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not s.has then
		GameTooltip:SetText("No pet", UI.Accent())
		Hub.AddAmmoLines()
		GameTooltip:Show()
		return
	end
	GameTooltip:SetText((type(s.name) == "string" and s.name or "Pet") .. (s.level and ("  level " .. s.level) or ""), UI.Accent())
	local frac, state = Hub.Fill(true, s.cur, s.max)
	if state == "max" then
		GameTooltip:AddLine("Max level", 1, 1, 1)
	elseif state == "xp" then
		GameTooltip:AddLine(string.format("XP %d / %d (%d%%)", s.cur, s.max, math.floor(frac * 100)), 1, 1, 1)
	else
		GameTooltip:AddLine("XP unknown", 0.8, 0.8, 0.8)
	end
	if s.tpTotal then
		GameTooltip:AddLine(string.format("Training points: %d unspent of %d", math.max(s.tpTotal - (s.tpUsed or 0), 0), s.tpTotal), 1, 1, 1)
	end
	Hub.AddAmmoLines()
	if ns.Speed and ns.Speed.Lines then
		local sl = ns.Speed.Lines()
		if sl then
			for i, l in ipairs(sl) do
				GameTooltip:AddLine(l, i == 1 and 1 or 0.8, i == 1 and 1 or 0.8, i == 1 and 1 or 0.8, true)
			end
		end
	end
	GameTooltip:Show()
end

function Hub.SpeedLines()
	return ns.Speed and ns.Speed.Lines and ns.Speed.Lines() or nil
end

-- Lines for the face tooltip (tests read them).
function Hub.FaceLines()
	local s = petSnapshot()
	local lines = {}
	if not s.has then
		local act, name = Hub.SummonAction()
		if act == "revive" then
			lines[1] = Hub.PetDead() and "Your pet is dead" or "No pet"
			lines[2] = "Click: " .. name
		elseif act == "call" then
			lines[1] = "No pet"
			lines[2] = "Click: " .. name
		else
			lines[1] = "No pet"
		end
		return lines
	end
	local f = Hub.FACES[Hub.FaceState(true, s.happiness)]
	lines[1] = (f and f.text or "Happiness unknown") .. (s.damagePct and (" - pet does " .. s.damagePct .. "% damage") or "")
	if s.loyalty then
		local rate = type(s.loyaltyRate) == "number" and (s.loyaltyRate > 0 and " (gaining)" or (s.loyaltyRate < 0 and " (losing)" or "")) or ""
		lines[#lines + 1] = s.loyalty .. rate
	end
	local growlLines = ns.Growl and ns.Growl.FaceLines and ns.Growl.FaceLines()
	if C.InCombat() then
		lines[#lines + 1] = "Feeding is disabled in combat."
	elseif not (ns.Feed and ns.IsModuleWanted("feed")) then
		lines[#lines + 1] = "Feeding: turn on the Feed button module."
	else
		local food = ns.Feed.Current()
		if food then
			lines[#lines + 1] = "Click: feed " .. tostring(food.name or ("item " .. food.itemID)) .. " (" .. tostring(food.count) .. " in bags)" .. (food.lastResort and ", cooking meat as a last resort" or "")
		else
			lines[#lines + 1] = ns.Feed.Advice and ns.Feed.Advice() or "No food your pet eats."
		end
	end
	if knownName(Hub.DISMISS_PET) then lines[#lines + 1] = "Right-click: " .. knownName(Hub.DISMISS_PET) end
	if growlLines then for _, l in ipairs(growlLines) do lines[#lines + 1] = l end end
	if Hub.CanRelease() then lines[#lines + 1] = "Ctrl-right-click: Release pet" end
	return lines
end

function Hub.Draw()
	if not hub then return end
	local t0 = ns.prof.on and ns.ProfNow()
	Hub.DrawNow()
	if t0 then ns.ProfAdd("hub:draw", t0) end
end

function Hub.DrawNow()
	local s = petSnapshot()
	local sample = not s.has and UI.IsUnlocked()
	local frac
	if sample then frac = 0.6 else frac = Hub.Fill(s.has, s.cur, s.max) end
	hub.xpFrac = frac
	hub.lit = Hub.LitSegments(frac)
	Hub.DrawXP()
	local faceState = sample and "happy" or Hub.FaceState(s.has, s.happiness)
	setFace(hub.face.icon, faceState)
	hub.face.action = nil
	if not s.has and not sample then
		-- No pet: show the spell a click will cast (round-masked), else the paw.
		local act, name = Hub.SummonAction()
		local icon = act and C.SpellIcon(act == "revive" and Hub.REVIVE_PET or Hub.CALL_PET)
		if icon then
			hub.face.icon:SetTexture(icon)
			hub.face.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			Hub.FitFaceArt(hub.face.icon, "spell")
			hub.face.icon.state = act
		end
		hub.face.action = act
	end
	if hub.face.growlMark then
		local wrong = s.has and ns.Growl and ns.Growl.Wrong and ns.Growl.Wrong() or false
		hub.face.growlMark:SetShown(wrong and true or false)
	end
	-- Red rim on the face when the pet is unhappy or dead (Revive showing).
	if hub.face.rim then
		local warn = (not sample) and (faceState == "unhappy" or hub.face.action == "revive")
		Hub.SetButtonWarn(hub.face, warn)
		hub.face.rim:SetShown(warn and true or false)
	end
	local food = ns.Feed and ns.Feed.Current and ns.Feed.Current()
	local showFood = food and s.has and true or false
	local badge = hub.foodBadge
	if badge and badge.count then
		local txt = showFood and tostring(food.count) or ""
		if badge.count:GetText() ~= txt then -- re-centre only when the number changed
			badge.count:SetText(txt)
			Hub.CenterCount(badge)
		end
	end
	if badge and badge.SetShown then badge:SetShown(showFood) end
	-- Dim when a click does nothing: in combat with a pet (no feeding), or
	-- no pet and no Call / Revive Pet known. Summoning works in combat.
	local idle = (s.has and C.InCombat()) or (not s.has and not hub.face.action)
	-- v0.5.7: the face is a secure button; touch its alpha only out of
	-- combat, and dim the icon texture (never protected) in combat.
	if C.InCombat() then
		hub.face.icon:SetAlpha(idle and 0.6 or 1)
	else
		hub.face.icon:SetAlpha(1)
		hub.face:SetAlpha(idle and 0.6 or 1)
	end
	Hub.DrawAmmo()
	Hub.DrawSpeed()
end


-- Place a circular track, a soft glow, and n ticks at radius r.
function Hub.BuildRing(parent, n, r, tickW, tickH)
	local glow = parent:CreateTexture(nil, "BACKGROUND")
	glow:SetTexture(Hub.RING_GLOW)
	local pad = 18
	glow:SetSize(r * 2 + pad, r * 2 + pad)
	glow:SetPoint("CENTER")
	local track = parent:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(Hub.RING_TRACK)
	track:SetSize(r * 2 + 10, r * 2 + 10)
	track:SetPoint("CENTER")
	local segs = {}
	for i = 1, n do
		local seg = parent:CreateTexture(nil, "ARTWORK")
		seg:SetTexture(Hub.RING_TICK)
		seg:SetSize(tickW, tickH)
		local a = Hub.SegmentAngle(i, n)
		local rad = math.rad(a)
		seg:SetPoint("CENTER", parent, "CENTER", math.cos(rad) * r, math.sin(rad) * r)
		if seg.SetRotation then seg:SetRotation(rad) end
		segs[i] = seg
	end
	return segs, track, glow
end

-- Smooth speed ring: a full gold gradient texture revealed by a cooldown
-- swipe (clockwise from 12 o'clock), a dim track, a soft glow, and a spark
-- at the leading edge. No ticks or dashes.
function Hub.BuildSpeed(parent)
	local size = Hub.SPEED_R * 2 + 12
	local track = parent:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(Hub.SPEED_TRACK)
	track:SetSize(size, size)
	track:SetPoint("CENTER")
	local glow = parent:CreateTexture(nil, "BACKGROUND")
	glow:SetTexture(Hub.SPEED_GLOW)
	glow:SetSize(size + 18, size + 18)
	glow:SetPoint("CENTER")
	if glow.SetBlendMode then glow:SetBlendMode("ADD") end
	local hold = CreateFrame("Frame", nil, parent)
	hold:SetSize(size, size)
	hold:SetPoint("CENTER")
	local fill = hold:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetTexture(Hub.SPEED_FILL)
	local cd = CreateFrame("Cooldown", nil, hold, "CooldownFrameTemplate")
	cd:SetAllPoints()
	if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	if cd.SetDrawEdge then cd:SetDrawEdge(false) end
	if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
	if cd.SetSwipeTexture then cd:SetSwipeTexture(Hub.SPEED_FILL) end
	if cd.SetSwipeColor then cd:SetSwipeColor(1, 1, 1, 1) end
	if cd.SetReverse then cd:SetReverse(true) end
	if cd.SetFrameStrata then cd:SetFrameStrata("MEDIUM") end
	local spark = parent:CreateTexture(nil, "OVERLAY")
	spark:SetTexture(Hub.SPEED_SPARK)
	spark:SetSize(Hub.SPEED_SPARK_SIZE, Hub.SPEED_SPARK_SIZE)
	spark:SetPoint("CENTER", parent, "CENTER", 0, Hub.SPEED_R)
	if spark.SetBlendMode then spark:SetBlendMode("ADD") end
	return track, glow, fill, cd, spark, hold
end

-- Smooth XP ring: green-to-gold gradient, same swipe technique as the
-- speed ring, at the inner radius. No ticks or dashes.
function Hub.BuildXP(parent)
	local size = Hub.RING_R * 2 + 20
	local track = parent:CreateTexture(nil, "BACKGROUND")
	track:SetTexture(Hub.XP_TRACK)
	track:SetSize(size, size)
	track:SetPoint("CENTER")
	local glow = parent:CreateTexture(nil, "BACKGROUND")
	glow:SetTexture(Hub.XP_GLOW)
	glow:SetSize(size + 16, size + 16)
	glow:SetPoint("CENTER")
	if glow.SetBlendMode then glow:SetBlendMode("ADD") end
	local hold = CreateFrame("Frame", nil, parent)
	hold:SetSize(size, size)
	hold:SetPoint("CENTER")
	local fill = hold:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetTexture(Hub.XP_FILL)
	local cd = CreateFrame("Cooldown", nil, hold, "CooldownFrameTemplate")
	cd:SetAllPoints()
	if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
	if cd.SetDrawBling then cd:SetDrawBling(false) end
	if cd.SetDrawEdge then cd:SetDrawEdge(false) end
	if cd.SetDrawSwipe then cd:SetDrawSwipe(true) end
	if cd.SetSwipeTexture then cd:SetSwipeTexture(Hub.XP_FILL) end
	if cd.SetSwipeColor then cd:SetSwipeColor(1, 1, 1, 1) end
	if cd.SetReverse then cd:SetReverse(true) end
	if cd.SetFrameStrata then cd:SetFrameStrata("MEDIUM") end
	local spark = parent:CreateTexture(nil, "OVERLAY")
	spark:SetTexture(Hub.XP_SPARK)
	spark:SetSize(Hub.XP_SPARK_SIZE, Hub.XP_SPARK_SIZE)
	spark:SetPoint("CENTER", parent, "CENTER", 0, Hub.RING_R)
	if spark.SetBlendMode then spark:SetBlendMode("ADD") end
	return track, glow, fill, cd, spark, hold
end

function Hub.SpeedSparkAngle(frac)
	return 90 - (frac or 0) * 360
end

-- Cooldown swipe paints the REMAINING portion of the period. To show
-- `frac` of the ring (a 36° arc at 0.1, not 324°), remaining must equal
-- frac, so start = now - (1-frac)*period. The full fill texture stays hidden;
-- only the swipe draws the arc. v0.5.14 used now-frac*period, which lit 1-frac.
function Hub.SwipeStart(now, frac, period)
	period = period or Hub.SPEED_SWIPE
	frac = math.max(0, math.min(1, frac or 0))
	return (now or 0) - (1 - frac) * period, period
end

-- An empty swipe is at or under this; a full ring is at or over this.
-- (Float slop: 11.2/7*100 may not be a clean 160.)
Hub.SWIPE_EMPTY = 0.0005
Hub.SWIPE_FULL = 0.999

function Hub.SwipeKind(frac)
	frac = math.max(0, math.min(1, frac or 0))
	if frac <= Hub.SWIPE_EMPTY then return "empty", 0 end
	if frac >= Hub.SWIPE_FULL then return "full", 1 end
	return "partial", frac
end

-- Drive a cooldown-swipe ring from a 0..1 fraction.
-- A Cooldown is a timer: after SetCooldown it keeps running, so the arc
-- drifts (and can even appear to grow, then run backwards). Forever's own
-- CooldownFrame_SetDisplayAsPercentage pauses the cooldown first. We do
-- the same, then Pause again after SetCooldown so a falling or rising
-- fill jumps to the exact fraction and stays there.
-- Empty: Pause, hide, and zero the swipe alpha. Do not Clear() — on this
-- client that can restart a nearly-full swipe, which is why a 100% run
-- after a buff ended still looked almost complete in v0.5.16.
-- Full: hide the swipe and show the static fill.
function Hub.StopRadial(cd)
	if not cd then return end
	if cd.Pause then cd:Pause() end
	if cd.SetSwipeColor then cd:SetSwipeColor(1, 1, 1, 0) end
	if cd.Hide then cd:Hide() end
end

function Hub.ApplySwipe(cd, fill, frac, period, state)
	state = state or {}
	period = period or Hub.SPEED_SWIPE
	local kind, f = Hub.SwipeKind(frac)
	-- v0.5.26: nothing to do when the ring is exactly as it was last drawn
	-- (the same kind and, for a partial arc, the same fraction).
	if state.applied and state.kind == kind and (kind ~= "partial" or math.abs((state.frac or 0) - f) <= 0.002) then
		return state, kind
	end
	state.applied = true
	if kind ~= "partial" then
		Hub.StopRadial(cd)
		if fill and fill.SetAlpha then fill:SetAlpha(kind == "full" and 1 or 0) end
		state.kind, state.frac, state.start, state.dur, state.paused = kind, f, nil, nil, true
		return state, kind
	end
	if fill and fill.SetAlpha then fill:SetAlpha(0) end
	if cd and cd.Show then cd:Show() end
	if cd and cd.SetSwipeColor then cd:SetSwipeColor(1, 1, 1, 1) end
	-- Freeze first, like CooldownFrame_SetDisplayAsPercentage, then snap
	-- the remaining portion to frac and freeze again.
	if cd and cd.Pause then cd:Pause() end
	local changed = state.kind ~= "partial" or state.frac == nil or math.abs((state.frac or 0) - f) > 0.002 or not state.start
	if cd and cd.SetCooldown and changed then
		local now = C.Num((C.Call(C.Fn("GetTime")))) or 0
		local start, dur = Hub.SwipeStart(now, f, period)
		cd:SetCooldown(start, dur)
		if cd.Pause then cd:Pause() end
		state.start, state.dur = start, dur
	elseif cd and cd.Pause then
		cd:Pause()
	end
	state.kind, state.frac, state.paused = "partial", f, true
	return state, kind
end

function Hub.PulseSpeed()
	-- Only a truly full ring pulses (fraction >= SWIPE_FULL).
	if not hub or not hub.speedMax then
		if hub then hub.speedPulse = nil end
		return
	end
	local now = C.Num((C.Call(C.Fn("GetTime")))) or 0
	local wave = 0.5 + 0.5 * math.sin(now * 5)
	if hub.speedGlow then hub.speedGlow:SetAlpha(0.35 + 0.40 * wave) end
	if hub.speedSpark then
		local sz = Hub.SPEED_SPARK_SIZE * (1.05 + 0.20 * wave)
		hub.speedSpark:SetSize(sz, sz)
		hub.speedSpark:SetAlpha(0.70 + 0.30 * wave)
	end
	hub.speedPulse = wave
end

-- The speed ring's per-frame script exists only while the ring is on (and the
-- hub, which owns ringHit, is showing). Pulse at 20 Hz at a full ring, sample
-- the speed 10 times a second while moving and 4 while standing.
local function speedUpdate(_, elapsed)
	elapsed = elapsed or 0
	if hub.speedMax then
		hub.pulseAcc = (hub.pulseAcc or 0) + elapsed
		if hub.pulseAcc >= 0.05 then hub.pulseAcc = 0; Hub.PulseSpeed() end
	end
	hub.speedAcc = (hub.speedAcc or 0) + elapsed
	if hub.speedAcc < (hub.speedMoving and 0.1 or 0.25) then return end
	hub.speedAcc = 0
	Hub.DrawSpeed()
end

local speedTick = ns.ProfWrap("tick:speed ring", speedUpdate)
function Hub.SyncSpeedDriver(on)
	if not hub or not hub.ringHit then return end
	on = on and true or false
	if hub.speedDriver == on then return end
	hub.speedDriver = on
	hub.ringHit:SetScript("OnUpdate", on and speedTick or nil)
end

-- Forget what the rings last drew (after a rescale or rebuild).
function Hub.InvalidateRings()
	if hub then hub.xpDrawn, hub.speedDrawn, hub.speedOffDone, hub.xpSwipe, hub.speedSwipe = nil, nil, nil, nil, nil end
end

function Hub.DrawSpeed()
	if not hub or not hub.speedCd then return end
	local t0 = ns.prof.on and ns.ProfNow()
	local on = ns.Speed and ns.Speed.Wanted and ns.Speed.Wanted()
	Hub.SyncSpeedDriver(on)
	if not on then
		if hub.speedOffDone then return end
		hub.speedOffDone, hub.speedDrawn = true, nil
		if hub.speedTrack then hub.speedTrack:SetAlpha(0) end
		if hub.speedGlow then hub.speedGlow:SetAlpha(0) end
		if hub.speedFill then hub.speedFill:SetAlpha(0) end
		if hub.speedSpark then hub.speedSpark:SetAlpha(0) end
		if hub.speedHold then hub.speedHold:SetAlpha(0) end
		Hub.StopRadial(hub.speedCd)
		hub.speedFrac, hub.speedMax, hub.speedPulse = 0, false, nil
		hub.speedSwipe = nil
		return
	end
	hub.speedOffDone = nil
	if hub.speedHold then hub.speedHold:SetAlpha(1) end
	local snap = ns.Speed.Snapshot()
	local frac = snap.frac or 0
	hub.speedMoving = snap.moving == true
	-- Same fraction as last time: the ring is already right.
	if hub.speedDrawn and hub.speedFrac == frac then
		if t0 then ns.ProfAdd("hub:speed", t0) end
		return
	end
	hub.speedDrawn = true
	local sr, sg, sb = unpack(Hub.SPEED_COLOR)
	local tr, tg, tb = unpack(Hub.SPEED_TRACK_COLOR)
	if hub.speedTrack then
		hub.speedTrack:SetVertexColor(tr, tg, tb, 1)
		hub.speedTrack:SetAlpha(0.85)
	end
	hub.speedSwipe = hub.speedSwipe or {}
	local _, kind = Hub.ApplySwipe(hub.speedCd, hub.speedFill, frac, Hub.SPEED_SWIPE, hub.speedSwipe)
	if hub.speedGlow then
		hub.speedGlow:SetVertexColor(sr, sg, sb, 1)
		hub.speedGlow:SetAlpha(kind == "empty" and 0 or (kind == "full" and 0.55 or 0.32))
	end
	if hub.speedSpark then
		if kind == "empty" then
			hub.speedSpark:SetAlpha(0)
		else
			local a = math.rad(Hub.SpeedSparkAngle(kind == "full" and 1 or frac))
			hub.speedSpark:ClearAllPoints()
			hub.speedSpark:SetPoint("CENTER", hub.ringHit or hub, "CENTER", math.cos(a) * Hub.SPEED_R, math.sin(a) * Hub.SPEED_R)
			if hub.speedSpark.SetRotation then hub.speedSpark:SetRotation(a) end
			hub.speedSpark:SetSize(Hub.SPEED_SPARK_SIZE, Hub.SPEED_SPARK_SIZE)
			hub.speedSpark:SetAlpha(1)
		end
	end
	hub.speedFrac = frac
	-- Pulse only at a true full ring, not at 0.995 of the cap and never at rest.
	hub.speedMax = (kind == "full")
	if hub.speedMax then
		Hub.PulseSpeed()
	else
		hub.speedPulse = nil
	end
	if t0 then ns.ProfAdd("hub:speed", t0) end
end

function Hub.DrawXP()
	if not hub or not hub.xpCd then return end
	local frac = hub.xpFrac or 0
	if hub.xpDrawn == frac then return end -- already drawn at this fill
	hub.xpDrawn = frac
	local xr, xg, xb = unpack(Hub.XP_COLOR)
	local tr, tg, tb = unpack(Hub.XP_TRACK_COLOR)
	if hub.xpTrack then
		hub.xpTrack:SetVertexColor(tr, tg, tb, 1)
		hub.xpTrack:SetAlpha(0.9)
	end
	hub.xpSwipe = hub.xpSwipe or {}
	local _, kind = Hub.ApplySwipe(hub.xpCd, hub.xpFill, frac, Hub.XP_SWIPE, hub.xpSwipe)
	if hub.xpGlow then
		hub.xpGlow:SetVertexColor(xr, xg, xb, 1)
		hub.xpGlow:SetAlpha(kind == "empty" and 0 or 0.40)
	end
	if hub.xpSpark then
		if kind == "empty" then
			hub.xpSpark:SetAlpha(0)
		else
			local a = math.rad(Hub.SpeedSparkAngle(kind == "full" and 1 or frac))
			hub.xpSpark:ClearAllPoints()
			hub.xpSpark:SetPoint("CENTER", hub.ringHit or hub, "CENTER", math.cos(a) * Hub.RING_R, math.sin(a) * Hub.RING_R)
			if hub.xpSpark.SetRotation then hub.xpSpark:SetRotation(a) end
			hub.xpSpark:SetSize(Hub.XP_SPARK_SIZE, Hub.XP_SPARK_SIZE)
			hub.xpSpark:SetAlpha(1)
		end
	end
end

local function build()
	if hub then return hub end
	hub = CreateFrame("Frame", ns.NAME .. "PetHub", UIParent)
	hub:SetSize(Hub.SIZE, Hub.SIZE)
	hub:EnableMouse(false)
	-- Ring hover area: a disc just under the face.
	local ringHit = CreateFrame("Frame", nil, hub)
	ringHit:SetSize(Hub.SPEED_R * 2 + 18, Hub.SPEED_R * 2 + 18)
	ringHit:SetPoint("CENTER")
	ringHit:EnableMouse(true)
	ringHit:SetScript("OnEnter", Hub.RingTooltip)
	ringHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	hub.ringHit = ringHit
	-- Round dark disc behind the rings (our own art; no square backdrop).
	local bg = ringHit:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture(Hub.DISC)
	bg:SetSize(Hub.RING_R * 2 + 16, Hub.RING_R * 2 + 16)
	bg:SetPoint("CENTER")
	hub.disc = bg
	hub.xpTrack, hub.xpGlow, hub.xpFill, hub.xpCd, hub.xpSpark, hub.xpHold = Hub.BuildXP(ringHit)
	hub.segments = {}
	if hub.xpGlow then hub.xpGlow:SetAlpha(0) end
	hub.speedTrack, hub.speedGlow, hub.speedFill, hub.speedCd, hub.speedSpark, hub.speedHold = Hub.BuildSpeed(ringHit)
	-- Face = secure Feed button, sized to fill the inner disc.
	local face = CreateFrame("Button", ns.NAME .. "PetHubFace", hub, "SecureActionButtonTemplate, SecureHandlerStateTemplate")
	face:SetSize(Hub.FACE, Hub.FACE)
	local ficon = face:CreateTexture(nil, "ARTWORK")
	ficon:SetPoint("CENTER")
	ficon:SetSize(Hub.FACE, Hub.FACE)
	face.icon = ficon
	-- Circular mask the size of the disc well (not the possibly-overscaled icon).
	if face.CreateMaskTexture then
		local m = face:CreateMaskTexture()
		if m then
			m:SetSize(Hub.FACE, Hub.FACE)
			m:SetPoint("CENTER")
			m:SetTexture(Hub.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			ficon:AddMaskTexture(m)
			face.mask = m
		end
	end
	face:SetAttribute("_onstate-petstate", Hub.PETSTATE_SNIPPET)
	do
		local driver = C.Fn("RegisterStateDriver")
		if driver then pcall(driver, face, "petstate", Hub.PETSTATE_COND) end
	end
	face.glow = Hub.Glow(face, Hub.FACE, 1.08)
	if face.glow and face.glow.SetVertexColor then face.glow:SetVertexColor(1, 0.85, 0.35, 0.55) end
	local vig = face:CreateTexture(nil, "OVERLAY")
	vig:SetTexture(Hub.FACE_VIGNETTE)
	vig:SetAllPoints(face)
	face.vignette = vig
	local fgloss = face:CreateTexture(nil, "OVERLAY")
	fgloss:SetTexture(Hub.FACE_GLOSS)
	fgloss:SetAllPoints(face)
	if fgloss.SetBlendMode then fgloss:SetBlendMode("ADD") end
	face.gloss = fgloss
	local frim = face:CreateTexture(nil, "OVERLAY")
	frim:SetTexture(Hub.BTN_RIM)
	frim:SetSize(Hub.FACE * 1.14, Hub.FACE * 1.14)
	frim:SetPoint("CENTER")
	frim:Hide()
	face.rim = frim
	face:SetPoint("CENTER")
	face:SetFrameLevel((hub:GetFrameLevel() or 1) + 6)
	-- Ammo characters along the top arc, above the enlarged face.
	local ammoHold = CreateFrame("Frame", nil, hub)
	ammoHold:SetAllPoints(hub)
	ammoHold:SetFrameLevel((face:GetFrameLevel() or 7) + 4)
	hub.ammoHold = ammoHold
	local function glyph()
		local fs = UI.Text(ammoHold, "arc", "OVERLAY")
		fs:SetJustifyH("CENTER")
		fs:SetWordWrap(false)
		fs:Hide()
		return fs
	end
	hub.ammoMeasure = glyph()
	hub.ammoTop, hub.ammoBottom = {}, {}
	for i = 1, Hub.AMMO_MAX do
		hub.ammoTop[i] = glyph()
		hub.ammoBottom[i] = glyph()
	end
	face:RegisterForClicks("AnyUp", "AnyDown")
	-- Food count: a gold-rimmed badge on the hub itself, at 6 o'clock,
	-- outside the speed ring and inside the frame (not a child of the face,
	-- which would clip it). Follows the hub as it moves and scales.
	-- Anchored to the ring's centre (ringHit), not the hub frame alone, so
	-- the badge sits on the same vertical line as the rings at 6 o'clock.
	local badge = CreateFrame("Frame", nil, hub)
	badge:SetSize(Hub.FOOD_BADGE, Hub.FOOD_BADGE)
	badge:ClearAllPoints()
	badge:SetPoint("CENTER", hub.ringHit or hub, "CENTER", 0, -Hub.FOOD_BADGE_Y)
	badge:SetFrameLevel((hub:GetFrameLevel() or 1) + 8)
	local sh = badge:CreateTexture(nil, "BACKGROUND")
	sh:SetTexture(Hub.BTN_SHADOW)
	sh:SetSize(Hub.FOOD_BADGE * 1.15, Hub.FOOD_BADGE * 1.15)
	sh:ClearAllPoints()
	sh:SetPoint("CENTER", badge, "CENTER", 0, 0)
	badge.shadow = sh
	local well = badge:CreateTexture(nil, "ARTWORK")
	well:SetTexture(Hub.DISC)
	well:SetSize(Hub.FOOD_BADGE * 0.86, Hub.FOOD_BADGE * 0.86)
	well:ClearAllPoints()
	well:SetPoint("CENTER", badge, "CENTER", 0, 0)
	badge.well = well
	local rim = badge:CreateTexture(nil, "OVERLAY")
	rim:SetTexture(Hub.BTN_RIM)
	rim:SetAllPoints(badge)
	badge.rim = rim
	local gloss = badge:CreateTexture(nil, "OVERLAY")
	gloss:SetTexture(Hub.BTN_GLOSS)
	gloss:SetAllPoints(badge)
	if gloss.SetBlendMode then gloss:SetBlendMode("ADD") end
	badge.gloss = gloss
	-- No box: the FontString sizes itself to the digits and its CENTER sits
	-- on the badge's CENTER. Hub.CenterCount adds the measured outline
	-- correction (see there) each time the text changes.
	local count = UI.Text(badge, "count")
	count:SetJustifyH("CENTER")
	count:SetWordWrap(false)
	count:ClearAllPoints()
	count:SetPoint("CENTER", badge, "CENTER", 0, 0)
	count:SetTextColor(1, 0.92, 0.55, 1)
	badge.count = count
	badge:Hide()
	hub.foodBadge = badge
	-- Alias so older call sites / tests can still read the count text.
	face.count = count
	face.countBg = well
	face:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local lines = Hub.FaceLines()
		GameTooltip:SetText(lines[1], UI.Accent())
		for i = 2, #lines do GameTooltip:AddLine(lines[i], 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	face:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Ctrl-right-click: release, after a confirm (insecure, after the secure
	-- click, which does nothing for ctrl-right). Acts on the button release.
	face:HookScript("OnClick", function(_, button, down)
		if button == "RightButton" and down ~= true and C.Call(C.Fn("IsControlKeyDown")) == true then Hub.ReleaseClick() end
	end)
	-- Growl autocast wrong for group / solo: a soft orange glow on the face.
	local mark = face:CreateTexture(nil, "OVERLAY")
	mark:SetTexture(Hub.GLOW)
	mark:SetSize(Hub.FACE * 1.5, Hub.FACE * 1.5)
	mark:SetPoint("CENTER")
	mark:SetVertexColor(1, 0.55, 0.1, 0.9)
	if mark.SetBlendMode then mark:SetBlendMode("ADD") end
	mark:Hide()
	face.growlMark = mark
	hub.face = face
	for _, g in ipairs(Hub.GROUPS) do buildGroup(g) end
	UI.RegisterMovable(hub, "hub", { label = "Pet hub", point = "CENTER", x = -260, y = -200, secure = true, hideWith = "hub" })
	return hub
end

-- The hub starts where this character's pet bar was (once).
local function inheritPosition()
	local f = ns.chardb and ns.chardb.frames
	if type(f) ~= "table" or f["hud:hub"] ~= nil then return end
	local o = f["hud:petbar"]
	if type(o) == "table" and type(o.x) == "number" and type(o.y) == "number" then
		f["hud:hub"] = { point = o.point, relPoint = o.relPoint, x = o.x, y = o.y }
	end
end

function Hub.SetScale(n)
	n = tonumber(n)
	if not n then return false end
	local st = ns.Data.FrameState("hud:hub")
	st.scale = math.max(0.5, math.min(2, n))
	local m = UI.movables.hub
	if m then UI.ApplyMovable(m) end
	Hub.InvalidateRings()
	return st.scale
end

ns.RegisterModule({
	id = "hub", name = "Pet hub", default = true, cityHide = false, cityLabel = "Pet hub",
	desc = "A round pet frame: XP and speed rings, the game's happiness face you click to feed, a gold-rimmed food-count badge at 6 o'clock, and glossy gold-rimmed buttons with flyouts for aspects, tracking, pet spells and the stable. Shift-drag the buttons around the ring. Replaces the pet bar and Feed button unless you keep the classic ones.",
	defaults = { flyout = "auto" },
	OnEnable = function(def)
		-- Building secure buttons is not allowed in combat: wait for it to end.
		if not hub and C.InCombat() then
			ns.OutOfCombat("hub:enable", function() if def.enabled then def.OnEnable(def) end end)
			return
		end
		mdb = ns.ModuleDB("hub")
		inheritPosition()
		build()
		-- v0.5.5: the face writes its own macro (call / revive / feed) from
		-- the Feed module's choice; feeding is guarded by /stopmacro [combat].
		-- v0.5.7: drop the v0.5.5/0.5.6 flag (it could be set by the usability
		-- guess); only deaths seen from now on are remembered.
		if ns.chardb then ns.chardb.petDead = nil end
		Hub.UpdateFaceAction()
		-- v0.5.26: the noisy events (pet focus, XP, happiness, bar, cooldowns,
		-- auras) set a flag and redraw once per short window instead of every time.
		local draw = ns.Coalesce(function() Hub.Draw() end, 0.1)
		local action = function() Hub.UpdateFaceAction(); Hub.Draw() end
		ns.On("UNIT_HEALTH", OWNER, function(_, unit)
			if unit == "pet" and C.HasPet() and C.IsDead("pet") == true and not (ns.chardb and ns.chardb.petDied) then Hub.SetPetDead(true) end
		end)
		ns.On("UI_ERROR_MESSAGE", OWNER, function(_, _, msg)
			local m = type(msg) == "string" and not C.IsSecret(msg) and msg:lower() or ""
			if not m:find("pet", 1, true) then return end
			if m:find("not dead", 1, true) then Hub.SetPetDead(false)
			elseif m:find("is dead", 1, true) and not C.HasPet() then Hub.SetPetDead(true) end -- Call Pet failed: next click revives
		end)
		ns.On("UNIT_PET", OWNER, function(_, unit)
			if unit ~= "player" then return end
			if C.HasPet() then Hub.PetDead() end -- updates the remembered flag
			Hub.UpdateFaceAction(); Hub.Draw()
		end)
		ns.On("UNIT_PET_EXPERIENCE", OWNER, draw)
		ns.On("PLAYER_STARTED_MOVING", OWNER, function() Hub.DrawSpeed() end)
		ns.On("PLAYER_STOPPED_MOVING", OWNER, function() Hub.DrawSpeed() end)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, function() Hub.DrawSpeed() end)
		-- Speed ring: colours, a cooldown swipe and a spark (safe in combat).
		-- Pulses every frame only at a truly full ring; otherwise refreshes
		-- 10/s so a standing buff still shows as it decays. An empty ring
		-- does not retrigger SetCooldown (that flash is the v0.5.16 fix).
		hub.speedAcc, hub.pulseAcc = 0, 0
		Hub.SyncSpeedDriver(ns.Speed and ns.Speed.Wanted and ns.Speed.Wanted())
		ns.On("UNIT_HAPPINESS", OWNER, draw)
		ns.On("PET_UI_UPDATE", OWNER, draw)
		ns.On("PET_BAR_UPDATE", OWNER, draw)
		ns.On("UNIT_POWER_UPDATE", OWNER, function(_, unit) if unit == "pet" then draw() end end)
		ns.On("PLAYER_REGEN_DISABLED", OWNER, draw)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, draw)
		ns.On(ns.NAME:upper() .. "_FEED_CHANGED", OWNER, action)
		ns.On("SPELLS_CHANGED", OWNER, function() Hub.Rebuild(); Hub.UpdateFaceAction(); Hub.Draw() end)
		ns.On(ns.NAME:upper() .. "_STABLE_CHANGED", OWNER, function() Hub.Rebuild() end)
		ns.On(ns.NAME:upper() .. "_AMMO_CHANGED", OWNER, function() Hub.DrawAmmo() end)
		ns.On("BAG_UPDATE_DELAYED", OWNER, function() Hub.DrawAmmo() end)
		ns.On("UNIT_INVENTORY_CHANGED", OWNER, function(_, unit) if unit == "player" then Hub.DrawAmmo() end end)
		ns.On("PLAYER_EQUIPMENT_CHANGED", OWNER, function() Hub.DrawAmmo() end)
		ns.On(ns.NAME:upper() .. "_MODULES_CHANGED", OWNER, function(_, id) if id == "stable" then Hub.Rebuild() end end)
		ns.On("LEARNED_SPELL_IN_SKILL_LINE", OWNER, function() Hub.Rebuild() end)
		local cooldowns = ns.Coalesce(function() Hub.UpdateCooldowns() end, 0.1)
		local icons = ns.Coalesce(function() Hub.UpdateIcons() end, 0.1)
		ns.On("SPELL_UPDATE_COOLDOWN", OWNER, cooldowns)
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "player" then icons() end end)
		ns.On("MINIMAP_UPDATE_TRACKING", OWNER, function() Hub.UpdateIcons() end)
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) then return end
			if (spellID == Hub.REVIVE_PET or spellID == Hub.CALL_PET) and ns.chardb and ns.chardb.petDied then Hub.SetPetDead(false) end
			local g, name = Hub.GroupOf(spellID)
			if g then lastUsed[g.id] = name; Hub.UpdateIcons() end
		end)
		ns.On(ns.NAME:upper() .. "_LOCK_CHANGED", OWNER, draw)
		UI.SetWanted(hub, true)
		Hub.Rebuild()
		Hub.Draw()
		ns.RefreshPetLayout()
	end,
	OnDisable = function()
		if hub then UI.SetWanted(hub, false) end
		ns.RefreshPetLayout()
	end,
})

function Hub.Frame() return hub end

-- /huntsman stable: toggle the Stable flyout. Returns "opened", "closed",
-- "combat" (protected frames can't be shown from a command in combat),
-- "empty" or "off".
function Hub.ToggleStable()
	if not hub or not ns.IsModuleWanted("hub") then return "off" end
	local g
	for _, x in ipairs(Hub.GROUPS) do if x.kind == "stable" then g = x end end
	if not g or not g.list or #g.list == 0 then return "empty" end
	if C.InCombat() then return "combat" end
	if g.flyout:IsShown() then g.flyout:Hide(); return "closed" end
	for _, o in ipairs(Hub.GROUPS) do if o.flyout then o.flyout:Hide() end end
	g.flyout:Show()
	return "opened"
end

-- What the face texture resolved to, and what Blizzard's happiness art
-- would be on this client (for /huntsman debug).
function Hub.FaceDebug()
	local parts = {}
	local t = hub and hub.face and hub.face.icon
	local got = t and t.GetTexture and C.Clean((t:GetTexture())) or nil
	parts[#parts + 1] = "face texture " .. tostring(got) .. " (" .. tostring(t and t.state) .. ")"
	if t and t.atlas then parts[#parts + 1] = "atlas " .. tostring(t.atlas) end
	if hub then
		hub.probe = hub.probe or hub:CreateTexture(nil, "BACKGROUND")
		hub.probe:Hide()
		hub.probe:SetTexture(Hub.FACE_FILE)
		parts[#parts + 1] = "classic UI-PetHappiness " .. tostring(C.Clean((hub.probe:GetTexture())))
	end
	local f = C.Fn("C_Texture", "GetAtlasInfo")
	local info = f and C.Call(f, "UI-PetHappiness")
	parts[#parts + 1] = "atlas UI-PetHappiness " .. (type(info) == "table" and tostring(C.Clean(info.file) or C.Clean(info.filename) or "yes") or "none")
	return table.concat(parts, ", ")
end
