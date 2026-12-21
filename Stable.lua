-- Huntsman: Stable.lua
-- Stable roster (module "stable"): remembers every pet this character has,
-- in HuntsmanCharDB.stable.pets (per character), so the pet hub's Stable
-- flyout shows them anywhere, not only at the stable master.
-- * Active pet: read live (UNIT_PET, XP, level, training points), out of
--   combat only, and merged into its stable record by name and family.
-- * Stable pets: refreshed from C_StableInfo.GetStablePetInfo (or the old
--   GetStablePetInfo) on PET_STABLE_SHOW / PET_STABLE_UPDATE. At the stable
--   the list is complete once the pet names have loaded and two reads agree (three for an empty read),
--   so a slot that comes back empty is removed (the pet was released).
-- Everything is written through Data.Store, which drops secret values.
local _, ns = ...
local C = ns.Compat
local Stable = {}
ns.Stable = Stable

local OWNER = "module:stable"

local function roster()
	local st = ns.chardb and ns.chardb.stable
	if type(st) ~= "table" then return nil end
	if type(st.pets) ~= "table" then st.pets = {} end
	return st
end

function Stable.Pets()
	local st = roster()
	return st and st.pets or {}
end

------------------------------------------------------------------------
-- Records
------------------------------------------------------------------------
-- Every ability once, highest rank kept (the pet spellbook and the stable
-- list name each rank separately: Bite, Bite, Bite ...).
local function abilities(list)
	local out = {}
	for _, a in ipairs(C.DedupeAbilities(list)) do
		out[#out + 1] = { name = a.name, rank = a.rankNum and ("Rank " .. a.rankNum) or nil, spellID = a.spellID }
	end
	return out
end
Stable.Abilities = abilities

-- PetInfo (C_StableInfo) -> record.
function Stable.FromStableInfo(info, index)
	if type(info) ~= "table" then return nil end
	local r = {
		-- Numbers may arrive as numbers or numeric strings; names as strings
		-- or numbers. C.Num / C.Str take one value each and drop secrets.
		slot = C.Num(info.slotID) or index, name = C.Str(info.name), family = C.Str(info.familyName),
		level = C.Num(info.level), xp = C.Num(info.experience), xpMax = C.Num(info.experienceNeeded),
		loyalty = C.Str(info.loyaltyName), loyaltyLevel = C.Num(info.loyaltyLevel) or C.Str(info.loyaltyLevel),
		happiness = C.Num(info.happinessLevel), icon = C.Clean(info.icon), displayID = C.Num(info.displayID),
		petNumber = C.Num(info.petNumber) or C.Str(info.petNumber), creatureID = C.Num(info.creatureID),
		exotic = C.Clean(info.isExotic), favorite = C.Clean(info.isFavorite),
		abilities = abilities(info.petAbilities), source = "stable",
	}
	if type(r.name) ~= "string" then return nil end
	if ns.Training and ns.Training.IsUnknownName and ns.Training.IsUnknownName(r.name) then return nil end
	local diet = C.Call(C.Fn("C_StableInfo", "GetStablePetFoodTypes"), index)
	if type(diet) == "table" then r.diet = C.CleanCopy(diet) end
	return r
end

-- The active pet, read live.
function Stable.ReadActive()
	if not C.HasPet() then return nil end
	local name = C.Call(C.Fn("UnitName"), "pet")
	if type(name) ~= "string" then return nil end
	local h = C.PetHappiness()
	local xp, xpMax = C.PetXP()
	local total, used = C.PetTrainingPoints()
	local spells = abilities(C.PetSpells())
	return {
		name = name, family = C.Str((C.Call(C.Fn("UnitCreatureFamily"), "pet"))), level = C.Num((C.Call(C.Fn("UnitLevel"), "pet"))),
		xp = xp, xpMax = xpMax, loyalty = C.PetLoyalty(), happiness = h, diet = C.PetFoodTypes(),
		abilities = #spells > 0 and spells or nil,
		tpTotal = total, tpUsed = used, icon = C.Call(C.Fn("GetPetIcon")), liveSeen = C.Epoch(),
	}
end

-- New values win; fields the new read does not have are kept.
function Stable.Merge(old, new)
	local out = {}
	for k, v in pairs(old or {}) do out[k] = v end
	for k, v in pairs(new or {}) do if v ~= nil then out[k] = v end end
	return out
end

local function same(a, b)
	return type(a) == "table" and type(b) == "table" and a.name == b.name and (a.family == nil or b.family == nil or a.family == b.family)
end

-- Key of the record that is this pet (petNumber first, then name + family).
function Stable.FindKey(pets, rec)
	if rec.petNumber then
		for k, p in pairs(pets) do if p.petNumber == rec.petNumber then return k end end
	end
	for k, p in pairs(pets) do if same(p, rec) then return k end end
	return nil
end

local function stamp(rec) rec.updated = C.Epoch(); return rec end

function Stable.CaptureActive()
	local st = roster()
	if not st then return end
	local live = Stable.ReadActive()
	for _, p in pairs(st.pets) do p.active = nil end
	if not live then ns.Data.Store(nil, "stable", "active"); return end
	local key = Stable.FindKey(st.pets, live) or "active"
	local rec = stamp(Stable.Merge(st.pets[key], live))
	rec.active = true
	ns.Data.Store(rec, "stable", "pets", key)
	ns.Data.Store(key, "stable", "active")
	ns.Data.Store(C.Epoch(), "stable", "updated")
	Stable.Refresh()
end

-- Full stable scan (only valid at the stable master).
-- v0.5.30: the roster is read through C.StableRead (C_StableInfo on Forever,
-- the old global GetStablePetInfo as a fallback) and a read counts as
-- COMPLETE when we are really at the stable master, no pet name is still
-- "Unknown" (not loaded yet) and either the number of pets matches what the
-- game says we own or two reads in a row agree. Only a complete read may
-- remove pets, and it may do so with an empty stable (just the pet at your
-- side). Returns n (pets read), complete, atStable.
Stable.open = false   -- between PET_STABLE_SHOW and PET_STABLE_CLOSED
Stable.last = nil     -- the last read, for /huntsman pets debug

local function signature(visit)
	local keys = {}
	for _, v in ipairs(visit) do keys[#keys + 1] = tostring(v.slot) .. ":" .. tostring(v.name) .. "|" .. tostring(v.family) end
	table.sort(keys)
	return table.concat(keys, ";")
end

function Stable.CaptureStable()
	local st = roster()
	if not st then return 0, false, false end
	local read = C.StableRead()
	local seen, n, unknown = {}, 0, 0
	local visit = {}
	Stable.last = { read = read, visit = visit, at = C.Epoch() }
	if not read.api then return 0, false, false end
	for _, entry in ipairs(read.pets) do
		local info = entry.info
		local rec = Stable.FromStableInfo(info, entry.index)
		if not rec then
			unknown = unknown + 1
		else
			visit[#visit + 1] = { name = rec.name, family = rec.family, slot = rec.slot }
			local key = "s" .. tostring(rec.slot)
			-- An earlier live-only record ("active") of the same pet merges in.
			local liveKey = Stable.FindKey(st.pets, rec)
			local base = st.pets[key]
			if liveKey and liveKey ~= key then
				base = Stable.Merge(st.pets[liveKey], base and (same(base, rec) and base or {}) or {})
				st.pets[liveKey] = nil
				if st.active == liveKey then ns.Data.Store(key, "stable", "active") end
			elseif base and not same(base, rec) then
				base = nil -- a different pet now sits in this slot
			end
			ns.Data.Store(stamp(Stable.Merge(base, rec)), "stable", "pets", key)
			seen[key] = true
			n = n + 1
		end
	end
	local atStable = read.atMaster == true or Stable.open
	local sig = signature(visit)
	local complete = false
	if atStable and unknown == 0 then
		if sig == Stable.lastSig then Stable.same = (Stable.same or 0) + 1 else Stable.same = 0 end
		if n > 0 and read.expected and n >= read.expected then complete = true
		elseif n > 0 and Stable.same >= 1 then complete = true
		-- Nothing read at all: believe it only when the game says we own no pets,
		-- or three reads in a row (about two seconds) all came back empty.
		elseif n == 0 and (read.expected == 0 or Stable.same >= 2) then complete = true end
	end
	if atStable then Stable.lastSig = sig end
	Stable.last.complete, Stable.last.atStable, Stable.last.unknown, Stable.last.n = complete, atStable, unknown, n
	if complete then
		-- Seen at a stable before, not there now, and not the pet at your side: released.
		for key, p in pairs(st.pets) do
			if p.slot ~= nil and not seen[key] and not p.active then st.pets[key] = nil end
		end
	end
	ns.Data.Store(C.Epoch(), "stable", "updated")
	if atStable then ns.Data.Store(C.Epoch(), "stable", "stableSeen") end
	Stable.Refresh()
	if complete and ns.Training and ns.Training.SyncToStable then ns.Training.SyncToStable(visit) end
	return n, complete, atStable
end

-- One stable-master read plus retries (the pet data can arrive after
-- PET_STABLE_SHOW). Each new event restarts the series.
local RETRY = { 0.6, 1.5, 3, 6 }
local token = 0
function Stable.Visit(attempt)
	attempt = attempt or 0
	if attempt == 0 then token = token + 1 end
	local mine = token
	local _, complete, atStable = Stable.CaptureStable()
	Stable.CaptureActive()
	if atStable and not complete and attempt < #RETRY then
		C.After(RETRY[attempt + 1], function()
			if mine ~= token then return end
			if not (Stable.open or (Stable.last and Stable.last.atStable)) then return end
			ns.OutOfCombat("stable:retry", function() if mine == token then Stable.Visit(attempt + 1) end end)
		end)
	end
	return complete
end

-- Plain lines for /huntsman pets debug.
function Stable.DebugLines()
	local lines = {}
	local read = C.StableRead()
	local pet = C.HasPet() and (tostring(C.Call(C.Fn("UnitName"), "pet")) .. " (" .. tostring(C.Call(C.Fn("UnitCreatureFamily"), "pet")) .. ", level " .. tostring(C.Call(C.Fn("UnitLevel"), "pet")) .. ")") or "none out"
	lines[#lines + 1] = "active pet: " .. pet
	lines[#lines + 1] = string.format("stable API: %s, at stable master: %s, stable window open: %s", tostring(read.api or "NONE"),
		read.atMaster == nil and "n/a" or tostring(read.atMaster), tostring(Stable.open))
	lines[#lines + 1] = string.format("slots: %s, active pets: %s, stabled pets: %s (expected %s)", tostring(read.slots), tostring(read.active), tostring(read.stabled), tostring(read.expected))
	for _, e in ipairs(read.pets) do
		local i = e.info
		lines[#lines + 1] = string.format("  slot %s: %s | %s | level %s", tostring(C.Num(i.slotID) or e.index), tostring(C.Str(i.name)), tostring(C.Str(i.familyName)), tostring(C.Num(i.level)))
	end
	if #read.pets == 0 then lines[#lines + 1] = "  (the stable API returned no pets right now)" end
	local lr = Stable.last
	if lr then
		lines[#lines + 1] = string.format("last stable read: %d pets, %d unnamed, complete=%s, at stable=%s, pruned the list on it: %s", lr.n or 0, lr.unknown or 0,
			tostring(lr.complete), tostring(lr.atStable), tostring(lr.complete == true))
	else
		lines[#lines + 1] = "last stable read: none yet this session (visit a stable master)"
	end
	local keys = {}
	for k, p in pairs(Stable.Pets()) do keys[#keys + 1] = k .. "=" .. tostring(p.name) .. "|" .. tostring(p.family) .. (p.active and "*" or "") end
	table.sort(keys)
	lines[#lines + 1] = "saved roster: " .. (#keys > 0 and table.concat(keys, ", ") or "(empty)")
	return lines
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local HAPPY = { [1] = "Unhappy", [2] = "Content", [3] = "Happy" }

local function fmtXP(p)
	if type(p.xpMax) == "number" and p.xpMax == 0 then return "max level" end
	if type(p.xp) == "number" and type(p.xpMax) == "number" and p.xpMax > 0 then
		return string.format("%d / %d (%.1f%%)", p.xp, p.xpMax, p.xp / p.xpMax * 100)
	end
	return "?"
end

function Stable.Sorted()
	local list = {}
	for key, p in pairs(Stable.Pets()) do list[#list + 1] = { key = key, p = p } end
	table.sort(list, function(a, b)
		if (a.p.active and 1 or 0) ~= (b.p.active and 1 or 0) then return a.p.active and true or false end
		local sa, sb = C.Num(a.p.slot) or 999, C.Num(b.p.slot) or 999
		if sa ~= sb then return sa < sb end
		return tostring(a.p.name) < tostring(b.p.name)
	end)
	return list
end

function Stable.Describe(p)
	local hex = ns.ThemeHex()
	local lines = {}
	local head = "|cff" .. hex .. tostring(p.name or "?") .. "|r  level " .. tostring(p.level or "?") .. "  " .. tostring(p.family or "")
	if p.active then head = head .. "  |cffffd100(active)|r" end
	if p.exotic then head = head .. "  exotic" end
	lines[1] = head
	lines[#lines + 1] = "Slot: " .. (p.slot and tostring(p.slot) or "not seen at the stable yet") .. "    XP: " .. fmtXP(p)
	lines[#lines + 1] = "Loyalty: " .. tostring(p.loyalty or "?") .. (p.loyaltyLevel and (" (" .. p.loyaltyLevel .. ")") or "")
		.. "    Happiness: " .. tostring(HAPPY[p.happiness] or "?")
	if type(p.tpTotal) == "number" then
		lines[#lines + 1] = string.format("Training points: %d free (%d of %d used)", math.max(p.tpTotal - (p.tpUsed or 0), 0), p.tpUsed or 0, p.tpTotal)
	else
		lines[#lines + 1] = "Training points: summon this pet to read them"
	end
	lines[#lines + 1] = "Diet: " .. ((type(p.diet) == "table" and #p.diet > 0) and table.concat(p.diet, ", ") or "?")
	-- Deduped on display too, so data saved by older versions reads right.
	local ab = C.AbilityText(p.abilities)
	lines[#lines + 1] = "Abilities: " .. (ab ~= "" and ab or "?")
	lines[#lines + 1] = "|cff999999Last updated: " .. C.Date(p.updated) .. "|r"
	return table.concat(lines, "\n")
end

-- v0.5.1: no Stable window any more. The roster shows in the pet hub's
-- Stable flyout (one round portrait per pet, hover for everything below).
function Stable.Refresh()
	ns.Fire(ns.NAME:upper() .. "_STABLE_CHANGED")
end

-- /huntsman stable: open the hub's Stable flyout (out of combat), or a hint.
function Stable.Toggle()
	if not ns.isHunter then return end
	local H = ns.PetHub
	local r = H and H.ToggleStable and H.ToggleStable()
	if r == "opened" or r == "closed" then return end
	if r == "combat" then
		ns.Print("In combat: click the Stable button on the pet hub.")
	elseif r == "empty" then
		ns.Print("No pets saved yet. Summon your pet, or visit a stable master once.")
	else
		ns.Print("Your stable is on the pet hub (Stable button). Turn on the Pet hub module to see it.")
	end
end

------------------------------------------------------------------------
-- Module
------------------------------------------------------------------------
local function live() ns.OutOfCombat("stable:live", Stable.CaptureActive) end
local function full() ns.OutOfCombat("stable:full", function() Stable.Visit(0) end) end
local function opened()
	Stable.open, Stable.lastSig, Stable.same = true, nil, 0
	full()
end
local infoQueued = false
local function infoUpdate()
	if not Stable.open or infoQueued then return end
	infoQueued = true
	C.After(0.3, function() infoQueued = false; if Stable.open then full() end end)
end
local function closed()
	Stable.open, Stable.lastSig, Stable.same = false, nil, 0
	ns.OutOfCombat("stable:live", Stable.CaptureActive)
end

ns.RegisterModule({ id = "stable", name = "Stable roster", default = true,
	desc = "Remembers every pet in your stable (per character) so you can see them anywhere: hover a portrait in the pet hub's Stable flyout for family, level, XP, loyalty, happiness, diet, abilities, training points. /huntsman stable",
	OnEnable = function()
		ns.On("PET_STABLE_SHOW", OWNER, opened)
		ns.On("PET_STABLE_UPDATE", OWNER, full)
		ns.On("PET_INFO_UPDATE", OWNER, infoUpdate)
		ns.On("PET_STABLE_CLOSED", OWNER, closed)
		ns.On("UNIT_PET", OWNER, function(_, unit) if unit == "player" then live() end end)
		ns.On("PET_UI_UPDATE", OWNER, live)
		ns.On("UNIT_PET_EXPERIENCE", OWNER, live)
		ns.On("UNIT_PET_TRAINING_POINTS", OWNER, live)
		ns.On("UNIT_LEVEL", OWNER, function(_, unit) if unit == "pet" then live() end end)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, live)
		live()
	end,
})
