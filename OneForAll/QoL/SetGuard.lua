local _, FLT = ...
-- Quality of Life, SetGuard: gear sets in item tooltips, and a question before an item of a gear set is sold or destroyed (6.23.0-beta3,
-- user 27.12.2026: "ein Popup ... dass daran erinnert dass es in einem set ist und ob man es wirklich zerstoeren moechte").
-- Blizzard's bag and merchant code is never changed (taint): the pointed-at bag button only takes no right click for that moment, and an
-- own invisible frame lies over the merchant window while the cursor holds such an item. Whatever is sold another way (another addon, the
-- gamepad) is offered to be bought back.
-- Destroying: the game asks anyway - a note over its question names the set. Built when needed first.
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local itemInfo, useItem = P.itemInfo, P.useItem

-- "Shadow, Heal": the player's gear sets that hold this item, nil = none
function QoL.SetNames(link)
  local GV = FLT.GearValue
  local names = link and GV and GV.SetsOf and GV.SetsOf(link)
  return names and table.concat(names, ", ") or nil
end
local function guarded(link) return QoL.Get("setGuard") and QoL.SetNames(link) or nil end
QoL.GuardedSet = guarded
local function selling() -- the merchant's own page is open (not buyback)
  return type(MerchantFrame) == "table" and MerchantFrame:IsShown() and (MerchantFrame.selectedTab or 1) == 1
end
local function atMerchant() return type(MerchantFrame) == "table" and MerchantFrame:IsShown() end
-- bought with tokens and still refundable: the game asks itself (the same test as its ContainerFrame_GetExtendedPriceString)
local function refundable(bag, slot, worn)
  local get = C_Container and C_Container.GetContainerItemPurchaseInfo
  local i = get and bag and slot and get(bag, slot, worn and true or false)
  return type(i) == "table" and ((i.money or 0) > 0 or (i.itemCount or 0) > 0 or (i.currencyCount or 0) > 0)
end
-- our own sale after "Yes": the hook on UseContainerItem below leaves it alone; nothing while a spell waits for its target (it would hit the item)
local ours = false
local function targeting() return SpellIsTargeting and SpellIsTargeting() and true or false end
local function sell(bag, slot)
  if targeting() then return end
  ours = true
  local ok, err = pcall(useItem, bag, slot)
  ours = false
  if not ok then error(err, 0) end
end
local function ask(link, names, onYes)
  FLT.UI.Confirm(string.format(L["%s is in your gear set: %s. Do you really want to sell it?"], link, names), onYes, L["Sell"])
end

-- Disenchant waits for its item (6.23.0-beta9, user 28.12.2026: "ausserdem auch an entzaubern denken")
local DISENCHANT = 13262
local function disenchanting()
  if not targeting() then return false end
  local is = (C_Spell and C_Spell.IsCurrentSpell) or IsCurrentSpell
  return is and is(DISENCHANT) and true or false
end

-- a click on a bag item -------------------------------------------------------------------------------------------------------------
-- 6.23.0-beta10 (user 28.12.2026, Baganator): an invisible frame over the bag button (beta3 - beta9) does NOT hold a click back in this
-- client - it was shown, 20 levels above the button, and the button still got the click. So the button itself takes no right click
-- (RegisterForClicks) while the mouse is on a gear set item at a merchant, and no click at all while Disenchant waits for its item; its
-- OnMouseUp / OnMouseDown, which come anyway, ask. Only while the mouse is on it: put back when it leaves. No field of the button is touched (taint).
local armed, cur = nil, {} -- armed: "sell" / "de", what is held back on cur.owner
local why -- why the last pointed-at item was not held back (for the error log, see used)
local function modifier() return (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) or (IsAltKeyDown and IsAltKeyDown()) end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function wanted(kind) return kind == "de" and disenchanting() or kind == "sell" and selling() and not targeting() end
local freeDe -- { bag, slot, link, until }: "Yes" to disenchanting this one
local function isFree(bag, slot, link)
  return freeDe ~= nil and freeDe[4] > GetTime() and freeDe[1] == bag and freeDe[2] == slot and freeDe[3] == link
