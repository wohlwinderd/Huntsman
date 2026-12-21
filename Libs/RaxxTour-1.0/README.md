# RaxxTour-1.0

An embeddable first-run tutorial (guided tour) library for WoW addons.
Author: Raxxiety. License: GPL-3.0-or-later.

It knows nothing about any class or addon. Each addon embeds a copy and passes its
own steps and theme. When several addons embed different copies, **LibStub
arbitration keeps the newest MINOR**. An older copy loaded later is ignored, and
tours made by an older copy switch to the newer methods. A tiny LibStub (minor 2) is
installed only if none exists or the one there is older. A newer LibStub is never
replaced.

The panel is themed and movable, with Back / Next / **Skip tutorial** and a
"3 / 12" counter. A pulsing highlight and a bobbing arrow point at the real frame.
A step whose frame is missing or hidden shows centered with a note. Combat is
handled for you, and how Escape behaves is your choice.

## Embedding

```
YourAddon/Libs/RaxxTour-1.0/RaxxTour-1.0.lua
```

List it in your `.toc` before any file that uses it:

```
Libs\RaxxTour-1.0\RaxxTour-1.0.lua
```

Get it with `local RaxxTour = LibStub("RaxxTour-1.0")`. The only global the
library writes is `LibStub` (and that only when no LibStub exists or the existing
one is older). With `opts.slash` set, it also writes `SLASH_RAXXTOUR_<NAME>n` and a
`SlashCmdList` entry.

## API

### `tour = RaxxTour:New(addonName, opts)`

| opt | default | meaning |
|---|---|---|
| `db` | — | SavedVariables table, **or a function returning it** (SavedVariables load after your file runs). |
| `key` | `"tourDone"` | key in `db` for the show-once flag. |
| `version` | `1` | done when `db[key] >= version`. Bump it to show a new tour again. |
| `resolve(key, tour, step)` | — | maps a step's `anchor` **key** to a frame, or nil. |
| `theme` | see below | colours and art. |
| `combat` | `"defer"` | `"defer"`: in combat the panel hides, and any step change (its `onHide` / `onShow` too) waits for `PLAYER_REGEN_ENABLED`. `"ignore"`: never waits. |
| `escape` | `"none"` | `"none"`: Escape is left alone (the panel never takes the keyboard). `"skip"`: Escape skips the tour. `"close"`: Escape hides it without marking it done. |
| `onStart(tour, forced)` | — | runs at every `Start`, before the first step. |
| `onStep(tour, index, step, target)` | — | after each step renders. |
| `onDone(tour, reason)` | — | `reason` is `"finish"` or `"skip"`. |
| `point` | `{ "CENTER", "CENTER", 0, 180 }` | panel home position: `{ point, relPoint, x, y }` on UIParent. |
| `width`, `strata` | `360`, `"DIALOG"` | panel width and strata. |
| `missingNote` | "That part isn't on screen right now." | note for a step whose target is missing. |
| `backText`, `nextText`, `finishText`, `skipText` | Back / Next / Finish / Skip tutorial | button labels. |
| `slash` | — | e.g. `{ "/mytour" }`. `""` replays the tour, `reset` clears the flag. |

**Theme** (every field optional; RGB values are 0..1):

| field | default |
|---|---|
| `accent` | `{1, .82, 0}`: title and rule. Use your class colour, e.g. purple `{.58, .51, .79}`. |
| `gold` | `{.86, .69, .22}`: panel border. |
| `highlight` | `{1, .82, .2}`: highlight, rim and arrow tint. |
| `background` | `{.05, .05, .04, .94}` |
| `text`, `muted` | white, grey |
| `font` | `STANDARD_TEXT_FONT`. If `SetFont` fails, the library falls back to `STANDARD_TEXT_FONT`. |
| `rim` | nil: a square 2 px border around the target. Pass a texture path (e.g. a round gold rim) to draw it stretched over the target. |
| `glow` | nil. An optional soft glow (ADD blend) behind the rim. |
| `arrow`, `arrowSize` | `Interface\Buttons\UI-MicroStream-Yellow`, 32. The texture must point **down**; the library rotates it for the other sides. |

### `tour:SetSteps(list)`

Each step is a table. **Two shapes are accepted, and both can appear in one list.**

**Engine shape:**

