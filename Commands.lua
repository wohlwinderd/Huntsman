-- Huntsman: Commands.lua
-- One table of slash commands, used by the slash handler, /huntsman help and
-- the Commands options page, so the list cannot drift out of date.
local _, ns = ...
local Cmd = {}
ns.Commands = Cmd

Cmd.GROUPS = { "Window", "Frames", "Settings", "Pet", "Combat", "Modules", "Info" }

local function onOff(arg, current)
	arg = (arg or ""):lower()
	if arg == "on" then return true elseif arg == "off" then return false end
	return not current
end

local function toggleSetting(key, label, arg)
	local v = onOff(arg, ns.db[key] ~= false)
	ns.Data.Set(key, v)
	ns.Print(label .. ": " .. (v and "on" or "off"))
	return v
end

local S = ns.SLASH[1]

Cmd.list = {
	{ id = "", group = "Window", usage = S, desc = "Open or close the Huntsman window.",
		run = function() ns.UI.ToggleMain() end },
	{ id = "show", group = "Window", usage = S .. " show", desc = "Open the Huntsman window.",
		run = function() ns.UI.SetMainShown(true) end },
	{ id = "hide", group = "Window", usage = S .. " hide", desc = "Close the Huntsman window.",
		run = function() ns.UI.SetMainShown(false) end },
	{ id = "config", aliases = { "options" }, group = "Window", usage = S .. " config", desc = "Open the options (Esc > Options > AddOns > Huntsman).",
		run = function() ns.Options.Open() end },
	{ id = "pets", aliases = { "training", "train" }, group = "Window", usage = S .. " pets [debug]", desc = "Open Pet Training: every ability rank each of your pets knows, the next one to learn, its training point cost and which beasts teach it. \"pets debug\" prints what the stable and pet spellbook returned and what is saved.",
		run = function(arg)
			local word = tostring(arg or ""):lower():match("^%s*(%S*)")
			if word == "debug" then
				if not ns.Training then ns.Print("Pet Training is not loaded."); return end
				for _, line in ipairs(ns.Training.DebugLines()) do ns.Print(line) end
				return
			end
			if ns.Training then ns.Training.Toggle() end
		end },
	{ id = "stable", group = "Window", usage = S .. " stable", desc = "Open the pet hub's Stable flyout: a portrait per pet, hover one for everything Huntsman knows about it.",
		run = function() if ns.Stable then ns.Stable.Toggle() end end },
	{ id = "minimap", group = "Window", usage = S .. " minimap [on|off]", desc = "Show or hide the minimap button (on by default).",
		run = function(arg)
			toggleSetting("minimapButton", "Minimap button", arg)
			ns.MinimapButton.Refresh()
		end },

	{ id = "lock", group = "Frames", usage = S .. " lock", desc = "Lock Huntsman frames in place (the default).",
		run = function() ns.UI.SetLocked(true); ns.Print("frames locked.") end },
	{ id = "unlock", group = "Frames", usage = S .. " unlock", desc = "Unlock frames: a green box appears on each one so you can drag it.",
		run = function() ns.UI.SetLocked(false); ns.Print("frames unlocked. Drag the green boxes, then " .. S .. " lock.") end },
	{ id = "reset", group = "Frames", usage = S .. " reset", desc = "Put every Huntsman frame back in its default place and size.",
		run = function() ns.UI.ResetAll(); ns.Print("frame positions and scale reset.") end },
	{ id = "scale", group = "Frames", usage = S .. " scale <0.5-2>", desc = "Scale of all Huntsman frames.",
		run = function(arg)
			local n = tonumber(arg)
			if not n then ns.Print("usage: " .. S .. " scale <0.5-2>  (now " .. tostring(ns.db.scale) .. ")"); return end
			ns.UI.SetGlobalScale(n)
			ns.Print("scale: " .. tostring(ns.db.scale))
		end },

	{ id = "sound", group = "Settings", usage = S .. " sound [on|off]", desc = "Turn every Huntsman sound on or off (on by default).",
		run = function(arg) toggleSetting("sound", "Sounds", arg) end },
	{ id = "quiet", group = "Settings", usage = S .. " quiet [on|off]", desc = "Quiet mode: no chat messages unless you type a command (on by default).",
		run = function(arg) toggleSetting("quiet", "Quiet mode", arg) end },
	{ id = "clutter", group = "Settings", usage = S .. " clutter [on|off]", desc = "Hide combat widgets (Auto Shot, range, hawks) in cities and inns (on by default). Never hides anything in dungeons, raids or battlegrounds.",
		run = function(arg) toggleSetting("hideClutter", "Hide combat widgets in cities", arg); ns.UI.RefreshContext() end },
	{ id = "hide", group = "Settings", usage = S .. " hide <module id> [on|off]", desc = "Choose per module whether its frame hides in cities (needs Hide clutter on). On for Auto Shot, range and hawks; off for pet bar, Feed and ammo.",
		run = function(arg)
			local id, v = (arg or ""):match("^(%S+)%s*(%S*)")
			local m = id and ns.modules[id:lower()]
			if not m or m.planned then ns.Print("usage: " .. S .. " hide <module id> [on|off]. " .. S .. " modules lists the ids."); return end
			local on = onOff(v, ns.HidesInCities(m.id))
			ns.SetHidesInCities(m.id, on)
			ns.Print(m.name .. ": " .. (on and "hides in cities" or "shows in cities"))
		end },

	{ id = "feed", group = "Pet", usage = S .. " feed [why|keep|unkeep <item ID>|sound on|off]", desc = "Show what the Feed button would use and why other bag items are skipped (why: every food item with its ID and the reason); keep an item from ever being fed; Feed notice sound.",
		run = function(arg) Cmd.Feed(arg) end },
	{ id = "bank", group = "Pet", usage = S .. " bank", desc = "List the pet food in your saved bank snapshot and when it was taken.",
		run = function() Cmd.Bank() end },

	{ id = "autoshot", group = "Combat", usage = S .. " autoshot clip [on|off]", desc = "Show or hide the clip-cost line under the Auto Shot bar (on by default).",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			local mdb = ns.ModuleDB("autoshot")
			if (sub or ""):lower() ~= "clip" then ns.Print("usage: " .. S .. " autoshot clip [on|off]"); return end
			mdb.showClip = onOff(v, mdb.showClip ~= false)
			ns.Print("Auto Shot clip cost: " .. (mdb.showClip and "shown" or "hidden"))
		end },
	{ id = "hawks", group = "Combat", usage = S .. " hawks sound [on|off] | warn <seconds>", desc = "Sound when a hawk has a few seconds left (off by default), and how many seconds (default 3).",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			sub = (sub or ""):lower()
			local mdb = ns.ModuleDB("hawks")
			if sub == "sound" then
				mdb.sound = onOff(v, mdb.sound == true)
				ns.Print("Hawk sound: " .. (mdb.sound and ("on, at " .. tostring(mdb.warnAt or 3) .. " s left") or "off"))
			elseif sub == "warn" and tonumber(v) then
				mdb.warnAt = math.max(1, math.min(17, math.floor(tonumber(v))))
				ns.Print("Hawk sound at " .. mdb.warnAt .. " s left" .. (mdb.sound and "" or " (sound is off: " .. S .. " hawks sound on)"))
			else
				ns.Print("usage: " .. S .. " hawks sound [on|off]  or  " .. S .. " hawks warn <seconds>")
			end
		end },
	{ id = "hub", group = "Pet", usage = S .. " hub classic [on|off] | flyout auto|left|right|up|down | reset | ammorotate [on|off] | scale <0.5-2>", desc = "Pet hub: classic pet bar, which way flyouts open (auto = outward from each button's place on the ring), reset button positions, ammo letter rotation, and the hub's size. Unlock frames to drag the buttons around the ring (out of combat).",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			sub = (sub or ""):lower(); v = (v or ""):lower()
			local mdb = ns.ModuleDB("hub")
			if sub == "classic" then
				ns.Data.Set("classicPet", onOff(v, ns.db.classicPet == true))
				ns.RefreshPetLayout()
				ns.Print("Classic pet bar and Feed button: " .. (ns.db.classicPet and "on" or "off"))
			elseif sub == "flyout" and ({ auto = 1, left = 1, right = 1, up = 1, down = 1 })[v] then
				mdb.flyout = v
				if ns.PetHub then ns.PetHub.Rebuild() end
				ns.Print("Flyouts open: " .. v .. (ns.Compat.InCombat() and " (after combat)" or ""))
			elseif sub == "reset" then
				local ok = ns.PetHub and ns.PetHub.ResetAngles and ns.PetHub.ResetAngles()
				ns.Print(ok and "Hub buttons reset to the default layout" or (ns.Compat.InCombat() and "Wait until you leave combat" or "Could not reset hub buttons"))
			elseif sub == "ammorotate" then
				mdb.ammoRotate = onOff(v, mdb.ammoRotate ~= false)
				if ns.PetHub then ns.PetHub.DrawAmmo() end
				local can = ns.PetHub and ns.PetHub.CanRotate()
				ns.Print("Ammo glyphs " .. ((mdb.ammoRotate and can) and "follow the arc" or "upright") .. (can and "" or " (this client cannot rotate text)"))
			elseif sub == "scale" and tonumber(v) then
				local sc = ns.PetHub and ns.PetHub.SetScale(v)
				ns.Print("Pet hub scale: " .. tostring(sc))
			else
				ns.Print("usage: " .. S .. " hub classic [on|off] | flyout auto|left|right|up|down | reset | ammorotate [on|off] | scale <0.5-2>")
			end
		end },
	{ id = "speed", group = "Pet", usage = S .. " speed", desc = "Print the movement-speed ring reading: currentSpeed, runSpeed, the race cap, the percent, the fill fraction (empty at 100%, full at the cap), Plainsrunning stacks when readable, and whether Plainsrunning is detected.",
		run = function()
			ns.Print(ns.Speed and ns.Speed.Debug() or "Speed ring not loaded")
		end },
	{ id = "growl", group = "Pet", usage = S .. " growl [solo on|off]", desc = "Auto Growl: Growl autocast off in a party/raid instance, or when the group has an assigned tank; on in open-world groups with no tank. Solo turns it back on (solo on, the default) or leaves it alone (solo off). Shows the current state.",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			sub = (sub or ""):lower(); v = (v or ""):lower()
			local mdb = ns.ModuleDB("growl")
			if sub == "solo" then
				mdb.solo = onOff(v, mdb.solo ~= false)
				if ns.Growl then ns.Growl.Apply() end
				if ns.PetHub then ns.PetHub.UpdateFaceAction() end
				ns.Print("Auto Growl, solo: " .. (mdb.solo and "turn Growl autocast back on" or "leave it alone"))
			elseif sub == "" then
				ns.Print(ns.Growl and ns.Growl.Debug() or "Auto Growl not loaded")
			else
				ns.Print("usage: " .. S .. " growl [solo on|off]")
			end
		end },
	{ id = "aspects", group = "Combat", usage = S .. " aspects ooc|tracking|notice|sound [on|off]", desc = "Aspect reminders: also out of combat (ooc, off by default), tracking reminder (on), on-screen notice (on), sound (off). Turn the module on with " .. S .. " module aspects on.",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			sub = (sub or ""):lower()
			local mdb = ns.ModuleDB("aspects")
			local keys = { ooc = "outOfCombat", tracking = "tracking", notice = "notify", sound = "sound" }
			local k = keys[sub]
			if not k then ns.Print("usage: " .. S .. " aspects ooc|tracking|notice|sound [on|off]"); return end
			mdb[k] = onOff(v, mdb[k] ~= false and mdb[k] ~= nil)
			ns.Print("Aspects " .. sub .. ": " .. (mdb[k] and "on" or "off"))
			if ns.Aspects then ns.Aspects.Refresh() end
		end },
	{ id = "tranq", group = "Combat", usage = S .. " tranq notice|sound [on|off]", desc = "Tranquilizing Shot alert: on-screen notice (on) and sound (off). Turn the module on with " .. S .. " module tranq on.",
		run = function(arg)
			local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
			sub = (sub or ""):lower()
			local mdb = ns.ModuleDB("tranq")
			local k = ({ notice = "notify", sound = "sound" })[sub]
			if not k then ns.Print("usage: " .. S .. " tranq notice|sound [on|off]"); return end
			mdb[k] = onOff(v, mdb[k] ~= false and mdb[k] ~= nil)
			ns.Print("Tranq " .. sub .. ": " .. (mdb[k] and "on" or "off"))
		end },
	{ id = "threat", group = "Combat", usage = S .. " threat [on|off] | pet|group|alert|hints [on|off] | warn <50-99> | rows <1-8> | debug", desc = "Threat window for your target: you, your pet and your group, highest threat first, top bar red, the rest in class colour. alert = on-screen notice as you near aggro (off), hints = Feign Death / Disengage ready reminder while in a group (off), warn = percent where the optional alert fires (80), rows = most bars shown (5). Against bosses the game hides the percent, so it shows OK / High / Aggro.",
		run = function(arg) Cmd.Threat(arg) end },
	{ id = "cpu", group = "Help", usage = S .. " cpu [on|off|reset]", desc = "How much time Huntsman is using. Shows the game's own per-frame timer for the whole addon, and (after " .. S .. " cpu on) Huntsman's own timer for each part. Quiet unless you ask: nothing is measured while it is off.",
		run = function(arg) Cmd.Cpu(arg) end },
	{ id = "ammo", group = "Combat", usage = S .. " ammo [low|critical <count>]", desc = "Ammo count (bags and the game's slot count side by side), quiver, and the remembered ammo vendor; set the low level (red count and one warning, default 250) and the critical level (one more warning, default 100).",
		run = function(arg) Cmd.Ammo(arg) end },

	{ id = "modules", group = "Modules", usage = S .. " modules", desc = "List modules and whether each is on.",
		run = function()
			for _, id in ipairs(ns.moduleOrder) do
				local m = ns.modules[id]
				local state = m.planned and "coming soon" or (m.enabled and "on" or "off")
				ns.Print("  " .. id .. " - " .. m.name .. ": " .. state, true)
			end
		end },
	{ id = "module", group = "Modules", usage = S .. " module <id> [on|off]", desc = "Turn one module on or off.",
		run = function(arg)
			local id, v = (arg or ""):match("^(%S+)%s*(%S*)")
			local m = id and ns.modules[id:lower()]
			if not m then ns.Print("unknown module. " .. S .. " modules lists them."); return end
			if m.planned then ns.Print(m.name .. " is coming in a later version."); return end
			local on = onOff(v, ns.IsModuleWanted(m.id))
			ns.SetModuleEnabled(m.id, on)
			ns.Print(m.name .. ": " .. (on and "on" or "off"))
		end },

	{ id = "help", aliases = { "?" }, group = "Info", usage = S .. " help", desc = "Print this command list in chat.",
		run = function() Cmd.PrintHelp() end },
	{ id = "commands", group = "Info", usage = S .. " commands", desc = "Open this list in the options.",
		run = function() ns.Options.Open("commands") end },
	{ id = "tutorial", aliases = { "tour" }, group = "Info", usage = S .. " tutorial [reset]", desc = "Replay the guided tour of everything Huntsman does. reset: show it again by itself on your next login.",
		run = function(arg)
			if (arg or ""):lower():match("^%s*reset") then
				if ns.Tour then ns.Tour.Reset() end
				ns.Print("tutorial reset: it shows again on your next login.")
			elseif ns.Tour then
				ns.Tour.Replay()
			end
		end },
	{ id = "changelog", group = "Info", usage = S .. " changelog", desc = "Open the changelog.",
		run = function() ns.Options.Open("changelog") end },
	{ id = "version", group = "Info", usage = S .. " version", desc = "Print the Huntsman version.",
		run = function() ns.Print("v" .. ns.VERSION) end },
	{ id = "debug", group = "Info", usage = S .. " debug [on|off]", desc = "Print which game APIs this client has, and turn debug messages on or off.",
		run = function(arg)
			-- Version first, so a stale install (old files still loaded) shows at once.
			local build = select(2, ns.Compat.Call(ns.Compat.Fn("GetBuildInfo")))
			ns.Print(ns.NAME .. " v" .. ns.VERSION .. " debug (client build " .. tostring(build or "?") .. ")", true)
			ns.Print("APIs: " .. table.concat(ns.Compat.ProbeReport(), ", "), true)
			ns.Print("queued for after combat: " .. ns.QueueSize(), true)
			for _, line in ipairs(Cmd.DebugValues()) do ns.Print(line, true) end
			-- Only "/huntsman debug on|off" changes debug messages; plain "debug" just reports.
			local a = (arg or ""):lower()
			if a == "on" or a == "off" then
				toggleSetting("debug", "Debug messages", a)
			else
				ns.Print("Debug messages: " .. (ns.db.debug and "on" or "off") .. " (" .. S .. " debug on|off)", true)
			end
		end },
}

