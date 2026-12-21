-- Huntsman: Tutorial/HunterSteps.lua
-- The first-run tour's pages, as data. Tour.lua hands them to RaxxTour.
-- Fields (RaxxTour content shape): id, title, body, anchor (a key resolved
-- by Tour.lua: hub, face, xpRing, speedRing, ammoArc, foodBadge,
-- aspectsButton, trackingButton, petButton, stableButton, minimapButton,
-- settings, plus autoShot, range, hawks, traps, stings, training), tips, note (shown
-- when that part is not on screen), side (arrow side), arrow = false.
-- With Lorekeeper's shared hunter.lua (Tutorial/HunterContent.lua, copied
-- by dev/sync_raxxtour.sh) the tour follows its page order and text, and
-- these Huntsman UI pages are woven in:
--   covers = "<content id>"  dropped when the content has that page
--   after / before = "<id>"  placed after / before that page (content or ours)
--   neither                  appended (before the closing "commands" page)
-- With no content, this list is the whole tour, in this order.
-- To add a page: add a table here. Keep each body under about 220 characters.
local _, ns = ...

ns.TutorialSteps = {
	{ id = "welcome", covers = "welcome-hub", title = "Welcome to Huntsman",
		body = "A quick tour of what Huntsman does. It stays quiet in chat and never touches anything in combat. Skip any time; replay it later from Options, the minimap menu or /huntsman tutorial." },
	{ id = "hub", covers = "welcome-hub", anchor = "hub", title = "The pet hub",
		body = "Everything about your pet in one round frame: rings, the pet's face, the food count and buttons for your spells.",
		tips = { "Unlock frames to drag the hub; /huntsman hub scale sets its size." },
		note = "The hub appears when the Pet hub module is on." },
	{ id = "face", covers = "happiness", anchor = "face", title = "Happiness at a glance",
		body = "The face in the middle is your pet's mood: happy, content or unhappy, as in the game. A red rim means unhappy or dead. Hover it for loyalty and the food it will eat." },
	{ id = "feed", after = "feeding", anchor = "face", side = "LEFT", title = "Click to feed, call or revive",
		body = "Left-click the face to feed the best food in your bags (never in combat). No pet out: it casts Call Pet. Pet dead: Revive Pet.",
		note = "Call your pet to see the face." },
	{ id = "faceClicks", after = "growl", anchor = "face", side = "RIGHT", title = "More face clicks",
		body = "Shift-click toggles Growl autocast. Right-click dismisses your pet. Ctrl-right-click releases it, after asking first." },
	{ id = "foodBadge", after = "feed", anchor = "foodBadge", side = "BOTTOM", title = "Food count",
		body = "The gold badge under the ring counts the food your pet will eat. When you run out, one quiet notice tells you where to get more.",
		note = "The badge shows when your pet is out and you carry food it eats." },
	{ id = "xpRing", after = "stableButton", anchor = "xpRing", title = "Pet XP ring",
		body = "The inner ring fills with your pet's XP, clockwise from the top. Full at max level. Hover for level, XP and training points." },
	{ id = "speedRing", before = "plainsrunning", anchor = "speedRing", side = "RIGHT", title = "Speed ring",
		body = "The outer gold ring is your run speed, the same number as the character sheet. Empty at 100%, full at your race's cap (Tauren 160%, others about 136%). /huntsman speed explains it." },
	{ id = "ammoArc", covers = "ammo", anchor = "ammoArc", title = "Ammo",
		body = "Your ammo type and count curve around the face. The count turns red below 250, with one warning then, at 100 and at 0. Huntsman remembers ammo vendors you visit.",
		tips = { "/huntsman ammo low <n> sets the warning level." },
		note = "Shows when you have a bow, gun or crossbow equipped." },
	{ id = "aspectsButton", covers = "aspects-tracking", anchor = "aspectsButton", title = "Aspects",
		body = "Click for a flyout of every aspect you know, cast by name at your best rank. Works in combat." },
	{ id = "trackingButton", after = "aspects-tracking", anchor = "trackingButton", title = "Tracking",
		body = "Every tracking spell you know, one click away." },
	{ id = "petButton", after = "pet-care", anchor = "petButton", title = "Pet utilities",
		body = "Call, Dismiss, Revive and Mend Pet, Feed Pet, Tame Beast, Beast Lore and Eyes of the Beast: whichever you know." },
	-- v0.5.22: opens the Pet Training window while the page shows (not in
	-- combat: RaxxTour defers the whole step), closes it again if it opened it.
	{ id = "petTraining", after = "stableButton", anchor = "training", arrow = false, title = "Pet Training",
		body = "Every Beast Training rank your pet can learn: known, next, missing or too low, the pet level, the training point cost and which beasts teach it. Open it with /huntsman pets.",
		tips = { "Rows marked * come from player reports and are not confirmed for Forever yet." },
		note = "Turn on the Pet training module to use it.",
		onShow = function(_, step) local T = ns.Training; if T and not (T.Frame() and T.Frame():IsShown()) then step.opened = T.Open() end end,
		onHide = function(_, step) if step.opened and ns.Training then ns.Training.Close() end; step.opened = nil end },
	{ id = "stableButton", after = "taming-stable", anchor = "stableButton", title = "Stable",
		body = "A portrait for every pet you have stabled. Hover one for family, level, loyalty, diet, abilities and training points, anywhere in the world.",
		note = "Visit a stable master once and this button appears." },
	{ id = "moveButtons", after = "trackingButton", anchor = "aspectsButton", side = "LEFT", title = "Move the buttons",
		body = "Shift-drag any hub button around the ring, out of combat. /huntsman hub reset puts them back in even spacing." },
	{ id = "autoGrowl", after = "faceClicks", anchor = "face", title = "Auto Growl",
		body = "Huntsman turns Growl off in party and raid instances or when your group has a tank, and back on in the open world and solo. Never in combat. An orange glow on the face means Growl looks wrong." },
	{ id = "autoShot", after = "autoshot-deadzone", anchor = "autoShot", title = "Auto Shot timer",
		body = "A bar for every Auto Shot: reload, then the short stand-still wind-up. It says HELD while you move, and counts what clipped shots cost you.",
		note = "The bar shows while you shoot." },
	{ id = "range", after = "autoShot", anchor = "range", title = "Range and dead zone",
		body = "A small pill for your hostile target: MELEE, DEAD ZONE, IN RANGE or TOO FAR.",
		note = "Shows when you target an enemy." },
	{ id = "hawks", anchor = "hawks", title = "Hawk timers",
		body = "A bar for each Summon Hawk, with an optional warning sound before it ends.",
		note = "Shows while a hawk is out." },
	{ id = "trapBars", after = "traps", anchor = "traps", title = "Trap and Feign Death bars",
		body = "Bars for the shared trap cooldown and Feign Death, while they cool down. Off by default: turn it on in Options.",
		note = "Shows while a trap or Feign Death is cooling down." },
	{ id = "stings", anchor = "stings", title = "Mark and sting timers",
		body = "Bars for your Hunter's Mark and sting on the current target. Off by default: turn it on in Options.",
		note = "Shows when your mark or sting is on your target." },
	{ id = "alerts", title = "Reminders",
		body = "Optional: NO ASPECT / NO TRACKING reminders, and TRANQ when your target has an enrage you can remove. Turn them on in Options." },
	{ id = "tame", title = "Tame info",
		body = "Hover a beast: its tooltip shows its family and the pet abilities it teaches when tamed." },
	{ id = "minimapButton", anchor = "minimapButton", side = "LEFT", title = "Minimap button",
		body = "Left-click opens the Huntsman window. Right-click for a menu: lock frames, sounds, quiet mode, reset hub buttons, Stable, Options, Commands and Replay tutorial.",
		note = "Turn the minimap button on in Options." },
	{ id = "settings", anchor = "settings", title = "Options",
		body = "Esc > Options > AddOns > Huntsman (or /huntsman config): turn modules on or off, hide combat widgets in cities, frame scale, and Replay tutorial.",
		note = "Open it any time with /huntsman config." },
	{ id = "unlock", title = "Move and size frames",
		body = "/huntsman unlock shows a green box on every Huntsman frame: drag it, or mouse-wheel to scale it. /huntsman lock when you are done." },
	{ id = "commands", title = "Commands",
		body = "/huntsman opens the window. /huntsman help lists every command. /huntsman hub reset, /huntsman debug, and /huntsman tutorial to see this again. Good hunting!" },
}
