local ADDON, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)

-- "OFA" tab in the auction house (6.7.0-beta11/12, user 01.12.2026: "im Auktionshaus einen eigenen Tab ... OFA ... die quickupgrades
-- anzeigen, auch fuer andere charactere ... daraus dann auch gleich sachen kaufen"; a short question before buying; Wishlist and
-- Suggested too; the scan button moves in here; beta12, 11:19: "eine uebersichtliche Darstellung ... komplett neu organisieren, aber im
-- Blizzard Auktionshaus Stil. So wie auctionator das auch macht" - no character picture, not the planner's layout).
-- Left the characters (this server and faction) and the views, on top the slot, the highest price and the scan, in the middle a list
-- like the auction house's own (item, slot, level, upgrade, price), below "Buy" for the picked row. The lists come from the Gear
-- Planner's own code (f.BuildList in UI/GearPlanner.lua) for the character picked (FLT.Who). Buying: the item is looked up live
-- (browse by name, then its listings) and shown on a buy page inside the tab like Auctionator's (item, its listings; a click on one asks
-- in the game's dialog look and buys on "Accept", C_AuctionHouse.PlaceBid - beta18, user 01.12. 12:14: "auctionator kann direkt kaufen").
-- Should the game block the purchase (beta16/17 it did, "protected function UNKNOWN()"), the item opens on the game's own buy page.
-- The tab goes into the auction house's tab list behind the others (as Auctionator and TSM do), so the game's own selection shows it.
-- QoL "ahScan" switches the tab on and off. Lean: built at the first AUCTION_HOUSE_SHOW, events only while the auction house is open.

local AT = {}
FLT.AHTab = AT
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo -- (the Forever client has only C_Item's, beta12: "still loading")
local function on() return not (FLT.QoL and FLT.QoL.Get) or FLT.QoL.Get("ahScan") ~= false end
local function money(c) if FLT.QoL and FLT.QoL.Money then return FLT.QoL.Money(math.floor(c or 0)) end return tostring(c) end
local function Who() return FLT.Who or {} end

local tab, content, list, child, empty, status, scanBtn, buyBtn, buyText, slotBtn, priceBox, unitBtn, priceLabel, minBox, maxBox
local rows, navChars, navViews = {}, {}, {}
local view, picked = "cheap", nil -- the view, the picked row's entry
local slots = {} -- the slots picked (6.9.0-beta4, user 03.12.: "bei der auswahl 'all slots' sollte mehrfach auswahl funktionieren"); empty = all
local sortKey, sortDown = "delta", true
local data = {} -- the rows shown
local hiddenHolder -- the planner frame's place when the Armory has not made it yet
local lvMin, lvMax -- the level range (beta16); nil = 1 up to the character's level

-- the game's auction house look where its atlases exist, else plain colours
local function atlas(tex, name, r, g, b, a)
  local ok, res = false, nil
  if tex.SetAtlas then ok, res = pcall(tex.SetAtlas, tex, name) end
  if not ok or res == false then tex:SetColorTexture(r or 1, g or 1, b or 1, a or 0.06) end
end
-- 6.16.0-beta12 (user 13.12.2026: "kannst du unseren tab so umgestalten dass er so aussieht wie der eigene von blizzard?"): the game's
-- own pieces of its Browse page - the inset frames with their background, the grey filter buttons, the input fields, the column tabs
local function inset(f, bgAtlas)
  local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetPoint("TOPLEFT", 3, -3); bg:SetPoint("BOTTOMRIGHT", -3, 3)
  atlas(bg, bgAtlas, 0, 0, 0, 0.45)
  local ok, ns = pcall(CreateFrame, "Frame", nil, f, "NineSlicePanelTemplate")
  if ok and ns then
    ns:SetAllPoints()
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then pcall(NineSliceUtil.ApplyLayoutByName, ns, "InsetFrameTemplate") end
  end
end
local function greyButton(parent, w, h, arrow)
  local ok, b = pcall(CreateFrame, "Button", nil, parent, "UIMenuButtonStretchTemplate")
  if not ok or not b then b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") end
  b:SetSize(w, h or 22)
  if arrow then -- like the game's "Filter": a small arrow at the right
    local a = b:CreateTexture(nil, "ARTWORK"); a:SetSize(10, 12); a:SetPoint("RIGHT", -6, 0); a:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  end
  local fs = b.GetFontString and b:GetFontString() -- (beta13: the same height in every grey button - "My lvl" sat lower)
  if fs and fs.ClearAllPoints then fs:ClearAllPoints(); fs:SetPoint("CENTER", arrow and -5 or 0, 0) end
  return b
end
-- the game's thin scroll bar (beta13): arrows above and below a thin track, beside the frame instead of inside the list
local function setBtnAtlas(btn, name)
  for _, st in ipairs({ { "GetNormalTexture", "" }, { "GetHighlightTexture", "-over" }, { "GetPushedTexture", "-down" }, { "GetDisabledTexture", "" } }) do
    local t = btn[st[1]] and btn[st[1]](btn)
    if t and t.SetAtlas then pcall(t.SetAtlas, t, name .. st[2]); if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end end
  end
  local d = btn.GetDisabledTexture and btn:GetDisabledTexture(); if d and d.SetDesaturated then d:SetDesaturated(true) end
end
local function minimalBar(sf, x)
  local bar = type(sf) == "table" and sf.ScrollBar
  if type(bar) ~= "table" or not bar.GetRegions or not (bar.CreateTexture and bar.ClearAllPoints) then return sf end
  local thumb = bar.GetThumbTexture and bar:GetThumbTexture()
  for _, r in ipairs({ bar:GetRegions() }) do
    if r ~= thumb and r.GetObjectType and r:GetObjectType() == "Texture" then r:SetAlpha(0) end
  end
  bar:ClearAllPoints(); bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", x or 10, -14); bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", x or 10, 14)
  bar:SetWidth(8)
  local function piece(name, a1, a2, h)
    local t = bar:CreateTexture(nil, "BACKGROUND"); atlas(t, name, 0.07, 0.08, 0.1, 1); t:SetWidth(8)
    if h then t:SetHeight(h) end
    t:SetPoint(a1, bar, a1); if a2 then t:SetPoint(a2, bar, a2) end
    return t
  end
  local top, bot = piece("minimal-scrollbar-track-top", "TOP", nil, 8), piece("minimal-scrollbar-track-bottom", "BOTTOM", nil, 8)
  local mid = bar:CreateTexture(nil, "BACKGROUND"); atlas(mid, "!minimal-scrollbar-track-middle", 0.07, 0.08, 0.1, 1); mid:SetWidth(8)
  mid:SetPoint("TOP", top, "BOTTOM"); mid:SetPoint("BOTTOM", bot, "TOP")
  if thumb then atlas(thumb, "minimal-scrollbar-thumb-middle", 0.43, 0.33, 0.2, 1); thumb:SetSize(8, 24) end
  local up, down = bar.ScrollUpButton or _G[(bar.GetName and bar:GetName() or "") .. "ScrollUpButton"], bar.ScrollDownButton or _G[(bar.GetName and bar:GetName() or "") .. "ScrollDownButton"]
  if type(up) == "table" and up.ClearAllPoints then up:ClearAllPoints(); up:SetSize(17, 11); up:SetPoint("BOTTOM", bar, "TOP", 0, 2); setBtnAtlas(up, "minimal-scrollbar-arrow-top") end
  if type(down) == "table" and down.ClearAllPoints then down:ClearAllPoints(); down:SetSize(17, 11); down:SetPoint("TOP", bar, "BOTTOM", 0, -2); setBtnAtlas(down, "minimal-scrollbar-arrow-bottom") end
  return sf
end
local function inputLook(eb)
  for _, k in ipairs({ "Left", "Middle", "Right" }) do
    local t = eb[k]
    if type(t) == "table" and t.SetAtlas then pcall(t.SetAtlas, t, "auctionhouse-ui-inputfield-" .. k:lower()) end
  end
end
-- a column header like the game's (its column tabs, a click sorts)
local function columnTab(parent)
  local hb = CreateFrame("Button", nil, parent)
  local TEX = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
  local l = hb:CreateTexture(nil, "BACKGROUND"); l:SetTexture(TEX); l:SetTexCoord(0, 0.078125, 0, 0.75); l:SetWidth(5)
  l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT")
  local r = hb:CreateTexture(nil, "BACKGROUND"); r:SetTexture(TEX); r:SetTexCoord(0.90625, 0.96875, 0, 0.75); r:SetWidth(4)
  r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT")
  local m = hb:CreateTexture(nil, "BACKGROUND"); m:SetTexture(TEX); m:SetTexCoord(0.078125, 0.90625, 0, 0.75)
  m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
  local hl = hb:CreateTexture(nil, "HIGHLIGHT"); hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight"); hl:SetBlendMode("ADD")
  hl:SetPoint("TOPLEFT", 0, 4); hl:SetPoint("BOTTOMRIGHT", 0, -4)
  return hb
end
local function txt(parent, template, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  return fs
end

local function planner()
  local f = UI.GearPlannerInstance
  if not f and UI.GearPlannerInto then
    hiddenHolder = hiddenHolder or CreateFrame("Frame", nil, UIParent)
    hiddenHolder:Hide()
    f = UI.GearPlannerInto(hiddenHolder, 1)
  end
  return f
end
local function prefs() local f = planner(); return f and f.prefs or {} end
local function maxCopper() local p = prefs(); return (p.cheapMax or 50) * (p.cheapGold and 10000 or 100) end

-- the price a row can be bought for (nil = no auction price known)
function AT.PriceOf(e)
  if not e then return nil end
  if e.price then return e.price end
  if e.link then return e.vprice end
  local AS = FLT.AHScan
  return AS and AS.Price and AS.Price(e.id) or nil
end

local function paintStatus()
  if not status then return end
  local AS = FLT.AHScan
  local age = AS and AS.Age and AS.Age()
  status:SetText(age and string.format(L["Last scan here: %s ago"], AS.FormatAge(age)) or L["No scan here yet."])
end

-- the list -------------------------------------------------------------------------------------------------------------
local COLS = { { "name", N"Item", 0 }, { "slot", N"Slot", 96 }, { "lvl", N"Level", 44 }, { "delta", N"Upgrade", 74 }, { "price", N"Price", 118 } }
local function slotOf(e) -- the hand a one-hand weapon is valued for (e.hand, Suggested / Cheap), else the first slot
  if e.hand and view ~= "wish" then return e.hand end
  local s = FLT.GEAR_LOC_SLOTS and (FLT.GEAR_LOC_SLOTS[e.loc] or {})[1]; return s end
local function slotWord(s) local w = s and FLT.GEAR_SLOT_NAME and FLT.GEAR_SLOT_NAME[s]; return w and (FLT.SlotWord and FLT.SlotWord(w) or L[w]) or "" end
-- several slots picked: an item that fits one of them (a one-hander fits Main Hand and Off Hand)
function AT.InSlots(e)
  for _, s in ipairs(FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[e.loc] or {}) do if slots[s] then return true end end
  -- the finger and trinket slots count as one (the list offers 11 and 13)
  local f = slotOf(e)
  return (f == 12 and slots[11]) or (f == 14 and slots[13]) or false
end
local function sortData()
  local function val(e)
    if sortKey == "name" then return e.name or "" end
    if sortKey == "slot" then return slotOf(e) or 99 end
    if sortKey == "lvl" then return e.req or e.lvl or 0 end
    if sortKey == "price" then return AT.PriceOf(e) or math.huge end
    return e.delta or -1
  end
  table.sort(data, function(a, b)
    local pa, pb = AT.PriceOf(a) ~= nil, AT.PriceOf(b) ~= nil
    if pa ~= pb then return pa end -- what is on sale first
    local va, vb = val(a), val(b)
    if va == vb then return (a.name or "") < (b.name or "") end
    if sortDown then return va > vb end
    return va < vb
  end)
end
local function paintBuy()
  if not buyBtn then return end
  local price = picked and AT.PriceOf(picked)
  buyBtn:SetEnabled(price ~= nil)
  if picked then
    local q = picked.q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[picked.q]
    buyText:SetText((q and q.hex or "|cffffffff") .. (picked.name or "?") .. "|r" .. (price and ("   " .. money(price)) or ""))
  else buyText:SetText("") end
end
local function row(i)
  local r = rows[i]; if r then return r end
  r = CreateFrame("Button", nil, child); r:SetHeight(22)
  r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints()
  r.sel = r:CreateTexture(nil, "BORDER"); r.sel:SetAllPoints(); atlas(r.sel, "auctionhouse-ui-row-select", 1, 0.82, 0.2, 0.18); r.sel:Hide()
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); atlas(hl, "auctionhouse-ui-row-highlight", 1, 1, 1, 0.08); hl:SetBlendMode("ADD")
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 4, 0)
  r.cells = {}
  local x = -4
  for c = #COLS, 2, -1 do
    local fs = txt(r, "GameFontHighlightSmall"); fs:SetWidth(COLS[c][3] - 6); fs:SetPoint("RIGHT", x, 0)
    fs:SetJustifyH(c == 2 and "LEFT" or "RIGHT")
    r.cells[COLS[c][1]] = fs; x = x - COLS[c][3]
  end
  r.cells.name = txt(r, "GameFontNormalSmall"); r.cells.name:SetPoint("LEFT", 26, 0); r.cells.name:SetPoint("RIGHT", x - 4, 0)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(self)
    if IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
      local _, l = GetItemInfo(self.e.link or self.e.id); if l then HandleModifiedItemClick(l) end; return
    end
    picked = self.e; AT.Paint()
  end)
  r:SetScript("OnDoubleClick", function(self) picked = self.e; AT.Paint(); if AT.PriceOf(self.e) then AT.Buy(self.e) end end)
  r:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetHyperlink, GameTooltip, self.e.link or ("item:" .. self.e.id)) then GameTooltip:AddLine(self.e.name or "?") end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end
