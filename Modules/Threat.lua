-- Huntsman: Modules/Threat.lua  (module id "threat", on by default: Declan asked for it)
-- A small threat window for your current target: your threat, your pet's, and
-- your party or raid members' as class-coloured bars.
-- * Reads only UnitDetailedThreatSituation / UnitThreatSituation (read-only and
--   allowed from addon code in combat) plus the threat events. No combat log,
--   no protected function, no secure frame: nothing here can taint or be blocked.
-- * On Forever the numbers can be secret. Against ordinary mobs they are
--   readable for you, your pet and your group, so bars show a percent. Against
--   bosses the percent is secret, so the window falls back to the game's 0-3
--   threat level (OK / High / Aggro) and says "levels only" in its header.
--   If even that is hidden, the bars say "?" and never guess.
-- * Percent = scaled threat: 100 means you become the mob's target.
-- * Bars are sorted by threat, highest first (you, your pet and the group
--   together). The top bar is red (if several are tied, the one with aggro /
--   status 3). Every other bar uses its class colour; your pet uses a darker
--   hunter green so it stays distinct from your own bar.
-- * Optional on-screen notice when your own percent crosses the "warn" level
--   (80% by default), and optional Feign Death / Disengage / Misdirection
--   hints (each only when the spell exists on this client and is ready).
--   Both are off by default.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Threat = {}
ns.Threat = Threat

local OWNER = "module:threat"
Threat.MAXROWS = 8
Threat.WARN_DEFAULT = 80
Threat.WIDTH = 190
Threat.PAD = 8
Threat.ROW = 16
Threat.HEAD = 14
Threat.MOB = "target"
Threat.LEVEL_FILL = { [0] = 0.15, 0.55, 0.85, 1 }
Threat.LEVEL_TEXT = { [0] = "OK", "High", "Aggro", "Aggro" }
Threat.ORANGE = { 1, 0.6, 0.1 }
Threat.RED = { 1, 0.22, 0.22 }
-- Spells that drop or redirect threat. Misdirection is not in the Forever
-- Hunter spellbook (checked Dec 2026); it is listed so it shows up on its own
-- if a patch adds it. A hint needs the spell known AND readably off cooldown.
Threat.HINTS = {
	{ id = 5384, name = "Feign Death" },
	{ id = 781, name = "Disengage" },
	{ id = 34477, name = "Misdirection" },
}

local mdb
local frame
local enabled = false
local pending, inSchedule = false, false
local lastLevel = "ok"
local rosterDirty = true
local hintAt, hintText = -10, nil
local prof = ns.prof

local function clampInt(v, lo, hi, d)
	v = C.Num(v)
	if not v then return d end
	return math.max(lo, math.min(hi, math.floor(v + 0.5)))
end

function Threat.WarnAt() return clampInt(mdb and mdb.warn, 50, 99, Threat.WARN_DEFAULT) end
function Threat.MaxRows() return clampInt(mdb and mdb.rows, 1, Threat.MAXROWS, 5) end

-- Your own warning level, used by the optional alert and the header (not
-- the bar colour): "ok", "warn" (near pulling) or "aggro" (has the mob).
function Threat.Level(row, warnAt)
	if not row then return "ok" end
	warnAt = warnAt or Threat.WarnAt()
	if row.tanking == true or (row.status and row.status >= 2) or (row.pct and row.pct >= 99.5) then return "aggro" end
	if (row.pct and row.pct >= warnAt) or row.status == 1 then return "warn" end
	return "ok"
end

local function exists(unit) return C.Call(C.Fn("UnitExists"), unit) == true end

------------------------------------------------------------------------
-- Roster: who gets a bar. Built when the group or pet changes (not on every
-- refresh), so a refresh is just one threat read per unit.
------------------------------------------------------------------------
local me = { unit = "player", name = "You", class = "HUNTER", read = {} }
local pet = { unit = "pet", name = "Pet", class = "HUNTER", isPet = true, read = {} }
local members = {}     -- party / raid entries (reused tables)
local nMembers = 0
local hasPet = false
local RAID_UNITS, PARTY_UNITS = {}, {}
for i = 1, 40 do RAID_UNITS[i] = "raid" .. i end
for i = 1, 4 do PARTY_UNITS[i] = "party" .. i end

local function classOf(unit)
	local _, token = C.Call(C.Fn("UnitClass"), unit)
	return type(token) == "string" and token or nil
end

local function nameOf(unit)
	local n = C.Call(C.Fn("UnitName"), unit)
	return type(n) == "string" and n or nil
end

