local _, FLT = ...
local GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount) -- (the Forever client has only C_Item.GetItemCount)
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Gear Planner "Value" (5.6.3): sum of the item's stats x the stat weights of the active spec (the talent tree
-- with the most points; user 16.10.: standard specs only, no choice yet). Weights: Data/GearWeights.lua (SimGear
-- Forever + our overrides, 6.2.6): level 60 = the raid profile, below 60 = the spec's leveling curve at the player's level,
-- no talents = the class's general leveling curve. Ratings are turned into % first (GEAR_RATING).
-- Compared with what is worn: rings / trinkets with the weaker one, two-handers with main + off hand; the % is of
-- the whole gear's Value (6.2.5).
-- Lean: weights are built once per spec / level / talent change, item values are cached per item and slot,
-- worn values per slot until the gear changes. Nothing runs until a tooltip or the planner asks.

local GV = {}
FLT.GearValue = GV
-- 6.7.0-beta5: planning for another character (Characters.lua, FLT.Who): these read his saved data while the Gear Planner plans for
-- him, else the game's; the settings (spec, own weights) come from CDB() - OneForAllCharDB, or the copy kept with the other character
local Who = FLT.Who or {}
local function realFn(name) return Who[name] or function(...) local fn = _G[name]; if fn then return fn(...) end end end
local UnitClass, UnitLevel = realFn("UnitClass"), realFn("UnitLevel")
local GetInventoryItemLink, GetInventoryItemID = realFn("GetInventoryItemLink"), realFn("GetInventoryItemID")
local function CDB() if Who.DB then return Who.DB() end return OneForAllCharDB end
-- Compared with a GEAR SET instead of what is worn (6.11.0-beta7, see "Gear sets" below): baseGear[slot] = the set's item string
-- (false = the set has nothing there, nil = not a slot of sets: shirt, tabard). Everything below reads the worn gear through these two.
local baseGear
do
  local link, id = GetInventoryItemLink, GetInventoryItemID
  GetInventoryItemLink = function(unit, slot)
    local l = baseGear and baseGear[slot]
    if l ~= nil then return l or nil end
    return link(unit, slot)
  end
  GetInventoryItemID = function(unit, slot)
    local l = baseGear and baseGear[slot]
    if l ~= nil then return l and tonumber(l:match("item:(%d+)")) or nil end
    return id(unit, slot)
  end
end
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local KEYS, RATING = FLT.GEAR_STAT_KEYS or {}, FLT.GEAR_RATING or {}
local W, specName, autoTree -- current weights; the talent tree with the most points
local values = {}  -- [slot][itemID] = value
local worn = {}    -- [slot] = value of the worn item (false = empty)
local speeds = {}  -- [itemID] = weapon speed (tooltip data)
local classOK = {} -- [itemID] = false when the item has "Classes: ..." without the player's class
local gearSum      -- Value of everything worn (6.2.5: the % is against the whole gear); nil = count again
-- GV.gen goes up whenever a Value can change (gear, weights, spec, level); the Gear Planner keeps its results until then
-- (6.2.10-beta2: "All slots" judged thousands of items on every redraw)
local function resetWorn() wipe(worn); gearSum = nil; GV.gen = (GV.gen or 0) + 1 end

local function curveAt(curve, level)
  local n = #curve
  local a, b = curve[1], curve[n]
  if level <= a[1] then b = a
  elseif level >= b[1] then a = b
  else
    for i = 1, n - 1 do
      if level >= curve[i][1] and level <= curve[i + 1][1] then a, b = curve[i], curve[i + 1]; break end
    end
  end
  local t = (b[1] > a[1]) and ((level - a[1]) / (b[1] - a[1])) or 0
  local out = {}
  for k, v in pairs(a[2]) do out[k] = v end
  for k in pairs(b[2]) do out[k] = out[k] or 0 end
  for k, va in pairs(out) do
    local v = va + ((b[2][k] or 0) - va) * t
    out[k] = (v > 0 and v < 0.02) and 0 or v
  end
  return out
end

-- own weights from before 6.2.5 had no melee / off-hand DPS fields: they count as before (dps; off hand half of it)
local function migrateCustom(c)
  if CDB().gearCustomV then return end
  if c.dpsmelee == nil then c.dpsmelee = tonumber(c.dps) end
  if c.dpsoh == nil and c.dpsmelee then c.dpsoh = c.dpsmelee * 0.5 end
  CDB().gearCustomV = 2
end

