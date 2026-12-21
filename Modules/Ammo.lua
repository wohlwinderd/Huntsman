-- Huntsman: Modules/Ammo.lua
-- Ammo count and quiver.
-- * The count comes from your bags (every stack of the equipped ammo item,
--   quivers and ammo pouches included). The ammo slot's own count
--   (GetInventoryItemCount("player", 0)) already counts those same bag
--   stacks, so adding the two doubles the number (the 200-per-stack
--   double-count bug other addons had). Huntsman never adds them; the slot
--   count is only a fallback when the bags cannot be read at all.
-- * Low-ammo warning (v0.5.9): one on-screen notice when the count falls
--   below the low level (default 250), one more below the critical level
--   (default 100) and at 0. Once per crossing: it re-arms when ammo goes back
--   up (above the low level re-arms all). Remembered per character, so a
--   /reload does not repeat it. No chat; sound only if turned on.
-- * Ammo vendors are learned from merchants you open (Forever data, live):
--   name, zone, faction and what they sell. The low-ammo notice names the
--   latest vendor of your faction that sells your ammo (or that type).
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Ammo = {}
ns.Ammo = Ammo

local OWNER = "module:ammo"
Ammo.SLOT = 0             -- INVSLOT_AMMO
Ammo.PROJECTILE = 6       -- item class
Ammo.TYPES = { [2] = "Arrows", [3] = "Bullets" }
Ammo.QUIVER_BITS = { 1, 2 } -- bagType bit 1 quiver, bit 2 ammo pouch

local mdb
local lastCount

local function hasBit(n, bit)
	if type(n) ~= "number" then return false end
	return math.floor(n / bit) % 2 == 1
end

-- count (from bags), slotCount (API, for comparison), itemID, type name
-- v0.5.26: the answer is remembered until a bag, equipment or inventory event
-- bumps ns.bagGen (or 3 seconds pass, as a safety net), and the scan asks for
-- the item id only (no info table per slot) before reading a matching stack.
local cache = { gen = -1, at = -1 }
function Ammo.Count()
	local id = C.InventoryItemID(Ammo.SLOT)
	if not id then return nil end
	local now = C.Now()
	if cache.gen == ns.bagGen and cache.id == id and now - cache.at < 3 then
		return cache.total, cache.slotCount, id, cache.kind, cache.sub
	end
	local t0 = ns.prof.on and ns.ProfNow()
	local total, slots = 0, 0
	for _, bag in ipairs(C.BagIDs()) do
		local n = C.NumSlots(bag)
		slots = slots + n
		for slot = 1, n do
			if C.ContainerItemID(bag, slot) == id then
				local it = C.ContainerItem(bag, slot)
				if it and it.itemID == id then total = total + (it.count or 0) end
			end
		end
	end
	local slotCount = C.InventoryItemCount(Ammo.SLOT)
	if slots == 0 and slotCount then total = slotCount end
	local _, subclassID = C.ItemClass(id)
	local kind = Ammo.TYPES[subclassID] or Ammo.TypeFromWeapon() or "Ammo"
	cache.gen, cache.at, cache.id, cache.total, cache.slotCount, cache.kind, cache.sub = ns.bagGen, now, id, total, slotCount, kind, subclassID
	if t0 then ns.ProfAdd("ammo:scan", t0) end
	return total, slotCount, id, kind, subclassID
end

-- Ammo type from the ranged weapon when the ammo item's info is not loaded:
-- gun (weapon subclass 3) = Bullets, bow (2) / crossbow (18) = Arrows.
Ammo.WEAPON_TYPES = { [3] = "Bullets", [2] = "Arrows", [18] = "Arrows" }
function Ammo.TypeFromWeapon()
	local wid = C.InventoryItemID(18)
	if not wid then return nil end
	local classID, subclassID = C.ItemClass(wid)
	if classID ~= nil and classID ~= 2 then return nil end
	return Ammo.WEAPON_TYPES[subclassID]
end

-- used, size of quivers / ammo pouches (nil when none)
function Ammo.Quiver()
	local used, size = 0, 0
	for _, bag in ipairs(C.BagIDs()) do
		if bag ~= 0 then
			local free, bagType = C.FreeSlots(bag)
			if free and (hasBit(bagType, 1) or hasBit(bagType, 2)) then
				local n = C.NumSlots(bag)
				size = size + n
				used = used + math.max(n - free, 0)
			end
		end
	end
	if size == 0 then return nil end
	return used, size
end

-- Learn ammo sold by the open merchant. Returns how many items were seen.
function Ammo.LearnMerchant()
	local num = C.Call(C.Fn("GetMerchantNumItems"))
	if type(num) ~= "number" then return 0 end
	local items, seen = {}, 0
	for i = 1, math.min(num, 200) do
		local id = C.Call(C.Fn("GetMerchantItemID"), i)
		if type(id) == "number" then
			local name, _, _, _, classID, subclassID = C.ItemInfo(id)
			if classID == Ammo.PROJECTILE and Ammo.TYPES[subclassID] then
				items[id] = { name = type(name) == "string" and name or nil, sub = subclassID }
				seen = seen + 1
			end
		end
	end
	if seen == 0 then return 0 end
	local vendor = C.Call(C.Fn("UnitName"), "npc")
	vendor = type(vendor) == "string" and vendor or "Vendor"
	local zone = C.Zone() or "?"
	ns.db.ammoVendors = type(ns.db.ammoVendors) == "table" and ns.db.ammoVendors or {}
	ns.db.ammoVendors[vendor .. "|" .. zone] = { name = vendor, zone = zone, faction = C.Faction(), at = C.Epoch(), items = items }
	return seen