local function member(i, unit)
	local e = members[i]
	if not e then e = { read = {} }; members[i] = e end
	e.unit = unit
	e.name = nameOf(unit) or "?"
	e.class = classOf(unit)
	e.isPet = nil
	return e
end

function Threat.InvalidateRoster() rosterDirty = true end

local function rebuildRoster()
	rosterDirty = false
	me.class = classOf("player") or "HUNTER"
	hasPet = mdb.pet ~= false and exists("pet")
	if hasPet then
		pet.name = nameOf("pet") or "Pet"
		if pet.name == "Pet" then rosterDirty = true end -- name not loaded yet: look again next refresh
	end
	nMembers = 0
	if mdb.group ~= false then
		local n = C.Num((C.Call(C.Fn("GetNumGroupMembers")))) or 0
		if C.Call(C.Fn("IsInRaid")) == true then
			for i = 1, math.min(n, 40) do
				local u = RAID_UNITS[i]
				if exists(u) and C.Call(C.Fn("UnitIsUnit"), u, "player") ~= true then
					nMembers = nMembers + 1
					local e = member(nMembers, u)
					if e.name == "?" or not e.class then rosterDirty = true end
				end
			end
		elseif C.Call(C.Fn("IsInGroup")) == true then
			for i = 1, math.min(math.max(n - 1, 0), 4) do
				local u = PARTY_UNITS[i]
				if exists(u) then
					nMembers = nMembers + 1
					local e = member(nMembers, u)
					if e.name == "?" or not e.class then rosterDirty = true end
				end
			end
		end
	end
end

local function fill(row, s)
	if not s then
		row.listed, row.pct, row.status, row.tanking, row.raw = nil, nil, nil, nil, nil
		row.hidden = true
		return false
	end
	row.listed, row.pct, row.status, row.tanking, row.raw = s.listed, s.pct, s.status, s.tanking, s.raw
	if s.pct == nil and s.status == nil then row.hidden = s.listed and true or false else row.hidden = false end
	return s.listed
end

-- Sort key: percent when readable, else the 0-3 level (3 > 2 > 1 > 0).
-- A missing reading sorts last so a "?" bar sinks under real numbers.
function Threat.Score(row)
	if not row then return -99 end
	if row.pct then return row.pct end
	if row.status then return row.status end
	return -1
end