-- the weights for a pick (nil = active spec, 1-3 = a spec, "custom" = the own weights in use, a table = own weights) - no caches
-- touched (6.5.0-beta19: also for the other specs in the tooltip)
local pawnWeights, pawnName, pawnScaleFor -- (below: a Pawn scale's weights, shown name, the scale of a spec - read live from Pawn)
local function weightsFor(pick)
  if type(pick) == "string" and pick:sub(1, 5) == "pawn:" then
    local w = pawnWeights(pick:sub(6))
    if w then return w, "Pawn" end
    pick = nil -- Pawn not there (yet) or the scale is gone: the active spec
  end
  local _, cls = UnitClass("player")
  local data = FLT.GEAR_WEIGHTS and FLT.GEAR_WEIGHTS[cls]
  if not data then return end
  local ok, pts = pcall(Who.TalentPoints or FLT.TalentPointsPerTree or function() end)
  if not ok then pts = nil end
  local tree, best = nil, 0
  for i = 1, 3 do if pts and (pts[i] or 0) > best then tree, best = i, pts[i] end end
  -- a feral druid with bear talents: "Feral (Bear)", the 4th spec (6.23.0-beta5, Discord shemshari 30.11.2026)
  if tree == 2 and cls == "DRUID" and pts.bear and data.specs[4] then tree = 4 end
  autoTree = tree
  -- own weights (5.7.3, Discord sparkledooks, user 27.10.): OneForAllCharDB.gearCustom, edited in the planner
  local custom = type(pick) == "table" and pick or (pick == "custom" and type(CDB().gearCustom) == "table" and CDB().gearCustom)
  if custom then
    if custom == CDB().gearCustom then migrateCustom(custom) end
    -- only what the editor shows counts (6.2.5: hidden keys of the copied spec - melee / off-hand weapon DPS, speed,
    -- health - counted although the editor did not show them; its "Weapon DPS" did nothing on melee weapons)
    local w = {}
    for _, st in ipairs(FLT.GEAR_CUSTOM_STATS or {}) do local v = tonumber(custom[st[1]]); if v then w[st[1]] = v end end
    -- melee weapon DPS only from its own fields (no fallback to the ranged / wand "dps")
    w.dpsmelee, w.dpsoh = w.dpsmelee or 0, w.dpsoh or 0
    return w, "Custom"
  end
  if pick and data.specs[pick] then tree = pick end
  local spec = tree and data.specs[tree]
  -- "Use Pawn" (6.5.0-beta24, user 29.11.: "Use Pawn as Active Spec ... den active spec ... nicht von uns nimmt sondern das von pawn"):
  -- a spec takes the weights of Pawn's scale with the same name (OneForAllCharDB.gearUsePawn, per character)
  if spec and type(CDB()) == "table" and CDB().gearUsePawn then
    local sc = pawnScaleFor(spec.name)
    local pw = sc and pawnWeights(sc)
    if pw then return pw, spec.name, sc end
  end
  local level = UnitLevel("player") or 1
  local w
  if spec and level >= 60 then
    w = {}; for k, v in pairs(spec.raid) do w[k] = v end
  else
    w = curveAt(data.curves[spec and spec.curve or "Leveling"] or data.curves.Leveling, level)
  end
  -- Forever has one hit and one crit rating for melee and spells (as Gear Judge does)
  w.hit = math.max(w.hit or 0, w.shit or 0); w.crit = math.max(w.crit or 0, w.scrit or 0)
  return w, spec and spec.name or "Leveling"
end
local alt = {} -- the other specs shown in tooltips: [key] = { W, name, values, worn, gearSum, gen } (GV.WithSpec)
local fromPawnScale -- the Pawn scale the weights in use come from ("Use Pawn"), else nil
local function buildWeights()
  -- chosen in the Gear Planner (per character, user 18.10.); nil = the active spec
  local w, name, sc = weightsFor(type(CDB()) == "table" and CDB().gearSpec or nil)
  if not w then return end
  W, specName, fromPawnScale = w, name, sc
  -- the gear set the Gear Planner compares with (GV.SetBase), nil = what is worn
  local _, set = GV.Base()
  baseGear = set and GV.SetGear(set) or nil
  wipe(values); resetWorn(); GV._setWorn(); wipe(alt)
end
function GV.SpecName() if not W then buildWeights() end return specName end
function GV.Weights() if not W then buildWeights() end return W end -- (read only: the public API, UI/Plugins.lua)
-- public API events: other weights are other arrows too
local function tellWeights() if FLT.TellSoon then FLT.TellSoon("GEAR_SPEC_CHANGED"); FLT.TellSoon("UPGRADES_CHANGED") end end
-- the weights of a spec (nil = the active one) at the player's level, as the Value would use them
local function specWeights(i)
  local db = type(CDB()) == "table" and CDB()
  if not db then return {} end
  local keep = db.gearSpec
  db.gearSpec = i; W = nil; buildWeights()
  local w = {}; for k, v in pairs(W or {}) do w[k] = v end
  -- the weapon DPS weights as they count (6.2.5): main hand = dpsmelee, else dps; off hand = dpsoh, else half of it
  local melee = w.dpsmelee or w.dps or 0
  w.dpsmelee = melee; w.dpsoh = w.dpsoh or melee * 0.5
  local out = {}; for k, v in pairs(w) do if v ~= 0 then out[k] = math.floor(v * 100 + 0.5) / 100 end end
  db.gearSpec = keep; W = nil
  return out
end
-- own weights: created from the active spec the first time
function GV.CustomWeights()
  if type(CDB()) ~= "table" then return {} end
  local list, n = GV.Profiles()
  if n == 0 then list[1] = { name = L["Custom weights"] }; CDB().gearProfile = 1; CDB().gearCustom = nil end -- (none left: a new one)
  if type(CDB().gearCustom) ~= "table" then CDB().gearCustom = specWeights(nil); CDB().gearCustomV = 2
  else migrateCustom(CDB().gearCustom) end
  return CDB().gearCustom
end
function GV.SetCustomWeight(k, v)
  wipe(alt) -- (another spec line may use these weights)
  local c = GV.CustomWeights()
  v = tonumber(v); c[k] = (v and v ~= 0) and v or nil
  if CDB().gearSpec == "custom" then GV.SetSpec("custom") end
end
-- start again from a spec's weights (nil = the active spec)
function GV.ResetCustom(i)
  if type(CDB()) ~= "table" then return end
  wipe(alt)
  CDB().gearCustom = specWeights(i); CDB().gearCustomV = 2
  if CDB().gearSpec == "custom" then GV.SetSpec("custom") end
end
-- several named own weight profiles (6.5.0-beta17, user 29.11.: "mehrere weighted stats custom profile ... ueber einen add button. Man
-- sollte auch einen Namen vergeben koennen"): OneForAllCharDB.gearProfiles = { { name = , w = }, ... }, gearProfile = the one in use.
-- The weights of the one in use stay in OneForAllCharDB.gearCustom (everything that reads them is unchanged); the others keep theirs in .w
-- 6.5.0-beta25 (user 29.11.: "nicht 1 custom stat immer vorhanden sein muss. das sollte man auch löschen können"): the list may be empty
-- (n = 0); only a character that already has own weights starts with one
function GV.Profiles()
  local db = type(CDB()) == "table" and CDB()
  if not db then return {}, 0 end
  if type(db.gearProfiles) ~= "table" then db.gearProfiles = type(db.gearCustom) == "table" and { { name = L["Custom weights"] } } or {} end
  if not db.gearProfiles[1] then db.gearProfile = 0; return db.gearProfiles, 0 end
  local n = tonumber(db.gearProfile) or 1
  if not db.gearProfiles[n] then n = 1 end
  db.gearProfile = n
  return db.gearProfiles, n
end
function GV.ProfileName()
  local list, n = GV.Profiles()
  return list[n] and list[n].name or L["Custom weights"]
end
-- what the spec drop-downs show: the profile's name for own weights
function GV.DisplayName()
  local sp = GV.SpecName()
  if sp == "Custom" then return GV.ProfileName() end
  if sp == "Pawn" then local g = CDB().gearSpec; return GV.NoClass(pawnName(g:sub(6))) end
  return sp and L[sp] or nil
end
local function keepActive(list, n) if list[n] then list[n].w = CDB().gearCustom end end
function GV.SelectProfile(i)
  local list, n = GV.Profiles()
  if not list[i] then return end
  if i ~= n then
    keepActive(list, n)
    CDB().gearCustom = list[i].w; list[i].w = nil
    CDB().gearProfile = i
    if type(CDB().gearCustom) ~= "table" then CDB().gearCustom = specWeights(nil) end
    CDB().gearCustomV = 2
  end
  GV.SetSpec("custom")
end
-- a new profile (w = its weights, or the active spec's) - it is picked at once
function GV.NewProfile(name, w)
  local list, n = GV.Profiles()
  if n > 0 then GV.CustomWeights() end
  keepActive(list, n)
  list[#list + 1] = { name = (name and name ~= "") and name or string.format(L["Profile %d"], #list + 1) }
  CDB().gearCustom = type(w) == "table" and w or specWeights(nil); CDB().gearCustomV = 2
  CDB().gearProfile = #list
  GV.SetSpec("custom")
  return #list
end
function GV.RenameProfile(i, name)
  local list = GV.Profiles()
  if list[i] and type(name) == "string" and name:match("%S") then list[i].name = name:sub(1, 40); tellWeights() end
end
-- the last one may go too (6.5.0-beta25): then no own weights, the spec in use goes back to the active spec
function GV.DeleteProfile(i)
  local list, n = GV.Profiles()
  if not list[i] then return false end
  if #list == 1 then
    wipe(list); CDB().gearProfile = 0; CDB().gearCustom = nil
    if CDB().gearSpec == "custom" then GV.SetSpec(nil) end
    return true
  end
  if i == n then
    table.remove(list, i)
    n = math.max(1, i - 1)
    CDB().gearCustom = list[n].w or specWeights(nil); list[n].w = nil
  else
    table.remove(list, i)
    if i < n then n = n - 1 end
  end
  CDB().gearProfile = n
  if CDB().gearSpec == "custom" then GV.SetSpec("custom") end
  return true
end

-- Pawn scale tags (user 29.11.: "Waere auch eine pawn Schnittstelle moeglich um Werte von pawn zu importieren?"): the text a player
-- copies out of Pawn, ( Pawn: v1: "Name": Strength=1.2, HitRating=10, ... ). Nothing of Pawn is used - only the text the player
-- pastes is read (Pawn itself is CC BY-NC-ND, CLAUDE.md). Hit, crit, dodge ... as 1 % values, as in our weights.
local PAWN_OUT = { str = "Strength", agi = "Agility", sta = "Stamina", int = "Intellect", spi = "Spirit", ap = "Ap", rap = "Rap",
  fap = "FeralAp", dpsmelee = "MainHandDps", dpsoh = "OffHandDps", speed = "MainHandSpeed", speedoh = "OffHandSpeed", dps = "RangedDps",
  wskill = "WeaponSkill", hit = "HitRating", crit = "CritRating", haste = "HasteRating", exp = "ExpertiseRating", spen = "SpellPenetration",
  sp = "SpellPower", heal = "Healing", mp5 = "Mp5", armor = "Armor", def = "DefenseRating", dodge = "DodgeRating", parry = "ParryRating",
  block = "BlockRating", bv = "BlockValue", fire = "FireSpellDamage", frost = "FrostSpellDamage", shadow = "ShadowSpellDamage",
  arcane = "ArcaneSpellDamage", nature = "NatureSpellDamage", holy = "HolySpellDamage", hp = "Health", hp5 = "Hp5", mana = "Mana" }
local PAWN_IN = { hit = "hit", crit = "crit", haste = "haste", expertise = "exp", spellhitrating = "hit", spellcritrating = "crit",
  spellhasterating = "haste", spelldamage = "sp", healingpower = "heal", attackpower = "ap", rangedattackpower = "rap", rangedap = "rap",
  feralattackpower = "fap", dps = "*dps", meleedps = "dpsmelee", meleespeed = "speed", speed = "speed", defense = "def", dodge = "dodge",
  parry = "parry", block = "block", hp = "hp", spellpen = "spen", manaregen = "mp5", firespellpower = "fire", frostspellpower = "frost",
  shadowspellpower = "shadow", arcanespellpower = "arcane", naturespellpower = "nature", holyspellpower = "holy" }
for k, v in pairs(PAWN_OUT) do PAWN_IN[v:lower()] = k end
PAWN_IN.onehanddps, PAWN_IN.twohanddps, PAWN_IN.meleespeed = "dpsmelee", "dpsmelee", "speed"
-- Pawn's stat names and values -> our weights (the higher where two names mean one stat); unknown names listed
local function fromPawn(values, w, unknown)
  local n = 0
  for k, v in pairs(values) do
    local key, val = type(k) == "string" and PAWN_IN[k:lower()], tonumber(v)
    if key and val then
      n = n + 1
      if key == "*dps" then w.dpsmelee = w.dpsmelee or val; w.dps = w.dps or val
      else w[key] = math.max(w[key] or val, val) end
    elseif unknown and val then unknown[#unknown + 1] = k end
  end
  for k, v in pairs(w) do if v == 0 then w[k] = nil end end
  return n
end

-- the live link to Pawn (6.5.0-beta22, user 29.11.: "bitte die pawn anbindung machen"): Pawn's public API ("Pawn API" in its Pawn.lua) -
-- PawnIsReady, PawnGetAllScalesEx, PawnGetAllStatValues - only when the player has Pawn; nothing of Pawn is shipped. Picks are
-- "pawn:<scale>" (gearSpec, gvOther). Every change in Pawn ends in PawnResetTooltips: then our weights are built again.
local pawnHooked, pawnRetry
local function pawnReady() return type(PawnIsReady) == "function" and PawnIsReady() and type(PawnGetAllStatValues) == "function" end
local function onPawnChange()
  local db = type(CDB()) == "table" and CDB()
  local inUse = db and (db.gearUsePawn or (type(db.gearSpec) == "string" and db.gearSpec:sub(1, 5) == "pawn:"))
  if not inUse and db and type(db.gvOther) == "table" then for k in pairs(db.gvOther) do if k:sub(1, 5) == "pawn:" then inUse = true end end end
  if inUse then W = nil; wipe(values); resetWorn(); wipe(alt)
    if pawnReady() then tellWeights() end -- (not from the retry while Pawn loads: a listener asking again would start the next one)
  end
end
GV._pawnChanged = onPawnChange -- (tests)
local function hookPawn()
  if pawnHooked or type(PawnResetTooltips) ~= "function" then return end
  pawnHooked = true
  hooksecurefunc("PawnResetTooltips", onPawnChange)
end
pawnWeights = function(name)
  hookPawn()
  if not pawnReady() then
    -- Pawn still loading: once more in a few seconds
    if type(PawnIsReady) == "function" and not pawnRetry and C_Timer and C_Timer.After then
      pawnRetry = true; C_Timer.After(5, function() pawnRetry = nil; onPawnChange() end)
    end
    return nil
  end
  -- (Pawn writes an error into the chat for a scale it does not have)
  if type(PawnDoesScaleExist) == "function" and not PawnDoesScaleExist(name) then return nil end
  local ok, vals = pcall(PawnGetAllStatValues, name)
  if not ok or type(vals) ~= "table" then return nil end
  local w = {}
  if fromPawn(vals, w) == 0 then return nil end
  w.dpsmelee, w.dpsoh = w.dpsmelee or 0, w.dpsoh or 0
  return w
end
-- Pawn's scale for one of our specs: the same name without the class ("Hunter: Beast Mastery" = "Beast Mastery"), English or
-- translated; a scale shown in Pawn wins over a hidden one
pawnScaleFor = function(spec)
  if not pawnReady() then pawnWeights(""); return nil end -- (pawnWeights: once more later)
  if type(PawnGetAllScalesEx) ~= "function" then return nil end
  local ok, list = pcall(PawnGetAllScalesEx)
  if not ok or type(list) ~= "table" then return nil end
  local a, b, hidden = spec:lower(), (L[spec] or spec):lower(), nil
  for _, sc in ipairs(list) do
    local n = (GV.NoClass(sc.LocalizedName or sc.Name or "") or ""):lower()
    if sc.Name and (n == a or n == b) then
      if sc.IsVisible then return sc.Name end
      hidden = hidden or sc.Name
    end
  end
  return hidden
end
function GV.UsePawn() return type(CDB()) == "table" and CDB().gearUsePawn and true or false end
function GV.SetUsePawn(v)
  if type(CDB()) ~= "table" then return end
  CDB().gearUsePawn = v and true or nil
  W = nil; wipe(values); resetWorn(); wipe(alt); tellWeights()
  if FLT.GearMarks and FLT.GearMarks.Refresh then FLT.GearMarks.Refresh() end
end
-- Pawn is there at all (the switch is only shown then)
function GV.HasPawn() return type(PawnCommon) == "table" and type(PawnGetAllStatValues) == "function" and type(PawnIsReady) == "function" end
-- the Pawn scale the weights in use come from, or nil
function GV.FromPawn() if not W then buildWeights() end return fromPawnScale end

-- the Pawn scales shown for this character: { key = "pawn:<name>", name = <shown name> }
function GV.PawnScales()
  local out = {}
  hookPawn()
  if not (pawnReady() and type(PawnGetAllScalesEx) == "function") then return out end
  local ok, list = pcall(PawnGetAllScalesEx)
  if not ok or type(list) ~= "table" then return out end
  for _, sc in ipairs(list) do
    if sc.IsVisible and sc.Name then out[#out + 1] = { key = "pawn:" .. sc.Name, name = GV.NoClass(sc.LocalizedName or sc.Name) } end
  end
  return out
end
pawnName = function(scale)
  if type(PawnGetScaleLocalizedName) == "function" then local ok, n = pcall(PawnGetScaleLocalizedName, scale); if ok and n then return n end end
  return scale
end

-- returns name, weights, unknown stat names - or nil and an error text
function GV.PawnParse(text)
  if type(text) ~= "string" then return nil, L["No Pawn scale found. Copy it in Pawn with \"Export\" and paste it here."] end
  local name, body = text:match('%(%s*Pawn%s*:%s*v%d+%s*:%s*"([^"]*)"%s*:%s*(.-)%s*%)')
  if not body then return nil, L["No Pawn scale found. Copy it in Pawn with \"Export\" and paste it here."] end
  local vals = {}
  for k, v in body:gmatch("([%a_][%w_]*)%s*=%s*(-?[%d%.]+)") do vals[k] = v end
  local w, unknown = {}, {}
  if fromPawn(vals, w, unknown) == 0 then return nil, L["No Pawn scale found. Copy it in Pawn with \"Export\" and paste it here."] end
  table.sort(unknown)
  return (name ~= "" and name or nil), w, unknown
end
function GV.PawnExport()
  local c, out = GV.CustomWeights(), {}
  for _, st in ipairs(FLT.GEAR_CUSTOM_STATS or {}) do
    local v, key = tonumber(c[st[1]]), PAWN_OUT[st[1]]
    if v and v ~= 0 and key then out[#out + 1] = key .. "=" .. (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", "")) end
  end
  return string.format('( Pawn: v1: "%s": %s )', (GV.ProfileName():gsub('"', "'")), table.concat(out, ", "))
end

-- the planner's spec drop-down: the class's three specs, the one in use (nil = active spec) and the active one
function GV.Specs()
  if not W then buildWeights() end
  local _, cls = UnitClass("player")
  local data = FLT.GEAR_WEIGHTS and FLT.GEAR_WEIGHTS[cls]
  local pick = type(CDB()) == "table" and CDB().gearSpec or nil
  return data and data.specs or {}, pick, autoTree
end
function GV.SetSpec(i)
  if type(CDB()) ~= "table" then return end
  CDB().gearSpec = i
  W = nil; wipe(values); resetWorn(); tellWeights()
  if FLT.GearMarks and FLT.GearMarks.Refresh then FLT.GearMarks.Refresh() end
  if FLT.QoL and FLT.QoL.BuffSpecChanged then FLT.QoL.BuffSpecChanged() end -- (buffs watched for one spec only, 6.13.0-beta2)
end

-- 6.23.0-beta7: class line, ranged hit and weapon speed of an item are asked right after each other - the last tooltip read is kept,
-- so the game builds it once per item (not kept while the client
-- has no data: "Retrieving item information")
local tipId, tipData
local function tipOf(id)
  if tipId == id then return tipData end
  local data = type(C_TooltipInfo) == "table" and C_TooltipInfo.GetItemByID and C_TooltipInfo.GetItemByID(id) or nil
  if data and data.lines and data.lines[1] and GetItemInfo and GetItemInfo(id) then tipId, tipData = id, data end
  return data
end
-- weapon speed is not in GetItemStats: read it once from the item's tooltip data
local function weaponSpeed(id)
  local s = speeds[id]
  if s ~= nil then return s or nil end
  s = false
  local data = tipOf(id)
  for _, line in ipairs(data and data.lines or {}) do
    local rt = FLT.Str(line.rightText) or ""
    local v = rt:match("(%d+[%.,]%d+)")
    if v and rt:find(SPEED or "Speed", 1, true) then s = tonumber((v:gsub(",", "."))); break end
  end
  speeds[id] = s
  return s or nil
end

-- ranged hit is not in GetItemStats (6.9.0-beta1, Discord haroooo 04.12.: Trueaim Gauntlets "Improves your chance to hit with
-- ranged weapons by 3.0%" - /dump C_Item.GetItemStats showed only the armor and "+1 Weapon Damage"): for hunters it is read once
-- from the item's tooltip and counts as hit (other classes do not gain from it). The line in the client's language (beta2, user
-- 04.12.: "Nur im englischen geht das?" - German / French / Spanish texts from Wowhead Forever; Portuguese is not known yet)
local RANGED_HIT = {
  "chance to hit with ranged weapons by ([%d%.,]+)%%",
  "Trefferchance mit Distanzwaffen um ([%d%.,]+)%%",
  "Augmente de ([%d%.,]+)[^%d%%]-%% vos chances de toucher avec les armes à distance", -- (any kind of space before the %)
  "Aumenta un ([%d%.,]+)[^%d%%]-%% tu probabilidad de golpear con armas a distancia",
}
local rangedHits = {}
-- returns the % (nil = none) and whether the tooltip could be read (false: the item's Value is not kept yet, beta3)
local function rangedHit(id)
  local v = rangedHits[id]
  if v ~= nil then return v or nil, true end
  if not (type(C_TooltipInfo) == "table" and C_TooltipInfo.GetItemByID) then return nil, true end -- (no such API: nothing to wait for)
  local data = tipOf(id)
  if not (data and data.lines and data.lines[1]) then return nil, false end -- no data yet: asked again next time
  v = false
  for _, line in ipairs(data.lines) do
    local t = FLT.Str(line.leftText) or ""
    for i = 1, #RANGED_HIT do
      local p = t:match(RANGED_HIT[i])
      if p then v = tonumber((p:gsub(",", "."))) or false; break end
    end
    if v then break end
  end
  rangedHits[id] = v
  return v or nil, true
end

-- class-only items ("Classes: Warlock"): no Value for other classes (user 23.10.: arrow on a warlock item for a priest)
local classPat
local function forMyClass(id)
  local ok = classOK[id]
  if ok ~= nil then return ok end
  local data = tipOf(id)
  if not (data and data.lines and data.lines[1]) then return true end -- no data yet: ask again later
  classPat = classPat or ("^" .. (type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$")
  ok = true
  for _, line in ipairs(data.lines) do
    local list = (FLT.Str(line.leftText) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match(classPat)
    if list then
      local _, cls = UnitClass("player")
      local m = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls] or UnitClass("player")
      local f = LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[cls]
      ok = false
      for name in list:gmatch("[^,]+") do
        name = name:match("^%s*(.-)%s*$")
        if name == m or name == f then ok = true; break end
      end
      break
    end
  end
  classOK[id] = ok
  return ok
end
GV.ForMyClass = forMyClass -- (UI/AllBossLoot.lua)

-- SimGear's weapon speed (6.2.6, Score.speedFactor): its spdmh / spdoh / spdrg = % of the weapon DPS value per second
-- above the kind's normalized speed, the speed clamped to what SimGear simmed for that kind
local SPEED_KIND = { twoHand = { 3.3, 2.8, 3.9 }, oneHand = { 2.4, 1.5, 2.9 }, dagger = { 1.7, 1.3, 1.9 }, ranged = { 2.8, 2.0, 3.2 } }
local function speedBonus(dpsValue, slot, id)
  local pct = (slot == 16 and W.spdmh) or (slot == 17 and W.spdoh) or (slot == 18 and W.spdrg)
  if not pct or pct == 0 or dpsValue <= 0 then return 0 end
  local sp = weaponSpeed(id)
  if not sp then return 0 end
  local kind = "ranged"
  if slot ~= 18 then
    local info = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    local _, _, _, loc, _, classID, subID
    if info then _, _, _, loc, _, classID, subID = info(id) end
    kind = (loc == "INVTYPE_2HWEAPON" and "twoHand") or (classID == 2 and subID == 15 and "dagger") or "oneHand"
  end
  local k = SPEED_KIND[kind]
  return dpsValue * pct / 100 * (math.min(math.max(sp, k[2]), k[3]) - k[1])
end

local function score(stats, slot, id, isWand)
  local total, dpsValue = 0, 0
  for k, v in pairs(stats) do
    local s = KEYS[k]
    if s and type(v) == "number" then
      local wk = s
      if s == "dps" then
        if slot == 17 and W.dpsoh then wk = "dpsoh"
        elseif (slot == 16 or slot == 17) and W.dpsmelee then wk = "dpsmelee"
        elseif isWand and W.dpswand then wk = "dpswand" end
      end
      local w = W[wk] or 0
      -- Forever has one hit and one crit for melee and spells (as Gear Judge): "spell hit" / "spell crit" on an item
      -- count at the higher weight too (6.1.6, Discord 06.11.: an Enhancement Shaman's spell crit counted 5.3 instead
      -- of 40.5 per 1 %; also for own weights)
      if s == "hit" or s == "shit" then w = math.max(W.hit or 0, W.shit or 0)
      elseif s == "crit" or s == "scrit" then w = math.max(W.crit or 0, W.scrit or 0) end
      -- spell power also heals: it counts with the higher of the two weights, not with both (Discord Nimair 05.11.:
      -- the leveling healer weights have both, and spell power counted 43.6 + 20)
      if k == "ITEM_MOD_SPELL_POWER_SHORT" then w = math.max(w, W.heal or 0) end
      if w > 0 then
        local val = RATING[s] and v / RATING[s] or v
        if slot == 17 and s == "dps" and wk ~= "dpsoh" then val = val * 0.5 end
        total = total + val * w
        if s == "dps" then dpsValue = dpsValue + val * w end
      end
    end
  end
  -- weapon speed: the main hand's weight for the main hand, the off hand's own one (speedoh) for the off hand
  -- (6.2.3, Discord Jax 09.11.: the main-hand speed weight counted for the off hand too)
  -- a negative weight = fast weapons are better: |weight| x (4.0 - speed), as Gear Judge does (6.2.5, own weights)
  local wsp = (slot == 16 and W.speed) or (slot == 17 and W.speedoh) or 0
  if wsp ~= 0 and stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT then
    local sp = weaponSpeed(id)
    if sp then total = total + (wsp > 0 and sp * wsp or -wsp * math.max(0, 4 - sp)) end
  end
  return total + speedBonus(dpsValue, slot, id)
end

-- Value of an enchant / armor kit / ... (FLT.ENCHANTS stats) on the item in a slot; nil = no Value (procs and
-- other effects). Percent values become ratings, flat weapon damage becomes DPS with the weapon's speed.
local estats = {} -- reused
function GV.EnchantValue(eid, slot, itemID)
  local e = FLT.ENCHANTS and FLT.ENCHANTS[eid]
  if not e or e[3] then return nil end
  if not W then buildWeights() end
  if not W then return nil end
  wipe(estats)
  for k, v in pairs(e[2]) do
    local pk = k:match("^PCT_(.+)$")
    if pk then
      local s = KEYS[pk]; estats[pk] = (estats[pk] or 0) + v * (s and RATING[s] or 1)
    elseif k == "WEAPON_DAMAGE" then
      local sp = itemID and weaponSpeed(itemID)
      if sp and sp > 0 then estats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT = (estats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT or 0) + v / sp end
    elseif KEYS[k] then estats[k] = (estats[k] or 0) + v end
  end
  local cid, sub
  if itemID and GetItemInfoInstant then cid, sub = select(6, GetItemInfoInstant(itemID)) end
  return score(estats, slot, itemID, cid == 2 and sub == 19)
end

local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
-- value of an item in a slot; nil while the client has no data for it yet
local function itemValue(id, slot, link)
  if not W then buildWeights() end
  if not W or not getStats then return nil end
  local cache = values[slot]
  if not cache then cache = {}; values[slot] = cache end
  -- by link when there is one: a worn "of the Eagle" item has stats its bare item ID lacks
  local key = link or id
  local v = cache[key]
  if v then return v end
  if not (GetItemInfo and GetItemInfo(id)) then return nil end
  local stats = getStats(link or ("item:" .. id))
  if not stats then return nil end
  local _, _, _, _, _, cid, sub = GetItemInfoInstant(id)
  v = score(stats, slot, id, cid == 2 and sub == 19)
  if select(2, UnitClass("player")) == "HUNTER" then -- (the client's stats table is left as it is)
    local rh, known = rangedHit(id)
    if rh then v = v + rh * math.max(W.hit or 0, W.shit or 0) end
    if not known then return v, true end -- tooltip not loaded yet: not cached (2nd value = open), so the ranged hit is not lost
  end
  cache[key] = v
  return v
end

-- the item's own stats only: the enchant is taken out of the link (user 23.10.), its random bonus stays
local function bare(link) return type(link) == "string" and (link:gsub("(item:%d+):%d*", "%1:0", 1)) or nil end
local function wornValue(slot)
  local v = worn[slot]
  if v ~= nil then return v end
  local link = GetInventoryItemLink("player", slot)
  if not link then worn[slot] = 0; return 0 end
  link = bare(link)
  local id = tonumber(link:match("item:(%d+)"))
  local open
  if id then v, open = itemValue(id, slot, link) else v = nil end
  if v and not open then worn[slot] = v end
  return v
end


local function slotFor(loc, slots)
  if loc == "INVTYPE_WEAPONOFFHAND" then return 17 end
  return slots[1]
end

-- Set bonuses (6.2.2, user 09.11.: "kann der gearplaner auch set-boni einberechnen?"): Data/ItemSets.lua lists the
-- sets with plain stat bonuses (from the client). Putting an item on can lose a bonus of the worn set (3/5 -> 2/5) or
-- complete one: the Value of the bonuses before and after counts into the change. Procs are not in the data.
local setWorn -- [setID] = pieces worn; nil = count again (gear changed)
GV._setWorn = function() setWorn = nil end
local function wornSets()
  if setWorn then return setWorn end
  setWorn = {}
  local S = FLT.ITEM_SETS
  if not (S and GetInventoryItemID) then return setWorn end
  for slot = 1, 19 do
    local id = GetInventoryItemID("player", slot)
    local set = id and S.items[id]
    if set then setWorn[set] = (setWorn[set] or 0) + 1 end
  end
  return setWorn
end
local sstats = {} -- reused
local function bonusValue(set, pieces)
  local list = FLT.ITEM_SETS.bonus[set]
  if not list or pieces < 2 then return 0 end
  wipe(sstats)
  for _, b in ipairs(list) do
    if b[1] <= pieces then
      for k, v in pairs(b[2]) do
        local pk = k:match("^PCT_(.+)$")
        if pk then local st = KEYS[pk]; sstats[pk] = (sstats[pk] or 0) + v * (st and RATING[st] or 1)
        else sstats[k] = (sstats[k] or 0) + v end
      end
    end
  end
  return score(sstats, 0, nil, false)
end
-- change of the set bonuses when the item `id` replaces the worn items in `slots` (nil = nothing)
local function setDelta(id, slots)
  local S = FLT.ITEM_SETS
  if not S then return 0 end
  local newSet = S.items[id]
  local old = {}
  for _, sl in ipairs(slots) do
    local w = GetInventoryItemID and GetInventoryItemID("player", sl)
    local set = w and S.items[w]
    if set then old[set] = (old[set] or 0) + 1 end
  end
  if not newSet and not next(old) then return 0 end
  local counts, d = wornSets(), 0
  local touched = {}
  if newSet then touched[newSet] = true end
  for set in pairs(old) do touched[set] = true end
  for set in pairs(touched) do
    local before = counts[set] or 0
    local after = before - (old[set] or 0) + (set == newSet and 1 or 0)
    if after ~= before then d = d + bonusValue(set, after) - bonusValue(set, before) end
  end
  return d
end

-- Two-hander worn, one-hand item looked at (6.4.0-beta4, user 27.11.: "als hunter eine zweihandwaffe ... vergleichen gegen 2x
-- 1-hand waffe"): the item alone against the whole two-hander could only lose. The best partner for the other hand from the bags
-- (a second one-hand weapon for dual wielders, else a shield / held item; for an off-hand item a main-hand weapon) makes a pair,
-- and the pair is compared with the two-hander. Bags and bank (6.4.0-beta5, user 27.11.: "es sollte auch die bank geprueft werden"):
-- the bank from Core.lua's snapshot of the last bank visit (FLT.bankItems, item IDs only - a random suffix there counts without
-- its stats); listed again after bag / bank changes, only when such a comparison is asked for.
local OH_LOC = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }
local HAND_LOC = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local bagHands, bagDirty = {}, true -- { id, link, loc } of one-hand weapons, shields and held items in the bags
local getNumSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
local getBagLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
local function bagList()
  if not bagDirty then return bagHands end
  bagDirty = false
  wipe(bagHands)
  if not (getNumSlots and getBagLink) then return bagHands end
  for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
    for i = 1, tonumber(getNumSlots(bag)) or 0 do
      local link = getBagLink(bag, i)
      if FLT.Str then link = FLT.Str(link) end
      local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
      local loc = id and select(4, GetItemInfoInstant(id))
      if loc and HAND_LOC[loc] then bagHands[#bagHands + 1] = { id = id, link = bare(link), loc = loc } end
    end
  end
  local altItems = Who.Items and Who.Items() -- another character planned for: his saved bags and bank instead (beta5)
  if altItems then wipe(bagHands); bagDirty = true end
  for id in pairs(altItems or FLT.bankItems or {}) do
    local loc = type(id) == "number" and select(4, GetItemInfoInstant(id))
    if loc and HAND_LOC[loc] then bagHands[#bagHands + 1] = { id = id, loc = loc, bank = true } end
  end
  return bagHands
end
local function dualWield()
  if not (FLT.CanDualWield and FLT.CanDualWield()) then return false end
  if IsPlayerSpell and not (Who.Active and Who.Active()) then return IsPlayerSpell(674) and true or false end -- Dual Wield (warriors / hunters learn it at 20)
  return (UnitLevel and UnitLevel("player") or 0) >= 20
end
-- can an item of this kind go into the hand (16 main, 17 off)?
local function fits(loc, hand, dw)
  if hand == 16 then return loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONMAINHAND" end
  if loc == "INVTYPE_SHIELD" or loc == "INVTYPE_HOLDABLE" then return true end
  return dw and (loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND") or false
end
-- the best pair with the item: value, the partner's ID (nil = none in bags / bank), the hand the partner goes to, true when
-- the partner lies in the bank
local function bestPair(id, loc, link, only) -- only = 16 / 17: the item in this hand
  local dw = dualWield()
  local best, bestP, bestHand, bestBank
  for _, hand in ipairs({ 16, 17 }) do
    if fits(loc, hand, dw) and (not only or hand == only) then
      local v = itemValue(id, hand, link)
      if v then
        local other = hand == 16 and 17 or 16
        local pv, pid, pbank = 0, nil, nil
        for _, e in ipairs(bagList()) do
          if fits(e.loc, other, dw) and (e.id ~= id or ((Who.ItemCount and Who.ItemCount(e.id)) or (GetItemCount and GetItemCount(e.id, true)) or 0) >= 2) then
            local _, _, _, l2, _, c2, s2 = GetItemInfoInstant(e.id)
            if FLT.GearCanUse(l2, c2, s2) and forMyClass(e.id) then
              local ev = itemValue(e.id, other, e.link)
              if ev and ev > pv then pv, pid, pbank = ev, e.id, e.bank end
            end
          end
        end
        if not best or v + pv > best then best, bestP, bestHand, bestBank = v + pv, pid, other, pbank end
      end
    end
  end
  return best, bestP, bestHand, bestBank
end
GV._bagDirty = function() bagDirty = true end -- tests

-- Value of an item and the change against what is worn: value, delta (nil = no data yet / not gear). With the link the
-- random bonus counts (user 05.11.: "... of the Bear" in the bags was valued without its stats - always a downgrade)
-- only (6.23.0-beta5, Discord venrpg 07.12.2026: the main hand's list showed what a weapon gains in the off hand): 16 / 17 = a one-hand
-- weapon is valued for this hand and compared with what is worn there; nil = the hand where it gains most
function GV.Upgrade(id, link, only)
  local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
  local slots = loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]
  if not slots then return nil end
  -- gear the class cannot use has no Value (6.2.17, Discord djmarscomet 24.11.: the tracker marked a two-handed mace as an
  -- upgrade for a hunter - the tooltip and the bag marks checked it, the tracker / History did not)
  if FLT.GearCanUse and not FLT.GearCanUse(loc, cid, sub) then return nil end
  local slot = slotFor(loc, slots)
  link = link and tonumber(link:match("item:(%d+)")) == id and bare(link) or nil
  local v = itemValue(id, slot, link)
  if not v or not forMyClass(id) then return nil end
  for _, s in ipairs(slots) do
    if GetInventoryItemID and GetInventoryItemID("player", s) == id then return v, 0, true end
  end
  -- a two-hander worn: a one-hand item is compared as a pair with the best partner from the bags (6.4.0-beta4, see bestPair);
  -- 8th value = the partner's ID (nil = none), 9th = its hand. An off-hand item without a main-hand partner has nothing to
  -- compare with - it would always be "slot empty" (user 06.11.: every shield an upgrade): no Value
  if HAND_LOC[loc] then
    local mh = GetInventoryItemID and GetInventoryItemID("player", 16)
    if mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON" then
      local pair, partner, hand, inBank = bestPair(id, loc, link, loc == "INVTYPE_WEAPON" and (only == 16 or dualWield()) and only or nil)
      if not pair or (OH_LOC[loc] and not partner) then return v end
      local base2 = wornValue(16)
      if not base2 then return v end
      return pair, pair - base2, false, base2, nil, setDelta(id, { 16, 17 }), true, partner, hand, inBank
    end
  end
  local base, replaced, cover
  if loc == "INVTYPE_2HWEAPON" then
    -- shield tanks (Protection warriors and paladins) need the shield: a two-hander is no upgrade for them (6.2.5,
    -- Discord 11.11., as Gear Judge does) - unless they wear one already
    local _, cls = UnitClass("player")
    if (cls == "WARRIOR" or cls == "PALADIN") and GV.SpecName() == "Protection" then
      local mh = GetInventoryItemID and GetInventoryItemID("player", 16)
      if not (mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON") then return v end
    end
    local a, b = wornValue(16), wornValue(17)
    base = a and b and (a + b); cover = { 16, 17 }
  elseif only and loc == "INVTYPE_WEAPON" and (only == 16 or dualWield()) then
    v, base, replaced, cover = itemValue(id, only, link), wornValue(only), only, { only }
    if not v then return nil end
  elseif #slots == 2 and (loc ~= "INVTYPE_WEAPON" or (FLT.CanDualWield() and select(6, GetItemInfoInstant(GetInventoryItemID("player", 17) or 0)) == 2)) then
    local a, b = wornValue(slots[1]), wornValue(slots[2])
    if a and b then
      -- the item is valued for each slot it can go to: main hand and off hand weigh weapon DPS very differently (6.2.3,
      -- Discord Jax 09.11.: a weaker dagger was valued as a main hand against the worn off-hand dagger -> "Upgrade 70%").
      -- It replaces where it gains most - in Value, not in % of the slot (6.2.5: a strong main hand was compared with a
      -- weak off hand, whose small Value made any gain a big %); rings / trinkets (same gain): the weaker worn one.
      local va, vb = itemValue(id, slots[1], link), itemValue(id, slots[2], link)
      if not (va and vb) then return v end
      local useA
      if a <= 0 or b <= 0 then useA = a <= 0
      else
        local ga, gb = va - a, vb - b
        useA = ga > gb or (ga == gb and a <= b)
      end
      if useA then v, base, replaced = va, a, slots[1] else v, base, replaced = vb, b, slots[2] end
      cover = { replaced } -- named in the tooltip
    end
  else
    base = wornValue(slot); cover = { slot }
  end
  if not base then return v end
  -- 7th value (6.2.13-beta9, user 20.11.: warlock, every item "slot empty"): something IS worn there - its Value is just 0
  -- (Geared Forever gives casters no armor weight, so plain white armor counts nothing)
  local wornThere = false
  for _, s in ipairs(cover or {}) do if GetInventoryItemLink("player", s) then wornThere = true end end
  -- the delta is the item alone; 6th value: what set bonuses add / take on top (shown as an own tooltip line)
  return v, v - base, false, base, replaced, setDelta(id, cover), wornThere
end

-- the Value of everything worn, active set bonuses included; nil while an item has no data yet
local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 } -- no shirt, no tabard
local function gearTotal()
  if gearSum then return gearSum end
  local t = 0
  for _, s in ipairs(GEAR_SLOTS) do
    local v = wornValue(s)
    if not v then return nil end
    t = t + v
  end
  if FLT.ITEM_SETS then for set, n in pairs(wornSets()) do t = t + bonusValue(set, n) end end
  gearSum = t
  return t
end
GV.Total = gearTotal
-- "2.4" / "2,4" (the client's decimal separator), from 10 % on without decimals
function GV.Pct(p)
  p = tonumber(p) or 0
  local s = string.format(p >= 9.95 and "%.0f" or "%.1f", p)
  local sep = type(DECIMAL_SEPERATOR) == "string" and DECIMAL_SEPERATOR or "."
  return sep ~= "." and (s:gsub("%.", sep)) or s
end

-- What players see is the change in % of the whole gear's Value (6.2.5, user 11.11.: "vergleich zum gesamten gear";
-- before it was % of the replaced item, so a weak worn item made every small gain huge): kind, pct
-- kind: "up" / "down" / "same" / "new" (nothing worn there, or it has no value) / "worn"; nil = no data yet;
-- third value: the slot compared with when there are two (rings, trinkets, dual wield)
-- 4th / 5th value: kind and % with the set bonuses it loses or completes (user 09.11.: the arrows stay for the item
-- alone - "theoretically better", worth taking along - and the tooltip shows the set line too); nil = no set change
local function kindOf(d, tot)
  local pct = d / tot * 100
  if pct >= 0.1 then return "up", pct elseif pct <= -0.1 then return "down", -pct end
  return "same"
end
function GV.Change(id, link, only)
  local v, d, equipped, base, replaced, sd, wornThere, partner, hand, inBank = GV.Upgrade(id, link, only)
  if not v then return nil end
  if equipped then return "worn" end
  if not d then return nil end
  local tot = gearTotal()
  if not base or base <= 0 then
    -- nothing (of Value) worn there: "new", with the % when there is other gear to compare with
    -- 9th value: an item is worn there, it only has no Value (not "slot empty")
    -- beta20 (user 07.12.2026: "bei slot empty soll das auch so angezeigt werden, anstatt 'about the same value'"): an EMPTY slot -
    -- any item is one more, also one without Value for this spec (no %); only a worn item without Value against another one is "same"
    if v <= 0 then if wornThere then return "same" end return "new" end
    return "new", tot and tot > 0 and v / tot * 100 or nil, nil, nil, nil, nil, nil, nil, wornThere
  end
  if not tot or tot <= 0 then return nil end
  local kind, pct = kindOf(d, tot)
  local sKind, sPct
  if sd and sd ~= 0 then sKind, sPct = kindOf(d + sd, tot) end
  -- 7th / 8th value (6.2.13): the same change in % of the replaced item (QoL "Gear Value shows": item against item / both)
  -- 10th / 11th value (6.4.0-beta4): a two-hander worn - the off-hand partner of the pair from the bags and its hand, or
  -- false when a one-hand weapon was compared alone (no partner)
  local pairNote = nil
  if hand then pairNote = partner or false end
  return kind, pct, kind == "up" and replaced or nil, sKind, sPct, sd, math.abs(d) / base * 100,
    sd and sd ~= 0 and math.abs(d + sd) / base * 100 or nil, nil, pairNote, hand, inBank
end

-- own arrows (tools/art/arrows.py); the client's Arrow-Up-Up was tiny and odd in the tooltip (beta10)
local ASSET = (FLT.UI and FLT.UI.ASSET_ROOT) or FLT.ASSET_ROOT or "Interface\\AddOns\\OneForAll\\Assets\\"
local OFA = "|cffc8961eOFA|r "  -- dark yellow (user 16.10.)
-- 6.5.0-beta18 (user 29.11.: "Tooltip von Pawn besser ... OFA weg lassen, stattdessen den jeweiligen spec ... in klassenfarbe ... der pfeil
-- von pawn ... das wort Upgrade kann dann auch weg"): "<spec or profile>: <arrow> +35%"; up = the client's own bag upgrade arrow
-- (atlas bags-greenarrow, in the Forever client - nothing of Pawn), down = our red arrow
-- beta10 (user 06.12.2026: "die gleichen pfeile verwenden nur unterschiedliche farben im tooltip"): the client's arrow exists in
-- green only, so both are our own pair of ONE shape now (tools/art/arrows.py tip_arrow) - green: the spec in use, blue: another spec;
-- 12 px (beta11, user: "die pfeile sind mir zu gross" at 16 - the picture fills its whole square, the client's arrow had a margin)
local UP = "|T" .. ASSET .. "icon_tip_up_green:12:12:0:0|t"
local DOWN = "|T" .. ASSET .. "icon_arrow_down:16:16:0:0|t"
GV.UP, GV.DOWN = UP, DOWN
-- blue: an upgrade for a spec that is not in use, against its gear set (6.11.0-beta9, user 06.12.2026: "da ist der pfeil aber nicht
-- blau") - the same arrow as on the bag item
local UP_BLUE = "|T" .. ASSET .. "icon_tip_up_blue:12:12:0:0|t"
local nameLine -- (below)
-- while the Gear Planner plans for another character his name comes first (beta6: "Smoergi Temp - Beast Mastery")
local function who()
  local d = Who.Data and Who.Data()
  local n = GV.DisplayName() or "OneForAll"
  if d then n = (FLT.ShowName(Who.key, d) or "?") .. " - " .. n end -- first and surname (6.15.0-beta2)
  local base = baseGear and GV.Base() -- (the Gear Planner plans for a gear set: say so, 6.21.0-beta4)
  return nameLine(n, base and string.format(L["set: %s"], base) or nil)
end
-- "OFA <gold star> Wishlist" in item tooltips (user 03.11.), the star tinted like the wishlist star
GV.WISH = OFA .. "|T" .. ASSET .. "icon_star:16:16:0:0:64:64:0:64:0:64:255:209:64|t " -- the word "Wishlist" is added where shown (translated)
-- tooltip: green "<spec>: <arrow> +30%", red "<spec>: <arrow> -12%" (Pawn's look since 6.5.0-beta18; before "OFA Upgrade: 30%");
-- Quality of Life switch "gearValue", on by default (user 16.10.)
local function drawLine(tt, id, itemLink, label, compact, blue)
  local up, ur, ug, ub = UP, 0.25, 1, 0.25
  if blue then up, ur, ug, ub = UP_BLUE, 0.45, 0.72, 1 end
  local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
  if not (loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]) or not FLT.GearCanUse(loc, cid, sub) then return end
  local kind, pct, slot, sKind, sPct, sd, iPct, siPct, wornThere, partner, hand, inBank = GV.Change(id, itemLink)
  local mode = FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("gvMode") or "overall"
  -- with two slots (rings, trinkets, dual wield): which worn item it is compared with (user 17.10.)
  -- only for upgrades: a downgrade replaces nothing (user 22.10.)
  local link = kind == "up" and slot and GetInventoryItemLink("player", slot)
  local which = link and (link:match("%[(.-)%]") or (GetItemInfo and GetItemInfo(link))) -- (a gear set's item is a bare item string)
  which = which and ("  |cffb0b0b0" .. string.format(L["(replaces %s)"], which) .. "|r") or ""
  -- two-hander worn (6.4.0-beta4): with which item from the bags the pair was compared, or that it was compared alone
  if partner then
    local pn = (GetItemInfo and GetItemInfo(partner)) or ("item:" .. partner)
    if inBank then pn = string.format(L["%s from your bank"], pn) end
    which = "  |cffb0b0b0" .. string.format(hand == 16 and L["(with %s in the main hand, against your two-hander)"] or L["(with %s in the off hand, against your two-hander)"], pn) .. "|r"
  elseif partner == false then
    which = "  |cffb0b0b0" .. L["(alone against your two-hander - nothing for the other hand in your bags or bank)"] .. "|r"
  end
  local function note(extra)
    if compact then return end -- the other specs: one line each
    local t = extra and extra:gsub("^%s+", "")
    if t and t ~= "" then tt:AddLine("      " .. t, 0.69, 0.69, 0.69, true) end -- wraps to the tooltip width
  end
  -- ip: % of the replaced item; mode "item" shows it instead, "both" first with the whole gear's in brackets (6.2.13)
  local function line(k, p, extra, ip, lab)
    lab = lab or label
    -- only an upgrade or a downgrade has a line ("same" has no %: with "Both" it asked GV.Pct(nil) - 6.2.14-beta2, user 22.11.)
    if (k ~= "up" and k ~= "down") or not p then return end
    local shown, more = p, ""
    if ip and mode == "item" then shown = ip
    elseif ip and mode == "both" then shown, more = ip, " " .. string.format(L["(overall %s%%)"], GV.Pct(p)) end
    if k == "up" then tt:AddLine(lab .. up .. "+" .. GV.Pct(shown) .. "%" .. more, ur, ug, ub)
    elseif k == "down" then tt:AddLine(lab .. DOWN .. " -" .. GV.Pct(shown) .. "%" .. more, 1, 0.3, 0.3) end
    -- the grey note in brackets on its own line below (6.4.0-beta5, user 27.11.: "sonst wird der tooltip so gross")
    note(extra)
  end
  local noValue = baseGear and L["(the set's item has no value for you)"] or L["(worn item has no value for you)"]
  if kind == "new" then
    -- no "item against item" here: against a Value of 0 there is no %; the whole gear's % when there is one
    if pct then line("up", pct, "  |cffb0b0b0" .. (wornThere and noValue or L["(slot empty)"]) .. "|r")
    else tt:AddLine(label .. up .. " " .. (wornThere and noValue or L["(slot empty)"]), ur, ug, ub) end
    return
  end
  -- about as good as the worn item (less than 0.1 % of the whole gear): a grey line instead of none, so it is clear it was
  -- compared (6.2.14-beta6, Discord 21.11.: "wieso diese items nicht verglichen werden" - Crimson Silk Vest against
  -- Violet Sorcerer's Robes, -5 Intellect / +3 spell power)
  if kind == "same" then tt:AddLine(label .. (baseGear and L["About the same value as the set's item"] or L["About the same value as your worn item"]), 0.7, 0.7, 0.7); return end
  line(kind, pct, which, iPct)
  -- set bonuses (6.2.2, user 09.11.): a second line with the bonus it loses / completes, e.g. green "Upgrade: 8%" and
  -- red "Downgrade: 5% (set bonus lost)" - the item itself is better, worn now it costs the bonus
  -- the same item counting the set bonus: indented, the reason first and no spec name (6.5.0-beta21, user 29.11.: "zwei eintraege
  -- von uns ... mit unterschiedlichen werten" - with the spec name it looked like a second spec)
  if sKind and not compact then
    line(sKind, sPct, nil, siPct, "    |cffb0b0b0" .. (sd < 0 and L["(set bonus lost)"] or L["(with set bonus)"]) .. "|r ")
  end
end

-- the other specs / own weight profiles shown under the line (6.5.0-beta19, user 29.11.: "show other specs als dropdown ... standard ist
-- immer der aktive ... dann alle zur auswahl die angelegt sind"): keys "s1"-"s3" (the class's specs) and "p1".. (profiles), chosen per
-- character in OneForAllCharDB.gvOther; the active one is always the first line and not repeated
function GV.ActiveKey()
  if not W then buildWeights() end
  local pick = type(CDB()) == "table" and CDB().gearSpec
  if pick == "custom" then local _, cur = GV.Profiles(); return "p" .. cur end
  if type(pick) == "number" then return "s" .. pick end
  if type(pick) == "string" and pick:sub(1, 5) == "pawn:" and specName == "Pawn" then return pick end
  return autoTree and ("s" .. autoTree) or nil
end
function GV.OtherSpecs()
  local out = {}
  local specs = GV.Specs()
  for i, sp in ipairs(specs) do out[#out + 1] = { key = "s" .. i, label = L[sp.name] } end
  for i, pr in ipairs((GV.Profiles())) do out[#out + 1] = { key = "p" .. i, label = pr.name } end
  for _, sc in ipairs(GV.PawnScales()) do out[#out + 1] = { key = sc.key, label = sc.name, pawn = true } end
  return out
end
-- runs fn with the weights of another spec / profile (their own caches; the active one is untouched)
-- set (6.11.0-beta7): a GV.Sets() entry - compared with that gear set's items instead of what is worn (caches per spec and set)
function GV.WithSpec(key, fn, set)
  if not W then buildWeights() end
  local pick = tonumber(key:match("^s(%d)$")) or (key:sub(1, 5) == "pawn:" and key) or nil
  local pn = tonumber(key:match("^p(%d+)$"))
  if pn then
    local list, cur = GV.Profiles()
    pick = list[pn] and (pn == cur and CDB().gearCustom or list[pn].w)
    if type(pick) ~= "table" then return end
  end
  if not pick then return end
  local ck = set and (key .. "@" .. set.name) or key
  local c = alt[ck]
  if not c then
    c = { values = {}, worn = {} }
    c.W, c.name = weightsFor(pick)
    if not c.W then return end
    alt[ck] = c
  end
  if c.gen ~= GV.gen then wipe(c.worn); c.gearSum = nil; c.setWorn = nil; c.gen = GV.gen end
  local sW, sN, sV, sWo, sS, sB, sSW = W, specName, values, worn, gearSum, baseGear, setWorn
  W, specName, values, worn, gearSum = c.W, c.name, c.values, c.worn, c.gearSum
  if set then baseGear, setWorn = GV.SetGear(set), c.setWorn end
  local ok = pcall(fn)
  c.gearSum = gearSum
  if set then c.setWorn = setWorn end
  W, specName, values, worn, gearSum, baseGear, setWorn = sW, sN, sV, sWo, sS, sB, sSW
  return ok
end
-- "Hunter: Beast Mastery" -> "Beast Mastery": Pawn's scale names start with the class (6.5.0-beta23, user 29.11.: "schoener waere es ohne
-- das Hunter sonst wird der tooltip so lange"); only the player's own class is cut off
local function noClass(name)
  local loc = UnitClass("player")
  if type(name) == "string" and type(loc) == "string" and loc ~= "" and name:sub(1, #loc + 2) == loc .. ": " then return name:sub(#loc + 3) end
  return name
end
GV.NoClass = noClass
-- note: grey, in brackets behind the name (the gear set a line compares with)
nameLine = function(name, note)
  name = noClass(name)
  local _, cls = UnitClass("player")
  local c = cls and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[cls]
  local hex = c and (c.colorStr or string.format("ff%02x%02x%02x", (c.r or 1) * 255, (c.g or 1) * 255, (c.b or 1) * 255)) or "ffc8961e"
  return "|c" .. hex .. name .. (note and ("|r |cffb0b0b0(" .. note .. ")|r|c" .. hex) or "") .. ":|r "
end
-- ===== Gear sets (6.11.0-beta13, user 06.12.2026) =====
-- OUR OWN gear sets (Armory > Gear Sets, UI/GearSets.lua). beta7-beta12 hung specs on the sets of the game's equipment manager; user
-- 21:59: "je laenger ich mich damit beschaeftige desto weniger gefaellt mir der gearplanner von blizzard ... das ganze selbst planen" -
-- decided: only items the player owns, an Equip button, the link to the game's manager removed.
-- OneForAllCharDB.gearSets = { { name, icon, specs = { [key] = true }, items = { [slot] = item string / false } }, ... } (keys as
-- GV.OtherSpecs). EMPTY MEANS EMPTY (beta15, user 07.12.2026: "ich will B, das macht item-rack auch so. leer soll leer sein"): a
-- slot without an item is a slot the set wears nothing on - compared with "nothing", taken off by Equip, and the set only counts
-- as worn when the character has nothing there either (beta13-14: such a slot was left alone and the worn item counted).
-- A (set, spec) pair is one tooltip line that compares with the SET's item in the slot - it replaces "Show other specs"
-- as soon as one set has a spec; the spec in use is always compared with what is worn. A bag item that is an upgrade only for such
-- a pair gets a blue arrow (GV.OtherUp, GearMarks). The Gear Planner can compare with a pair (GV.SetBase). Only for the logged-in
-- character (not while planning for another one).
local pairList, pairGen
local SET_SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 } -- the character window's order; no shirt, no tabard
GV.SET_SLOTS = SET_SLOTS
local ICON_SLOTS = { 16, 5, 1, 18, 7 }
local function setDB(create)
  local db = OneForAllCharDB
  if type(db) ~= "table" then return nil end
  local t = db.gearSets
  if type(t) ~= "table" then if not create then return nil end t = {}; db.gearSets = t end
  -- beta7-beta12 kept [name] = { specs, items } for the game's sets: they become sets of ours
  if next(t) ~= nil and t[1] == nil then
    local list = {}
    for name, e in pairs(t) do
      if type(name) == "string" and type(e) == "table" then
        list[#list + 1] = { name = name, specs = type(e.specs) == "table" and e.specs or {}, items = type(e.items) == "table" and e.items or {} }
      end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    t = list; db.gearSets = t
  end
  return t
end
local EMPTY = {}
local fixHands -- (below, at GV.PutItem)
local syncLinks, linksSynced -- (below)
-- the played character's sets, also while the Gear Planner plans for another one (6.23.0-beta3: the bags are still his - the bag mark, the
-- bags full helper and the question before selling must know them)
local function ownSets()
  local t = setDB()
  if t and not (Who.Data and Who.Data()) then
    fixHands(t)
    if not linksSynced then linksSynced = true; linksSynced = syncLinks(t) end
  end
  return t or EMPTY
end
function GV.Sets()
  if Who.Data and Who.Data() then return EMPTY end
  return ownSets()
end
-- something about the sets changed: the pairs, every Value that compares with a set, the arrows; listeners (the Gear Sets page)
local setWatch = {}
function GV.OnSets(fn) setWatch[#setWatch + 1] = fn end
-- a set as GearValue compares with it: every slot of sets, its item string or false (empty)
local gearOf = setmetatable({}, { __mode = "k" })
function GV.SetGear(set)
  local t = gearOf[set]
  if not t then
    t = {}
    for _, slot in ipairs(SET_SLOTS) do t[slot] = set.items[slot] or false end
    gearOf[set] = t
  end
  return t
end
local inSet -- [item sig without bonus IDs] = { its strings } for every item of a set (the bag mark); nil = list again
local function setsChanged()
  wipe(gearOf)
  pairList = nil; inSet = nil; W = nil; GV.gen = (GV.gen or 0) + 1
  if FLT.GearMarks and FLT.GearMarks.Refresh then FLT.SafeCall("GearMarks", FLT.GearMarks.Refresh) end
  for _, fn in ipairs(setWatch) do FLT.SafeCall("GearSets", fn) end
  if FLT.InfoBar and FLT.InfoBar.Refresh then FLT.InfoBar.Refresh("gearsets") end
end
GV.Changed = setsChanged -- (UI/RidingGear.lua: its items count like a set's)
-- the item string of a link (enchant and random suffix stay in it)
local function itemString(link) return type(link) == "string" and link:match("item:[%-%d:]+") or nil end
-- the same item, whatever its enchant: item ID, random suffix and bonus IDs. 6.22.0-beta1 (Discord venrpg: two "Sergeant's Warhammer", of
-- Magic and of Healing, were one item for the gear sets): the Forever client keeps "of ..." in the bonus IDs (item string: field 13 = how
-- many, then the IDs - as AHScan.lua reads them), the suffix field is empty. 2nd value: without the bonus IDs
local function itemSig(link)
  if type(link) ~= "string" then return nil end
  local id, suf, rest = link:match("item:(%d+):[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:(%-?%d*)([%-%d:]*)")
  if not id then id = link:match("item:(%d+)") end
  if not id then return nil end
  local plain = id .. ":" .. ((suf and suf ~= "0") and suf or "")
  local nb, more = (rest or ""):match("^:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%d+)(:[%-%d:]*)")
  nb = tonumber(nb) or 0
  if nb < 1 then return plain, plain end
  local ids = {}
  for v in more:gmatch(":([^:]*)") do if #ids < nb then ids[#ids + 1] = v end end
  return plain .. ":" .. table.concat(ids, ":"), plain
end
GV.ItemSig = itemSig
-- one and the same item? Bonus IDs only on one side (a set's item picked by its ID) or the same full name ("... of Magic") also count
local function sameItem(a, b)
  local sa, pa = itemSig(a)
  local sb, pb = itemSig(b)
  if sa == sb then return true end
  if not (sa and sb) or pa ~= pb then return false end
  if sa == pa or sb == pb then return true end
  local na, nb = GetItemInfo and GetItemInfo(a), GetItemInfo and GetItemInfo(b)
  return na ~= nil and na == nb
end
GV.SameItem = sameItem
-- 6.15.0-beta6 (Discord jiichan 11.12.2026: the worn bracers "of the Gorilla" valued other than the same bracers in the set - the set's copy
-- had no enchant / no random suffix): a set's item the player WEARS takes the worn item's string (its enchant, its suffix). Once after
-- login and after each gear change, on the next look at the sets -> false while the gear cannot be read yet
syncLinks = function(list)
  local get = _G.GetInventoryItemLink
  if not get then return true end
  local worn, any = {}, false
  for s = 1, 19 do
    local w -- (the riding item on a slot is not the set's: the one under it, UI/RidingGear.lua)
    if FLT.RidingGear and FLT.WornLink then w = itemString(FLT.WornLink(s)) else w = itemString(FLT.Str(get("player", s))) end
    local id = w and w:match("item:(%d+)")
    if id then any = true; worn[id] = worn[id] or {}; worn[id][#worn[id] + 1] = w end
  end
  if not any then return false end
  local changed
  for _, set in ipairs(list) do
    local it = type(set) == "table" and type(set.items) == "table" and set.items
    for slot, str in pairs(it or EMPTY) do
      local id = type(str) == "string" and str:match("item:(%d+)")
      local ws = id and worn[id]
      if ws then
        local sig, pick = itemSig(str), nil
        for _, w in ipairs(ws) do if itemSig(w) == sig then pick = w end end
        if not pick and #ws == 1 and sameItem(ws[1], str) then pick = ws[1] end
        -- the set's copy without a random suffix: the worn one (the item exists only with one)
        if not pick and sig and sig:sub(-1) == ":" and #ws == 1 then pick = ws[1] end
        if pick and pick ~= str then it[slot] = pick; changed = true end
      end
    end
  end
  if changed then setsChanged() end
  return true
end
local function wornLink(slot) return _G.GetInventoryItemLink and FLT.Str(_G.GetInventoryItemLink("player", slot)) or nil end
local function uniqueName(name, but)
  name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if name == "" then return nil end
  for _, s in ipairs(setDB() or EMPTY) do if s ~= but and s.name == name then return nil end end
  return name
end
-- a new, EMPTY set (beta16, user 07.12.2026: "es soll nicht mehr am gear haengen ... Die Einstellungen was man anlegen will muss
-- man einmalig durchklicken"; beta13-15 took what was worn); name nil = "Set <n>"
function GV.NewSet(name)
  local db = setDB(true)
  if not db then return nil end
  name = name and uniqueName(name)
  local n = #db
  while not name do n = n + 1; name = uniqueName(string.format(L["Set %d"], n)) end
  local set = { name = name, specs = {}, items = {} }
  db[#db + 1] = set
  setsChanged()
  return set
end
function GV.DeleteSet(set)
  local db = setDB()
  for i, s in ipairs(db or EMPTY) do
    if s == set then
      table.remove(db, i)
      if OneForAllCharDB.gearBase == set.name then OneForAllCharDB.gearBase = nil end
      if FLT.GearSwitch then FLT.GearSwitch.Renamed(set.name, nil) end
      setsChanged(); return true
    end
  end
end
-- -> true, or false when the name is empty or taken
function GV.RenameSet(set, name)
  name = uniqueName(name, set)
  if not name then return false end
  if type(OneForAllCharDB) == "table" then
    if OneForAllCharDB.gearBase == set.name then OneForAllCharDB.gearBase = name end
    if OneForAllCharDB.gearSetLast == set.name then OneForAllCharDB.gearSetLast = name end
    if FLT.GearSwitch then FLT.GearSwitch.Renamed(set.name, name) end
  end
  set.name = name
  setsChanged(); return true
end
-- the icon a set shows: its own, else the one of its weapon / chest / head / ranged / legs, else an empty slot
function GV.SetIcon(set)
  if set.icon then return set.icon end
  for _, slot in ipairs(ICON_SLOTS) do
    local id = set.items[slot] and tonumber(set.items[slot]:match("item:(%d+)"))
    local icon = id and select(5, GetItemInfoInstant(id))
    if icon then return icon end
  end
  return "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end
-- the set's own icon (a texture path or file ID; nil = the icon of its weapon / chest / head)
function GV.SetSetIcon(set, tex) set.icon = tex; setsChanged() end
-- an item into a slot of an items table (link = nil: the slot is empty); also for the Gear Sets page's unsaved copy
-- 6.14.0-beta26 (user 10.12.2026: "das gleiche schild in main- und offhand ... keine schilde und 'getragen in offhand' auf die mainhand ...
-- keine gegenstaende die mainhand only sind in die offhand"): the hand an item may go into, by its equip location
local MH_ONLY = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local OH_ONLY = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true }
local function equipLoc(l)
  local id = l and tonumber(tostring(l):match("item:(%d+)"))
  return id and select(4, GetItemInfoInstant(id)) or nil
end
-- puts an item into a set's slot; a hand item goes into the hand it belongs to -> the slot it went into
function GV.PutItem(items, slot, link)
  local loc = link and equipLoc(link)
  if slot == 16 and OH_ONLY[loc] then slot = 17 elseif slot == 17 and MH_ONLY[loc] then slot = 16 end
  items[slot] = itemString(link)
  local function twoHand(l) return equipLoc(l) == "INVTYPE_2HWEAPON" end
  if slot == 16 then -- its two-hander empties the off hand
    if twoHand(items[16]) then items[17] = nil end
  elseif slot == 17 and items[17] and twoHand(items[16]) then
    -- an off-hand item (shield, held item, second weapon) empties a two-hander in the main hand, as the game does (6.14.0-beta1,
    -- user 09.12.2026: "man sollte aber nicht eine 2h waffe und ein schild anlegen koennen im gear set")
    items[16] = nil
  end
  return slot
end
-- sets saved before beta26 may hold an off-hand item in the main hand or a main-hand weapon in the off hand: put right once a session
local handsFixed
fixHands = function(list)
  if handsFixed then return end
  handsFixed = true
  for _, s in ipairs(list) do
    local it = type(s) == "table" and type(s.items) == "table" and s.items
    if it then
      if it[16] and OH_ONLY[equipLoc(it[16])] then
        if not it[17] then it[17] = it[16] end
        it[16] = nil
      end
      if it[17] and MH_ONLY[equipLoc(it[17])] then it[17] = nil end
    end
  end
end
function GV.SetSlot(set, slot, link) local s = GV.PutItem(set.items, slot, link); setsChanged(); return s end
-- "Save" on the Gear Sets page: the edited copy { name, icon, specs, items } becomes the set
-- -> true, or false when the name is empty or taken (nothing is saved then)
function GV.SaveSet(set, draft)
  local name = uniqueName(draft.name, set)
  if not name then return false end
  if type(OneForAllCharDB) == "table" then
    if OneForAllCharDB.gearBase == set.name then OneForAllCharDB.gearBase = name end
    if OneForAllCharDB.gearSetLast == set.name then OneForAllCharDB.gearSetLast = name end
    if FLT.GearSwitch then FLT.GearSwitch.Renamed(set.name, name) end
  end
  set.name, set.icon, set.specs, set.items = name, draft.icon, {}, {}
  for k, v in pairs(draft.specs or EMPTY) do if v then set.specs[k] = true end end
  for slot, link in pairs(draft.items or EMPTY) do set.items[slot] = itemString(link) end
  setsChanged(); return true
end
-- the character wears exactly the set: its item on every slot, nothing where the set has nothing
-- beta29 (user 07.12.2026: three sets with the same items all read "worn", and the info bar named the first instead of the one he
-- had picked): THE set that is on - the one equipped last when it is still worn, else a worn one of the spec in use, else the
-- first worn one; nil = none
function GV.WornSet()
  local sets = GV.Sets()
  local last = type(OneForAllCharDB) == "table" and OneForAllCharDB.gearSetLast
  local active, bySpec, first = nil, nil, nil
  for _, set in ipairs(sets) do
    if GV.SetWorn(set) then
      if last and set.name == last then return set end
      active = active or GV.ActiveKey() or false
      if not bySpec and active and type(set.specs) == "table" and set.specs[active] then bySpec = set end
      first = first or set
    end
  end
  return bySpec or first
end
function GV.SetWorn(set, slots) -- slots: only these
  for _, slot in ipairs(slots or SET_SLOTS) do
    if not sameItem((FLT.WornLink or wornLink)(slot), set.items[slot] or nil) then return false end
  end
  return true
end
-- Puts the set on. Each item is taken from where it is now - another slot of the character (rings, trinkets, weapons) or the bags -
-- and dropped on its slot, every source only once (the game answers the swaps later). Where the set has nothing, the worn item
-- goes into a free bag slot. Not in combat.
-- -> number of items that were not found (bank / gone), number that could not be taken off (bags full); or nil, "combat"
local PARTNER = { [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17, [17] = 16 }
-- beta32 (user 07.12.2026: a friend's set needed a second click on Equip for one ring): a swap is only done when the server has
-- answered - until then the worn item still reads as worn and its slot is locked. So a ring that must move from one finger to
-- the other while a third ring comes in (or any item whose place is still in transit) cannot be placed in the same pass.
-- EquipSet therefore runs the pass again by itself, up to three times half a second apart, while the set is not on yet
-- (again = such a later pass: no messages, no spec switch; not in combat, not while the player holds something on the cursor).
local equipTries, equipFor, equipSlots = 0, nil, nil -- equipSlots: only these (GV.EquipRest)
local function equipAgain()
  local set = equipFor
  if not set or equipTries <= 0 then equipFor = nil; return end
  equipTries = equipTries - 1
  if (InCombatLockdown and InCombatLockdown()) or (GetCursorInfo and GetCursorInfo()) or (SpellIsTargeting and SpellIsTargeting())
    or GV.SetWorn(set, equipSlots) then equipFor = nil; return end
  GV.EquipSet(set, true, equipSlots)
  if equipTries > 0 then C_Timer.After(0.5, equipAgain) else equipFor = nil end
end
function GV.EquipSet(set, again, only)
  if InCombatLockdown and InCombatLockdown() then return nil, "combat" end
  local C = C_Container
  local slots, bagLink = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots, (C and C.GetContainerItemLink) or _G.GetContainerItemLink
  local pickBag = (C and C.PickupContainerItem) or _G.PickupContainerItem
  if not (PickupInventoryItem and pickBag and slots and bagLink) then return nil, "api" end
  if not again and FLT.RidingGear then FLT.RidingGear.after = nil end
  local missing, usedBag, done = 0, {}, {}
  -- free places for what comes off: per normal bag (no quiver / herb bag ...)
  local freeOf, stuck = {}, 0
  local numFree = (C and C.GetContainerNumFreeSlots) or _G.GetContainerNumFreeSlots
  for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
    local n, family = 0, 0
    if numFree then n, family = numFree(bag) end
    freeOf[bag] = (tonumber(family) or 0) == 0 and tonumber(n) or 0
  end
  local mhID = set.items[16] and tonumber(set.items[16]:match("item:(%d+)"))
  local twoHand = mhID and select(4, GetItemInfoInstant(mhID)) == "INVTYPE_2HWEAPON"
  if ClearCursor then ClearCursor() end
  local rides = {} -- riding gear on a slot: the set's item goes under it (asked for all slots before anything moves)
  if FLT.RidingGear then for _, slot in ipairs(only or SET_SLOTS) do rides[slot] = FLT.RidingGear.Take(slot, set.items[slot]) end end
  for _, slot in ipairs(only or SET_SLOTS) do
    local want = set.items[slot]
    local sig = want and itemSig(want)
    local ride = not done[slot] and rides[slot]
    if ride then
      done[slot] = true
      if not again then FLT.RidingGear.after = { set, GetTime() } end
      if ride == "missing" then missing = missing + 1 end
    elseif sig and not done[slot] and not sameItem(wornLink(slot), want) then
      local other, found = PARTNER[slot], nil
      for pass = 0, 2 do -- first exactly this one (0: with its enchant), then one that counts as the same (sameItem)
        local function hit(l) if pass == 0 then return itemSig(l) == sig and l:match("item:%d+:(%d*)") == want:match("item:%d+:(%d*)") end if pass == 1 then return itemSig(l) == sig end return l and sameItem(l, want) end
        if not found and other and not done[other] and hit(wornLink(other)) then
          PickupInventoryItem(other); PickupInventoryItem(slot) -- the two swap places
          done[other] = true; found = true
        end
        for bag = 0, not found and (tonumber(NUM_BAG_SLOTS) or 4) or -1 do
          for i = 1, not found and tonumber(slots(bag)) or 0 do
            local key = bag * 100 + i
            if not usedBag[key] and hit(FLT.Str(bagLink(bag, i))) then
              usedBag[key] = true; found = true
              pickBag(bag, i); PickupInventoryItem(slot)
              break
            end
          end
        end
      end
      if not found then missing = missing + 1 end
      if ClearCursor then ClearCursor() end
    elseif not sig and not done[slot] and wornLink(slot) and not (slot == 17 and twoHand) then
      -- nothing in the set here: the worn item comes off (the off hand under a two-hander is taken off by the game itself)
      local put = false
      for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
        if not put and freeOf[bag] > 0 then
          freeOf[bag] = freeOf[bag] - 1; put = true
          PickupInventoryItem(slot)
          if bag == 0 then if PutItemInBackpack then PutItemInBackpack() end
          elseif PutItemInBag then
            local inv = (C and C.ContainerIDToInventoryID and C.ContainerIDToInventoryID(bag)) or (ContainerIDToInventoryID and ContainerIDToInventoryID(bag))
            if inv then PutItemInBag(inv) end
          end
        end
      end
      if not put then stuck = stuck + 1 end
      if ClearCursor then ClearCursor() end
    end
  end
  if again then return missing, stuck end
  if C_Timer and C_Timer.After then
    equipFor, equipTries, equipSlots = set, 3, nil -- (a second click meanwhile: both timers share these three tries)
    C_Timer.After(0.5, equipAgain)
  end
  if type(OneForAllCharDB) == "table" then OneForAllCharDB.gearSetLast = set.name end -- (GV.WornSet)
  if type(OneForAllCharDB) == "table" and OneForAllCharDB.gearBase then GV.SetBase(nil) end -- (from now on what is worn counts, 6.21.0-beta4)
  if FLT.InfoBar and FLT.InfoBar.Refresh then FLT.InfoBar.Refresh("gearsets") end -- (same items as the worn set: no gear event follows)
  -- beta21 (user 07.12.2026: "ein schalter ... bei Gear Sets (standardmaessig an) der auch die jeweilige spezialisierung gleich
  -- aendert im gear planner"): equipping a set makes its spec the one the Gear Value uses (its first one; nothing when the spec
  -- in use is already one of the set's)
  if FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("gearSetSpec") and type(set.specs) == "table" then
    local active, key = GV.ActiveKey(), nil
    for _, o in ipairs(GV.OtherSpecs()) do if not key and set.specs[o.key] then key = o.key end end
    if key and not (active and set.specs[active]) then
      local pn = tonumber(key:match("^p(%d+)$"))
      if pn then GV.SelectProfile(pn) else GV.SetSpec(tonumber(key:match("^s(%d)$")) or key) end
      setsChanged()
    end
  end
  return missing, stuck
end
-- the trinkets of a set, when the riding gear under which it was put on has gone (UI/RidingGear.lua): only those can depend on each other,
-- and anything else may have been changed by hand since
local TRINKETS = { 13, 14 }
function GV.EquipRest(set)
  if equipFor == set then equipTries = 3; return end -- (its timer still runs)
  if equipFor or GV.SetWorn(set, TRINKETS) then return end
  equipFor, equipTries, equipSlots = set, 3, TRINKETS
  equipAgain()
end
-- puts a set on and says in the chat what did not work -> false in combat
function GV.EquipTold(set)
  local missing, stuck = GV.EquipSet(set)
  local msg = FLT.Msg or function() end
  if stuck == "combat" then msg(L["You cannot change gear sets in combat."]); return false end
  if missing and missing > 0 then msg(string.format(L["%d item(s) of the set are not in your bags."], missing)) end
  if type(stuck) == "number" and stuck > 0 then msg(string.format(L["%d item(s) could not be taken off: your bags are full."], stuck)) end
  return missing ~= nil
end
function GV.SetSpecs(set) return type(set) == "table" and set.specs or nil end
-- beta27 (user 07.12.2026: "jedem set nur einen spec"): a set has ONE spec - picking it again takes it off, another one replaces it
function GV.ToggleSetSpec(set, key)
  local had = type(set.specs) == "table" and set.specs[key]
  set.specs = {}
  if not had then set.specs[key] = true end
  setsChanged()
end
-- the (set, spec) pairs: { set, key, label }
function GV.SetPairs()
  if pairList and pairGen == GV.gen then return pairList end
  -- (6.16.0-beta14, user's error after login: GV.OtherSpecs can build the weights, which empties pairList - so the list is built in a
  -- local and kept only at the end, with the generation as it is then)
  local list = {}
  local sets = GV.Sets()
  local specs = #sets > 0 and GV.OtherSpecs() or {}
  for _, set in ipairs(sets) do
    local sp = type(set.specs) == "table" and next(set.specs) and set.specs
    local got
    for _, o in ipairs(sp and specs or {}) do
      if sp[o.key] then
        -- (sets of beta13-26 could hold several specs: the first one stays)
        if got then sp[o.key] = nil else got = true; list[#list + 1] = { set = set, key = o.key, label = o.label } end
      end
    end
  end
  pairList, pairGen = list, GV.gen
  return list
end
-- the gear set the main Value compares with (chosen in the Gear Planner, per character): name, set; nil = what is worn. Only while the
-- spec in use is the set's (6.21.0-beta4, Discord c1ph3r88 23.12.2026 "invalid upgrades": a base picked once stayed when the spec
-- changed elsewhere - a cat's items were compared with the healing set) or own weights ("Edit custom weights..." while planning for it).
-- Without that the saved name rests: ask OneForAllCharDB.gearBase, not GV.Base(), to know whether there is one to clear
function GV.Base()
  local db = CDB()
  local n = type(db) == "table" and db == OneForAllCharDB and db.gearBase
  if not n then return nil end
  -- one picked before 6.21.0 is dropped once: it may be the forgotten one that showed the wrong upgrades (picked again in a moment)
  if not db.gearBaseNew then db.gearBase = nil; return nil end
  local set
  for _, s in ipairs(GV.Sets()) do if s.name == n then set = s end end
  local key = set and type(set.specs) == "table" and GV.ActiveKey()
  if key and (set.specs[key] or key:find("^p%d")) then return n, set end
end
-- the base set's item in a slot (item string / false = the set has nothing there), nil = no base or no slot of sets
function GV.BaseItem(slot)
  if not W then buildWeights() end
  if not baseGear then return nil end
  return baseGear[slot]
end
function GV.SetBase(name)
  if type(OneForAllCharDB) ~= "table" then return end
  OneForAllCharDB.gearBase = name or nil
  OneForAllCharDB.gearBaseNew = true -- (GV.Base)
  setsChanged()
end
-- beta19 (user 07.12.2026: "wenn ein item in einem set gespeichert ist, sollte das in der tasche auch mit einem symbol verdeutlicht
-- werden"): is this item (ID + random suffix) part of one of the sets
function GV.InSet(link)
  if FLT.RidingGear and FLT.RidingGear.Has(link) then return true end
  if not inSet then
    -- (6.18.0-beta1, Discord refaim_vl 16.12.2026 "attempt to perform indexed assignment on upvalue 'inSet'": GV.Sets() can tidy the
    -- sets and so reset inSet while it is built - built in a local and kept at the end, like SetPairs)
    local t = {}
    for _, set in ipairs(ownSets()) do
      for _, l in pairs(set.items or EMPTY) do
        local _, plain = itemSig(l or nil)
        if plain then t[plain] = t[plain] or {}; t[plain][#t[plain] + 1] = l end
      end
    end
    inSet = t
  end
  if next(inSet) == nil then return false end
  local _, plain = itemSig(link)
  for _, l in ipairs(plain and inSet[plain] or EMPTY) do if sameItem(l, link) then return true end end
  return false
end
-- the names of the sets that hold this item, in the sets' order; nil = none (6.23.0-beta3: tooltip line, SetGuard)
function GV.SetsOf(link)
  if not GV.InSet(link) then return nil end
  local out = {}
  for _, set in ipairs(ownSets()) do
    for _, l in pairs(set.items or EMPTY) do
      if l and sameItem(l, link) then out[#out + 1] = set.name; break end
    end
  end
  if FLT.RidingGear and FLT.RidingGear.Has(link) then out[#out + 1] = L["Riding gear"] end
  return #out > 0 and out or nil
end
-- the same for the bag addons (UI/GearMarks.lua): { { name, iconTexture, id }, ... } of the sets that hold this item, nil = none. Asked for
-- every item at every redraw: kept per link until a set changes. id = set.id, given here, stays when the set is renamed
local RIDE = { name = "", iconTexture = "Interface\\Icons\\Ability_Mount_RidingHorse", id = "riding" }
local bagSets, bagGen = {}, nil
local function bagEntry(set)
  if not set.id then
    local n = 0
    for _, s in ipairs(ownSets()) do n = math.max(n, tonumber(s.id) or 0) end
    set.id = n + 1
  end
  return { name = set.name, iconTexture = GV.SetIcon(set), id = set.id }
end
function GV.BagSets(link)
  if type(link) ~= "string" then return nil end
  local list = ownSets() -- (may tidy the sets first: that starts a new generation)
  if bagGen ~= GV.gen then bagGen = GV.gen; wipe(bagSets) end
  local out = bagSets[link]
  if out == nil then
    out = {}
    if GV.InSet(link) then
      for _, set in ipairs(list) do
        for _, l in pairs(set.items or EMPTY) do if l and sameItem(l, link) then out[#out + 1] = bagEntry(set); break end end
      end
      if FLT.RidingGear and FLT.RidingGear.Picked(link) then RIDE.name = L["Riding gear"]; out[#out + 1] = RIDE end
    end
    out = #out > 0 and out or false
    if GetItemInfo(link) then bagSets[link] = out end -- (not loaded yet: its full name can still make it a set's item)
  end
  return out or nil
end
-- all groups in the order of the Gear Sets page
function GV.AllBagSets()
  local out = {}
  for _, set in ipairs(ownSets()) do out[#out + 1] = bagEntry(set) end
  if FLT.RidingGear and FLT.RidingGear.Any() then RIDE.name = L["Riding gear"]; out[#out + 1] = RIDE end
  return out
end
-- beta19 (user 07.12.2026: "wenn man items hat, die fuer dieses set besser sind, dass ... dieser itemslot rot hinterlegt ist"): the
-- slots of a set (or the page's unsaved copy: any table with specs and items) for which the player owns something better - worn,
-- in the bags or in the bank - by the set's first spec (no spec: the one in use). -> { [slot] = the best such item's link / string }
local hintProbe, hintOut, hintGain, hintList = { name = "\1hints" }, nil, {}, {}
local function hintAdd(link, id)
  id = id or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
  local loc = id and select(4, GetItemInfoInstant(id))
  if not (loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]) then return end
  local minLevel = select(5, GetItemInfo(id))
  if minLevel and UnitLevel and minLevel > (UnitLevel("player") or 0) then return end
  hintList[#hintList + 1] = { id = id, link = link and itemString(link) or nil, loc = loc }
end
local function hintRun()
  for _, c in ipairs(hintList) do
    local kind = GV.Change(c.id, c.link)
    if kind == "up" or kind == "new" then
      local v, d, _, _, replaced = GV.Upgrade(c.id, c.link)
      -- (a two-hander, or a one-hand item against the set's two-hander: the main hand)
      local mh = HAND_LOC[c.loc] and baseGear and baseGear[16]
      mh = mh and tonumber(mh:match("item:(%d+)"))
      local slot = replaced or ((c.loc == "INVTYPE_2HWEAPON" or (mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON")) and 16)
        or slotFor(c.loc, FLT.GEAR_LOC_SLOTS[c.loc])
      local gain = d or v or 0
      if slot and (not hintOut[slot] or gain > hintGain[slot]) then hintOut[slot], hintGain[slot] = c.link or ("item:" .. c.id), gain end
    end
  end
end
function GV.SetHints(set)
  hintOut = {}
  if type(set) ~= "table" or type(set.items) ~= "table" or (Who.Data and Who.Data()) then return hintOut end
  local key
  for _, o in ipairs(GV.OtherSpecs()) do if not key and set.specs and set.specs[o.key] then key = o.key end end
  key = key or GV.ActiveKey()
  if not key then return hintOut end
  wipe(hintList); wipe(hintGain)
  for _, slot in ipairs(SET_SLOTS) do hintAdd(wornLink(slot)) end
  if getNumSlots and getBagLink then
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
      for i = 1, tonumber(getNumSlots(bag)) or 0 do hintAdd(FLT.Str and FLT.Str(getBagLink(bag, i)) or getBagLink(bag, i)) end
    end
  end
  for id in pairs(FLT.bankItems or EMPTY) do if type(id) == "number" then hintAdd(nil, id) end end
  -- (the copy changes without the sets changing: its gear and what it "wears" are read anew every time)
  hintProbe.items = set.items; gearOf[hintProbe] = nil
  local c = alt[key .. "@" .. hintProbe.name]; if c then c.gen = nil end
  GV.WithSpec(key, hintRun, hintProbe)
  return hintOut
end
-- an upgrade for a spec of a gear set that is not the one the main line shows (the blue arrow)
local otherUp
local function probeUp() local k = GV.Change(otherUp[1], otherUp[2]); if k == "up" or k == "new" then otherUp[3] = true end end
-- beta30 (user 07.12.2026: the spec in use was never compared with its own set - "eine info die die spieler nicht haben" -> "dann
-- 1."): a pair counts as "another comparison" when its spec is not in use, OR when it is the spec in use but its set is not what
-- is worn right now (and not the Gear Planner's base, which the main line compares with already). Worn-or-not is kept per GV.gen.
local wornOf, wornOfGen = setmetatable({}, { __mode = "k" }), nil
local function pairCounts(p, active)
  if p.key ~= active then return true end
  if baseGear and baseGear == gearOf[p.set] then return false end
  if wornOfGen ~= GV.gen then wipe(wornOf); wornOfGen = GV.gen end
  local w = wornOf[p.set]
  if w == nil then w = GV.SetWorn(p.set) and true or false; wornOf[p.set] = w end
  return not w
end
function GV.OtherUp(id, link)
  local prs = GV.SetPairs()
  if #prs == 0 then return false end
  local active = GV.ActiveKey()
  otherUp = otherUp or {}
  otherUp[1], otherUp[2], otherUp[3] = id, link, false
  for _, p in ipairs(prs) do
    if not otherUp[3] and pairCounts(p, active) then GV.WithSpec(p.key, probeUp, p.set) end
  end
  return otherUp[3]
end
function GV.TooltipLine(tt, id, itemLink)
  drawLine(tt, id, itemLink, who(), false)
  -- gear sets with a spec: one line per pair, against the set (instead of "Show other specs"), the set's name in grey behind the
  -- spec. beta8 (user 06.12.2026 21:12 / 21:15: "Beast Mastery" and "Beast Mastery (beastmasterlol)" both showed; "ich wuerde A
  -- bauen, wer sein set nicht pflegt hat pech gehabt"): the main line of the spec in use ALWAYS compares with what is worn.
  -- beta30: its set gets a line of its own while that set is not what is worn (pairCounts).
  local prs = GV.SetPairs()
  if #prs > 0 then
    local active = GV.ActiveKey()
    for _, p in ipairs(prs) do
      if pairCounts(p, active) then
        -- "(set: Tank)": says it is the set (user 07.12.2026: many call the set like the spec - "Tank Tank")
        GV.WithSpec(p.key, function() drawLine(tt, id, itemLink, nameLine(p.label, string.format(L["set: %s"], p.set.name)), true, true) end, p.set)
      end
    end
    return
  end
  local pick = type(CDB()) == "table" and CDB().gvOther
  if type(pick) ~= "table" or not next(pick) then return end
  local active = GV.ActiveKey()
  for _, o in ipairs(GV.OtherSpecs()) do
    if pick[o.key] and o.key ~= active then
      GV.WithSpec(o.key, function() drawLine(tt, id, itemLink, nameLine(o.label), true) end)
    end
  end
end

-- /ofa gv (6.2.5-beta2, user 11.11.: "kann ich das im spiel irgendwie testen?"): how the Value of the item under the mouse
-- (or a linked item: /ofa gv [link]) comes about - weights, item, worn item, change, whole gear
function GV.Debug(itemString)
  local say = FLT.Msg or print
  local link = itemString
  if not link and GameTooltip and GameTooltip:IsShown() and GameTooltip.GetItem then link = FLT.Str((select(2, GameTooltip:GetItem()))) end
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then say(L["Point at an item (or shift-click it into the line), then type /ofa gv."]) return end
  if not W then buildWeights() end
  local name = (GetItemInfo and GetItemInfo(id)) or ("item:" .. id)
  say(string.format(L["Gear Value of %s - weights: %s, level %d"], name, GV.DisplayName() or L["Leveling"], UnitLevel("player") or 0))
  local v, d, equipped, base, replaced, sd = GV.Upgrade(id, link)
  local tot = gearTotal()
  if not v then say(L["No Value (not gear for you, or no item data yet)."]) return end
  local slots = {}
  for _, s in ipairs(GEAR_SLOTS) do local wv = wornValue(s); if wv and wv ~= 0 then slots[#slots + 1] = s .. "=" .. string.format("%.1f", wv) end end
  say(string.format(L["Worn Value per slot: %s"], table.concat(slots, "  ")))
  say(string.format(L["Item: %.1f  |  replaces: %s (slot %s)  |  change: %s  |  whole gear: %s"], v,
    base and string.format("%.1f", base) or "-", tostring(replaced or (equipped and "worn") or "-"),
    d and string.format("%+.1f", d) or "-", tot and string.format("%.1f", tot) or "-"))
  local kind, pct = GV.Change(id, link)
  say(string.format(L["Result: %s %s%%"], tostring(kind), pct and GV.Pct(pct) or "-") ..
    ((sd and sd ~= 0) and ("  (" .. string.format(L["set bonus %+.1f"], sd) .. ")") or ""))
end

-- Shift + right-click on a piece of gear in the bags (6.14.0-beta2, user 09.12.2026: "per umschalt rechtsklick auf items im inventar
-- ... das teil anzuziehen und direkt dem aktuellen getragenen set hinzuzufuegen ... ein kleines popup"): asks, then puts the item into
-- the set that is on (GV.WornSet, else the one equipped last) and equips the set - only that slot changes. Shift + right-click on a
-- bag item does nothing in the game itself (it is the "socket item" click). Only from a bag slot: the game's bags pass the item's
-- place, Baganator / Bagnon buttons are known by their fields; OneForAll's own item lists call HandleModifiedItemClick too and are
-- left alone.
local EQUIP_SLOT = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5, INVTYPE_WAIST = 6,
  INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15,
  INVTYPE_WEAPON = 16, INVTYPE_2HWEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_SHIELD = 17, INVTYPE_WEAPONOFFHAND = 17,
  INVTYPE_HOLDABLE = 17, INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18 }
local function fromBag(itemLocation)
  if type(itemLocation) == "table" and itemLocation.IsBagAndSlot then
    local ok, yes = pcall(itemLocation.IsBagAndSlot, itemLocation); if ok and yes then return true end
  end
  local foci = GetMouseFoci and GetMouseFoci()
  local f = (type(foci) == "table" and foci[1]) or (GetMouseFocus and GetMouseFocus())
  return type(f) == "table" and (f.GetBagID or f.BGR or f.GetBag or f.bagID) and true or false
end
-- which slot of a pair (rings, trinkets) the item takes: an empty one of the set, else the one with the lower item level
local function pickSlot(set, slot)
  local other = PARTNER[slot]
  if not other or slot == 16 then return slot end
  local a, b = set.items[slot], set.items[other]
  if not a then return slot elseif not b then return other end
  local la = select(4, GetItemInfo(a)) or 0
  local lb = select(4, GetItemInfo(b)) or 0
  return (lb < la) and other or slot
end
-- the first bag place of an item (ID + random suffix)
local function findInBags(sig)
  if not sig then return end
  local C = C_Container
  local slots, bagLink = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots, (C and C.GetContainerItemLink) or _G.GetContainerItemLink
  if not (slots and bagLink) then return end
  for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
    for i = 1, tonumber(slots(bag)) or 0 do
      if itemSig(FLT.Str(bagLink(bag, i))) == sig then return bag, i end
    end
  end
end
local function isBound(bag, i)
  local C = C_Container
  if C and C.GetContainerItemInfo then
    local ok, info = pcall(C.GetContainerItemInfo, bag, i)
    if ok and type(info) == "table" and info.isBound ~= nil then return info.isBound end
  end
  if C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
    local ok, yes = pcall(C_Item.IsBound, ItemLocation:CreateFromBagAndSlot(bag, i)); if ok then return yes end
  end
  return true -- (unknown: treated as bound - the game asks itself then)
end
local bindWait -- until then the game's "bind it to you?" for our equip is confirmed (GetTime)
do
  local bf = CreateFrame("Frame")
  pcall(bf.RegisterEvent, bf, "EQUIP_BIND_CONFIRM"); pcall(bf.RegisterEvent, bf, "AUTOEQUIP_BIND_CONFIRM")
  bf:SetScript("OnEvent", function(_, _, slot)
    if not bindWait or (GetTime and (tonumber(GetTime()) or 0) > bindWait) then bindWait = nil; return end
    bindWait = nil
    if EquipPendingItem then EquipPendingItem(slot) end
    if StaticPopup_Hide then StaticPopup_Hide("EQUIP_BIND"); StaticPopup_Hide("AUTOEQUIP_BIND") end
  end)
end
function GV.QuickAdd(link, itemLocation)
  link = FLT.Str(link)
  if not (FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("gearSetQuick")) then return end -- (switch in Quality of Life, 6.14.0-beta3)
  if not (link and IsShiftKeyDown and IsShiftKeyDown()) then return end
  if not (GetMouseButtonClicked and GetMouseButtonClicked() == "RightButton") then return end
  if not fromBag(itemLocation) then return end
  local id = tonumber(link:match("item:(%d+)"))
  local loc = id and select(4, GetItemInfoInstant(id))
  local slot = loc and EQUIP_SLOT[loc]
  if not slot then return end
  local say = FLT.Msg or print
  local set = GV.WornSet()
  if not set then
    local last = type(OneForAllCharDB) == "table" and OneForAllCharDB.gearSetLast
    for _, s2 in ipairs(GV.Sets()) do if s2.name == last then set = s2 break end end
  end
  if not set then say(L["You are not wearing a gear set. Make one in Armory > Gear Sets."]); return end
  if InCombatLockdown and InCombatLockdown() then say(L["Not in combat"]); return end
  local base = slot
  slot = pickSlot(set, slot)
  local name = (GetItemInfo(link)) or link
  local bag, bi = findInBags(itemSig(link))
  local unbound = bag and not isBound(bag, bi)
  -- the question names the set with its icon and spec(s) (6.14.0-beta5, user 09.12.2026: "in dem popup das icon fuer den spec noch schoen")
  local specs = {}
  for _, o in ipairs(GV.OtherSpecs()) do if type(set.specs) == "table" and set.specs[o.key] then specs[#specs + 1] = o.label end end
  local setText = "|T" .. tostring(GV.SetIcon(set)) .. ":18:18:0:0|t |cffffd100" .. set.name .. "|r" .. (#specs > 0 and (" (" .. table.concat(specs, ", ") .. ")") or "")
  local text = string.format(L["Add %s to the gear set %s and equip it now?"], link, setText)
  if unbound then text = text .. "\n|cffff8040" .. L["Equipping it binds it to you."] .. "|r" end
  -- 6.14.0-beta26 (user 10.12.2026: "items die fuer mehrere sets ein upgrade sind ... die koennte man ja im popup vorschlagen"): the other
  -- sets it is an upgrade for (the same check as the blue bag arrow) as ticks, all ticked; they get the item too, only the worn set equips it
  local extras, checks, seen = {}, nil, { [set] = true }
  for _, p in ipairs(GV.SetPairs()) do
    if not seen[p.set] then
      otherUp = otherUp or {}
      otherUp[1], otherUp[2], otherUp[3] = id, link, false
      GV.WithSpec(p.key, probeUp, p.set)
      if otherUp[3] then
        seen[p.set] = true
        extras[#extras + 1] = p.set
        checks = checks or {}
        checks[#checks + 1] = { "|T" .. tostring(GV.SetIcon(p.set)) .. ":16:16:0:0|t " .. p.set.name .. " (" .. tostring(p.label) .. ")", true }
      end
    end
  end
  if checks then text = text .. "\n\n" .. L["It is an upgrade for these gear sets too:"] end
  local UIx = FLT.UI
  if UIx and UIx.Confirm then
    UIx.Confirm(text, function(ticked)
      if InCombatLockdown and InCombatLockdown() then say(L["Not in combat"]); return end
      for i, s2 in ipairs(extras) do
        if not ticked or ticked[i] ~= false then GV.SetSlot(s2, pickSlot(s2, base), link) end
      end
      GV.SetSlot(set, slot, link)
      if OneForAllCharDB then OneForAllCharDB.gearSetLast = set.name end
      -- beta5 (user 09.12.2026: "wenn ich equip mache, klackt es 4 mal und der gegenstand wird nicht angezogen ... weil das noch nicht
      -- seelengebunden ist"): only this item goes on, without clearing the cursor right away - a Bind on Equip item first asks the game's
      -- "bind it to you?" (EQUIP_BIND_CONFIRM), which our question already answered: it is confirmed once, for this slot
      local b2, i2 = findInBags(itemSig(link))
      if not b2 then return end
      if unbound then bindWait = (GetTime and tonumber(GetTime()) or 0) + 3 end
      local pick = (C_Container and C_Container.PickupContainerItem) or _G.PickupContainerItem
      if ClearCursor then ClearCursor() end
      pick(b2, i2)
      if EquipCursorItem then EquipCursorItem(slot) elseif PickupInventoryItem then PickupInventoryItem(slot) end
    end, L["Equip"], nil, nil, nil, checks)
  end
  return name
end
if hooksecurefunc and HandleModifiedItemClick then
  hooksecurefunc("HandleModifiedItemClick", function(link, itemLocation) FLT.SafeCall("GearSets", GV.QuickAdd, link, itemLocation) end)
end

-- refresh: talents / level change the weights, gear changes the worn values
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "TRAIT_CONFIG_UPDATED",
  "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
  "PLAYERBANKSLOTS_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "BAG_UPDATE_DELAYED" or event:find("BANK") then -- only marks the list (bestPair) old
    bagDirty = true; if FLT.TellSoon then FLT.TellSoon("UPGRADES_CHANGED") end -- (a one-hand weapon may have its partner now)
    return
  end
  if event == "PLAYER_EQUIPMENT_CHANGED" then
    resetWorn(); setWorn = nil; bagDirty = true; linksSynced = nil
  else
    W = nil; GV.gen = (GV.gen or 0) + 1; tellWeights()
    -- (whoever asked during the event itself may have got the old level: once more a moment later)
    if event == "PLAYER_LEVEL_UP" and C_Timer and C_Timer.After then C_Timer.After(0.5, function() W = nil; GV.gen = (GV.gen or 0) + 1; tellWeights() end) end
  end
end)
-- another character to plan for (FLT.Who.Set): everything worked out for the last one is forgotten
function GV.Retarget()
  GV._reset(); wipe(alt); tellWeights()
  if FLT.GearMarks and FLT.GearMarks.Refresh then FLT.SafeCall("GearMarks", FLT.GearMarks.Refresh) end
end
GV._reset = function() W = nil; setWorn = nil; pairList = nil; baseGear = nil; wipe(values); resetWorn(); wipe(speeds); wipe(classOK); wipe(rangedHits); tipId, tipData = nil, nil; bagDirty = true; handsFixed = nil; linksSynced = nil end -- tests
