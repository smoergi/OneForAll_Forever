local _, FLT = ...
-- Quality of Life, BagsFull: Bags full helper, "Destroy first" / "Never" lists, leftover quest items.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local db, msg, money, NUM_BAGS, numSlots, itemInfo = P.db, P.msg, P.money, P.NUM_BAGS, P.numSlots, P.itemInfo
local sellPrice, QUALITY_RGB = P.sellPrice, P.QUALITY_RGB

-- ---------------------------------------------------------------------------
-- Bags full helper: when loot does not fit, suggest the cheapest item in the
-- bags (sell value x stack) and destroy it + loot with one click.
-- ---------------------------------------------------------------------------
local bookItems
local function isBookItem(id)
  if not bookItems then
    bookItems = {}
    for _, b in ipairs(FLT.BOOKS or {}) do if b.itemId then bookItems[b.itemId] = true end end
  end
  return bookItems[id]
end
-- profession tools are never suggested
local TOOLS = {
  [6218]=true, [6339]=true, [11130]=true, [11145]=true, [16207]=true, -- runed enchanting rods
  [6217]=true, [6338]=true, [11128]=true, [11144]=true, [16206]=true, -- plain rods
  [2901]=true, [7005]=true, [5956]=true, [6219]=true, [9149]=true, [10498]=true, -- pick, knife, hammer, spanner, stone, micro-adjustor
  [6256]=true, [6365]=true, [6366]=true, [6367]=true, [12225]=true, [19022]=true, [19970]=true, -- fishing poles
  [5060]=true, [6948]=true, -- Thieves' Tools, Hearthstone
}
local function isTool(id, link)
  if TOOLS[id] then return true end
  -- every tool a recipe needs and every campsite station item (6.19.0-beta2, Discord v.rashkovsky 18.12.2026: the Keen Skinning Knife,
  -- a weapon that is also a skinning tool, was suggested): Data/ProfessionTools.lua TOOL_ITEMS / STATION_ITEM
  if FLT.SkillUp and FLT.SkillUp.IsToolItem and id and FLT.SkillUp.IsToolItem(id) then return true end
  -- any other fishing pole (weapon class 2, subclass 20) in every language (6.2.0: before by the English name)
  local classID, subID
  pcall(function()
    local get = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if get then classID, subID = select(6, get(id or link)) end
  end)
  return classID == 2 and subID == 20
end

QoL._isTool = isTool -- (tests)
local function neverList()
  local d = db(); if not d then return {} end
  d.bagsNever = d.bagsNever or {}
  return d.bagsNever
