-- Huntsman: Modules/Training.lua  (module id "training", on by default)
-- Pet Training: every Beast Training ability rank your pets can learn, with
-- its status per pet (known / next / missing / pet too low / not scanned),
-- the pet level, the training point cost and which tamed beasts teach it.
-- * Logic: the shared RaxxRanks-1.0 library (Libs/). Data: PetTrainingData.lua,
--   Lorekeeper's verified Forever pet ability ranks (shared-tutorial/content/
--   hunter-pet-abilities.lua, schema 1), embedded by dev/sync_raxxtour.sh.
--   Nothing is filled in from Classic: unknown teachers show "Teacher
--   unknown", unverified ranks get the player-reports tip. Innate traits
--   (Faster / Slower Attack) are display-only, not tracked as ranks.
-- * Training points: a higher rank refunds the lower one, so an ability's
--   cost is the cost of its highest known rank (never a total of ranks).
-- * Ranks are exact (v0.5.30): a spellbook line "Claw Rank 6" means ranks 1-6
--   and nothing above (T.CleanScan, T.Reconcile). /huntsman pets debug lists
--   the raw lines.
-- * Scans the active pet's spellbook out of combat only (UNIT_PET,
--   PET_BAR_UPDATE, the pet's level-up, leaving combat), throttled. Stabled
--   pets are read from the stable roster's ability lists (Stable.lua).
-- * Subject key: pet name .. "|" .. family, read out of combat; skipped when
--   either is missing or a secret value.
-- * Training point costs: Forever's Beast Training is the class trainer
--   window with C_Trainer.GetTrainerType() == Enum.TrainerType.Pet (3), and
--   GetTrainerServiceCost returns the cost in training points there
--   (Blizzard_TrainerUI, build 1.60.1.70862). When you open Beast Training
--   we record the cost and pet level of each rank listed (numbers only) and
--   show them as seen in game.
-- * Quiet: no chat unless "Announce new pet ranks" is on (off by default).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local T = {}
ns.Training = T

local OWNER = "module:training"
local LS = _G.LibStub
local Ranks = LS and LS("RaxxRanks-1.0", true)
T.Ranks = Ranks
T.UNVERIFIED_TIP = "From player reports: not confirmed for Forever yet."
T.NO_TEACHER = "Teacher unknown"
T.DISPUTED = "disputed"
T.SEEN_TIP = "Seen in your Beast Training window."
T.UNSCANNED = "Summon this pet once to scan"
local GOLD = { 1, 0.82, 0.2 }
T.STATUS = {
	known = { label = "Known", color = { 0.45, 1, 0.45 } },
	["next"] = { label = "Next", color = GOLD },
	missing = { label = "Missing", color = { 1, 0.6, 0.25 } },
	toolow = { label = "Pet too low", color = { 0.6, 0.6, 0.6 } },
	unscanned = { label = T.UNSCANNED, color = { 0.65, 0.65, 0.65 } },
}

local mdb, tracker, win
T.active = nil

------------------------------------------------------------------------
-- Data -> RaxxRanks groups (one per family)
------------------------------------------------------------------------
local function copyRow(r)
	local o = {}
	for k, v in pairs(r) do o[k] = v end
	return o
end

local function localName(spellId)
	if not spellId then return nil end
	local n = C.SpellNameRank(spellId)
	return type(n) == "string" and n ~= "" and n or nil
end

-- Lorekeeper schema 1 -> one RaxxRanks group per family. Pet-trainer
-- abilities are flagged trainer; innate traits are kept aside (T.traits).
function T.DataOK(d)
	return type(d) == "table" and d.schema == 1 and type(d.abilities) == "table" and type(d.families) == "table"
end

