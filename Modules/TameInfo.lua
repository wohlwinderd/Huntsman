-- Huntsman: Modules/TameInfo.lua  (module id "tame", on by default)
-- v0.5.5: hover a beast you could tame and its tooltip gets a Huntsman line
-- with the pet ability ranks it teaches when tamed, and its family.
--   Teaches: Bite (Rank 4), Furious Howl (Rank 2)
--   Wolf - Classic data, may differ on Forever
-- Which beast teaches which rank is CLASSIC data (TameData.lua, from
-- Petopia Classic): the Forever client does not ship that table, so the line
-- says so. Ranks and abilities Forever removed are filtered out; the family
-- lists are Forever client data. A beast not in the table gets its family's
-- abilities instead ("Wolf can learn: Bite, Dash, Furious Howl").
-- v0.5.6: the beast list and families come from Zockify's Forever pet finder
-- (row[3] == "F"). Zockify has no per-beast ranks, so:
--   Forever beast with Classic ranks: "Teaches: ..." + "Wolf - ranks are Classic data, may differ on Forever"
--   Forever beast, no ranks known:    "Wolf can learn: ..." (Forever data, no label)
--   Not on the Forever list:          as v0.5.5, labelled "Classic data".
-- Hook: TooltipDataProcessor (modern clients), else GameTooltip
-- OnTooltipSetUnit. Secret values (GUID, family) are skipped, never compared.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Tame = {}
ns.TameInfo = Tame

local mdb
local hooked = false
Tame.last = {} -- for /huntsman debug: hook used, last unit seen

-- NPC id from a creature GUID ("Creature-0-1-2-3-<npc>-<spawn>"), or nil.
function Tame.NpcID(guid)
	if type(guid) ~= "string" or C.IsSecret(guid) then return nil end
	local kind, npc = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" then return nil end
	return tonumber(npc)
end

-- "Bite 4, Furious Howl 2" -> "Bite (Rank 4), Furious Howl (Rank 2)"
function Tame.Pretty(list)
	if type(list) ~= "string" or list == "" then return nil end
	local out = {}
	for item in list:gmatch("[^,]+") do
		item = item:gsub("^%s+", ""):gsub("%s+$", "")
		local name, rank = item:match("^(.-)%s+(%d+)$")
		out[#out + 1] = name and (name .. " (Rank " .. rank .. ")") or item
	end
	return table.concat(out, ", ")
end

-- Tooltip lines for a unit: { {text, r, g, b}, ... }, or nil and a reason
-- (v0.5.7: the reason shows in /huntsman debug, e.g. "not a beast").
function Tame.Lines(unit)
	local D = ns.TameData
	if not D or not unit then return nil, "no data" end
	if C.IsSecret(unit) then return nil, "secret unit" end
	if C.Call(C.Fn("UnitIsPlayer"), unit) == true then return nil, "player" end
	if C.Call(C.Fn("UnitPlayerControlled"), unit) == true then return nil, "someone's pet" end
	if not C.CanAttack(unit) then return nil, "not attackable" end
	local rawFamily = C.Call(C.Fn("UnitCreatureFamily"), unit)
	local family = C.Str(rawFamily)
	local guid = C.GUID(unit)
	local npc = Tame.NpcID(guid)
	local row = npc and D.npc[npc]
	if not family and not row then
		if C.IsSecret(rawFamily) or (guid ~= nil and C.IsSecret(guid)) then return nil, "family / GUID secret" end
		return nil, "not a beast" -- not a beast with a family
	end
	family = family or row[1]
	local lines = {}
	local forever = row and row[3] == "F"
	if row and forever then
		local t = Tame.Pretty(row[2])
		if t then
			lines[1] = { "Teaches: " .. t, 0.67, 0.83, 0.45 }
			lines[2] = { family .. " - ranks are Classic data, may differ on Forever", 0.6, 0.6, 0.6 }
			return lines
		end
		row = nil -- family line below
	end
	if row then
		local t = Tame.Pretty(row[2])
		if t then
			lines[1] = { "Teaches: " .. t, 0.67, 0.83, 0.45 }
		else
			lines[1] = { "Teaches no ability rank", 0.8, 0.8, 0.8 }
		end
		lines[2] = { family .. " - " .. (D.source or "Classic data") .. ", may differ on Forever", 0.6, 0.6, 0.6 }
	else
		local f = D.families[family]
		if not f then return nil end
		lines[1] = { family .. " can learn: " .. table.concat(f, ", "), 0.67, 0.83, 0.45 }
	end
	return lines
end

local function onUnitTooltip(tip)
	if not mdb or not (ns.modules.tame and ns.modules.tame.enabled) then return end
	if tip ~= GameTooltip then return end
	local ok, _, unit = pcall(tip.GetUnit, tip)
	if not ok or not unit or C.IsSecret(unit) then return end
	local lines, why = Tame.Lines(unit)
	Tame.last.unit, Tame.last.lines, Tame.last.why = unit, lines and #lines or 0, why
	if not lines then return end
	for _, l in ipairs(lines) do tip:AddLine(l[1], l[2], l[3], l[4], true) end
	-- v0.5.7: no tip:Show() from the TooltipDataProcessor post-call: the
	-- game sizes the tooltip itself, and calling Show from addon code there
	-- can taint GameTooltip (nameplates, world units). Old hook still needs it.
	if Tame.last.hook == "OnTooltipSetUnit" and tip.Show then tip:Show() end
end
Tame.OnUnitTooltip = onUnitTooltip

local function hook()
	if hooked then return end
	local P = _G.TooltipDataProcessor
	local E = _G.Enum and _G.Enum.TooltipDataType
	if P and P.AddTooltipPostCall and E and E.Unit then
		local ok = pcall(P.AddTooltipPostCall, E.Unit, function(tip) onUnitTooltip(tip) end)
		if ok then hooked = true; Tame.last.hook = "TooltipDataProcessor" ; return end
	end
	if GameTooltip and GameTooltip.HookScript then
		local ok = pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", onUnitTooltip)
		if ok then hooked = true; Tame.last.hook = "OnTooltipSetUnit" end
	end
end

function Tame.Debug()
	local D = ns.TameData
	local n = 0
	local f = 0
	if D then for _, r in pairs(D.npc) do n = n + 1; if r[3] == "F" then f = f + 1 end end end
	return "tame tooltips: hook " .. tostring(Tame.last.hook or "none") .. ", beasts in table " .. n .. " (" .. f .. " Forever, " .. (n - f) .. " Classic only), last unit " .. tostring(Tame.last.unit) .. " (" .. tostring(Tame.last.lines or 0) .. " lines" .. (Tame.last.why and (": " .. Tame.last.why) or "") .. ")"
end

ns.RegisterModule({
	id = "tame", name = "Tame info in tooltips", default = true, cityHide = false,
	desc = "Hover a beast: its tooltip shows the pet ability ranks it teaches when tamed (Classic data, may differ on Forever) and its family (Forever beast list from Zockify), or the family's abilities.",
	OnEnable = function()
		mdb = ns.ModuleDB("tame")
		hook()
	end,
	OnDisable = function() end,
})
