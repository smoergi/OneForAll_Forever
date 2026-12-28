local _, FLT = ...
-- Quality of Life, Tooltips: Tooltips: prices, boss drops, recipes, BiS, short stats, tooltip at the mouse.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local money, short, junkList = P.money, P.short, P.junkList

-- ---------------------------------------------------------------------------
-- Tooltips: sell price, boss drops, who knows a recipe
-- ---------------------------------------------------------------------------
local dropIndex
local function bossDrops(id)
  if not dropIndex then
    dropIndex = {}
    for _, d in ipairs(FLT.DUNGEONS or {}) do
      for _, b in ipairs(d.bosses or {}) do
        for _, it in ipairs(b.loot or {}) do
          if it.id then
            dropIndex[it.id] = dropIndex[it.id] or {}
            -- boss and dungeon in the client's language (6.2.0; the index is built at the first tooltip, after ADDON_LOADED)
            table.insert(dropIndex[it.id], (FLT.Name and FLT.Name(b.name) or b.name) .. " (" .. (FLT.DungeonName and FLT.DungeonName(d.name) or d.name) .. ")")
          end
        end
      end
    end
  end
  return dropIndex[id]
end

local recipeIndex
local function recipeByItem(id)
  if not recipeIndex then
    recipeIndex = {}
    for prof, list in pairs(FLT.PROFESSION_RECIPES or {}) do
      for _, r in ipairs(list) do if r.ri then recipeIndex[r.ri] = { prof = prof, s = r.s } end end
    end
  end
  return recipeIndex[id]
end

-- Characters that share a first name share OneForAllCharDB (Core.lua, FLT.FullName): the professions in it can be another one's. They
-- carry their owner's GUID (professionsOf); when it is somebody else, this character's own recipes come back from the account-wide
-- copy (6.20.0-beta13: before, the last one played gave his recipes to the next, and the copy of the other was overwritten).
-- Called before anything reads or saves the professions at login (SnapshotRecipes, readSkillLines).
function FLT.OwnProfessions()
  local c, key = OneForAllCharDB, FLT.CharKey and FLT.CharKey()
  if type(c) ~= "table" or not tostring(key):find("^Player%-") or c.professionsOf == key then return end
  if c.professionsOf then
    local mine = type(OneForAllDB) == "table" and type(OneForAllDB.altRecipes) == "table" and OneForAllDB.altRecipes[key]
    local t = {}
    for prof, set in pairs(type(mine) == "table" and mine or {}) do
      if type(set) == "table" and FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] then
        local known = {}
        for s in pairs(set) do known[s] = true end
        t[prof] = { known = known, scanned = next(known) ~= nil or nil }
      end
    end
    c.professions = t
  end
  c.professionsOf = key -- (no owner noted yet: data from before, kept as it is)
end
-- Copy this character's known recipes to the account (for "Twinks: ..."; key FLT.CharKey, 6.2.5).
function QoL.SnapshotRecipes()
  if type(OneForAllDB) ~= "table" or type(OneForAllCharDB) ~= "table" or not FLT.CharKey then return end
  FLT.OwnProfessions()
  local profs = OneForAllCharDB.professions
  if type(profs) ~= "table" then return end
  OneForAllDB.altRecipes = OneForAllDB.altRecipes or {}
  local snap = {}
  for prof, p in pairs(profs) do
    if type(p) == "table" and type(p.known) == "table" then
      local t = {}
      for s, v in pairs(p.known) do if v then t[s] = true end end
      snap[prof] = t
    end
  end
  FLT.CharSave(OneForAllDB.altRecipes, snap)
