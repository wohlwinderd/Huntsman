--[[ RaxxRanks-1.0 - an embeddable pet / minion ability rank tracker (logic only).
Copyright (C) 2026 Raxxiety

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. This program is distributed in the hope that it will be useful, but
WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
details: <https://www.gnu.org/licenses/>.

No UI, and no class or addon references: the embedding addon supplies the
ability data, chooses subject keys and draws everything. Only numbers and
the caller's own string keys are saved (never names read from the game, never
secret values). LibStub arbitration keeps the newest MINOR. See README.md. ]]

local MAJOR, MINOR = "RaxxRanks-1.0", 1

-- Tiny LibStub (the public-domain LibStub API, minor 2). Installed only when
-- no LibStub exists or the existing one is older; a newer one is never
-- clobbered.
local G = _G
local LS_MINOR = 2
local LibStub = G.LibStub
if type(LibStub) ~= "table" or (tonumber(LibStub.minor) or 0) < LS_MINOR then
	LibStub = (type(LibStub) == "table") and LibStub or {}
	LibStub.libs = LibStub.libs or {}
	LibStub.minors = LibStub.minors or {}
	LibStub.minor = LS_MINOR
	function LibStub:NewLibrary(major, minor)
		assert(type(major) == "string", "Bad argument #2 to `NewLibrary' (string expected)")
		minor = assert(tonumber((string.match(tostring(minor), "%d+"))), "Minor version must either be a number or contain a number.")
		local oldminor = self.minors[major]
		if oldminor and oldminor >= minor then return nil end
		self.minors[major], self.libs[major] = minor, self.libs[major] or {}
		return self.libs[major], oldminor
	end
	function LibStub:GetLibrary(major, silent)
		if not self.libs[major] and not silent then
			error(("Cannot find a library instance of %q."):format(tostring(major)), 2)
		end
		return self.libs[major], self.minors[major]
	end
	function LibStub:IterateLibraries() return pairs(self.libs) end
	setmetatable(LibStub, { __call = LibStub.GetLibrary })
	G.LibStub = LibStub
end

local lib, oldMinor = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end -- a newer (or the same) copy is already loaded
lib.MAJOR, lib.minor, lib.oldMinor = MAJOR, MINOR, oldMinor
lib.trackers = lib.trackers or {}
lib.Tracker = lib.Tracker or {}      -- methods; replaced in place on upgrade
local Tracker = lib.Tracker
local TrackerMT = lib.TrackerMT or {}
lib.TrackerMT = TrackerMT
TrackerMT.__index = Tracker

------------------------------------------------------------------------
-- Statuses. Higher wins when extraStatus offers another one.
------------------------------------------------------------------------
lib.PRIORITY = { known = 6, inbags = 5, ["next"] = 4, missing = 3, toolow = 2, unscanned = 1 }
lib.CUSTOM_PRIORITY = 5 -- a custom status with no priority of its own (same as inbags)
lib.ORDER = { "known", "inbags", "next", "missing", "toolow", "unscanned" }

------------------------------------------------------------------------
-- Client helpers (guarded: never error on any client)
------------------------------------------------------------------------
local function fn(a, b)
	local t = _G[a]
	if b then if type(t) ~= "table" then return nil end; t = t[b] end
	return type(t) == "function" and t or nil
end
local function secret(v)
	local f = fn("issecretvalue")
	if not f then return false end
	local ok, r = pcall(f, v)
	return ok and r == true
end
local function clean(v) if v == nil or secret(v) then return nil end return v end
local function call(f, ...)
	if not f then return nil end
	local r = { pcall(f, ...) }
	if not r[1] then return nil end
	return unpack(r, 2, table.maxn(r))
end
lib.IsSecret = secret

local function inCombat()
	local f = fn("InCombatLockdown")
	if f and call(f) == true then return true end
	f = fn("UnitAffectingCombat")
	return f ~= nil and call(f, "player") == true
end
local function now()
	local f = fn("GetServerTime") or fn("time")
	local t = f and clean(call(f))
	return type(t) == "number" and t or 0
end

-- "Rank 3" -> 3 (any locale that writes the number in digits).
function lib.ParseRank(sub)
	sub = clean(sub)
	if type(sub) ~= "string" then return nil end
	return tonumber((sub:match("(%d+)")))
end

local function addSpell(scan, name, sub, id, passive)
	name, sub, id = clean(name), clean(sub), clean(id)
	if type(id) == "number" then scan.ids[id] = true end
	if type(name) == "string" and name ~= "" then
		local r = lib.ParseRank(sub) or 0
		local key = name:lower()
		if (scan.ranks[key] or -1) < r then scan.ranks[key] = r end
	end
	if type(id) == "number" or type(name) == "string" then scan.count = scan.count + 1 end
