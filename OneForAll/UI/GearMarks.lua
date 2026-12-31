local _, FLT = ...
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Gear marks (5.6.5, user 18.10.): small signs from the Gear Planner on the game's own frames.
-- - Loot roll window (Need / Greed): a gold star on the item when it is on the wishlist, a green arrow up when it
--   is an upgrade (no % - the tooltip has it; one star / arrow only, so the window does not look crowded).
-- - Bags: a green arrow up on items that are an upgrade you can wear now (the game's bags, Baganator, Bagnon and EllesmereUI Bags).
-- - Quest rewards: a green arrow on upgrades among the rewards / choices (5.6.6); a gold coin on the choice with the
--   best sell price (6.0.3, switch questSellCoin).
-- Both follow the Quality of Life switch "Gear Value" (on by default, user 16.10.).
-- /ofa rolltest opens the real roll window with an example item (the roll functions are faked for that one
-- window and restored when it closes; its buttons do not roll).
-- Lean: bags are only marked when a bag frame updates or is shown (no polling), values come from the Gear Value
-- caches; nothing runs while the switch is off.

local GM = {}
FLT.GearMarks = GM

local ASSET = (FLT.UI and FLT.UI.ASSET_ROOT) or "Interface\\AddOns\\OneForAll\\Assets\\"
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

-- 6.7.0-beta6 (user 01.12.: "die items in den taschen sollten nicht mit einem pfeil versehen werden, ausschliesslich im gearplanner"): no
-- marks while the Gear Planner plans for another character (FLT.Who) - they would be for him
local function on() return FLT.QoL and FLT.QoL.Get("gearValue") and FLT.GearValue and not (FLT.Who and FLT.Who.Active and FLT.Who.Active()) end

local function itemID(link) return link and tonumber(link:match("item:(%d+)")) end

local function mark(parent, key, file, size, point, x, y, gold)
  local t = parent[key]
  if not t then
    t = parent:CreateTexture(nil, "OVERLAY", nil, 7); t:SetSize(size, size); t:SetPoint(point, x, y)
    FLT.SetTex(t, ASSET .. file)
    if gold then t:SetVertexColor(1, 0.82, 0.25) end
    parent[key] = t
  end
  return t
end

-- Arrow colour by armour type (6.0.1, Discord stole0583, option, off by default): an upgrade in a lighter armour type
-- than the best one of the class gets a yellow arrow instead of the green one. Best type: plate for warriors and
-- paladins from level 40 (mail before), mail for hunters and shamans from 40 (leather before), leather for rogues and
-- druids; cloth wearers, cloaks, shields, jewellery and weapons are never "lighter".
local BEST_ARMOR = { WARRIOR = { 3, 4 }, PALADIN = { 3, 4 }, HUNTER = { 2, 3 }, SHAMAN = { 2, 3 }, ROGUE = { 2, 2 }, DRUID = { 2, 2 } }
local function lighterArmor(loc, cid, sub)
  if cid ~= 4 or not sub or sub < 1 or sub > 4 or loc == "INVTYPE_CLOAK" then return false end
  local cls = UnitClass and select(2, UnitClass("player"))
  local best = cls and BEST_ARMOR[cls]
  if not best then return false end
  return sub < best[(UnitLevel and UnitLevel("player") or 1) >= 40 and 2 or 1]
end

-- an upgrade the player can use (and, for the bags, wear at his level now); 2nd value: true when it is a lighter
-- armour type and the option for it is on (yellow arrow)
local function isUpgrade(id, nowOnly, link)
  if not id or not on() then return false end
  local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
  if not (loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]) or not FLT.GearCanUse(loc, cid, sub) then return false end
  if nowOnly then
    local minLevel = select(5, GetItemInfo(id))
    if minLevel and UnitLevel and minLevel > UnitLevel("player") then return false end
  end
  local kind = FLT.GearValue.Change(id, link)
  if kind ~= "up" and kind ~= "new" then
    -- no upgrade for the spec in use, but for another spec of a gear set (6.11.0-beta7, user 06.12.2026: "aufwertung fuer den second
    -- spec ... dann blauer pfeil"): 2nd value "spec" = the blue arrow
    if FLT.GearValue.OtherUp and FLT.GearValue.OtherUp(id, link) then return true, "spec" end
    return false
  end
  local lighter = FLT.QoL.Get("arrowTiers") and lighterArmor(loc, cid, sub) or false
  -- beta20 (user 07.12.2026: "bitte gruen und blau anzeigen wenn es fuer beide specs besser ist ... rechts daneben den blauen"):
  -- an upgrade for the spec in use AND for another spec of a gear set - "both" / "ybot" (yellow + blue) = one picture, two arrows
  if FLT.GearValue.OtherUp and FLT.GearValue.OtherUp(id, link) then return true, lighter and "ybot" or "both" end
  return true, lighter
end
GM.On, GM.IsUpgrade = on, isUpgrade -- (UI/AllBossLoot.lua sorts by them)
local ARROW = { spec = "icon_arrow_up_blue", both = "icon_arrow_up_both", ybot = "icon_arrow_up_yellow_both" }
local function arrowFile(lighter) return ARROW[lighter] or (lighter and "icon_arrow_up_yellow") or "icon_arrow_up" end
GM.ArrowFile = arrowFile -- (the public API, UI/Plugins.lua)
-- sets a mark's arrow picture; the two-arrow pictures are twice as wide (h = the mark's height)
local function setArrow(t, lighter, h)
  local f = arrowFile(lighter)
  if t.ofaFile == f then return end
  t.ofaFile = f; FLT.SetTex(t, ASSET .. f)
  local wide = (lighter == "both" or lighter == "ybot") and true or false
  if wide ~= (t.ofaWide or false) and t.SetWidth then t.ofaWide = wide; t:SetWidth(h * (wide and 2 or 1)) end
