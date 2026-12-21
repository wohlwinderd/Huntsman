-- Huntsman: Compat.lua
-- Every game API Huntsman touches goes through here (same pattern as MWAF and
-- RaidReady). Each wrapper checks the function exists, calls it with pcall and
-- drops secret values, so a missing or restricted API in WoW: Forever returns
-- nil instead of erroring, and nothing secret is compared or saved.
local _, ns = ...
local C = {}
ns.Compat = C

local unpack = unpack or table.unpack

-- True when v is a Midnight-style secret value. Forever has issecretvalue.
function C.IsSecret(v)
	if v == nil then return false end
	local f = _G.issecretvalue
	if type(f) ~= "function" then return false end
	-- issecretvalue takes any value and does not raise; no pcall (this runs thousands of times a minute)
	return f(v) == true
end

-- A number from a number or a numeric string, else nil. Takes exactly one
-- value: callers pass one, so a second return of a multi-return call can
-- never reach tonumber as its base argument (the v0.3.0 HasPetSpells bug).
function C.Num(v)
	if C.IsSecret(v) then return nil end
	if type(v) == "number" then return v end
	if type(v) == "string" then return (tonumber(v)) end
	return nil
end

-- A string from a string or a number, else nil (loyalty names, levels).
function C.Str(v)
	if C.IsSecret(v) then return nil end
	if type(v) == "string" then return v end
	if type(v) == "number" then return tostring(v) end
	return nil
end

-- Returns v, or nil when it is secret.
function C.Clean(v)
	if C.IsSecret(v) then return nil end
	return v
end

-- Deep copy that leaves out secret keys and values (for SavedVariables).
function C.CleanCopy(v, depth)
	depth = depth or 0
	if C.IsSecret(v) then return nil end
	if type(v) ~= "table" then
		local t = type(v)
		if t == "string" or t == "number" or t == "boolean" then return v end
		return nil -- functions, userdata, frames never go into SavedVariables
	end
	if depth > 8 then return nil end
	local out = {}
	for k, val in pairs(v) do
		if not C.IsSecret(k) and (type(k) == "string" or type(k) == "number") then
			local c = C.CleanCopy(val, depth + 1)
			if c ~= nil then out[k] = c end
		end
	end
	return out
end

-- pcall fn with the arguments; returns its results with secrets replaced by nil.
-- v0.5.26: no table or closure per call (this runs hundreds of times a second
-- in a fight). Up to 6 results are handled in place; more fall back to a table.
local function scrub(v)
	if v ~= nil and C.IsSecret(v) then return nil end
	return v
end
local function callResults(ok, ...)
	if not ok then return nil end
	local n = select("#", ...)
	if n == 0 then return end
	if n == 1 then return scrub((...)) end
	if n == 2 then local a, b = ...; return scrub(a), scrub(b) end
	if n == 3 then local a, b, c = ...; return scrub(a), scrub(b), scrub(c) end
	if n == 4 then local a, b, c, d = ...; return scrub(a), scrub(b), scrub(c), scrub(d) end
	if n == 5 then local a, b, c, d, e = ...; return scrub(a), scrub(b), scrub(c), scrub(d), scrub(e) end
	if n == 6 then local a, b, c, d, e, f = ...; return scrub(a), scrub(b), scrub(c), scrub(d), scrub(e), scrub(f) end
	local r = { ... }
	for i = 1, n do r[i] = scrub(r[i]) end
	return unpack(r, 1, n)
end
function C.Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	return callResults(pcall(fn, ...))
end

-- Look up a function: C.Fn("GetTime") or C.Fn("C_PetInfo", "GetPetHappiness").
function C.Fn(a, b)
	if b == nil then
		local f = _G[a]
		return type(f) == "function" and f or nil
	end
	local t = _G[a]
	if type(t) ~= "table" then return nil end
	local f = t[b]
	return type(f) == "function" and f or nil
end

-- First function that exists, from a list of { ns, name } or { name } pairs.
function C.First(list)
	for _, e in ipairs(list) do
		local f = C.Fn(e[1], e[2])
		if f then return f, (e[2] and (e[1] .. "." .. e[2]) or e[1]) end
	end
	return nil
end

function C.Has(a, b) return C.Fn(a, b) ~= nil end

------------------------------------------------------------------------
-- Player and state
------------------------------------------------------------------------
function C.Now()
	local t = C.Call(C.Fn("GetTime"))
	return type(t) == "number" and t or 0
end

function C.InCombat()
	if C.Call(C.Fn("InCombatLockdown")) then return true end
	return C.Call(C.Fn("UnitAffectingCombat"), "player") and true or false
end

-- English class token ("HUNTER"); nil if the client will not say.
function C.PlayerClass()
	local _, token = C.Call(C.Fn("UnitClass"), "player")
	if type(token) == "string" then return token end
	return nil
end

function C.PlayerKey()
	local name = C.Call(C.Fn("UnitName"), "player")
	local realm = C.Call(C.Fn("GetNormalizedRealmName")) or C.Call(C.Fn("GetRealmName"))
	if type(name) ~= "string" or name == "" then return nil end
	if type(realm) ~= "string" or realm == "" then realm = "?" end
	return name .. "-" .. realm
end

function C.IsResting() return C.Call(C.Fn("IsResting")) and true or false end

-- "none", "party", "raid", "pvp", "arena", "scenario" (or "none" if unknown).
function C.InstanceType()
	local inInst, itype = C.Call(C.Fn("IsInInstance"))
	if inInst and type(itype) == "string" then return itype end
	return "none"
end