end

-- The active pet's spellbook, out of combat only.
-- Returns nil in combat or with no pet; otherwise a scan:
--   { ids = { [spellID] = true }, ranks = { [lowercased name] = highest rank (0 = no rank) }, count = n, api = "..." }
-- Tries C_SpellBook with the pet bank (Enum.SpellBookSpellBank.Pet), then
-- the old GetSpellBookItemInfo / GetSpellBookItemName with BOOKTYPE_PET,
-- then GetSpellName(i, "pet"). Secret values are skipped.
function lib.ScanPetSpellbook()
	if inCombat() then return nil end
	local exists = fn("UnitExists")
	if not exists or call(exists, "pet") ~= true then return nil end
	local scan = { ids = {}, ranks = {}, count = 0 }
	local n = tonumber((clean(call(fn("C_SpellBook", "HasPetSpells")))))
	if not n then n = tonumber((clean(call(fn("HasPetSpells"))))) end
	local limit = math.min(n or 60, 60)
	local get = fn("C_SpellBook", "GetSpellBookItemInfo")
	if get then
		local E = _G.Enum and _G.Enum.SpellBookSpellBank
		local bank = (type(E) == "table" and E.Pet) or 1
		for i = 1, limit do
			local info = call(get, i, bank)
			if type(info) ~= "table" then
				if not n then break end
			else
				addSpell(scan, info.name, info.subName, info.spellID or info.actionID, info.isPassive)
			end
		end
		scan.api = "C_SpellBook"
		return scan
	end
	local book = _G.BOOKTYPE_PET or "pet"
	local info, nameOf = fn("GetSpellBookItemInfo"), fn("GetSpellBookItemName") or fn("GetSpellName")
	if not (info or nameOf) then scan.api = "none"; return scan end
	for i = 1, limit do
		local id
		if info then
			local kind, sid = call(info, i, book)
			if kind == nil and not n then break end
			id = type(clean(sid)) == "number" and sid or nil
		end
		local name, sub
		if nameOf then name, sub = call(nameOf, i, book) end
		if name == nil and id == nil then
			if not n then break end
		else
			addSpell(scan, name, sub, id)
		end
	end
	scan.api = info and "GetSpellBookItemInfo" or "GetSpellName"
	return scan
end

------------------------------------------------------------------------
-- Trackers
------------------------------------------------------------------------
local function charKey()
	local name = clean(call(fn("UnitName"), "player"))
	local realm = clean(call(fn("GetRealmName")))
	return tostring(realm or "?") .. "-" .. tostring(name or "?")
end

