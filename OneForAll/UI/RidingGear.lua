local _, FLT = ...
local UI, GV, GS = FLT.UI, FLT.GearValue, FLT.GearSwitch
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Gear Sets > Riding gear (6.24.0-beta2, user 28.12. / 29.12.2026): single items (two trinkets, gloves, boots) that go on while the
-- character is mounted; what was worn before comes back afterwards. Nothing picked = off. Real mounts only, no travel form / ghost wolf.
-- Own code; the idea is known from several addons (Outfitter, ItemRack).
-- OneForAllCharDB.riding = { items = { [slot] = item string }, inside = true: also in dungeons, raids and battlegrounds,
--   back = { [slot] = { on = the riding item put on, was = the item under it, false = the slot was empty } } while something is on }
-- `back` is saved, so a /reload or logout on the mount loses nothing. A gear set put on while riding goes UNDER the riding items: its
-- items become `was` (RG.Take, forced = true: `was` was never worn, so it has to go on even when the riding item is off already).
-- What counts as worn for the Gear Value, the planner, the Gear Score, the sets and the saved character is the item UNDER the riding
-- item: RG.Under(slot), read by FLT.WornLink and FLT.Who (Characters.lua).
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local RG = {}
FLT.RidingGear = RG
local SLOTS = { 13, 14, 10, 8 }
local PARTNER = { [13] = 14, [14] = 13 }
local INSIDE = { party = true, raid = true, pvp = true, arena = true }

local function db()
  local d = type(OneForAllCharDB) == "table" and OneForAllCharDB.riding
  return type(d) == "table" and type(d.items) == "table" and d or nil
end
-- the item really worn -> its item string or nil; 2nd: true while the game has not loaded it yet
local function worn(slot)
  local l = GetInventoryItemLink and FLT.Str(GetInventoryItemLink("player", slot))
  l = l and l:match("item:[%-%d:]+")
  return l, not l and GetInventoryItemID and GetInventoryItemID("player", slot) ~= nil or false
end
-- the very same item with its enchant (gloves with a riding enchant beside the same gloves without it)
local function ident(l) return l and (tostring(GV.ItemSig(l)) .. "/" .. (l:match("item:%d+:(%d*)") or ""):gsub("^0$", "")) or nil end
local C = C_Container
-- an item in the bags -> bag, place, locked (still on its way); only = no other enchant than this one's
local function find(str, only)
  local slots, link = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots, (C and C.GetContainerItemLink) or _G.GetContainerItemLink
  local want = ident(str)
  for pass = 1, only and 1 or 2 do -- first exactly this one, then the same item with another enchant
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
      for i = 1, tonumber(slots(bag)) or 0 do
        local l = FLT.Str(link(bag, i))
        if l and (pass == 1 and ident(l:match("item:[%-%d:]+")) == want or pass == 2 and GV.SameItem(l, str)) then
          local info = C and C.GetContainerItemInfo and C.GetContainerItemInfo(bag, i)
          return bag, i, type(info) == "table" and info.isLocked or false
        end
      end
    end
  end
end
-- (the same item with another enchant is the riding one too - enchanted while riding - unless that lies in the bags)
local function isOn(b, w)
  if not w then return false end
  local i = ident(w)
  return i == ident(b.on) or (GV.SameItem(w, b.on) and not (b.was and i == ident(b.was)) and not find(b.on, true))
end
-- the item under a riding item: its string, false = the slot was empty, nil = no riding item on that slot
function RG.Under(slot)
  local d = db()
  local b = d and d.back and d.back[slot]
  if b and isOn(b, (worn(slot))) then return b.was end
end
-- is this a riding item, or one that waits in the bags for the end of the ride? (GV.InSet: bag mark, question before selling)
function RG.Has(link)
  local d = db()
  if not d or type(link) ~= "string" then return false end
  for _, slot in ipairs(SLOTS) do
    local b = d.back and d.back[slot]
    if d.items[slot] and GV.SameItem(d.items[slot], link) or b and b.was and GV.SameItem(b.was, link) then return true end
  end
  return false