end
-- the arrow texture of a mark, green or yellow
local function upMark(parent, size, point, x, y, up, lighter)
  local t = mark(parent, "ofaUp", "icon_arrow_up", size, point, x, y)
  if up then setArrow(t, lighter, size) end
  t:SetShown(up and true or false)
  return t
end

-- beta19 (user 07.12.2026: "wenn ein item in einem set gespeichert ist, sollte das in der tasche auch mit einem symbol verdeutlicht
-- werden ... gelb"): a small yellow shield at the bottom left of a bag item that is part of one of the player's gear sets (the
-- place the game's own equipment manager uses; our arrow is top left, the stack count bottom right)
local function inSet(link) local GV = FLT.GearValue; return (link and GV and GV.InSet and GV.InSet(link)) and true or false end
local function setMark(b, link)
  local show = inSet(link)
  if show or b.ofaSet then mark(b, "ofaSet", "icon_set_mark", 13, "BOTTOMLEFT", 1, 1):SetShown(show) end
end

-- Our own item lists (6.2.10, user 16.11.: Dungeons & Raids boss loot and quest rewards): a green arrow at the top
-- left of the item icon (a texture; the arrow goes on its parent row). Items whose data is not there yet are asked for
-- once; GET_ITEM_INFO_RECEIVED is only registered while something waits.
local waiting, waitFrame = {}, nil -- [itemID] = { icon, ... }
function GM.IconArrow(icon, id)
  local row = icon and id and icon:GetParent()
  if not row then return end
  icon.ofaID = id -- (a row used again for another item: a late answer for the old one is ignored)
  local up, lighter = isUpgrade(id)
  if not up and on() and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
    if not waitFrame then
      waitFrame = CreateFrame("Frame")
      waitFrame:SetScript("OnEvent", function(self, _, got, ok)
        local list = got and waiting[got]
        if not list then return end
        waiting[got] = nil
        if ok then for _, ic in ipairs(list) do if ic.ofaID == got and ic:IsVisible() then GM.IconArrow(ic, got) end end end
        if not next(waiting) then self:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
      end)
    end
    local list = waiting[id]
    if not list then list = {}; waiting[id] = list; if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end end
    local have; for _, ic in ipairs(list) do if ic == icon then have = true end end
    if not have then list[#list + 1] = icon end
    waitFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  end
  if not (up or row.ofaUp) then return end
  if not row.ofaUp then
    local t = row:CreateTexture(nil, "OVERLAY", nil, 7); t:SetSize(16, 16); t:SetPoint("TOPLEFT", icon, "TOPLEFT", -5, 5)
    row.ofaUp = t
  end
  local t = row.ofaUp
  if up then setArrow(t, lighter, 16) end
  t:SetShown(up and true or false)
end


-- Loot roll window --------------------------------------------------------------
local function iconOf(frame)
  return frame.IconFrame or (frame.GetName and frame:GetName() and _G[frame:GetName() .. "IconFrame"])
end
local function decorateRoll(frame)
  local icon = frame and iconOf(frame)
  if not icon then return end
  local link = frame.rollID and GetLootRollItemLink and FLT.Str((GetLootRollItemLink(frame.rollID)))
  local id = itemID(link)
  local wish = on() and id and FLT.IsOnWishlist and FLT.IsOnWishlist(id)
  local up, lighter = isUpgrade(id, nil, link) -- with the link: random suffix stats
  mark(icon, "ofaStar", "icon_star", 18, "TOPLEFT", -6, 6, true):SetShown(wish and true or false)
  upMark(icon, 18, "BOTTOMRIGHT", 5, -5, up, lighter)
end

local function rollFrames()
  local list = {}
  for i = 1, (NUM_GROUP_LOOT_FRAMES or 4) do
    local f = _G["GroupLootFrame" .. i]
    if f then list[#list + 1] = f end
  end
  return list
end

-- Bags ---------------------------------------------------------------------------
local getContainerItemID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
local getContainerItemLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
local function buttonsOf(frame)
  if frame.EnumerateValidItems then
    local list = {}
    for _, b in frame:EnumerateValidItems() do list[#list + 1] = b end
    return list
  end
  if frame.Items then return frame.Items end
  local list, name = {}, frame:GetName()
  for i = 1, (frame.size or 36) do local b = name and _G[name .. "Item" .. i]; if b then list[#list + 1] = b end end
  return list
end
local function markBag(frame)
  if not (frame and frame:IsShown()) then return end
  local active = on()
  for _, b in ipairs(buttonsOf(frame)) do
    local up, lighter, link = false, false, nil
    if b:IsShown() then
      local bag = b.GetBagID and b:GetBagID() or frame:GetID()
      local slot = b:GetID()
      link = getContainerItemLink and FLT.Str(getContainerItemLink(bag, slot))
      if active then up, lighter = isUpgrade(getContainerItemID and getContainerItemID(bag, slot), true, link) end
    end
    if up or b.ofaUp then upMark(b, 15, "TOPLEFT", 1, -1, up, lighter) end
    setMark(b, link)
  end
end
local function bagFrames()
  local list = {}
  for i = 1, (NUM_CONTAINER_FRAMES or 13) do local f = _G["ContainerFrame" .. i]; if f then list[#list + 1] = f end end
  if ContainerFrameCombinedBags then list[#list + 1] = ContainerFrameCombinedBags end
  return list
end
function GM.RefreshBags() for _, f in ipairs(bagFrames()) do markBag(f) end end

-- Baganator (user 18.10.): its own API for icons in the corners of item buttons; the user can move or switch the
-- arrow off in Baganator's icon settings. onUpdate: true = show, false = not, nil = item data not there yet (asks
-- again later)
local baganator
local function hookBaganator()
  local api = Baganator and Baganator.API
  if baganator or not (api and api.RegisterCornerWidget) then return end
  baganator = api
  pcall(api.RegisterCornerWidget, L["OneForAll: upgrade"], "oneforall_upgrade", function(t, details)
    if not on() then return false end
    local id = details and (details.itemID or itemID(details.itemLink))
    if not id then return false end
    if not GetItemInfo(id) then return nil end
    -- with the link: random suffix items ("of the Owl") have their stats only in the link (user 09.11.: an upgrade with
    -- 12 % in the tooltip had no arrow in Baganator)
    local up, lighter = isUpgrade(id, true, details.itemLink)
    if up and type(t) == "table" and t.SetTexture then setArrow(t, lighter, 15) end
    return up
  end, function(button)
    local t = button:CreateTexture(nil, "OVERLAY"); t:SetSize(15, 15); FLT.SetTex(t, ASSET .. "icon_arrow_up")
    return t
  end, { corner = "top_left", priority = 1 })
  -- our gear sets as item sets (6.24.0-beta3, user 29.12.2026; Discord 1575910249532227734): with "Category groups" one group per set,
  -- and Baganator's own set icons. It calls these while it draws the bags: an error must not get out. A set of the same name in the
  -- game's equipment manager is named by Baganator already - named twice there would be two groups (it groups by the name).
  if api.RegisterItemSetSource then
    pcall(api.RegisterItemSetSource, "OneForAll", "oneforall", function(_, _, link)
      local GV = FLT.GearValue
      local ok, sets = pcall(GV and GV.BagSets or function() end, FLT.Str(link))
      return ok and sets or nil
    end, function()
      local GV, names, seen = FLT.GearValue, {}, {}
      local ok, sets = pcall(GV and GV.AllBagSets or function() end)
      for _, s in ipairs(ok and sets or {}) do
        local got, id = pcall(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetID or function() end, s.name)
        if not (got and id) and not seen[s.name] then seen[s.name] = true; names[#names + 1] = s.name end
      end
      return names
    end)
  end
  pcall(api.RegisterCornerWidget, L["OneForAll: gear set"], "oneforall_gearset", function(_, details)
    local link = details and FLT.Str(details.itemLink)
    if not inSet(link) then return false end
    -- Baganator's own shield is in a corner and marks this item too: one is enough
    if api.RegisterItemSetSource and api.GetCurrentCornerForWidget and details.setInfo then
      local ok, corner = pcall(api.GetCurrentCornerForWidget, "equipment_set")
      if ok and corner then return false end
    end
    return true
  end, function(button)
    local t = button:CreateTexture(nil, "OVERLAY"); t:SetSize(13, 13); FLT.SetTex(t, ASSET .. "icon_set_mark")
    return t
  end, { corner = "bottom_left", priority = 1 })
end

-- Bagnon (6.5.0, user 30.11.: "da funktionieren die pfeile nicht in der übersicht"): its item buttons are its own class
-- (Bagnon.Item, shared core BagBrother); every button runs :UpdateUpgradeIcon() on each update, on gear changes and again
-- while item data is missing - our arrow goes on right after it, the same arrow as in the game's bags. Only a run-time
-- hook on the other addon's class (nothing of Bagnon is shipped). Items of other characters / a closed bank (cached) get none.
local bagnonSeen = setmetatable({}, { __mode = "k" }) -- buttons marked so far, for GM.Refresh
local function markBagnon(b)
  if type(b) ~= "table" or not b.CreateTexture then return end
  bagnonSeen[b] = true
  local info, up, lighter = b.info, false, false
  local mine = type(info) == "table" and info.itemID and not (b.IsCached and b:IsCached())
  if mine and on() then up, lighter = isUpgrade(info.itemID, true, FLT.Str(info.hyperlink)) end
  if up or b.ofaUp then upMark(b, 15, "TOPLEFT", 1, -1, up, lighter) end
  setMark(b, mine and FLT.Str(info.hyperlink) or nil)
end
local bagnon
local function hookBagnon()
  local item = type(Bagnon) == "table" and type(Bagnon.Item) == "table" and Bagnon.Item
  if bagnon or not (item and type(item.UpdateUpgradeIcon) == "function") then return end
  bagnon = true
  hooksecurefunc(item, "UpdateUpgradeIcon", markBagnon)
end
-- one filter tab per gear set (6.24.0-beta3) through Bagnon's Rules API (github.com/Jaliborc/BagBrother/wiki/Rules-API); the player picks in
-- Bagnon which tabs he sees, as with the sets of the game's equipment manager
local tabs = {} -- [the set's id] = its rule; the id stays when the set is renamed, so the player's choice of tabs does too
local function bagnonTabs()
  local R = type(Bagnon) == "table" and type(Bagnon.Rules) == "table" and Bagnon.Rules
  local GV = FLT.GearValue
  if not (R and R.Register and R.Unregister and GV and GV.AllBagSets) then return end
  local now = {}
  for _, s in ipairs(GV.AllBagSets()) do now[s.id] = s end
  for id, rule in pairs(tabs) do
    if not now[id] then pcall(R.Unregister, R, rule.id); tabs[id] = nil end
  end
  for id, s in pairs(now) do
    local rule = tabs[id]
    if not rule or rule.title ~= s.name or rule.icon ~= s.iconTexture then
      if rule then pcall(R.Unregister, R, rule.id) end -- (the same table again: it stays the open tab)
      rule = rule or { id = "oneforall#" .. id, filter = function(_, _, _, _, info)
        if not tabs[id] then return true end -- (deleted while its tab is open: everything, not an empty bag)
        for _, x in ipairs(GV.BagSets(type(info) == "table" and FLT.Str(info.hyperlink) or nil) or {}) do if x.id == id then return true end end
        return false
      end }
      rule.title, rule.icon = s.name, s.iconTexture
      tabs[id] = rule
      pcall(R.Register, R, rule)
    end
  end
end

-- EllesmereUI Bags (6.20.0-beta7, Discord pethrax 20.12.2026, "Planned" by the user): it replaces the bag frames with buttons of its
-- own, so none of our hooks reached them. Its public API (EUI_Bags.RegisterItemOverlayIcon(name, fn(btn, data)), read in its
-- EUI_Bags_Slots.lua 10.2.2) runs our painter for every slot it paints - bags, reagent bag and bank, grid and list -
-- with data = { bag, slot, info, itemLink } (placeholder slots: no item). As its notes ask: nothing is stored on its buttons (our
-- two textures live in a weak table of ours) and they hang on btn._textOverlay, the frame over the item icon. Only calls at run
-- time, nothing of EllesmereUI is shipped. The same marks as everywhere: the arrow top left, the gear-set shield bottom left.
local euiMarks = setmetatable({}, { __mode = "k" }) -- [their button] = { host, ofaUp, ofaSet }
local euiSeen = setmetatable({}, { __mode = "k" }) -- [their button] = the item ID it shows (GM.Glow)
local function markEUI(btn, data)
  if type(btn) ~= "table" then return end
  local host = btn._textOverlay or btn
  if type(host) ~= "table" or not host.CreateTexture then return end
  local link, info = nil, nil
  if type(data) == "table" then link, info = FLT.Str(data.itemLink), data.info end
  local id = itemID(link) or (type(info) == "table" and type(info.itemID) == "number" and info.itemID) or nil
  euiSeen[btn] = id or false
  local up, lighter = false, false
  if id and on() then up, lighter = isUpgrade(id, true, link) end
  local set = id and inSet(link) or false
  local m = euiMarks[btn]
  if m and m.host ~= host then -- (grid <-> list gave the button another overlay frame: our old textures stay hidden on the old one)
    if m.ofaUp then m.ofaUp:Hide() end
    if m.ofaSet then m.ofaSet:Hide() end
    m = nil
  end
  if not (up or set or m) then return end
  if not m then
    m = { host = host, CreateTexture = function(_, ...) return host:CreateTexture(...) end } -- (mark() makes its textures on the host)
    euiMarks[btn] = m
  end
  if up or m.ofaUp then upMark(m, 15, "TOPLEFT", 1, -1, up, lighter) end
  if set or m.ofaSet then mark(m, "ofaSet", "icon_set_mark", 13, "BOTTOMLEFT", 1, 1):SetShown(set) end
end
local eui, euiDue
local function hookEUIBags()
  local api = EUI_Bags
  if eui or type(api) ~= "table" or type(api.RegisterItemOverlayIcon) ~= "function" then return end
  if pcall(api.RegisterItemOverlayIcon, "OneForAll", markEUI) then eui = api end
end
-- its bags painted again (worn gear or the weights changed), only while they are open, once per burst
local function refreshEUI()
  if euiDue or not (eui and type(eui.RefreshInventory) == "function" and eui.IsVisible and eui:IsVisible()) then return end
  euiDue = true
  C_Timer.After(0.3, function()
    euiDue = false
    if eui.IsVisible and eui:IsVisible() then pcall(eui.RefreshInventory, eui) end
  end)
end

-- the game re-uses item buttons for other bags: mark again whenever a bag frame updates
local pending
-- Quest rewards (user 18.10.): a green arrow on reward and choice items that are an upgrade, in the quest giver's
-- window and in the quest log (both use QuestInfo); called after the game fills the rewards
local function questButtons()
  local list = {}
  -- quest giver: QuestInfoRewardsFrame; quest log (map details, Forever / modern): MapQuestInfoRewardsFrame
  for _, f in ipairs({ QuestInfoRewardsFrame, MapQuestInfoRewardsFrame }) do
    if f and f.RewardButtons then for _, b in ipairs(f.RewardButtons) do list[#list + 1] = b end end
  end
  for i = 1, 10 do
    for _, name in ipairs({ "QuestInfoRewardsFrameQuestInfoItem", "QuestInfoItem" }) do
      local b = _G[name .. i]; if b then list[#list + 1] = b end
    end
  end
  return list
end
-- Best sell price among the choices (6.0.3, user 02.11.; switch qol.questSellCoin): a gold coin at the top right of
-- the choice whose vendor price (times the count) is the highest - the arrow stays top left, both can show at once.
local retried
local function sellValue(link, count)
  if not link then return end
  local info = C_Item and C_Item.GetItemInfo or GetItemInfo
  local price = info and select(11, info(link))
  if price == nil then return nil, true end -- not cached yet
  return (tonumber(price) or 0) * math.max(1, tonumber(count) or 1)
end
local function markCoins(fromLog)
  local list, best, missing = {}, 0, false
  local want = FLT.QoL and FLT.QoL.Get("questSellCoin")
  for _, b in ipairs(questButtons()) do
    if want and b:IsShown() and b.type == "choice" then
      local link, count
      if fromLog then
        link = GetQuestLogItemLink and GetQuestLogItemLink("choice", b:GetID())
        count = GetQuestLogChoiceInfo and select(3, GetQuestLogChoiceInfo(b:GetID()))
      else
        link = GetQuestItemLink and GetQuestItemLink("choice", b:GetID())
        count = GetQuestItemInfo and select(3, GetQuestItemInfo("choice", b:GetID()))
      end
      local v, wait = sellValue(link, count)
      if wait then missing = true end
      if v then list[#list + 1] = { b, v }; if v > best then best = v end end
    elseif b.ofaCoin then b.ofaCoin:Hide() end
  end
  for _, e in ipairs(list) do
    local b, top = e[1], #list >= 2 and best > 0 and e[2] == best
    if top or b.ofaCoin then
      local icon = b.Icon or (b:GetName() and _G[b:GetName() .. "IconTexture"]) or b
      local t = b.ofaCoin
      if not t then
        t = b:CreateTexture(nil, "OVERLAY", nil, 7); t:SetSize(14, 14); FLT.SetTex(t, "Interface\\MoneyFrame\\UI-GoldIcon")
        b.ofaCoin = t
      end
      t:ClearAllPoints(); t:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -1); t:SetShown(top and true or false)
    end
  end
  -- item data that was not there yet: once more a moment later
  if missing and not retried then retried = true; C_Timer.After(0.5, function() markCoins(fromLog) end) else retried = false end
end

local function markQuest()
  local active = on()
  local fromLog = QuestInfoFrame and QuestInfoFrame.questLog
  pcall(markCoins, fromLog)
  for _, b in ipairs(questButtons()) do
    local up, lighter = false, false
    if active and b:IsShown() and b.type then
      local link
      if fromLog and GetQuestLogItemLink then link = GetQuestLogItemLink(b.type, b:GetID())
      elseif GetQuestItemLink then link = GetQuestItemLink(b.type, b:GetID()) end
      up, lighter = isUpgrade(itemID(link), nil, link)
    end
    if up or b.ofaUp then
      local icon = b.Icon or (b:GetName() and _G[b:GetName() .. "IconTexture"]) or b
      local t = upMark(b, 16, "TOPLEFT", 0, 0, up, lighter)
      t:ClearAllPoints(); t:SetPoint("TOPLEFT", icon, "TOPLEFT", 1, -1)
    end
  end
end

local function later()
  if pending then return end
  pending = true
  C_Timer.After(0.3, function() pending = false; GM.RefreshBags() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_LOGIN" then
    self:UnregisterEvent("PLAYER_LOGIN")
    for _, f in ipairs(rollFrames()) do f:HookScript("OnShow", decorateRoll) end
    if ContainerFrame_Update then hooksecurefunc("ContainerFrame_Update", markBag) end
    for _, f in ipairs(bagFrames()) do
      if f.UpdateItems then hooksecurefunc(f, "UpdateItems", markBag) end
      f:HookScript("OnShow", markBag)
    end
    hookBaganator()
    hookBagnon()
    if type(Bagnon) == "table" and Bagnon.Rules then
      C_Timer.After(0, function() -- (its rules are ready after its own login work)
        FLT.SafeCall("Bagnon tabs", bagnonTabs)
        if FLT.GearValue and FLT.GearValue.OnSets then FLT.GearValue.OnSets(bagnonTabs) end
      end)
    end
    hookEUIBags()
    if QuestInfo_Display then hooksecurefunc("QuestInfo_Display", markQuest) end
    -- worn gear or item data changed: the visible bags again (debounced)
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED"); self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    return
  end
  if event == "PLAYER_EQUIPMENT_CHANGED" and FLT.TellSoon then FLT.TellSoon("UPGRADES_CHANGED") end
  if event == "PLAYER_EQUIPMENT_CHANGED" and baganator and baganator.RequestItemButtonsRefresh then
    pcall(baganator.RequestItemButtonsRefresh)
  end
  if event == "PLAYER_EQUIPMENT_CHANGED" then refreshEUI() end
  for _, f in ipairs(bagFrames()) do if f:IsShown() then later(); return end end
end)

-- other weights (spec picked in the Gear Planner): bags and Baganator again
function GM.Refresh()
  if FLT.TellSoon then FLT.TellSoon("UPGRADES_CHANGED") end -- (public API event, UI/Plugins.lua)
  GM.RefreshBags()
  for b in pairs(bagnonSeen) do if b:IsVisible() then markBagnon(b) end end
  if baganator and baganator.RequestItemButtonsRefresh then pcall(baganator.RequestItemButtonsRefresh) end
  refreshEUI()
end
if FLT.QoL and FLT.QoL.On then for _, k in ipairs({ "arrowTiers", "gearValue" }) do FLT.QoL.On(k, function() GM.Refresh() end) end end

-- Items lit up in the bags (6.23.0-beta12, user 28.12.2026: "mit dem selben highlight wie unser buff-reminder. muss aber in den taschen
-- addons funktionieren die wir unterstuetzen. bagnon, baganator, ellesmereui und blizzard"): the proc glow on a frame of ours over each
-- shown item button. get() -> { [item ID] = ... } (empty: over). Looked at twice a second only while it is on - whatever bag addon sorts or
-- re-uses its buttons is followed; off when the bags close, when nothing is left or when the bags stay closed for a minute.
local glowOf, glowGet, glowTicker, glowIDs, glowLit, glowEv = setmetatable({}, { __mode = "k" }), nil, nil, nil, 0, nil -- [host] = our frame on it
local function eachItem(fn) -- fn(the frame to glow on, item ID or nil) for every item button that is on screen
  for _, f in ipairs(bagFrames()) do
    if f:IsVisible() then -- (not IsShown: Baganator and EllesmereUI leave the game's bags "shown" under a hidden parent)
      for _, b in ipairs(buttonsOf(f)) do
        if b:IsVisible() then fn(b, getContainerItemID and getContainerItemID(b.GetBagID and b:GetBagID() or f:GetID(), b:GetID())) end
      end
    end
  end
  local skins = Baganator and Baganator.API and Baganator.API.Skins
  local ok, all = pcall(function() return skins and skins.GetAllFrames and skins.GetAllFrames() end)
  for _, d in ipairs(ok and type(all) == "table" and all or {}) do
    local b = d.regionType == "ItemButton" and d.region
    if b and b:IsVisible() and b.GetBagID and getContainerItemID then -- (another character's items: no bag)
      local bag, slot = b:GetBagID(), b:GetID()
      if type(bag) == "number" and type(slot) == "number" and slot > 0 then fn(b, getContainerItemID(bag, slot)) end
    end
  end
  for b in pairs(bagnonSeen) do
    if b:IsVisible() then fn(b, type(b.info) == "table" and not (b.IsCached and b:IsCached()) and b.info.itemID or nil) end
  end
  for b, id in pairs(euiSeen) do
    if b:IsVisible() then fn(type(b._textOverlay) == "table" and b._textOverlay.CreateTexture and b._textOverlay or b, id or nil) end
  end
end
local function paintGlow(ids) -- -> is any bag open, how many are lit
  local open, lit, n = false, {}, 0
  eachItem(function(host, id)
    open = true
    if id and ids[id] then
      local f = glowOf[host]
      if not f then
        f = CreateFrame("Frame", nil, host); f:SetPoint("CENTER"); glowOf[host] = f
      end
      f:SetSize(host:GetWidth(), host:GetHeight()); f:SetFrameLevel((host:GetFrameLevel() or 1) + 6)
      if not lit[f] then lit[f] = true; n = n + 1 end
    end
  end)
  for _, f in pairs(glowOf) do FLT.UI.Glow(f, lit[f] or false) end
  return open, n
end
function GM.Glowing() return glowGet ~= nil, glowLit end
-- a bag addon opens its own window (one that is loaded with its bags switched off never painted a button)
function GM.OtherBags() return Baganator ~= nil or next(bagnonSeen) ~= nil or next(euiSeen) ~= nil end
function GM.BagsOpen() local open = false; eachItem(function() open = true end); return open end
function GM.Glow(get)
  if glowTicker then glowTicker:Cancel(); glowTicker = nil end
  glowGet, glowIDs, glowLit = get, nil, 0
  if not glowEv then
    glowEv = CreateFrame("Frame")
    glowEv:SetScript("OnEvent", function() glowIDs = nil end) -- (get() again with the next look)
  end
  glowEv:UnregisterAllEvents()
  if not get then paintGlow({}); return end
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do glowEv:RegisterEvent(e) end
  local was, waited = false, 0
  local function tick()
    if glowGet ~= get then return end
    glowIDs = glowIDs or get()
    local open
    open, glowLit = paintGlow(glowIDs)
    if open then was = true else waited = waited + 1 end
    if next(glowIDs) == nil or was and not open or waited > 120 then GM.Glow(nil) end
  end
  glowTicker = C_Timer.NewTicker(0.5, function() FLT.SafeCall("GearMarks", tick) end)
  tick()
end

-- /ofa rolltest ---------------------------------------------------------------------
local TEST_ID = 999999
-- an example: a wishlist item, else an upgrade from the planner's data, else the worn chest
local function exampleItem()
  local wl = (FLT.Wishlist and FLT.Wishlist()) or (type(OneForAllCharDB) == "table" and OneForAllCharDB.wishlist) -- (6.7.0-beta5: FLT.Wishlist)
  if wl then
    for id in pairs(wl) do return id end
  end
  local idx = FLT.GearIndex and FLT.GearIndex() or {}
  for i = 1, math.min(#idx, 3000) do
    local e = idx[i]
    if GetItemInfo(e.id) and isUpgrade(e.id, true) then return e.id end
  end
  return GetInventoryItemID and GetInventoryItemID("player", 5)
end

function GM.RollTest()
  -- Forever has the modern container (GroupLootContainer_OpenNewFrame, checked in game 18.10.), Classic the old one
  local open = GroupLootContainer_OpenNewFrame or GroupLootFrame_OpenNewFrame
  if not open then FLT.Msg(L["This client has no loot roll window to test."]); return end
  local id = exampleItem()
  local name, link, quality, _, _, _, _, _, _, texture = GetItemInfo(id or 0)
  if not name then FLT.Msg(L["No example item yet - try again in a moment."]); return end
  local saved = { GetLootRollItemInfo, GetLootRollItemLink, GetLootRollTimeLeft, RollOnLoot, GetActiveLootRollIDs }
  local function restore()
    GetLootRollItemInfo, GetLootRollItemLink, GetLootRollTimeLeft, RollOnLoot = saved[1], saved[2], saved[3], saved[4]
    GetActiveLootRollIDs = saved[5]
  end
  GetLootRollItemInfo = function(r, ...)
    if r == TEST_ID then return texture, name, 1, quality, true, true, true, false end
    return saved[1](r, ...)
  end
  GetLootRollItemLink = function(r, ...) if r == TEST_ID then return link end return saved[2](r, ...) end
  GetLootRollTimeLeft = function(r, ...) if r == TEST_ID then return 60000 end return saved[3](r, ...) end
  -- the container drops rolls the game does not list as active
  if saved[5] then
    GetActiveLootRollIDs = function(...) local t = saved[5](...) or {}; t[#t + 1] = TEST_ID; return t end
  end
  RollOnLoot = function(r, ...)
    if r == TEST_ID then for _, f in ipairs(rollFrames()) do if f.rollID == TEST_ID then f:Hide() end end return end
    return saved[4](r, ...)
  end
  local ok = pcall(open, TEST_ID, 60000)
  local shown
  for _, f in ipairs(rollFrames()) do
    if f.rollID == TEST_ID and f:IsShown() then
      shown = f
      f:HookScript("OnHide", function(self) if self.rollID == TEST_ID then self.rollID = nil; restore() end end)
      -- the game's own item tooltip asks the server for the roll and stays empty for a test roll: show the item
      local icon = iconOf(f)
      if icon and not icon.ofaTestTip then
        icon.ofaTestTip = true
        icon:HookScript("OnEnter", function(self)
          if f.rollID == TEST_ID and f.ofaTestLink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(f.ofaTestLink); GameTooltip:Show()
          end
        end)
      end
      f.ofaTestLink = link
    end
  end
  if not (ok and shown) then restore(); FLT.Msg(L["The test roll window could not be opened."]); return end
  FLT.Msg(string.format(L["Test roll window with %s - the buttons only close it."], link))
end

-- /ofa questtest: opens the quest log at a quest of yours whose reward is an upgrade (else any gear reward), so the
-- arrows on quest rewards can be checked without a quest giver (user 18.10.)
function GM.QuestTest()
  -- Forever has the modern quest log (C_QuestLog.GetInfo / SetSelectedQuest, beta2 found no SelectQuestLogEntry)
  local CQ = C_QuestLog or {}
  local n = (CQ.GetNumQuestLogEntries and CQ.GetNumQuestLogEntries()) or (GetNumQuestLogEntries and GetNumQuestLogEntries()) or 0
  local function entry(i)
    if CQ.GetInfo then local info = CQ.GetInfo(i); if info then return info.title, info.isHeader, info.questID end return end
    local t, _, _, isHeader, _, _, _, qid = GetQuestLogTitle(i)
    return t, isHeader, qid
  end
  local function choose(i, qid)
    if CQ.SetSelectedQuest and qid then CQ.SetSelectedQuest(qid) elseif SelectQuestLogEntry then SelectQuestLogEntry(i) end
  end
  if not (GetQuestLogItemLink and (CQ.SetSelectedQuest or SelectQuestLogEntry) and (CQ.GetInfo or GetQuestLogTitle)) then
    FLT.Msg(L["This client's quest log cannot be read."]); return
  end
  local best, bestUp, title, bestQid
  for i = 1, n do
    local t, isHeader, qid = entry(i)
    if t and not isHeader then
      choose(i, qid)
      for _, kind in ipairs({ "choice", "reward" }) do
        local count = kind == "choice" and (GetNumQuestLogChoices and GetNumQuestLogChoices(qid) or 0) or (GetNumQuestLogRewards and GetNumQuestLogRewards(qid) or 0)
        for k = 1, count do
          local id = itemID(GetQuestLogItemLink(kind, k))
          local loc = id and select(4, GetItemInfoInstant(id))
          if loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc] then
            local up = isUpgrade(id)
            if not best or (up and not bestUp) then best, bestUp, title, bestQid = i, up, t, qid end
          end
        end
      end
      if bestUp then break end
    end
  end
  if not best then FLT.Msg(L["None of your quests has gear as a reward - accept one and try again."]); return end
  if QuestLog_SetSelection and QuestLogFrame then
    ShowUIPanel(QuestLogFrame); QuestLog_SetSelection(best)
  else
    choose(best, bestQid)
    if QuestMapFrame_OpenToQuestDetails and bestQid then QuestMapFrame_OpenToQuestDetails(bestQid)
    elseif ToggleQuestLog then ToggleQuestLog() end
  end
  FLT.Msg(string.format(bestUp and L["Quest log: %s - a reward is an upgrade, it should have a green arrow."] or L["Quest log: %s - no reward is an upgrade for you, so no arrow."], title))
end