local function teachers(list)
	local out = {}
	for _, t in ipairs(type(list) == "table" and list or {}) do
		if type(t) == "table" and (t.npc or t.name) then
			out[#out + 1] = { name = t.npc or t.name, family = t.family, min = t.minLevel, max = t.maxLevel, zone = t.zone, verified = t.verified == true }
		end
	end
	-- Verified teachers first, then by level.
	table.sort(out, function(a, b)
		if a.verified ~= b.verified then return a.verified end
		return (a.min or 99) < (b.min or 99)
	end)
	return out
end

local function rankRow(r, learnedFrom)
	return {
		rank = r.rank, spellId = r.spellId, level = r.petLevel, cost = r.tpCost, costDisputed = r.tpCostDisputed == true or nil,
		verified = r.verified == true, trainer = (r.learnedFrom or learnedFrom) == "petTrainer" or nil,
		sources = teachers(r.teachers), notes = r.notes, label = nil, rankLabel = r.rankLabel,
	}
end

function T.BuildGroups(data)
	data = data or ns.PetTrainingData
	local groups = {}
	T.traits = {}
	if not T.DataOK(data) then return groups end
	local ids = {}
	for id in pairs(data.abilities) do ids[#ids + 1] = id end
	table.sort(ids, function(a, b) return tostring(data.abilities[a].name) < tostring(data.abilities[b].name) end)
	for _, family in ipairs(data.families) do
		local g = { id = family, name = family, abilities = {} }
		local tame, trainer = {}, {}
		for _, id in ipairs(ids) do
			local a = data.abilities[id]
			local has = false
			for _, f in ipairs(a.families or {}) do if f == family then has = true end end
			if has and type(a.ranks) == "table" then
				if a.learnedFrom == "innate" then
					T.traits[id] = { id = id, name = a.name, ranks = a.ranks }
				else
					local ranks = {}
					for _, r in ipairs(a.ranks) do ranks[#ranks + 1] = rankRow(r, a.learnedFrom) end
					local first = a.ranks[1] and a.ranks[1].spellId
					local ln = localName(first)
					local ab = { id = id, name = a.name, spellId = first, trainer = a.learnedFrom == "petTrainer" or nil,
						names = (ln and ln ~= a.name) and { ln } or nil, ranks = ranks, forever = a.forever }
					if ab.trainer then trainer[#trainer + 1] = ab else tame[#tame + 1] = ab end
				end
			end
		end
		-- Family abilities first (fewest families = most specific), then shared, then Pet Trainer.
		table.sort(tame, function(a, b)
			local na, nb = #(data.abilities[a.id].families or {}), #(data.abilities[b.id].families or {})
			if na ~= nb then return na < nb end
			return a.name < b.name
		end)
		for _, a in ipairs(tame) do g.abilities[#g.abilities + 1] = a end
		for _, a in ipairs(trainer) do g.abilities[#g.abilities + 1] = a end
		groups[#groups + 1] = g
	end
	return groups
end

-- Innate trait (Faster / Slower Attack) in a scan: "Faster Attack III" or nil.
function T.TraitIn(scan)
	if type(scan) ~= "table" or type(scan.ranks) ~= "table" then return nil end
	for _, t in pairs(T.traits or {}) do
		local r = scan.ranks[t.name:lower()]
		if r then
			for _, row in ipairs(t.ranks) do
				if row.rank == r then return t.id, r, t.name .. " " .. tostring(row.rankLabel or r) end
			end
			return t.id, r, t.name
		end
	end
	return nil
end

-- Ability id from a spell name (English data name or the localised one).
function T.AbilityByName(name)
	if type(name) ~= "string" or C.IsSecret(name) or not tracker then return nil end
	local low = name:lower()
	for _, g in ipairs(tracker:GetGroups()) do
		for _, a in ipairs(g.abilities) do
			if a.name:lower() == low then return a.id end
			for _, n in ipairs(a.names or {}) do if n:lower() == low then return a.id end end
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Live Beast Training costs (account-wide, numbers only)
------------------------------------------------------------------------
local function seenDB()
	if not ns.db then return {} end
	if type(ns.db.trainingSeen) ~= "table" then ns.db.trainingSeen = {} end
	return ns.db.trainingSeen
end
function T.Seen(aid, rank)
	local s = seenDB()[aid]
	return type(s) == "table" and s[rank] or nil
end

function T.IsPetTrainer()
	local E = _G.Enum and _G.Enum.TrainerType
	local pet = (type(E) == "table" and E.Pet) or 3
	return C.Num((C.Call(C.Fn("C_Trainer", "GetTrainerType")))) == pet
end

function T.CaptureTrainer()
	if not tracker or not T.IsPetTrainer() then return 0 end
	local info, cost = C.Fn("GetTrainerServiceInfo"), C.Fn("GetTrainerServiceCost")
	local n = C.Num((C.Call(C.Fn("GetNumTrainerServices")))) or 0
	local got = 0
	for i = 1, math.min(n, 200) do
		local name, _, _, reqLevel, sub = C.Call(info, i)
		local tp = C.Num((C.Call(cost, i)))
		local aid = T.AbilityByName(C.Str(name))
		if aid and tp then
			local rank = Ranks.ParseRank(C.Str(sub)) or 1
			local db = seenDB()
			if type(db[aid]) ~= "table" then db[aid] = {} end
			db[aid][rank] = { cost = tp, level = C.Num(reqLevel) }
			got = got + 1
		end
	end
	if got > 0 then T.Refresh() end
	return got
end

------------------------------------------------------------------------
-- Scanning
------------------------------------------------------------------------
-- A name the game has not loaded yet comes back as "Unknown" (UNKNOWNOBJECT).
-- Such a pet is never recorded; the scan waits for the real name.
function T.IsUnknownName(name)
	if type(name) ~= "string" or C.IsSecret(name) then return true end
	local n = name:match("^%s*(.-)%s*$")
	if n == "" then return true end
	local low = n:lower()
	local unk = type(_G.UNKNOWNOBJECT) == "string" and _G.UNKNOWNOBJECT:lower() or "unknown"
	return low == "unknown" or low == unk or low == "unknown entity"
end

function T.SubjectKey(name, family)
	if type(name) ~= "string" or type(family) ~= "string" or C.IsSecret(name) or C.IsSecret(family) then return nil end
	if name == "" or family == "" then return nil end
	if T.IsUnknownName(name) then return nil end
	return name .. "|" .. family
end

local function samePet(a, b)
	return type(a) == "table" and type(b) == "table" and a.name == b.name and (a.family == nil or b.family == nil or a.family == b.family)
end

-- Drop a pet from the stable roster (SavedVariables) by name and family.
local function dropStable(name, family)
	if not ns.Stable then return 0 end
	local pets = ns.Stable.Pets()
	local n = 0
	for k, p in pairs(pets) do
		if type(p) == "table" and p.name == name and (family == nil or p.family == nil or p.family == family) then
			pets[k] = nil; n = n + 1
		end
	end
	return n
end

-- Remove every saved pet whose name is missing or "Unknown" (ranks + roster).
function T.PruneUnknown()
	local n = 0
	if tracker then
		for _, s in ipairs(tracker:Subjects()) do
			local name = T.SplitKey(s.key)
			if T.IsUnknownName(name) then tracker:Forget(s.key); n = n + 1 end
		end
	end
	if ns.Stable then
		local pets = ns.Stable.Pets()
		for k, p in pairs(pets) do
			if type(p) ~= "table" or T.IsUnknownName(p.name) then pets[k] = nil; n = n + 1 end
		end
	end
	return n
end

-- Forget one pet (the x on its card). The pet at your side is never removed.
function T.ForgetPet(key)
	if type(key) ~= "string" or key == T.active then return false end
	local name, family = T.SplitKey(key)
	if tracker then tracker:Forget(key) end
	dropStable(name, family)
	if T.selected == key then T.selected = nil end
	if ns.Stable then ns.Stable.Refresh() end
	T.Refresh()
	return true
end

-- After a stable-master visit: keep only the pets seen there plus the pet at
-- your side. seen = { { name, family }, ... } from Stable.CaptureStable.
function T.SyncToStable(seen)
	if type(seen) ~= "table" then return 0 end
	local keep = {}
	for _, p in ipairs(seen) do
		local k = T.SubjectKey(C.Str(p.name), C.Str(p.family))
		if k then keep[k] = true end
	end
	if C.HasPet() then
		local k = T.SubjectKey(C.Str((C.Call(C.Fn("UnitName"), "pet"))), C.Str((C.Call(C.Fn("UnitCreatureFamily"), "pet"))))
		if k then keep[k] = true end
	end
	if T.active then keep[T.active] = true end
	local n = 0
	if tracker then
		for _, s in ipairs(tracker:Subjects()) do
			if not keep[s.key] then tracker:Forget(s.key); n = n + 1 end
		end
	end
	if ns.Stable then
		local pets = ns.Stable.Pets()
		for k, p in pairs(pets) do
			local pk = type(p) == "table" and T.SubjectKey(C.Str(p.name), C.Str(p.family))
			if not p.active and (not pk or not keep[pk]) then pets[k] = nil; n = n + 1 end
		end
	end
	if n > 0 then T.Refresh() end
	return n
end
function T.SplitKey(key)
	local name, family = tostring(key or ""):match("^(.*)|([^|]*)$")
	return name, family
end

-- v0.5.30: what a scan really shows for one ability.
-- The spellbook line "Claw  Rank 6" is authoritative: it says rank 6 and
-- nothing above it. A spell id is only used when the name carries no rank
-- (an unranked line), and ids never push a rank past what the name says.
-- Returns the highest rank shown (nil = the ability is not in the scan) and
-- whether the name gave it.
local function scanTop(scan, a)
	local ranks = type(scan.ranks) == "table" and scan.ranks or {}
	local ids = type(scan.ids) == "table" and scan.ids or {}
	local nameTop
	local names = { a.name }
	for _, nm in ipairs(type(a.names) == "table" and a.names or {}) do names[#names + 1] = nm end
	for _, nm in ipairs(names) do
		local have = type(nm) == "string" and ranks[nm:lower()]
		if have and (nameTop == nil or have > nameTop) then nameTop = have end
	end
	if nameTop and nameTop > 0 then return nameTop, true end
	local idTop
	for _, r in ipairs(a.ranks) do
		local hit = r.spellId and ids[r.spellId]
		if not hit then for _, sid in ipairs(type(r.spellIds) == "table" and r.spellIds or {}) do if ids[sid] then hit = true end end end
		if hit and (idTop == nil or r.rank > idTop) then idTop = r.rank end
	end
	if idTop then return idTop, false end
	if nameTop == 0 then return 1, false end -- an unranked line counts as rank 1
	return nil, false
end
T.ScanTop = scanTop

-- A copy of the scan where a ranked spellbook line decides the rank: the
-- spell ids of that ability's ranks are dropped so an id cannot add ranks.
function T.CleanScan(scan, family)
	if type(scan) ~= "table" then return scan end
	local out = { ids = {}, ranks = scan.ranks or {}, count = scan.count, api = scan.api }
	for id, v in pairs(type(scan.ids) == "table" and scan.ids or {}) do out.ids[id] = v end
	local grp = tracker and tracker:GetGroup(family)
	if not grp then return out end
	for _, a in ipairs(grp.abilities) do
		local top, byName = scanTop(scan, a)
		if byName then
			for _, r in ipairs(a.ranks) do
				if r.spellId then out.ids[r.spellId] = nil end
				for _, sid in ipairs(type(r.spellIds) == "table" and r.spellIds or {}) do out.ids[sid] = nil end
			end
		end
	end
	return out
end

-- After a scan: drop known ranks the scan does not support. A pet's own
-- spellbook is the truth (ranks above its highest are removed, and an
-- ability missing from a complete scan is cleared). Without evidence, a rank
-- the pet is too low a level to have is dropped. Returns how many were removed.
function T.Reconcile(key, scan, complete)
	local s = tracker and tracker:Subject(key)
	if not s or type(s.known) ~= "table" then return 0 end
	local grp = tracker:GetGroup(s.group)
	if not grp then return 0 end
	local lvl = tonumber(s.level)
	local dropped = 0
	for _, a in ipairs(grp.abilities) do
		local set = s.known[a.id]
		if type(set) == "table" then
			local top = scan and scanTop(scan, a) or nil
			local levelOf = {}
			for _, r in ipairs(a.ranks) do levelOf[r.rank] = r.level end
			for rank in pairs(set) do
				local drop = false
				if not (top and rank <= top) then
					if top or complete then drop = true
					elseif lvl and type(levelOf[rank]) == "number" and levelOf[rank] > lvl then drop = true end
				end
				if drop then set[rank] = nil; dropped = dropped + 1 end
			end
		end
	end
	return dropped
end

-- One-time per character: ranks saved by older versions are cleared and
-- rebuilt from the pet's spellbook and the stable (v0.5.30).
T.SCHEMA = 2
function T.Migrate()
	if not tracker then return 0 end
	local root = tracker:Root()
	if root.schema == T.SCHEMA then return 0 end
	local n = 0
	for _, s in ipairs(tracker:Subjects()) do tracker:Reset(s.key); n = n + 1 end
	root.schema = T.SCHEMA
	return n
end

function T.ScanActive()
	if not tracker or C.InCombat() or not C.HasPet() then return false end
	local name = C.Str((C.Call(C.Fn("UnitName"), "pet")))
	local family = C.Str((C.Call(C.Fn("UnitCreatureFamily"), "pet")))
	local key = T.SubjectKey(name, family)
	if not key or not tracker:GetGroup(family) then T.active = key; return false end
	local raw = Ranks.ScanPetSpellbook()
	if not raw then return false end
	T.active = key
	local scan = T.CleanScan(raw, family)
	tracker:RecordScan(key, family, scan, C.Num((C.Call(C.Fn("UnitLevel"), "pet"))))
	T.Reconcile(key, scan, false) -- an ability missing from the book is kept (a partial read must not wipe ranks)
	T.lastScan = raw
	local tid, trank = T.TraitIn(scan)
	if tid then
		local s = tracker:Subject(key)
		if s then s.trait, s.traitRank = tid, trank end
	end
	T.Refresh()
	return true
end

-- Stabled pets: their saved ability lists (name + "Rank N").
function T.ScanStable()
	if not tracker or not ns.Stable then return 0 end
	local n = 0
	for _, p in pairs(ns.Stable.Pets()) do
		local key = T.SubjectKey(C.Str(p.name), C.Str(p.family))
		if key and type(p.abilities) == "table" and #p.abilities > 0 and tracker:GetGroup(p.family) then
			local scan = { ids = {}, ranks = {} }
			for _, a in ipairs(p.abilities) do
				local nm = C.Str(a.name)
				if nm then
					local r = C.RankNumber(C.Str(a.rank)) or 0
					local low = nm:lower()
					if (scan.ranks[low] or -1) < r then scan.ranks[low] = r end
				end
				if C.Num(a.spellID) then scan.ids[a.spellID] = true end
			end
			scan = T.CleanScan(scan, p.family)
			tracker:RecordScan(key, p.family, scan, C.Num(p.level))
			T.Reconcile(key, scan, false)
			n = n + 1
		end
	end
	if n > 0 then T.Refresh() end
	return n
end

local pending = false
function T.Request()
	if pending then return end
	pending = true
	C.After(0.5, function()
		pending = false
		ns.OutOfCombat("training:scan", T.ScanActive)
	end)
end

------------------------------------------------------------------------
-- Pets and pages
------------------------------------------------------------------------
-- { key, name, family, level, active } for every pet we know: the stable
-- roster plus every scanned subject. Active pet first.
function T.Pets()
	local out, seen = {}, {}
	local function add(key, name, family, level, active)
		if not key or seen[key] then
			if key and active then for _, e in ipairs(out) do if e.key == key then e.active = true end end end
			return
		end
		seen[key] = true
		out[#out + 1] = { key = key, name = name, family = family, level = level, active = active or nil }
	end
	if ns.Stable then
		for _, e in ipairs(ns.Stable.Sorted()) do
			local p = e.p
			add(T.SubjectKey(C.Str(p.name), C.Str(p.family)), p.name, p.family, C.Num(p.level), p.active or nil)
		end
	end
	if tracker then
		for _, s in ipairs(tracker:Subjects()) do
			local name, family = T.SplitKey(s.key)
			add(s.key, name, family, s.level, s.key == T.active)
		end
	end
	if T.active then for _, e in ipairs(out) do if e.key == T.active then e.active = true end end end
	table.sort(out, function(a, b)
		if (a.active and 1 or 0) ~= (b.active and 1 or 0) then return a.active and true or false end
		return tostring(a.name) < tostring(b.name)
	end)
	return out
end

-- One rank row for display.
function T.Learn(r)
	if r.trainer then return "Pet Trainer" end
	local s = type(r.sources) == "table" and r.sources[1]
	if not s then return T.NO_TEACHER end
	local lv = s.min and (s.max and s.max ~= s.min and (s.min .. "-" .. s.max) or tostring(s.min)) or "?"
	local out = string.format("%s (%s %s, %s)", tostring(s.name), tostring(s.family or "?"), lv, tostring(s.zone or "?"))
	if #r.sources > 1 then out = out .. string.format(" +%d more", #r.sources - 1) end
	return out
end

-- Short teacher text for the table: "Ursius (Bear 56, Winterspring) +3".
function T.LearnShort(r)
	if r.trainer then return "Pet Trainer" end
	local s = type(r.sources) == "table" and r.sources[1]
	if not s then return T.NO_TEACHER end
	local lv = s.min and (s.max and s.max ~= s.min and (s.min .. "-" .. s.max) or tostring(s.min)) or "?"
	local out = string.format("%s (%s %s, %s)", tostring(s.name), tostring(s.family or "?"), lv, tostring(s.zone or "?"))
	if #r.sources > 1 then out = out .. string.format(" +%d", #r.sources - 1) end
	return out
end

function T.CostText(cost, disputed)
	if type(cost) ~= "number" then return "?" end
	return cost .. " TP" .. (disputed and ("  (" .. T.DISPUTED .. ")") or "")
end

-- The Status column: Known (muted green), Next (cyan), Ready (gold), Lv 48 (grey).
T.SHORT_COLOR = { known = { 0.45, 0.72, 0.45 }, ["next"] = { 0.4, 0.9, 1 }, missing = { 1, 0.82, 0.2 }, toolow = { 0.6, 0.6, 0.6 }, unscanned = { 0.6, 0.6, 0.6 } }
function T.ShortStatus(status, level, label)
	if status == "known" then return "Known" end
	if status == "next" then return "Next" end
	if status == "missing" then return "Ready" end
	if status == "toolow" then return "Lv " .. tostring(level or "?") end
	if status == "unscanned" then return "Not scanned" end
	return label
end

function T.RankView(aid, r)
	local seen = T.Seen(aid, r.rank)
	local cost = (seen and seen.cost) or r.cost
	local level = r.level or (seen and seen.level)
	local st = T.STATUS[r.status] or { label = r.label or r.status, color = r.color or { 1, 1, 1 } }
	return {
		rank = r.rank, level = level, cost = cost, costSeen = seen ~= nil, costDisputed = r.costDisputed and not seen or nil,
		status = r.status, label = r.label or st.label, color = r.color or st.color, learn = T.Learn(r), learnShort = T.LearnShort(r),
		short = T.ShortStatus(r.status, level, r.label), shortColor = T.SHORT_COLOR[r.status],
		sources = r.sources, verified = r.verified == true, trainer = r.trainer, notes = r.notes,
	}
end

-- An ability's training point cost on this pet: its highest known rank's
-- cost (a higher rank refunds the lower one). Never a sum of ranks.
function T.AbilityCost(aid, rows)
	local best
	for _, v in ipairs(rows) do if v.status == "known" then best = v end end
	return best and best.cost, best and best.rank, best and best.costDisputed
end

-- Page model for one pet: { key, name, family, level, nodata, summary, abilities = { { ability, rows } } }
function T.Page(key)
	local name, family = T.SplitKey(key)
	local page = { key = key, name = name, family = family, abilities = {} }
	for _, p in ipairs(T.Pets()) do if p.key == key then page.level = p.level; page.active = p.active end end
	if not tracker or not family or not tracker:GetGroup(family) then page.nodata = true; return page end
	local s = tracker:Subject(key)
	page.level = (s and s.level) or page.level
	page.summary = tracker:Summary(key)
	page.scanned = s and s.scanned ~= nil
	for _, a in ipairs(tracker:GetGroup(family).abilities) do
		local rows = {}
		for _, r in ipairs(tracker:GetRanks(key, a.id, family)) do rows[#rows + 1] = T.RankView(a.id, r) end
		local cost, rank, disputed = T.AbilityCost(a.id, rows)
		page.abilities[#page.abilities + 1] = { ability = a, rows = rows, cost = cost, highest = rank, costDisputed = disputed }
	end
	if s and s.trait and T.traits and T.traits[s.trait] then
		local t = T.traits[s.trait]
		local label = t.name
		for _, row in ipairs(t.ranks) do if row.rank == s.traitRank then label = t.name .. " " .. tostring(row.rankLabel or row.rank) end end
		page.trait = label
	end
	return page
end

function T.SummaryLine(page)
	if page.nodata then return "No Beast Training data for this family." end
	if not page.scanned then return T.UNSCANNED .. "." end
	local sm = page.summary
	local nx = sm["next"]
	local s = string.format("%d of %d ranks known", sm.known, sm.total)
	if nx then
		s = s .. string.format(".  Next: %s (Rank %d) at pet level %s", nx.ability.name, nx.rank.rank, tostring(nx.rank.level or "?"))
	end
	return s .. "."
end

-- Plain text for the Settings page.
function T.Text()
	local pets = T.Pets()
	if #pets == 0 then return "No pets yet. Summon your pet once (out of combat) and it is scanned.\n\n" .. ns.SLASH[1] .. " pets opens the window." end
	local lines = {}
	for _, p in ipairs(pets) do
		local page = T.Page(p.key)
		lines[#lines + 1] = string.format("|cff%s%s|r  %s, level %s%s", ns.ThemeHex(), tostring(p.name), tostring(p.family), tostring(page.level or "?"), p.active and "  (active)" or "")
		lines[#lines + 1] = "    " .. T.SummaryLine(page)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "|cff999999Forever data (Lorekeeper, checked against Wowhead Forever and other Forever sources). Ranks marked * are from player reports. An ability's training point cost is its highest rank's: a new rank refunds the old one.|r"
	return table.concat(lines, "\n")
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
-- v0.5.30 layout: a pet picker on the left; on the right a header (name,
-- free training points, one summary line), filter pills (All / To Learn /
-- Ready Now) with a Collapse / Expand all button, and one collapsible bar
-- per ability that says at a glance how far along it is. The scroll bar is
-- placed inside the frame on its own track.
T.W, T.H, T.LIST_W, T.ROW_H = 800, 500, 184, 22
T.CARD_H, T.CARD_GAP, T.CARD_INSET = 38, 3, 3
T.HEAD_H = 26          -- ability header bar
T.GROUP_GAP = 6        -- space above each ability group
T.PILL_H = 22
T.SCROLL_W = 26        -- room kept at the right for the scroll bar
T.SCROLL_TOP = 100     -- scroll area starts this far below the page top
T.INDENT = 22          -- rank rows sit under the ability name
T.COLS = { { "Rank", 26, 56 }, { "Level", 86, 40 }, { "TP", 130, 62 }, { "Status", 194, 76 }, { "Learn from", 276, 276 } }
T.FOOTER_H = 22
T.LEGEND = "|cffff9933*|r player reports. Hover a rank for teachers."
T.FILTERS = { "all", "learn", "ready" }
T.FILTER_LABEL = { all = "All", learn = "To Learn", ready = "Ready Now" }

local SOFT_GREEN = { 0.45, 0.72, 0.45 }
local CYAN = { 0.4, 0.9, 1 }
local GREY = { 0.62, 0.62, 0.62 }

local function contentWidth() return T.W - 20 - T.LIST_W - 10 - T.SCROLL_W end

local function filterMode()
	local f = mdb and mdb.filter
	if f ~= "learn" and f ~= "ready" and f ~= "all" then f = (mdb and mdb.hideKnown) and "learn" or "all" end
	return f
end
function T.Filter() return filterMode() end
function T.SetFilter(f)
	if not mdb or not T.FILTER_LABEL[f] then return end
	mdb.filter = f
	mdb.hideKnown = (f == "learn")
	T.Refresh()
end

-- Which ability sections are open: an explicit choice wins, else a maxed
-- ability starts collapsed.
local function openState()
	if not mdb then return {} end
	if type(mdb.open) ~= "table" then mdb.open = {} end
	return mdb.open
end
local function isOpen(aid, maxed)
	local v = openState()[aid]
	if v ~= nil then return v end
	return not maxed
end
function T.ToggleSection(aid, maxed)
	openState()[aid] = not isOpen(aid, maxed)
	T.Refresh()
end
-- Open or close every ability of the selected pet.
function T.SetAllSections(open)
	local page = win and win.model
	if not page then return end
	local st = openState()
	for _, block in ipairs(page.abilities) do st[block.ability.id] = open and true or false end
	T.Refresh()
end

local function rowTooltip(row)
	local v = row.view
	local tip = _G.GameTooltip
	if not v or not tip then return end
	tip:SetOwner(row, "ANCHOR_RIGHT")
	tip:SetText(row.abilityName .. " (Rank " .. v.rank .. ")", 1, 0.82, 0.2)
	tip:AddLine("Pet level " .. tostring(v.level or "?"), 1, 1, 1)
	if v.cost then tip:AddLine("Training points: " .. T.CostText(v.cost, v.costDisputed) .. (v.costSeen and "  (" .. T.SEEN_TIP .. ")" or ""), 1, 1, 1) end
	tip:AddLine("A higher rank refunds this rank's training points.", 0.7, 0.7, 0.7, true)
	tip:AddLine(v.label, v.color[1], v.color[2], v.color[3])
	if v.trainer then
		tip:AddLine("Learn from: a Pet Trainer, then teach it with Beast Training.", 0.8, 0.8, 0.8, true)
	elseif not (type(v.sources) == "table" and v.sources[1]) then
		tip:AddLine("Learn from: " .. T.NO_TEACHER, 0.8, 0.8, 0.8)
	end
	for _, s in ipairs(type(v.sources) == "table" and v.sources or {}) do
		local lv = s.min and (s.max and s.max ~= s.min and (s.min .. "-" .. s.max) or tostring(s.min)) or "?"
		tip:AddLine(string.format("Tame: %s (%s, level %s, %s)%s", tostring(s.name), tostring(s.family or "?"), lv, tostring(s.zone or "?"),
			s.verified and "" or "  - single source"), 0.8, 0.8, 0.8, true)
	end
	if not v.verified then tip:AddLine(T.UNVERIFIED_TIP, 1, 0.6, 0.25, true) end
	tip:Show()
end

local function makeRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(T.ROW_H)
	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	row.bg:SetColorTexture(1, 1, 1, 0.045)
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	row.cols = {}
	for i, c in ipairs(T.COLS) do
		local fs = UI.Text(row, "small")
		fs:SetPoint("LEFT", row, "LEFT", c[2], 0)
		fs:SetWidth(c[3])
		fs:SetWordWrap(false)
		fs:SetJustifyH("LEFT")
		row.cols[i] = fs
	end
	row.mark = UI.Text(row, "small")
	row.mark:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row:SetScript("OnEnter", rowTooltip)
	row:SetScript("OnLeave", function() if _G.GameTooltip then _G.GameTooltip:Hide() end end)
	return row
end

local PLUS, MINUS = "Interface\\Buttons\\UI-PlusButton-Up", "Interface\\Buttons\\UI-MinusButton-Up"

-- One ability bar (a button): +/- icon, name, progress badge, training points.
local function makeHead(parent)
	local h = CreateFrame("Button", nil, parent)
	h:SetHeight(T.HEAD_H)
	h.bg = h:CreateTexture(nil, "BACKGROUND")
	h.bg:SetAllPoints()
	h.bg:SetColorTexture(0.16, 0.26, 0.10, 0.9)
	h.edge = h:CreateTexture(nil, "BORDER")
	h.edge:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
	h.edge:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
	h.edge:SetWidth(3)
	local hl = h:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.07)
	h.icon = h:CreateTexture(nil, "ARTWORK")
	h.icon:SetSize(14, 14)
	h.icon:SetPoint("LEFT", 7, 0)
	h.icon:SetTexture(MINUS)
	h.text = UI.Text(h, "normal")
	h.text:SetPoint("LEFT", 26, 0)
	h.text:SetWidth(170)
	h.text:SetWordWrap(false)
	h.cost = UI.Text(h, "small")
	h.cost:SetPoint("RIGHT", -8, 0)
	h.cost:SetWidth(64)
	h.cost:SetJustifyH("RIGHT")
	h.cost:SetWordWrap(false)
	h.badge = UI.Text(h, "small")
	h.badge:SetPoint("RIGHT", h.cost, "LEFT", -8, 0)
	h.badge:SetWidth(280)
	h.badge:SetJustifyH("RIGHT")
	h.badge:SetWordWrap(false)
	h:SetScript("OnClick", function(self) if self.aid then T.ToggleSection(self.aid, self.maxed) end end)
	return h
end

local function rule(parent, r, g, b, a)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetColorTexture(r, g, b, a)
	t:SetHeight(1)
	return t
end

-- A flat tab-like button. SetActive paints it as the chosen one.
local function makePill(parent, w, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, T.PILL_H)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.line = b:CreateTexture(nil, "ARTWORK")
	b.line:SetPoint("BOTTOMLEFT", 0, 0)
	b.line:SetPoint("BOTTOMRIGHT", 0, 0)
	b.line:SetHeight(2)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	b.label = UI.Text(b, "small")
	b.label:SetPoint("CENTER", 0, 0)
	b.label:SetWordWrap(false)
	b:SetScript("OnClick", function() if onClick then onClick() end end)
	function b.SetActive(self, on)
		local r, g, bl = UI.Accent()
		self.active = on and true or false
		if on then
			self.bg:SetColorTexture(r * 0.45, g * 0.45, bl * 0.45, 0.95)
			self.line:SetColorTexture(r, g, bl, 1)
			self.label:SetTextColor(1, 1, 1, 1)
		else
			self.bg:SetColorTexture(0.13, 0.13, 0.12, 0.95)
			self.line:SetColorTexture(0.3, 0.3, 0.28, 1)
			self.label:SetTextColor(0.8, 0.8, 0.78, 1)
		end
	end
	return b
end

local function build()
	if win then return win end
	win = UI.Window("Training", "Pet Training", T.W, T.H)
	local body = win.body
	local gr, gg, gb = UI.Gold()
	-- Pet picker (left).
	local list = CreateFrame("Frame", nil, body)
	list:SetPoint("TOPLEFT", 0, 0)
	list:SetPoint("BOTTOMLEFT", 0, T.FOOTER_H)
	list:SetWidth(T.LIST_W)
	win.list, win.petButtons = list, {}
	local vrule = rule(body, gr, gg, gb, 0.35)
	vrule:SetWidth(1); vrule:SetHeight(1)
	vrule:ClearAllPoints()
	vrule:SetPoint("TOPLEFT", body, "TOPLEFT", T.LIST_W + 4, 0)
	vrule:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", T.LIST_W + 4, T.FOOTER_H + 2)
	-- Page (right).
	local page = CreateFrame("Frame", nil, body)
	page:SetPoint("TOPLEFT", T.LIST_W + 10, 0)
	page:SetPoint("BOTTOMRIGHT", 0, T.FOOTER_H)
	win.page = page
	-- Line 1: name (left) and the free training points badge (right).
	win.tpBg = page:CreateTexture(nil, "BACKGROUND")
	win.tpBg:SetColorTexture(gr, gg, gb, 0.16)
	win.tp = UI.Text(page, "normal")
	win.tp:SetPoint("TOPRIGHT", page, "TOPRIGHT", -8, -4)
	win.tp:SetJustifyH("RIGHT")
	win.tp:SetTextColor(gr, gg, gb, 1)
	win.tp:SetWordWrap(false)
	win.tpBg:SetPoint("TOPLEFT", win.tp, "TOPLEFT", -6, 3)
	win.tpBg:SetPoint("BOTTOMRIGHT", win.tp, "BOTTOMRIGHT", 6, -3)
	win.tpBg:Hide()
	win.head = UI.Text(page, "title")
	win.head:SetPoint("TOPLEFT", 2, -1)
	win.head:SetPoint("RIGHT", win.tp, "LEFT", -12, 0)
	win.head:SetWordWrap(false)
	-- Line 2: the summary.
	win.sub = UI.Text(page, "small")
	win.sub:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -26)
	win.sub:SetPoint("RIGHT", page, "RIGHT", -8, 0)
	win.sub:SetWordWrap(false)
	win.sub:SetTextColor(0.88, 0.88, 0.88, 1)
	win.divider = rule(page, gr, gg, gb, 0.6)
	win.divider:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -44)
	win.divider:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -44)
	-- Filter pills and collapse / expand all.
	win.pills = {}
	local x = 0
	for _, f in ipairs(T.FILTERS) do
		local pill = makePill(page, f == "all" and 70 or 104, function() T.SetFilter(f) end)
		pill:SetPoint("TOPLEFT", page, "TOPLEFT", x, -52)
		x = x + (f == "all" and 70 or 104) + 4
		win.pills[f] = pill
	end
	win.collapse = makePill(page, 104, function()
		T.SetAllSections(win.anyOpen == false)
	end)
	win.collapse:SetPoint("TOPRIGHT", page, "TOPRIGHT", -2, -52)
	-- Column heads and a rule under them.
	win.colHeads = {}
	for i, c in ipairs(T.COLS) do
		local fs = UI.Text(page, "small")
		fs:SetPoint("TOPLEFT", page, "TOPLEFT", c[2] + 2, -80)
		fs:SetText(c[1])
		fs:SetTextColor(gr, gg, gb, 1)
		win.colHeads[i] = fs
	end
	win.colRule = rule(page, gr, gg, gb, 0.3)
	win.colRule:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -95)
	win.colRule:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -95)
	-- The list: a clipped scroll frame with its bar on a visible track inside the page.
	local scrollName = ns.NAME .. "TrainingScroll"
	local scroll = CreateFrame("ScrollFrame", scrollName, page, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 0, -T.SCROLL_TOP)
	scroll:SetPoint("BOTTOMRIGHT", -T.SCROLL_W + 2, 3)
	scroll:SetClipsChildren(true)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(contentWidth(), 100)
	scroll:SetScrollChild(content)
	win.track = page:CreateTexture(nil, "BACKGROUND")
	win.track:SetColorTexture(1, 1, 1, 0.07)
	win.track:SetPoint("TOPRIGHT", page, "TOPRIGHT", -3, -T.SCROLL_TOP)
	win.track:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -3, 3)
	win.track:SetWidth(18)
	local bar = scroll.ScrollBar or _G[scrollName .. "ScrollBar"]
	if type(bar) ~= "table" then bar = nil end
	if bar and bar.SetPoint then
		bar:ClearAllPoints()
		bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -4, -T.SCROLL_TOP - 16)
		bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -4, 19)
		if bar.SetWidth then bar:SetWidth(16) end
		if bar.SetAlpha then bar:SetAlpha(1) end
		if bar.Show then bar:Show() end
		local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
		if thumb and thumb.SetVertexColor then thumb:SetVertexColor(1, 1, 1, 1) end
	end
	win.scrollBar = bar
	win.scroll, win.content, win.rows, win.heads = scroll, content, {}, {}
	win.empty = UI.Text(content, "normal")
	win.empty:SetPoint("TOPLEFT", 8, -12)
	win.empty:SetWidth(contentWidth() - 20)
	win.empty:SetTextColor(0.8, 0.8, 0.8, 1)
	win.empty:Hide()
	-- Footer: short legend, the announce switch, divider above.
	win.footerRule = rule(body, gr, gg, gb, 0.35)
	win.footerRule:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, T.FOOTER_H - 2)
	win.footerRule:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, T.FOOTER_H - 2)
	win.announce = UI.Check(body, "Announce new ranks", "Print a chat line when your pet learns a new rank (off by default: Huntsman stays quiet).",
		function(on) if mdb then mdb.announce = on and true or false end end)
	win.announce:SetPoint("BOTTOMRIGHT", -160, -4)
	win.announce:SetSize(16, 16)
	win.legend = UI.Text(body, "small")
	win.legend:SetPoint("BOTTOMLEFT", 2, 2)
	win.legend:SetPoint("RIGHT", win.announce, "LEFT", -10, 0)
	win.legend:SetWordWrap(false)
	win.legend:SetText(T.LEGEND)
	win.legend:SetTextColor(0.75, 0.75, 0.75, 1)
	UI.RestorePosition(win, "CENTER", 0, 40)
	win:SetScript("OnShow", function() T.Refresh() end)
	return win
end

local function petButton(i)
	local b = win.petButtons[i]
	if b then return b end
	b = CreateFrame("Button", nil, win.list)
	local w = T.LIST_W - 2 * T.CARD_INSET - 4
	b:SetSize(w, T.CARD_H)
	b:SetPoint("TOPLEFT", T.CARD_INSET, -(i - 1) * (T.CARD_H + T.CARD_GAP))
	UI.Skin(b, 0.6)
	local r, g, bl = UI.Accent()
	b.sel = b:CreateTexture(nil, "BORDER")
	b.sel:SetPoint("TOPLEFT", 3, -3)
	b.sel:SetPoint("BOTTOMRIGHT", -3, 3)
	b.sel:SetColorTexture(r, g, bl, 0.26)
	b.sel:Hide()
	b.selBar = b:CreateTexture(nil, "ARTWORK")
	b.selBar:SetPoint("TOPLEFT", 3, -4)
	b.selBar:SetPoint("BOTTOMLEFT", 3, 4)
	b.selBar:SetWidth(3)
	b.selBar:SetColorTexture(r, g, bl, 1)
	b.selBar:Hide()
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetPoint("TOPLEFT", 3, -3)
	hl:SetPoint("BOTTOMRIGHT", -3, 3)
	hl:SetColorTexture(1, 1, 1, 0.07)
	b.text = UI.Text(b, "normal")
	b.text:SetPoint("TOPLEFT", 11, -5)
	b.text:SetPoint("RIGHT", b, "RIGHT", -40, 0)
	b.text:SetWordWrap(false)
	b.sub = UI.Text(b, "small")
	b.sub:SetPoint("TOPLEFT", b.text, "BOTTOMLEFT", 0, -2)
	b.sub:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.sub:SetWordWrap(false)
	b.sub:SetTextColor(0.78, 0.78, 0.78, 1)
	-- OUT pill: the pet at your side.
	b.tagBg = b:CreateTexture(nil, "ARTWORK")
	b.tagBg:SetSize(32, 14)
	b.tagBg:SetPoint("TOPRIGHT", -7, -6)
	b.tagBg:SetColorTexture(r, g, bl, 0.95)
	b.tagBg:Hide()
	b.tag = UI.Text(b, "small", "OVERLAY")
	b.tag:SetPoint("CENTER", b.tagBg, "CENTER", 0, 0)
	b.tag:SetText("OUT")
	b.tag:SetTextColor(0.05, 0.1, 0.02, 1)
	b.tag:Hide()
	b:SetScript("OnClick", function(self) T.selected = self.key; T.Refresh() end)
	-- x : remove an old pet from the list (never the pet at your side).
	local x = CreateFrame("Button", nil, b)
	x:SetSize(18, 18)
	x:SetPoint("TOPRIGHT", -5, -5)
	x.bg = x:CreateTexture(nil, "BACKGROUND")
	x.bg:SetAllPoints()
	x.bg:SetColorTexture(0.45, 0.12, 0.10, 0.85)
	x.text = UI.Text(x, "normal")
	x.text:SetPoint("CENTER", 0, 0)
	x.text:SetText("\195\151")
	x.text:SetTextColor(1, 0.85, 0.8, 1)
	x:SetScript("OnClick", function()
		if b.key then T.ForgetPet(b.key) end
	end)
	x:SetScript("OnEnter", function(self)
		self.bg:SetColorTexture(0.8, 0.15, 0.12, 1)
		local tip = _G.GameTooltip
		if not tip then return end
		tip:SetOwner(self, "ANCHOR_RIGHT")
		tip:SetText("Remove from this list", 1, 0.82, 0.2)
		tip:AddLine("If the pet is still yours, it comes back when Huntsman next sees it.", 0.8, 0.8, 0.8, true)
		tip:Show()
	end)
	x:SetScript("OnLeave", function(self)
		self.bg:SetColorTexture(0.45, 0.12, 0.10, 0.85)
		if _G.GameTooltip then _G.GameTooltip:Hide() end
	end)
	b.remove = x
	win.petButtons[i] = b
	return b
end

T.MAX_PETS = 10

-- Summary, line 2: "45 / 77 ranks known  |  Next: Arcane Resistance (Rank 1) at lv 20"
function T.SummaryShort(page)
	if page.nodata then return "No Beast Training data for this family." end
	if not page.scanned then return T.UNSCANNED .. "." end
	local sm = page.summary
	local s = string.format("%d / %d ranks known", sm.known, sm.total)
	local nx = sm["next"]
	if nx then s = s .. string.format("   |   Next: %s (Rank %d) at lv %s", nx.ability.name, nx.rank.rank, tostring(nx.rank.level or "?")) end
	if page.trait then s = s .. "   |   Trait: " .. page.trait end
	return s
end

local function hex(c) return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end

-- An ability's progress, for its bar: counts, maxed flag, next rank and badge text.
function T.BlockInfo(block, petLevel)
	local total, known, highest, maxRank, nextRow = #block.rows, 0, 0, 0, nil
	for _, v in ipairs(block.rows) do
		maxRank = math.max(maxRank, v.rank)
		if v.status == "known" then known = known + 1; highest = math.max(highest, v.rank)
		elseif not nextRow then nextRow = v end
	end
	local info = { total = total, known = known, highest = highest, maxRank = maxRank, nextRow = nextRow, maxed = total > 0 and known == total }
	local scanned = total > 0 and block.rows[1].status ~= "unscanned"
	if not scanned then info.badge = "" ; return info end
	if info.maxed then
		info.badge = hex(SOFT_GREEN) .. "Maxed|r"
	else
		local ready = nextRow and (nextRow.status == "next" or nextRow.status == "missing")
		local parts = {}
		parts[#parts + 1] = known > 0 and string.format("|cffffffffRank %d / %d|r", highest, maxRank) or (hex(GREY) .. "Not learned|r")
		if nextRow then
			local nxt = string.format("Next: R%d at lv %s", nextRow.rank, tostring(nextRow.level or "?"))
			parts[#parts + 1] = (ready and hex(GOLD) or hex(GREY)) .. nxt .. "|r"
		end
		info.badge = table.concat(parts, "   ")
	end
	return info
end

local function passes(mode, v)
	if mode == "all" then return true end
	if v.status == "known" then return false end
	if mode == "learn" then return true end
	-- ready: not known, scanned, and the pet is high enough
	return v.status == "next" or v.status == "missing"
end

function T.Refresh()
	if not win or not win:IsShown() then return end
	local pets = T.Pets()
	local valid = false
	for _, p in ipairs(pets) do if p.key == T.selected then valid = true end end
	if not valid then T.selected = pets[1] and pets[1].key or nil end
	local r, g, b = UI.Accent()
	for i = 1, math.max(#pets, #win.petButtons) do
		local p = pets[i]
		if p and i <= T.MAX_PETS then
			local btn = petButton(i)
			btn.key = p.key
			btn.text:SetText(tostring(p.name))
			local selected = p.key == T.selected
			if selected then btn.text:SetTextColor(1, 1, 1, 1) else btn.text:SetTextColor(0.86, 0.86, 0.84, 1) end
			btn.sel:SetShown(selected)
			btn.selBar:SetShown(selected)
			btn.sub:SetText(string.format("%s%s", tostring(p.family or "?"), p.level and ("  -  level " .. p.level) or ""))
			btn.tag:SetShown(p.active and true or false)
			btn.tagBg:SetShown(p.active and true or false)
			btn.remove:SetShown(not p.active)
			btn:Show()
		elseif win.petButtons[i] then
			win.petButtons[i]:Hide()
		end
	end
	if win.announce then win.announce:SetChecked(mdb and mdb.announce == true) end
	local mode = filterMode()
	for _, f in ipairs(T.FILTERS) do win.pills[f]:SetActive(f == mode) end
	for _, row in ipairs(win.rows) do row:Hide() end
	for _, h in ipairs(win.heads) do h:Hide() end
	win.empty:Hide()
	win.tp:SetText("")
	win.tpBg:Hide()
	if not T.selected then
		win.head:SetText("No pets yet")
		win.sub:SetText("Summon your pet once, out of combat, and Huntsman reads its abilities.")
		win.content:SetHeight(20)
		win.model = nil
		for _, f in ipairs(T.FILTERS) do win.pills[f].label:SetText(T.FILTER_LABEL[f]) end
		win.collapse.label:SetText("Collapse all")
		win.collapse:SetActive(false)
		return
	end
	local page = T.Page(T.selected)
	win.model = page
	win.head:SetText(string.format("%s  |cffcccccc%s, level %s|r%s", tostring(page.name), tostring(page.family), tostring(page.level or "?"),
		page.active and "  " .. hex({ r, g, b }) .. "[OUT]|r" or ""))
	win.sub:SetText(T.SummaryShort(page))
	if page.active then
		local total, used = C.PetTrainingPoints()
		if type(total) == "number" then
			win.tp:SetText(string.format("%d TP free", math.max(total - (used or 0), 0)))
			win.tpBg:Show()
		end
	end
	-- Counts on the pills.
	local nLearn, nReady = 0, 0
	for _, block in ipairs(page.abilities) do
		for _, v in ipairs(block.rows) do
			if passes("learn", v) then nLearn = nLearn + 1 end
			if passes("ready", v) then nReady = nReady + 1 end
		end
	end
	win.counts = { all = nil, learn = nLearn, ready = nReady }
	win.pills.all.label:SetText(T.FILTER_LABEL.all)
	win.pills.learn.label:SetText(string.format("%s (%d)", T.FILTER_LABEL.learn, nLearn))
	win.pills.ready.label:SetText(string.format("%s (%d)", T.FILTER_LABEL.ready, nReady))
	local y, nr, nh = 0, 0, 0
	local w = contentWidth()
	local anyOpen = false
	for _, block in ipairs(page.abilities) do
		local shown = {}
		for _, v in ipairs(block.rows) do
			if passes(mode, v) then shown[#shown + 1] = v end
		end
		if #shown > 0 then
			local a = block.ability
			local info = T.BlockInfo(block, page.level)
			local open = isOpen(a.id, info.maxed)
			if open then anyOpen = true end
			if nh > 0 then y = y + T.GROUP_GAP end
			nh = nh + 1
			local h = win.heads[nh]
			if not h then h = makeHead(win.content); win.heads[nh] = h end
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", 0, -y)
			h:SetWidth(w)
			h.aid, h.maxed, h.open, h.info = a.id, info.maxed, open, info
			h.icon:SetTexture(open and MINUS or PLUS)
			h.text:SetText(a.name .. (a.trainer and "  |cff999999(Pet Trainer)|r" or ""))
			h.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3], 1)
			h.badge:SetText(info.badge)
			h.cost:SetText(block.cost and T.CostText(block.cost, nil) or "")
			h.cost:SetTextColor(0.9, 0.9, 0.9, 1)
			local er, eg, eb = info.maxed and SOFT_GREEN[1] or r, info.maxed and SOFT_GREEN[2] or g, info.maxed and SOFT_GREEN[3] or b
			h.edge:SetColorTexture(er, eg, eb, 1)
			h:Show()
			y = y + T.HEAD_H + 1
			if open then
				local stripe = 0
				for _, v in ipairs(shown) do
					nr = nr + 1
					local row = win.rows[nr]
					if not row then row = makeRow(win.content); win.rows[nr] = row end
					row:ClearAllPoints()
					row:SetPoint("TOPLEFT", 0, -y)
					row:SetWidth(w)
					row.bg:SetShown(stripe % 2 == 1)
					stripe = stripe + 1
					row.view, row.abilityName = v, a.name
					local known = v.status == "known"
					local dim = known and SOFT_GREEN or { 1, 1, 1 }
					row.cols[1]:SetText("Rank " .. v.rank)
					row.cols[1]:SetTextColor(dim[1], dim[2], dim[3], 1)
					row.cols[2]:SetText(v.level and tostring(v.level) or "?")
					row.cols[2]:SetTextColor(0.75, 0.75, 0.75, 1)
					row.cols[3]:SetText(T.CostText(v.cost, v.costDisputed))
					row.cols[3]:SetTextColor(0.75, 0.75, 0.75, 1)
					row.cols[4]:SetText(v.short or v.label)
					local sc = v.shortColor or v.color
					row.cols[4]:SetTextColor(sc[1], sc[2], sc[3], 1)
					row.cols[5]:SetText(v.learnShort or v.learn)
					row.cols[5]:SetTextColor(known and 0.6 or 0.9, known and 0.7 or 0.9, known and 0.6 or 0.9, 1)
					row.mark:SetText(v.verified and "" or "|cffff9933*|r")
					row:Show()
					y = y + T.ROW_H
				end
			end
		end
	end
	win.anyOpen = anyOpen
	win.collapse.label:SetText(anyOpen and "Collapse all" or "Expand all")
	win.collapse:SetActive(false)
	if nh == 0 then
		if not page.scanned or page.nodata then
			win.empty:SetText(page.nodata and "No Beast Training data for this family." or ("This pet has not been scanned yet. " .. T.UNSCANNED .. "."))
		elseif mode == "ready" then
			local nx = page.summary and page.summary["next"]
			win.empty:SetText(nx and string.format("Nothing is ready to learn right now. The next rank is %s (Rank %d) at pet level %s.", nx.ability.name, nx.rank.rank, tostring(nx.rank.level or "?"))
				or "Nothing is ready to learn right now.")
		else
			win.empty:SetText("Every rank is known.")
		end
		win.empty:Show()
		y = 40
	end
	win.content:SetHeight(math.max(20, y))
end

-- /huntsman pets debug: one place to check what the game returned and what
-- Huntsman saved (quiet unless asked).
function T.DebugLines()
	local lines = {}
	if ns.Stable and ns.Stable.DebugLines then
		for _, l in ipairs(ns.Stable.DebugLines()) do lines[#lines + 1] = l end
	end
	if C.HasPet() then
		local book = {}
		for _, sp in ipairs(C.PetSpells()) do book[#book + 1] = string.format("%s %s (%s)", tostring(sp.name), tostring(sp.rank or "no rank"), tostring(sp.spellID)) end
		lines[#lines + 1] = "pet spellbook: " .. (#book > 0 and table.concat(book, ", ") or "(empty)")
	end
	lines[#lines + 1] = "training active key: " .. tostring(T.active)
	if tracker then
		for _, s in ipairs(tracker:Subjects()) do
			local sm = tracker:Summary(s.key)
			lines[#lines + 1] = string.format("  ranks saved: %s  level %s  %s  %d of %d known", s.key, tostring(s.level), s.scanned and "scanned" or "not scanned", sm.known or 0, sm.total or 0)
		end
	end
	return lines
end

function T.Frame() return win end
function T.Open()
	if not ns.isHunter then return false end
	if not ns.IsModuleWanted("training") then
		ns.Print("Pet Training is off. Turn on the Pet training module in " .. ns.SLASH[1] .. " config.")
		return false
	end
	build()
	win:Show()
	T.Refresh()
	return true
end
function T.Close() if win then win:Hide() end end
function T.Toggle()
	if win and win:IsShown() then win:Hide(); return false end
	return T.Open()
end

function T.Tracker() return tracker end

------------------------------------------------------------------------
-- Module
------------------------------------------------------------------------
local function announce(key, ability, rank, first)
	if first or not (mdb and mdb.announce) then return end
	local name = T.SplitKey(key)
	ns.Print(string.format("%s learned %s (Rank %d).", tostring(name), ability.name, rank.rank))
end

function T.Init()
	if tracker or not Ranks then return tracker end
	tracker = Ranks:New(ns.NAME, {
		db = function()
			if not ns.db then return nil end
			if type(ns.db.ranks) ~= "table" then ns.db.ranks = {} end
			return ns.db.ranks
		end,
		charKey = function()
			local realm = C.Str((C.Call(C.Fn("GetNormalizedRealmName")))) or C.Str((C.Call(C.Fn("GetRealmName")))) or "?"
			return realm .. "-" .. (C.Str((C.Call(C.Fn("UnitName"), "player"))) or "?")
		end,
		onLearned = announce,
	})
	tracker:SetData(T.BuildGroups())
	return tracker
end

ns.RegisterModule({
	id = "training", name = "Pet training", default = true,
	desc = "Every Beast Training rank your pets can learn: known, next, missing or too low, the pet level, training point cost and which beasts teach it. Scans out of combat. " .. ns.SLASH[1] .. " pets",
	defaults = { announce = false, hideKnown = false, filter = "all" },
	OnEnable = function()
		mdb = ns.ModuleDB("training")
		T.Init()
		T.Migrate()
		ns.On("UNIT_PET", OWNER, function(_, unit) if unit == "player" then T.Request() end end)
		ns.On("PET_BAR_UPDATE", OWNER, T.Request)
		ns.On("UNIT_LEVEL", OWNER, function(_, unit) if unit == "pet" then T.Request() end end)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, T.Request)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, T.Request)
		ns.On("TRAINER_SHOW", OWNER, function() T.CaptureTrainer() end)
		ns.On("TRAINER_UPDATE", OWNER, function() T.CaptureTrainer() end)
		ns.On(ns.NAME:upper() .. "_STABLE_CHANGED", OWNER, function() ns.OutOfCombat("training:stable", T.ScanStable) end)
		ns.OutOfCombat("training:stable", T.ScanStable)
		ns.On("PET_UI_UPDATE", OWNER, function() T.PruneUnknown() end)
		T.PruneUnknown() -- old SavedVariables: "Unknown" pets go away right after /reload
		T.Request()
	end,
	OnDisable = function() T.Close() end,
})