-- lib:New(addonName, opts) -> tracker
-- opts.db             table, or function returning the table (SavedVariables)
-- opts.charKey        string or function: per-character bucket (default "Realm-Name")
-- opts.impliesLower   knowing rank N counts ranks below N as known (default true)
-- opts.extraStatus    function(rank, subject, ability, status) -> nil | "status" | { status, label, color, priority }
-- opts.priority       { [customStatus] = number } extra priorities
-- opts.onLearned      function(subjectKey, ability, rank, firstScan)
function lib:New(addonName, opts)
	assert(type(addonName) == "string", "RaxxRanks: addonName required")
	opts = opts or {}
	local t = setmetatable({ addon = addonName, opts = opts, groups = {}, byGroup = {} }, TrackerMT)
	lib.trackers[#lib.trackers + 1] = t
	return t
end

function Tracker:Root()
	local db = self.opts.db
	if type(db) == "function" then db = db() end
	if type(db) ~= "table" then self.scratch = self.scratch or {}; db = self.scratch end
	local key = self.opts.charKey
	if type(key) == "function" then key = key() end
	key = type(key) == "string" and key or charKey()
	if type(db[key]) ~= "table" then db[key] = {} end
	local root = db[key]
	if type(root.subjects) ~= "table" then root.subjects = {} end
	return root
end

function Tracker:Subject(key)
	if type(key) ~= "string" or key == "" then return nil end
	return self:Root().subjects[key]
end

-- groups = { { id, name, icon, abilities = { { id, name, icon, ranks = { { rank, spellId, level, cost, sources, verified } } } } } }
-- Ranks are sorted by rank number. Data is the caller's; it is not saved.
function Tracker:SetData(groups)
	self.groups, self.byGroup = {}, {}
	for _, g in ipairs(groups or {}) do
		if type(g) == "table" and g.id ~= nil then
			local abilities, byId = {}, {}
			for _, a in ipairs(g.abilities or {}) do
				if type(a) == "table" and a.id ~= nil then
					local ranks = {}
					for _, r in ipairs(a.ranks or {}) do
						if type(r) == "table" and type(r.rank) == "number" then ranks[#ranks + 1] = r end
					end
					table.sort(ranks, function(x, y) return x.rank < y.rank end)
					local ab = {}
					for k, v in pairs(a) do ab[k] = v end
					ab.ranks = ranks
					abilities[#abilities + 1] = ab
					byId[ab.id] = ab
				end
			end
			local grp = {}
			for k, v in pairs(g) do grp[k] = v end
			grp.abilities, grp.byId = abilities, byId
			self.groups[#self.groups + 1] = grp
			self.byGroup[grp.id] = grp
		end
	end
end

function Tracker:GetGroup(id) return self.byGroup[id] end
function Tracker:GetGroups() return self.groups end

-- Does the scan know this rank? scan: a plain { [spellID] = true } set, or
-- a ScanPetSpellbook result ({ ids, ranks }). Name matching uses ability.name
-- and every string in ability.names (localised names), lowercased.
local function scanKnows(scan, ability, r, impliesLower)
	local ids = type(scan.ids) == "table" and scan.ids or scan
	if r.spellId and ids[r.spellId] then return true end
	for _, sid in ipairs(type(r.spellIds) == "table" and r.spellIds or {}) do if ids[sid] then return true end end
	local ranks = type(scan.ranks) == "table" and scan.ranks
	if ranks then
		local names = { ability.name }
		for _, nm in ipairs(type(ability.names) == "table" and ability.names or {}) do names[#names + 1] = nm end
		for _, nm in ipairs(names) do
			local have = type(nm) == "string" and ranks[nm:lower()]
			if have then
				if have == r.rank or (impliesLower and have > r.rank) then return true end
				-- An unranked spell ("Dash" with no subtext) counts as rank 1.
				if have == 0 and r.rank == 1 then return true end
			end
		end
	end
	return false
end

-- Merge a scan into the subject (ranks are never unlearned).
-- Returns the list of newly known { ability = a, rank = r }, and firstScan.
function Tracker:RecordScan(subjectKey, groupId, scan, petLevel)
	if type(subjectKey) ~= "string" or subjectKey == "" or type(scan) ~= "table" then return {}, false end
	local grp = self.byGroup[groupId]
	if not grp then return {}, false end
	local subs = self:Root().subjects
	local s = subs[subjectKey]
	local first = not (s and s.scanned)
	if type(s) ~= "table" then s = {}; subs[subjectKey] = s end
	if s.group ~= groupId then s.group = groupId end
	if type(s.known) ~= "table" then s.known = {} end
	local lvl = tonumber((clean(petLevel)))
	if lvl then s.level = math.max(lvl, tonumber(s.level) or 0) end
	s.scanned = now()
	local implies = self.opts.impliesLower ~= false
	local new = {}
	for _, a in ipairs(grp.abilities) do
		local set = s.known[a.id]
		local top = 0 -- with impliesLower, every rank up to the highest seen
		if implies then
			for _, r in ipairs(a.ranks) do if scanKnows(scan, a, r, true) then top = math.max(top, r.rank) end end
		end
		for _, r in ipairs(a.ranks) do
			if (r.rank <= top or scanKnows(scan, a, r, implies)) and not (set and set[r.rank]) then
				if not set then set = {}; s.known[a.id] = set end
				set[r.rank] = true
				new[#new + 1] = { ability = a, rank = r }
			end
		end
	end
	local cb = self.opts.onLearned
	if type(cb) == "function" then
		for _, e in ipairs(new) do pcall(cb, subjectKey, e.ability, e.rank, first) end
	end
	return new, first
end

-- Record that the subject is now at a level (no scan).
function Tracker:SetLevel(subjectKey, level)
	local s = self:Subject(subjectKey)
	level = tonumber((clean(level)))
	if s and level then s.level = level end
end

function Tracker:Reset(subjectKey)
	local s = self:Subject(subjectKey)
	if s then s.known, s.scanned = {}, nil end
end

function Tracker:Forget(subjectKey)
	if type(subjectKey) == "string" then self:Root().subjects[subjectKey] = nil end
end

-- Sorted { key, group, level, scanned } for every subject on this character.
function Tracker:Subjects()
	local out = {}
	for k, s in pairs(self:Root().subjects) do
		out[#out + 1] = { key = k, group = s.group, level = s.level, scanned = s.scanned }
	end
	table.sort(out, function(a, b) return a.key < b.key end)
	return out
end

local function prio(self, status, given)
	if type(given) == "number" then return given end
	local p = lib.PRIORITY[status] or (self.opts.priority and self.opts.priority[status])
	return p or lib.CUSTOM_PRIORITY
end

local function findAbility(self, s, abilityId)
	local grp = s and self.byGroup[s.group]
	if grp and grp.byId[abilityId] then return grp.byId[abilityId], grp end
	for _, g in ipairs(self.groups) do if g.byId[abilityId] then return g.byId[abilityId], g end end
	return nil
end

-- Every rank of one ability with a status:
--   known; next (lowest unknown rank with level <= subject level);
--   missing (unknown, level <= subject level or level unknown);
--   toolow (level above the subject's); unscanned (never scanned);
--   or what opts.extraStatus returned when it outranks (lib.PRIORITY).
-- Entries: copies of the rank data plus status, label, color.
function Tracker:GetRanks(subjectKey, abilityId, groupId)
	local s = self:Subject(subjectKey)
	local a = groupId and self.byGroup[groupId] and self.byGroup[groupId].byId[abilityId] or findAbility(self, s, abilityId)
	if not a then return {} end
	local scanned = s and s.scanned and type(s.known) == "table"
	local set = scanned and s.known[a.id] or {}
	local lvl = s and tonumber(s.level)
	local out, nextGiven = {}, false
	for _, r in ipairs(a.ranks) do
		local e = {}
		for k, v in pairs(r) do e[k] = v end
		local st
		if not scanned then st = "unscanned"
		elseif set[r.rank] then st = "known"
		elseif type(r.level) == "number" and lvl and r.level > lvl then st = "toolow"
		elseif type(r.level) == "number" and lvl and not nextGiven then st = "next"; nextGiven = true
		else st = "missing" end
		e.status = st
		local x = self.opts.extraStatus
		if type(x) == "function" then
			local ok, res = pcall(x, r, s, a, st)
			if ok and res ~= nil then
				local cand = type(res) == "table" and res or { status = res }
				if type(cand.status) == "string" and prio(self, cand.status, cand.priority) >= prio(self, st) and cand.status ~= st then
					e.status, e.label, e.color = cand.status, cand.label, cand.color
				elseif type(cand.status) == "string" and cand.status == st then
					e.label, e.color = cand.label, cand.color
				end
			end
		end
		out[#out + 1] = e
	end
	return out
end

-- The next learnable rank across all abilities, lowest level first:
-- returns { ability, rank } (rank carries status = "next") or nil, and the
-- full sorted list as a second value.
function Tracker:GetNext(subjectKey)
	local s = self:Subject(subjectKey)
	local grp = s and self.byGroup[s.group]
	if not grp then return nil, {} end
	local list = {}
	for _, a in ipairs(grp.abilities) do
		for _, r in ipairs(self:GetRanks(subjectKey, a.id, grp.id)) do
			if r.status == "next" then list[#list + 1] = { ability = a, rank = r } end
		end
	end
	table.sort(list, function(x, y)
		if x.rank.level ~= y.rank.level then return (x.rank.level or 999) < (y.rank.level or 999) end
		return tostring(x.ability.name or x.ability.id) < tostring(y.ability.name or y.ability.id)
	end)
	return list[1], list
end

-- { group, level, scanned, total, known, nextLevel, counts = { [status] = n }, abilities = { { ability, highest, max } } }
function Tracker:Summary(subjectKey)
	local s = self:Subject(subjectKey)
	local out = { group = s and s.group, level = s and s.level, scanned = s and s.scanned, total = 0, known = 0, counts = {}, abilities = {} }
	local grp = s and self.byGroup[s.group]
	if not grp then return out end
	for _, a in ipairs(grp.abilities) do
		local highest, max = 0, 0
		for _, r in ipairs(self:GetRanks(subjectKey, a.id, grp.id)) do
			out.total = out.total + 1
			out.counts[r.status] = (out.counts[r.status] or 0) + 1
			if r.status == "known" then out.known = out.known + 1; highest = math.max(highest, r.rank) end
			max = math.max(max, r.rank)
		end
		out.abilities[#out.abilities + 1] = { ability = a, highest = highest, max = max }
	end
	local n = self:GetNext(subjectKey)
	out.nextLevel = n and n.rank.level or nil
	out["next"] = n
	return out
end

-- Upgrade trackers made by an older copy to these methods.
for _, t in ipairs(lib.trackers) do setmetatable(t, TrackerMT) end
