-- Huntsman: Modules/Tranq.lua  (module id "tranq", off by default)
-- Tranquilizing Shot alert (Forever 19801, level 60, 20 s cooldown):
-- "Attempts to remove 1 Frenzy effect from an enemy creature" (Everfor).
-- On Forever it removes Frenzy (enrage) effects only, not magic buffs, so we
-- alert on those: target buffs whose dispel type is "Enrage", or whose name is
-- Frenzy / Enrage (English fallback, for effects with no dispel type).
-- Read through C_UnitAuras "HELPFUL" on the target. When the client hides
-- the target's buffs (secret, often in combat) there is no alert: we skip
-- rather than guess. Declan's debug on build 71037: target buffs readable out
-- of combat, hidden in combat, so in practice this alerts out of combat
-- (pre-pull). Only if you know Tranquilizing Shot. No combat log.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Tranq = {}
ns.Tranq = Tranq

local OWNER = "module:tranq"
Tranq.SPELL = 19801
Tranq.NAMES = { Frenzy = true, Enrage = true, Enraged = true }

local mdb
local frame
Tranq.last = { readable = nil } -- for /huntsman debug

-- The enrage on the target that Tranquilizing Shot can remove: its name, or nil.
-- Second return: false when the buffs could not be read.
function Tranq.Enrage()
	if not C.CanAttack("target") or C.IsDead("target") then return nil, true end
	local auras, readable = C.Auras("target", "HELPFUL")
	Tranq.last.readable = readable
	for _, a in ipairs(auras) do
		if a.dispel == "Enrage" or (a.name and Tranq.NAMES[a.name]) then return a.name or "Enrage", readable end
	end
	return nil, readable
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Tranq", UIParent)
	frame:SetSize(170, 20)
	UI.Skin(frame, 0.8)
	local t = UI.Text(frame, "normal")
	t:SetPoint("CENTER", 0, 0)
	t:SetTextColor(1, 0.55, 0.1, 1)
	frame.text = t
	UI.RegisterMovable(frame, "tranq", { label = "Tranq", point = "CENTER", x = 0, y = 120, hideWith = "tranq",
		preview = function(f, on) if on then f.text:SetText("TRANQ: Frenzy"); f.text.huntsmanText = nil end end })
	return frame
end

function Tranq.Check()
	if not frame or not mdb then return end
	if not C.SpellKnown(Tranq.SPELL) then UI.SetWanted(frame, false); return end
	local name = Tranq.Enrage()
	if not name then UI.SetWanted(frame, false); return end
	local cd = C.SpellCooldown(Tranq.SPELL)
	ns.Put(frame.text, "TRANQ: " .. name .. ((cd and cd > 0) and string.format(" (%.0f s)", cd) or ""))
	UI.SetWanted(frame, true)
	if mdb.notify ~= false then
		UI.Notice("tranq:" .. (C.GUID("target") or "target"), "Tranquilizing Shot: target has " .. name .. ".",
			{ throttle = 15, sound = mdb.sound and "RAID_WARNING" or nil })
	end
end

ns.RegisterModule({
	id = "tranq", name = "Tranquilizing Shot alert", default = false, cityHide = true,
	cityLabel = "Tranq alert",
	desc = "Shows TRANQ when your target has a Frenzy or Enrage effect you can remove. Needs Tranquilizing Shot; skipped when the game hides the target's buffs.",
	defaults = { notify = true, sound = false },
	OnEnable = function()
		mdb = ns.ModuleDB("tranq")
		build()
		local check = ns.Coalesce(function() Tranq.Check() end, 0.2)
		ns.On("UNIT_AURA", OWNER, function(_, unit) if unit == "target" then check() end end)
		ns.On("PLAYER_TARGET_CHANGED", OWNER, function() Tranq.Check() end)
		ns.On("SPELL_UPDATE_COOLDOWN", OWNER, check)
		ns.On("SPELLS_CHANGED", OWNER, function() Tranq.Check() end)
		Tranq.Check()
	end,
	OnDisable = function() if frame then UI.SetWanted(frame, false) end end,
})

function Tranq.Frame() return frame end
