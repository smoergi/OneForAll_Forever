local _, FLT = ...
-- Quality of Life, Vendors: Loot and vendors: quick loot, repair, junk (list, click in the bags, coin on the icons).
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local on, msg, paused, money, NUM_BAGS, numSlots = P.on, P.msg, P.paused, P.money, P.NUM_BAGS, P.numSlots
local itemInfo, sellPrice, useItem = P.itemInfo, P.sellPrice, P.useItem

-- ---------------------------------------------------------------------------
-- Loot, repair, junk
-- ---------------------------------------------------------------------------
-- Auto loot is the game's own setting (shown as a switch, see QoL.CVARS).
-- Quicker loot takes everything at once instead of item by item whenever the
-- game auto loots; holding the Auto Loot key (Shift) gives the loot window.
local function quickLoot()
  if not QoL.Get("quickLoot") or not GetNumLootItems or not LootSlot then return end
  local auto = GetCVarBool and GetCVarBool("autoLootDefault") and true or false
  -- 6.2.13-beta2 (Discord slips9497 20.11.: "quick loot stopped working ... basically its using the old auto loot"): with the
  -- Auto Loot key set to "None" the game answers IsModifiedClick("AUTOLOOTTOGGLE") with true all the time - then no key
  -- counts as held (guessed cause)
  local mod = GetModifiedClick and GetModifiedClick("AUTOLOOTTOGGLE")
  local key = mod ~= "NONE" and IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") and true or false
  if auto == key then return end
  -- once per loot window (6.2.13-beta23, Discord emzime 21.11. with log and patch): with full bags every LootSlot fails
  -- ("Inventory is full") and the server sends the loot again (LOOT_OPENED without LOOT_CLOSED) - asking for every slot again
  -- made a loop at network speed (game frozen, disconnect). QoL._quickLootAt: cleared on LOOT_CLOSED; after 10 s it may try
  -- once more (in case a LOOT_CLOSED was missed). A field, not a local: this file is at Lua's limit of 200 locals.
  if QoL._quickLootAt and GetTime() - QoL._quickLootAt < 10 then return end
  local n = GetNumLootItems() or 0
  if n == 0 then return end -- not known yet (LOOT_READY): LOOT_OPENED does it
  QoL._quickLootAt = GetTime()
  for i = n, 1, -1 do pcall(LootSlot, i) end
end

local function autoRepair()
  if not QoL.Get("autoRepair") or paused() then return end
  if not (CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost and RepairAllItems) then return end
  local cost, can = GetRepairAllCost()
  if not can or not cost or cost <= 0 then return end
  if GetMoney and GetMoney() >= cost then
    RepairAllItems()
    msg(string.format(L["Repaired for %s."], money(cost)))
  else
    msg(string.format(L["Not enough money to repair (%s)."], money(cost)))
  end
end

