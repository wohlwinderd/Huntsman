-- Huntsman: Modules/Feed.lua
-- One-click Feed Pet. A secure macro button (/cast Feed Pet, /use bag slot)
-- with the best food from your bags that the active pet eats.
-- * Food match: C_PetInfo.CanPetEatItem (what Forever's own bags use).
-- * Ranking: vendor food first (learned from merchants you visit on Forever),
--   then lowest vendor sell price, then the smaller stack.
-- * Skipped: better than common quality, quest items, anything worth more
--   than the "valuable" limit, your keep list. Cooking/crafting reagents
--   (raw meat, fish) are a last resort: used only when nothing else is in
--   the bags (including the reagent bag) and the bank has nothing to suggest.
--   The reagent bag is scanned with the other bags (C.BagIDs): bag clean-up
--   moves uncooked meat there. The secure macro uses "/use bag slot", which
--   works for the reagent bag (bag 5) the same as for any other bag.
-- * Never feeds in combat: a secure state driver clears the button's action
--   the moment combat starts (works under lockdown) and puts it back after.
-- * Remembers your bank (per character). Bags empty -> "grab X from the
--   bank" if the bank has food, else "buy from a vendor". On-screen only,
--   throttled.
local _, ns = ...
local C = ns.Compat
local UI = ns.UI
local Feed = {}
ns.Feed = Feed

local OWNER = "module:feed"
local FEED_PET_SPELL = 6991
Feed.VALUABLE_COPPER = 2500 -- sell price above this (25 silver) is never fed
Feed.COMBAT_SNIPPET = [[
	if newstate == "1" then
		self:SetAttribute("type", nil)
	else
		self:SetAttribute("type", self:GetAttribute("huntsman-type"))
	end
]]

local mdb -- ns.db.modules.feed
local button
local bankOpen = false
local pending = false

------------------------------------------------------------------------
-- Food selection (pure; tests call these directly)
------------------------------------------------------------------------
-- One candidate per bag slot: { bag, slot, itemID, count, name, quality, price, quest, reagent }
function Feed.ScanContainers(ids)
	local out = {}
	for _, bag in ipairs(ids) do
		for slot = 1, C.NumSlots(bag) do
			local it = C.ContainerItem(bag, slot)
			if it then
				local name, quality, price, reagent, classID, subclassID = C.ItemInfo(it.itemID)
				out[#out + 1] = { bag = bag, slot = slot, itemID = it.itemID, count = it.count,
					name = name or it.name, quality = it.quality or quality, price = price,
					quest = C.IsQuestItem(bag, slot), reagent = reagent and true or false,
					cached = name ~= nil, classID = classID, subclassID = subclassID }
			end
		end
	end
	return out
end

-- Why an item is not fed (nil = it may be fed). allowReagent: last-resort
-- pass, where cooking meat may be fed; every other rule still applies.
function Feed.Reject(c, canEat, allowReagent)
	if canEat(c.itemID) ~= true then return "not eaten" end
	if c.quest then return "quest item" end
	if mdb and type(mdb.keep) == "table" and (mdb.keep[c.itemID] or mdb.keep[tostring(c.itemID)]) then return "on keep list" end
	if type(c.quality) == "number" and c.quality > 1 then return "better than common" end
	if type(c.price) == "number" and c.price > Feed.VALUABLE_COPPER then return "valuable" end
	if c.reagent and not allowReagent then return "cooking or crafting reagent" end
	return nil
end

function Feed.IsVendorFood(itemID)
	local v = ns.db and ns.db.vendorFood
	return type(v) == "table" and (v[itemID] ~= nil or v[tostring(itemID)] ~= nil)
end

-- Sorted list of edible candidates, best first.
function Feed.Rank(cands, canEat, allowReagent)
	local ok = {}
	for _, c in ipairs(cands) do
		if not Feed.Reject(c, canEat, allowReagent) then
			c.vendor = Feed.IsVendorFood(c.itemID)
			ok[#ok + 1] = c
		end
	end
	table.sort(ok, function(a, b)
		if a.vendor ~= b.vendor then return a.vendor end
		local pa, pb = tonumber(a.price) or 0, tonumber(b.price) or 0
		if pa ~= pb then return pa < pb end
		if a.count ~= b.count then return a.count < b.count end -- use up small stacks first
		if a.bag ~= b.bag then return a.bag < b.bag end
		return a.slot < b.slot
	end)
	return ok
end

-- Best food in the saved bank snapshot: itemID, count, name.
function Feed.BankFood(canEat)
	local bank = ns.chardb and ns.chardb.bank
	if type(bank) ~= "table" or type(bank.items) ~= "table" then return nil end
	local best
	for id, e in pairs(bank.items) do
		local itemID = tonumber(id)
		if itemID and type(e) == "table" then
			local c = { itemID = itemID, count = tonumber(e.count) or 0, name = e.name, quality = e.quality,
				price = e.price, quest = e.quest, reagent = e.reagent, bag = 0, slot = 0 }
			if c.count > 0 and not Feed.Reject(c, canEat) then
				c.vendor = Feed.IsVendorFood(itemID)
				if not best or (c.vendor and not best.vendor) or (c.vendor == best.vendor and c.count > best.count) then best = c end
			end
		end
	end
	if best then return best.itemID, best.count, best.name end
	return nil
end

-- Snapshot of the character bank: [itemID] = { count, name, quality, price, quest, reagent }.
function Feed.ScanBank()
	local items = {}
	for _, c in ipairs(Feed.ScanContainers(C.BankIDs())) do
		local e = items[c.itemID]
		if e then
			e.count = e.count + c.count
		else
			items[c.itemID] = { count = c.count, name = c.name, quality = c.quality, price = c.price,
				quest = c.quest or nil, reagent = c.reagent or nil }
		end
	end
	ns.Data.Store(items, "bank", "items")
	ns.Data.Store(C.Epoch(), "bank", "scanned")
	return items
end

-- Remember food that merchants sell (Forever data, learned live), account-wide.
function Feed.LearnMerchant()
	local num = C.Call(C.Fn("GetMerchantNumItems"))
	if type(num) ~= "number" then return 0 end
	ns.db.vendorFood = type(ns.db.vendorFood) == "table" and ns.db.vendorFood or {}
	local learned = 0
	for i = 1, math.min(num, 200) do
		local id = C.Call(C.Fn("GetMerchantItemID"), i)
		if type(id) == "number" then
			local name, _, _, _, classID, subclassID = C.ItemInfo(id)
			-- Consumable food & drink (0/5) or trade-goods meat (7/8). Only
			-- what this merchant sells, never a bundled Classic list.
			if (classID == 0 and subclassID == 5) or (classID == 7 and subclassID == 8) or C.CanPetEat(id) then
				if ns.db.vendorFood[id] == nil then learned = learned + 1 end
				ns.db.vendorFood[id] = { name = type(name) == "string" and name or nil }
			end
		end
	end
	return learned
end

local function canEat(id) return C.CanPetEat(id) end
Feed.canEat = canEat

------------------------------------------------------------------------
-- The button
------------------------------------------------------------------------
local function feedSpellName()
	local n = C.SpellNameRank(FEED_PET_SPELL)
	return n or "Feed Pet"
end

local function setVisual()
	if not button then return end
	local inCombat = C.InCombat()
	local usable = button.food and not inCombat
	button.icon:SetDesaturated(not usable)
	button:SetAlpha(usable and 1 or 0.45)
	button.count:SetText(button.food and tostring(button.food.count) or "")
end

-- Every Feed button (the classic one and the pet hub face) gets the same
-- combat driver: the action is cleared the moment combat starts.
function Feed.ArmCombatDriver(b)
	if not b then return end
	if C.InCombat() then
		ns.OutOfCombat("feed:arm:" .. tostring(b), function() Feed.ArmCombatDriver(b) end)
		return
	end
	b:SetAttribute("_onstate-combat", Feed.COMBAT_SNIPPET)
	local driver = C.Fn("RegisterStateDriver")
	if driver then pcall(driver, b, "combat", "[combat] 1; 0") end
end

-- Other secure buttons that feed with the same choice (the pet hub face).
-- Call out of combat.
Feed.targets = {}
function Feed.Attach(b)
	if not b or C.InCombat() then return false end
	for _, t in ipairs(Feed.targets) do if t == b then return true end end
	Feed.ArmCombatDriver(b)
	Feed.targets[#Feed.targets + 1] = b
	if button then Feed.Refresh() end
	return true
end

function Feed.Current() return button and button.food or nil end

local function buildButton()
	if button then return button end
	local tpl = "SecureActionButtonTemplate, SecureHandlerStateTemplate"
	button = CreateFrame("Button", ns.NAME .. "FeedButton", UIParent, tpl)
	button:SetSize(36, 36)
	button:RegisterForClicks("AnyUp", "AnyDown")
	UI.Skin(button, 0.8)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("TOPLEFT", 2, -2); icon:SetPoint("BOTTOMRIGHT", -2, 2)
	icon:SetTexture(132165) -- Ability_Hunter_BeastTraining
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	button.icon = icon
	local count = UI.Text(button, "small")
	count:SetPoint("BOTTOMRIGHT", -2, 2)
	count:SetJustifyH("RIGHT")
	button.count = count
	Feed.ArmCombatDriver(button)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(feedSpellName(), UI.Accent())
		if C.InCombat() then
			GameTooltip:AddLine("Disabled in combat.", 1, 0.4, 0.4)
		elseif self.food then
			GameTooltip:AddLine("Click: feed " .. tostring(self.food.name or ("item " .. self.food.itemID)) .. " (" .. self.food.count .. " in bags)", 1, 1, 1, true)
			if self.food.vendor then GameTooltip:AddLine("Vendor food", 0.7, 0.7, 0.7) end
			if self.food.lastResort then GameTooltip:AddLine("Last resort: cooking meat (no other food in bags or bank).", 1, 0.82, 0.2, true) end
		else
			GameTooltip:AddLine(Feed.Advice() or "No food your pet eats.", 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() GameTooltip:Hide() end)
	UI.RegisterMovable(button, "feed", { label = "Feed", point = "CENTER", x = -120, y = -180, secure = true, hideWith = "feed",
		disabled = function() return not ns.ClassicPetFrames() end })
	return button
end

-- What to tell the player when the bags have nothing.
function Feed.Advice()
	local id, count, name = Feed.BankFood(canEat)
	if id then
		return string.format("No food for your pet in your bags. Grab %s x%d from the bank.", name or ("item " .. id), count)
	end
	local diet = C.PetFoodTypes()
	local eats = #diet > 0 and (" It eats: " .. table.concat(diet, ", ") .. ".") or ""
	return "No food for your pet in your bags or bank. Buy some from a vendor." .. eats
end

-- The food the button uses: normal food from the bags; else, if the bank
-- has nothing to suggest, cooking meat from the bags as a last resort.
function Feed.Choose()
	local cands = Feed.ScanContainers(C.BagIDs())
	local best = Feed.Rank(cands, canEat)[1]
	if best then return best end
	if Feed.BankFood(canEat) then return nil end
	best = Feed.Rank(cands, canEat, true)[1]
	if best then best.lastResort = true end
	return best
end

-- Can we trust a "no food" result right now? false + reason when the game
-- has not finished loading: no pet diet yet, bag item info not cached, or
-- CanPetEatItem unable to answer. Then no notice is shown; we retry.
function Feed.Ready(cands)
	if C.Fn("C_PetInfo", "GetPetFoodTypes") and #C.PetFoodTypes() == 0 then return false, "pet diet not loaded yet" end
	for _, c in ipairs(cands or Feed.ScanContainers(C.BagIDs())) do
		if not c.cached then return false, "item info not loaded yet for item " .. tostring(c.itemID) end
		if canEat(c.itemID) == nil then return false, "the game could not say whether your pet eats item " .. tostring(c.itemID) end
	end
	return true
end

-- A "no food" result must hold this long (and survive a fresh re-check)
-- before the notice shows, so a summon, login or zone change can't trigger it.
Feed.CONFIRM_SECONDS = 3
Feed.noFoodSince = nil
local retries = 0

-- Should the "no food" notice show now? Uses the same result as the button.
function Feed.ShouldWarn(best, cands, t)
	t = t or C.Now()
	if best or (button and button.food) then Feed.noFoodSince = nil; return false, "the Feed button has food" end
	local ready, why = Feed.Ready(cands)
	if not ready then Feed.noFoodSince = nil; return false, why end
	if not Feed.noFoodSince then Feed.noFoodSince = t; return false, "checking again in " .. Feed.CONFIRM_SECONDS .. " s" end
	if t - Feed.noFoodSince < Feed.CONFIRM_SECONDS then return false, "checking again" end
	return true
end

-- /huntsman feed why: one line per bag item with what Huntsman decided.
function Feed.Explain()
	local out = {}
	local diet = C.PetFoodTypes()
	out[#out + 1] = "pet: " .. tostring(C.HasPet() and (C.Call(C.Fn("UnitName"), "pet") or "yes") or "none") ..
		", diet: " .. (#diet > 0 and table.concat(diet, ", ") or "(not loaded)") ..
		", CanPetEatItem: " .. (C.Fn("C_PetInfo", "CanPetEatItem") and "yes" or "missing")
	local cands = Feed.ScanContainers(C.BagIDs())
	local best = C.HasPet() and Feed.Choose() or nil
	out[#out + 1] = "button: " .. (best and (tostring(best.name or best.itemID) .. " (bag " .. best.bag .. " slot " .. best.slot .. ")" .. (best.lastResort and ", last resort" or "")) or "no food") ..
		(button and button.food and button.food ~= best and (" (button now: " .. tostring(button.food.name or button.food.itemID) .. ")") or "")
	local ready, why = Feed.Ready(cands)
	out[#out + 1] = "ready to warn: " .. tostring(ready) .. (why and (" (" .. why .. ")") or "") .. (Feed.lastWhy and (", last check: " .. Feed.lastWhy) or "")
	for _, c in ipairs(cands) do
		local eat = canEat(c.itemID)
		local reason = Feed.Reject(c, canEat)
		local verdict
		if best and best.bag == c.bag and best.slot == c.slot then verdict = "USED"
		elseif reason == nil then verdict = "ok"
		elseif reason == "cooking or crafting reagent" and not Feed.Reject(c, canEat, true) then verdict = "last resort only"
		else verdict = "skipped: " .. reason end
		if eat ~= false or reason ~= "not eaten" or c.classID == 0 or c.classID == 7 then
			out[#out + 1] = string.format("  %d:%d item %s %s x%d | eats=%s q=%s price=%s quest=%s reagent=%s class=%s/%s cached=%s | %s",
				c.bag, c.slot, tostring(c.itemID), tostring(c.name or "?"), c.count or 0, tostring(eat), tostring(c.quality), tostring(c.price),
				tostring(c.quest), tostring(c.reagent), tostring(c.classID), tostring(c.subclassID), tostring(c.cached), verdict)
		end
	end
	return out
end

-- Picks food and sets the secure attributes. Out of combat only.
function Feed.Refresh()
	pending = false
	if not button then return end
	if C.InCombat() then pending = true; setVisual(); return end
	local hasPet = C.HasPet()
	local best
	if hasPet then best = Feed.Choose() end
	button.food = best
	ns.OutOfCombat("feed:attr", function()
		local all = { button }
		for _, t in ipairs(Feed.targets) do all[#all + 1] = t end
		for _, b in ipairs(all) do
			if best then
				b:SetAttribute("macrotext", "/cast " .. feedSpellName() .. "\n/use " .. best.bag .. " " .. best.slot)
				b:SetAttribute("huntsman-type", "macro")
				b:SetAttribute("type", "macro")
			else
				b:SetAttribute("huntsman-type", nil)
				b:SetAttribute("type", nil)
				b:SetAttribute("macrotext", nil)
			end
		end
	end)
	ns.Fire(ns.NAME:upper() .. "_FEED_CHANGED", best)
	UI.SetWanted(button, hasPet and ns.ClassicPetFrames())
	setVisual()
	if hasPet and best and best.lastResort and mdb.notify ~= false then
		UI.Notice("feed:lastresort", "Only cooking meat left for your pet. The Feed button will use " .. tostring(best.name or ("item " .. best.itemID)) .. ".", { throttle = tonumber(mdb.throttle) or 600 })
	end
	if not hasPet then Feed.noFoodSince = nil; return end
	if best then
		Feed.noFoodSince = nil; retries = 0
		UI.DismissNotice("feed:nofood") -- a stale "no food" line goes away as soon as food is found
		return
	end
	local warn, why = Feed.ShouldWarn(best, nil)
	Feed.lastWhy = why
	if warn then
		retries = 0
		if mdb.notify ~= false then
			UI.Notice("feed:nofood", Feed.Advice(), { throttle = tonumber(mdb.throttle) or 600, sound = mdb.sound and "RAID_WARNING" or nil })
		end
	elseif retries < 10 then
		-- Not sure yet (still loading, or waiting to confirm): look again shortly.
		retries = retries + 1
		C.After(Feed.CONFIRM_SECONDS, function() if not C.InCombat() then Feed.Refresh() end end)
	end
end

local function schedule(delay)
	if pending then return end
	pending = true
	C.After(type(delay) == "number" and delay or 0.3, function() if pending then Feed.Refresh() end end)
end

------------------------------------------------------------------------
-- Module
------------------------------------------------------------------------
ns.RegisterModule({
	id = "feed", name = "Feed button", default = true, cityHide = false, cityLabel = "Feed button",
	desc = "One-click Feed Pet with food your pet eats, cheap vendor food first; cooking meat only as a last resort. Disabled in combat. Remembers your bank and says when to grab food from it before suggesting a vendor.",
	defaults = { notify = true, sound = false, throttle = 600, keep = {} },
	OnEnable = function(m)
		mdb = ns.ModuleDB("feed")
		-- Building a secure Feed button (CreateFrame + RegisterStateDriver +
		-- SetAttribute) is not allowed in combat, including a login that
		-- lands in combat. Wait, then continue.
		if not button and C.InCombat() then
			ns.OutOfCombat("feed:enable", function() if m.enabled then m.OnEnable(m) end end)
			return
		end
		if not button then buildButton() end
		ns.On("UNIT_PET", OWNER, function(_, unit)
			if unit == "player" then Feed.noFoodSince = nil; retries = 0; schedule() end
		end)
		ns.On("BAG_UPDATE_DELAYED", OWNER, function()
			schedule(1) -- Auto Shot spends ammo and fires this every shot: look at most once a second
			if bankOpen then Feed.ScanBank() end
		end)
		-- v0.5.26: BAG_UPDATE (one per bag, several per loot) is not needed;
		-- BAG_UPDATE_DELAYED comes once after all of them, reagent bag included.
		ns.On("PET_UI_UPDATE", OWNER, schedule)
		ns.On("GET_ITEM_INFO_RECEIVED", OWNER, function() if not (button and button.food) then schedule() end end)
		ns.On("PLAYER_ENTERING_WORLD", OWNER, schedule)
		ns.On("PLAYER_REGEN_DISABLED", OWNER, function() setVisual() end)
		ns.On("PLAYER_REGEN_ENABLED", OWNER, function() Feed.Refresh() end)
		ns.On("BANKFRAME_OPENED", OWNER, function() bankOpen = true; Feed.ScanBank(); schedule() end)
		ns.On("BANKFRAME_CLOSED", OWNER, function() bankOpen = false end)
		ns.On("PLAYERBANKSLOTS_CHANGED", OWNER, function() if bankOpen then Feed.ScanBank() end end)
		ns.On("MERCHANT_SHOW", OWNER, function() Feed.LearnMerchant(); schedule() end)
		Feed.Refresh()
	end,
	OnDisable = function()
		if button then
			UI.SetWanted(button, false)
			ns.OutOfCombat("feed:attr", function()
				button:SetAttribute("huntsman-type", nil)
				button:SetAttribute("type", nil)
			end)
		end
	end,
})

function Feed.Button() return button end