function C.HasPet()
	local f = C.Fn("UnitExists")
	return C.Call(f, "pet") and true or false
end

------------------------------------------------------------------------
-- Timers (C_Timer when present, else a small OnUpdate scheduler)
------------------------------------------------------------------------
local pending, ticker = {}, nil
local function fallbackAfter(sec, fn)
	if not ticker then
		ticker = CreateFrame("Frame")
		ticker:SetScript("OnUpdate", function()
			local now = C.Now()
			for i = #pending, 1, -1 do
				local p = pending[i]
				if now >= p.at then
					table.remove(pending, i)
					pcall(p.fn)
				end
			end
		end)
	end
	pending[#pending + 1] = { at = C.Now() + (tonumber(sec) or 0), fn = fn }
end

-- One protective wrapper per function (weak), so scheduling the same function
-- again (a coalesced refresh) allocates nothing.
local wrappers = setmetatable({}, { __mode = "k" })
function C.After(sec, fn)
	if type(fn) ~= "function" then return end
	local after = C.Fn("C_Timer", "After")
	local w = wrappers[fn]
	if not w then
		w = function() pcall(fn) end
		wrappers[fn] = w
	end
	if after and pcall(after, tonumber(sec) or 0, w) then return end
	fallbackAfter(sec, fn)
end

------------------------------------------------------------------------
-- Sound and chat
------------------------------------------------------------------------
-- kit: a SOUNDKIT key or id, or a file path / file id.
function C.PlaySound(kit)
	if type(kit) == "string" and _G.SOUNDKIT and _G.SOUNDKIT[kit] then kit = _G.SOUNDKIT[kit] end
	if type(kit) == "number" then
		local f = C.Fn("PlaySound")
		if f and pcall(f, kit, "Master") then return true end
	end
	local file = C.Fn("PlaySoundFile")
	if file and kit ~= nil then return pcall(file, kit, "Master") end
	return false
end

function C.Print(msg)
	local cf = _G.DEFAULT_CHAT_FRAME
	if cf and cf.AddMessage then pcall(cf.AddMessage, cf, tostring(msg)) end
end

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
-- "BackdropTemplate" when the client has it (Forever does), else nil.
function C.BackdropTemplate()
	if _G.BackdropTemplateMixin then return "BackdropTemplate" end
	return nil
end

-- Class colour as r, g, b. Hunter green is the fallback.
function C.ClassColor(token)
	token = token or "HUNTER"
	local f = C.Fn("C_ClassColor", "GetClassColor")
	if f then
		local ok, c = pcall(f, token)
		if ok and type(c) == "table" and type(c.r) == "number" and not C.IsSecret(c.r) then return c.r, c.g, c.b end
	end
	local t = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[token]
	if type(t) == "table" and type(t.r) == "number" then return t.r, t.g, t.b end
	return 0.67, 0.83, 0.45
end

------------------------------------------------------------------------
-- v0.5.25: threat (threat window).
------------------------------------------------------------------------
-- Threat of `unit` (player, pet, party/raid member) on the mob `mob`
-- (a unit token such as "target"). Never errors, never returns a secret:
--   nil                      the API is missing or the call failed
--   { listed = false }       the unit is not on the mob's threat table
--   { listed = true, status = 0-3|nil, pct = scaled % (0-100)|nil,
--     raw = raw % of the tank's threat|nil, tanking = bool|nil,
--     secretValues = true when the percentages were hidden,
--     secretState = true when even the 0-3 level was hidden }
-- UnitDetailedThreatSituation gives all five; when its numbers are secret
-- (Forever hides them against bosses) UnitThreatSituation is asked for the
-- 0-3 level. Both are read-only and allowed from addon code in combat.
-- Status: 0 under 100%, 1 over 100% but not yet the target, 2 the target but
-- someone is higher, 3 the target and nobody is higher.
local function wrap(ok, ...) return ok, select("#", ...), ... end
function C.ThreatSituation(unit, mob, into)
	local detailed = C.Fn("UnitDetailedThreatSituation")
	local simple = C.Fn("UnitThreatSituation")
	if not detailed and not simple then return nil end
	if C.IsSecret(unit) or C.IsSecret(mob) then return nil end
	local out = into or {}
	out.listed, out.status, out.pct, out.raw, out.tanking = false, nil, nil, nil, nil
	out.secretValues, out.secretState, out.tankingSecret = nil, nil, nil
	if detailed then
		local ok, n, isTanking, status, pct, raw = wrap(pcall(detailed, unit, mob))
		if not ok then return nil end
		if n > 0 then
			out.listed = true
			if C.IsSecret(isTanking) then out.tankingSecret = true elseif type(isTanking) == "boolean" then out.tanking = isTanking end
			if C.IsSecret(status) then out.secretState = true else out.status = C.Num(status) end
			if C.IsSecret(pct) then out.secretValues = true else out.pct = C.Num(pct) end
			if C.IsSecret(raw) then out.secretValues = true else out.raw = C.Num(raw) end
		end
	end
	if out.status == nil and simple then
		local ok, st = pcall(simple, unit, mob)
		if ok and st ~= nil then
			out.listed = true
			if C.IsSecret(st) then out.secretState = true else
				out.status = C.Num(st)
				out.secretState = nil
			end
		end
	end
	if out.pct and out.pct < 0 then out.pct = 0 end
	return out
end

-- true / false / nil: will threat percentages for this pair be secret?
function C.ThreatValuesSecret(unit, mob)
	local f = C.Fn("ShouldUnitThreatValuesBeSecret")
	if not f then return nil end
	local ok, r = pcall(f, unit, mob)
	if not ok or C.IsSecret(r) or type(r) ~= "boolean" then return nil end
	return r
end

-- Which optional APIs this client has; shown by /huntsman debug and dev notes.
C.PROBES = {
	{ "issecretvalue" }, { "C_Timer", "After" }, { "C_AddOnProfiler", "GetAddOnMetric" }, { "debugprofilestop" }, { "Settings", "RegisterCanvasLayoutCategory" },
	{ "C_Container", "GetContainerNumSlots" }, { "C_Container", "GetContainerItemInfo" },
	{ "C_Container", "GetContainerItemQuestInfo" }, { "C_Item", "GetItemInfo" }, { "C_UnitAuras", "GetAuraDataByIndex" },
	{ "C_PetInfo", "GetPetHappiness" }, { "C_PetInfo", "GetPetFoodTypes" }, { "C_PetInfo", "GetPetLoyalty" },
	{ "C_PetInfo", "GetPetTrainingPoints" }, { "C_PetInfo", "CanPetEatItem" }, { "GetPetExperience" },
	{ "C_StableInfo", "GetStablePetInfo" }, { "C_StableInfo", "GetNumStableSlots" }, { "C_StableInfo", "GetStablePetFoodTypes" },
	{ "C_SpellBook", "GetSpellBookItemInfo" }, { "C_SpellBook", "HasPetSpells" }, { "C_Spell", "GetSpellName" },
	{ "C_Spell", "GetSpellSubtext" }, { "GetMerchantItemID" }, { "RegisterStateDriver" }, { "GetServerTime" },
	{ "C_ClassColor", "GetClassColor" },
	-- New in v0.3.0 (Auto Shot, range, hawks, ammo): not yet confirmed live.
	{ "C_Spell", "IsSpellInRange" }, { "UnitRangedDamage" }, { "IsPlayerMoving" }, { "GetUnitSpeed" },
	{ "UnitCanAttack" }, { "CheckInteractDistance" }, { "GetInventoryItemID" }, { "GetInventoryItemCount" },
	{ "C_PaperDollInfo", "AmmoNeeded" }, { "C_Container", "GetContainerNumFreeSlots" }, { "GetMerchantNumItems" },
	{ "UnitFactionGroup" }, { "GetZoneText" },
	-- New in v0.4.0 (aspects, tracking, traps, stings, Tranquilizing Shot): not yet confirmed live.
	{ "C_SpellBook", "IsSpellKnown" }, { "C_SpellBook", "FindSpellBookSlotForSpell" }, { "C_Spell", "GetSpellCooldown" }, { "C_UnitAuras", "GetPlayerAuraBySpellID" },
	{ "C_Minimap", "GetNumTrackingTypes" }, { "C_Minimap", "GetTrackingInfo" }, { "UnitGUID" }, { "UnitIsDead" },
	-- New in v0.5.0 (pet hub).
	{ "C_Spell", "GetSpellTexture" }, { "C_SpellBook", "GetSpellBookItemInfo" }, { "C_Texture", "GetAtlasInfo" },
	{ "SecureHandlerWrapScript" }, { "RegisterStateDriver" },
	-- New in v0.5.25 (threat window).
	{ "UnitDetailedThreatSituation" }, { "UnitThreatSituation" }, { "ShouldUnitThreatValuesBeSecret" },
}

function C.ProbeReport()
	local out = {}
	for _, p in ipairs(C.PROBES) do
		out[#out + 1] = (p[2] and (p[1] .. "." .. p[2]) or p[1]) .. (C.Has(p[1], p[2]) and " yes" or " NO")
	end
	out[#out + 1] = "BackdropTemplate " .. (C.BackdropTemplate() and "yes" or "NO")
	return out
end

------------------------------------------------------------------------
-- Time
------------------------------------------------------------------------
-- Server epoch seconds (for "last updated" stamps).
function C.Epoch()
	local t = C.Call(C.Fn("GetServerTime"))
	if type(t) == "number" then return t end
	t = C.Call(C.Fn("time"))
	if type(t) == "number" then return t end
	return 0
end

function C.Date(epoch)
	epoch = tonumber(epoch)
	if not epoch or epoch <= 0 then return "never" end
	local f = _G.date or (os and os.date)
	if type(f) ~= "function" then return tostring(epoch) end
	local ok, s = pcall(f, "%b %d %H:%M", epoch)
	return ok and s or tostring(epoch)
end

------------------------------------------------------------------------
-- Bags, bank and items
------------------------------------------------------------------------
-- The game's own whole-addon timers (C_AddOnProfiler), in ms per frame. nil
-- when this client has none. Metric ids are Enum.AddOnProfilerMetric.
C.PROFILER_METRICS = { session = 0, recent = 1, encounter = 2, last = 3, peak = 4, over1 = 5, over5 = 6, over10 = 7, over50 = 8, over100 = 9 }
function C.AddOnMetrics(addon)
	local get = C.Fn("C_AddOnProfiler", "GetAddOnMetric")
	if not get then return nil end
	local on = C.Fn("C_AddOnProfiler", "IsEnabled")
	if on and C.Call(on) == false then return nil, "off" end
	local out = {}
	local enum = _G.Enum and _G.Enum.AddOnProfilerMetric
	for k, id in pairs(C.PROFILER_METRICS) do
		local v = C.Call(get, addon, type(enum) == "table" and enum[({ session = "SessionAverageTime", recent = "RecentAverageTime", encounter = "EncounterAverageTime", last = "LastTime", peak = "PeakTime", over1 = "CountTimeOver1Ms", over5 = "CountTimeOver5Ms", over10 = "CountTimeOver10Ms", over50 = "CountTimeOver50Ms", over100 = "CountTimeOver100Ms" })[k]] or id)
		out[k] = type(v) == "number" and v or nil
	end
	if out.session == nil and out.recent == nil then return nil end
	return out
end

function C.NumSlots(bag)
	local n = C.Call(C.Fn("C_Container", "GetContainerNumSlots"), bag)
	return type(n) == "number" and n or 0
end

-- { itemID, count, quality, name, link } or nil for an empty slot.
function C.ContainerItem(bag, slot)
	local info = C.Call(C.Fn("C_Container", "GetContainerItemInfo"), bag, slot)
	if type(info) ~= "table" then return nil end
	local id = C.Clean(info.itemID)
	if type(id) ~= "number" then return nil end
	return { itemID = id, count = C.Num(info.stackCount) or 1, quality = C.Clean(info.quality),
		name = C.Clean(info.itemName), link = C.Clean(info.hyperlink) }
end

-- Just the item id in a slot (no table built by the game when the client has
-- GetContainerItemID), else read it from the full item info.
function C.ContainerItemID(bag, slot)
	local f = C.Fn("C_Container", "GetContainerItemID")
	if f then
		local id = C.Call(f, bag, slot)
		return type(id) == "number" and id or nil
	end
	local it = C.ContainerItem(bag, slot)
	return it and it.itemID or nil
end

function C.IsQuestItem(bag, slot)
	local q = C.Call(C.Fn("C_Container", "GetContainerItemQuestInfo"), bag, slot)
	if type(q) == "table" then return (q.isQuestItem == true) or (C.Clean(q.questID) ~= nil) end
	return false
end

-- name, quality, sellPrice, isCraftingReagent, classID, subclassID, icon
function C.ItemInfo(itemID)
	local f = C.Fn("C_Item", "GetItemInfo") or C.Fn("GetItemInfo")
	if not f then return nil end
	local name, _, quality, _, _, _, _, _, _, icon, sellPrice, classID, subclassID, _, _, _, isReagent = C.Call(f, itemID)
	return name, quality, sellPrice, isReagent, classID, subclassID, icon
end

-- classID, subclassID of an item: GetItemInfoInstant first (works before the
-- item is cached), then GetItemInfo. nil, nil when unknown.
function C.ItemClass(itemID)
	if not itemID then return nil end
	local f = C.Fn("C_Item", "GetItemInfoInstant") or C.Fn("GetItemInfoInstant")
	if f then
		local _, _, _, _, _, classID, subclassID = C.Call(f, itemID)
		classID, subclassID = C.Num(classID), C.Num(subclassID)
		if classID then return classID, subclassID end
	end
	local _, _, _, _, classID, subclassID = C.ItemInfo(itemID)
	return C.Num(classID), C.Num(subclassID)
end

-- true / false, or nil when the client cannot say (no pet, no API).
function C.CanPetEat(itemID)
	local f = C.Fn("C_PetInfo", "CanPetEatItem")
	if not f then return nil end
	local ok, r = pcall(f, itemID)
	if not ok or C.IsSecret(r) then return nil end
	return r and true or false
end

-- The character's reagent bag, when this client has one.
-- Forever 1.60.1 (interface 16001): Enum.BagIndex.ReagentBag = 5
-- (BagIndexConstantsDocumentation.lua). NUM_REAGENTBAG_SLOTS =
-- Constants.InventoryConstants.NumReagentBagSlots (FrameXML Constants.lua);
-- NUM_TOTAL_EQUIPPED_BAG_SLOTS = NUM_BAG_SLOTS + NUM_REAGENTBAG_SLOTS.
-- ContainerFrame_IsReagentBag(id) is (id == 5). GetContainerNumSlots(5)
-- returns the equipped reagent bag's size (0 if none is equipped).
-- The reagent bag can hold crafting reagents the pet eats (uncooked meat
-- and similar): bag clean-up moves them there. nil when the client has no
-- reagent bag at all.
function C.ReagentBagID()
	local E = _G.Enum and _G.Enum.BagIndex
	if type(E) == "table" and type(E.ReagentBag) == "number" then return E.ReagentBag end
	local n = tonumber(_G.NUM_REAGENTBAG_SLOTS)
	if not n then
		local I = _G.Constants and _G.Constants.InventoryConstants
		n = I and tonumber(I.NumReagentBagSlots)
	end
	if type(n) == "number" and n > 0 then return (tonumber(_G.NUM_BAG_SLOTS) or 4) + 1 end
	return nil
end

-- Player bags: backpack (0), the four bag slots (1-4), and the reagent bag
-- when present. Each id once, so stacks are never counted twice. Bank tabs
-- start at 6 on this client and are not included.
function C.BagIDs()
	local last = tonumber(_G.NUM_BAG_SLOTS) or 4
	local total = tonumber(_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS)
	if type(total) == "number" and total > last then last = total end
	local ids, seen = {}, {}
	for i = 0, last do
		ids[#ids + 1] = i
		seen[i] = true
	end
	local reagent = C.ReagentBagID()
	if type(reagent) == "number" and not seen[reagent] then ids[#ids + 1] = reagent end
	return ids
end

-- True when bag is one of C.BagIDs() (including the reagent bag).
function C.IsPlayerBag(bag)
	bag = tonumber(bag)
	if type(bag) ~= "number" then return false end
	for _, id in ipairs(C.BagIDs()) do if id == bag then return true end end
	return false
end

-- Character bank containers: Forever's bank tabs when the enum has them,
-- else the legacy bank container plus bank bags. Account tabs are left out.
function C.BankIDs()
	local ids = {}
	local E = _G.Enum and _G.Enum.BagIndex
	if type(E) == "table" and type(E.CharacterBankTab_1) == "number" then
		for i = 1, 12 do
			local v = E["CharacterBankTab_" .. i]
			if type(v) == "number" then ids[#ids + 1] = v end
		end
		return ids
	end
	ids[1] = (type(E) == "table" and E.Bank) or _G.BANK_CONTAINER or -1
	local first = (tonumber(_G.NUM_BAG_SLOTS) or 4) + 1
	for i = first, first + (tonumber(_G.NUM_BANKBAGSLOTS) or 7) - 1 do ids[#ids + 1] = i end
	return ids
end

------------------------------------------------------------------------
-- Pet
------------------------------------------------------------------------
-- happiness (1 unhappy, 2 content, 3 happy), damagePercent, loyaltyRate
-- happiness (1-3), damagePercentage, loyaltyRate; numbers or nil.
function C.PetHappiness()
	local h, dmg, rate = C.Call(C.Fn("C_PetInfo", "GetPetHappiness"))
	return C.Num(h), C.Num(dmg), C.Num(rate)
end

function C.PetLoyalty()
	local s = C.Call(C.Fn("C_PetInfo", "GetPetLoyalty"))
	return C.Str(s)
end

function C.PetFoodTypes()
	local t = C.Call(C.Fn("C_PetInfo", "GetPetFoodTypes"))
	local out = {}
	if type(t) ~= "table" then return out end
	for _, v in ipairs(t) do if type(v) == "string" and not C.IsSecret(v) then out[#out + 1] = v end end
	return out
end

-- cur, max (max 0 = capped); nil when unknown.
function C.PetXP()
	local cur, max = C.Call(C.Fn("GetPetExperience"))
	cur, max = C.Num(cur), C.Num(max)
	if not cur or not max then return nil end
	return cur, max
end

-- total, used (unspent = max(total - used, 0)); nil when unknown.
function C.PetTrainingPoints()
	local total, used = C.Call(C.Fn("C_PetInfo", "GetPetTrainingPoints"))
	total, used = C.Num(total), C.Num(used)
	if not total then return nil end
	return total, used or 0
end

-- Rank number from a rank text ("Rank 3" -> 3), or nil ("Passive", "", nil).
function C.RankNumber(text)
	if type(text) == "number" then return text end
	if type(text) ~= "string" or C.IsSecret(text) then return nil end
	local n = text:match("(%d+)")
	return n and (tonumber(n)) or nil
end

-- One entry per ability name, keeping the highest rank. Accepts a mixed list:
-- { name, rank, spellID } tables (pet spellbook, saved data) or plain spell
-- ids (C_StableInfo petAbilities, old saves). A rank is read from the entry,
-- else from C_Spell.GetSpellSubtext(spellID). Order: first time a name shows.
-- Returns { { name, rank = "Rank 3" or nil, rankNum, spellID } ... }.
function C.DedupeAbilities(list)
	local out, byName = {}, {}
	if type(list) ~= "table" then return out end
	for _, e in ipairs(list) do
		local name, rank, id
		if type(e) == "table" then
			name, rank, id = C.Str(e.name), C.Str(e.rank), C.Num(e.spellID)
			if rank == "" then rank = nil end
		else
			id = C.Num(e)
		end
		if id and (not name or not rank) then
			local n, r = C.SpellNameRank(id)
			name = name or n
			rank = rank or r
		end
		if name then
			local num = C.RankNumber(rank)
			local cur = byName[name]
			if not cur then
				cur = { name = name }
				byName[name] = cur
				out[#out + 1] = cur
			end
			if num and (not cur.rankNum or num > cur.rankNum) then
				cur.rankNum, cur.rank, cur.spellID = num, rank, id or cur.spellID
			elseif not cur.spellID then
				cur.spellID = id
			end
		end
	end
	return out
end

-- "Bite (Rank 3), Dash (Rank 2), Growl" from any ability list.
function C.AbilityText(list)
	local parts = {}
	for _, a in ipairs(C.DedupeAbilities(list)) do
		parts[#parts + 1] = a.name .. (a.rankNum and (" (Rank " .. a.rankNum .. ")") or "")
	end
	return table.concat(parts, ", ")
end

-- Pet spellbook through C_SpellBook with the pet bank (the global
-- HasPetSpells is gone on Forever). C_SpellBook.HasPetSpells gives the count
-- when present; otherwise read until the first empty slot.
-- Returns { { name, rank, spellID, icon, passive } ... }.
function C.PetSpells()
	local out = {}
	local get = C.Fn("C_SpellBook", "GetSpellBookItemInfo")
	if not get then return out end
	local E = _G.Enum and _G.Enum.SpellBookSpellBank
	local bank = (type(E) == "table" and E.Pet) or 1
	-- HasPetSpells returns numPetSpells, petNameToken ("PET"): keep only the
	-- first value (passing the call straight to tonumber would use "PET" as the base).
	local n = C.Num((C.Call(C.Fn("C_SpellBook", "HasPetSpells"))))
	for i = 1, math.min(n or 60, 60) do
		local info = C.Call(get, i, bank)
		if type(info) ~= "table" then
			if not n then break end
		elseif type(info.name) == "string" and not C.IsSecret(info.name) then
			local rank = C.Clean(info.subName)
			out[#out + 1] = { name = info.name, rank = (type(rank) == "string" and rank ~= "") and rank or nil,
				spellID = C.Clean(info.spellID), icon = C.Clean(info.iconID), passive = info.isPassive == true or nil }
		end
	end
	return out
end

-- v0.5.30: read the stable roster from whichever API this client has.
-- Forever (interface 16001) has C_StableInfo: GetStablePetInfo(slot) with
-- slot 1 = the pet at your side and slots 2.. the stable (Blizzard_StableUI
-- Camelot). Older / Classic clients have the global GetStablePetInfo(index)
-- (0 = current pet) returning icon, name, level, family, loyalty. The
-- GetActivePetList / GetStabledPetList calls are merged in when present.
-- Returns { api, atMaster, slots, active, stabled, expected, pets = { { info, index } ... } }.
-- info is a PetInfo-shaped table (name, familyName, level, slotID ...).
local function petIdentity(info)
	return tostring(info.name) .. "|" .. tostring(info.familyName)
end

function C.StableRead()
	local out = { pets = {}, api = nil }
	local seen = {}
	local function add(info, index)
		if type(info) ~= "table" then return end
		local id = petIdentity(info)
		if seen[id] then return end
		seen[id] = true
		out.pets[#out.pets + 1] = { info = info, index = index }
	end
	local at = C.Fn("C_StableInfo", "IsAtStableMaster")
	if at then out.atMaster = C.Call(at) == true end
	local get = C.Fn("C_StableInfo", "GetStablePetInfo")
	if get then
		out.api = "C_StableInfo"
		out.slots = C.Num((C.Call(C.Fn("C_StableInfo", "GetNumStableSlots"))))
		out.active = C.Num((C.Call(C.Fn("C_StableInfo", "GetNumActivePets"))))
		out.stabled = C.Num((C.Call(C.Fn("C_StableInfo", "GetNumStablePets"))))
		local K = _G.Constants and _G.Constants.PetConsts
		local cap = type(K) == "table" and C.Num(K.NUM_PET_SLOTS_HUNTER) or nil
		local last = math.max((out.slots or 0) + 6, 10)
		if cap and cap > last then last = cap end
		last = math.min(last, 60)
		for i = 1, last do
			local info = C.Call(get, i)
			if type(info) == "table" then
				add(info, i)
			end
		end
		for _, name in ipairs({ "GetActivePetList", "GetStabledPetList" }) do
			local list = C.Call(C.Fn("C_StableInfo", name))
			if type(list) == "table" then
				for _, info in ipairs(list) do add(info, C.Num(info.slotID)) end
			end
		end
		if out.active or out.stabled then out.expected = (out.active or 0) + (out.stabled or 0) end
	else
		local old = C.Fn("GetStablePetInfo")
		if old then
			out.api = "GetStablePetInfo"
			local num = C.Num((C.Call(C.Fn("GetNumStableSlots")))) or C.Num(_G.NUM_PET_STABLE_SLOTS) or 2
			out.slots = num
			for i = 0, math.min(num, 40) do
				local icon, name, level, family = C.Call(old, i)
				if type(name) == "string" and not C.IsSecret(name) then
					add({ slotID = i + 1, name = name, level = C.Num(level), familyName = C.Str(family), icon = C.Clean(icon) }, i + 1)
				end
			end
		end
	end
	return out
end

function C.SpellNameRank(spellID)
	local name = C.Call(C.Fn("C_Spell", "GetSpellName"), spellID)
	if name == nil then
		local info = C.Call(C.Fn("C_Spell", "GetSpellInfo"), spellID)
		if type(info) == "table" then name = C.Clean(info.name) end
	end
	local rank = C.Call(C.Fn("C_Spell", "GetSpellSubtext"), spellID)
	return type(name) == "string" and name or nil, type(rank) == "string" and rank ~= "" and rank or nil
end

------------------------------------------------------------------------
-- Combat widgets (v0.3.0): ranged speed, movement, range, equipment.
------------------------------------------------------------------------
-- Ranged attack speed in seconds, or nil (missing, secret, or no ranged weapon).
-- UnitRangedDamage is SecretWhenUnitStatsRestricted in the dump.
function C.RangedSpeed()
	local speed = C.Call(C.Fn("UnitRangedDamage"), "player")
	if type(speed) == "number" and speed > 0.1 and speed < 10 then return speed end
	return nil
end

-- True while the player moves (IsPlayerMoving, else GetUnitSpeed > 0).
function C.IsMoving()
	local f = C.Fn("IsPlayerMoving")
	if f then
		local m = C.Call(f)
		if type(m) == "boolean" then return m end
	end
	local sp = C.Call(C.Fn("GetUnitSpeed"), "player")
	if type(sp) == "number" then return sp > 0 end
	return false
end

function C.IsSwimming()
	local v = C.Call(C.Fn("IsSwimming"), "player")
	if type(v) == "boolean" then return v end
	return false
end

function C.IsFlying()
	local v = C.Call(C.Fn("IsFlying"), "player")
	if type(v) == "boolean" then return v end
	return false
end

function C.IsFalling()
	local v = C.Call(C.Fn("IsFalling"), "player")
	if type(v) == "boolean" then return v end
	return false
end

-- Current movement in yards/sec (0 if standing) and, when the client
-- returns it, the unit's running speed even while still. Either value is
-- nil when the API is missing or the number is secret (never compared).
function C.UnitSpeed(unit)
	local f = C.Fn("GetUnitSpeed")
	if not f then return nil end
	local cur, run, fly, swim = C.Call(f, unit or "player")
	return C.Num(cur), C.Num(run), C.Num(fly), C.Num(swim)
end

-- English race token ("Tauren", "Orc", "NightElf", ...) and the localized
-- name. Either may be nil if missing or secret.
function C.PlayerRace()
	local f = C.Fn("UnitRace")
	if not f then return nil end
	local loc, token = C.Call(f, "player")
	token, loc = C.Str(token), C.Str(loc)
	return token or loc, loc
end

-- Do you know this spell, by name or id? true / false / nil.
function C.HasSpell(spell)
	if type(spell) == "number" then return C.SpellKnown(spell) end
	if type(spell) ~= "string" or spell == "" or C.IsSecret(spell) then return nil end
	local asked = false
	for _, f in ipairs({ C.Fn("IsPlayerSpell"), C.Fn("IsSpellKnown"), C.Fn("C_SpellBook", "IsSpellKnown") }) do
		local r = C.Call(f, spell)
		if r == true then return true end
		if r == false then asked = true end
	end
	local find = C.Fn("C_SpellBook", "FindSpellBookSlotForSpell")
	if find then
		local slot = C.Num((C.Call(find, spell)))
		if slot then return true end
		asked = true
	end
	if asked then return false end
	return nil
end

-- true / false / nil (invalid check, unknown spell, secret).
function C.SpellInRange(spell, unit)
	local f = C.Fn("C_Spell", "IsSpellInRange") or C.Fn("IsSpellInRange")
	if not f or spell == nil then return nil end
	local r = C.Call(f, spell, unit or "target")
	if r == nil then return nil end
	if r == 1 then return true elseif r == 0 then return false end
	if type(r) == "boolean" then return r end
	return nil
end

function C.CanAttack(unit)
	if not C.Call(C.Fn("UnitExists"), unit) then return false end
	local r = C.Call(C.Fn("UnitCanAttack"), "player", unit)
	return r and true or false
end

-- CheckInteractDistance(unit, 2) = trade range (about 11 yd). nil when the
-- client refuses (it can be restricted in combat).
function C.WithinTradeRange(unit)
	local r = C.Call(C.Fn("CheckInteractDistance"), unit, 2)
	if type(r) == "boolean" then return r end
	return nil
end

function C.InventoryItemID(slot)
	local id = C.Call(C.Fn("GetInventoryItemID"), "player", slot)
	return type(id) == "number" and id or nil
end

function C.InventoryItemCount(slot)
	local n = C.Call(C.Fn("GetInventoryItemCount"), "player", slot)
	return type(n) == "number" and n or nil
end

-- Does the equipped ranged weapon use ammo? C_PaperDollInfo.AmmoNeeded
-- (Forever's own PaperDollFrame uses it), else bow / gun / crossbow check.
function C.AmmoNeeded()
	local f = C.Fn("C_PaperDollInfo", "AmmoNeeded")
	if f then
		local r = C.Call(f)
		if type(r) == "boolean" then return r end
	end
	local id = C.InventoryItemID(18)
	if not id then return false end
	local _, _, _, _, classID, subclassID = C.ItemInfo(id)
	return classID == 2 and (subclassID == 2 or subclassID == 3 or subclassID == 18)
end

-- freeSlots, bagType (bit 1 = quiver, bit 2 = ammo pouch) or nil.
function C.FreeSlots(bag)
	local free, bagType = C.Call(C.Fn("C_Container", "GetContainerNumFreeSlots"), bag)
	return C.Num(free), C.Num(bagType)
end

function C.Faction()
	local f = C.Call(C.Fn("UnitFactionGroup"), "player")
	return type(f) == "string" and f or "Neutral"
end

function C.Zone()
	local z = C.Call(C.Fn("GetZoneText"))
	return type(z) == "string" and z or nil
end

-- Spell name for an id (C_Spell.GetSpellName), or nil.
function C.SpellName(id)
	local n = C.Call(C.Fn("C_Spell", "GetSpellName"), id)
	return type(n) == "string" and n or nil
end

------------------------------------------------------------------------
-- v0.4.0: spells known, cooldowns, auras, tracking.
------------------------------------------------------------------------
-- Does the player know this spell (any rank)? C_SpellBook.IsSpellKnown /
-- IsSpellKnownOrInSpellBook for the id, then FindSpellBookSlotForSpell by
-- name (catches a higher rank when only rank 1's id is listed), then the
-- legacy IsSpellKnown / IsPlayerSpell. nil when the client cannot say.
function C.SpellKnown(id)
	id = C.Num(id)
	if not id then return nil end
	local asked = false
	for _, f in ipairs({ C.Fn("C_SpellBook", "IsSpellKnown"), C.Fn("C_SpellBook", "IsSpellKnownOrInSpellBook"), C.Fn("IsSpellKnown"), C.Fn("IsPlayerSpell") }) do
		local r = C.Call(f, id)
		if r == true then return true end
		if r == false then asked = true end
	end
	local find, name = C.Fn("C_SpellBook", "FindSpellBookSlotForSpell"), C.SpellName(id)
	if find and name then
		local slot = C.Num((C.Call(find, name, true)))
		if slot then return true end
		asked = true
	end
	if asked then return false end
	return nil
end

-- Seconds left on a spell's own cooldown (GCD ignored). Returns
-- remaining (0 = ready) or nil when unknown or secret.
-- C_Spell.GetSpellCooldown: startTime/duration can be secret; isActive and
-- isOnGCD are NeverSecret in the dump.
function C.SpellCooldown(spell, now)
	local f = C.Fn("C_Spell", "GetSpellCooldown")
	if not f or spell == nil then return nil end
	local info = C.Call(f, spell)
	if type(info) ~= "table" then return nil end
	if info.isActive == false then return 0 end
	if info.isOnGCD == true then return 0 end
	local start, dur = C.Num(info.startTime), C.Num(info.duration)
	if not start or not dur then return nil end
	if dur <= 1.5 or start <= 0 then return 0 end
	return math.max(start + dur - (now or C.Now()), 0)
end

-- Readable auras on a unit: list of { name, spellId, expires, duration,
-- dispel, fromPlayer, stacks }, and readable = false when the client hid any
-- aura's identity (secret) or the call failed. Max 40.
function C.Auras(unit, filter)
	local out = {}
	local f = C.Fn("C_UnitAuras", "GetAuraDataByIndex")
	if not f then return out, false end
	local readable = true
	for i = 1, 40 do
		local ok, a = pcall(f, unit, i, filter)
		if not ok then readable = false; break end
		if a == nil then break end
		if C.IsSecret(a) or type(a) ~= "table" then readable = false; break end
		local name, id = C.Str(a.name), C.Num(a.spellId)
		if not name and not id then
			readable = false
		else
			out[#out + 1] = { name = name, spellId = id, expires = C.Num(a.expirationTime), duration = C.Num(a.duration),
				dispel = C.Str(a.dispelName), stacks = C.Num(a.applications),
				fromPlayer = (C.Clean(a.isFromPlayerOrPlayerPet) == true) or (C.Clean(a.sourceUnit) == "player") }
		end
	end
	return out, readable
end

-- Tracking: true / false, or nil when the client cannot say.
-- C_Minimap.GetNumTrackingTypes / GetTrackingInfo (type "spell", active).
function C.TrackingActive()
	local num, get = C.Fn("C_Minimap", "GetNumTrackingTypes"), C.Fn("C_Minimap", "GetTrackingInfo")
	if num and get then
		local n = C.Num((C.Call(num)))
		if not n then return nil end
		local anySpell = false
		for i = 1, math.min(n, 60) do
			local info = C.Call(get, i)
			if type(info) == "table" and C.Clean(info.type) == "spell" then
				anySpell = true
				if C.Clean(info.active) == true then return true, C.Str(info.name) end
			end
		end
		return false, nil, anySpell
	end
	local tex = C.Fn("GetTrackingTexture")
	if tex then return C.Call(tex) ~= nil end
	return nil
end

function C.GUID(unit)
	local g = C.Call(C.Fn("UnitGUID"), unit)
	return type(g) == "string" and g or nil
end

function C.IsDead(unit)
	return C.Call(C.Fn("UnitIsDead"), unit) == true
end

------------------------------------------------------------------------
-- v0.5.0: pet hub (spell icons, spellbook ids, raw cooldowns, atlases).
------------------------------------------------------------------------
-- Can the spell be cast now (C_Spell.IsSpellUsable / IsUsableSpell)? true,
-- false, or nil when the client cannot say.
function C.SpellUsable(id)
	local f = C.Fn("C_Spell", "IsSpellUsable") or C.Fn("IsUsableSpell")
	if not f then return nil end
	local r = C.Call(f, id)
	if r == nil then return nil end
	return r and true or false
end

-- Icon file id / path for a spell, or nil.
function C.SpellIcon(spell)
	if spell == nil then return nil end
	-- Forever may have C_Spell.GetSpellTexture, the global GetSpellTexture, or both.
	local v = C.Call(C.Fn("C_Spell", "GetSpellTexture"), spell)
	if v == nil then v = C.Call(C.Fn("GetSpellTexture"), spell) end
	return C.Num(v) or C.Str(v)
end

-- The spell id of the rank you have (highest), from the spellbook by name.
function C.SpellBookID(name)
	local find, info = C.Fn("C_SpellBook", "FindSpellBookSlotForSpell"), C.Fn("C_SpellBook", "GetSpellBookItemInfo")
	if not find or not info or type(name) ~= "string" then return nil end
	local slot = C.Num((C.Call(find, name, true)))
	if not slot then return nil end
	local bank = (_G.Enum and _G.Enum.SpellBookSpellBank and _G.Enum.SpellBookSpellBank.Player) or 0
	local t = C.Call(info, slot, bank)
	return type(t) == "table" and C.Num(t.spellID) or nil
end

-- start, duration for a cooldown swipe (clean numbers), or nil.
function C.SpellCooldownRaw(spell)
	local f = C.Fn("C_Spell", "GetSpellCooldown")
	if not f or spell == nil then return nil end
	local info = C.Call(f, spell)
	if type(info) ~= "table" then return nil end
	local start, dur = C.Num(info.startTime), C.Num(info.duration)
	if not start or not dur then return nil end
	return start, dur
end

-- Does the client have this atlas?
function C.HasAtlas(name)
	local f = C.Fn("C_Texture", "GetAtlasInfo")
	if not f then return false end
	return type(C.Call(f, name)) == "table"
end

-- The active spell tracking: name, texture, or nil.
function C.ActiveTracking()
	local num, get = C.Fn("C_Minimap", "GetNumTrackingTypes"), C.Fn("C_Minimap", "GetTrackingInfo")
	if not num or not get then return nil end
	local n = C.Num((C.Call(num))) or 0
	for i = 1, math.min(n, 60) do
		local info = C.Call(get, i)
		if type(info) == "table" and C.Clean(info.type) == "spell" and C.Clean(info.active) == true then
			return C.Str(info.name), C.Num(info.texture) or C.Str(info.texture)
		end
	end
	return nil
end