end

-- Best remembered vendor for this ammo: same faction; sells this item, else
-- this ammo type; newest first.
function Ammo.VendorFor(itemID, subclassID)
	local list = ns.db and ns.db.ammoVendors
	if type(list) ~= "table" then return nil end
	local faction = C.Faction()
	local best, bestScore
	for _, v in pairs(list) do
		if type(v) == "table" and v.faction == faction and type(v.items) == "table" then
			local exact = itemID and v.items[itemID] ~= nil
			local sameType = false
			for _, it in pairs(v.items) do if type(it) == "table" and it.sub == subclassID then sameType = true end end
			if exact or sameType then
				local score = (exact and 1e12 or 0) + (tonumber(v.at) or 0)
				if not bestScore or score > bestScore then best, bestScore = v, score end
			end
		end
	end
	return best
end

function Ammo.VendorText(itemID, subclassID)
	local v = Ammo.VendorFor(itemID, subclassID)
	if not v then return nil end
	return "Buy more: " .. tostring(v.name) .. " in " .. tostring(v.zone) .. "."
end

-- Lines for the pet hub ring tooltip.
function Ammo.TooltipLines()
	local out = {}
	if not C.AmmoNeeded() then return out end
	local n, _, id, kind, sub = Ammo.Count()
	if n then
		local name = C.ItemInfo(id)
		out[#out + 1] = tostring(name or kind or "Ammo") .. ": " .. n
	else
		out[#out + 1] = "No ammo equipped"
	end
	local used, size = Ammo.Quiver()
	if used then out[#out + 1] = "Quiver: " .. used .. " / " .. size .. " slots" end
	local low, crit = Ammo.Levels()
	out[#out + 1] = "Low warning below " .. low .. ", critical below " .. crit
	local vt = n and Ammo.VendorText(id, sub)
	if vt then out[#out + 1] = vt end
	return out
end

-- v0.5.1: no Ammo frame any more. The count is written around the inside
-- of the pet hub's ring; this module keeps the count, the notices and the
-- vendor memory, and tells the hub when the count changes.
function Ammo.Refresh()
	cache.gen = -1 -- a refresh always reads the bags again
	if not mdb or not (ns.modules.ammo and ns.modules.ammo.enabled) then return end
	if not C.AmmoNeeded() then ns.Fire(ns.NAME:upper() .. "_AMMO_CHANGED"); return end
	local n, _, id, kind, sub = Ammo.Count()
	local text
	if not n then
		n, text = 0, "No ammo"
	else
		text = kind .. " " .. n
	end
	Ammo.lastText = text
	ns.Fire(ns.NAME:upper() .. "_AMMO_CHANGED", n, kind)
	Ammo.Warn(n, kind, id, sub)
	lastCount = n
end

-- Bands: 0 ok, 1 low (< low), 2 critical (< critical), 3 out (0).
function Ammo.Levels()
	local low = C.Num(mdb and mdb.low) or 250
	local crit = C.Num(mdb and mdb.critical) or 100
	return low, math.min(crit, low)
end
function Ammo.Band(n)
	local low, crit = Ammo.Levels()
	if not n or n <= 0 then return 3 end
	if n < crit then return 2 end
	if n < low then return 1 end
	return 0
end

-- One notice per crossing into a lower band; going back up re-arms.
function Ammo.Warn(n, kind, id, sub)
	local cdb = ns.chardb
	if not cdb or not mdb then return end
	local band = Ammo.Band(n)
	local warned = tonumber(cdb.ammoWarned) or 0
	if band < warned then cdb.ammoWarned = band; return end -- bought some: re-armed
	if band == warned or band == 0 then return end
	cdb.ammoWarned = band
	Ammo.lastWarn = band
	if mdb.notify == false then return end
	local vt = id and Ammo.VendorText(id, sub)
	local what = string.lower(kind or "ammo")
	local msg
	if band == 3 then msg = "Out of ammo."
	elseif band == 2 then msg = "Ammo critical: " .. n .. " " .. what .. " left."
	else msg = "Low ammo: " .. n .. " " .. what .. " left." end
	UI.Notice("ammo:" .. ({ "low", "critical", "out" })[band], msg .. (vt and (" " .. vt) or ""), { force = true, sound = mdb.sound and "RAID_WARNING" or nil })
end

local pending = false
local function schedule()
	if pending then return end
	pending = true
	C.After(0.4, function() pending = false; Ammo.Refresh() end)
end

ns.RegisterModule({
	id = "ammo", name = "Ammo and quiver", default = true, cityHide = false,
	desc = "Ammo type and count written around the inside of the pet hub's ring (from your bags, no double counting; red below the low level, 250), one on-screen low-ammo warning per crossing (and at 100, critical), and the last ammo vendor you visited. Hover the ring for quiver and vendor.",
	defaults = { low = 250, critical = 100, notify = true, sound = false },
	OnEnable = function()
		mdb = ns.ModuleDB("ammo")
		ns.On("BAG_UPDATE_DELAYED", OWNER, schedule)
		ns.On("UNIT_INVENTORY_CHANGED", OWNER, function(_, unit) if unit == "player" then schedule() end end)
		ns.On("PLAYER_EQUIPMENT_CHANGED", OWNER, schedule)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, schedule)
		ns.On("MERCHANT_SHOW", OWNER, function() Ammo.LearnMerchant() end)
		Ammo.Refresh()
	end,
	OnDisable = function() ns.Fire(ns.NAME:upper() .. "_AMMO_CHANGED") end,
})