end
local function clicks(o, kind)
  if kind == "sell" then o:RegisterForClicks("LeftButtonUp")
  elseif kind == "de" then o:RegisterForClicks(); o:RegisterForDrag(); return -- (a drag begins with a left click there)
  else o:RegisterForClicks("LeftButtonUp", "RightButtonUp") end -- as ContainerFrameItemButtonTemplate has them
  o:RegisterForDrag("LeftButton")
end
-- the button still shows that slot (a bag addon sorts anew and gives its buttons other items)
local function still(o) return o:GetBagID() == cur.bag and o:GetID() == cur.slot end
local watch
local function disarm()
  if not armed then return end
  armed = nil; watch:Hide()
  clicks(cur.owner)
end
local hooked = setmetatable({}, { __mode = "k" }) -- the buttons whose OnMouseUp we listen to
-- beta11 (user 28.12.2026: held back, but no question for Disenchant): asked when the button goes DOWN - the press may already end the spell's
-- waiting, and with it "armed", before the button is let go. The watch below looks at the mouse button too. One question per press.
local deAsked = false -- this press has its question
local function askDe()
  local bag, slot, link = cur.bag, cur.slot, cur.link
  local names = not deAsked and itemInfo(bag, slot) == link and guarded(link)
  if not names then return end
  deAsked = true
  -- the spell only goes on with the player's own click: after "Yes" this one item is free for a moment
  FLT.UI.Confirm(string.format(L["%s is in your gear set: %s. Do you really want to disenchant it?"], link, names), function()
    freeDe = { bag, slot, link, GetTime() + 30 }
    if armed == "de" then disarm() end
    if FLT.Msg then FLT.Msg(string.format(L["You can disenchant %s now: click it with Disenchant once more."], link)) end
  end, L["Disenchant"])
end
local function held(self) return armed and cur.owner == self and not watch.open and self:IsMouseOver() and still(self) end
local function mouseDown(self, button)
  if cur.owner == self then deAsked = false end
  if held(self) and armed == "de" and (button == "LeftButton" or button == "RightButton") then askDe() end
end
local function mouseUp(self, button)
  if not held(self) then return end
  if armed == "de" then -- (pressed before the button was held back: asked now)
    if button == "LeftButton" or button == "RightButton" then askDe() end
    return
  end
  if button ~= "RightButton" then return end
  local bag, slot, link = cur.bag, cur.slot, cur.link
  local names = itemInfo(bag, slot) == link and guarded(link)
  if names then ask(link, names, function() if selling() and itemInfo(bag, slot) == link then sell(bag, slot) end end) end
end
local function pressed() return IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) and true or false end
local function arm(o, kind)
  if not watch then
    watch = CreateFrame("Frame"); watch:Hide()
    watch:SetScript("OnUpdate", function(self) -- runs only while a button is held back; clicks with a modifier belong to the button
      local b = cur.owner
      local down = pressed()
      if armed == "de" and not self.open and down and not self.down and still(b)
        and (b.IsMouseMotionFocus and b:IsMouseMotionFocus() or not b.IsMouseMotionFocus and b:IsMouseOver()) then FLT.SafeCall("SetGuard", askDe) end
      self.down = down
      if not down then deAsked = false
      elseif armed == "de" and deAsked then return end -- (held back until the button is let go, or that click would still count)
      if not (armed and b:IsVisible() and b:IsMouseOver() and wanted(armed) and still(b)) or itemInfo(cur.bag, cur.slot) ~= cur.link then disarm(); return end
      local open = modifier() and true or false
      if open ~= self.open then self.open = open; clicks(b, not open and armed or nil) end
    end)
  end
  if not hooked[o] then
    hooked[o] = true
    o:HookScript("OnMouseDown", function(...) FLT.SafeCall("SetGuard", mouseDown, ...) end)
    o:HookScript("OnMouseUp", function(...) FLT.SafeCall("SetGuard", mouseUp, ...) end)
  end
  armed = kind; watch.open = modifier() and true or false; watch.down = pressed()
  if not watch.down then deAsked = false end
  if not watch.open then clicks(o, kind) end
  watch:Show()