function Cmd.Feed(arg)
	local F = ns.Feed
	local sub, rest = (arg or ""):match("^(%S*)%s*(.-)$")
	sub = (sub or ""):lower()
	local mdb = ns.ModuleDB("feed")
	if sub == "keep" or sub == "unkeep" then
		local id = tonumber((rest or ""):match("item:(%d+)") or rest)
		if not id then ns.Print("usage: " .. S .. " feed " .. sub .. " <item ID>"); return end
		mdb.keep = type(mdb.keep) == "table" and mdb.keep or {}
		mdb.keep[id] = (sub == "keep") or nil
		mdb.keep[tostring(id)] = nil
		ns.Print("item " .. id .. (sub == "keep" and " will never be fed." or " can be fed again."))
		if F and F.Refresh then F.Refresh() end
		return
	end
	if sub == "sound" then
		mdb.sound = onOff(rest, mdb.sound == true)
		ns.Print("Feed notice sound: " .. (mdb.sound and "on" or "off"))
		return
	end
	if not F then return end
	if sub == "why" then
		local lines = F.Explain()
		ns.Print("Feed check (copy this into a bug report):")
		for _, l in ipairs(lines) do ns.Print(l, true) end
		return
	end
	if not ns.Compat.HasPet() then ns.Print("no pet out."); return end
	local cands = F.ScanContainers(ns.Compat.BagIDs())
	local best = F.Choose()
	if best then
		ns.Print("Feed button uses: " .. tostring(best.name or best.itemID) .. " (bag " .. best.bag .. " slot " .. best.slot .. ")" .. (best.lastResort and ", cooking meat as a last resort" or ""))
	else
		ns.Print(F.Advice())
	end
	for _, c in ipairs(cands) do
		local why = F.Reject(c, F.canEat)
		if why == "cooking or crafting reagent" then why = why .. " (only used as a last resort)" end
		if why and why ~= "not eaten" and not (best and best.lastResort and best.itemID == c.itemID) then ns.Print("  skipped " .. tostring(c.name or c.itemID) .. ": " .. why, true) end
	end
