-- Huntsman: Modules/Traps.lua  (module id "traps", off by default)
-- Shared trap cooldown and Feign Death cooldown, as two small bars.
-- * Forever: all traps share one 30 s cooldown (Nov 2 patch notes); Feign
--   Death has a 30 s cooldown and lasts up to 6 min (Everfor 5384).
-- * Read from C_Spell.GetSpellCooldown when its values are clean; the global
--   cooldown is ignored (isOnGCD, or a duration of 1.5 s or less).
-- * When the client hides the values (secret), fall back to your own casts
--   (UNIT_SPELLCAST_SUCCEEDED on "player") plus the known 30 s.
-- * While you are feigning, a line shows how long Feign Death has left
--   (out of combat, from your own buff, which is readable then).
-- Only spells you know are shown. No combat log.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Traps = {}
ns.Traps = Traps

local OWNER = "module:traps"
Traps.TRAPS = { 1499, 13795, 13809, 13813 } -- Freezing, Immolation, Frost, Explosive (rank 1)
Traps.FEIGN = 5384
Traps.TRAP_CD = 30
Traps.FEIGN_CD = 30
Traps.FEIGN_DURATION = 360

local mdb
local frame
local casts = {} -- key -> time of your last cast ("trap" / "feign")
Traps.casts = casts

local function nameSet(ids)
	local s = {}
	for _, id in ipairs(ids) do local n = C.SpellName(id); if n then s[n] = id end end
	return s
end

-- First trap you know (any trap reads the shared cooldown), or nil.
function Traps.KnownTrap()
	for _, id in ipairs(Traps.TRAPS) do
		if C.SpellKnown(id) then return id end
	end
	return nil
end

-- Which tracked key a cast belongs to: "trap", "feign" or nil (any rank, by name).
function Traps.Classify(spellID)
	if type(spellID) ~= "number" then return nil end
	local n = C.SpellName(spellID)
	if spellID == Traps.FEIGN or (n and n == C.SpellName(Traps.FEIGN)) then return "feign" end
	for _, id in ipairs(Traps.TRAPS) do
		if spellID == id then return "trap" end
	end
	if n and nameSet(Traps.TRAPS)[n] then return "trap" end
	return nil
end

function Traps.OnCast(spellID, t)
	local k = Traps.Classify(spellID)
	if k then casts[k] = t or C.Now() end
	return k
end

-- Seconds left: clean API value first, else own-cast fallback. 0 = ready.
-- Second return says where it came from: "api" or "cast".
function Traps.Remaining(key, t)
	t = t or C.Now()
	local spell = key == "feign" and Traps.FEIGN or Traps.KnownTrap()
	if not spell then return nil end
	local left = C.SpellCooldown(spell, t)
	if left then return left, "api" end
	local at = casts[key]
	if not at then return 0, "cast" end
	local cd = key == "feign" and Traps.FEIGN_CD or Traps.TRAP_CD
	return math.max(at + cd - t, 0), "cast"
end

-- Feign Death time left while you are feigning (your own buff), or nil.
function Traps.FeignLeft(t)
	if C.InCombat() then return nil end -- auras are read out of combat only
	local want = C.SpellName(Traps.FEIGN)
	local auras = C.Auras("player", "HELPFUL")
	for _, a in ipairs(auras) do
		if a.spellId == Traps.FEIGN or (want and a.name == want) then
			if a.expires and a.expires > 0 then return math.max(a.expires - (t or C.Now()), 0) end
			local at = casts.feign
			if at then return math.max(at + Traps.FEIGN_DURATION - (t or C.Now()), 0) end
			return 0
		end
	end
	return nil
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Traps", UIParent)
	frame:SetSize(160, 46)
	frame.bars = {}
	for i = 1, 3 do
		local b = UI.Bar(frame, 160, 14)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
		b:SetMinMaxValues(0, 30)
		b:Hide()
		frame.bars[i] = b
	end
	UI.Skin(frame, 0.5)
	UI.RegisterMovable(frame, "traps", { label = "Traps", point = "CENTER", x = -220, y = -150, hideWith = "traps",
		preview = function(f, on)
			if not on then return end
			local s = { { "Traps", 12, "12.0" }, { "Feign Death", 25, "25.0" } }
			for i, b in ipairs(f.bars) do
				local r = s[i]
				b.maxv, b.left.huntsmanText, b.right.huntsmanText = nil, nil, nil
				if r then b:SetMinMaxValues(0, 30); b:SetValue(r[2]); b.left:SetText(r[1]); b.right:SetText(r[3]); b:Show() else b:Hide() end
			end
		end })
	return frame
end

local function fmt(s)
	if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60)) end
	return string.format("%.1f", s)
end
Traps.Format = fmt

-- Rows to show now: list of { label, left, max }.
function Traps.Rows(t)
	t = t or C.Now()
	local rows = {}
	if mdb.traps ~= false and Traps.KnownTrap() then
		local left = Traps.Remaining("trap", t)
		if left and left > 0 then rows[#rows + 1] = { "Traps", left, Traps.TRAP_CD } end
	end
	if mdb.feign ~= false and C.SpellKnown(Traps.FEIGN) then
		local left = Traps.Remaining("feign", t)
		if left and left > 0 then rows[#rows + 1] = { "Feign Death", left, Traps.FEIGN_CD } end
		local up = Traps.FeignLeft(t)
		if up then rows[#rows + 1] = { "Feigning", up, Traps.FEIGN_DURATION } end
	end
	return rows
end

function Traps.Draw(t)
	if not frame or not mdb then return end
	local rows = Traps.Rows(t)
	UI.SetWanted(frame, #rows > 0)
	if #rows == 0 then return end
	for i, b in ipairs(frame.bars) do
		local r = rows[i]
		if r then
			if b.maxv ~= r[3] then b.maxv = r[3]; b:SetMinMaxValues(0, r[3]) end
			b:SetValue(r[2]); ns.Put(b.left, r[1]); ns.Put(b.right, fmt(r[2]))
			if not b:IsShown() then b:Show() end
		elseif b:IsShown() then
			b:Hide()
		end
	end
end

ns.RegisterModule({
	id = "traps", name = "Traps and Feign Death", default = false, cityHide = true,
	cityLabel = "Trap bars",
	desc = "Bars for the shared trap cooldown (30 s) and the Feign Death cooldown, shown only while they are cooling down, plus how long you can keep feigning.",
	defaults = { traps = true, feign = true },
	OnEnable = function()
		mdb = ns.ModuleDB("traps")
		build()
		local acc = 0
		frame:SetScript("OnUpdate", ns.ProfWrap("tick:traps", function(_, dt)
			acc = acc + (dt or 0)
			if acc < 0.1 then return end
			acc = 0
			Traps.Draw()
		end))
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) then return end
			if Traps.OnCast(spellID) then Traps.Draw() end
		end)
		local redraw = ns.Coalesce(function() Traps.Draw() end, 0.1)
		ns.On("SPELL_UPDATE_COOLDOWN", OWNER, redraw)
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "player" then redraw() end end)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, function() Traps.Draw() end)
		ns.On("PLAYER_DEAD", OWNER, function() casts.feign = nil; Traps.Draw() end)
		Traps.Draw()
	end,
	OnDisable = function()
		if frame then frame:SetScript("OnUpdate", nil); UI.SetWanted(frame, false) end
	end,
})

function Traps.Frame() return frame end
