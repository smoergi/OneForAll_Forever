-- Reals.lua
-- Tarnished Undermine Real (item 226404; 6.11.0, user 06.12.2026 "wir machen 1-3 so wie du vorgeschlagen hast" - Discord: zerotokraken's
-- bug report, "Daily Tarnished reals tracker" by hamburgaler., "Bigger armory section" by proknah): the token dungeon bosses give once
-- a day each, spent at Pix Xizzix in Booty Bay.
--   1. his rewards as a source in the Armory (a vendor entry in the Reputation list, FLT.ARMORY_REPUTATION, and so in the Gear
--      Planner's lists) - R.Faction()
--   2. which boss gave its Real today (per character) and which bosses give one at all (learned, per account) - R.Gives / R.Got
--   3. how many you have and what a reward costs (R.Count / R.Cost) for the info bar element and the planner's rows
-- Nothing is fixed about WHICH bosses give how many (the guides disagree: from boss level 52 or 55, 1 each or 3 from end bosses):
-- the game is read. A boss counts as "gives one" once a Real was looted from it; before that a plain guess marks it "probably"
-- (level 55+, no rare, no raid). Prices: a list price from a players' guide (Data/RealRewards.lua) until the merchant showed his.
-- Lean: no ticker, no OnUpdate; BAG_UPDATE_DELAYED only counts one item, LOOT_READY looks at the open loot window once.
local _, FLT = ...
local R = {}
FLT.Reals = R

local ITEM, VENDOR = 226404, 227853
-- 6.18.0-beta1 (Discord puppertini 16.12.2026 [d:1582627461513093150]: "always shows 0 ... Reals are currency ID 3469, not item ID
-- 226404"): in WoW Forever the Real is a CURRENCY (client CurrencyTypes 3469 "Tarnished Undermine Real"); the item is still counted too
local CURRENCY = 3469
R.ITEM, R.VENDOR, R.CURRENCY = ITEM, VENDOR, CURRENCY
-- a loot / cost link that is a Real (the currency or the old item)
local function isReal(link)
  return type(link) == "string" and (link:find("currency:" .. CURRENCY, 1, true) ~= nil or link:find("item:" .. ITEM .. ":", 1, true) ~= nil)
end

local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function acc()
  if type(OneForAllDB) ~= "table" then return nil end
  local d = OneForAllDB.reals
  if type(d) ~= "table" then d = {}; OneForAllDB.reals = d end
  d.bosses = type(d.bosses) == "table" and d.bosses or {} -- [npcID] = Reals it gave (0 = looted without one)
  d.costs = type(d.costs) == "table" and d.costs or {}    -- [itemID] = price in Reals, read at the merchant
  return d
end
-- today's loot of this character; cleared at the daily reset
local function day()
  if type(OneForAllCharDB) ~= "table" then return nil end
  local d = OneForAllCharDB.reals
  if type(d) ~= "table" then d = { got = {}, total = 0 }; OneForAllCharDB.reals = d end
  d.got = type(d.got) == "table" and d.got or {}
  local now = (GetServerTime and GetServerTime()) or (time and time()) or 0
  local left = GetQuestResetTime and GetQuestResetTime()
  if type(left) == "number" and left > 0 and left <= 86400 then -- (the client does not know the reset yet right after login)
    if d.reset and now >= d.reset then wipe(d.got); d.total = 0 end
    -- (the reset time moves a few seconds from call to call: only set anew when it is clearly another day)
    if not d.reset or now >= d.reset or math.abs((now + left) - d.reset) > 600 then d.reset = now + left end
  end
  return d
end

local listeners = {}
function R.On(fn) listeners[#listeners + 1] = fn end
local function changed() for i = 1, #listeners do FLT.SafeCall("Reals", listeners[i]) end end

-- how many Reals the character has (bags and bank)
function R.Count()
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = f and plain(f(ITEM, true))
  n = type(n) == "number" and n or 0
  local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(CURRENCY)
  local q = type(info) == "table" and plain(info.quantity)
  if type(q) == "number" then n = n + q end
  return n
end
function R.Today() local d = day(); return d and d.total or 0 end
-- what a reward costs -> price, read (true: read at the merchant; false: the list price of Data/RealRewards.lua, a players' guide -
-- user 06.12.2026 "ja und lernen": prefilled, and what the merchant shows wins); nil = not known
local listPrice
function R.Cost(itemID)
  local a = acc()
  local c = a and a.costs[itemID]
  if c then return c, true end
  if not listPrice then
    listPrice = {}
    for _, it in ipairs(FLT.REAL_REWARDS or {}) do if it[5] then listPrice[it[1]] = it[5] end end
  end
  c = listPrice[itemID]
  if c then return c, false end
end

-- does this boss give a Real? -> count, sure (true: looted from it before; false: only a guess)
function R.Gives(d, b)
  if type(b) ~= "table" then return nil end
  local a = acc()
  local k = a and b.npcID and a.bosses[b.npcID]
  if k then
    if k > 0 then return k, true end
    return nil
  end
  if not d or d.raid or b.rare or b.optional then return nil end
  local lv = FLT.GetBossLevel and tonumber((FLT:GetBossLevel(b)))
  if lv and lv >= 55 then return 1, false end
  return nil
end
-- what this boss gave today (nil: nothing yet)
function R.Got(b)
  local d = day()
  local n = d and type(b) == "table" and b.npcID and d.got[b.npcID]
  return n and n > 0 and n or nil
end
-- a dungeon's bosses: how many give a Real, how many of them gave theirs today
function R.Dungeon(d)
  local give, got = 0, 0
  for _, b in ipairs(d and d.bosses or {}) do
    if R.Gives(d, b) then
      give = give + 1
      if R.Got(b) then got = got + 1 end
    end
  end
  return give, got
end

-- Which boss a new Real came from: the loot window's source when the game shows it (inside dungeons most GUIDs are hidden), else
-- the boss killed last in the running dungeon run that has not given one today. Several Reals within a few seconds are one boss.
local pending, pendingAt, lastNpc, lastAt = nil, 0, nil, 0
local bossByNpc
local function bossOf(npc)
  if not bossByNpc then
    bossByNpc = {}
    for _, d in ipairs(FLT.DUNGEONS or {}) do
      for _, b in ipairs(d.bosses or {}) do if type(b) == "table" and b.npcID then bossByNpc[b.npcID] = b end end
    end
  end
  return bossByNpc[npc]
end
local function lastKilled(got)
  local RT = FLT.RunTracker
  local c, d = RT and RT.Current and RT.Current(), RT and RT.active
  if not (c and d and type(c.kills) == "table") then return nil end
  local best, bestT
  for _, b in ipairs(d.bosses or {}) do
    local t = type(b) == "table" and b.npcID and c.kills[b.name]
    if t and not got[b.npcID] and (not bestT or t > bestT) then best, bestT = b.npcID, t end
  end
  -- (only a kill of the last five minutes: a Real from a satchel or a quest hours later is nobody's)
  if best and RT.Duration and (RT.Duration(c) - bestT) <= 300 then return best end
  return nil
end
local function gained(n)
  local d, a = day(), acc()
  if not (d and a) then return end
  local t = GetTime and GetTime() or 0
  local npc
  if lastNpc and t - lastAt <= 5 then npc = lastNpc
  elseif pending and t - pendingAt <= 20 then npc = pending
  else npc = lastKilled(d.got) end
  d.total = (d.total or 0) + n
  if npc then
    d.got[npc] = (d.got[npc] or 0) + n
    if d.got[npc] > (a.bosses[npc] or 0) then a.bosses[npc] = d.got[npc] end
    lastNpc, lastAt = npc, t
  end
  pending = nil
  changed()
end

local have -- the count we last saw (nil until the first look: what is there at login is no gain)
local function count()
  local n = R.Count()
  if have and n > have then gained(n - have) end
  local was = have
  have = n
  if was and n < was then changed() end -- (spent: the info bar and the planner's rows follow)
end
-- the loot window: a Real in it names its corpse; a boss's corpse without one (and none from it today) gives none
local function lootReady()
  local nItems = GetNumLootItems and GetNumLootItems() or 0
  local sawReal, sources = false, nil
  for slot = 1, nItems do
    local link = GetLootSlotLink and plain(GetLootSlotLink(slot))
    local guid = GetLootSourceInfo and plain((GetLootSourceInfo(slot)))
    local npc = type(guid) == "string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
    if isReal(link) then
      sawReal = true
      if npc then pending, pendingAt = npc, GetTime and GetTime() or 0 end
    elseif npc then
      sources = sources or {}; sources[npc] = true
    end
  end
  if sawReal or not sources then return end
  if (UnitLevel and UnitLevel("player") or 0) < 60 then return end -- (a low character may get none for another reason)
  local d, a = day(), acc()
  if not (d and a) then return end
  for npc in pairs(sources) do
    if bossOf(npc) and a.bosses[npc] == nil and not d.got[npc] then a.bosses[npc] = 0; changed() end
  end
end
-- Pix Xizzix's window: what his goods cost in Reals
local function merchant()
  local a = acc()
  if not (a and GetMerchantNumItems and GetMerchantItemCostInfo and GetMerchantItemCostItem) then return end
  local new = false
  for i = 1, GetMerchantNumItems() or 0 do
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    for k = 1, id and (GetMerchantItemCostInfo(i) or 0) or 0 do
      local _, value, costLink = GetMerchantItemCostItem(i, k)
      if isReal(costLink) and type(value) == "number" and value > 0 then
        if a.costs[id] ~= value then a.costs[id] = value; new = true end
      end
    end
  end
  if new then
    R.faction = nil -- (the vendor entry carries the prices: built anew; the planner's rows ask R.Cost themselves)
    changed()
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("BAG_UPDATE_DELAYED"); ev:RegisterEvent("LOOT_READY"); ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("CURRENCY_DISPLAY_UPDATE") -- (the Real is a currency in WoW Forever; rare, no debounce needed)
ev:SetScript("OnEvent", function(_, e)
  if e == "LOOT_READY" then FLT.SafeCall("Reals", lootReady)
  elseif e == "MERCHANT_SHOW" then FLT.SafeCall("Reals", merchant)
  else FLT.SafeCall("Reals", count) end
end)
R._count, R._lootReady, R._merchant, R._day = count, lootReady, merchant, day -- tests

-- His rewards as one entry of the Armory's Reputation list (the same shape as a faction of Data/Armory.lua, with reals = true and
-- the price in the place of the standing): { id, name, slot, quality, icon, price (0 = not known yet), kind, { vendor } }
local SLOT = { INVTYPE_WAIST = "Waist", INVTYPE_CLOAK = "Back", INVTYPE_FINGER = "Finger", INVTYPE_TRINKET = "Trinket", INVTYPE_RELIC = "Relic",
  INVTYPE_HEAD = "Head", INVTYPE_NECK = "Neck", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
  INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet" }
function R.Faction()
  if R.faction then return R.faction end
  local a = acc()
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  local f = { id = "reals", reals = true, n = "Undermine Trader", st = 1,
    v = { { VENDOR, "Pix Xizzix", 1434, 28.5, 75.9, "Stranglethorn Vale" } }, i = {} }
  for _, it in ipairs(FLT.REAL_REWARDS or {}) do
    local id, name, kind = it[1], it[2], it[3]
    local loc, icon
    if instant then loc, icon = select(4, instant(id)) end -- (not "instant and instant(id)": that keeps one value only)
    f.i[#f.i + 1] = { id, name, loc and SLOT[loc] or nil, it[4] or 3, icon, (R.Cost(id)) or 0, kind, { VENDOR } }
  end
  R.faction = f
  return f
end
