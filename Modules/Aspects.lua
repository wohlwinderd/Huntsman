-- Huntsman: Modules/Aspects.lua  (module id "aspects", off by default)
-- Reminders when no Hunter aspect is up, or no tracking is on.
-- * Aspects: player buffs through C_UnitAuras, matched by spell name (any
--   rank) against the aspects you know. Auras can be secret in combat: then
--   no reminder is shown (never a guess).
--   When: you are in combat or target something hostile; optionally any
--   time out of combat (/huntsman aspects ooc on).
-- * Tracking: C_Minimap tracking info, only if you know a tracking spell;
--   out of combat and not in a city or inn (it is lost on death).
-- A small pill (movable) while something is missing, plus one throttled
-- on-screen notice. Never chat.
-- Spell ids (rank 1), all on Forever per Everfor, build 1.60.1.71037.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Aspects = {}
ns.Aspects = Aspects

local OWNER = "module:aspects"
Aspects.ASPECTS = { 13165, 13163, 5118, 13159, 13161, 20043 } -- Hawk, Monkey, Cheetah, Pack, Beast, Wild
Aspects.TRACKING = { 1494, 19883, 19884, 19885, 19880, 19878, 19882, 19879 } -- Beasts .. Dragonkin, Hidden

local mdb
local frame

local function knownNames(ids)
	local names, any = {}, false
	for _, id in ipairs(ids) do
		if C.SpellKnown(id) then
			local n = C.SpellName(id)
			if n then names[n] = true; any = true end
		end
	end
	return names, any
end

-- Last state read out of combat (Forever hides your buffs in combat), and
-- updated by your own aspect casts. Used in combat instead of guessing.
Aspects.known = nil

-- Is an aspect up? true / false, or nil when it cannot be read (secret).
function Aspects.HasAspect()
	local v = Aspects.ReadAspect()
	-- In combat an empty buff list can mean "hidden": only a seen aspect is trusted.
	if v == false and C.InCombat() then v = nil end
	if v ~= nil then Aspects.known = v; return v end
	if C.InCombat() then return Aspects.known end
	return nil
end

function Aspects.ReadAspect()
	local names, any = knownNames(Aspects.ASPECTS)
	if not any then return true end -- knows no aspect: nothing to remind
	local auras, readable = C.Auras("player", "HELPFUL")
	for _, a in ipairs(auras) do
		if a.name and names[a.name] then return true end
		if a.spellId then
			local n = C.SpellName(a.spellId)
			if n and names[n] then return true end
		end
	end
	if not readable then return nil end
	return false
end

-- Is tracking on? true / false / nil (cannot say or knows no tracking).
function Aspects.HasTracking()
	local _, any = knownNames(Aspects.TRACKING)
	if not any then return true end
	local on = C.TrackingActive()
	return on
end

-- What is missing right now: { aspect = bool, tracking = bool }.
function Aspects.Missing()
	local inCombat = C.InCombat()
	local hostile = C.CanAttack("target") and not C.IsDead("target")
	local miss = {}
	if C.IsDead("player") then return miss end
	if inCombat or hostile or mdb.outOfCombat then
		miss.aspect = Aspects.HasAspect() == false
	end
	if mdb.tracking ~= false and not inCombat and not C.IsResting() then
		miss.tracking = Aspects.HasTracking() == false
	end
	return miss
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Aspects", UIParent)
	frame:SetSize(120, 20)
	UI.Skin(frame, 0.8)
	local t = UI.Text(frame, "normal")
	t:SetPoint("CENTER", 0, 0)
	t:SetTextColor(1, 0.4, 0.3, 1)
	frame.text = t
	UI.RegisterMovable(frame, "aspects", { label = "Aspects", point = "CENTER", x = 150, y = -120, hideWith = "aspects",
		preview = function(f, on) if on then f.text:SetText("NO ASPECT") end end })
	return frame
end

function Aspects.Refresh()
	if not frame or not mdb then return end
	local miss = Aspects.Missing()
	local parts = {}
	if miss.aspect then parts[#parts + 1] = "NO ASPECT" end
	if miss.tracking then parts[#parts + 1] = "NO TRACKING" end
	if #parts == 0 then UI.SetWanted(frame, false); return end
	frame.text:SetText(table.concat(parts, "  "))
	frame:SetWidth(#parts == 2 and 210 or 120)
	UI.SetWanted(frame, true)
	if mdb.notify ~= false and not C.InCombat() then -- notices out of combat only
		if miss.aspect then UI.Notice("aspects:aspect", "No aspect active.", { throttle = tonumber(mdb.throttle) or 120, sound = mdb.sound and "RAID_WARNING" or nil }) end
		if miss.tracking then UI.Notice("aspects:tracking", "No tracking active.", { throttle = 600 }) end
	end
end

local pending = false
local function schedule()
	if pending then return end
	pending = true
	C.After(0.5, function() pending = false; Aspects.Refresh() end)
end

ns.RegisterModule({
	id = "aspects", name = "Aspect and tracking reminders", default = false, cityHide = true,
	cityLabel = "Aspect pill",
	desc = "Shows NO ASPECT when you fight or target a hostile mob without an aspect, and NO TRACKING out of combat when tracking is off. One quiet notice; nothing when the game hides your buffs.",
	defaults = { notify = true, sound = false, outOfCombat = false, tracking = true, throttle = 120 },
	OnEnable = function()
		mdb = ns.ModuleDB("aspects")
		build()
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "player" then schedule() end end)
		ns.On("PLAYER_TARGET_CHANGED", OWNER, schedule)
		ns.On("PLAYER_REGEN_DISABLED", OWNER, schedule)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, schedule)
		ns.On("MINIMAP_UPDATE_TRACKING", OWNER, schedule)
		ns.On("SPELLS_CHANGED", OWNER, schedule)
		ns.On("PLAYER_ALIVE", OWNER, schedule)
		ns.On("PLAYER_UNGHOST", OWNER, schedule)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, schedule)
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) or type(spellID) ~= "number" then return end
			local n = C.SpellName(spellID)
			if not n then return end
			for _, id in ipairs(Aspects.ASPECTS) do
				if C.SpellName(id) == n then Aspects.known = true; schedule(); return end
			end
		end)
		Aspects.Refresh()
	end,
	OnDisable = function() if frame then UI.SetWanted(frame, false) end end,
})

function Aspects.Frame() return frame end