end

-- [slot] = { when, the item put there (false = taken off) }: the game answers later, until then the old one reads as worn
local moved = {}
local function fresh(slot, w)
  local m = moved[slot]
  return m ~= nil and GetTime() - m[1] < 3 and not (w == nil and not m[2] or w and m[2] and GV.SameItem(w, m[2]) and (ident(w) == ident(m[2]) or not find(m[2], true)))
end
-- an item from the bags onto a slot -> true, "locked" or false (not there)
local function place(slot, str, only)
  local bag, i, busy = find(str, only)
  if not bag then return false end
  if busy then return "locked" end
  ;((C and C.PickupContainerItem) or _G.PickupContainerItem)(bag, i); PickupInventoryItem(slot)
  if ClearCursor then ClearCursor() end
  moved[slot] = { GetTime(), str }
  return true
end
-- a worn item into a free place of a normal bag -> false when there is none
local function takeOff(slot)
  local free = (C and C.GetContainerNumFreeSlots) or _G.GetContainerNumFreeSlots
  for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
    local n, family = free(bag)
    if (tonumber(n) or 0) > 0 and (tonumber(family) or 0) == 0 then
      PickupInventoryItem(slot)
      if bag == 0 then PutItemInBackpack()
      else PutItemInBag((C and C.ContainerIDToInventoryID and C.ContainerIDToInventoryID(bag)) or ContainerIDToInventoryID(bag)) end
      if ClearCursor then ClearCursor() end
      moved[slot] = { GetTime(), false }
      return true
    end
  end
  return false
end
-- picked as riding gear? (the groups of the bag addons: without the own gear that only waits in the bags)
function RG.Picked(link)
  local d = db()
  for _, slot in ipairs(d and type(link) == "string" and SLOTS or {}) do
    if d.items[slot] and GV.SameItem(d.items[slot], link) then return true end
  end
  return false
end
function RG.Any() local d = db(); return d ~= nil and next(d.items) ~= nil end
local function locked(slot) return IsInventoryItemLocked and IsInventoryItemLocked(slot) or false end

local function riding(d)
  if not (IsMounted and IsMounted()) or (UnitOnTaxi and UnitOnTaxi("player")) then return false end
  if d.inside or not IsInInstance then return true end
  local inside, kind = IsInInstance()
  return not (inside and INSIDE[kind])
end

local state, putting, tries, told, notBefore = false, false, 0, false, 0 -- told: "bags are full" was said for this ride
local waiting, check = false, nil
local function soon(sec) -- one timer, only while something waits
  if waiting then return end
  waiting = true
  C_Timer.After(sec, function() waiting = false; FLT.SafeCall("RidingGear", check) end)
end
-- where a riding item is: "here" (worn or in the bags), "bank" (as of the last visit) or "none"; its enchant counts first
local function where(slot, l)
  local id, p = tonumber(l:match("item:(%d+)")), PARTNER[slot]
  if ident((worn(slot))) == ident(l) or p and ident((worn(p))) == ident(l) or find(l, true) then return "here" end
  local n = FLT.ItemCount(id)
  if FLT.bankItems and FLT.bankItems[id] or FLT.ItemCount(id, true) > n then return "bank" end
  return n > 0 and "here" or "none"
end
-- (an item in the bank may not be loaded yet: our own list of names then)
local function nameOf(l)
  local id = tonumber(l:match("item:(%d+)"))
  return select(2, GetItemInfo(l)) or (type(FLT.ITEM_NAMES) == "string" and FLT.ITEM_NAMES:match("\n" .. tostring(id) .. "\t([^\n]+)")) or ("item " .. tostring(id))