end

-- v0.5.26: /huntsman cpu. Times are milliseconds. A 60 fps frame is 16.7 ms,
-- so 1 ms per frame is about 6% of one frame's budget.
function Cmd.Cpu(arg)
	local sub = (arg or ""):match("^(%S*)"):lower()
	if sub == "on" then
		if ns.ProfSet(true) then ns.Print("cpu: timing each part of Huntsman. Play a pull, then " .. S .. " cpu. " .. S .. " cpu off stops it.")
		else ns.Print("cpu: this client has no debugprofilestop, so the per-part timer is not available.") end
		return
	elseif sub == "off" then
		ns.ProfSet(false)
		ns.Print("cpu: per-part timing off.")
		return
	elseif sub == "reset" then
		ns.ProfReset()
		ns.Print("cpu: counters reset.")
		return
	elseif sub ~= "" then
		ns.Print("usage: " .. S .. " cpu [on|off|reset]")
		return
	end
	local m, why = ns.Compat.AddOnMetrics(ns.NAME)
	if m then
		ns.Print(string.format("game timer (ms per frame): session average %.3f, last 60 frames %.3f, peak %.2f; frames over 1 ms: %d, over 5 ms: %d, over 10 ms: %d",
			m.session or 0, m.recent or 0, m.peak or 0, m.over1 or 0, m.over5 or 0, m.over10 or 0))
		ns.Print("  (a 60 fps frame is 16.7 ms: 1 ms is about 6% of it)")
	elseif why == "off" then
		ns.Print("game timer: switched off on this client.")
	else
		ns.Print("game timer: this client does not offer C_AddOnProfiler.")
	end
	local p = ns.prof
	if not p.on then
		ns.Print("per-part timing is off. " .. S .. " cpu on, play a pull, then " .. S .. " cpu.")
		return
	end
	local rows = {}
	for k, ms in pairs(p.ms) do rows[#rows + 1] = { k, ms, p.calls[k] or 0 } end
	table.sort(rows, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	local secs = math.max(ns.Compat.Now() - (p.since or 0), 0.001)
	ns.Print(string.format("Huntsman's own timers over %.0f s (the timer itself adds a little):", secs))
	if #rows == 0 then ns.Print("  nothing ran yet") end
	for i = 1, math.min(#rows, 14) do
		local r = rows[i]
		ns.Print(string.format("  %-28s %8.2f ms total  %7d runs  %.3f ms each  %.2f ms/s", r[1], r[2], r[3], r[3] > 0 and r[2] / r[3] or 0, r[2] / secs))
	end
end

function Cmd.Threat(arg)
	local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
	sub = (sub or ""):lower()
	local mdb = ns.ModuleDB("threat")
	if sub == "" then
		ns.Print("threat window: " .. (ns.IsModuleWanted("threat") and "on" or "off") .. ", pet " .. tostring(mdb.pet ~= false) ..
			", group " .. tostring(mdb.group ~= false) .. ", alert " .. tostring(mdb.alert == true) .. ", hints " .. tostring(mdb.hints == true) ..
			", warn " .. tostring(ns.Threat.WarnAt()) .. "%, rows " .. tostring(ns.Threat.MaxRows()) ..
			". " .. S .. " threat on|off, pet|group|alert|hints, warn <n>, rows <n>")
	elseif sub == "on" or sub == "off" then
		ns.SetModuleEnabled("threat", sub == "on")
		ns.UI.RefreshMain()
		ns.Print("threat window: " .. sub)
	elseif sub == "pet" or sub == "group" or sub == "alert" or sub == "hints" then
		local cur = mdb[sub]
		if cur == nil then cur = (sub == "pet" or sub == "group") end
		mdb[sub] = onOff(v, cur)
		ns.Print("threat " .. sub .. ": " .. (mdb[sub] and "on" or "off"))
	elseif sub == "warn" or sub == "rows" then
		local n = tonumber(v)
		local lo, hi = 50, 99
		if sub == "rows" then lo, hi = 1, ns.Threat.MAXROWS end
		if not n or n < lo or n > hi then ns.Print("usage: " .. S .. " threat " .. sub .. " <" .. lo .. "-" .. hi .. ">"); return end
		mdb[sub] = math.floor(n + 0.5)
		ns.Print("threat " .. sub .. ": " .. mdb[sub])
	elseif sub == "debug" then
		for _, line in ipairs(ns.Threat.Debug()) do ns.Print(line, true) end
	else
		ns.Print("usage: " .. S .. " threat on|off | pet|group|alert|hints [on|off] | warn <50-99> | rows <1-8> | debug")
	end
	if ns.Threat and ns.Threat.Frame() and ns.modules.threat.enabled then ns.Threat.InvalidateRoster(); ns.Threat.Draw() end
end

function Cmd.Bank()
	local bank = ns.chardb and ns.chardb.bank
	if type(bank) ~= "table" or not bank.scanned then ns.Print("no bank snapshot yet. Open your bank once."); return end
	local n = 0
	for id, e in pairs(bank.items or {}) do
		if ns.Compat.CanPetEat(tonumber(id)) then
			n = n + 1
			ns.Print("  " .. tostring(e.name or id) .. " x" .. tostring(e.count), true)
		end
	end
	ns.Print(n .. " foods your pet eats in the bank (snapshot " .. ns.Compat.Date(bank.scanned) .. ").")
end

-- Live values for the v0.3.0 APIs, so one /huntsman debug shows whether
-- they return real numbers here (nil or "secret" means Huntsman falls back).
function Cmd.DebugValues()
	local Cm = ns.Compat
	local out = {}
	local raw = Cm.Fn("UnitRangedDamage")
	local secret = false
	if raw then local ok, v = pcall(raw, "player"); secret = ok and Cm.IsSecret(v) or false end
	out[#out + 1] = "ranged speed: " .. tostring(Cm.RangedSpeed()) .. (secret and " (secret)" or "")
	out[#out + 1] = "moving: " .. tostring(Cm.IsMoving()) .. ", ammo needed: " .. tostring(Cm.AmmoNeeded())
	if ns.Ammo then
		local n, slotN = ns.Ammo.Count()
		out[#out + 1] = "ammo: bags " .. tostring(n) .. ", slot count " .. tostring(slotN)
	end
	do
		local ids, r = {}, Cm.ReagentBagID and Cm.ReagentBagID()
		for _, id in ipairs(Cm.BagIDs()) do
			ids[#ids + 1] = tostring(id) .. (r and id == r and (" (" .. Cm.NumSlots(id) .. " reagent)") or (" (" .. Cm.NumSlots(id) .. ")"))
		end
		out[#out + 1] = "bags: " .. table.concat(ids, ", ")
	end
	if ns.Range then
		local band, guess = ns.Range.Band("target")
		out[#out + 1] = "target range: " .. tostring(band) .. (guess and " (guess)" or "") ..
			", Auto Shot in range " .. tostring(Cm.SpellInRange(Cm.SpellName(75) or 75, "target")) ..
			", trade range " .. tostring(Cm.WithinTradeRange("target"))
	end
	out[#out + 1] = "spell names: 75=" .. tostring(Cm.SpellName(75)) .. ", 1293241=" .. tostring(Cm.SpellName(1293241))
	-- v0.4.0
	local function yn(v) return v == nil and "?" or tostring(v) end
	local known = {}
	for _, p in ipairs({ { "Hawk", 13165 }, { "Beasts", 1494 }, { "Freezing", 1499 }, { "Feign", 5384 }, { "Mark", 1130 }, { "Serpent", 1978 }, { "Tranq", 19801 } }) do
		known[#known + 1] = p[1] .. "=" .. yn(Cm.SpellKnown(p[2]))
	end
	out[#out + 1] = "known: " .. table.concat(known, ", ")
	local _, pr = Cm.Auras("player", "HELPFUL")
	local _, tr = Cm.Auras("target", "HELPFUL")
	out[#out + 1] = "auras readable: player " .. tostring(pr) .. ", target " .. tostring(tr) .. (Cm.InCombat() and " (in combat)" or "")
	out[#out + 1] = "tracking on: " .. yn((Cm.TrackingActive())) .. ", aspect up: " .. (ns.Aspects and yn(ns.Aspects.HasAspect()) or "?")
	if ns.PetHub then
		local H = ns.PetHub
		local s = H.Snapshot()
		local frac, state = H.Fill(s.has, s.cur, s.max)
		local groups = {}
		for _, g in ipairs(H.GROUPS) do groups[#groups + 1] = g.id .. "=" .. #(g.list or H.Contents(g)) end
		out[#out + 1] = "pet hub: ring " .. string.format("%.2f", frac) .. " (" .. state .. "), face " .. H.FaceState(s.has, s.happiness) ..
			", atlas " .. tostring(Cm.HasAtlas("UI-PetHappiness")) .. ", groups " .. table.concat(groups, " ") ..
			", classic frames " .. tostring(ns.ClassicPetFrames())
		out[#out + 1] = "pet hub art: " .. H.FaceDebug()
		out[#out + 1] = "ammo arc: " .. H.AmmoDebug()
		out[#out + 1] = "face click: " .. tostring((H.Frame() and H.Frame().face.macro or ""):gsub("\n", " | ")) .. ", right-click " .. tostring(H.Frame() and H.Frame().face.macro2 or "") .. ", shift-click " .. tostring(((H.Frame() and H.Frame().face.shiftMacro) or ""):gsub("\n", " | ")) .. ", release " .. tostring(H.release.confirm or "not asked") .. " / " .. tostring(H.release.result or "-") .. ", pet dead " .. tostring(H.PetDead()) .. " (seen death " .. tostring(ns.chardb and ns.chardb.petDied == true) .. "), Revive Pet usable " .. tostring(ns.Compat.SpellUsable(982)) .. " (ignored)"
	end
	if ns.TameInfo then out[#out + 1] = ns.TameInfo.Debug() end
	if ns.Growl then out[#out + 1] = ns.Growl.Debug() end
	if ns.Speed then out[#out + 1] = ns.Speed.Debug() end
	if ns.Threat then for _, line in ipairs(ns.Threat.Debug()) do out[#out + 1] = line end end
	out[#out + 1] = ns.BlockedDebug()
	out[#out + 1] = "cooldowns: Feign Death " .. yn(Cm.SpellCooldown(5384)) .. ", Freezing Trap " .. yn(Cm.SpellCooldown(1499)) .. " (? = hidden or missing)"
	return out
end

function Cmd.Ammo(arg)
	local A = ns.Ammo
	local mdb = ns.ModuleDB("ammo")
	local sub, v = (arg or ""):match("^(%S*)%s*(%S*)")
	local k = (sub or ""):lower()
	if k == "low" or k == "critical" then
		local n = tonumber(v)
		local cur = k == "low" and (mdb.low or 250) or (mdb.critical or 100)
		if not n then ns.Print("usage: " .. S .. " ammo " .. k .. " <count>  (now " .. tostring(cur) .. ")"); return end
		mdb[k] = math.max(0, math.floor(n))
		ns.Print((k == "low" and "Low-ammo warning (and red count)" or "Critical ammo warning") .. " below " .. mdb[k] .. ".")
		if ns.chardb then ns.chardb.ammoWarned = nil end -- new levels: re-arm
		if A then A.Refresh() end
		if ns.PetHub then ns.PetHub.DrawAmmo() end
		return
	end
	if not A then return end
	local n, slotN, id, kind, subc = A.Count()
	if not n then ns.Print("no ammo equipped."); return end
	ns.Print(kind .. ": " .. n .. " in your bags (game slot count " .. tostring(slotN or "?") .. "; Huntsman uses the bag count).")
	local used, size = A.Quiver()
	if used then ns.Print("  quiver: " .. used .. " of " .. size .. " slots used", true) end
	ns.Print("  " .. (A.VendorText(id, subc) or "No ammo vendor remembered yet: open one once."), true)
end

local map
function Cmd.Lookup(id)
	if not map then
		map = {}
		for _, e in ipairs(Cmd.list) do
			map[e.id] = e
			for _, a in ipairs(e.aliases or {}) do map[a] = e end
		end
	end
	return map[id]
end

function Cmd.Text()
	local out = {}
	for _, g in ipairs(Cmd.GROUPS) do
		out[#out + 1] = "|cff" .. ns.ThemeHex() .. g .. "|r"
		for _, e in ipairs(Cmd.list) do
			if e.group == g then out[#out + 1] = "  " .. e.usage .. "  -  " .. e.desc end
		end
		out[#out + 1] = ""
	end
	out[#out + 1] = ns.SLASH[2] .. " works the same as " .. S .. "."
	return table.concat(out, "\n")
end

function Cmd.PrintHelp()
	ns.Print("commands (" .. S .. " or " .. ns.SLASH[2] .. "):")
	for _, e in ipairs(Cmd.list) do ns.Print("  " .. e.usage .. " - " .. e.desc, true) end
end

-- Non-Hunters get one line only when they typed the command themselves.
function Cmd.Run(msg)
	if not ns.isHunter then
		ns.Compat.Print(ns.NAME .. " is a Hunter addon and is off on this character.")
		return
	end
	if not ns.ready then return end
	msg = tostring(msg or "")
	local id, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
	local e = Cmd.Lookup((id or ""):lower())
	if not e then
		ns.Print("unknown command. " .. S .. " help lists them.")
		return
	end
	local ok, err = pcall(e.run, rest or "")
	if not ok then ns.Debug("command", e.id, "failed:", err) end
end
