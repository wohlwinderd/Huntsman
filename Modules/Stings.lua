-- Huntsman: Modules/Stings.lua  (module id "stings", off by default)
-- Timers for your Hunter's Mark and stings on your current target.
-- * Durations on Forever (Everfor, build 71037): Hunter's Mark 2 min,
--   Serpent Sting 15 s, Scorpid Sting 20 s, Viper Sting 8 s. Only one sting
--   per Hunter per target, so a new sting replaces the old one.
-- * First choice: your own debuffs on the target (C_UnitAuras, filter
--   "HARMFUL|PLAYER") when the client lets us read them.
-- * When the auras are secret (often in combat), fall back to your own casts
--   on that target (UNIT_SPELLCAST_SUCCEEDED + target GUID) and the known
--   durations. A cast that misses still shows a bar until the aura is
--   readable again and says it is gone.
-- No combat log. Bars hide when the target dies or you change target.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Stings = {}
ns.Stings = Stings

local OWNER = "module:stings"
Stings.SPELLS = {
	{ id = 1130, key = "mark", duration = 120 },  -- Hunter's Mark
	{ id = 1978, key = "sting", duration = 15 },  -- Serpent Sting
	{ id = 3043, key = "sting", duration = 20 },  -- Scorpid Sting
	{ id = 3034, key = "sting", duration = 8 },   -- Viper Sting
}
Stings.MAX = 2
Stings.CURRENT = "current-target" -- key when the game hides the target's GUID
Stings.GRACE = 2 -- seconds a cast may take to land before a readable "not there" drops it

local mdb
local frame
local byGuid = {} -- guid -> { mark = {name, ends, duration}, sting = {...} }
Stings.byGuid = byGuid

-- The tracked spell for a cast or aura: its entry, or nil (matched by name, any rank).
function Stings.Lookup(spellID, name)
	for _, s in ipairs(Stings.SPELLS) do
		if spellID == s.id then return s end
	end
	name = name or (type(spellID) == "number" and C.SpellName(spellID)) or nil
	if not name then return nil end
	for _, s in ipairs(Stings.SPELLS) do
		if C.SpellName(s.id) == name then return s end
	end
	return nil
end

function Stings.OnCast(spellID, t)
	local s = Stings.Lookup(spellID)
	if not s then return nil end
	local g = C.GUID("target") or Stings.CURRENT
	t = t or C.Now()
	byGuid[g] = byGuid[g] or {}
	byGuid[g][s.key] = { name = C.SpellName(spellID) or C.SpellName(s.id), at = t, ends = t + s.duration, duration = s.duration }
	return s.key
end

-- Rows for the current target: list of { name, left, duration }.
-- Uses readable auras when possible, else the cast timers.
function Stings.Rows(t)
	t = t or C.Now()
	local rows = {}
	if not C.CanAttack("target") or C.IsDead("target") then return rows end
	local g = C.GUID("target") or Stings.CURRENT
	local auras, readable = C.Auras("target", "HARMFUL|PLAYER")
	local found = {}
	for _, a in ipairs(auras) do
		local s = Stings.Lookup(a.spellId, a.name)
		if s and not found[s.key] then -- the PLAYER filter already keeps only yours
			local left = a.expires and a.expires > 0 and (a.expires - t) or nil
			local dur = (a.duration and a.duration > 0) and a.duration or s.duration
			if not left then
				local c = g and byGuid[g] and byGuid[g][s.key]
				left = c and (c.ends - t) or dur
			end
			found[s.key] = { a.name or C.SpellName(s.id) or "?", math.max(left, 0), dur }
		end
	end
	local saved = g and byGuid[g]
	if saved then
		for key, c in pairs(saved) do
			if c.ends <= t then
				saved[key] = nil
			elseif not found[key] then
				-- In combat an empty aura list can mean "hidden", so a cast is only
				-- dropped as missed when the auras are readable out of combat.
				if readable and not C.InCombat() and t - (c.at or 0) > Stings.GRACE then
					saved[key] = nil -- the game says it is not there (missed, resisted or removed)
				else -- hidden auras, or just cast (the shot may still be in flight)
					found[key] = { c.name or "?", c.ends - t, c.duration }
				end
			end
		end
	end
	if found.mark and mdb.mark ~= false then rows[#rows + 1] = found.mark end
	if found.sting and mdb.sting ~= false then rows[#rows + 1] = found.sting end
	return rows
end

-- Drop timers for mobs that are long gone so the table stays small.
function Stings.Prune(t)
	t = t or C.Now()
	for g, v in pairs(byGuid) do
		local any = false
		for k, c in pairs(v) do if c.ends > t then any = true else v[k] = nil end end
		if not any then byGuid[g] = nil end
	end
end

local fmt = function(s)
	if s >= 60 then return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60)) end
	return string.format("%.1f", s)
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Stings", UIParent)
	frame:SetSize(170, 16 * Stings.MAX)
	frame.bars = {}
	for i = 1, Stings.MAX do
		local b = UI.Bar(frame, 170, 14)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
		b:Hide()
		frame.bars[i] = b
	end
	UI.Skin(frame, 0.5)
	UI.RegisterMovable(frame, "stings", { label = "Stings", point = "CENTER", x = 220, y = -150, hideWith = "stings",
		preview = function(f, on)
			if not on then return end
			local s = { { "Hunter's Mark", 114, 120 }, { "Serpent Sting", 12.3, 15 } }
			for i, b in ipairs(f.bars) do
				local r = s[i]
				b.maxv, b.left.huntsmanText, b.right.huntsmanText = nil, nil, nil
				b:SetMinMaxValues(0, r[3]); b:SetValue(r[2]); b.left:SetText(r[1]); b.right:SetText(fmt(r[2])); b:Show()
			end
		end })
	return frame
end

function Stings.Draw(t)
	if not frame or not mdb then return end
	local rows = Stings.Rows(t)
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
	id = "stings", name = "Mark and sting timers", default = false, cityHide = true,
	cityLabel = "Sting bars",
	desc = "Bars for your Hunter's Mark and your sting (Serpent, Scorpid or Viper) on the current target. Uses your debuffs when readable, else your own casts.",
	defaults = { mark = true, sting = true },
	OnEnable = function()
		mdb = ns.ModuleDB("stings")
		build()
		local acc, pruneAcc = 0, 0
		frame:SetScript("OnUpdate", ns.ProfWrap("tick:stings", function(_, dt)
			acc = acc + (dt or 0)
			if acc < 0.1 then return end
			pruneAcc = pruneAcc + acc
			acc = 0
			if pruneAcc > 30 then pruneAcc = 0; Stings.Prune() end
			Stings.Draw()
		end))
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) then return end
			if Stings.OnCast(spellID) then Stings.Draw() end
		end)
		local redraw = ns.Coalesce(function() Stings.Draw() end, 0.1)
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "target" then redraw() end end)
		ns.On("PLAYER_TARGET_CHANGED", OWNER, function() byGuid[Stings.CURRENT] = nil; Stings.Draw() end)
		Stings.Draw()
	end,
	OnDisable = function()
		if frame then frame:SetScript("OnUpdate", nil); UI.SetWanted(frame, false) end
	end,
})

function Stings.Frame() return frame end
