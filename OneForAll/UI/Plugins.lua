local ADDON, FLT = ...

-- The public API for other addons and the "3rd party plugins" tab (6.10.0-beta5, user 05.12.2026; Discord suggestions manbearcow
-- "A small public API so other addons can add a tab", emzime "OneForAll with API for plugin", and Jay's guild addon).
-- OneForAll_API (global, version 1) is the ONLY thing other addons may rely on - everything else of OneForAll is private and
-- changes freely. Rules for this file: only add to the API, never change or remove what version 1 promised (API.md); copy what
-- a plugin hands in (never keep its table); call its functions only fenced (xpcall with the error handler) so its errors
-- show under its own name and never stop our window; our widgets (UI/Widgets.lua) are NOT handed out.
-- 6.10.0 (user 06.12.2026, after the wish list of the Enhancer's author - TODO.md): settings pages made of rows we draw (checkRows /
-- buildSettings), our options read only (GetOption / OnOptionChanged), events as plain messages (On, FLT.Tell), actions (OpenTab,
-- OpenDungeon, ToggleWindow) and an own menu for info bar elements. Still out, on purpose: our widgets and frames, replacing or hooking
-- our functions, skins, setting the player's options, a store in our saved variables.
-- The tab: symbol only, fixed at the right edge of the tab bar where Settings was (MainFrame.lua FIXED_TABS), always there
-- (also without plugins), can be hidden under Settings > Shown tabs. Its page: the plugins' pages as small cards in the side list
-- (tile), the chosen one's frame on the right (built on first use). A plugin never gets a tab of its own: the bar is full.

local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end
local UI = FLT.UI
local unpack = unpack or table.unpack
local GLYPH = UI.ASSET_ROOT .. "icon_plugin" -- tools/art/plugin_icon.py

local pages, byKey = {}, {} -- the registered pages in order / by key: { addon, key, label, desc, icon, create, frame, failed }
local elements = {} -- info bar element keys
local page -- { Select, Rebuild } once the tab was opened
local wanted -- the page to show (OpenPanel)

local function text(v, max) return type(v) == "string" and v ~= "" and #v <= max end
local function name(v) return text(v, 40) and v:find("^[%w_]+$") ~= nil end
local function icon(v) return (type(v) == "string" or type(v) == "number") and v or nil end

-- a plugin's function, fenced: its error goes to the error handler under its own name and never stops our code
local function fenced(fn, ...)
  if type(fn) ~= "function" then return false end
  if geterrorhandler then return xpcall(fn, geterrorhandler(), ...) end
  return pcall(fn, ...)
end

-- Settings rows (6.10.0, user 06.12.2026 after the wishes of the Enhancer's author): a page made of rows in OneForAll's look. The
-- plugin only DESCRIBES the rows (RegisterPanel settings = { ... }) and keeps its values itself (get / set, its own SavedVariables);
-- we draw them - it never gets one of our frames or widgets, so our look can change freely. Checked and copied here, drawn on the
-- page's first opening (buildSettings).
local ROW_TYPES = { heading = true, text = true, toggle = true, slider = true, dropdown = true, color = true, button = true, custom = true }
local function checkRows(rows)
  if type(rows) ~= "table" or #rows == 0 or #rows > 200 then return nil, "settings: a list of 1 - 200 rows" end
  local out = {}
  for i, r in ipairs(rows) do
    local at = "settings[" .. i .. "]: "
    if type(r) ~= "table" or not ROW_TYPES[r.type] then return nil, at .. "type: heading, text, toggle, slider, dropdown, color, button or custom" end
    local t = r.type
    local c = { type = t }
    if t == "heading" or t == "text" then
      if not text(r.text, t == "text" and 600 or 60) then return nil, at .. "text: a text of 1 - " .. (t == "text" and 600 or 60) .. " characters" end
      c.text = r.text
    elseif t == "custom" then
      if type(r.height) ~= "number" or r.height < 20 or r.height > 600 then return nil, at .. "height: 20 - 600" end
      if type(r.create) ~= "function" then return nil, at .. "create: function(frame)" end
      c.height, c.create = math.floor(r.height), r.create
    else
      if not text(r.label, 60) then return nil, at .. "label: a text of 1 - 60 characters" end
      if r.desc ~= nil and not text(r.desc, 120) then return nil, at .. "desc: a text of 1 - 120 characters" end
      if r.tooltip ~= nil and not text(r.tooltip, 400) then return nil, at .. "tooltip: a text of 1 - 400 characters" end
      if r.enabled ~= nil and type(r.enabled) ~= "function" then return nil, at .. "enabled: function() returning true or false" end
      c.label, c.desc, c.tooltip, c.enabled, c.indent = r.label, r.desc, r.tooltip, r.enabled, r.indent and true or false
      if t == "button" then
        if not text(r.text, 30) then return nil, at .. "text: the button's text, 1 - 30 characters" end
        if type(r.onClick) ~= "function" then return nil, at .. "onClick: function()" end
        c.text, c.onClick = r.text, r.onClick
      else
        if type(r.get) ~= "function" then return nil, at .. "get: function() returning the value" end
        if type(r.set) ~= "function" then return nil, at .. "set: function(value)" end
        c.get, c.set = r.get, r.set
        if t == "slider" then
          if type(r.min) ~= "number" or type(r.max) ~= "number" or r.min >= r.max then return nil, at .. "min / max: numbers, min below max" end
          if r.step ~= nil and (type(r.step) ~= "number" or r.step <= 0) then return nil, at .. "step: a number above 0" end
          if r.format ~= nil and not text(r.format, 20) then return nil, at .. "format: a text like \"%d %%\"" end
          c.min, c.max, c.step, c.format = r.min, r.max, r.step or 1, r.format
        elseif t == "dropdown" then
          if type(r.values) ~= "table" or #r.values == 0 or #r.values > 40 then return nil, at .. "values: a list of 1 - 40 { value, text }" end
          c.values = {}
          for j, v in ipairs(r.values) do
            if type(v) ~= "table" or v[1] == nil or type(v[1]) == "table" or type(v[1]) == "function" or not text(v[2], 60) then
              return nil, at .. "values[" .. j .. "]: { value, text }"
            end
            c.values[j] = { v[1], v[2] }
          end
        end
      end
    end
    out[i] = c
  end
  return out
end

local API = { version = 1 }
function API.GetVersion()
  return (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
end
-- the language OneForAll shows its texts in: "enUS", "deDE", "frFR", "esES" or "ptBR" (6.17.0-beta26; Discord Endrios 14.12.2026 for
-- his plugin "OneForAll Gamepad" - plugins should not read OneForAllDB.language themselves). A change needs a /reload.
function API.GetLanguage()
  return FLT.Language and FLT.Language() or "enUS"
end
-- a page in the "3rd party plugins" tab; true, or false and why
function API.RegisterPanel(spec)
  if type(spec) ~= "table" then return false, "spec: a table" end
  if not text(spec.addon, 60) then return false, "addon: the name of your addon" end
  if not name(spec.key) then return false, "key: 1 - 40 letters, digits or _" end
  if not text(spec.label, 40) then return false, "label: a text of 1 - 40 characters" end
  if spec.desc ~= nil and not text(spec.desc, 120) then return false, "desc: a text of 1 - 120 characters" end
  local rows
  if spec.settings ~= nil then -- a page of settings rows instead of an own page
    if spec.create ~= nil then return false, "create or settings, not both" end
    local why
    rows, why = checkRows(spec.settings)
    if not rows then return false, why end
  elseif type(spec.create) ~= "function" then return false, "create: function(panel)" end
  if byKey[spec.key] then return false, "key: already registered" end
  local p = { addon = spec.addon, key = spec.key, label = spec.label, desc = spec.desc, icon = icon(spec.icon), create = spec.create, rows = rows }
  pages[#pages + 1] = p; byKey[p.key] = p
  if page then page.Rebuild() end
  return true
end
-- opens the OneForAll window on that page; false when the key is unknown
function API.OpenPanel(key)
  if not byKey[key] then return false end
  wanted = key
  FLT:OpenPanel("plugins")
  if page then page.Select(key) end
  wanted = nil
  return true
end
-- a settings page reads its values again (they changed outside the page, e.g. by a slash command)
function API.RefreshPanel(key)
  local p = byKey[key]
  if p and p.refresh then p.refresh() end
end
-- Actions (6.10.0): open one of OneForAll's own tabs, a dungeon's page, the window itself. Like the player's own clicks - nothing
-- of the player's settings is changed, except that a tab he hid shows again when it is asked for (as with our own buttons).
function API.GetTabs()
  local out = {}
  for _, sp in ipairs(UI.panels or {}) do out[#out + 1] = sp.key end
  table.sort(out)
  return out
end
function API.OpenTab(key)
  local known = false
  for _, sp in ipairs(UI.panels or {}) do if sp.key == key then known = true end end
  if not known then return false end
  FLT:OpenPanel(key)
  return true
end
-- name: the dungeon's English name ("Scholomance"); false when we do not have it
function API.OpenDungeon(name)
  local d
  for _, x in ipairs(FLT.DUNGEONS or {}) do if x.name == name then d = x; break end end
  if not d then return false end
  FLT:OpenPanel("dungeons")
  if UI.OpenDungeon then UI.OpenDungeon(d) end
  return true
end
function API.ToggleWindow() FLT:ToggleUI() end
function API.IsWindowShown() return UI.IsWindowShown and UI.IsWindowShown() or false end

-- OneForAll's own Quality of Life options, READ ONLY (6.10.0): the value of an option by its internal name (the key QoL.Get takes),
-- and a call when the player changes it. Only plain values (switches, sizes, choices) - a table (the player's lists, colours) is never
-- handed out. There is no list of all names (most switches are off by default and have no entry anywhere until the player sets them):
-- an unknown name and a switch never touched both give nil. The names are ours and change freely; nothing can be set from outside.
function API.GetOption(key)
  local Q = FLT.QoL
  if not (name(key) and Q and Q.Get) then return nil end
  local v = Q.Get(key)
  if type(v) == "table" then return nil end
  return v
end
local watchers -- [key] = { fn, ... }; QoL.Set tells us only once somebody watches
function API.OnOptionChanged(key, fn)
  if not name(key) then return false, "key: the option's name" end
  if type(fn) ~= "function" then return false, "fn: function(value, key)" end
  if not (FLT.QoL and FLT.QoL.Set) then return false, "no options" end
  if not watchers then
    watchers = {}
    FLT.QoL._watch = function(k, v)
      local t = watchers[k]
      if t and type(v) ~= "table" then for i = 1, #t do fenced(t[i], v, k) end end
    end
  end
  local t = watchers[key]; if not t then t = {}; watchers[key] = t end
  t[#t + 1] = fn
  return true
end

-- Events (6.10.0): plain messages about what happened in OneForAll - values only, never one of our frames or tables. FLT.Tell is
-- called at the places below; without a listener it does nothing.
--   WISHLIST_CHANGED(itemID, onList)      UI/GearPlanner.lua FLT.ToggleWishlist
--   PANEL_OPENED(tab) / PANEL_CLOSED(tab) UI/MainFrame.lua tellTab: the tab the player sees (GetTabs names)
--   BOOK_ALERT_SHOWN(name, zone, x, y)    Proximity.lua: the "Library Book nearby" popup
-- since 6.24.0 (user 31.12.2026, #api-request), without values and gathered (FLT.TellSoon):
--   CRAFTING_LIST_CHANGED                 UI/CraftList.lua changed()
--   GEAR_SPEC_CHANGED                     UI/GearValue.lua: spec, profile, weights, talents, level, Pawn
--   UPGRADES_CHANGED                      UI/GearValue.lua, UI/GearMarks.lua: the arrows may be others now
local EVENTS = { WISHLIST_CHANGED = true, PANEL_OPENED = true, PANEL_CLOSED = true, BOOK_ALERT_SHOWN = true,
  CRAFTING_LIST_CHANGED = true, GEAR_SPEC_CHANGED = true, UPGRADES_CHANGED = true }
local listeners = {}
local soon, SIG, sigs = {}, {}, {} -- SIG[event]() -> what the event is about as a text; sigs: the last one told
function API.On(event, fn)
  if not EVENTS[event] then return false, "event: one of the events in API.md" end
  if type(fn) ~= "function" then return false, "fn: a function" end
  local t = listeners[event]; if not t then t = {}; listeners[event] = t end
  t[#t + 1] = fn
  if event == "CRAFTING_LIST_CHANGED" and not sigs[event] then sigs[event] = SIG[event]() end
  return true
end
function FLT.Tell(event, ...)
  local t = listeners[event]
  if not t then return end
  for i = 1, #t do fenced(t[i], ...) end
end
-- several changes at once = one message 0.2 s later, and only when what it is about really changed (SIG)
function FLT.TellSoon(event)
  if not listeners[event] or soon[event] or not (C_Timer and C_Timer.After) then return end
  soon[event] = true
  C_Timer.After(0.2, function()
    soon[event] = nil
    if SIG[event] then
      local s = SIG[event]()
      if s == sigs[event] then return end
      sigs[event] = s
    end
    FLT.Tell(event)
  end)
end

-- an element for the info bar (the player ticks it under "Other addons"); true, or false and why
function API.RegisterInfoBarElement(spec)
  if type(spec) ~= "table" then return false, "spec: a table" end
  if not text(spec.addon, 60) then return false, "addon: the name of your addon" end
  if not name(spec.key) then return false, "key: 1 - 40 letters, digits or _" end
  if not text(spec.label, 40) then return false, "label: a text of 1 - 40 characters" end
  if spec.text ~= nil and type(spec.text) ~= "function" then return false, "text: function() returning a string" end
  if spec.tooltip ~= nil and type(spec.tooltip) ~= "function" then return false, "tooltip: function(tooltip)" end
  if spec.onClick ~= nil and type(spec.onClick) ~= "function" then return false, "onClick: function(frame, button)" end
  if spec.menu ~= nil and type(spec.menu) ~= "function" then return false, "menu: function() returning the entries" end
  if spec.text == nil and icon(spec.icon) == nil then return false, "text or icon is needed" end
  if elements[spec.key] or not (FLT.InfoBar and FLT.InfoBar.AddForeign) then return false, "key: already registered" end
  elements[spec.key] = true
  FLT.InfoBar.AddForeign({ key = spec.key, label = spec.label, icon = icon(spec.icon), text = spec.text, tooltip = spec.tooltip, onClick = spec.onClick,
    menu = spec.menu })
  return true
end
-- its text or icon changed: drawn again shortly (gathered, only while the bar is open)
function API.RefreshInfoBarElement(key)
  if elements[key] and FLT.InfoBar and FLT.InfoBar.Refresh then FLT.InfoBar.Refresh("api:" .. key) end
end

-- Read-only data (beta7, user 05.12.2026, Jay's guild addon: who wants an item as BiS, who can craft what): the BiS lists
-- (Data/BisLists.lua) and the recipe database (Data/Professions/*.lua). Every call hands out a FRESH COPY with the field names
-- promised in API.md - never our own tables, never our short field names; nothing personal (known recipes, alts, gold, wishlists)
-- is public, except what the player set up here for this character or account: his Crafting List, his Gear Planner spec and whether an item
-- is an upgrade or in a gear set (6.24.0, user 31.12.2026). Our files may be rebuilt freely as long as these functions keep their answers. Indexes are built on first use.
local function listOf(class, spec, list)
  local c = type(class) == "string" and FLT.BIS_LISTS and FLT.BIS_LISTS[class:upper()]
  local s = c and type(spec) == "string" and c[spec]
  return s and s[type(list) == "string" and list or "preraid"] or nil
end
-- the spec names of a class token ("DRUID"), sorted; nil for an unknown class
function API.GetBisSpecs(class)
  local c = type(class) == "string" and FLT.BIS_LISTS and FLT.BIS_LISTS[class:upper()]
  if not c then return nil end
  local out = {}
  for spec in pairs(c) do out[#out + 1] = spec end
  table.sort(out)
  return out
end
-- { slot = { item IDs, best first } } of a class and spec (list: "preraid" = the default, or "t1" since 6.16.0); nil when there is none
function API.GetBisList(class, spec, list)
  local l = listOf(class, spec, list)
  if not l then return nil end
  local out = {}
  for slot, ids in pairs(l) do
    local t = {}
    for i, id in ipairs(ids) do t[i] = math.abs(id) end -- (our mark for the BiS pick, a negative ID, stays inside; it is always first)
    out[slot] = t
  end
  return out
end
-- who has the item on a list: { { class =, spec =, slot =, rank = } ... } (rank 1 = BiS), best rank first; an empty table when nobody
local bisIndex = {}
function API.GetBisRank(itemID, list)
  list = type(list) == "string" and list or "preraid"
  local idx = bisIndex[list]
  if not idx then
    idx = {}; bisIndex[list] = idx
    for cls, specs in pairs(FLT.BIS_LISTS or {}) do
      for spec, lists in pairs(specs) do
        for slot, ids in pairs(lists[list] or {}) do
          for i, id in ipairs(ids) do
            id = math.abs(id)
            local t = idx[id]; if not t then t = {}; idx[id] = t end
            t[#t + 1] = { cls, spec, slot, i }
          end
        end
      end
    end
    for _, t in pairs(idx) do
      table.sort(t, function(a, b)
        if a[4] ~= b[4] then return a[4] < b[4] end
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
      end)
    end
  end
  local out = {}
  for i, e in ipairs(idx[tonumber(itemID) or 0] or {}) do out[i] = { class = e[1], spec = e[2], slot = e[3], rank = e[4] } end
  return out
end
-- the professions with a recipe database, sorted
function API.GetProfessions()
  local out = {}
  for prof in pairs(FLT.PROFESSION_RECIPES or {}) do out[#out + 1] = prof end
  table.sort(out)
  return out
end
local function recipe(prof, r)
  local reagents = {}
  for i, x in ipairs(r.r or {}) do reagents[i] = { itemID = x[1], count = x[2], name = x[3] } end
  return { profession = prof, spellID = r.s, name = r.n, itemID = r.i, count = r.c or 1, quality = r.q, category = r.cat,
    learnedAt = r.req, learnedAtEstimated = r.rw and true or false, yellow = r.y, green = r.g, grey = r.gr,
    reagents = reagents, recipeItemID = r.ri, recipeItemName = r.rn, knownFromStart = r.start and true or false }
end
-- every recipe of a profession (English name as GetProfessions gives it); nil for an unknown one. About 200 - 500 small tables per
-- call: ask once and keep the answer.
function API.GetRecipes(profession)
  local list = type(profession) == "string" and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[profession]
  if not list then return nil end
  local out = {}
  for i, r in ipairs(list) do out[i] = recipe(profession, r) end
  return out
end
-- one recipe by its spell ID; nil when we do not have it
local bySpell
function API.GetRecipe(spellID)
  if not bySpell then
    bySpell = {}
    for prof, list in pairs(FLT.PROFESSION_RECIPES or {}) do for _, r in ipairs(list) do if r.s then bySpell[r.s] = { prof, r } end end end
  end
  local e = bySpell[tonumber(spellID) or 0]
  return e and recipe(e[1], e[2]) or nil
end

-- where to get a reagent of the professions (6.23.0, Discord Nemo / HHEA; user 27.12.2026: without the entries from Wowhead, w = 1);
-- nil when we have nothing for it. Fresh tables, English names; inside an instance the spot is its entrance.
function API.GetReagentSources(itemID)
  local id = tonumber(itemID)
  local s = id and FLT.REAGENT_SOURCES and FLT.REAGENT_SOURCES[id]
  if not s or s.w then return nil end
  local out = { itemID = id, vendors = {}, drops = {}, object = s.o, spots = {} }
  for _, npc in ipairs(s.v or {}) do
    local v = FLT.REAGENT_VENDORS and FLT.REAGENT_VENDORS[npc]
    if v then
      out.vendors[#out.vendors + 1] = { npcID = npc, name = v[1], mapID = v[2], x = v[3], y = v[4],
        side = v[5] == "A" and "Alliance" or v[5] == "H" and "Horde" or nil, instance = v[6] }
    end
  end
  for _, npc in ipairs(s.d or {}) do
    local m = FLT.REAGENT_MOBS and FLT.REAGENT_MOBS[npc]
    if m then out.drops[#out.drops + 1] = { npcID = npc, name = m[1], mapID = m[2], x = m[3], y = m[4], instance = m[6] } end
  end
  out.dropCount = s.dn or #out.drops
  for i, z in ipairs(s.oz or {}) do out.spots[i] = { mapID = z[1], x = z[2], y = z[3], instance = z[5] } end
  return out
end

-- 6.24.0 (user 31.12.2026: "bitte nur die Ja aufnehmen"; #api-request) ---------------------------------------------------------------
-- where the recipe ITEM of a recipe comes from (m4as): vendors with their side, quests, and which other ways exist; nil = unknown recipe
function API.GetRecipeSources(spellID)
  if not API.GetRecipe(spellID) then return nil end
  local r = bySpell[tonumber(spellID)][2]
  local s = r.src or {}
  local out = { recipeItemID = r.ri, vendors = {}, quests = {}, dropCount = s.dn or (s.d and #s.d) or 0, worldDrop = s.wd and true or false,
    object = s.o and true or false, fishing = s.fish and true or false, container = type(s.ci) == "string" and s.ci or nil,
    craftedWith = s.mk and s.mk[1] or nil, favor = r.fav and true or false, trainer = (s.t or not (r.ri or r.start)) and true or false,
    reputation = r.ri and FLT.RECIPE_REP and FLT.RECIPE_REP[r.ri] and true or false }
  for i, v in ipairs(s.v or {}) do
    out.vendors[i] = { npcID = v[1], name = v[2], zone = v[3], mapID = v[4], x = v[5], y = v[6],
      side = v.fac == "A" and "Alliance" or v.fac == "H" and "Horde" or nil }
  end
  for i, q in ipairs(s.qs or {}) do out.quests[i] = { questID = q[1], name = q[2] } end
  return out
end
-- the player's Crafting List (wolf.prints): count = items, crafts = how often to make it; also smelting (profession "Mining")
function API.GetCraftingList()
  local CL, out = FLT.CraftList, {}
  for _, e in ipairs(type(OneForAllDB) == "table" and type(OneForAllDB.craftList) == "table" and OneForAllDB.craftList or {}) do
    local x = CL and CL.Recipe and CL.Recipe(e.s)
    if x then
      local t = recipe(x.prof, x.r)
      out[#out + 1] = { spellID = e.s, profession = x.prof, name = t.name, itemID = t.itemID, count = e.n, crafts = math.ceil(e.n / t.count), reagents = t.reagents }
    end
  end
  return out
end
SIG.CRAFTING_LIST_CHANGED = function()
  local t = {}
  for i, e in ipairs(API.GetCraftingList()) do t[i] = e.spellID .. ":" .. e.count end
  return table.concat(t, ",")
end
-- the spec and weights the Gear Value works with (wolf.prints); nil while the Gear Planner plans for another character. Our short stat
-- names stay inside: STATS is the promise of API.md
local STATS = { str = "strength", agi = "agility", sta = "stamina", int = "intellect", spi = "spirit", ap = "attackPower", rap = "rangedAttackPower",
  fap = "feralAttackPower", dpsmelee = "mainHandDPS", dpsoh = "offHandDPS", speed = "mainHandSpeed", speedoh = "offHandSpeed", dps = "rangedDPS",
  wskill = "weaponSkill", hit = "hit", crit = "crit", haste = "haste", exp = "expertise", spen = "spellPenetration", sp = "spellPower",
  heal = "healing", mp5 = "manaPer5", armor = "armor", def = "defense", dodge = "dodge", parry = "parry", block = "block", bv = "blockValue",
  fire = "fireDamage", frost = "frostDamage", shadow = "shadowDamage", arcane = "arcaneDamage", nature = "natureDamage", holy = "holyDamage",
  hp = "health", hp5 = "healthPer5", mana = "mana" }
-- before the login the game does not know gear and talents: asking then would leave wrong values in the Gear Value's caches
local ready = false
do
  local f = CreateFrame("Frame"); f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    C_Timer.After(1, function() ready = true; FLT.TellSoon("GEAR_SPEC_CHANGED"); FLT.TellSoon("UPGRADES_CHANGED") end)
  end)
  FLT._apiReady = function() ready = true end -- (tests)
end
local function planning() return FLT.Who and FLT.Who.Active and FLT.Who.Active() and true or false end
function API.GetGearSpec()
  local GV = FLT.GearValue
  local w = GV and ready and not planning() and GV.Weights and GV.Weights()
  if not w then return nil end
  local shown, specs, pick, auto = GV.SpecName(), GV.Specs()
  local sp = specs[type(pick) == "number" and specs[pick] and pick or auto or 0]
  local scale = GV.FromPawn() or (shown == "Pawn" and tostring(pick):sub(6)) or nil
  local out = { class = select(2, UnitClass("player")), spec = sp and sp.name or nil, source = shown == "Custom" and "custom" or scale and "pawn" or "spec",
    profile = shown == "Custom" and GV.ProfileName() or scale, chosen = pick ~= nil, level = UnitLevel("player"), weights = {} }
  for k, v in pairs(w) do if STATS[k] and v ~= 0 then out.weights[STATS[k]] = v end end
  -- (as the Value counts them: a spec with one weapon weight uses it for the main hand and half of it for the off hand)
  local main = w.dpsmelee or w.dps or 0
  if main ~= 0 then out.weights.mainHandDPS = main end
  if (w.dpsoh or main * 0.5) ~= 0 then out.weights.offHandDPS = w.dpsoh or main * 0.5 end
  return out
end
SIG.GEAR_SPEC_CHANGED = function()
  local g = API.GetGearSpec()
  if not g then return "" end
  local t = {}
  for k, v in pairs(g.weights) do t[#t + 1] = k .. "=" .. v end
  table.sort(t)
  return table.concat({ tostring(g.spec), g.source, tostring(g.profile), tostring(g.chosen), g.level, table.concat(t, ",") }, "|")
end
-- the bag arrow for an item (zhert_70428): true and its kind, false = none, nil = the game has no data for the item yet
local KINDS = { [false] = "up", [true] = "lighter", spec = "spec", both = "both", ybot = "lighterBoth" }
local MARKS = { up = false, lighter = true, spec = "spec", both = "both", lighterBoth = "ybot" }
function API.IsUpgrade(itemID, itemLink)
  local GM = FLT.GearMarks
  if not (GM and GM.On and GM.On()) then return false end
  itemLink = FLT.Str(itemLink)
  itemID = tonumber(itemID) or tonumber(itemLink and itemLink:match("item:(%d+)"))
  if not itemID then return false end
  local info = C_Item and C_Item.GetItemInfo or GetItemInfo
  if not (ready and info(itemID)) then return nil end
  -- (what is worn there must be known too, or the answer would be wrong)
  local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local loc = instant and select(4, instant(itemID))
  for _, slot in ipairs(loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc] or {}) do
    local worn = GetInventoryItemID and GetInventoryItemID("player", slot)
    if worn and not info(worn) then return nil end
  end
  local up, kind = GM.IsUpgrade(itemID, true, itemLink)
  if not up then return false end
  return true, KINDS[kind or false]
end
-- the picture of a kind: path, and true when it shows two arrows (twice as wide as high); nil for an unknown kind
function API.GetUpgradeArrow(kind)
  local m = MARKS[kind]
  if m == nil or not (FLT.GearMarks and FLT.GearMarks.ArrowFile) then return nil end
  return UI.ASSET_ROOT .. FLT.GearMarks.ArrowFile(m), kind == "both" or kind == "lighterBoth"
end
-- in one of this character's gear sets (the small yellow shield)
function API.IsInGearSet(itemLink)
  local GV = FLT.GearValue
  itemLink = FLT.Str(itemLink)
  return itemLink and GV and GV.InSet and GV.InSet(itemLink) and true or false
end

OneForAll_API = API
FLT.API = API -- (tests)

-- A settings page (checkRows): head (icon, name, one line), below it the rows in a scroll list - the look of the Quality of Life
-- rows (UI/QoL.lua: 34 high, switch in front, name with a grey line below, controls on the right). The plugin's get / set / enabled /
-- onClick run fenced; after a change every row reads its value again, so rows that depend on another follow.
local CHILD_W = 770
local ROW_W = CHILD_W - 8
local function buildSettings(p, c)
  local ic = c:CreateTexture(nil, "ARTWORK"); ic:SetSize(30, 30); ic:SetPoint("TOPLEFT", 16, -12)
  if p.icon then
    FLT.SetTex(ic, p.icon); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if ic.AddMaskTexture and c.CreateMaskTexture then
      local m = c:CreateMaskTexture(); FLT.SetTex(m, UI.ASSET_ROOT .. "talent_icon_mask2", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      m:SetAllPoints(ic); ic:AddMaskTexture(m)
    end
  else FLT.SetTex(ic, GLYPH); ic:SetVertexColor(1, 0.80, 0.40) end
  local title = FLT.NewFS(c, nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 56, -12); title:SetTextColor(1, 0.82, 0.20)
  title:SetText(p.label)
  local sub = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); sub:SetPoint("TOPLEFT", 56, -32); sub:SetTextColor(0.84, 0.81, 0.74)
  sub:SetText(p.desc or p.addon)
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, c, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 10, -60); sf:SetPoint("BOTTOMRIGHT", -28, 8)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(CHILD_W, 10); sf:SetScrollChild(child)
  UI.PlaceScrollBar(sf)

  local fresh = {}
  local function refresh() for i = 1, #fresh do fresh[i]() end end
  local function value(fn) local ok, a, b, d = fenced(fn); if ok then return a, b, d end end
  local y = -4
  -- one option row; controls go on its right side, right to left (place)
  local function row(r)
    local f = CreateFrame("Button", nil, child); f:SetSize(ROW_W, 34); f:SetPoint("TOPLEFT", 4, y); y = y - 34
    local hl = f:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.06))
    local x = 60 + (r.indent and 24 or 0)
    f.label = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); f.label:SetText(r.label)
    -- without a grey line the name sits in the middle of the row, level with its control (user's screenshot 06.12.: "Corner" hung at the top)
    if r.desc then f.label:SetPoint("TOPLEFT", x, -3) else f.label:SetPoint("LEFT", x, 0) end
    f.desc = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); f.desc:SetPoint("TOPLEFT", f.label, "BOTTOMLEFT", 0, -3)
    f.desc:SetJustifyH("LEFT"); f.desc:SetWordWrap(false); f.desc:SetText(r.desc or "")
    f.rightW, f.controls = 0, {}
    f:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_NONE"); GameTooltip:ClearAllPoints(); GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 56, 2)
      GameTooltip:AddLine(r.label, FLT.SkinC(1, 0.82, 0))
      if r.tooltip then GameTooltip:AddLine(r.tooltip, 1, 1, 1, true) end
      if r.tooltip or r.desc then GameTooltip:Show() end
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- enabled(): a row that is off is pale and takes no clicks
    fresh[#fresh + 1] = function()
      local on = true
      if r.enabled then local ok, v = fenced(r.enabled); on = (not ok) or (v and true or false) end
      f.off = not on
      f:SetAlpha(on and 1 or 0.4)
      for _, w in ipairs(f.controls) do if w.EnableMouse then w:EnableMouse(on) end end
    end
    return f
  end
  local function place(f, w, gap)
    w:ClearAllPoints(); w:SetPoint("RIGHT", f, "RIGHT", -10 - f.rightW, 0)
    f.rightW = f.rightW + (tonumber((w:GetWidth())) or 0) + (gap or 6)
    f.controls[#f.controls + 1] = w
  end
  for _, r in ipairs(p.rows) do
    local t = r.type
    if t == "heading" then
      y = y - 8
      UI.SectionTitle(child, r.text, 8, y, -8); y = y - 26
    elseif t == "text" then
      local fs = FLT.NewFS(child, nil, "OVERLAY", "GameFontHighlightSmall"); fs:SetPoint("TOPLEFT", 16, y - 4)
      fs:SetWidth(ROW_W - 40); fs:SetJustifyH("LEFT"); fs:SetTextColor(0.84, 0.81, 0.74); fs:SetText(r.text)
      y = y - math.max(14, math.ceil(tonumber((fs:GetStringHeight())) or 14)) - 10
    elseif t == "custom" then
      local f = CreateFrame("Frame", nil, child); f:SetSize(ROW_W, r.height); f:SetPoint("TOPLEFT", 4, y); y = y - r.height
      if not fenced(r.create, f) then
        f:Hide()
        local fs = FLT.NewFS(child, nil, "OVERLAY", "GameFontDisableSmall"); fs:SetPoint("TOPLEFT", 16, y + r.height - 4)
        fs:SetText(string.format(L["This page could not be built. The error comes from the addon %s."], p.addon))
      end
    else
      local f = row(r)
      if t == "toggle" then
        local cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate"))
        cb:SetSize(24, 24); cb:SetPoint("LEFT", 8 + (r.indent and 24 or 0), 0)
        f.controls[#f.controls + 1] = cb
        cb:SetScript("OnClick", function(b) fenced(r.set, b:GetChecked() and true or false); refresh() end)
        f:SetScript("OnClick", function() if not f.off then cb:Click() end end)
        fresh[#fresh + 1] = function() cb:SetChecked(value(r.get) and true or false) end
      elseif t == "slider" then
        local val = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); val:SetTextColor(FLT.TextC(1, 0.82, 0.2))
        val:SetWidth(52); val:SetJustifyH("RIGHT"); place(f, val, 10)
        local loading, last = true, nil
        local function show(v)
          local ok, s = pcall(string.format, r.format or "%s", v)
          val:SetText(ok and s or tostring(v))
        end
        local sl = UI.Slider(f, 130, r.min, r.max, r.step, function(v)
          show(v)
          if loading or v == last then return end
          last = v
          fenced(r.set, v)
        end)
        place(f, sl, 10)
        fresh[#fresh + 1] = function()
          local v = tonumber((value(r.get))) or r.min
          v = math.max(r.min, math.min(r.max, v))
          loading = true; last = v; sl:SetValue(v); show(v); loading = false
        end
      elseif t == "dropdown" then
        local b = UI.GoldButton(f, "", 150, 22, nil, 11); place(f, b)
        local arrow = b:CreateTexture(nil, "OVERLAY"); arrow:SetSize(12, 12); arrow:SetPoint("RIGHT", -8, 0)
        FLT.SetTex(arrow, UI.ASSET_ROOT .. "chevron"); arrow:SetTexCoord(0, 0.5, 0, 1)
        b.icon, b.iconRight, b.iconGap = arrow, true, 8
        local cur
        local function show()
          local v = value(r.get)
          cur = nil
          for i, o in ipairs(r.values) do if o[1] == v then cur = i end end
          b:SetLabel(cur and r.values[cur][2] or "-")
        end
        b:SetScript("OnClick", function(self)
          local opts = {}
          for i, o in ipairs(r.values) do opts[i] = { key = i, label = o[2] } end
          UI.OpenDropDown(self, opts, cur, function(i) fenced(r.set, r.values[i][1]); refresh() end)
        end)
        fresh[#fresh + 1] = show
      elseif t == "color" then
        local sw = UI.GoldButton(f, "", 50, 22, nil, 11); place(f, sw)
        local chip = sw:CreateTexture(nil, "OVERLAY"); chip:SetSize(30, 12); chip:SetPoint("CENTER")
        local function rgb()
          local cr, cg, cb = value(r.get)
          return tonumber(cr) or 1, tonumber(cg) or 1, tonumber(cb) or 1
        end
        local function show() local cr, cg, cb = rgb(); chip:SetColorTexture(cr, cg, cb, 1) end
        sw:SetScript("OnClick", function()
          local cr, cg, cb = rgb()
          UI.PickColor({ cr, cg, cb }, function(nr, ng, nb) fenced(r.set, nr, ng, nb); show() end)
        end)
        fresh[#fresh + 1] = show
      elseif t == "button" then
        local b = UI.GoldButton(f, r.text, 130, 22, nil, 11); place(f, b)
        b:SetScript("OnClick", function() fenced(r.onClick); refresh() end)
      end
      f.desc:SetWidth(math.max(60, ROW_W - 60 - (r.indent and 24 or 0) - f.rightW - 24))
    end
  end
  child:SetHeight(-y + 12)
  p.refresh = refresh
  c:SetScript("OnShow", refresh)
  refresh()
end

-- the plugin's own code builds its page: fenced, its error goes to the error handler with its stack
local function build(p, body)
  local c = CreateFrame("Frame", nil, body); c:SetAllPoints(body)
  p.frame = c
  local msg
  local ok = xpcall(p.rows and function(page) buildSettings(p, page) end or p.create, function(e)
    msg = tostring(e)
    local h = geterrorhandler and geterrorhandler()
    if h then h(e) end
  end, c)
  if not ok then c:Hide(); p.failed = msg or "?" end
end

-- A page's entry in the side list (beta6, user 05.12.2026: "nicht einzeilig ... aehnlich wie die tools in qol, aber nicht ganz so
-- gross"): a small card like the Quality of Life tool tiles - the icon in a gold frame, the page's name, under it the addon it
-- comes from; the chosen one gets the gold stripe, a gold edge and a warm fill. One addon can register several pages, each its card.
local TILE_H, TILE_GAP = 50, 8
local EDGE, EDGE_ON = { 0.45, 0.36, 0.20, 0.90 }, { 0.95, 0.75, 0.30, 1 }
local function tile(nav, y, p)
  local b = CreateFrame("Button", nil, nav); b:SetSize(UI.NAV.entryW, TILE_H); b:SetPoint("TOPLEFT", UI.NAV.entryX, y)
  local card = UI.Card(b, b, 8, EDGE, { FLT.SkinC(0.070, 0.064, 0.058, 0.96) })
  local stripe = UI.makeTexture(b, "ARTWORK", 0.95, 0.75, 0.30, 0.9); stripe:SetSize(3, TILE_H - 18); stripe:SetPoint("LEFT", 4, 0)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
  hl:SetColorTexture(FLT.SkinC(0.95, 0.75, 0.30, 0.10))
  local frame = CreateFrame("Frame", nil, b); frame:SetSize(32, 32); frame:SetPoint("LEFT", 10, 0)
  UI.Card(frame, frame, 6, { 0.85, 0.68, 0.32, 1 }, { 0, 0, 0, 1 }, "BACKGROUND", 0)
  local ic = frame:CreateTexture(nil, "ARTWORK")
  if p.icon then
    ic:SetPoint("TOPLEFT", 3, -3); ic:SetPoint("BOTTOMRIGHT", -3, 3); FLT.SetTex(ic, p.icon); ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  else -- no icon of its own: the plugin glyph
    ic:SetPoint("TOPLEFT", 7, -7); ic:SetPoint("BOTTOMRIGHT", -7, 7); FLT.SetTex(ic, GLYPH); ic:SetVertexColor(1, 0.80, 0.40)
  end
  local label = FLT.NewFS(b, nil, "OVERLAY", "GameFontNormal"); label:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, -2); label:SetPoint("RIGHT", -8, 0)
  label:SetJustifyH("LEFT"); label:SetText(p.label); if label.SetWordWrap then label:SetWordWrap(false) end
  do local font, _, flags = label:GetFont(); if font then label:SetFont(font, 12, flags) end end
  local from = FLT.NewFS(b, nil, "OVERLAY", "GameFontDisableSmall"); from:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4); from:SetPoint("RIGHT", -8, 0)
  from:SetJustifyH("LEFT"); from:SetText(p.addon); if from.SetWordWrap then from:SetWordWrap(false) end
  function b:SetActive(on)
    stripe:SetShown(on and true or false)
    card:SetBorder(unpack(on and EDGE_ON or EDGE))
    if on then card:SetFill(0.22, 0.155, 0.055, 0.98); label:SetTextColor(FLT.TextC(1, 0.90, 0.62))
    else card:SetFill(FLT.SkinC(0.070, 0.064, 0.058, 0.96)); label:SetTextColor(FLT.TextC(0.92, 0.84, 0.66)) end
  end
  b:SetActive(false)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(p.label, 1, 0.82, 0)
    if p.desc then GameTooltip:AddLine(p.desc, 1, 1, 1, true) end
    GameTooltip:AddLine(string.format(L["From the addon %s"], p.addon), 0.6, 0.6, 0.6); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b, y - TILE_H - TILE_GAP
end

local function createPluginsPanel(parent)
  local panel = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(panel, parent, UI.TITLE_BAND_H)
  -- the side list like every tab (UI.SideNav geometry); its head: the tab's glyph instead of a painted emblem
  local nav, navY = UI.SideNav(panel, -74)
  local e = nav:CreateTexture(nil, "ARTWORK"); e:SetSize(26, 26); e:SetPoint("TOPLEFT", 9, -9); FLT.SetTex(e, GLYPH); e:SetVertexColor(1, 0.80, 0.40)
  local t = FLT.NewFS(nav, nil, "OVERLAY", "GameFontNormalLarge"); t:SetPoint("LEFT", e, "RIGHT", 13, 0); t:SetText(L["Plugins"])
  t:SetTextColor(1, 0.84, 0.42); t:SetJustifyH("LEFT")
  navY = navY - 54
  local body = CreateFrame("Frame", nil, panel)
  body:SetPoint("TOPLEFT", 182, -74); body:SetPoint("BOTTOMRIGHT", -8, 4)
  -- no plugin / a page that could not be built
  local note = FLT.NewFS(body, nil, "OVERLAY", "GameFontNormalLarge"); note:SetPoint("TOP", 0, -120); note:SetTextColor(1, 0.82, 0.20)
  local sub = FLT.NewFS(body, nil, "OVERLAY", "GameFontHighlight"); sub:SetPoint("TOP", note, "BOTTOM", 0, -12)
  sub:SetWidth(560); sub:SetJustifyH("CENTER"); sub:SetTextColor(0.84, 0.81, 0.74)
  -- 6.23.0-beta10 (user 28.12.2026: "einen hinweis, falls noch nichts installiert ist, dass man plugins im discord finden kann")
  local find = UI.GoldButton(body, L["Find plugins"], 150, 26, nil, 13); find:SetPoint("TOP", sub, "BOTTOM", 0, -18); find:Hide()
  find:SetScript("OnClick", function() FLT:OpenPanel("community") end)

  local entries, shown = {}, nil
  local function show(key)
    local p = byKey[key] or pages[1]
    shown = p and p.key
    for i, b in ipairs(entries) do b:SetActive(pages[i] == p) end
    for _, o in ipairs(pages) do if o.frame and o ~= p then o.frame:Hide() end end
    if not p then
      note:SetText(L["No plugins installed"]); sub:SetText(L["Other addons can add their own pages to OneForAll. They are listed here."] .. "\n\n" .. L["You can find plugins in our Discord, in the channel #integrations."])
      note:Show(); sub:Show(); find:Show()
      return
    end
    find:Hide()
    if type(OneForAllCharDB) == "table" then OneForAllCharDB.pluginPage = p.key end
    if not p.frame then build(p, body) end
    if p.failed then
      note:SetText(p.label); sub:SetText(string.format(L["This page could not be built. The error comes from the addon %s."], p.addon) .. "\n\n|cff9d9d9d" .. p.failed .. "|r")
      note:Show(); sub:Show()
    else
      note:Hide(); sub:Hide(); p.frame:Show()
    end
  end
  local function rebuild()
    for i = #entries + 1, #pages do
      local p = pages[i]
      local b; b, navY = tile(nav, navY, p)
      b:SetScript("OnClick", function() show(p.key) end)
      entries[i] = b
    end
    if panel:IsShown() then show(shown) end
  end
  page = { Select = show, Rebuild = rebuild }
  -- shown: the page asked for (OpenPanel), else the one shown last, else this character's last one
  panel:SetScript("OnShow", function()
    local key = wanted or shown or (type(OneForAllCharDB) == "table" and OneForAllCharDB.pluginPage)
    wanted = nil
    show(key)
  end)
  rebuild()
  return panel
end

UI.RegisterPanel({ key = "plugins", label = N"3rd party plugins", tip = N"Pages that other addons add to OneForAll.", order = 8, tabWidth = 27,
  icon = GLYPH, glyph = GLYPH, create = createPluginsPanel })