-- own junk list (5.7.3, GitHub #22, user 27.10.): item IDs per character (OneForAllCharDB.junkList), sold by
-- "Sell junk" like grey items. The junk click (default Alt + right-click) on an item in the bags puts it on the list or off.
local function junkList()
  if type(OneForAllCharDB) ~= "table" then return {} end
  OneForAllCharDB.junkList = OneForAllCharDB.junkList or {}
  return OneForAllCharDB.junkList
end
-- Restock at merchants (6.5.0, Discord .sacco / joncold: "set a target quantity per character ... buys only what's missing",
-- "auto buy arrows/ammo"): this character's list { [item ID] = how many to keep }; at a merchant that sells one of them for
-- money, the missing amount is bought (never more than you can pay). Fields, not locals: this file is at the locals limit.
-- how many of an item are in the bags: the Forever client has only C_Item.GetItemCount (beta15, user 29.11.: "Restocked: 0 of 20x
-- Sweet Nectar" - GetItemCount is missing, every count was 0, so Restock always bought the full amount and never saw what came)
function QoL.Count(id, bank)
  local f = GetItemCount or (C_Item and C_Item.GetItemCount)
  return f and tonumber(f(id, bank)) or 0
end
function QoL.RestockList()
  if type(OneForAllCharDB) ~= "table" then return {} end
  OneForAllCharDB.restock = OneForAllCharDB.restock or {}
  return OneForAllCharDB.restock
end
function QoL.GetRestockItems()
  local out = {}
  for id in pairs(QoL.RestockList()) do if tonumber(id) then out[#out + 1] = tonumber(id) end end
  table.sort(out)
  return out
end
-- the amount to keep = what you carry now; changed in the list (an item on the cursor is not counted by GetItemCount in
-- every client - beta5, user 29.11.: Sharp Arrow x1 with 200 in the bags - so the bags are counted as well, the higher wins)
function QoL.AddRestock(id)
  id = tonumber(id); if not id then return end
  local have = QoL.Count(id)
  local n = 0
  for bag = 0, NUM_BAGS do
    for slot = 1, numSlots(bag) do
      local link, count = itemInfo(bag, slot)
      if link and tonumber(link:match("item:(%d+)")) == id then n = n + (count or 1) end
    end
  end
  local list = QoL.RestockList()
  if not list[id] then list[id] = math.max(1, have, n) end
end
function QoL.RemoveRestock(id) QoL.RestockList()[id] = nil end
function QoL.ClearRestock() if type(OneForAllCharDB) == "table" then OneForAllCharDB.restock = {} end end
-- one merchant item: name, price, items per purchase, stock left (-1 = any), purchasable, extended cost. The modern client
-- has C_MerchantFrame.GetItemInfo (a table) and no GetMerchantItemInfo (beta7, user 29.11.: 2000 Sharp Arrows wanted, 1800
-- carried - nothing bought: Restock stopped at the missing GetMerchantItemInfo; CraftList.lua merchantInfo knew it)
function QoL.MerchantInfo(i)
  local CM = type(C_MerchantFrame) == "table" and C_MerchantFrame
  if CM and CM.GetItemInfo then
    local ok, t = pcall(CM.GetItemInfo, i)
    if ok and type(t) == "table" then return t.name, t.price, t.stackCount, t.numAvailable, t.isPurchasable, t.hasExtendedCost end
  end
  if GetMerchantItemInfo then
    local name, _, price, per, left, purchasable, _, extended = GetMerchantItemInfo(i)
    return name, price, per, left, purchasable, extended
  end
end
function QoL.MerchantNum()
  return (GetMerchantNumItems and GetMerchantNumItems()) or (type(C_MerchantFrame) == "table" and C_MerchantFrame.GetNumItems and C_MerchantFrame.GetNumItems()) or 0
end
function QoL.MerchantItemID(i)
  local id = GetMerchantItemID and GetMerchantItemID(i)
  if not id and GetMerchantItemLink then local l = FLT.Str((GetMerchantItemLink(i))); id = l and tonumber(l:match("item:(%d+)")) end
  return id
end
-- buys "items" of an item at merchant slot i, then done(got). How the Forever client counts BuyMerchantItem's quantity was not clear
-- (beta12: 2 x 200 gave 2000 arrows, beta13: 1 gave 1 and the next calls nothing); Restock Buddy (All Rights Reserved, only read
-- for how the game behaves, user 29.11.) asks for the ITEM count in ONE call per batch, at most GetMerchantItemMaxStack(i), and
-- waits for the bags before the next batch. So: one call, then the bags are watched until the count stands still; the next batch
-- only for what is still missing (at most 10). More than asked: stop at once. The old client (no C_MerchantFrame) counts purchases.
function QoL.BuyItems(i, id, items, per, done, batch)
  done = done or function() end
  local buy = BuyMerchantItem or (type(C_MerchantFrame) == "table" and C_MerchantFrame.BuyItem) or nil
  if not buy or not id or (items or 0) <= 0 then done(0); return end
  per = math.max(1, per or 1)
  local cap = tonumber(GetMerchantItemMaxStack and GetMerchantItemMaxStack(i))
  if not (type(C_MerchantFrame) == "table" and C_MerchantFrame.GetItemInfo) then
    local purchases, max = math.ceil(items / per), cap or 20
    if per == 1 then
      local left = purchases
      while left > 0 do local n = math.min(left, math.max(1, max)); buy(i, n); left = left - n end
    else for _ = 1, purchases do buy(i, 1) end end
    done(items); return
  end
  -- 6.8.0-beta8 (user 02.12. 23:13: "1 of 801x" - a bundle came as 1 + 199 with the 199 late, the next bundle went wrong): what was
  -- ORDERED is counted, not only what is in the bags yet. A new bundle is bought only when everything ordered has arrived; parts still
  -- on their way are waited for (the count standing still for 2 s, twice); what never comes counts as refused and is ordered again
  -- (at most twice in a row without anything arriving). More than ordered arriving (a merchant counting in bundles, beta12: 2 x 200 gave
  -- 2000) counts as ordered, so it never buys past what is missing. At most 10 bundles.
  local start = QoL.Count(id)
  local ordered, n, fails, waited, atBuy = 0, 0, 0, false, -1
  local function got() return QoL.Count(id) - start end
  local step
  local function wait(target, cb)
    if got() >= target or not (C_Timer and C_Timer.NewTicker) then cb(); return end
    local last, still = got(), 0
    C_Timer.NewTicker(0.2, function(t)
      local g = got()
      if g ~= last then last, still = g, 0 else still = still + 1 end
      if g >= target or still >= 10 or not QoL._merchantOpen then t:Cancel(); cb() end
    end, 40)
  end
  step = function()
    local g = got()
    if g > ordered then ordered = g end
    if g >= items or not QoL._merchantOpen then done(g); return end
    if ordered > g then -- parts still on their way
      if not waited then waited = true; wait(ordered, step); return end
      waited = false
      if g == atBuy then fails = fails + 1 else fails = 0 end
      ordered = g -- did not come: refused
      if fails > 2 then done(g); return end
    end
    atBuy = g
    if n >= 10 then done(g); return end
    n = n + 1
    local qty = items - ordered
    if cap and cap > 0 then qty = math.min(qty, cap) end
    buy(i, qty)
    ordered = ordered + qty
    waited = false
    wait(ordered, step)
  end
  step()
end
function QoL.Restock(retry)
  local buy = BuyMerchantItem or (type(C_MerchantFrame) == "table" and C_MerchantFrame.BuyItem) or nil
  if not QoL.Get("restock") or not buy then return end
  -- (runs after Sell junk: closed in between? Not MerchantFrame:IsShown() - at MERCHANT_SHOW the game's window is not shown yet,
  -- beta13, user 29.11.: "jetzt kauft er gar keine pfeile mehr")
  if not QoL._merchantOpen then return end
  if IsShiftKeyDown and IsShiftKeyDown() then return end -- Shift at the merchant skips, as for Sell junk
  local list = QoL.RestockList()
  if not next(list) then return end
  local num = QoL.MerchantNum()
  if num == 0 then -- the merchant's goods may come a moment after MERCHANT_SHOW: one more look
    if not retry and C_Timer and C_Timer.After then C_Timer.After(0.5, function() if QoL._merchantOpen then pcall(QoL.Restock, true) end end) end
    return
  end
  -- the same item can exist under two item IDs (beta15, user 29.11.: 20 Sweet Nectar wanted, 17 carried, 20 bought - the merchant's
  -- nectar is another ID than the one in the bags, they did not even stack): the list and the bags are matched by name as well
  local byName, inBags = {}, {}
  local nameOf = (C_Item and C_Item.GetItemNameByID) or function(x) return GetItemInfo and (GetItemInfo(x)) end
  for lid, n in pairs(list) do local nm = nameOf(lid); if nm then byName[nm] = n end end
  for bag = 0, NUM_BAGS do
    for slot = 1, numSlots(bag) do
      local link, count = itemInfo(bag, slot)
      local nm = link and link:match("%[(.-)%]")
      if nm then inBags[nm] = (inBags[nm] or 0) + (count or 1) end
    end
  end
  local cash = GetMoney and GetMoney() or 0
  local queue, done = {}, {}
  if type(OneForAllDB) == "table" then OneForAllDB.merchantUnit = nil end -- (beta13's measured units: no longer used)
  for i = 1, num do
    local id = QoL.MerchantItemID(i)
    local name, price, per, avail, purchasable, extended
    local want = id and list[id]
    if id and not want then name = QoL.MerchantInfo(i); want = name and byName[name] end
    if want then
      name, price, per, avail, purchasable, extended = QoL.MerchantInfo(i)
      local have = math.max(QoL.Count(id), name and inBags[name] or 0)
      local need = want - have
      per = math.max(1, tonumber(per) or 1)
      if need > 0 and not extended and purchasable ~= false and tonumber(price) and price > 0 then
        local each = price / per -- copper per item
        local items = math.min(need, math.floor(cash / each))
        if tonumber(avail) and avail >= 0 then items = math.min(items, avail * per) end
        if items > 0 then
          cash = cash - items * each
          queue[#queue + 1] = { i = i, id = id, items = items, per = per, name = name or "?", each = each }
        end
      end
    end
  end
  -- one item after the other (the first purchase of an item waits for its unit)
  local k = 0
  local function nextOne()
    k = k + 1
    local e = queue[k]
    if e then
      QoL.BuyItems(e.i, e.id, e.items, e.per, function(got)
        got = got or 0
        -- what arrived; "x of y" when the merchant gave another amount than asked (so a player can tell us)
        local n = got == e.items and tostring(got) or string.format(L["%d of %d"], got, e.items)
        done[#done + 1] = string.format("%sx %s (%s)", n, e.name, money(math.min(got, e.items) * e.each))
        nextOne()
      end)
    elseif #done > 0 then msg(L["Restocked:"] .. " " .. table.concat(done, ", ")) end
  end
  nextOne()
end
function QoL.IsJunk(id) return id and junkList()[id] and true or false end
function QoL.GetJunkItems()
  local out = {}
  for id in pairs(junkList()) do if tonumber(id) then out[#out + 1] = tonumber(id) end end
  table.sort(out)
  return out
end
-- the junk coin on bag items (user 27.10.: like the game's coin on grey items). Baganator: a junk plugin (its coin,
-- grey-out and Vendor button), registered at login so Baganator always finds it (its settings dialog resets a junk
-- source it cannot find, user 27.10.: no coin on a new character); it answers like Baganator's own "Poor quality"
-- plus our list. Baganator > Junk detection picks it;
-- the game's bags: our own coin on the item buttons, painted when a bag frame updates.
local markBags -- forward
local bgnPlugin
local function bgnJunk(_, _, itemID, itemLink)
  if not itemID then return false end
  if QoL.Get("sellJunk") and junkList()[itemID] then return true end
  local _, _, q, _, _, _, _, _, _, _, price = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(itemLink or itemID)
  return q == 0 and (price or 0) > 0 -- like Baganator's own: grey items with a sell price
end
-- Baganator uses one junk source at a time, and other addons register their own (RestedXP takes it over when a guide
-- is picked, user 27.10.). Every source registered after OneForAll also marks the items of our list: the callback of
-- each new plugin is wrapped (Baganator's own "Poor quality" is not a plugin; ours answers for grey items itself).
do
  local api = type(Baganator) == "table" and type(Baganator.API) == "table" and Baganator.API
  local orig = api and api.RegisterJunkPlugin
  if type(orig) == "function" then
    api.RegisterJunkPlugin = function(label, id, callback)
      if id ~= "oneforall_junk" and id ~= "none" and type(callback) == "function" then
        local cb = callback
        callback = function(bagID, slotID, itemID, itemLink)
          if itemID and QoL.Get("sellJunk") and junkList()[itemID] then return true end
          return cb(bagID, slotID, itemID, itemLink)
        end
      end
      return orig(label, id, callback)
    end
  end
end
local function junkChanged()
  local api = type(Baganator) == "table" and type(Baganator.API) == "table" and Baganator.API
  if api and api.RegisterJunkPlugin and not bgnPlugin then
    bgnPlugin = pcall(api.RegisterJunkPlugin, L["OneForAll junk list"], "oneforall_junk", bgnJunk)
  end
  if bgnPlugin and api and api.RequestItemButtonsRefresh then pcall(api.RequestItemButtonsRefresh) end
  if markBags then markBags() end
end
QoL.JunkChanged = junkChanged
function QoL.RemoveJunk(id) junkList()[id] = nil; junkChanged() end
function QoL.ClearJunk() if type(OneForAllCharDB) == "table" then OneForAllCharDB.junkList = {} end; junkChanged() end
function QoL.ToggleJunk(link)
  local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
  if not id then return end
  local l = junkList()
  -- grey items are always junk (sold and marked anyway): no list entry, no misleading message (user 27.10.)
  local q = select(3, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link))
  if q == 0 then
    l[id] = nil
    msg(string.format(L["%s is a grey item - Sell junk always sells grey items, the junk list is for other items."], link))
    return junkChanged()
  end
  if l[id] then l[id] = nil; msg(string.format(L["%s is no longer on your junk list."], link))
  else l[id] = true; msg(string.format(L["%s is on your junk list now - Sell junk sells it at merchants."], link)) end
  junkChanged()
end

local sellTicker
-- after(): what comes next once the junk is sold (beta12, user 29.11.: "besser waere erst allen trash verkaufen und dann restocken" -
-- buying while the junk was sold one by one left junk behind)
local function sellJunk(after)
  local function nextStep() if after then local f = after; after = nil; pcall(f) end end
  if not QoL.Get("sellJunk") or paused() then nextStep(); return end
  if sellTicker then sellTicker:Cancel(); sellTicker = nil end
  local list, total = {}, 0
  -- 6.2.13 (Discord seekay1): the reagent bag too (bag 5 = NUM_TOTAL_EQUIPPED_BAG_SLOTS; the other bag loops stay 0-4)
  for bag = 0, math.max(NUM_BAGS, tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 0) do
    for slot = 1, numSlots(bag) do
      local link, count, quality, noValue, locked = itemInfo(bag, slot)
      local id = link and tonumber(link:match("item:(%d+)"))
      if link and (quality == 0 or junkList()[id]) and not noValue and not locked and not (QoL.GuardedSet and QoL.GuardedSet(link)) then
        local price = sellPrice(link)
        if price > 0 then list[#list + 1] = { bag, slot, link, price } end
      end
    end
  end
  if #list == 0 or not (C_Timer and C_Timer.NewTicker) then nextStep(); return end
  local i, sold, gold = 0, 0, 0
  local function stop()
    if sellTicker then sellTicker:Cancel(); sellTicker = nil end
    if sold > 0 then msg(sold == 1 and string.format(L["Sold 1 junk item for %s."], money(gold)) or string.format(L["Sold %d junk items for %s."], sold, money(gold))) end
    -- a moment later: the last sale must reach the bags first
    if after then if C_Timer.After then C_Timer.After(0.3, nextStep) else nextStep() end end
  end
  -- each slot is checked again right before it is sold (code review 03.11.): the same item, still junk, not
  -- locked, the option still on, the merchant still open, Shift not held - items moved in between are skipped
  sellTicker = C_Timer.NewTicker(0.15, function()
    i = i + 1
    if not (type(MerchantFrame) == "table" and MerchantFrame:IsShown()) or not QoL.Get("sellJunk") or paused() then stop(); return end
    local e = list[i]
    if e then
      local link, count, quality, noValue, locked = itemInfo(e[1], e[2])
      local id = link and tonumber(link:match("item:(%d+)"))
      if link == e[3] and (quality == 0 or junkList()[id]) and not noValue and not locked then
        useItem(e[1], e[2])
        sold = sold + 1; gold = gold + e[4] * (count or 1)
      end
    end
    if i >= #list then stop() end
  end, #list)
end

-- the junk click (default Alt + right-click, "Junk list key") on an item in the bags: on / off the junk list (only while
-- "Sell junk" is on). Bag buttons (and bag addons) pass modified clicks to HandleModifiedItemClick; a click with a modifier
-- does not use the item. The modifiers must match exactly (Ctrl + Alt + right-click is not Alt + right-click).
if type(HandleModifiedItemClick) == "function" then
  hooksecurefunc("HandleModifiedItemClick", function(link)
    if not QoL.Get("sellJunk") then return end
    local want = QoL.JUNK_KEYS[QoL.Get("junkKey")] or QoL.JUNK_KEYS["alt-right"]
    local function down(fn) return fn and fn() and true or false end
    if down(IsAltKeyDown) ~= (want.alt or false) or down(IsControlKeyDown) ~= (want.ctrl or false)
      or down(IsShiftKeyDown) ~= (want.shift or false) then return end
    if not (GetMouseButtonClicked and GetMouseButtonClicked() == want.b) then return end
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    local count = id and ((C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id))) or 0
    if (count or 0) > 0 then QoL.ToggleJunk(link) end -- items in your bags only
  end)
end

-- the game's bags: a coin in the corner of items on the junk list
do
  local getID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
  local coins = {} -- [button] = texture
  local function coin(b)
    local t = coins[b]
    if not t then
      t = b:CreateTexture(nil, "OVERLAY", nil, 2); t:SetSize(14, 14); t:SetPoint("TOPLEFT", 2, -2)
      if not (t.SetAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("bags-junkcoin") and t:SetAtlas("bags-junkcoin") ~= false)
      then t:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon") end
      coins[b] = t
    end
    return t
  end
  local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local function isJunk(id, list)
    if list[id] then return true end
    local _, _, q, _, _, _, _, _, _, _, price = getInfo(id)
    return q == 0 and (price or 0) > 0
  end
  local function paintButton(b, bag, on, list)
    local id = on and bag and getID(bag, b:GetID())
    if id and isJunk(id, list) then coin(b):Show() elseif coins[b] then coins[b]:Hide() end
  end
  -- the coin on grey items and items of the list, while "Sell junk" is on (the game's own coin only shows at a merchant)
  local function paint(frame)
    if type(frame) ~= "table" or not getID then return end
    local on = QoL.Get("sellJunk") and true or false
    if not on and not next(coins) then return end
    local list = junkList()
    if frame.EnumerateValidItems then -- newer bag frames (also the Combined Backpack)
      for _, b in frame:EnumerateValidItems() do
        paintButton(b, b.GetBagID and b:GetBagID() or (b:GetParent() and b:GetParent():GetID()), on, list)
      end
      return
    end
    local name = frame.GetName and frame:GetName()
    if not name then return end
    for i = 1, frame.size or 0 do
      local b = _G[name .. "Item" .. i]
      if type(b) == "table" then paintButton(b, frame:GetID(), on, list) end
    end
  end
  markBags = function()
    for i = 1, tonumber(NUM_CONTAINER_FRAMES) or 13 do
      local f = _G["ContainerFrame" .. i]
      if type(f) == "table" and f.IsShown and f:IsShown() then paint(f) end
    end
    if type(ContainerFrameCombinedBags) == "table" and ContainerFrameCombinedBags:IsShown() then paint(ContainerFrameCombinedBags) end
  end
  if type(ContainerFrame_Update) == "function" then hooksecurefunc("ContainerFrame_Update", paint) end
  -- newer clients: every bag frame (and the Combined Backpack) redraws its items in UpdateItems
  local function hookFrame(f) if type(f) == "table" and type(f.UpdateItems) == "function" then hooksecurefunc(f, "UpdateItems", paint) end end
  hookFrame(ContainerFrameCombinedBags)
  for i = 1, tonumber(NUM_CONTAINER_FRAMES) or 13 do hookFrame(_G["ContainerFrame" .. i]) end
end
on("sellJunk", junkChanged)

-- used by the other parts
P.quickLoot, P.autoRepair, P.junkList, P.junkChanged, P.sellJunk = quickLoot, autoRepair, junkList, junkChanged, sellJunk