end
local function twinksKnowing(prof, s)
  local out, all = {}, type(OneForAllDB) == "table" and OneForAllDB.altRecipes or {}
  for key, data in pairs(all) do
    if not FLT.IsMyChar(key) and type(data) == "table" and type(data[prof]) == "table" and data[prof][s] then
      out[#out + 1] = FLT.CharLabel(all, key, data)
    end
  end
  table.sort(out)
  return out
end

local function nameList(list, max)
  if #list <= max then return table.concat(list, ", ") end
  local t = {}
  for i = 1, max do t[i] = list[i] end
  return table.concat(t, ", ") .. string.format(" +%d", #list - max)
end

-- Disenchant value (6.2.6-beta33, user 12.11.: "disenchant value ... als schalter im qol ... nur wenn auctionator
-- installiert ist ... im gleichen stil wie auctionator und darunter"): the expected worth of the dust, essences and shards
-- (Data/Disenchant.lua chances x Auctionator prices) for green, blue and purple weapons and armor; nil = none / no prices
do -- (in a block: the file is at Lua's limit of 200 locals)
local NO_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_AMMO = true, INVTYPE_QUIVER = true }
-- (beta34, user 12.11.: "sehe keinen tooltip fuer disenchant" - the Forever client has these only under C_Item; looked
-- up at call time so the tests can swap them)
local function info(id) local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo; if f then return f(id) end end
local function instant(id) local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant; if f then return f(id) end end
-- what disenchanting an item can give: { { itemID, chance, min, max }, ... } of Data/Disenchant.lua; nil = cannot be disenchanted
function QoL.DisenchantParts(id)
  local T = FLT.DISENCHANT
  if not T then return nil end
  local _, _, _, loc, _, cls = instant(id)
  if not (cls == 2 or cls == 4) or not loc or loc == "" or NO_DE[loc] then return nil end
  local _, _, q, ilvl = info(id)
  local list = q and T[q]
  if not (list and ilvl and ilvl > 0) then return nil end
  for _, b in ipairs(list) do
    if ilvl <= b[1] then return (cls == 2 and b.weapon) or b.armor end
  end
end
function QoL.DisenchantValue(id)
  local SU = FLT.SkillUp
  if not (SU and SU.AHPrice) then return nil end
  local parts = QoL.DisenchantParts(id)
  if not parts then return nil end
  local v = 0
  for _, p in ipairs(parts) do
    local price = SU.AHPrice(p[1])
    if price then v = v + price * p[2] * (p[3] + p[4]) / 2 end
  end
  return v > 0 and v or nil
end
-- the materials as tooltip lines (6.9.0-beta9, Discord theb00gieman, 10 votes: "what mats items would possibly give if disenchanted";
-- QoL "deMats", needs no auction addon): "75%  1-2 Strange Dust"
function QoL.DisenchantMatLines(tt, id)
  local parts = QoL.DisenchantParts(id)
  if not parts then return end
  tt:AddLine(L["Disenchants into:"], 1, 0.82, 0)
  for _, p in ipairs(parts) do
    local name = (FLT.ItemName and FLT.ItemName(p[1])) or ("item " .. p[1])
    local n = p[3] == p[4] and tostring(p[3]) or (p[3] .. "-" .. p[4])
    tt:AddDoubleLine("  " .. n .. " " .. name, string.format("%d%%", math.floor(p[2] * 100 + 0.5)), 1, 1, 1, 0.75, 0.75, 0.75)
  end
end
end

-- beta35 (user 12.11.: "bekommt man den eintrag irgendwie direkt drunter ... also unter Auction"): right under Auctionator's
-- "Auction" line. 6.2.12-beta22 (Discord razoroth 18.11.: ItemTree's divider sat on our moved text, lines pushed out of the
-- tooltip): no more moving text between the tooltip's lines (other addons anchor their pieces to those lines) - the line is
-- added while Auctionator writes its own, right after its Auction line (post-hook on Auctionator.Tooltip.AddAuctionTip).
-- Without that hook, or with Auctionator's auction price line switched off: at the end of the tooltip as before.
do
  -- beta25 (tester Deaders 19.11.: "this line is not displayed at all" - an enchanter, recipe tooltips): Auctionator's pass
  -- may run before ours or not at all (no auction line for that item), and tt:GetItem() can be empty there. So: the item of
  -- our pass is remembered; Auctionator's pass uses it; if Auctionator already ran without adding, or does not run in this
  -- fill, the line goes at the end (next frame at the latest).
  local hooked, done, watched, lastId, fired = false, {}, {}, {}, {}
  -- 6.4.1 (Discord gruikhan: on a soulbound weapon in the bags the line flickered): items Auctionator writes nothing for get the
  -- line right away - bag tooltips are refilled again and again, and the line added a frame later blinked on every refill
  local direct, nDirect = {}, 0
  local function watch(tt)
    if watched[tt] or not tt.HookScript then return end
    watched[tt] = true
    tt:HookScript("OnTooltipCleared", function(self) done[self], lastId[self], fired[self] = nil, nil, nil end)
  end
  local function add(tt, id)
    if done[tt] then return end
    local v = id and QoL.DisenchantValue(id)
    if not v then return end
    watch(tt)
    tt:AddDoubleLine(L["Disenchant"], money(v), 1, 0.82, 0, 1, 1, 1)
    done[tt] = true
  end
  local function hook()
    if hooked then return true end -- (not cached while missing: Auctionator may load after the first tooltip)
    local tips = Auctionator and Auctionator.Tooltip
    hooked = hooksecurefunc and type(tips) == "table" and type(tips.AddAuctionTip) == "function" and true or false
    if hooked then
      hooksecurefunc(tips, "AddAuctionTip", function(tt)
        if type(tt) ~= "table" or not QoL.Get("deValue") then return end
        if tt.IsForbidden and tt:IsForbidden() then return end
        watch(tt); fired[tt] = true
        local id = lastId[tt]
        if id and direct[id] then direct[id] = nil; nDirect = nDirect - 1 end
        if not id and tt.GetItem then
          local ok, _, link = pcall(tt.GetItem, tt)
          if ok and type(link) == "string" and not FLT.IsSecret(link) then id = tonumber(link:match("item:(%d+)")) end
        end
        if id then pcall(add, tt, id) end
      end)
    end
    return hooked
  end
  local function auctionLineOn()
    local C = Auctionator and Auctionator.Config
    local ok, on = pcall(function() return C.Get(C.Options.AUCTION_TOOLTIPS) end)
    return ok and on and true or false
  end
  function QoL.DisenchantLine(tt, id)
    if done[tt] or not id then return end
    watch(tt); lastId[tt] = id
    if direct[id] or not (hook() and auctionLineOn()) or fired[tt] then add(tt, id); return end -- no hook / Auctionator was first
    -- Auctionator's pass comes later in this fill and adds it under Auction; if it never comes: at the end, next frame
    if C_Timer then
      C_Timer.After(0, function()
        if not done[tt] and lastId[tt] == id and tt.IsShown and tt:IsShown() then
          if not direct[id] then
            if nDirect > 500 then wipe(direct); nDirect = 0 end
            direct[id] = true; nDirect = nDirect + 1
          end
          add(tt, id); if done[tt] then tt:Show() end
        end
      end)
    end
  end
  QoL._deDone = done -- tests
end

-- BiS lists in item tooltips (6.7.0-beta24, user 01.12.: "bei BIS Items einen Tooltip hinzufuegen ... wobei man das 'Wrist' weg
-- lassen koennte"; QoL "bisTip", on): every class and spec whose pre-raid list (Data/BisLists.lua, wowtbc.gg) has the item among its
-- first five, the player's class first. The index is built at the first item tooltip.
do -- (QoL.lua is at Lua 5.1's limit of 200 locals in the main chunk)
local bisIndex, bisList -- (built for one list; another list in the options builds it anew)
local BIS_RANK = { N"BiS", N"2nd BiS", N"3rd BiS", N"4th BiS", N"5th BiS" }
local BIS_QC = { { r = 1, g = 0.5, b = 0 }, { r = 0.64, g = 0.21, b = 0.93 }, { r = 0, g = 0.44, b = 0.87 }, { r = 0.12, g = 1, b = 0 }, { r = 1, g = 1, b = 1 } }
local function bisFor(id)
  local want = bisList
  if not bisIndex then
    bisIndex = {}
    for cls, specs in pairs(FLT.BIS_LISTS or {}) do
      for spec, lists in pairs(specs) do
        for _, ids in pairs(lists[want] or {}) do -- (rings and trinkets have two lists: the better place counts)
          for i = 1, math.min(5, #ids) do
            local k = math.abs(ids[i])
            local t = bisIndex[k]; if not t then t = {}; bisIndex[k] = t end
            local found
            for _, e in ipairs(t) do if e[1] == cls and e[2] == spec then found = e; if i < e[3] then e[3] = i end end end
            if not found then t[#t + 1] = { cls, spec, i } end
          end
        end
      end
    end
  end
  return bisIndex[id]
end
local bisMe, bisRows, bisSpecs = nil, {}, nil
local function bisSort(a, b)
  local am, bm = a[1] == bisMe, b[1] == bisMe
  if am ~= bm then return am end
  if a[3] ~= b[3] then return a[3] < b[3] end
  if a[1] ~= b[1] then return a[1] < b[1] end
  return (a[2] or "") < (b[2] or "")
end
-- the rows of an item, worked out once: a class whose every spec has the item at the same place is one row "Class - all specs"
-- (beta25, user 01.12.: "das wuerde sich ja zusammenfassen lassen: Warrior - All specs BIS")
local function rowsFor(id)
  local want = QoL.Get("bisTipList") or "preraid"
  if bisList ~= want then bisIndex, bisList, bisRows = nil, want, {} end
  local r = bisRows[id]
  if r ~= nil then return r end
  local t = bisFor(id)
  if not t then bisRows[id] = false; return false end
  if not bisSpecs then
    bisSpecs = {}
    for cls, specs in pairs(FLT.BIS_LISTS or {}) do local n = 0; for _ in pairs(specs) do n = n + 1 end; bisSpecs[cls] = n end
  end
  local per, same = {}, {}
  for _, e in ipairs(t) do
    per[e[1]] = (per[e[1]] or 0) + 1
    if same[e[1]] == nil then same[e[1]] = e[3] elseif same[e[1]] ~= e[3] then same[e[1]] = false end
  end
  r = {}
  local done = {}
  for _, e in ipairs(t) do
    local cls = e[1]
    if same[cls] and per[cls] == bisSpecs[cls] and per[cls] > 1 then
      if not done[cls] then done[cls] = true; r[#r + 1] = { cls, nil, e[3] } end -- (spec nil = all specs)
    else
      r[#r + 1] = e
    end
  end
  bisMe = select(2, UnitClass("player"))
  table.sort(r, bisSort)
  bisRows[id] = r
  return r
end
-- "Only my spec" (6.11.0-beta3): the lists that belong to the player's talent tree (the one with most points, as the Gear Value has
-- it) - some trees have two lists
local BIS_MINE = { DRUID = { ["Feral Combat"] = { ["Feral DPS"] = true, ["Feral Tank"] = true } },
  HUNTER = { Survival = { Survival = true, ["Survival Melee"] = true } }, PALADIN = { Holy = { Holy = true, Shockadin = true } } }
local bisOne, bisPick = {}, {}
function QoL.BisLines(tt, id)
  local t = rowsFor(id)
  if not t then return end
  -- 6.11.0-beta3 (user 06.12.2026: "show only my class / show only my spec ... nur eins der beiden kann aktiv sein"): only the rows
  -- of the player's class, or only the ones of his spec's list(s); nothing of them in the lists -> no BiS lines at all
  local onlySpec = QoL.Get("bisTipSpec")
  if onlySpec or QoL.Get("bisTipClass") then
    local me = select(2, UnitClass("player"))
    local mine
    if onlySpec then
      local sp = FLT.GearValue and FLT.GearValue.SpecName and FLT.GearValue.SpecName()
      if sp then
        mine = BIS_MINE[me] and BIS_MINE[me][sp]
        if not mine then wipe(bisOne); bisOne[sp] = true; mine = bisOne end
      end
    end
    wipe(bisPick)
    -- (per spec from the index: the rows fold a class into "all specs"; without a talent tree yet the class's rows as they are)
    for _, e in ipairs(mine and bisIndex[id] or t) do
      if e[1] == me and (not mine or mine[e[2]]) then bisPick[#bisPick + 1] = e end
    end
    if #bisPick == 0 then return end
    if mine then table.sort(bisPick, bisSort) end
    t = bisPick
  end
  tt:AddLine(" ")
  local label = "?"
  for _, o in ipairs(QoL.BIS_TIP_LISTS) do if o.key == bisList then label = L[o.label] end end
  tt:AddLine(L["BiS"] .. "  " .. FLT.DOT .. "  " .. label, 1, 0.82, 0)
  local colors = (type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS) or (type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS) or {}
  local names = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE or {}
  -- the place in item quality colours (beta26, user 01.12.: "BIS - Legendaer (orange), 2nd - Lila, 3 - blau, 4 - gruen, 5 - weiss")
  local qc = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS or {}
  for _, e in ipairs(t) do
    local c, cname = colors[e[1]], names[e[1]] or e[1]
    local q = qc[6 - e[3]] or BIS_QC[e[3]]
    tt:AddDoubleLine(e[2] and (L[e[2]] .. " " .. cname) or string.format(L["%s - all specs"], cname), L[BIS_RANK[e[3]]],
      c and c.r or 1, c and c.g or 1, c and c.b or 1, q.r, q.g, q.b)
  end
end
QoL._bisReset = function() bisIndex, bisList, bisSpecs, bisRows = nil, nil, nil, {} end -- (tests)
end

local function addItemLines(tt, link)
  link = FLT.Str(link) -- (a protected tooltip can hand over a secret link)
  if not link then return end
  local id = tonumber(link:match("item:(%d+)"))
  if not id then return end
  -- right under Auctionator's "Vendor" / "Auction" lines, in their look (only with Auctionator: the prices come from it)
  if QoL.Get("deValue") and FLT.SkillUp and FLT.SkillUp.HasAHPrices() then
    pcall(QoL.DisenchantLine, tt, id)
  end
  if QoL.Get("deMats") then pcall(QoL.DisenchantMatLines, tt, id) end
  -- item level of gear (6.19.0-beta9, user 20.12.2026: "ilvl im tooltip ... mit einem separaten schalter in qol ... standardmaessig aus")
  if QoL.Get("tipItemLevel") and FLT.GearScore then
    local lv = FLT.GearScore.ItemLevel(link)
    if lv and lv > 0 then tt:AddLine(string.format(L["Item Level %d"], lv), 1, 0.82, 0) end
  end
  if QoL.Get("bossDrops") then
    local drops = bossDrops(id)
    if drops then tt:AddLine(L["Drops from:"] .. " " .. nameList(drops, 2), 0.95, 0.80, 0.45, true) end
  end
  if QoL.Get("gearValue") and FLT.GearValue then FLT.GearValue.TooltipLine(tt, id, link) end
  if QoL.Get("tipSet") and QoL.SetNames then -- (QoL/SetGuard.lua)
    local names = QoL.SetNames(link)
    if names then tt:AddLine("|cffffd100" .. L["Set:"] .. "|r " .. names, 1, 1, 1, true) end
  end
  if QoL.Get("bisTip") then QoL.BisLines(tt, id) end
  -- on the wishlist (Armory > Gear Planner): always, it is the player's own choice (user 03.11.)
  if FLT.IsOnWishlist and FLT.GearValue and FLT.GearValue.WISH and FLT.IsOnWishlist(id) then tt:AddLine(FLT.GearValue.WISH .. L["Wishlist"], 1, 0.82, 0.25) end
  if QoL.IsLeftoverQuestItem(id) then tt:AddLine(L["Quest done - you can delete this"], 0.62, 0.62, 0.62) end
  if QoL.Get("sellJunk") and junkList()[id] then tt:AddLine(string.format(L["On your junk list (%s to take it off)"], QoL.JunkKeyText()), 0.62, 0.62, 0.62) end
  if FLT.CraftList then FLT.CraftList.TooltipLine(tt, id) end -- only while something is planned
  if QoL.Get("recipeTip") then
    local r = recipeByItem(id)
    if r then
      local me = FLT.GetProfessionState and FLT.GetProfessionState(r.prof)
      if me and me.known and me.known[r.s] then tt:AddLine(L["You know this recipe"], 0.45, 1, 0.45) end
      local tw = twinksKnowing(r.prof, r.s)
      if #tw > 0 then tt:AddLine(L["Twinks:"] .. " " .. nameList(tw, 4), 0.75, 0.75, 1, true) end
      local g = FLT.GetGuildRecipeKnowers and FLT.GetGuildRecipeKnowers(r.prof, r.s)
      if g and #g > 0 then
        local names = {}
        for _, k in ipairs(g) do names[#names + 1] = short(k[1]) end
        tt:AddLine(L["Guild:"] .. " " .. nameList(names, 4), 0.45, 0.85, 0.45, true)
      end
    end
  end
end

-- "Target: name" in the tooltip of players (and NPCs) under the mouse
local function addTargetLine(tt)
  if not QoL.Get("unitTarget") or not tt or not tt.GetUnit then return end
  local _, unit = tt:GetUnit()
  unit = FLT.Str(unit)
  if not unit then return end
  -- 6.2.10 (Discord darkgameover / olgi 15.11.: tooltips of units in the world stayed 2 s and longer): the game refreshes
  -- the tooltip while it fades out after the mouse left the unit - our Show() below stopped the fade every time
  if UnitExists and not UnitExists("mouseover") then return end
  local tu = unit .. "target"
  if not (UnitExists and UnitExists(tu)) then return end
  local name = UnitName(tu)
  if not name or (issecretvalue and issecretvalue(name)) then return end
  local text
  if UnitIsUnit and UnitIsUnit(tu, "player") then
    text = "|cffff4040>> " .. L["You"] .. " <<|r"
  elseif UnitIsPlayer(tu) and not (FLT.IsSecret and FLT.IsSecret(UnitIsPlayer(tu))) then
    local _, cls = UnitClass(tu)
    cls = FLT.Str(cls)
    local c = cls and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[cls]
    text = c and string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, name) or name
  else
    text = name
  end
  tt:AddLine(L["Target:"] .. " " .. text, 1, 0.82, 0)
  tt:Show()
end

-- Short green stats (6.0.1, user 31.10.; the idea from EasyGreenStats, our own code and patterns): long "Equip:" lines
-- in item tooltips become short stats, e.g. "Equip: Improves your chance to hit by 1%." -> "+1% Hit". Lines we do not
-- know stay as they are. "Enchanted:" lines get the number in front. English game texts only (other clients: no match).
local SHORT = { -- { pattern, result } in this order; %1 %2 = captures (percent values may have decimals: "1.0%")
  { "^Increases healing done by up to (%d+) and damage done by up to (%d+) for all magical spells and effects%.$", "+%2 Spell Damage\n+%1 Spell Healing" },
  { "^Increases damage and healing done by magical spells and effects by up to (%d+)%.$", "+%1 Spell Damage and Healing" },
  { "^Increases healing done by spells and effects by up to (%d+)%.$", "+%1 Spell Healing" },
  { "^Increases healing done by magical spells and effects by up to (%d+)%.$", "+%1 Spell Healing" },
  { "^Increases damage done to (%a+) by magical spells and effects by up to (%d+)%.$", "+%2 Spell Damage vs %1" },
  { "^Increases damage done by (%a+) spells and effects by up to (%d+)%.$", "+%2 %1 Spell Damage" },
  { "^Improves your chance to get a critical strike with spells by ([%d%.]+)%%%.$", "+%1%% Spell Critical Strike" },
  { "^Improves your chance to get a critical strike by ([%d%.]+)%%%.$", "+%1%% Critical Strike" },
  { "^Improves your chance to hit with spells by ([%d%.]+)%%%.$", "+%1%% Spell Hit" },
  { "^Improves your chance to hit by ([%d%.]+)%%%.$", "+%1%% Hit" },
  { "^Improves your chance to hit with ranged weapons by ([%d%.]+)%%%.$", "+%1%% Ranged Hit" }, -- (6.9.0-beta1)
  { "^%+(%d+) ranged Attack Power%.$", "+%1 Ranged Attack Power" },
  { "^%+(%d+) Attack Power when fighting (%a+)%.$", "+%1 Attack Power vs %2" },
  { "^%+(%d+) Attack Power%.$", "+%1 Attack Power" },
  { "^Increases attack power by (%d+)%.$", "+%1 Attack Power" },
  { "^Restores (%d+) [Mm]ana per 5 sec%.$", "+%1 Mana per 5 sec" },
  { "^Restores (%d+) [Hh]ealth per 5 sec%.$", "+%1 Health per 5 sec" },
  { "^Increased Defense %+(%d+)%.$", "+%1 Defense" },
  { "^Increases your chance to dodge an attack by ([%d%.]+)%%%.$", "+%1%% Dodge" },
  { "^Increases your chance to parry an attack by ([%d%.]+)%%%.$", "+%1%% Parry" },
  { "^Increases your chance to block attacks with a shield by ([%d%.]+)%%%.$", "+%1%% Block" },
  { "^Increases the [Bb]lock [Vv]alue of your shield by (%d+)%.$", "+%1 Block Value" }, -- "Block Value" (Discord 11.11.)
  -- 6.2.5 (Discord vkinglouie 11.11.: lines left long), checked against all equip spells of the Forever client
  { "^Increases all threat generated by ([%d%.]+)%%%.$", "+%1%% Threat" },
  { "^Decreases all threat generated by ([%d%.]+)%%%.$", "-%1%% Threat" },
  { "^%+(%d+) Attack Power in Cat, Bear, and Dire Bear forms only%.$", "+%1 Feral Attack Power" },
  { "^Increases melee and ranged attack power by (%d+)%.$", "+%1 Attack Power" },
  { "^%+(%d+) (%a+)%.$", "+%1 %2" }, -- "+5 Spirit."
  { "^Decreases the magical resistances of your spell targets by (%d+)%.$", "+%1 Spell Penetration" },
  { "^Increases your attack speed by ([%d%.]+)%%%.$", "+%1%% Attack Speed" },
  { "^Increased ([%a%- ]+) %+(%d+)%.$", "+%2 %1" }, -- weapon skills ("Increased Daggers +3.")
}
-- the game client's language (6.2.0, user 07.11.: "keine short stats auf deutsch"): German patterns made from the German
-- item texts on Wowhead Forever (tools/locale/shortstats_fetch.py + shortstats_de.py); the short results stay German
-- in a German client (the tooltip around them is German). Other clients: no match, lines stay as they are.
SHORT.de = { -- (fields of SHORT: QoL.lua is at the 200 locals limit)
--SHORT_DE_BEGIN
    { "^Verbessert Eure Trefferchance um ([%d%.,]+)%%%.$", "+%1%% Trefferchance" },
    { "^Erhöht durch magische Zauber und Effekte verursachten Schaden und Heilung um bis zu (%d+)%.$", "+%1 Zauberschaden und Heilung" },
    { "^Erhöht durch sämtliche Zauber und magische Effekte verursachte Heilung um bis zu (%d+) und den verursachten Schaden um bis zu (%d+)%.$", "+%2 Zauberschaden\n+%1 Heilung" },
    { "^Verteidigung %+(%d+)%.$", "+%1 Verteidigung" },
    { "^Erhöht Eure kritische Trefferchance um ([%d%.,]+)%%%.$", "+%1%% kritische Treffer" },
    { "^%+(%d+) Angriffskraft%.$", "+%1 Angriffskraft" },
    { "^Erhöht den durch Feuerzauber und %-effekte verursachten Schaden um bis zu (%d+)%.$", "+%1 Feuerschaden" },
    { "^Erhöht den von Schattenzaubern und %-effekten verursachten Schaden um bis zu (%d+)%.$", "+%1 Schattenschaden" },
    { "^Erhöht den von Heiligzaubern und %-effekten verursachten Schaden um bis zu (%d+)%.$", "+%1 Heiligschaden" },
    { "^Erhöht den durch Naturzauber und %-effekte verursachten Schaden um bis zu (%d+)%.$", "+%1 Naturschaden" },
    { "^Erhöht den durch Frostzauber und %-effekte verursachten Schaden um bis zu (%d+)%.$", "+%1 Frostschaden" },
    { "^Erhöht den von Arkanzaubern und %-effekten verursachten Schaden um bis zu (%d+)%.$", "+%1 Arkanschaden" },
    { "^Erhöht die durch magische Zauber und Effekte verursachte Heilung um bis zu (%d+)%.$", "+%1 Heilung" },
    -- by hand (user's screenshot 07.11. and samples whose wording has a word in it, see tools/locale/shortstats_de.py)
    { "^Stellt alle 5 Sek%. (%d+) Mana wieder her%.$", "+%1 Mana alle 5 Sek." },
    { "^Erhöht den durch magische Zauber und magische Effekte verursachten Schaden gegen (.-) um bis zu (%d+)%.$", "+%2 Zauberschaden gg. %1" },
    { "^([^%d%+]-) %+(%d+)%.$", "+%2 %1" }, -- skills ("Kräuterkunde +2.", weapon skills)
--SHORT_DE_END
}
SHORT.equip, SHORT.ench, SHORT.list = "^Equip: ", "^Enchanted: ", SHORT
if GetLocale and GetLocale() == "deDE" then SHORT.equip, SHORT.list = "^Anlegen: ", SHORT.de end
local function shortStat(text)
  local body = text:match(SHORT.equip .. "(.+)$")
  if body then
    local list = SHORT.list
    for i = 1, #list do
      local out, n = body:gsub(list[i][1], list[i][2])
      if n > 0 then return (out:gsub("(%d)%.0%%", "%1%%")) end -- "+1.0% Hit" -> "+1% Hit"
    end
    return
  end
  body = text:match(SHORT.ench .. "(.+)$")
  if body and body:find(" %+%d") and not body:find("/%u+ %+%d") then -- (not "INT/FR +10/14")
    -- "Stamina +1 and Armor +8" -> "+1 Stamina and +8 Armor"
    -- each stat by itself, the separators stay (6.22.0-beta3, user 25.12.2026: "Healing Spells +16, Damage Spells +6" became
    -- "+6 Healing Spells +16, Damage Spells" - only " and " was known). \1 = an " and " between two stats, not one inside a name
    body = (body .. "\1"):gsub("( %+%d+%%?) and ", "%1\1"):gsub(" and %+", "\1+")
    body = body:gsub("(%a[^%+/,&\1]-) %+(%d+%%?)(%s?[/,&\1])", "+%2 %1%3")
    return "Enchanted: " .. body:sub(1, -2):gsub("\1", " and ")
  end
end
-- only the game's own item tooltips (6.2.14, Discord hedek1 23.11.: Dugi Guides' hidden stat-reading tooltip has lines without
-- a font - "SetText(): Font not set" and taint - and other addons read the original text there)
QoL.SHORT_TIPS = { GameTooltip = true, ItemRefTooltip = true, ShoppingTooltip1 = true, ShoppingTooltip2 = true,
  ItemRefShoppingTooltip1 = true, ItemRefShoppingTooltip2 = true, EmbeddedItemTooltip = true }
local function shortenTooltip(tt)
  if not QoL.Get("shortStats") or type(tt) ~= "table" or not tt.GetName or not tt.NumLines then return end
  local name = tt:GetName(); if not name or not QoL.SHORT_TIPS[name] then return end
  local changed
  for i = 2, tt:NumLines() do
    local line = _G[name .. "TextLeft" .. i]
    local text = line and line:GetText()
    -- a "secret" line (6.2.18, Discord marty_manhattan 25.11.: "attempt to index local 'text' (a secret string value)" with
    -- AllTheThings on bag items) stays as it is
    if text and not FLT.IsSecret(text) and (text:find(SHORT.equip) or text:find(SHORT.ench)) then
      local out = shortStat(text)
      if out then line:SetText(out); changed = true end
    end
  end
  if changed then tt:Show() end -- size the tooltip to the shorter lines
end
QoL.ShortStat = shortStat -- mock tests

-- quests you can take / turn in at the NPC (MapQuests.lua, 6.2.2)
local function addQuestLines(tt)
  if not QoL.Get("npcQuestTip") or not (FLT.MapQuests and FLT.MapQuests.AddUnitLines) or not tt.GetUnit then return end
  local _, unit = tt:GetUnit()
  FLT.MapQuests.AddUnitLines(tt, FLT.Str(unit))
end
-- Tooltip at the mouse (6.2.7-beta15, user 13.11.: "eine option damit der tool tip an der maus geankert werden kann ...
-- top mit jeweils left center right und das gleiche mit bottom ... in dungeon, raids nicht aktiv und auf pvp schlachtfeldern,
-- das aber getrennt"). Only tooltips that use the game's default place (GameTooltip_SetDefaultAnchor: units in the world,
-- action buttons, ...); "Top left" = above the mouse, to its left. Follows the mouse only while such a tooltip is shown.
do -- own block: this file is at Lua's limit of 200 top-level locals
QoL.TIP_ANCHORS = {
  { key = "TOPLEFT", label = N"Top left" }, { key = "TOP", label = N"Top center" }, { key = "TOPRIGHT", label = N"Top right" },
  { key = "BOTTOMLEFT", label = N"Bottom left" }, { key = "BOTTOM", label = N"Bottom center" }, { key = "BOTTOMRIGHT", label = N"Bottom right" },
}
local TIP_POINT = { -- tooltip corner at the cursor, offset (the bottom ones keep clear of the mouse pointer)
  TOPLEFT = { "BOTTOMRIGHT", -4, 6 }, TOP = { "BOTTOM", 0, 8 }, TOPRIGHT = { "BOTTOMLEFT", 4, 6 },
  BOTTOMLEFT = { "TOPRIGHT", -4, -20 }, BOTTOM = { "TOP", 0, -24 }, BOTTOMRIGHT = { "TOPLEFT", 18, -20 },
}
local function tipMouseOff()
  if not QoL.Get("tipMouse") then return true end
  -- 6.8.0-beta4 (user 02.12.: "not in combat"): in combat at the usual place
  if QoL.Get("tipMouseNoCombat") and InCombatLockdown and InCombatLockdown() then return true end
  local inside, kind -- not "a, b = f and f()": the "and" keeps one value (kind was always nil, 6.2.12)
  if IsInInstance then inside, kind = IsInInstance() end
  if not inside then return false end
  if (kind == "party" or kind == "raid" or kind == "scenario") and QoL.Get("tipMouseNoDungeon") then return true end
  if (kind == "pvp" or kind == "arena") and QoL.Get("tipMouseNoPvP") then return true end
  return false
end
QoL._tipMouseOff = tipMouseOff -- tests
local function tipAtMouse(tt)
  local p = TIP_POINT[QoL.Get("tipMousePos") or "BOTTOMRIGHT"] or TIP_POINT.BOTTOMRIGHT
  local x, y = GetCursorPosition()
  local sc = UIParent:GetEffectiveScale()
  tt:ClearAllPoints(); tt:SetPoint(p[1], UIParent, "BOTTOMLEFT", x / sc + p[2], y / sc + p[3])
end
function QoL.SetupTipMouse()
  if not (hooksecurefunc and GameTooltip and GameTooltip.HookScript and GetCursorPosition) then return end
  hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tt, parent)
    tt._ofaMouse = nil
    if tt ~= GameTooltip or tipMouseOff() then return end
    tt:SetOwner(parent or UIParent, "ANCHOR_NONE"); tt._ofaMouse = true; tipAtMouse(tt)
  end)
  GameTooltip:HookScript("OnUpdate", function(tt) if tt._ofaMouse then tipAtMouse(tt) end end)
  GameTooltip:HookScript("OnHide", function(tt) tt._ofaMouse = nil end)
  -- 6.8.0-beta4 (user 02.12.: "dont fade ... das stoert wenn man den tooltip an der maus hat"): a tooltip at the mouse goes
  -- at once when the mouse leaves its unit instead of fading out where the mouse no longer is
  if GameTooltip.FadeOut then
    hooksecurefunc(GameTooltip, "FadeOut", function(tt) if tt._ofaMouse and QoL.Get("tipMouseNoFade") then tt:Hide() end end)
  end
end
end

-- Gear Score of other players in their tooltip (GearScore.lua, 6.20.0-beta2)
function QoL.GearScoreTip(tt) if FLT.GearScore and FLT.GearScore.UnitTip then FLT.GearScore.UnitTip(tt) end end
local function setupTooltips()
  pcall(QoL.SetupTipMouse)
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt)
      if tt == GameTooltip then pcall(addTargetLine, tt); pcall(addQuestLines, tt); pcall(QoL.GearScoreTip, tt); if FLT.PetTeachTip then pcall(FLT.PetTeachTip, tt) end end
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tt) pcall(addTargetLine, tt); pcall(addQuestLines, tt); pcall(QoL.GearScoreTip, tt); if FLT.PetTeachTip then pcall(FLT.PetTeachTip, tt) end end)
  end
  local function handler(tt)
    if not (QoL.Get("bossDrops") or QoL.Get("recipeTip") or QoL.Get("gearValue") or QoL.Get("deValue") or QoL.Get("bisTip") or QoL.Get("deMats") or QoL.Get("tipItemLevel") or QoL.Get("tipSet")) then return end
    if not tt or not tt.GetItem then return end
    local _, link = tt:GetItem()
    addItemLines(tt, link)
  end
  -- the blue appearance lines in item tooltips (6.0.2, user 01.11.: switch hideAppearance): left out while the tooltip
  -- is built (a line pre-call that returns true skips the line), matched with the client's own strings (any language)
  local function appearanceLine(t)
    return type(t) == "string" and not FLT.IsSecret(t) and (t == TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN
      or t == TRANSMOGRIFY_TOOLTIP_ITEM_UNKNOWN_APPEARANCE_KNOWN)
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddLinePreCall and TooltipDataProcessor.AllTypes then
    TooltipDataProcessor.AddLinePreCall(TooltipDataProcessor.AllTypes, function(_, line)
      if line and QoL.Get("hideAppearance") and appearanceLine(line.leftText) then return true end
    end)
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
      if tt == GameTooltip or tt == ItemRefTooltip then handler(tt) end
      shortenTooltip(tt) -- every item tooltip, also the comparison ones
    end)
  else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
      if tt and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipSetItem", handler) end
    end
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do
      if type(tt) == "table" and tt.HookScript then pcall(tt.HookScript, tt, "OnTooltipSetItem", shortenTooltip) end
    end
  end
end

-- used by the other parts
P.addItemLines, P.setupTooltips = addItemLines, setupTooltips