end
-- said once for an item, again only after it was there meanwhile
local missed = {}
local function tellMissing(d)
  for _, slot in ipairs(SLOTS) do
    local l = d.items[slot]
    local b = d.back and d.back[slot]
    local at = l and (b and isOn(b, (worn(slot))) and "here" or where(slot, l)) -- (the same item with another enchant went on instead)
    if at == "here" then missed[ident(l)] = nil
    elseif at and not missed[ident(l)] then
      missed[ident(l)] = true
      FLT.Msg(string.format(at == "bank" and L["Riding gear: %s is in the bank and was not put on."] or L["Riding gear: %s is not in your bags and was not put on."],
        nameOf(l)))
    end
  end
end
-- -> true while another pass is needed
local function putOn(d)
  local again = false
  for _, slot in ipairs(SLOTS) do
    local item, w, loading = d.items[slot], worn(slot)
    local b, p = d.back and d.back[slot], PARTNER[slot]
    if item and not (w and ident(w) == ident(item)) and not (b and isOn(b, w)) and not (p and ident((worn(p))) == ident(item)) then
      if loading or locked(slot) then again = true
      else
        local ok = place(slot, item, w and GV.SameItem(w, item))
        if ok == true then
          d.back = d.back or {}
          d.back[slot] = { on = item, was = b and b.forced and b.was or not (b and b.forced) and w or false, forced = b and b.forced }
        end
        again = again or ok ~= false
      end
    end
  end
  return again
end
-- offOnly: on the mount, only what did not go on
local function putBack(d, offOnly)
  local again, full, gone = false, 0, nil
  for _, slot in ipairs(SLOTS) do
    local b, p = d.back[slot], PARTNER[slot]
    local w, loading = worn(slot)
    local on = b and isOn(b, w)
    if not b or (on and offOnly) then -- nothing to do
    elseif loading or locked(slot) then again = true
    elseif not on and (b.was and ident(w) == ident(b.was) or not b.was and not w) then
      if fresh(slot, w) then again = true else d.back[slot] = nil end -- it is back (or the riding item is still on its way)
    elseif not on and p and not d.back[p] and isOn(b, (worn(p))) then
      d.back[p], d.back[slot] = b, nil; again = true -- the player moved the riding trinket to the other slot
    elseif not on and not b.forced then d.back[slot] = nil -- the player put something else there
    elseif not b.was then again = true; if not takeOff(slot) then full = full + 1 end
    else
      again = true
      if place(slot, b.was) == false then
        if p and GV.SameItem((worn(p)), b.was) then
          -- it is in the other trinket slot now: only the riding item goes. Wait first: there it may be riding gear itself, or a set just put
          -- on is still moving it
          if tries > 6 then b.was = false end
        else gone = gone or {}; gone[slot] = b.was end
      end
    end
  end
  return again, full, gone
end
check = function()
  local d = db()
  if not d then return end
  local on = riding(d)
  if next(d.items) == nil and not d.back then state, putting = on, false; return end
  if GetTime() < notBefore then soon(1); return end
  if on ~= state then state, putting, tries = on, on, 0; if on then told = false end end
  if not putting and (on or not d.back) then return end
  if GS.Busy() then soon(1); return end
  tries = tries + 1
  -- (right after the login nothing may be readable yet: an empty slot would be remembered)
  if not (GetInventoryItemID("player", 5) or GetInventoryItemID("player", 7) or GetInventoryItemID("player", 16)) and tries < 5 then soon(1); return end
  if on then
    putting = tries < 5 and putOn(d) or d.back ~= nil and tries < 10 and putBack(d, true)
    if d.back and next(d.back) == nil then d.back = nil end
    if putting then soon(0.7) else tellMissing(d) end
    return
  end
  local again, full, gone = putBack(d)
  if next(d.back) == nil then
    d.back = nil
    -- a set put on a moment ago: an item it needed for the other trinket slot may only be free now (RG.after = { set, when })
    local a = RG.after
    RG.after = nil
    if a and GetTime() - a[2] < 20 then GV.EquipRest(a[1]) end
    return
  end
  if again and tries < 10 then soon(tries < 5 and 0.7 or 2); return end
  -- not possible: said once, tried again after the next ride / fight / loading screen
  if full > 0 and not told then told = true; FLT.Msg(string.format(L["%d item(s) could not be taken off: your bags are full."], full)) end
  for slot, str in pairs(gone or {}) do
    FLT.Msg(string.format(L["%s is not in your bags: the riding gear stays on."], nameOf(str)))
    d.back[slot] = nil
  end
  if next(d.back) == nil then d.back = nil end
