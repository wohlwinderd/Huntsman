-- Huntsman: Modules/Range.lua  (module id "deadzone")
-- A compact pill for your hostile target: MELEE, DEAD ZONE (Forever: ranged
-- abilities do not work within 8 yd), IN RANGE, or TOO FAR. Range comes in
-- bands from the game's own spell range checks, never exact yards:
--   shoot  = C_Spell.IsSpellInRange(Auto Shot)      (false inside 8 yd and beyond max range)
--   melee  = C_Spell.IsSpellInRange(Wing Clip / Raptor Strike / Mongoose Bite)
--   close  = CheckInteractDistance(target, 2)       (about 11 yd; may be refused in combat)
-- When "close" is refused, a failed shot check is read from the previous
-- band: coming from melee or the dead zone it is the dead zone, otherwise
-- too far. Such a band is marked as a guess (shown with "?").
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Range = {}
ns.Range = Range

local OWNER = "module:deadzone"
Range.AUTO_SHOT = 75
Range.MELEE_SPELLS = { 2974, 2973, 1495 } -- Wing Clip, Raptor Strike, Mongoose Bite
Range.DEAD_ZONE_YARDS = 8
Range.LABELS = {
	melee = { "MELEE", 1, 0.6, 0.2 },
	deadzone = { "DEAD ZONE", 1, 0.25, 0.25 },
	range = { "IN RANGE", 0.4, 1, 0.4 },
	far = { "TOO FAR", 0.7, 0.7, 0.7 },
	noshot = { "NO SHOT", 0.7, 0.7, 0.7 },
}

local frame
local last -- last band, for the guess rule
local elapsed = 0

-- Spell names do not change in a session: ask the game once per spell.
local names = {}
local function spell(id)
	local n = names[id]
	if n then return n end
	n = C.SpellName(id)
	if type(n) == "string" and n ~= "" then names[id] = n; return n end
	return id
end

-- Pure: band from the three checks (true/false/nil) and the previous band.
-- Returns band, guess.
function Range.Classify(shoot, melee, close, prev)
	if shoot == true then return "range", false end
	if melee == true then return "melee", false end
	if shoot == false then
		if close == true then return "deadzone", false end
		if close == false then return "far", false end
		if prev == "melee" or prev == "deadzone" then return "deadzone", true end
		return "far", true
	end
	return "noshot", false
end

-- Current band for "target", or nil when there is no hostile target.
function Range.Band(unit)
	unit = unit or "target"
	if not C.CanAttack(unit) then last = nil; return nil end
	local shoot = C.SpellInRange(spell(Range.AUTO_SHOT), unit)
	local melee
	for _, id in ipairs(Range.MELEE_SPELLS) do
		melee = C.SpellInRange(spell(id), unit)
		if melee ~= nil then break end
	end
	local close
	if shoot == false and melee ~= true then close = C.WithinTradeRange(unit) end
	local band, guess = Range.Classify(shoot, melee, close, last)
	last = band
	Range.bandAt = C.Now() -- others (Auto Shot) reuse a fresh reading instead of asking again
	return band, guess
end

-- Last band read (Auto Shot uses this; no extra range calls).
function Range.Last() return last end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Range", UIParent)
	frame:SetSize(96, 20)
	UI.Skin(frame, 0.8)
	local t = UI.Text(frame, "normal")
	t:SetPoint("CENTER", 0, 0)
	t:SetJustifyH("CENTER")
	frame.text = t
	UI.RegisterMovable(frame, "range", { label = "Range", point = "CENTER", x = 0, y = -120, hideWith = "deadzone",
		preview = function(f, on)
			if on then f.text:SetText("IN RANGE"); f.text:SetTextColor(0.4, 1, 0.4, 1); f.painted = false end
		end })
	return frame
end

function Range.Refresh()
	if not frame then return end
	local band, guess = Range.Band("target")
	if not band then UI.SetWanted(frame, false); return end
	if frame.band ~= band or frame.guess ~= guess or frame.painted ~= true then
		local l = Range.LABELS[band]
		frame.text:SetText(l[1] .. (guess and "?" or ""))
		frame.text:SetTextColor(l[2], l[3], l[4], 1)
		frame.painted = true
	end
	frame.band, frame.guess = band, guess
	UI.SetWanted(frame, true)
end

ns.RegisterModule({
	id = "deadzone", name = "Range and dead zone", default = true, cityHide = true,
	cityLabel = "Range pill",
	desc = "A small pill for your hostile target: MELEE, DEAD ZONE (within 8 yd), IN RANGE or TOO FAR. Bands from the game's spell range checks, not exact yards.",
	OnEnable = function()
		build()
		frame:SetScript("OnUpdate", ns.ProfWrap("tick:deadzone", function(_, dt)
			elapsed = elapsed + (dt or 0)
			if elapsed < 0.15 then return end
			elapsed = 0
			Range.Refresh()
		end))
		ns.On("PLAYER_TARGET_CHANGED", OWNER, function() last = nil; Range.Refresh() end)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, Range.Refresh)
		Range.Refresh()
	end,
	OnDisable = function()
		if frame then frame:SetScript("OnUpdate", nil); UI.SetWanted(frame, false) end
	end,
})

function Range.Frame() return frame end
