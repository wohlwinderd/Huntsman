# RaxxRanks-1.0

Embeddable, logic-only ability rank tracker for pets and minions (WoW: Forever, interface 16001).
Author Raxxiety, GPL-3.0. No UI and no class or addon references: you supply the ability data,
choose the subject keys and draw everything yourself.

- **Versioning:** LibStub, `MAJOR = "RaxxRanks-1.0"`, `MINOR = 1`. A tiny LibStub is bundled and is only installed when none (or an older one) exists. When several addons embed copies, the newest MINOR wins. Trackers made by an older copy are upgraded to the new methods in place.
- **Saved data:** only numbers, booleans and your own string keys (subject keys, group ids, ability ids). The lib never saves names read from the game and never saves secret values.
- **Tests:** `lua tests/run.lua` from this folder (not shipped).

## Embedding

Copy `RaxxRanks-1.0.lua` byte-for-byte into `YourAddon/Libs/RaxxRanks-1.0/` and list it in your `.toc` before your modules. Never edit the embedded copy: change the shared one, bump MINOR, and re-sync.

```lua
local Ranks = LibStub("RaxxRanks-1.0")
```

## API

### `Ranks:New(addonName, opts) -> tracker`

| opt | meaning |
| --- | --- |
| `db` | SavedVariables table, or a function returning it. Data lives in `db[charKey].subjects[subjectKey]`. Without a db the tracker works in memory. |
| `charKey` | string or function. Default `"Realm-Name"` from `GetRealmName()` / `UnitName("player")`. |
| `impliesLower` | default `true`: knowing rank N counts every lower rank as known (pet spellbooks list only the highest rank). Set `false` when ranks are bought separately and gaps are possible. |
| `extraStatus` | `function(rank, subject, ability, status)` returns `nil`, a status string, or `{ status=, label=, color=, priority= }`. It replaces the computed status when its priority is **equal or higher** (see below). Errors inside it are ignored. |
| `priority` | `{ [customStatus] = number }` for your own statuses. |
| `onLearned` | `function(subjectKey, ability, rank, firstScan)`, called for each rank that a scan adds. `firstScan` is true on the subject's first scan (or the first scan after `Reset`). Use it to skip the flood of "learned" events on a first scan. |

### Statuses and priority

`lib.PRIORITY`: **known 6 > inbags 5 > next 4 > missing 3 > toolow 2 > unscanned 1**. A custom status with no priority gets `lib.CUSTOM_PRIORITY` (5, the same as inbags).

- `known`: in a scan, now or earlier.
- `next`: the lowest unknown rank whose `level` is at or below the subject's level. Each ability has at most one.
- `missing`: unknown, and either at or below the level or with no level in the data.
- `toolow`: the rank's level is above the subject's.
- `unscanned`: the subject has never been scanned.

`next` is computed before `extraStatus` runs. When `extraStatus` returns the same status as the computed one, only its label and color are applied.

### Data: `tracker:SetData(groups)`

```lua
groups = {
  { id = "Wolf", name = "Wolf", icon = 132203, abilities = {
    { id = "bite", name = "Bite", names = { "Morsure" }, icon = 132278, ranks = {
      { rank = 1, spellId = 17253, level = 1, cost = 1, verified = true, sources = { ... } },
      { rank = 2, level = 8, sources = { ... }, verified = false },
    } },
  } },
}
```

Ranks are sorted by `rank`. `spellId` (or a `spellIds` list) and `names` are optional; fields you don't know stay nil. `sources`, `cost`, `verified` and any other fields are opaque to the lib and are passed back in `GetRanks`. The data itself is not saved. `tracker:GetGroup(id)` and `tracker:GetGroups()` return the normalised data (each group has a `byId` index).

### Scanning

- **`lib.ScanPetSpellbook() -> scan | nil`** returns nil in combat (`InCombatLockdown` / `UnitAffectingCombat`) or when `UnitExists("pet")` is false. Otherwise it returns `{ ids = { [spellID]=true }, ranks = { [lowercased name] = highest rank (0 = unranked) }, count, api }`. API order:
  1. `C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Pet)`, with the count from `C_SpellBook.HasPetSpells()`. This is the Forever 1.60.1 path, confirmed in game.
  2. `GetSpellBookItemInfo(i, BOOKTYPE_PET)` plus `GetSpellBookItemName` / `GetSpellName`.
  3. If no spellbook API exists, an empty scan with `api = "none"`.

  Values for which `issecretvalue` returns true are skipped.
- **`tracker:RecordScan(subjectKey, groupId, scan, level) -> newList, firstScan`**
  - Merges a scan into the subject. Ranks are never unlearned.
  - `scan` is a `ScanPetSpellbook` result or a plain `{ [spellID] = true }` set.
  - A rank matches by `spellId` / `spellIds`, or by `ability.name` / `ability.names` plus the rank number. With `impliesLower`, every rank up to the highest match counts.
  - `newList` holds `{ ability, rank }` entries. `level` only ever goes up.
- **`tracker:SetLevel(subjectKey, level)`** records a level without a scan.

Subject keys are **plain strings you choose**: the lib never derives them from names or GUIDs. Build them out of combat, check them with `lib.IsSecret`, and skip the scan when you can't. A Hunter addon could use `name .. "|" .. family`; a demon addon could use the demon type.

### Reading

- **`tracker:GetRanks(subjectKey, abilityId[, groupId]) -> { rankEntry... }`**: copies of the rank data plus `status`, `label`, `color`.
- **`tracker:GetNext(subjectKey) -> { ability, rank } | nil, list`**: the next learnable rank across all abilities, lowest level first (`list` is all of them, sorted).
- **`tracker:Summary(subjectKey)`** returns `{ group, level, scanned, total, known, nextLevel, next, counts = { [status] = n }, abilities = { { ability, highest, max } } }`.
- **`tracker:Subjects()`** returns `{ { key, group, level, scanned } }` sorted by key.
- **`tracker:Reset(subjectKey)`** clears known ranks for a forced rescan. The next scan is a first scan.
- **`tracker:Forget(subjectKey)`** removes the subject.
- **Helpers:** `lib.ParseRank("Rank 3") -> 3`, `lib.IsSecret(v)`.

## Minimal example

```lua
local Ranks = LibStub("RaxxRanks-1.0")
local tracker = Ranks:New("MyAddon", {
  db = function() return MyAddonDB end,
  extraStatus = function(rank, subject, ability, status)
    if status ~= "known" and MyAddon.InBags(rank.spellId) then
      return { status = "inbags", label = "In bags", color = { 0.3, 1, 0.3 } }
    end
  end,
  onLearned = function(key, ability, rank, first)
    if not first and MyAddonDB.announce then print(ability.name .. " (Rank " .. rank.rank .. ")") end
  end,
})
tracker:SetData(MY_GROUPS)

local f = CreateFrame("Frame")
f:RegisterEvent("UNIT_PET"); f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function()
  local scan = Ranks.ScanPetSpellbook()          -- nil in combat / no pet
  local key = MyAddon.SubjectKey()                -- your own string, or nil
  if scan and key then tracker:RecordScan(key, MyAddon.GroupOf(key), scan, UnitLevel("pet")) end
end)

for _, r in ipairs(tracker:GetRanks(key, "bite")) do print(r.rank, r.status, r.level) end
```