end
-- a gear set is put on (GV.EquipSet) and a riding item is on this slot, or on its way there or back: the set's item goes under it.
-- -> true = nothing to do for the set here, "missing" = the character does not have the set's item, nil = no riding item
function RG.Take(slot, want)
  local d = db()
  local b = d and d.back and d.back[slot]
  if not b then return nil end
  local w = worn(slot)
  if not (isOn(b, w) or locked(slot) or fresh(slot, w)) then d.back[slot] = nil; return nil end
  if want and ident(want) == ident(b.on) then d.back[slot] = nil; return true end -- the set holds the riding item itself
  if not want then b.was, b.forced = false, true
  elseif not (b.was and GV.SameItem(want, b.was)) then
    local p = PARTNER[slot]
    if not find(want) and not GV.SameItem((worn(slot)), want) and not (p and GV.SameItem((worn(p)), want)) then return "missing" end
    b.was, b.forced = want, true
  end
  if not state then tries = 0; soon(0.7) end
  return true
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if not db() then return end
  if event == "PLAYER_ENTERING_WORLD" then notBefore = GetTime() + 3 end
  tries = 0
  soon(0.3)
end)

function RG.Item(slot) local d = db(); return d and d.items[slot] or nil end
function RG.Inside() local d = db(); return d and d.inside or false end
-- link = nil: nothing for this slot
function RG.Set(slot, link)
  if type(OneForAllCharDB) ~= "table" then return end
  local d = db()
  if not d then d = { items = {} }; OneForAllCharDB.riding = d end
  if not state then state = riding(d) end -- (picked on the mount: from the next ride on)
  local str = link and link:match("item:[%-%d:]+") or nil
  d.items[slot] = str
  local p = PARTNER[slot]
  if str and p and ident(d.items[p]) == ident(str) then d.items[p] = nil end -- one trinket cannot be on twice
  GV.Changed()
end
function RG.SetInside(on)
  local d = db()
  if not d and on and type(OneForAllCharDB) == "table" then d = { items = {} }; OneForAllCharDB.riding = d end
  if d then d.inside = on and true or nil; soon(0.3) end
end