| field | meaning |
|---|---|
| `title`, `text` | the page. |
| `target` | a frame, or `function(tour, step)` returning a frame or nil. |
| `side` | where the arrow sits: `TOP` (default), `BOTTOM`, `LEFT`, `RIGHT`. |
| `arrow = false` | highlight without the arrow (for big frames). |
| `pad` | highlight padding, 6 px by default. |
| `note` | text shown when the target is missing or hidden. |
| `pre(tour, step)` | return `false` to leave the step out. It is called at `Start` to build the counter, and again just before the step shows; a step that fails is dropped and the counter recounts. Keep it free of side effects. |
| `onShow(tour, step)`, `onHide(tour, step)` | run out of combat only, so they may open or close secure menus. |

**Content shape** (Lorekeeper pages):

| field | meaning |
|---|---|
| `id`, `title`, `body` | `body` is used when `text` is absent. |
| `icon` | texture path or file ID, shown before the title. |
| `anchor` | a **key** passed to `opts.resolve`. nil = a centered step. |
| `minLevel` | the step is left out when the player is below this level. |
| `tips` | list of strings, shown as `- tip` lines under the body. |
| `verified` | ignored by the engine (for content review). |

A step is **centered with a note** when its target or anchor resolves to nil or to
a frame that is not visible (`IsVisible()` false). A step with neither `target` nor
`anchor` is simply centered, with no note.

### Control

| call | result |
|---|---|
| `tour:Start(force)` | Returns `true` (shown), `"deferred"` (in combat: it shows after), or `false` (already done and not forced, or no step wanted). Out of combat it first closes `SettingsPanel` / `InterfaceOptionsFrame`, so it is safe from a Settings button. Then it calls `opts.onStart`. |
| `tour:Skip()` | Marks done and hides. No confirmation. |
| `tour:Finish()` | Marks done and hides (Next on the last step does this). |
| `tour:Next()`, `tour:Back()`, `tour:Refresh()` | Refresh re-renders the current step, e.g. after a frame appears. |
| `tour:IsDone()`, `tour:MarkDone()`, `tour:Reset()` | `Reset` clears the flag and hides. |
| `tour:IsShown()`, `tour:State()` | State is `idle`, `showing`, `paused` (combat), `pending` (a step waiting for combat to end) or `closing`. |
| `tour:Index()`, `tour:Count()`, `tour:Current()` | position, number of steps, current step. |
| `tour:HandleSlash(msg)` | `""` replays, `"reset"` resets. |
| `RaxxTour.minor`, `RaxxTour:GetTours()` | loaded minor; every tour created so far. |

Auto-start once on first login: call `tour:Start()` (not forced) from your
PLAYER_LOGIN handler. It does nothing once the flag is set.

## Minimal example

```lua
local RaxxTour = LibStub("RaxxTour-1.0")
local tour = RaxxTour:New("Felsphere", {
	db = function() return FelsphereDB end,
	key = "tourVersion",
	theme = { accent = { 0.58, 0.51, 0.79 }, highlight = { 0.75, 0.45, 1 },
		rim = "Interface\\AddOns\\Felsphere\\Media\\rim" },
	resolve = function(key) return key == "orb" and FelsphereOrb or nil end,
})
tour:SetSteps({
	{ title = "Welcome", text = "A quick look around. Skip any time." },
	{ title = "The orb", body = "Your soul shards.", anchor = "orb", tips = { "Shift-drag to move it." } },
	{ title = "Menus", text = "Click to open.", target = function() return FelsphereMenuButton end,
		pre = function() return FelsphereMenuButton ~= nil end,
		onShow = function() FelsphereMenu:Show() end, onHide = function() FelsphereMenu:Hide() end },
	{ title = "Big panel", text = "All settings.", target = FelsphereFrame, arrow = false },
})
-- first login (only if the player's class fits; your call)
tour:Start()
-- Settings button / slash
-- button:SetScript("OnClick", function() tour:Start(true) end)
```

## Tests

`lua tests/run.lua` from this folder covers:
- version arbitration, and a newer LibStub kept in place
- flow, counter, Finish, Skip and Reset
- combat deferral, including `onShow` / `onHide`
- `pre`, `minLevel` and `arrow = false`
- the content shape and resolver, theme, Escape, slash, font fallback and `db` as a function

## Embedding addons

Copy this folder into your addon's `Libs/` (Huntsman: `dev/sync_raxxtour.sh`). Do not
edit embedded copies; change this one, bump `MINOR`, and re-sync.