-- Highest score first; equal scores by name, then unit, so the order does
-- not flicker (Lua 5.1's table.sort is not stable on its own).
local function byScore(a, b)
	if a.score ~= b.score then return a.score > b.score end
	local an, bn = a.name or "", b.name or ""
	if an ~= bn then return an < bn end
	return (a.unit or "") < (b.unit or "")
end

-- Among rows tied for the highest score, the one with aggro (status 3, or
-- tanking) is the red bar; otherwise the first after the sort.
function Threat.TopRed(list)
	if not list or #list == 0 then return 0 end
	local top = list[1].score
	for i = 1, #list do
		local r = list[i]
		if (r.score or -99) < (top or -99) then break end
		if r.tanking == true or r.status == 3 then return i end
	end
	return 1
end

local rows = {}

-- Everyone worth a bar, you included (so a "?" / "-" still shows for you),
-- sorted highest threat first. The returned tables are reused: read them,
-- do not keep them.
function Threat.Collect()
	if rosterDirty then rebuildRoster() end
	local mob = Threat.MOB
	for i = #rows, 1, -1 do rows[i] = nil end
	fill(me, C.ThreatSituation("player", mob, me.read))
	me.score = Threat.Score(me)
	rows[1] = me
	local any = me.listed == true
	if hasPet then
		if fill(pet, C.ThreatSituation("pet", mob, pet.read)) then
			pet.score = Threat.Score(pet)
			rows[#rows + 1] = pet
			any = true
		end
	end
	for i = 1, nMembers do
		local e = members[i]
		if fill(e, C.ThreatSituation(e.unit, mob, e.read)) then
			e.score = Threat.Score(e)
			rows[#rows + 1] = e
			any = true
		end
	end
	table.sort(rows, byScore)
	local max = Threat.MaxRows()
	while #rows > max do rows[#rows] = nil end
	return rows, me, any
end

-- "percent" when any row has a readable percent, "levels" when only the 0-3
-- level is readable, "hidden" when neither is.
function Threat.Mode(list)
	local levels = false
	for i = 1, #list do
		local r = list[i]
		if r.pct then return "percent" end
		if r.status then levels = true end
	end
	return levels and "levels" or "hidden"
end

-- Hints: names of the threat spells that are known and ready.
function Threat.ReadyHints()
	local out = {}
	for _, h in ipairs(Threat.HINTS) do
		if C.SpellKnown(h.id) == true and C.SpellCooldown(h.id) == 0 then out[#out + 1] = h.name end
	end
	return out
end

local classColours = {}
local function colourOf(token)
	token = token or "HUNTER"
	local c = classColours[token]
	if not c then
		local r, g, b = C.ClassColor(token)
		c = { r, g, b, r * 0.75, g * 0.75, b * 0.75 }
		classColours[token] = c
	end
	return c
end

-- Pets always use a darker hunter green (the hunter class colour, dimmed),
-- not the owner's class, so the pet bar stays easy to tell from yours.
local function colourFor(row, isTop)
	if isTop then return Threat.RED[1], Threat.RED[2], Threat.RED[3] end
	if row.isPet then
		local c = colourOf("HUNTER")
		return c[4], c[5], c[6]
	end
	local c = colourOf(row.class)
	return c[1], c[2], c[3]
end

local pctText = {}
local function percentText(pct)
	local n = math.floor(pct + 0.5)
	local t = pctText[n]
	if not t then t = string.format("%d%%", n); pctText[n] = t end
	return t
end

-- What to draw, as plain data (so tests need no frames). The view is reused
-- and view.changed says whether anything differs from what was last drawn:
-- { head, sub, n, rows = { {name, fill, text, r, g, b, unit} }, hint, level, mode, changed }
local view = { head = "Threat", rows = {}, n = 0, level = "ok", mode = "hidden" }
local function put(t, k, v)
	if t[k] ~= v then t[k] = v; return true end
	return false
end
function Threat.BuildView(list, mine)
	local warnAt = Threat.WarnAt()
	local mode = Threat.Mode(list)
	local changed = false
	view.head = "Threat"
	view.mode = mode
	view.level = Threat.Level(mine, warnAt)
	local sub = (mode == "levels" and "levels only") or (mode == "hidden" and "hidden") or nil
	if view.sub ~= sub then view.sub = sub; changed = true end
	local n = #list
	if view.n ~= n then view.n = n; changed = true end
	local red = Threat.TopRed(list)
	for i = 1, n do
		local row = list[i]
		local fillv, text
		if row.pct then
			fillv = math.max(0, math.min(1, row.pct / 100))
			text = percentText(row.pct)
		elseif row.status then
			fillv = Threat.LEVEL_FILL[row.status] or 0
			text = Threat.LEVEL_TEXT[row.status] or "?"
		elseif row.hidden then
			fillv, text = 0, "?"
		else
			fillv, text = 0, "-" -- not on the mob's threat table
		end
		local r, g, b = colourFor(row, i == red)
		local v = view.rows[i]
		if not v then v = {}; view.rows[i] = v end
		if put(v, "name", row.name or "?") then changed = true end
		if put(v, "fill", fillv) then changed = true end
		if put(v, "text", text) then changed = true end
		if put(v, "r", r) then changed = true end
		if put(v, "g", g) then changed = true end
		if put(v, "b", b) then changed = true end
		v.unit = row.unit
	end
	view.hint = nil
	view.changed = changed
	return view
end

local function inGroup()
	return C.Call(C.Fn("IsInGroup")) == true or C.Call(C.Fn("IsInRaid")) == true
end

-- Optional hint and notice, only while you are in a group and not at "ok".
-- Returns the hint line (or nil). Cooldowns are re-read at most once a second.
local lastHint
function Threat.Advice(v, mine, now)
	if v.level == "ok" or not inGroup() then
		lastLevel = v.level
		return nil
	end
	if mdb.alert == true and lastLevel == "ok" then
		if v.level == "aggro" then
			UI.Notice("threat-alert", "You have aggro!", { throttle = 15 })
		else
			local pct = mine and mine.pct and (" (" .. math.floor(mine.pct + 0.5) .. "%)") or ""
			UI.Notice("threat-alert", "Threat high" .. pct .. ": ease off", { throttle = 15 })
		end
	end
	lastLevel = v.level
	if mdb.hints == true then
		now = now or C.Now()
		if now - hintAt >= 1 or now < hintAt then
			hintAt = now
			local ready = Threat.ReadyHints()
			hintText = #ready > 0 and ("Ready: " .. table.concat(ready, ", ")) or nil
		end
		return hintText
	end
	return nil
end

local drawn = { hint = nil, level = nil, valid = false }
local function applyView(f, v)
	local P, ROW, HEAD = Threat.PAD, Threat.ROW, Threat.HEAD
	local n = v.n or #v.rows
	f.head:SetText(v.head or "Threat")
	f.sub:SetText(v.sub or "")
	for i, b in ipairs(f.bars) do
		local r = i <= n and v.rows[i] or nil
		if r then
			b:SetMinMaxValues(0, 1)
			b:SetValue(r.fill)
			b:SetStatusBarColor(r.r, r.g, r.b, 1)
			b.left:SetText(r.name)
			b.right:SetText(r.text)
			b:Show()
		else
			b:Hide()
		end
	end
	local h = P + HEAD + n * ROW + P
	if v.hint then
		f.hint:SetText(v.hint)
		f.hint:ClearAllPoints()
		f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", P + 2, -(P + HEAD + n * ROW + 1))
		f.hint:Show()
		h = h + 12
	else
		f.hint:SetText("")
		f.hint:Hide()
	end
	if f:GetHeight() ~= h then f:SetHeight(h) end
	if v.level == "aggro" then f.head:SetTextColor(Threat.RED[1], Threat.RED[2], Threat.RED[3], 1)
	elseif v.level == "warn" then f.head:SetTextColor(Threat.ORANGE[1], Threat.ORANGE[2], Threat.ORANGE[3], 1)
	else f.head:SetTextColor(UI.Accent()) end
end

local function build()
	if frame then return frame end
	local P, ROW, HEAD = Threat.PAD, Threat.ROW, Threat.HEAD
	local w = Threat.WIDTH
	frame = CreateFrame("Frame", ns.NAME .. "Threat", UIParent)
	frame:SetSize(w, P + HEAD + 2 * ROW + P)
	frame.bars = {}
	UI.Skin(frame, 0.7)
	local head = UI.Text(frame, "small")
	head:SetPoint("TOPLEFT", P + 2, -P)
	head:SetTextColor(UI.Accent())
	local sub = UI.Text(frame, "small")
	sub:SetPoint("TOPRIGHT", -(P + 2), -P)
	sub:SetJustifyH("RIGHT")
	sub:SetTextColor(0.7, 0.7, 0.7, 1)
	local hint = UI.Text(frame, "small")
	hint:SetPoint("TOPLEFT", P + 2, -(P + HEAD + ROW))
	hint:SetPoint("RIGHT", frame, "RIGHT", -(P + 2), 0)
	hint:SetJustifyH("LEFT")
	hint:SetWordWrap(false)
	hint:SetTextColor(Threat.ORANGE[1], Threat.ORANGE[2], Threat.ORANGE[3], 1)
	hint:Hide()
	frame.head, frame.sub, frame.hint = head, sub, hint
	for i = 1, Threat.MAXROWS do
		local b = UI.Bar(frame, w - 2 * P, ROW - 2)
		b:SetPoint("TOPLEFT", P, -(P + HEAD + (i - 1) * ROW))
		b:Hide()
		frame.bars[i] = b
	end
	UI.RegisterMovable(frame, "threat", { label = "Threat", point = "CENTER", x = 330, y = 60, hideWith = "threat",
		preview = function(f, on)
			if not on then return end
			local function row(name, fillv, class, unit, dim)
				local r, g, b = C.ClassColor(class)
				if dim then r, g, b = r * 0.75, g * 0.75, b * 0.75 end
				return { name = name, fill = fillv, text = string.format("%d%%", fillv * 100), r = r, g = g, b = b, unit = unit }
			end
			local tank = row("Tank", 1, "WARRIOR")
			tank.r, tank.g, tank.b = Threat.RED[1], Threat.RED[2], Threat.RED[3]
			applyView(f, { head = "Threat", level = "ok", rows = {
				tank, row("You", 0.68, "HUNTER", "player"), row("Mage", 0.55, "MAGE"), row("Pet", 0.38, "HUNTER", "pet", true)
			} })
			drawn.valid = false -- the sample replaced the real content: redraw it next refresh
		end })
	return frame
end

local function targetOK()
	return C.CanAttack(Threat.MOB) and not C.IsDead(Threat.MOB)
end

-- Reads the threat table and redraws only what changed. Returns the view when
-- the window is showing, else nil. Sets Threat.active (worth polling).
function Threat.Draw(now)
	if not frame or not mdb then return end
	local t0 = prof.on and ns.ProfNow()
	now = now or C.Now()
	Threat.active = false
	local result
	if not targetOK() then
		lastLevel = "ok"
		UI.SetWanted(frame, false)
	else
		local list, mine, any = Threat.Collect()
		if not any and not C.InCombat() then
			lastLevel = "ok"
			UI.SetWanted(frame, false)
		else
			local v = Threat.BuildView(list, mine)
			v.hint = Threat.Advice(v, mine, now)
			if v.hint ~= lastHint then lastHint = v.hint; v.changed = true end
			if v.level ~= drawn.level then drawn.level = v.level; v.changed = true end
			if v.changed or not drawn.valid then
				applyView(frame, v)
				drawn.valid = true
			end
			UI.SetWanted(frame, true)
			Threat.active = true
			result = v
		end
	end
	if t0 then ns.ProfAdd("module:threat", t0) end
	return result
end

-- One refresh timer at a time. While there is a live target in combat it
-- repeats (4 a second); otherwise it stops and the next event restarts it.
-- inSchedule stops the headless harness' immediate timer from recursing.
local POLL = 0.25
local function refresh()
	pending = false
	if not enabled then return end
	Threat.Draw()
	if Threat.active and C.InCombat() then Threat.Schedule(POLL) end
end
function Threat.Schedule(delay)
	if pending or inSchedule or not enabled then return end
	inSchedule, pending = true, true
	C.After(delay or 0.2, refresh)
	inSchedule = false
end

-- A threat event only sets a flag and makes sure a timer is waiting.
local function mark() Threat.Schedule(0.2) end

-- Live report for /huntsman debug and /huntsman threat debug.
function Threat.Debug()
	local out = {}
	local function have(n) return C.Fn(n) ~= nil and "yes" or "NO" end
	out[#out + 1] = "threat APIs: UnitDetailedThreatSituation " .. have("UnitDetailedThreatSituation") ..
		", UnitThreatSituation " .. have("UnitThreatSituation") ..
		", ShouldUnitThreatValuesBeSecret " .. have("ShouldUnitThreatValuesBeSecret") ..
		", events " .. tostring(ns.registered.UNIT_THREAT_LIST_UPDATE) .. "/" .. tostring(ns.registered.UNIT_THREAT_SITUATION_UPDATE) ..
		", unit-filtered " .. tostring(ns.unitRegistered.UNIT_THREAT_LIST_UPDATE == true)
	if not mdb or not enabled then
		out[#out + 1] = "threat window: off"
		return out
	end
	if not targetOK() then
		out[#out + 1] = "threat window: on, no attackable target (target something, then run this in and out of combat)"
		return out
	end
	local list = Threat.Collect()
	local parts = {}
	for _, r in ipairs(list) do
		parts[#parts + 1] = (r.unit or "?") .. "=" .. (r.pct and (math.floor(r.pct + 0.5) .. "%") or "-") ..
			"/" .. tostring(r.status) .. (r.hidden and " hidden" or "")
	end
	out[#out + 1] = "threat on target (pct/level): " .. table.concat(parts, ", ") .. " -> " .. Threat.Mode(list) ..
		(C.InCombat() and " (in combat)" or " (out of combat)") ..
		", values secret for you: " .. tostring(C.ThreatValuesSecret("player", Threat.MOB))
	return out
end

function Threat.Frame() return frame end
function Threat.Pending() return pending end

ns.RegisterModule({
	id = "threat", name = "Threat window", default = true, cityHide = true,
	cityLabel = "Threat window",
	desc = "Threat on your target: you, your pet and your group, highest first. The top bar is red; the rest use each class colour (your pet is a darker hunter green). Against bosses the game hides the percent, so it shows OK / High / Aggro instead.",
	defaults = { pet = true, group = true, warn = Threat.WARN_DEFAULT, rows = 5, alert = false, hints = false },
	OnEnable = function()
		mdb = ns.ModuleDB("threat")
		enabled = true
		build()
		lastLevel, rosterDirty, hintAt, lastHint = "ok", true, -10, nil
		drawn.valid = false
		-- Events only mark and schedule one refresh (no work per event). The
		-- game delivers the two threat events for your target, you and your pet
		-- only (see ns.UNIT_EVENTS).
		ns.On("UNIT_THREAT_LIST_UPDATE", OWNER, mark)
		ns.On("UNIT_THREAT_SITUATION_UPDATE", OWNER, mark)
		ns.On("PLAYER_TARGET_CHANGED", OWNER, function() lastLevel = "ok"; Threat.Draw(); if Threat.active then Threat.Schedule(POLL) end end)
		ns.On("PLAYER_REGEN_DISABLED", OWNER, mark)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, function() lastLevel = "ok"; Threat.Draw() end)
		ns.On("GROUP_ROSTER_UPDATE", OWNER, function() rosterDirty = true; mark() end)
		ns.On("UNIT_PET", OWNER, function(_, unit) if unit == "player" then rosterDirty = true; mark() end end)
		Threat.Draw()
	end,
	OnDisable = function()
		enabled = false
		if frame then UI.SetWanted(frame, false) end
	end,
})