function AT.Paint()
  if not child then return end
  for _, r in ipairs(rows) do r:Hide() end
  local w = list:GetWidth(); if w and w > 0 then child:SetWidth(w) end
  for i, e in ipairs(data) do
    local r = row(i); r.e = e
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 22); r:SetPoint("RIGHT", child, "RIGHT", 0, 0); r:Show()
    atlas(r.stripe, i % 2 == 1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2", 1, 1, 1, i % 2 == 1 and 0.03 or 0.0)
    r.sel:SetShown(e == picked)
    r.icon:SetTexture(e.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local q = e.q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[e.q]
    r.cells.name:SetText(e.name or ((L["Item"]) .. " " .. e.id))
    if q then r.cells.name:SetTextColor(q.r, q.g, q.b) else r.cells.name:SetTextColor(1, 1, 1) end
    r.cells.slot:SetText(slotWord(slotOf(e)))
    local lv = e.req or e.lvl
    r.cells.lvl:SetText(lv and lv > 0 and tostring(lv) or "")
    local GV = FLT.GearValue
    local kind, pct
    if GV then kind, pct = GV.Change(e.id, e.link, view ~= "wish" and e.hand or nil) end
    r.cells.delta:SetText(kind == "up" and ("|cff40ff40+" .. GV.Pct(pct) .. "%|r") or kind == "new" and ("|cff40ff40" .. L["new"] .. "|r")
      or kind == "down" and ("|cffff5050-" .. GV.Pct(pct) .. "%|r") or "")
    local price = AT.PriceOf(e)
    r.cells.price:SetText(price and money(price) or "|cff808080-|r")
    r:SetAlpha(price and 1 or 0.55)
  end
  child:SetHeight(math.max(1, #data * 22))
  paintBuy()
end

-- building the list through the Gear Planner's code
local building = false
local again, againFull -- a refresh asked while one is built: one more when it is done (beta18)
function AT.Refresh(full)
  if not (content and content:IsShown()) then return end
  if building then again, againFull = true, againFull or full; return end
  local f = planner()
  if not (f and f.BuildList) then return end
  local W = Who()
  local ul = W.UnitLevel or UnitLevel
  local lv = ul and ul("player") or 60
  if minBox and not minBox:HasFocus() then minBox:SetText(tostring(lvMin or 1)) end
  if maxBox and not maxBox:HasFocus() then maxBox:SetText(tostring(lvMax or lv)) end
  -- while a scan runs the list stays empty and comes back once it is done (6.9.0-beta4, user 03.12.: "beim scan flackert die anzeige")
  local AS = FLT.AHScan
  if AS and AS.Busy and AS.Busy() then
    wipe(data); picked = nil
    empty:SetText(L["Scanning the auction house - the list comes back when the scan is done."]); empty:Show()
    AT.Paint(); return
  end
  local one, many = nil, 0
  for s in pairs(slots) do one = s; many = many + 1 end
  local o = { tab = view, allSlots = many ~= 1, selected = many == 1 and one or nil, wishAll = true, keepAll = true, max = 300,
    minLevel = lvMin or 1, maxLevel = lvMax or lv, empty = empty, full = full,
    -- items still loading call back often: one refresh at most every 0.3 s
    later = function()
      if AT._laterQueued then return end
      AT._laterQueued = true
      if C_Timer then C_Timer.After(0.3, function() AT._laterQueued = nil; AT.Refresh() end) else AT._laterQueued = nil; AT.Refresh() end
    end }
  if view == "cheap" then o.tab = "cheap" end
  empty:SetText(L["Loading..."]); empty:SetShown(#data == 0)
  building = true
  local myBuild = {}; content.build = myBuild
  if C_Timer then C_Timer.After(30, function() if content.build == myBuild and building then building = false end end) end -- (never stuck)
  f.BuildList(o, function(out, st, left)
    building = false
    if again then local fl = againFull; again, againFull = nil, nil; AT.Refresh(fl); return end
    if not content:IsShown() then return end
    wipe(data)
    if st == "loading" then empty:SetText(string.format(L["Loading items (%d)"], left)); empty:Show(); AT.Paint(); return end
    for _, e in ipairs(out) do
      -- several slots ticked and a one-hand weapon gains more in the hand that is not: its gain in the ticked one counts
      local h = many > 1 and view ~= "wish" and e.hand
      if h and not slots[h] and slots[33 - h] and FLT.GearValue then
        local _, d = FLT.GearValue.Upgrade(e.id, e.link, 33 - h)
        if d and d > 0 then e.hand, e.delta = 33 - h, d end
      end
      if h and not slots[e.hand] then e = nil end
      if e then
      -- Suggested: only what the auction house sells (the rest is in the Armory); the wishlist shows all, what is not on sale greyed
      if (view ~= "suggest" or AT.PriceOf(e)) and (many < 2 or AT.InSlots(e)) then data[#data + 1] = e end
      end
    end
    sortData()
    local still = false
    for _, e in ipairs(data) do if e == picked then still = true end end
    if not still then picked = nil end
    if #data == 0 then
      local AS = FLT.AHScan
      empty:SetText(not (AS and AS.Age and AS.Age()) and L["No scan here yet - click \"Cheap Upgrade Scan\" at the bottom left."]
        or view == "wish" and L["The wishlist of this character is empty."]
        or view == "cheap" and string.format(L["No cheap upgrade up to %s for this character."], money(maxCopper()))
        or L["Nothing of this in the auction house for this character."])
      empty:Show()
    else empty:Hide() end
    AT.Paint()
  end)
end

-- the left side: characters and views ------------------------------------------------------------------------------------
local function navButton(parent, h)
  local b = CreateFrame("Button", nil, parent); b:SetSize(150, h or 22)
  b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); atlas(b.bg, "auctionhouse-nav-button", 0.25, 0.20, 0.12, 0.6)
  b.sel = b:CreateTexture(nil, "BORDER"); b.sel:SetAllPoints(); atlas(b.sel, "auctionhouse-nav-button-select", 1, 0.82, 0.2, 0.25); b.sel:Hide()
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); atlas(hl, "auctionhouse-nav-button-highlight", 1, 1, 1, 0.1); hl:SetBlendMode("ADD")
  b.text = txt(b, "GameFontNormalSmall"); b.text:SetPoint("LEFT", 10, 0); b.text:SetPoint("RIGHT", -6, 0)
  return b
end
-- a character off the list (6.9.0-beta4, user 03.12.: "ein X beim drueber hovern ... bis zum naechsten login des characters entfernen
-- oder dauerhaft ... eine liste 'Deleted Characters' die aber nur zu sehen ist wenn man wirklich einen entfernt hat")
local paintNav
local function removeMenu(btn)
  local W = Who()
  UI.OpenDropDown(btn, { { key = "login", label = L["Until this character logs in again"] }, { key = "perm", label = L["For good"] } },
    nil, function(k) if W.Hide then W.Hide(btn.key, k) end; picked = nil; paintNav(); AT.Refresh() end, 250)
end
paintNav = function()
  local W = Who()
  local cands = W.Candidates and W.Candidates() or {}
  local y = -20
  for _, b in ipairs(navChars) do b:Hide() end
  for i, c in ipairs(cands) do
    if i > 8 then break end
    local b = navChars[i]
    if not b then
      b = navButton(content.nav, 26)
      b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 6, 0)
      b.text:ClearAllPoints(); b.text:SetPoint("LEFT", 28, 0); b.text:SetPoint("RIGHT", -22, 0)
      b:SetScript("OnClick", function(self) if W.Set then W.Set(self.key) end; picked = nil; lvMin, lvMax = nil, nil; paintNav(); AT.Refresh() end)
      -- the X: only while the mouse is on the row, never on the played character
      b.x = CreateFrame("Button", nil, b); b.x:SetSize(16, 16); b.x:SetPoint("RIGHT", -4, 0); b.x:Hide()
      local xt = b.x:CreateTexture(nil, "ARTWORK"); xt:SetAllPoints(); xt:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
      b.x:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
      b.x:SetScript("OnClick", function(self) removeMenu(self:GetParent()) end)
      b.x:SetScript("OnEnter", function(self)
        self:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Remove from this list"])
        GameTooltip:AddLine(L["Until this character logs in again, or for good. Deleted characters under the list brings it back."], 1, 1, 1, true); GameTooltip:Show()
      end)
      b.x:SetScript("OnLeave", function(self) GameTooltip:Hide(); if not self:GetParent():IsMouseOver() then self:Hide() end end)
      b:SetScript("OnEnter", function(self) if not self.mine then self.x:Show() end end)
      b:SetScript("OnLeave", function(self) if not (self.x:IsMouseOver()) then self.x:Hide() end end)
      navChars[i] = b
    end
    b.key, b.mine = c.key, c.mine
    local d = c.d
    b.icon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    local tc = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[d.class]
    if tc then b.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
    local cc = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[d.class]
    local name = FLT.ShowName(c.key, d) or "?"
    b.text:SetText(string.format("|cff%02x%02x%02x%s|r  |cffb0b0b0%d|r", (cc and cc.r or 1) * 255, (cc and cc.g or 1) * 255, (cc and cc.b or 1) * 255, name, d.lv or 1))
    b.sel:SetShown((W.key == c.key) or (W.key == nil and c.mine))
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 4, y); b:Show(); y = y - 28
  end
  -- the removed ones are not shown (user 03.12. 23:43: "besser waere hier die charactere gar nicht mehr anzuzeigen ... irgendwo unauffaellig
  -- einen button 'Deleted Characters' und dort sollte eine liste aufklappen"): a small line at the bottom, only when there are any
  -- (beta6, user 03.12.: at the bottom it lay over the scan button - now right under the characters)
  local gone = W.Candidates and W.Candidates(true) or {}
  local gb = content.goneBtn
  gb:SetShown(#gone > 0)
  if #gone > 0 then
    gb.text:SetText(string.format(L["Deleted characters (%d)"], #gone))
    gb:SetWidth(math.min(150, (gb.text:GetStringWidth() or 120) + 8))
    gb:ClearAllPoints(); gb:SetPoint("TOPLEFT", 6, y + 2); y = y - 16
  end
  content.viewHead:ClearAllPoints(); content.viewHead:SetPoint("TOPLEFT", 8, y - 10); y = y - 30
  for _, v in ipairs(navViews) do
    v:ClearAllPoints(); v:SetPoint("TOPLEFT", 4, y); y = y - 24
    v.sel:SetShown(v.view == view)
  end
  local cheap = view == "cheap"
  priceLabel:SetShown(cheap); priceBox:SetShown(cheap); unitBtn:SetShown(cheap)
end

-- building the page ---------------------------------------------------------------------------------------------------
local function build()
  local ah = AuctionHouseFrame
  if content or type(ah) ~= "table" then return end
  content = CreateFrame("Frame", nil, ah); content:Hide()
  content:SetPoint("TOPLEFT", ah, "TOPLEFT", 4, -24); content:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -4, 4)
  content:SetFrameLevel((ah:GetFrameLevel() or 1) + 20)
  content:EnableMouse(true)
  -- the game's window ground (beta15, user 13.12.2026: "kopfbereich noch zu dunkel"): the grey rock of its frames, not the list's dark
  local bg = content:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
  bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
  if bg.SetHorizTile then bg:SetHorizTile(true); bg:SetVertTile(true) end
  if not bg:GetTexture() then bg:SetColorTexture(0.16, 0.15, 0.14, 1) end
  -- left: characters, then the views
  local nav = CreateFrame("Frame", nil, content); nav:SetPoint("TOPLEFT", 6, -32); nav:SetPoint("BOTTOMLEFT", 6, 34); nav:SetWidth(160)
  content.nav = nav
  inset(nav, "auctionhouse-background-categories")
  local ch = txt(nav, "GameFontNormalSmall", { 1, 0.82, 0 }); ch:SetPoint("TOPLEFT", 8, -5); ch:SetText(L["Characters"])
  content.viewHead = txt(nav, "GameFontNormalSmall", { 1, 0.82, 0 }); content.viewHead:SetText(L["Show"])
  do -- "Deleted characters (n)": a quiet grey line under the characters (placed by paintNav); a click on a name brings one back
    local gb = CreateFrame("Button", nil, nav); gb:SetSize(140, 16); gb:Hide()
    gb.text = txt(gb, "GameFontDisableSmall"); gb.text:SetPoint("LEFT", 2, 0)
    gb:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    gb:SetScript("OnLeave", function(self) self.text:SetTextColor(0.5, 0.5, 0.5) end)
    gb:SetScript("OnClick", function(self)
      local W = Who()
      local opts = { { key = 0, label = L["Click: show in the list again"], header = true } }
      for _, c in ipairs(W.Candidates and W.Candidates(true) or {}) do
        local d = c.d
        local name = FLT.ShowName(c.key, d) or "?"
        opts[#opts + 1] = { key = c.key, label = name .. "  " .. (d.lv or 1) .. "  |cff808080" .. (c.mode == "perm" and L["for good"] or L["until login"]) .. "|r" }
      end
      UI.OpenDropDown(self, opts, nil, function(k) if k ~= 0 and W.Unhide then W.Unhide(k) end; paintNav(); AT.Refresh() end, 220)
    end)
    content.goneBtn = gb
  end
  for _, v in ipairs({ { "cheap", N"Cheap Upgrades" }, { "suggest", N"Suggested" }, { "wish", N"Wishlist" } }) do
    local b = navButton(nav, 22); b.view = v[1]; b.text:SetText(L[v[2]])
    b:SetScript("OnClick", function(self) view = self.view; picked = nil; wipe(data); paintNav(); AT.Refresh() end)
    navViews[#navViews + 1] = b
  end
  -- top: slot, highest price, scan
  local top = CreateFrame("Frame", nil, content); top:SetPoint("TOPLEFT", nav, "TOPRIGHT", 8, 28); top:SetPoint("TOPRIGHT", -8, -4); top:SetHeight(26)
  slotBtn = greyButton(top, 116, 22, true); slotBtn:SetPoint("LEFT", 0, 0)
  slotBtn:SetText(L["All slots"])
  local function slotText()
    local one, n = nil, 0
    for s in pairs(slots) do one = s; n = n + 1 end
    slotBtn:SetText(n == 0 and L["All slots"] or n == 1 and slotWord(one) or string.format(L["%d slots"], n))
  end
  AT._slotText = slotText
  -- several at once: each click checks or unchecks one and the list stays open; "All slots" clears them
  local function openSlots(self)
    local opts = { { key = 0, label = L["All slots"], checked = next(slots) == nil } }
    for _, s in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 13, 16, 17, 18 }) do opts[#opts + 1] = { key = s, label = slotWord(s), checked = slots[s] and true or false } end
    UI.OpenDropDown(self, opts, nil, function(k)
      if k == 0 then wipe(slots) else slots[k] = not slots[k] or nil end
      slotText(); picked = nil; AT.Refresh()
      if k ~= 0 then openSlots(self) end
    end, 160)
  end
  slotBtn:SetScript("OnClick", openSlots)
  -- the level range (beta16, user 01.12.: "fehlt mir die levelrange"): 1 up to the character's level, "My lvl" back to that
  local lvLabel = txt(top, "GameFontNormalSmall", { 1, 0.82, 0 }); lvLabel:SetPoint("LEFT", slotBtn, "RIGHT", 10, 0); lvLabel:SetText(L["Level"])
  local function levelBox(w)
    local b = CreateFrame("EditBox", nil, top, "InputBoxTemplate"); b:SetSize(w, 20); b:SetAutoFocus(false); b:SetNumeric(true); b:SetMaxLetters(2)
    inputLook(b)
    b:SetJustifyH("CENTER")
    local function apply(self)
      local lo, hi = tonumber(minBox:GetText()), tonumber(maxBox:GetText())
      if lo and hi and lo > hi then lo, hi = hi, lo end
      lvMin, lvMax = lo, hi
      self:ClearFocus(); AT.Refresh()
    end
    b:SetScript("OnEnterPressed", apply); b:SetScript("OnEditFocusLost", apply)
    return b
  end
  minBox = levelBox(26); minBox:SetPoint("LEFT", lvLabel, "RIGHT", 8, 0)
  local dash = txt(top, "GameFontHighlightSmall"); dash:SetPoint("LEFT", minBox, "RIGHT", 2, 0); dash:SetText("-")
  maxBox = levelBox(26); maxBox:SetPoint("LEFT", dash, "RIGHT", 7, 0)
  local mine = greyButton(top, 58, 22); mine:SetPoint("LEFT", maxBox, "RIGHT", 4, 0)
  mine:SetText(L["My lvl"]); mine:SetScript("OnClick", function() lvMin, lvMax = nil, nil; AT.Refresh() end)
  -- the planner's filter menu: armor and weapon types, sources (beta16, user 01.12.: "der filter fuer ausruestung, waffen etc")
  local filterBtn = greyButton(top, 80, 22, true); filterBtn:SetPoint("LEFT", mine, "RIGHT", 8, 0)
  filterBtn:SetText(L["Filter"])
  filterBtn:SetScript("OnClick", function(self) local f = planner(); if f and f.OpenFilter then f.OpenFilter(self, function() AT.Refresh() end) end end)
  -- draws the list anew with every filter (beta16, user 01.12.: "einen aktualisieren button"; beta17: the game's round arrow)
  local okR, refreshBtn = pcall(CreateFrame, "Button", nil, top, "RefreshButtonTemplate")
  if not okR or not refreshBtn then refreshBtn = CreateFrame("Button", nil, top, "UIPanelButtonTemplate"); refreshBtn:SetSize(80, 22); refreshBtn:SetText(L["Refresh"]) end
  refreshBtn:SetPoint("RIGHT", 0, 0)
  refreshBtn:SetScript("OnClick", function() picked = nil; AT.Refresh(true) end)
  refreshBtn:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Refresh"]); GameTooltip:Show() end)
  refreshBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- bottom of the left side: the highest price, the age of the last scan, the Cheap Upgrade Scan (beta17: the top had no room - "die button
  -- oben passen nicht")
  local AS = FLT.AHScan
  scanBtn = AS and AS.MakeButton and AS.MakeButton(nav, true)
  if scanBtn then scanBtn:SetWidth(148); scanBtn:SetPoint("BOTTOM", 0, 6) end
  status = txt(nav, "GameFontHighlightSmall", { 0.75, 0.73, 0.68 }); status:SetWidth(146); status:SetWordWrap(true); status:SetJustifyH("CENTER")
  if scanBtn then status:SetPoint("BOTTOM", scanBtn, "TOP", 0, 6) else status:SetPoint("BOTTOMLEFT", 8, 8) end
  priceBox = CreateFrame("EditBox", nil, nav, "InputBoxTemplate"); priceBox:SetSize(70, 20); priceBox:SetPoint("BOTTOMLEFT", status, "TOPLEFT", 10, 10)
  inputLook(priceBox)
  priceBox:SetAutoFocus(false); priceBox:SetNumeric(true); priceBox:SetMaxLetters(5)
  local function setPrice(self)
    local v = tonumber(self:GetText()); local p = prefs()
    if v and v > 0 then p.cheapMax = v end
    self:SetText(tostring(p.cheapMax or 50)); self:ClearFocus(); AT.Refresh()
  end
  priceBox:SetScript("OnEnterPressed", setPrice); priceBox:SetScript("OnEditFocusLost", setPrice)
  unitBtn = greyButton(nav, 62, 22); unitBtn:SetPoint("LEFT", priceBox, "RIGHT", 4, 0)
  local function paintUnit() unitBtn:SetText(prefs().cheapGold and L["Gold"] or L["Silver"]); priceBox:SetText(tostring(prefs().cheapMax or 50)) end
  unitBtn:SetScript("OnClick", function() local p = prefs(); p.cheapGold = not p.cheapGold or nil; paintUnit(); AT.Refresh() end)
  content.paintUnit = paintUnit
  priceLabel = txt(nav, "GameFontNormalSmall", { 1, 0.82, 0 }); priceLabel:SetPoint("BOTTOMLEFT", priceBox, "TOPLEFT", -4, 4); priceLabel:SetText(L["Max price"])
  -- the list with its header
  local frame = CreateFrame("Frame", nil, content); content.listFrame = frame
  frame:SetPoint("TOPLEFT", nav, "TOPRIGHT", 8, -22); frame:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -26, 34)
  inset(frame, "auctionhouse-background-index")
  -- the column tabs sit on the list's frame, like the game's (beta12)
  local head = CreateFrame("Frame", nil, frame); head:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 4, -2); head:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -4, -2); head:SetHeight(24)
  local arrows = {}
  local function paintArrows()
    for k, a in pairs(arrows) do a:SetShown(k == sortKey); a:SetTexCoord(0, 1, sortDown and 1 or 0, sortDown and 0 or 1) end
  end
  AT._paintArrows = paintArrows
  local x = 0
  for c = #COLS, 1, -1 do
    local col = COLS[c]
    local hb = columnTab(head)
    if col[3] > 0 then hb:SetPoint("TOPRIGHT", x, 0); hb:SetSize(col[3], 24); x = x - col[3]
    else hb:SetPoint("TOPLEFT", 0, 0); hb:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", x, 0) end
    hb.text = txt(hb, "GameFontHighlightSmall"); hb.text:SetPoint("LEFT", 8, 0); hb.text:SetText(L[col[2]])
    local ar = hb:CreateTexture(nil, "ARTWORK"); ar:SetSize(9, 9); ar:SetPoint("LEFT", hb.text, "RIGHT", 3, 0); atlas(ar, "auctionhouse-ui-sortarrow", 1, 0.82, 0, 1)
    arrows[col[1]] = ar
    hb:SetScript("OnClick", function()
      if sortKey == col[1] then sortDown = not sortDown else sortKey = col[1]; sortDown = col[1] ~= "name" and col[1] ~= "price" end
      sortData(); paintArrows(); AT.Paint()
    end)
  end
  paintArrows()
  list = minimalBar(CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate"), 12)
  list:SetPoint("TOPLEFT", 4, -4); list:SetPoint("BOTTOMRIGHT", -4, 4)
  child = CreateFrame("Frame", nil, list); child:SetSize(400, 1); list:SetScrollChild(child)
  if UI.WheelStep then UI.WheelStep(list, 44) end
  empty = FLT.NewFS(frame, nil, "OVERLAY", "GameFontDisable"); empty:SetPoint("CENTER", 0, 0); empty:SetWidth(420); empty:SetJustifyH("CENTER")
  -- below: the picked row and "Buy"
  buyBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate"); buyBtn:SetSize(120, 24); buyBtn:SetPoint("BOTTOMRIGHT", -8, 6)
  buyBtn:SetText(L["Buy"]); buyBtn:SetEnabled(false)
  buyBtn:SetScript("OnClick", function() if picked then AT.Buy(picked) end end)
  buyText = txt(content, "GameFontHighlight"); buyText:SetPoint("RIGHT", buyBtn, "LEFT", -12, 0); buyText:SetJustifyH("RIGHT")
  -- the hint went into Buy's tooltip (beta13): down left the player's gold, like on the game's own pages
  if buyBtn.SetMotionScriptsWhileDisabled then buyBtn:SetMotionScriptsWhileDisabled(true) end
  buyBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Click a row, then \"Buy\" (or double-click it) to see its listings and buy one."], 1, 1, 1, true); GameTooltip:Show()
  end)
  buyBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local mb = CreateFrame("Frame", nil, content); mb:SetSize(160, 22); mb:SetPoint("BOTTOMLEFT", 6, 7)
  -- a black box with a thin gold edge like the game's (beta15: its ThinGoldEdgeTemplate came out in pieces - "goldanzeige fehlerhaft")
  local fill = mb:CreateTexture(nil, "BACKGROUND"); fill:SetAllPoints(); fill:SetColorTexture(0, 0, 0, 0.9)
  for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = mb:CreateTexture(nil, "BORDER"); t:SetColorTexture(0.62, 0.5, 0.24, 1)
    t:SetPoint(e[1]); t:SetPoint(e[2]); if e[3] then t:SetHeight(1) else t:SetWidth(1) end
  end
  local okM, money = pcall(CreateFrame, "Frame", "OneForAllAHTabMoney", mb, "SmallMoneyFrameTemplate")
  if okM and money then
    money:ClearAllPoints(); money:SetPoint("RIGHT", mb, "RIGHT", 4, 0)
    if MoneyFrame_SetType then pcall(MoneyFrame_SetType, money, "PLAYER") end
    if MoneyFrame_UpdateMoney then pcall(MoneyFrame_UpdateMoney, money) end
    content.money = money
  else -- (no money frame template: our own text, drawn when the page shows)
    local mt = txt(mb, "GameFontHighlight"); mt:SetPoint("RIGHT", -8, 0); content.moneyText = mt
  end
  -- any other tab (Blizzard's or another addon's) closes ours
  -- shown / hidden by the tab (ours or LibAHTab's): draw when shown, back to the played character when hidden
  content:SetScript("OnShow", function() FLT.SafeCall("AHTab", AT.OnShown) end)
  content:SetScript("OnHide", function() FLT.SafeCall("AHTab", AT.OnHidden) end)
  if AS then AS.onDone = function() paintStatus(); AT.Refresh() end; AS.onStart = function() AT.Refresh() end end
end

-- the tab: into the auction house's tab list, behind the last one (so the game shows it selected like its own)
-- the tab (beta14, user 01.12.: "immer noch nicht sichtbar. vielleicht schaust du mal bei auctionator rein"): Auctionator and TSM put
-- their tabs up with the library LibAHTab (its public calls: CreateTab, GetButton, SetSelected) - when it is loaded, ours goes through it
-- too, so all those tabs select and deselect each other and sit in one row behind the game's tabs (nothing of it is shipped with
-- OneForAll). Without it, an own tab the same way: behind the game's last tab, the game's page emptied (SetDisplayMode with no
-- frames), the game's tabs deselected, ours selected.
local own -- the own tab when there is no LibAHTab
-- the tab's width again (6.9.0-beta5, Discord hibiscus69_ / archdruidbris 03./04.12.: a tab thousands of pixels wide - while TSM's own
-- window shows, it shrinks the auction house to scale 0.001, and a tab made then measures its text at that scale): fitted again
-- whenever the auction house is at a normal scale - after its SetScale, when it or the tab is shown
local function fitTab()
  local ah = AuctionHouseFrame
  if not (tab and PanelTemplates_TabResize and type(ah) == "table") then return end
  local sc = ah.GetScale and ah:GetScale() or 1
  if sc and sc >= 0.5 then pcall(PanelTemplates_TabResize, tab, 20, nil, 70) end
end
local fitHooked
local function hookFit()
  local ah = AuctionHouseFrame
  if fitHooked or not (tab and type(ah) == "table" and hooksecurefunc) then return end
  fitHooked = true
  pcall(hooksecurefunc, ah, "SetScale", fitTab)
  if ah.HookScript then pcall(ah.HookScript, ah, "OnShow", fitTab) end
  if tab.HookScript then pcall(tab.HookScript, tab, "OnShow", fitTab) end
  fitTab()
end
AT._fitTab = fitTab -- (tests)
local function makeTab()
  local ah = AuctionHouseFrame
  if tab then hookFit(); return end
  if not (content and type(ah) == "table") then return end
  local lib = LibStub and LibStub("LibAHTab-1-0", true)
  if lib and lib.CreateTab then
    local ok = pcall(function()
      if not lib:DoesIDExist("OneForAll") then lib:CreateTab("OneForAll", content, "OFA", "OneForAll") end
      tab = lib:GetButton("OneForAll")
    end)
    if ok and tab then hookFit(); return end
    tab = nil
  end
  local tabs = type(ah.Tabs) == "table" and ah.Tabs or {}
  local last = tabs[#tabs] -- (the game's last tab)
  -- 6.20.0-beta6 (user 21.12.2026: "wie andere addons das machen"): the tab hangs on a frame of OUR OWN, as LibAHTab does it - the
  -- template (parentArray="Tabs") puts every tab made from it into its parent's Tabs list, and with the auction house itself as the
  -- parent ours stood in the GAME's AuctionHouseFrame.Tabs (6.7.1 - 6.20.0-beta5). Nothing of ours is written into that frame now.
  local root = CreateFrame("Frame", nil, ah)
  root:SetSize(10, 10)
  if last then root:SetPoint("TOPLEFT", last, "TOPRIGHT") else root:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", 20, 2) end
  local ok, b = pcall(CreateFrame, "Button", "OneForAllAHTab", root, "AuctionHouseFrameDisplayModeTabTemplate")
  if not (ok and b) then root:Hide(); return end
  tab, own = b, true
  tab:SetText("OFA")
  if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 20, nil, 70) end
  -- the gap of LibAHTab: 3, -14 only on the old Classic clients - WoW Forever is WOW_PROJECT_CAMELOT (6.7.1, user 01.12.: "da stimmt das
  -- spacing nicht", the tab ran 14 px into "Auctions")
  local offset = 3
  if WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE and WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then offset = -14 end
  tab:SetPoint("TOPLEFT", root, "TOPLEFT", last and offset or 0, 0)
  if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, tab) end
  tab:SetScript("OnClick", function(self)
    if ah.SetDisplayMode then pcall(ah.SetDisplayMode, ah, {}) end -- (the game's page frames hidden)
    for _, t in ipairs(tabs) do if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, t) end end
    if PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, self) end
    if ah.SetTitle then pcall(ah.SetTitle, ah, "OneForAll") end
    content:Show()
  end)
  -- one of the game's tabs: ours deselected, its page back
  if ah.SetDisplayMode then
    hooksecurefunc(ah, "SetDisplayMode", function(_, mode)
      if type(mode) == "table" and #mode > 0 then
        content:Hide()
        if PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, tab) end
      end
    end)
  end
  hookFit()
end
AT._own = function() return own end -- (tests)

function AT.Show()
  if not content then return end
  local lib = not own and LibStub and LibStub("LibAHTab-1-0", true)
  if lib and tab then pcall(lib.SetSelected, lib, "OneForAll") elseif tab and tab:GetScript("OnClick") then tab:GetScript("OnClick")(tab) else content:Show() end
end
function AT.OnShown()
  if content.paintUnit then content.paintUnit() end
  if content.money and MoneyFrame_UpdateMoney then pcall(MoneyFrame_UpdateMoney, content.money) end
  if content.moneyText and GetMoney then content.moneyText:SetText(money(GetMoney())) end
  paintStatus(); paintNav(); AT.Refresh()
end
local function idle() local f = UI.GearPlannerInstance; if f and f.Idle then f.Idle() end end -- (nothing runs on for the tab)
function AT.OnHidden()
  picked = nil; building, again, againFull = false, nil, nil
  idle()
  if AT.CloseBuy then AT.CloseBuy() end
  local W = Who(); if W.Set then W.Set(nil) end -- (back to the played character)
end
function AT.Hide() if content then content:Hide() end end

-- BUYING ---------------------------------------------------------------------------------------------------------------
local job -- the item being looked up: { e, name, key, step }
local bev = CreateFrame("Frame")
local function stopJob() job = nil; bev:UnregisterAllEvents() end
local function say(s) if FLT.Msg then FLT.Msg(s) end end
local SORT
local function sorts()
  if not SORT then
    local E = Enum and Enum.AuctionHouseSortOrder
    SORT = { { sortOrder = E and E.Price or 0, reverseSort = false } }
  end
  return SORT
end
-- the game's own buy page for the item: only when the game blocks our purchase
local function open(r)
  local ah = AuctionHouseFrame
  if not (r and ah and ah.SelectBrowseResult) then return end
  AT.Hide()
  ah:SelectBrowseResult(r)
  ah.displayMode = nil -- (as Auctionator does: "prevents bag items breaking in some scenarios")
end

-- the buy page inside the tab (beta18, like Auctionator's): Back, the item, its listings; a click on one asks, "Accept" buys
local bv, dlg, buying
local listings, lrows = {}, {}
local BCOLS = { { "price", N"Buyout Price", 0 }, { "qty", N"Available", 110 }, { "ilvl", N"Item Level", 110 } }
local function header(parent, cols)
  local head = CreateFrame("Frame", nil, parent); head:SetHeight(24)
  local x = 0
  for c = #cols, 1, -1 do
    local col = cols[c]
    local hb = columnTab(head) -- (beta12: the game's column tabs)
    if col[3] > 0 then hb:SetPoint("TOPRIGHT", x, 0); hb:SetSize(col[3], 24); x = x - col[3]
    else hb:SetPoint("TOPLEFT", 0, 0); hb:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", x, 0) end
    local fs = txt(hb, "GameFontHighlightSmall"); fs:SetText(L[col[2]])
    fs:SetPoint("LEFT", 8, 0); fs:SetPoint("RIGHT", -8, 0); fs:SetJustifyH(col[3] > 0 and "RIGHT" or "LEFT")
  end
  return head
end
local function search()
  local A = C_AuctionHouse
  if not (bv and bv.r and A and A.SendSearchQuery) then return end
  bv.empty:SetText(L["Loading..."]); bv.empty:Show()
  pcall(A.SendSearchQuery, bv.r.itemKey, sorts(), true)
end
local function readListings()
  local A = C_AuctionHouse
  wipe(listings)
  local key = bv.r.itemKey
  local n = A.GetNumItemSearchResults and A.GetNumItemSearchResults(key) or 0
  local lvl = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
  for i = 1, n do
    local r = A.GetItemSearchResultInfo(key, i)
    if type(r) == "table" and r.buyoutAmount and r.buyoutAmount > 0 then
      r.ilvl = r.itemLink and lvl and lvl(r.itemLink) or nil
      listings[#listings + 1] = r
    end
  end
  table.sort(listings, function(a, b) return a.buyoutAmount < b.buyoutAmount end)
end
local function paintListings()
  for _, r in ipairs(lrows) do r:Hide() end
  local w = bv.list:GetWidth(); if w and w > 0 then bv.child:SetWidth(w) end
  for i, l in ipairs(listings) do
    local r = lrows[i]
    if not r then
      r = CreateFrame("Button", nil, bv.child); r:SetHeight(22)
      r.stripe = r:CreateTexture(nil, "BACKGROUND"); r.stripe:SetAllPoints()
      r.mine = r:CreateTexture(nil, "BORDER"); r.mine:SetAllPoints(); atlas(r.mine, "auctionhouse-ui-row-select", 0.3, 0.5, 1, 0.18)
      local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); atlas(hl, "auctionhouse-ui-row-highlight", 1, 1, 1, 0.08); hl:SetBlendMode("ADD")
      r.cells = {}
      local x = -4
      for c = #BCOLS, 2, -1 do
        local fs = txt(r, "GameFontHighlightSmall"); fs:SetWidth(BCOLS[c][3] - 12); fs:SetPoint("RIGHT", x - 4, 0); fs:SetJustifyH("RIGHT")
        r.cells[BCOLS[c][1]] = fs; x = x - BCOLS[c][3]
      end
      r.cells.price = txt(r, "GameFontHighlightSmall"); r.cells.price:SetPoint("LEFT", 8, 0); r.cells.price:SetPoint("RIGHT", x - 4, 0)
      r.cells.price:SetJustifyH("RIGHT")
      r:SetScript("OnClick", function(self) if self.l and not self.l.containsOwnerItem then AT.Ask(self.l) end end)
      r:SetScript("OnEnter", function(self)
        if not (self.l and self.l.itemLink) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetHyperlink, GameTooltip, self.l.itemLink); GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      lrows[i] = r
    end
    r.l = l
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(i - 1) * 22); r:SetPoint("RIGHT", bv.child, "RIGHT", 0, 0); r:Show()
    atlas(r.stripe, i % 2 == 1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2", 1, 1, 1, i % 2 == 1 and 0.03 or 0.0)
    r.mine:SetShown(l.containsOwnerItem and true or false)
    r.cells.price:SetText(money(l.buyoutAmount)); r.cells.qty:SetText(tostring(l.quantity or 1)); r.cells.ilvl:SetText(l.ilvl and tostring(l.ilvl) or "")
    r:SetAlpha(l.containsOwnerItem and 0.6 or 1)
  end
  bv.child:SetHeight(math.max(1, #listings * 22))
  bv.empty:SetText(L["Nothing on sale."]); bv.empty:SetShown(#listings == 0)
end
local function makeBuyView()
  local host = content.listFrame
  -- (beta12: also over the column tabs, which sit above the list's frame now)
  bv = CreateFrame("Frame", nil, content); bv:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 26); bv:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT"); bv:SetFrameLevel((host:GetFrameLevel() or 1) + 10); bv:EnableMouse(true); bv:Hide()
  local bg = bv:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); atlas(bg, "auctionhouse-background-index", 0.06, 0.055, 0.05, 1)
  local back = greyButton(bv, 100, 22); back:SetPoint("TOPLEFT", 6, -6)
  back:SetText(L["Back"]); back:SetScript("OnClick", function() AT.CloseBuy() end)
  bv.icon = bv:CreateTexture(nil, "ARTWORK"); bv.icon:SetSize(36, 36); bv.icon:SetPoint("TOPLEFT", 10, -38)
  bv.name = txt(bv, "GameFontNormalLarge"); bv.name:SetPoint("LEFT", bv.icon, "RIGHT", 12, 0); bv.name:SetPoint("RIGHT", -60, 0)
  local okR, rb = pcall(CreateFrame, "Button", nil, bv, "RefreshButtonTemplate")
  if not okR or not rb then rb = CreateFrame("Button", nil, bv, "UIPanelButtonTemplate"); rb:SetSize(80, 22); rb:SetText(L["Refresh"]) end
  rb:SetPoint("RIGHT", bv, "TOPRIGHT", -6, -56); rb:SetScript("OnClick", search)
  local box = CreateFrame("Frame", nil, bv); box:SetPoint("TOPLEFT", 0, -108); box:SetPoint("BOTTOMRIGHT", 0, 0); inset(box, "auctionhouse-background-index")
  local head = header(bv, BCOLS); head:SetPoint("BOTTOMLEFT", box, "TOPLEFT", 4, -2); head:SetPoint("BOTTOMRIGHT", box, "TOPRIGHT", -4, -2)
  bv.list = minimalBar(CreateFrame("ScrollFrame", nil, bv, "UIPanelScrollFrameTemplate"), 12) -- (its bar sits over the list's, which the page covers)
  bv.list:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -4); bv.list:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 4)
  bv.child = CreateFrame("Frame", nil, bv.list); bv.child:SetSize(400, 1); bv.list:SetScrollChild(bv.child)
  if UI.WheelStep then UI.WheelStep(bv.list, 44) end
  bv.empty = FLT.NewFS(bv, nil, "OVERLAY", "GameFontDisable"); bv.empty:SetPoint("CENTER", 0, -30)
  -- its listings: while the page is open
  bv:SetScript("OnEvent", function(_, _, key)
    if type(key) == "table" and bv.r and key.itemID ~= bv.r.itemKey.itemID then return end
    readListings(); paintListings()
  end)
  bv:SetScript("OnShow", function(self) self:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED"); pcall(self.RegisterEvent, self, "ITEM_SEARCH_RESULTS_ADDED") end)
  bv:SetScript("OnHide", function(self) self:UnregisterAllEvents(); if dlg then dlg:Hide() end end)
end
-- the question in the game's dialog look (beta18, user 01.12. 12:04: "das bild zum kauf bestaetigen bitte hier auch in blizzard UI halten")
local function makeDialog()
  dlg = CreateFrame("Frame", nil, bv); dlg:SetSize(380, 150); dlg:SetPoint("CENTER", bv, "CENTER", 0, -10)
  dlg:SetFrameStrata("DIALOG"); dlg:EnableMouse(true); dlg:Hide()
  local bg = dlg:CreateTexture(nil, "BACKGROUND"); bg:SetPoint("TOPLEFT", 6, -8); bg:SetPoint("BOTTOMRIGHT", -6, 8); bg:SetColorTexture(0, 0, 0, 0.85)
  local ok, ns = pcall(CreateFrame, "Frame", nil, dlg, "NineSlicePanelTemplate")
  if ok and ns then
    ns:SetAllPoints()
    if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then pcall(NineSliceUtil.ApplyLayoutByName, ns, "Dialog") end
  end
  dlg.text = txt(dlg, "GameFontHighlightLarge"); dlg.text:SetPoint("TOP", 0, -22); dlg.text:SetJustifyH("CENTER")
  dlg.icon = dlg:CreateTexture(nil, "ARTWORK"); dlg.icon:SetSize(36, 36); dlg.icon:SetPoint("TOPLEFT", 70, -50)
  dlg.name = txt(dlg, "GameFontNormal"); dlg.name:SetPoint("LEFT", dlg.icon, "RIGHT", 10, 0); dlg.name:SetPoint("RIGHT", -20, 0)
  local yes = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate"); yes:SetSize(120, 22); yes:SetPoint("BOTTOMRIGHT", dlg, "BOTTOM", -4, 20)
  yes:SetText(L["Accept"])
  local no = CreateFrame("Button", nil, dlg, "UIPanelButtonTemplate"); no:SetSize(120, 22); no:SetPoint("BOTTOMLEFT", dlg, "BOTTOM", 4, 20)
  no:SetText(L["Cancel"]); no:SetScript("OnClick", function() dlg:Hide() end)
  -- the purchase: straight on this click, as Auctionator's dialog does it
  yes:SetScript("OnClick", function()
    local l = dlg.l
    if l then
      buying = bv.r
      C_AuctionHouse.PlaceBid(l.auctionID, l.buyoutAmount)
      buying = nil
    end
    dlg:Hide()
    if C_Timer then C_Timer.After(1, function() if bv and bv:IsShown() then search() end end) end
  end)
end
function AT.Ask(l)
  if not dlg then makeDialog() end
  dlg.l = l
  dlg.text:SetText(string.format(L["Paying %s for one item"], money(l.buyoutAmount)))
  dlg.icon:SetTexture(bv.icon:GetTexture()); dlg.name:SetText(bv.name:GetText() or "")
  dlg:Show(); if dlg.Raise then dlg:Raise() end
end
local function showBuy(r, e, nm)
  if not bv then makeBuyView() end
  bv.r = r
  local _, link, q, _, _, _, _, _, _, icon = GetItemInfo(e.link or e.id)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  bv.icon:SetTexture(icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
  bv.name:SetText((c and c.hex or "|cffffffff") .. (nm or e.name or "?") .. "|r")
  wipe(listings); paintListings()
  for _, w in ipairs({ buyBtn, buyText }) do w:Hide() end
  bv:Show(); search()
end
function AT.CloseBuy()
  if not bv or not bv:IsShown() then return end
  bv:Hide(); bv.r = nil
  for _, w in ipairs({ buyBtn, buyText }) do w:Show() end
end
-- the game blocked the purchase: its own buy page for that item, the player buys there with the game's Buyout button
local blockEv = CreateFrame("Frame")
blockEv:RegisterEvent("ADDON_ACTION_BLOCKED")
blockEv:SetScript("OnEvent", function(_, _, addon)
  if addon ~= ADDON or not buying then return end
  local r = buying; buying = nil
  say(L["The game did not let OneForAll buy this - it is opened on the auction house's Buy page, buy it there."])
  if C_Timer then C_Timer.After(0, function() AT.CloseBuy(); FLT.SafeCall("AHTab", open, r) end) end
end)
local function pickKey()
  local A = C_AuctionHouse
  local res = A.GetBrowseResults and A.GetBrowseResults() or {}
  local e = job.e
  for _, r in ipairs(res) do
    local k = r.itemKey
    if k and k.itemID == e.id then
      if not e.link then return r end
      local info = A.GetItemKeyInfo and A.GetItemKeyInfo(k) -- a bonus variant: the key whose name is the variant's
      if info and info.itemName == job.name then return r end
    end
  end
end
local function browse()
  local A = C_AuctionHouse
  job.step = "browse"
  local ok, err = pcall(A.SendBrowseQuery, { searchString = job.name, sorts = sorts(), filters = {}, itemClassFilters = {} })
  if not ok then stopJob(); say(tostring(err)) end
end
bev:SetScript("OnEvent", function(_, event, a1)
  if not job then return end
  local A = C_AuctionHouse
  if event == "GET_ITEM_INFO_RECEIVED" then
    if job.step ~= "name" then return end
    job.name = GetItemInfo(job.e.link or job.e.id)
    if job.name then say(string.format(L["Looking up %s in the auction house..."], job.name)); browse() end
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
    if job.step ~= "browse" then return end
    local r = pickKey()
    if not r then
      if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" and not job.e.link then
        say(string.format(L["%s is not on sale any more."], job.e.name or ("item " .. job.e.id))); stopJob()
      end
      return
    end
    local e, nm = job.e, job.name
    stopJob()
    showBuy(r, e, nm)
  end
end)
function AT.Buy(e)
  local A = C_AuctionHouse
  if not (A and A.SendBrowseQuery and A.SendSearchQuery and A.PlaceBid and AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
    say(L["Open the auction house to buy."]); return
  end
  stopJob()
  job = { e = e, name = GetItemInfo(e.link or e.id) or e.name, step = "name" }
  bev:RegisterEvent("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  bev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  pcall(bev.RegisterEvent, bev, "ITEM_KEY_ITEM_INFO_RECEIVED")
  if job.name then say(string.format(L["Looking up %s in the auction house..."], job.name)); browse()
  elseif C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, e.id) end -- the name first, then on
  local my = job
  if C_Timer then C_Timer.After(10, function()
    if job == my then stopJob(); say(L["The auction house did not answer - try again in a moment."]) end
  end) end
end

-- events --------------------------------------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
local redrawDue = false
ev:SetScript("OnEvent", function(_, e, id, success)
  if e == "AUCTION_HOUSE_SHOW" then
    if not on() then if tab then tab:Hide() end return end
    -- (6.19.0 - 6.20.0-beta5 made no tab with a controller / the Gamepad UI, because one player's controller UI was tainted -
    -- taken out in beta6, user 21.12.2026: a feature is not switched off for one report; the tab is there for everyone again)
    FLT.SafeCall("AHTab", build)
    -- the tab one frame later, after Auctionator / TSM added theirs on this same event (so ours is the last); 1 s before
    -- (6.7.0, user 01.12. 17:31: "ja bitte kuerzer")
    if C_Timer then C_Timer.After(0, function() FLT.SafeCall("AHTab", makeTab); if tab then tab:Show() end end) else makeTab() end
    if tab then tab:Show() end
    paintStatus()
    ev:RegisterEvent("GET_ITEM_INFO_RECEIVED"); ev:RegisterEvent("BAG_UPDATE_DELAYED")
  elseif e == "AUCTION_HOUSE_CLOSED" then
    ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED"); ev:UnregisterEvent("BAG_UPDATE_DELAYED")
    stopJob()
    if content and content:IsShown() then AT.Hide() end
    idle()
  elseif content and content:IsShown() then
    if e == "GET_ITEM_INFO_RECEIVED" and (success == false or (FLT.GearPlannerWants and not FLT.GearPlannerWants(id))) then return end
    if redrawDue or building or (bv and bv:IsShown()) then return end -- (not under the buy page either, beta19)
    redrawDue = true
    local function redraw() redrawDue = false; paintStatus(); AT.Refresh() end
    if C_Timer then C_Timer.After(1.5, function() FLT.SafeCall("AHTab", redraw) end) else redraw() end
  end
end)
AT._build, AT._makeTab, AT._slots, AT._data = build, makeTab, slots, data -- (tests)