end
local function overBagItem(tt, bag, slot)
  local kind = QoL.Get("setGuard") and (wanted("de") and "de" or wanted("sell") and "sell") or nil
  if armed == "de" and deAsked and pressed() then return end -- (see the watch)
  if armed then -- (the tooltip is set again several times a second: the same item stays as it is)
    if armed == kind and cur.bag == bag and cur.slot == slot and cur.owner == tt:GetOwner() and itemInfo(bag, slot) == cur.link then return end
    disarm()
  end
  if not kind then why = "not at a merchant"; return end -- (only buttons made as Blizzard's bag buttons are: their clicks are known)
  local o = tt.GetOwner and tt:GetOwner()
  if not (o and o.IsMouseOver and o:IsMouseOver()) then why = "owner not under the mouse"; return end
  if (o:GetWidth() or 0) > 80 or (o:GetHeight() or 0) > 80 or not (o.RegisterForClicks and o.GetBagID and o.OnModifiedClick) then why = "owner is no bag button"; return end
  if inCombat() and o.IsProtected and o:IsProtected() then why = "protected button in combat"; return end
  local link, _, _, noValue = itemInfo(bag, slot)
  if not link or (noValue and kind == "sell") or (kind == "de" and isFree(bag, slot, link)) or not guarded(link) then why = "item not guarded"; return end
  if kind == "sell" and refundable(bag, slot) then why = "refundable"; return end
  why = nil
  cur.owner, cur.bag, cur.slot, cur.link = o, bag, slot, link
  arm(o, kind)
end

-- the second net: a guarded item was used without our question (another addon, a gamepad, a click that got past the frame) -------------
-- sold: { link, bag, slot, when, seller } still to be looked for among the buyback items; offer: found there, the question not answered yet
-- (several sold one after the other, another addon's auto sell: one question with all of them)
local sold, offer, last = {}, {}, nil -- last = { link, names, when }: the guarded item used last
local logged, looks, looking, offerText, replaced = false, 0, false, nil, false
local function buyback(links, buy) -- -> the ones that are there, the others; buy: take them back (from the end: the list moves up)
  local left, found = {}, {}
  for i, l in ipairs(links) do left[i] = l end
  local same = FLT.GearValue and FLT.GearValue.SameItem or function(x, y) return x == y end
  for i = tonumber(GetNumBuybackItems and GetNumBuybackItems()) or 0, 1, -1 do
    local l = FLT.Str(GetBuybackItemLink and GetBuybackItemLink(i))
    for k, want in ipairs(left) do
      if l and same(l, want) then found[#found + 1] = want; table.remove(left, k); if buy then BuybackItem(i) end break end
    end
  end
  return found, left
end
local function question() -- "ours", "other" or nil: what the addon's question window shows
  local f = _G.OneForAllConfirm
  if not (type(f) == "table" and f:IsShown()) then return nil end
  return offerText and f.text:GetText() == offerText and "ours" or "other"
end
local lookSoon -- below
local function look()
  if #sold == 0 and #offer == 0 then return end
  if not atMerchant() then -- (closed at once: asked at the next one; used elsewhere - put on, banked - is no sale)
    for i = #sold, 1, -1 do if not sold[i].seller then table.remove(sold, i) end end
    if question() == "ours" then _G.OneForAllConfirm:Hide(); replaced = true end
    return
  end
  local q = question()
  if q == "other" then replaced = true; lookSoon(); return end -- (another question first)
  if offerText and not q then
    if not replaced then offer = {} end -- closed: not wanted
    offerText = nil
  end
  local links = {}
  for i, e in ipairs(sold) do links[i] = e.link end
  local all = {}
  for _, l in ipairs(offer) do all[#all + 1] = l end
  for _, l in ipairs(links) do all[#all + 1] = l end
  local found = buyback(all)
  local _, missing = buyback(links)
  local open = {}
  for _, l in ipairs(missing) do
    for i, e in ipairs(sold) do if e.link == l then open[#open + 1] = table.remove(sold, i); break end end
  end
  looks = looks + 1
  sold = looks < 5 and open or {} -- (the server is slower with many)
  offer = found
  if #offer > 0 then
    local text = string.format(L["Sold from your gear set: %s. Buy it back?"], table.concat(offer, ", "))
    if text ~= offerText then
      offerText, replaced = text, false
      FLT.UI.Confirm(text, function()
        local links2 = offer
        sold, offer, offerText = {}, {}, nil
        if atMerchant() then buyback(links2, true) end
      end, L["Buy back"])
    end
    lookSoon() -- (as long as the question is open)
  else
    if question() == "ours" then _G.OneForAllConfirm:Hide() end -- (bought back by hand)
    offerText = nil
    if #sold > 0 then lookSoon() end
  end
end
lookSoon = function() -- (0.7 s: the server answers first)
  if looking then return end
  looking = true
  C_Timer.After(0.7, function() looking = false; FLT.SafeCall("SetGuard", look) end)
end
local function used(bag, slot)
  last = nil
  if ours or not QoL.Get("setGuard") then return end
  local link = itemInfo(bag, slot)
  local names = link and not isFree(bag, slot, link) and guarded(link)
  if not names then return end
  last = { link, names, GetTime() }
  if targeting() then return end
  for _, e in ipairs(sold) do if e.bag == bag and e.slot == slot and e.link == link and GetTime() - e.when < 3 then return end end -- (twice before the server answered)
  -- (an addon that sells as soon as the merchant opens does so before his window is there: looked at in a moment)
  sold[#sold + 1] = { link = link, bag = bag, slot = slot, when = GetTime(), seller = selling() }
  looks = 0
  if selling() and not logged and FLT.LogError then -- (once a session, into /ofa errors: why the question did not come)
    logged = true
    FLT.LogError("SetGuard", "used at a merchant without a question: " .. tostring(why) .. ", held back: " .. tostring(armed)
      .. (cur.bag == bag and cur.slot == slot and " (this item)" or " (another item)") .. ", button " .. tostring(cur.owner and cur.owner.GetDebugName and cur.owner:GetDebugName()))
  end
  lookSoon()
end
if hooksecurefunc and C_Container and C_Container.UseContainerItem then
  hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot) FLT.SafeCall("SetGuard", used, bag, slot) end)
end
-- Disenchant already runs (a macro, another addon): it can still be stopped
local function castStart(spell)
  if FLT.IsSecret(spell) or spell ~= DISENCHANT or not last or GetTime() - last[3] > 1 then return end
  if QoL.Warn then QoL.Warn(string.format(L["%s is in your gear set: %s. Press Escape to stop disenchanting!"], last[1], last[2])) end
  last = nil
end

-- the item dropped on the merchant ---------------------------------------------------------------------------------------------------
-- (on both pages of the window: Blizzard's PickupMerchantItem(0) sells from the buyback page too)
local cover
local function cursorAt() -- where the item on the cursor comes from: bag, slot / nil, worn slot
  local at = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
  if not at then return nil end
  if at.IsBagAndSlot and at:IsBagAndSlot() then return at:GetBagAndSlot() end
  if at.IsEquipmentSlot and at:IsEquipmentSlot() then return nil, at:GetEquipmentSlot() end
end
local function cursorItem()
  if not GetCursorInfo then return nil end
  local kind, _, link = GetCursorInfo()
  return kind == "item" and FLT.Str(link) or nil
end
local function coverMerchant()
  local link = QoL.Get("setGuard") and atMerchant() and cursorItem()
  if link then
    local bag, slot = cursorAt()
    if refundable(bag or (slot and 0), slot, not bag) then link = nil end
  end
  if not (link and guarded(link)) then if cover then cover:Hide() end return end
  if not cover then
    cover = CreateFrame("Frame", nil, UIParent); cover:EnableMouse(true)
    local function dropped()
      local l = cursorItem()
      local names = l and guarded(l)
      if not names then cover:Hide(); return end
      -- back to its place first, so "Cancel" leaves nothing on the cursor
      local bag, slot = cursorAt()
      if slot and ClearCursor then ClearCursor() end
      ask(l, names, function()
        if not atMerchant() then return end
        if bag then
          if itemInfo(bag, slot) == l then sell(bag, slot) end
        elseif slot then
          if FLT.Str(GetInventoryItemLink("player", slot)) == l then PickupInventoryItem(slot); if cursorItem() == l then PickupMerchantItem(0) end end
        elseif cursorItem() == l then PickupMerchantItem(0) end
      end)
    end
    cover:SetScript("OnMouseUp", dropped); cover:SetScript("OnReceiveDrag", dropped)
  end
  cover:ClearAllPoints(); cover:SetAllPoints(MerchantFrame)
  cover:SetFrameStrata(MerchantFrame:GetFrameStrata()); cover:SetFrameLevel(math.min(9999, (MerchantFrame:GetFrameLevel() or 1) + 200))
  cover:Show()
end

-- destroying --------------------------------------------------------------------------------------------------------------------------
local ASKS = { "DELETE_ITEM", "DELETE_GOOD_ITEM", "DELETE_QUEST_ITEM", "DELETE_GOOD_QUEST_ITEM", "DELETE_GOOD_ITEM_GAMEPAD" }
local note
local function deleteNote(guid) -- (guid: destroyed with the gamepad, nothing on the cursor)
  local link = cursorItem()
  if not link and guid and C_Item and C_Item.GetItemLinkByGUID then link = FLT.Str(C_Item.GetItemLinkByGUID(guid)) end
  local names = link and guarded(link)
  if not names or not StaticPopup_Visible then return end
  local dialog, which
  for _, w in ipairs(ASKS) do
    local name, d = StaticPopup_Visible(w)
    d = type(d) == "table" and d or (name and _G[name])
    if d then dialog, which = d, w; break end
  end
  if not dialog then return end
  if not note then
    note = CreateFrame("Frame", nil, UIParent); note:SetFrameStrata("FULLSCREEN_DIALOG"); note:SetWidth(320)
    FLT.UI.FramedPanel(note)
    note.text = FLT.NewFS(note, nil, "OVERLAY", "GameFontNormal"); note.text:SetPoint("CENTER"); note.text:SetWidth(296)
    note:SetScript("OnUpdate", function(self) -- only while the game's question is up
      if not self.dialog:IsShown() or self.dialog.which ~= self.which then self:Hide() end
    end)
  end
  note.dialog, note.which = dialog, dialog.which
  note.text:SetText(string.format(L["This item is in your gear set: %s"], names))
  note:SetHeight((note.text:GetStringHeight() or 14) + 24)
  note:ClearAllPoints(); note:SetPoint("BOTTOM", dialog, "TOP", 0, 4)
  note:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "DELETE_ITEM_CONFIRM", "CURSOR_CHANGED", "MERCHANT_SHOW", "MERCHANT_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_START", "player") end
ev:SetScript("OnEvent", function(_, event, _, _, spell, _, guid)
  if event == "UNIT_SPELLCAST_START" then castStart(spell); return end
  if event == "MERCHANT_SHOW" and #sold + #offer > 0 then looks = 0; lookSoon() end
  if event == "DELETE_ITEM_CONFIRM" then
    if QoL.Get("setGuard") then C_Timer.After(0, function() deleteNote(guid) end) end -- (after the game opened its question)
  elseif event == "MERCHANT_CLOSED" then
    disarm()
    if cover then cover:Hide() end
  elseif QoL.Get("setGuard") or cover then
    if event == "MERCHANT_SHOW" then C_Timer.After(0, coverMerchant) else coverMerchant() end -- (the window opens after the event)
  end
end)
if hooksecurefunc and type(GameTooltip) == "table" and GameTooltip.SetBagItem then
  hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot) FLT.SafeCall("SetGuard", overBagItem, tt, bag, slot) end)
end
QoL._guard = { over = overBagItem, cover = coverMerchant, note = deleteNote, cast = castStart, event = function(e) ev:GetScript("OnEvent")(ev, e) end,
  get = function() return armed, cover, note, watch end } -- (tests)