-- the window -------------------------------------------------------------------------------------------------------------------------
-- what a slot can take: from the bags, or worn now
local function choices(slot)
  local out, seen = {}, {}
  local function add(l)
    l = l and l:match("item:[%-%d:]+")
    local id = l and tonumber(l:match("item:(%d+)"))
    if not id or seen[ident(l)] then return end
    local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
    local fits = false
    for _, s in ipairs(FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc] or {}) do if s == slot then fits = true end end
    if not fits or (FLT.GearCanUse and not FLT.GearCanUse(loc, cid, sub)) then return end
    seen[ident(l)] = true; out[#out + 1] = l
  end
  add(RG.Item(slot)); add((worn(slot))); if PARTNER[slot] then add((worn(PARTNER[slot]))) end
  local slots, link = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots, (C and C.GetContainerItemLink) or _G.GetContainerItemLink
  for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do for i = 1, tonumber(slots(bag)) or 0 do
    -- (not bound yet: the game would ask at every ride)
    local l, info = FLT.Str(link(bag, i)), C and C.GetContainerItemInfo and C.GetContainerItemInfo(bag, i)
    if l and not (type(info) == "table" and info.isBound == false and select(14, GetItemInfo(l)) == 2) then add(l) end
  end end
  return out
end
local function label(l)
  local id = tonumber(l:match("item:(%d+)"))
  local icon = select(5, GetItemInfoInstant(id))
  local name = GetItemInfo(l)
  return "|T" .. tostring(icon or 134400) .. ":16:16:0:0:64:64:5:59:5:59|t " .. (name or ("item " .. id))
end
local win
local function build()
  local text
  win, text = GS.Window("OneForAllRidingGear", L["Riding gear"], 460, 372)
  text(-46, L["Single items that go on while you are mounted. Your own gear comes back when you dismount."])
  text(-266, L["The items must be in your bags; bind-on-equip items only show up once they are bound to you. A change made on the mount counts from the next ride on. Nothing is changed in combat: it waits until the fight is over."])
  win.rows = {}
  for i, r in ipairs({ { 13, "Trinket", " 1" }, { 14, "Trinket", " 2" }, { 10, "Hands", "" }, { 8, "Feet", "" } }) do
    local slot, y = r[1], -80 - (i - 1) * 34
    local t = FLT.NewFS(win, nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("LEFT", win, "TOPLEFT", 16, y - 13); t:SetText(L[r[2]] .. r[3])
    local b = UI.GoldButton(win, "", 300, 26, nil, 12); b:SetPoint("TOPRIGHT", -16, y)
    b.slot = slot
    b:SetScript("OnClick", function(self)
      local cur, opts = RG.Item(slot), { { key = "#", label = L["Off"] } }
      for _, l in ipairs(choices(slot)) do opts[#opts + 1] = { key = l, label = label(l), link = l } end
      UI.OpenDropDown(self, opts, cur or "#", function(k) RG.Set(slot, k ~= "#" and k or nil); RG.Paint() end, 300)
    end)
    b:SetScript("OnEnter", function(self)
      local cur = RG.Item(slot)
      if not cur then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(cur)
      local at = where(slot, cur)
      if at ~= "here" then GameTooltip:AddLine(at == "bank" and L["In the bank: take it into your bags."] or L["Not in your bags."], 1, 0.42, 0.37, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- (check / cross, not the colour alone)
    b.mark = win:CreateTexture(nil, "ARTWORK"); b.mark:SetSize(18, 18); b.mark:SetPoint("RIGHT", b, "LEFT", -8, 0)
    win.rows[i] = b
  end
  local cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")); cb:SetPoint("TOPLEFT", 14, -222)
  local t = FLT.NewFS(win, nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("LEFT", cb, "RIGHT", 6, 0); t:SetText(L["Pause in dungeons, raids and battlegrounds"])
  cb:SetScript("OnClick", function(self) RG.SetInside(not self:GetChecked()) end)
  win.pause = cb
  -- only while the window is open: the bags or the bank change
  local wait
  local function later() wait = nil; RG.Paint() end
  win:SetScript("OnEvent", function() if not wait then wait = true; C_Timer.After(0.3, later) end end)
  win:HookScript("OnShow", function(self) for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYERBANKSLOTS_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do pcall(self.RegisterEvent, self, e) end end)
  win:HookScript("OnHide", function(self) self:UnregisterAllEvents() end)
  local ok = UI.GoldButton(win, L["OK"], 110, 26, nil, 12); ok:SetPoint("BOTTOM", 0, 14)
  ok:SetScript("OnClick", RG.Close)
end
function RG.Paint()
  if not (win and win:IsShown()) then return end
  for _, b in ipairs(win.rows) do
    local cur = RG.Item(b.slot)
    local at = cur and where(b.slot, cur)
    b:SetLabel(cur and (label(cur) .. (at == "bank" and " |cffff6b5e(" .. L["bank"] .. ")|r" or "")) or ("|cff9a9a9a" .. L["Off"] .. "|r"))
    b.mark:SetShown(at and true or false)
    b.mark:SetTexture(at == "here" and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady")
  end
  win.pause:SetChecked(not RG.Inside())
end
function RG.Toggle()
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show(); RG.Paint() end
end
function RG.Close() if win then win:Hide() end end