end
-- the "never suggest" list for the settings: sorted item IDs, remove one, clear all
function QoL.GetNeverItems()
  local out = {}
  for id in pairs(neverList()) do if tonumber(id) then out[#out + 1] = tonumber(id) end end
  table.sort(out)
  return out
end
function QoL.RemoveNever(id)
  neverList()[id] = nil
end
function QoL.ClearNever()
  local d = db(); if d then d.bagsNever = {} end
end
-- 6.2.17-beta2 (Discord .vgd 24.11.; user 24.11.: "eine negativliste ... items wo der bags full helper nie anschlaegt. die liste
-- kann man selbst befuellen"): loot on this list never opens the helper; filled in the settings (drop an item on "Add item").
-- A Soul Shard on it also covers the warlock's "Inventory is full" without a loot window (Drain Soul's shard; QoL fields:
-- this file is at the 200-locals limit)
function QoL.IgnoreList()
  local d = db(); if not d then return {} end
  d.bagsIgnore = d.bagsIgnore or {}
  return d.bagsIgnore
end
function QoL.GetIgnoreItems()
  local out = {}
  for id in pairs(QoL.IgnoreList()) do if tonumber(id) then out[#out + 1] = tonumber(id) end end
  table.sort(out)
  return out
end
function QoL.AddIgnore(id) id = tonumber(id); if id then QoL.IgnoreList()[id] = true end end
function QoL.RemoveIgnore(id) QoL.IgnoreList()[id] = nil end
function QoL.ClearIgnore() local d = db(); if d then d.bagsIgnore = {} end end
-- 6.20.0-beta12 (Discord tolkienphile 23.11.2026: a warlock's full bags should offer the spare Soul Shards, not the water): items
-- the player wants to go first, also ones without a sell price; filled in the settings like the list above. It wins over
-- "Never suggested" (that entry stays and counts again once the item is off this list); the X in the helper takes it off here.
function QoL.FirstList()
  local d = db(); if not d then return {} end
  d.bagsFirst = d.bagsFirst or {}
  return d.bagsFirst
end
function QoL.GetFirstItems()
  local out = {}
  for id in pairs(QoL.FirstList()) do if tonumber(id) then out[#out + 1] = tonumber(id) end end
  table.sort(out)
  return out
end
function QoL.AddFirst(id) id = tonumber(id); if id then QoL.FirstList()[id] = true; QoL.BagsListChanged() end end
function QoL.RemoveFirst(id) QoL.FirstList()[id] = nil; QoL.BagsListChanged() end
function QoL.ClearFirst() local d = db(); if d then d.bagsFirst = {} end QoL.BagsListChanged() end
-- the client's item data; the Forever client has GetItemInfo only under C_Item (looked up live: 6.23.0-beta2, the bare global is nil there)
local function itemData(x)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if f and x then return f(x) end
end
local function itemDetails(link)
  local quality, classID, setID
  pcall(function()
    local info = { (C_Item and C_Item.GetItemInfo or GetItemInfo)(link) }
    quality, classID, setID = info[3], info[12], info[16]
  end)
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not classID and instant then pcall(function() classID = select(6, instant(link)) end) end
  return quality, classID, setID
end
local function questInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemQuestInfo then
    local ok, q = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
    if ok and type(q) == "table" then return q.isQuestItem or q.questID end
  end
  if GetContainerItemQuestInfo then
    local ok, isQuest, questID = pcall(GetContainerItemQuestInfo, bag, slot)
    if ok then return isQuest or questID end
  end
end

-- what an item is worth to the helper: its sell price, or with "bagsAH" (6.5.0, Discord eclipsetech / mabusgaming: "use
-- Auctionator instead of just vendor value") the auction price when that is higher (Auctionator or TSM, SkillUp.AHPrice).
-- Second value: true when the auction price was taken. (A field: this file is at Lua's 200-locals limit.)
function QoL.Worth(link, id)
  local p = sellPrice(link)
  -- grey items always count at their sell price (6.11.0-beta35, Discord garzahd 07.12.2026: somebody lists a 5 copper grey item for
  -- 1 gold at the auction house, and the helper then kept it)
  local grey = select(3, itemData(link)) == 0
  if not grey and QoL.Get("bagsAH") and FLT.SkillUp and FLT.SkillUp.AHPrice then
    id = id or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
    local ok, ah = pcall(FLT.SkillUp.AHPrice, id)
    if ok and tonumber(ah) and ah > p then return ah, true end
  end
  return p, false
end
-- items the quests in the log ask for that are no quest items themselves (6.22.0-beta1, Discord starlynk: Goretusk Liver, a cooking
-- ingredient, was offered while its quest was running): { [item name] = true } from the objectives ("Goretusk Liver: 3/8", "3/8 Goretusk Liver")
function QoL.QuestWants()
  local out, CQ = {}, C_QuestLog
  if not (CQ and CQ.GetNumQuestLogEntries and CQ.GetInfo and CQ.GetQuestObjectives) then return out end
  for i = 1, CQ.GetNumQuestLogEntries() or 0 do
    local ok, info = pcall(CQ.GetInfo, i)
    if ok and type(info) == "table" and not info.isHeader and info.questID then
      for _, o in ipairs(CQ.GetQuestObjectives(info.questID) or {}) do
        local text = o.type == "item" and FLT.Str(o.text)
        text = type(text) == "string" and text:gsub("\194\160", " "):gsub("\226\128\175", " ") -- (French: a no-break space before the ":")
        local name = text and (text:match("^(.-)%s*[:\239\188\154]+%s*%d+%s*/%s*%d+") or text:match("^%d+%s*/%s*%d+%s+(.-)%s*$"))
        if name and name ~= "" then out[name] = true end
      end
    end
  end
  return out
end
-- wanted by a running quest: by its name, or a quest item of it (Data/QuestItems.lua)
function QoL.QuestNeeds(id, link, wants)
  local name = itemData(link or id)
  if name and wants[name] then return true end
  return QoL.QuestItemInLog(id)
end
-- cheapest item in the normal bags (nil when nothing qualifies)
-- all items that may be suggested: the "Destroy first" list, then the rest, each cheapest first
function QoL.FindCandidates()
  local list = {}
  local never, firstList = neverList(), QoL.FirstList()
  local onlyLow, wants = QoL.Get("bagsLowOnly"), QoL.QuestWants()
  local famFn = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  for bag = 0, NUM_BAGS do
    local family
    if famFn then family = select(2, famFn(bag)) end -- special bags (herbs, soul shards ...) are skipped
    if family == 0 or family == nil then
      for slot = 1, numSlots(bag) do
        local link, count, quality, noValue, locked, icon = itemInfo(bag, slot)
        local id = link and tonumber(link:match("item:(%d+)"))
        local first = id and firstList[id] and true or false
        if id and (first or not noValue) and not locked and (first or not never[id]) and not isBookItem(id) and not isTool(id, link) and not questInfo(bag, slot) then
          local q, classID, setID = itemDetails(link)
          quality = quality or q or 1
          local price, byAH = QoL.Worth(link, id)
          local skip = classID == 12 or (tonumber(setID) or 0) > 0 or quality >= 4 or (FLT.GearValue and FLT.GearValue.InSet and FLT.GearValue.InSet(link)) -- (also a gear set of the player)
          -- on the list: also without a price, a recipe, better than white - but never before the game knows the item (q)
          if first then skip = skip or not q
          else skip = skip or price <= 0 or classID == 9 or (onlyLow and quality > 1) end
          if not skip and not QoL.QuestNeeds(id, link, wants) then
            list[#list + 1] = { bag = bag, slot = slot, link = link, id = id, count = count or 1,
              value = price * (count or 1), quality = quality, icon = icon, ah = byAH, first = first }
          end
        end
      end
    end
  end
  table.sort(list, function(x, y)
    if x.first ~= y.first then return x.first end
    if x.value ~= y.value then return x.value < y.value end
    if x.id ~= y.id then return x.id < y.id end
    if x.count ~= y.count then return x.count < y.count end -- without a price every stack is worth 0: the smallest goes first
    if x.bag ~= y.bag then return x.bag < y.bag end
    return x.slot < y.slot
  end)
  return list
end
function QoL.FindCheapest() -- (/ofa cheapest: by value, so not the "Destroy first" items as long as there is another one)
  local l = QoL.FindCandidates()
  for _, c in ipairs(l) do if not c.first then return c end end
  return l[1]
end

-- Leftover quest items (6.5.0, Discord dopeone 12 votes: "scan the bag for leftover quest items - mark as ready to delete"): quest
-- items whose every quest you can take is done and none is in your quest log. Since 6.23.0 from Data/QuestItems.lua (every quest item,
-- wherever it comes from; before, only mob drops - and an item with a quest for each side could never be a leftover).
-- a quest of that list the character may take: side, race, class
function QoL._questForMe(t) -- (not a local: this file is at Lua's limit of 200)
  local side, race, class = t:match("[AH]"), t:match("r(%d+)"), t:match("c(%d+)")
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  if side and (fac == "Alliance" or fac == "Horde") and side ~= fac:sub(1, 1) then return false end
  local id = race and UnitRace and select(3, UnitRace("player"))
  if id and math.floor(tonumber(race) / 2 ^ (({ [95] = 32, [96] = 33 })[id] or (id - 1))) % 2 == 0 then return false end -- (95 / 96 = Skyborne)
  id = class and UnitClass and select(3, UnitClass("player"))
  if id and math.floor(tonumber(class) / 2 ^ (id - 1)) % 2 == 0 then return false end
  return true
end
-- is a quest that needs this item in the log
function QoL.QuestItemInLog(id)
  for t in ((id and FLT.QUEST_ITEMS or {})[id] or ""):gmatch("[^,]+") do
    if QoL.QuestInLog(tonumber(t:match("%d+"))) then return true end
  end
  return false
end
-- every quest for it is done or can no longer be taken, none is in the log (also the tooltip line; no bag scan)
function QoL.IsLeftoverQuestItem(id, bagQuality) -- (its quality from the bag: the item's own data may not be there yet)
  local s = id and FLT.QUEST_ITEMS and FLT.QUEST_ITEMS[id]
  if not s or s:sub(1, 1) == "!" then return false end
  -- rare and better: never (some can be sold or traded, like the AQ idols); not known yet: ask again later
  local name, _, quality = itemData(id)
  quality = quality or bagQuality
  if not quality or quality >= 3 or QoL.QuestItemInLog(id) then return false end
  local mine = false
  for t in s:gmatch("[^,]+") do
    if QoL._questForMe(t) then
      if t:find("R", 1, true) then return false end -- repeatable: needed again
      local done = false
      for q in t:match("^[%d/]+"):gmatch("%d+") do if QoL.QuestDone(tonumber(q)) then done = true; break end end
      if not done then return false end
      mine = true
    end
  end
  -- (a quest the data does not know yet: its objectives in the log name the item)
  return mine and not (name and QoL.QuestWants()[name])
end
function QoL.QuestDone(q)
  local CQ = C_QuestLog
  if CQ and CQ.IsQuestFlaggedCompleted then local ok, v = pcall(CQ.IsQuestFlaggedCompleted, q); if ok then return v and true or false end end
  if IsQuestFlaggedCompleted then local ok, v = pcall(IsQuestFlaggedCompleted, q); if ok then return v and true or false end end
  return false
end
function QoL.QuestInLog(q)
  local CQ = C_QuestLog
  if CQ and CQ.GetLogIndexForQuestID then local ok, i = pcall(CQ.GetLogIndexForQuestID, q); if ok and i and i > 0 then return true end end
  if GetQuestLogIndexByID then local ok, i = pcall(GetQuestLogIndexByID, q); if ok and i and i > 0 then return true end end
  return false
end
-- { [item] = { id, link, count } }; built on demand only
function QoL.LeftoverQuestItems()
  local out, known = {}, {}
  for bag = 0, NUM_BAGS do
    for slot = 1, numSlots(bag) do
      local link, count, quality = itemInfo(bag, slot)
      local id = link and tonumber(link:match("item:(%d+)"))
      if id and known[id] == nil then known[id] = QoL.IsLeftoverQuestItem(id, quality) end
      if id and known[id] then
        local starts -- (the game's own word: it starts a quest)
        if C_Container and C_Container.GetContainerItemQuestInfo then
          local ok, info = pcall(C_Container.GetContainerItemQuestInfo, bag, slot)
          starts = ok and type(info) == "table" and info.questID and true
        end
        if not starts then
          local e = out[id] or { id = id, link = link, count = 0 }
          e.count = e.count + (count or 1)
          out[id] = e
        end
      end
    end
  end
  return out
end
-- lights them up in the bags; once more: off (6.23.0-beta12, user 28.12.2026). Deleting stays with the player: the game allows one item per
-- click (DeleteCursorItem is protected), "Remove all" was blocked.
function QoL.ShowLeftovers()
  local GM = FLT.GearMarks
  if not (GM and GM.Glow) then return end
  local on, lit = GM.Glowing()
  if on and lit > 0 then GM.Glow(nil); return end
  if next(QoL.LeftoverQuestItems()) == nil then msg(L["No leftover quest items in your bags."]); return end
  if not GM.BagsOpen() and ToggleAllBags then
    -- the game's combined bag is not opened from here: that taints it (InfoBar.lua bagButton)
    local CM = ContainerFrameSettingsManager
    if GM.OtherBags() or not (CM and CM.IsUsingCombinedBags and CM:IsUsingCombinedBags()) then pcall(ToggleAllBags) end
  end
  GM.Glow(QoL.LeftoverQuestItems)
  C_Timer.After(0.7, function() -- (the bags closed, or only some of them open)
    local still, n = GM.Glowing()
    if still and n == 0 then msg(L["Open your bags: the leftover quest items light up there."]) end
  end)
end

local function remainingLoot()
  local out = {}
  if not (GetNumLootItems and LootSlotHasItem) then return out end
  for i = 1, GetNumLootItems() or 0 do
    local isItem = (not GetLootSlotType) or GetLootSlotType(i) == (LOOT_SLOT_ITEM or 1)
    if isItem and LootSlotHasItem(i) then
      local link = GetLootSlotLink and FLT.Str((GetLootSlotLink(i)))
      local icon, name, qty, _, quality, _, isQuest, questID = GetLootSlotInfo(i)
      if FLT.IsSecret and FLT.IsSecret(icon, name, qty, quality, isQuest, questID) then icon, name, qty, quality, isQuest, questID = nil, nil, 1, 1, nil, nil end
      local value = link and QoL.Worth(link) * (qty or 1) or 0
      local lid = link and tonumber(link:match("item:(%d+)"))
      local first = lid and QoL.FirstList()[lid] and true or false -- loot that may go itself: not "always worth taking"
      out[#out + 1] = { slot = i, link = link, name = name, qty = qty or 1, icon = icon, quality = quality or 1,
        value = value, quest = (isQuest or questID) and true or false,
        -- quest items and items without a sell price are always worth taking
        first = first, prio = ((isQuest or questID) or (value <= 0 and not first)) and true or false }
    end
  end
  return out
end

-- window ---------------------------------------------------------------------
P.helper, P.pendingLoot = nil, nil
P.lootSeq = 0 -- counts loot windows opened (the delayed hide on LOOT_CLOSED skips when a new one opened)
local W, CARD_W, CARD_H = 372, 162, 80
local function qcolor(q) local c = QUALITY_RGB[q or 1] or QUALITY_RGB[1]; return c[1], c[2], c[3] end

-- item card: small caption, big icon with quality border, name (2 lines), value
local function itemCard(parent, caption, captionGold)
  local UI = FLT.UI
  local c = CreateFrame("Button", nil, parent); c:SetSize(CARD_W, CARD_H)
  c.card = UI.Card(c, c, 5, {0.28, 0.25, 0.20, 0.9}, {0.05, 0.052, 0.062, 0.97}, "BACKGROUND", 0)
  c.caption = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.caption:SetPoint("TOPLEFT", 8, -7); c.caption:SetText(caption)
  if captionGold then c.caption:SetTextColor(FLT.TextC(1, 0.82, 0.2)) end
  c.iconBorder = c:CreateTexture(nil, "BORDER"); c.iconBorder:SetSize(38, 38); c.iconBorder:SetPoint("TOPLEFT", 8, -26); c.iconBorder:SetColorTexture(1, 1, 1, 1)
  c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetPoint("TOPLEFT", c.iconBorder, 1, -1); c.icon:SetPoint("BOTTOMRIGHT", c.iconBorder, -1, 1)
  c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  c.count = FLT.NewFS(c, nil, "OVERLAY", "NumberFontNormal"); c.count:SetPoint("BOTTOMRIGHT", c.iconBorder, "BOTTOMRIGHT", -2, 2)
  c.name = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.name:SetPoint("TOPLEFT", c.iconBorder, "TOPRIGHT", 7, -1)
  c.name:SetWidth(CARD_W - 62); c.name:SetJustifyH("LEFT"); c.name:SetJustifyV("TOP"); c.name:SetHeight(26)
  if c.name.SetMaxLines then c.name:SetMaxLines(2) end
  c.value = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.value:SetPoint("BOTTOMLEFT", c.iconBorder, "BOTTOMRIGHT", 7, 1)
  c.msg = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.msg:SetPoint("TOPLEFT", 8, -26); c.msg:SetWidth(CARD_W - 16); c.msg:SetJustifyH("LEFT")
  c:SetScript("OnEnter", function(self)
    if not self.link then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, self.link)
    if self.extra then GameTooltip:AddLine(" "); GameTooltip:AddLine(self.extra, 0.6, 0.8, 1) end
    GameTooltip:Show()
  end)
  c:SetScript("OnLeave", function() GameTooltip:Hide() end)
  function c:SetItem(e)
    self.link = e.link
    for _, w in ipairs({ self.iconBorder, self.icon, self.count, self.name, self.value }) do w:Show() end
    self.msg:Hide()
    self.icon:SetTexture(e.icon or (GetItemIcon and e.id and GetItemIcon(e.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local qr, qg, qb = qcolor(e.quality)
    self.iconBorder:SetVertexColor(qr * 0.8, qg * 0.8, qb * 0.8)
    self.name:SetText((e.link and e.link:match("%[(.-)%]")) or e.name or "?"); self.name:SetTextColor(qr, qg, qb)
    local n = e.count or e.qty or 1
    self.count:SetText(n > 1 and n or "")
    self.value:SetText(e.value and e.value > 0 and money(e.value) or "|cff9d9d9d" .. L["no value"] .. "|r")
  end
  function c:SetMessage(text)
    self.link = nil
    for _, w in ipairs({ self.iconBorder, self.icon, self.count, self.name, self.value }) do w:Hide() end
    self.msg:SetText(text); self.msg:Show()
  end
  return c
end

local function helperFrame()
  if P.helper then return P.helper end
  local UI = FLT.UI
  local f = CreateFrame("Frame", "OneForAllBagsFull", UIParent)
  f:SetSize(W, 172); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
  f:SetClampedToScreen(true) -- next to a loot window at the right edge it was cut off (user 06.11. video)
  -- 6.2.10 (Discord scylon77 15.11.): drag it anywhere (the place is kept, qol.bagsFullPos), Esc closes it
  f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local x, y, d = self:GetLeft(), self:GetTop(), db()
    if x and y and d then d.bagsFullPos = { math.floor(x + 0.5), math.floor(y + 0.5) } end
  end)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllBagsFull") end
  f.left, f.ti, f.cands, f.ci = {}, 1, {}, 1
  UI.FramedPanel(f)
  -- header: alert icon, title, subtitle, close
  local alert = f:CreateTexture(nil, "ARTWORK"); alert:SetSize(36, 36); alert:SetPoint("TOPLEFT", 10, -9)
  alert:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
  local title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 52, -11); title:SetText(L["Bags full!"])
  title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  f.sub = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.sub:SetPoint("TOPLEFT", 52, -30); f.sub:SetWidth(W - 90); f.sub:SetJustifyH("LEFT")
  local close = UI.GoldButton(f, "", 18, 16, UI.ASSET_ROOT .. "icon_close", 10); close:SetPoint("TOPRIGHT", -8, -8)
  if close.icon then close.icon:ClearAllPoints(); close.icon:SetSize(10, 10); close.icon:SetPoint("CENTER") end
  close:SetScript("OnClick", function() f:Hide(); P.pendingLoot = nil end)

  -- left: what gets destroyed (with browse + never), right: what you get
  f.out = itemCard(f, L["Destroy:"]); f.out:SetPoint("TOPLEFT", 10, -52)
  f.inc = itemCard(f, L["You get:"], true); f.inc:SetPoint("TOPRIGHT", -10, -52)
  f.arrow = f:CreateTexture(nil, "ARTWORK"); f.arrow:SetSize(20, 20); f.arrow:SetPoint("CENTER", f, "TOP", 0, -52 - CARD_H / 2)
  FLT.SetTex(f.arrow, UI.ASSET_ROOT .. "chevron"); f.arrow:SetTexCoord(0.5, 1, 0, 1)
  f.next = UI.GoldButton(f.out, ">", 16, 14, nil, 10); f.next:SetPoint("TOPRIGHT", -6, -5)
  f.counter = FLT.NewFS(f.out, nil, "OVERLAY", "GameFontDisableSmall"); f.counter:SetPoint("RIGHT", f.next, "LEFT", -3, 0)
  f.prev = UI.GoldButton(f.out, "<", 16, 14, nil, 10); f.prev:SetPoint("RIGHT", f.counter, "LEFT", -3, 0)
  f.never = UI.GoldButton(f.out, "", 18, 18, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", 10); f.never:SetPoint("BOTTOMRIGHT", -6, 6)
  if f.never.icon then f.never.icon:ClearAllPoints(); f.never.icon:SetSize(12, 12); f.never.icon:SetPoint("CENTER") end
  f.never:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Never suggest this item"]); GameTooltip:AddLine(L["It will not be suggested again (any character)."], 1, 1, 1, true); GameTooltip:Show() end)
  f.never:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.destroy = UI.GoldButton(f, L["Destroy & loot"], 160, 24, nil, 12); f.destroy:SetPoint("BOTTOM", 0, 12)

  f.prev:SetScript("OnClick", function() if #f.cands > 0 then f.ci = (f.ci - 2) % #f.cands + 1; f:Paint() end end)
  f.next:SetScript("OnClick", function() if #f.cands > 0 then f.ci = f.ci % #f.cands + 1; f:Paint() end end)
  f.inc:SetScript("OnClick", function() if #f.left > 1 then f.ti = f.ti % #f.left + 1; f:Pick(); f:Paint() end end)
  f.never:SetScript("OnClick", function()
    local b = f.cands[f.ci]; if not b then return end
    neverList()[b.id] = true; QoL.FirstList()[b.id] = nil
    msg(string.format(L["%s will not be suggested any more."], b.link))
    QoL.CheckBagsFull(true)
  end)
  f.destroy:SetScript("OnClick", function()
    local b, l = f.cands[f.ci], f.left[f.ti]
    if not b or (not l and not f.noLoot) then return end
    -- also in combat (Discord 05.11.: the game allows destroying items in combat; the old block only got in the way)
    local link = itemInfo(b.bag, b.slot)
    if link ~= b.link then QoL.CheckBagsFull(true); return end
    -- anything better than grey needs a second click
    if (b.quality or 1) >= 1 and not f.armed then
      f.armed = true; f.destroy:SetLabel(L["Click again to destroy"]); return
    end
    ClearCursor()
    local pick = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    pick(b.bag, b.slot)
    P.pendingLoot = l and l.slot or nil
    DeleteCursorItem()
    if f.noLoot then msg(L["Made room - loot it again."]) end
    f:Hide()
  end)

  -- the candidates worth destroying for the chosen loot (self.all -> self.cands): only these can be browsed (6.20.0-beta12: before,
  -- browsing to a pricier item ended in "Not worth picking up" without a way back). A "Destroy first" item goes for any loot that
  -- is not on that list itself; else the loot must be worth more, not just as much (6.2.13-beta16, user 21.11.: "1c gegen 1c ..
  -- sowas sollte doch eigentlich nicht vorgeschlagen werden"). `keep`: stay on that item when it is still among them.
  function f:Pick(keep)
    local t, list = self.left[self.ti], {}
    keep = keep or self.cands[self.ci]
    self.ci = 1
    for _, c in ipairs(self.all or {}) do
      if not t or t.prio or (c.first and not t.first) or t.value > c.value then
        list[#list + 1] = c
        if keep and c.bag == keep.bag and c.slot == keep.slot and c.link == keep.link then self.ci = #list end
      end
    end
    self.cands = list
  end
  function f:Paint()
    self.armed = false
    local b, target = self.cands[self.ci], self.left[self.ti]
    -- right card
    if target then
      self.inc:SetItem(target)
      self.inc.extra = #self.left > 1 and string.format(L["%d items left - click for the next one"], #self.left) or nil
      self.inc.caption:SetText(#self.left > 1 and string.format(L["You get (%d/%d):"], self.ti, #self.left) or L["You get:"])
    else
      self.inc:SetMessage(L["Loot it again after making room."])
      self.inc.caption:SetText(L["You get:"])
    end
    -- left card + button
    local notWorth = not b and target and #(self.all or {}) > 0
    local showBrowse = b
    for _, w in ipairs({ self.prev, self.next, self.counter, self.never }) do w:SetShown(showBrowse and true or false) end
    if notWorth then
      self.sub:SetText(L["This loot is not worth more than anything in your bags."])
      self.out:SetMessage("|cffffd27f" .. L["Not worth picking up."] .. "|r\n" .. L["Everything in your bags is worth as much or more."])
      self.destroy:Hide()
    elseif b then
      self.sub:SetText(self.noLoot and L["Destroy a low-value item, then loot again."] or L["Destroy a low-value item to loot."])
      self.out:SetItem(b); self.out.extra = nil
      self.counter:SetText(self.ci .. "/" .. #self.cands)
      local many = #self.cands > 1
      self.prev:SetLook(many); self.prev:SetEnabled(many); self.next:SetLook(many); self.next:SetEnabled(many)
      self.destroy:SetLabel(self.noLoot and L["Destroy"] or L["Destroy & loot"]); self.destroy:Show()
    else
      self.sub:SetText(L["Nothing in your bags can be suggested."])
      self.out:SetMessage(L["Quest items, books, recipes, tools and set pieces are kept."])
      self.destroy:Hide()
    end
    self:SetHeight(self.destroy:IsShown() and 172 or 142)
  end

  f:Hide()
  P.helper = f
  return f
end

function QoL.CheckBagsFull(force, fromError)
  if not QoL.Get("bagsFull") and not force then return end
  local left = remainingLoot()
  local f = helperFrame()
  if (QoL.FreeBagSlots() or 0) > 0 then f:Hide(); return end
  -- loot on the "Never opens for" list does not count (6.2.17-beta2); only such loot left: no helper
  local ign = QoL.IgnoreList()
  if next(ign) and #left > 0 then
    for i = #left, 1, -1 do
      local id = left[i].link and tonumber(left[i].link:match("item:(%d+)"))
      if id and ign[id] then table.remove(left, i) end
    end
    if #left == 0 then f:Hide(); return end
  end
  -- no loot window (e.g. a quest object or herb that could not be looted):
  -- only make room; loot it again afterwards
  if #left == 0 then
    if not fromError and not (f:IsShown() and f.noLoot) then f:Hide(); return end
    f.noLoot = true
  else
    f.noLoot = false
  end
  -- keep the chosen loot row if it is still there, else the most valuable
  local ti = 1
  local function better(a, b)
    if a.prio ~= b.prio then return a.prio end
    return a.value > b.value
  end
  for i, l in ipairs(left) do if better(l, left[ti]) then ti = i end end
  if f:IsShown() and f.left and f.left[f.ti] then
    for i, l in ipairs(left) do if l.slot == f.left[f.ti].slot then ti = i end end
  end
  f.left, f.ti = left, ti
  -- keep the item browsed to while it is still in the same place (CurseForge comment 06.11.: every re-show went back to 1/N)
  -- Only while the window is open: one opened anew starts with the first suggestion (6.20.0-beta12: after a Soul Shard was put on
  -- "Destroy first" the water of the last time was still offered)
  if not f:IsShown() then f.cands, f.ci = {}, 1 end
  f.all = QoL.FindCandidates()
  f:Pick()
  f:Paint()
  -- placed when it opens or its anchor changes (saved place / at the loot window / centre), not again on every check
  -- (6.2.13-beta23, Discord emzime: it was moved on every round of the loot loop, ~35 times a second)
  local pos = db() and db().bagsFullPos
  local at = (type(pos) == "table" and pos[1] and "saved") or (type(LootFrame) == "table" and LootFrame:IsShown() and "loot") or "center"
  if not f:IsShown() or f.placedAt ~= at then
    f:ClearAllPoints()
    if at == "saved" then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    elseif at == "loot" then f:SetPoint("TOPLEFT", LootFrame, "TOPRIGHT", 6, 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, 120) end
    f.placedAt = at
  end
  f:Show()
end
-- the "Destroy first" list changed: an open helper starts again with the first suggestion
function QoL.BagsListChanged()
  if P.helper and P.helper:IsShown() then P.helper.cands, P.helper.ci = {}, 1; QoL.CheckBagsFull(true) end
end
-- one waiting check at a time (6.2.13-beta23, Discord emzime): every "Inventory is full" and every reopened loot window started
-- a timer of its own, each scanning all bags. QoL._bfPending / QoL._bfError: fields (this file is at the 200-locals limit)
function QoL.ScheduleBagsFull(delay, fromError)
  if fromError then QoL._bfError = true end
  if not (C_Timer and C_Timer.After) then QoL.CheckBagsFull(false, fromError); return end
  if QoL._bfPending then return end
  QoL._bfPending = true
  C_Timer.After(delay or 0.1, function()
    local e = QoL._bfError
    QoL._bfPending, QoL._bfError = nil, nil
    QoL.CheckBagsFull(false, e)
  end)
end

function QoL.PrintCheapest()
  local b = QoL.FindCheapest()
  if b then msg(L["Cheapest item:"] .. " " .. (b.count > 1 and (b.count .. "x ") or "") .. b.link .. " (" .. money(b.value) .. ")")
  else msg(L["Nothing in your bags can be suggested."]) end
end

local function bagsChanged()
  if not P.pendingLoot then return end
  local slot = P.pendingLoot
  P.pendingLoot = nil
  if GetNumLootItems and (GetNumLootItems() or 0) >= slot and LootSlotHasItem(slot) then
    pcall(LootSlot, slot)
    QoL.ScheduleBagsFull(0.4)
  end
end

local function lootError(_, message)
  if not QoL.Get("bagsFull") then return end
  if message == ERR_INV_FULL or message == ERR_LOOT_NO_SPACE or message == "Inventory is full." then
    -- a Soul Shard from Drain Soul with full bags (6.2.10, Discord elipz 15.11.): no helper - only loot counts then
    if QoL._drainAt and GetTime() - QoL._drainAt < 16 and not (GetNumLootItems and (GetNumLootItems() or 0) > 0) then return end
    -- 6.2.17-beta2 (Discord .vgd 24.11.: still at every shard): a Soul Shard on the "Never opens for" list - a warlock's full bags
    -- without a loot window never open the helper
    if QoL.IgnoreList()[6265] and not (GetNumLootItems and (GetNumLootItems() or 0) > 0) and UnitClass and select(2, UnitClass("player")) == "WARLOCK" then return end
    QoL.ScheduleBagsFull(0.1, true)
  end
end

-- used by the other parts
P.helperFrame, P.bagsChanged, P.lootError = helperFrame, bagsChanged, lootError
