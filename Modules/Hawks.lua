-- Huntsman: Modules/Hawks.lua
-- Summon Hawk timers (Forever spell 1293241, rank 1): each hawk lasts 18 s and
-- at most 2 are out at once. A third summon replaces the oldest timer.
-- Casts are seen through UNIT_SPELLCAST_SUCCEEDED on "player": the rank-1
-- spell id, or any rank with the same spell name. No combat log, so a hawk
-- that leaves early (for example when its target dies) keeps its bar until
-- the 18 s are up.
-- Optional sound at N seconds left (off by default; /huntsman hawks).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Hawks = {}
ns.Hawks = Hawks

local OWNER = "module:hawks"
Hawks.SPELL = 1293241
Hawks.DURATION = 18
Hawks.MAX = 2

local mdb
local frame
local active = {} -- { start, ends, n, warned }
local count = 0

function Hawks.Active() return active end

local function isHawk(spellID)
	if spellID == Hawks.SPELL then return true end
	local base = C.SpellName(Hawks.SPELL)
	return base ~= nil and C.SpellName(spellID) == base
end
Hawks.IsHawk = isHawk

function Hawks.Prune(t)
	t = t or C.Now()
	for i = #active, 1, -1 do
		if active[i].ends <= t then table.remove(active, i) end
	end
end

function Hawks.Add(t)
	t = t or C.Now()
	Hawks.Prune(t)
	while #active >= Hawks.MAX do table.remove(active, 1) end
	count = count + 1
	active[#active + 1] = { start = t, ends = t + Hawks.DURATION, n = count, warned = false }
end

-- Plays the warning once per hawk when it crosses mdb.warnAt seconds left.
function Hawks.CheckWarn(t)
	if not mdb or mdb.sound ~= true then return 0 end
	local at = tonumber(mdb.warnAt) or 3
	local played = 0
	for _, h in ipairs(active) do
		local left = h.ends - t
		if not h.warned and left <= at and left > 0 then
			h.warned = true
			ns.Sound(mdb.soundKit or "RAID_WARNING")
			played = played + 1
		end
	end
	return played
end

local function build()
	if frame then return frame end
	frame = CreateFrame("Frame", ns.NAME .. "Hawks", UIParent)
	frame:SetSize(180, 14 * Hawks.MAX + 2)
	frame.bars = {}
	for i = 1, Hawks.MAX do
		local b = UI.Bar(frame, 180, 14)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
		b:SetMinMaxValues(0, Hawks.DURATION)
		b:Hide()
		frame.bars[i] = b
	end
	UI.Skin(frame, 0.5)
	UI.RegisterMovable(frame, "hawks", { label = "Hawks", point = "CENTER", x = 0, y = -190, hideWith = "hawks",
		preview = function(f, on)
			for i, b in ipairs(f.bars) do
				if on then
					b:SetValue(i == 1 and 14 or 6); b.left:SetText("Hawk " .. i); b.right:SetText(i == 1 and "14.0" or "6.0"); b:Show()
					b.hv, b.left.hs, b.right.hs = nil, nil, nil
				else
					b:Hide()
				end
			end
		end })
	return frame
end

function Hawks.Draw(t)
	if not frame then return end
	t = t or C.Now()
	Hawks.Prune(t)
	Hawks.CheckWarn(t)
	UI.SetWanted(frame, #active > 0)
	if #active == 0 then return end -- keep the unlocked preview; bars already hidden
	for i = 1, Hawks.MAX do
		local b, h = frame.bars[i], active[i]
		if h then
			local left = math.max(h.ends - t, 0)
			local tenths = math.floor(left * 10 + 0.5)
			-- only touch the bar when the shown tenth (or the bar itself) moved
			if b.hv ~= tenths then
				b.hv = tenths
				b:SetValue(left)
				b.right:SetText(string.format("%.1f", tenths / 10))
			end
			if b.left.hs ~= i then b.left.hs = i; b.left:SetText("Hawk " .. i) end
			if not b:IsShown() then b:Show() end
		else
			b:Hide()
		end
	end
end

ns.RegisterModule({
	id = "hawks", name = "Summon Hawk timers", default = true, cityHide = true,
	cityLabel = "Hawk bars",
	desc = "A bar for each hawk (18 s, up to 2 at once). Optional sound a few seconds before one ends (off by default).",
	defaults = { sound = false, warnAt = 3 },
	OnEnable = function()
		mdb = ns.ModuleDB("hawks")
		build()
		local acc = 0
		frame:SetScript("OnUpdate", ns.ProfWrap("tick:hawks", function(_, dt)
			acc = acc + (dt or 0)
			if acc < 0.05 then return end
			acc = 0
			Hawks.Draw()
		end))
		ns.On("UNIT_SPELLCAST_SUCCEEDED", OWNER, function(_, unit, _, spellID)
			if unit ~= "player" or C.IsSecret(spellID) or type(spellID) ~= "number" then return end
			if isHawk(spellID) then Hawks.Add(); Hawks.Draw() end
		end)
		ns.On("PLAYER_DEAD", OWNER, function() for i = #active, 1, -1 do active[i] = nil end; Hawks.Draw() end)
		Hawks.Draw()
	end,
	OnDisable = function()
		if frame then frame:SetScript("OnUpdate", nil); UI.SetWanted(frame, false) end
	end,
})

function Hawks.Frame() return frame end
