local _, FLT = ...
FLT.DOT = FLT.DOT or "·"
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local unpack = unpack or table.unpack

-- Armory > Gear Sets (6.11.0-beta13, user 06.12.2026: "koennten wir unter den gearplanner noch 'Gear Sets' machen? und das ganze selbst
-- planen?"): our own gear sets (data and logic: UI/GearValue.lua "Gear sets").
-- beta14 (user 22:19: "die gleiche characteransicht wie in gear planner. und rechts daneben die einstellungsmoeglichkeiten und die
-- auswahl des jeweiligen gears. auch sollte eine schnell auswahl moeglich sein wie bei dem addon itemrack. man sollte auch ein Icon
-- pro set vergeben koennen"): left the character as in the Gear Planner, wearing the chosen set - pointing at a slot folds out the
-- other items the player owns for it (a click takes one, a right-click empties the slot); right the set's icon, name, specs and
-- buttons, below them the list of the sets. Only the idea of the fold-out is ItemRack's - nothing of that addon is used.
-- Built when the view opens first; redrawn only while it is shown; the fold-out's OnUpdate runs only while it is open.

local TEXT, DIM = { 0.92, 0.90, 0.84 }, { 0.62, 0.60, 0.56 }
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
-- the character window's slots as the Gear Planner lays them out: { slot, the game's slot name, not part of a set }
local DOLL = {
  { 1, "HeadSlot" }, { 2, "NeckSlot" }, { 3, "ShoulderSlot" }, { 15, "BackSlot" }, { 5, "ChestSlot" }, { 4, "ShirtSlot", true },
  { 19, "TabardSlot", true }, { 9, "WristSlot" }, { 10, "HandsSlot" }, { 6, "WaistSlot" }, { 7, "LegsSlot" }, { 8, "FeetSlot" },
  { 11, "Finger0Slot" }, { 12, "Finger1Slot" }, { 13, "Trinket0Slot" }, { 14, "Trinket1Slot" },
  { 16, "MainHandSlot" }, { 17, "SecondaryHandSlot" }, { 18, "RangedSlot" },
}
local PAIR = { [11] = { 11, 12 }, [12] = { 12, 11 }, [13] = { 13, 14 }, [14] = { 14, 13 }, [16] = { 16, 17 }, [17] = { 17, 16 } }
-- icons a set can get besides the ones of its items
local ICONS = { -- (beta17: more of them, user 07.12.2026 "kannst du noch mehr icons hinzufuegen?")
  -- weapons and armor
  "INV_Sword_27", "INV_Weapon_ShortBlade_05", "INV_Axe_09", "INV_Mace_01", "INV_Staff_13", "INV_Shield_06", "INV_Weapon_Bow_07",
  "INV_Weapon_Rifle_01", "INV_Weapon_Crossbow_01", "INV_Wand_01", "Ability_DualWield", "Ability_Defend", "INV_Chest_Plate04",
  "INV_Chest_Chain_04", "INV_Chest_Leather_08", "INV_Chest_Cloth_17",
  -- stances, forms, classes
  "Ability_Warrior_OffensiveStance", "Ability_Warrior_DefensiveStance", "Ability_Racial_Avatar", "Ability_Racial_BearForm",
  "Ability_Druid_CatForm", "Ability_Druid_TravelForm", "Spell_Nature_ForceOfNature", "Ability_Stealth", "Ability_BackStab",
  "Ability_Marksmanship", "Ability_Hunter_BeastTaming", "Ability_Hunter_SwiftStrike", "Ability_Hunter_Pet_Bear", "Ability_Hunter_Pet_Wolf",
  -- healing and holy
  "Spell_Holy_HolyBolt", "Spell_Holy_FlashHeal", "Spell_Holy_PowerWordShield", "Spell_Holy_SealOfMight", "Spell_Holy_DevotionAura",
  "Spell_Holy_AuraOfLight", "Spell_Nature_HealingTouch", "Spell_Nature_Rejuvenation", "Spell_Nature_MagicImmunity",
  -- damage spells
  "Spell_Fire_FireBolt02", "Spell_Fire_FlameBolt", "Spell_Frost_FrostBolt02", "Spell_Frost_FrostArmor02", "Spell_Holy_MagicalSentry",
  "Spell_Shadow_ShadowBolt", "Spell_Shadow_Shadowform", "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Nature_Lightning",
  "Spell_Nature_LightningShield", "Spell_Nature_StarFall",
  -- resistances
  "Spell_Fire_FireArmor", "Spell_Frost_FrostWard", "Spell_Nature_ResistNature", "Spell_Shadow_AntiShadow",
  -- the rest: PvP, professions, travel
  "INV_BannerPVP_01", "INV_BannerPVP_02", "Trade_Fishing", "Trade_Mining", "Trade_Herbalism", "Trade_BlackSmithing", "Trade_Engineering",
  "INV_Misc_Pelt_Wolf_01", "Ability_Mount_RidingHorse", "Ability_Mount_WhiteTiger", "INV_Misc_Coin_01", "INV_Misc_Bag_08",
  "INV_Misc_Head_Dragon_01" }

local function newText(parent, template, w, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", template or "GameFontHighlightSmall")
  if w then fs:SetWidth(w) end
  fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
  if color then fs:SetTextColor(FLT.TextC(unpack(color))) end
  return fs
end
local function slotWord(slot)
  local n = FLT.GEAR_SLOT_NAME and FLT.GEAR_SLOT_NAME[slot]
  return n and (FLT.SlotWord and FLT.SlotWord(n) or L[n]) or tostring(slot)
end
local function itemID(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
local function itemIcon(link) local id = itemID(link); return id and GetItemInfoInstant and select(5, GetItemInfoInstant(id)) or nil end
local function qcolor(q)
  local c = q and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
end
-- a square icon button in the look of the Gear Planner's slots
local function iconButton(parent, size)
  local b = CreateFrame("Button", nil, parent); b:SetSize(size, size)
  b.card = UI.Card(b, b, 4, { 0.28, 0.25, 0.20, 0.90 }, { 0.05, 0.05, 0.06, 0.95 }, "BACKGROUND", 0)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 3, -3); hl:SetPoint("BOTTOMRIGHT", -3, 3)
  hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square"); hl:SetBlendMode("ADD")
  return b
end
-- 6.15.0-beta4 (user 12.12.2026: "eine anzeige ... ob ein item getragen, in der bag, oder bank liegt. wenn bank soll das deutlich gemacht
-- werden, z.B. leicht rot umrandet"): where the set's item is now - worn, bags, bank (the bank as of its last visit, or the game's count
-- with the bank) or nowhere
local LOC = {
  worn = { "Interface\\RaidFrame\\ReadyCheck-Ready", false },
  bags = { "Interface\\Icons\\INV_Misc_Bag_08", true },
  bank = { "Interface\\Minimap\\Tracking\\Banker", false },
  none = { "Interface\\RaidFrame\\ReadyCheck-NotReady", false },
}
local function whereIs(id)
  if not id then return nil end
  if FLT.IsWorn(id) then return "worn" end
  -- (beta5, user 12.12.2026 "warum wird da ueberall X angezeigt?": beta4 asked the global IsEquippedItem / GetItemCount, which the
  -- Forever client does not have - everything was "nowhere")
  local bags = FLT.ItemCount(id)
  if bags > 0 or (FLT.bagItems and FLT.bagItems[id]) then return "bags" end
  if FLT.bankItems and FLT.bankItems[id] then return "bank" end
  if FLT.ItemCount(id, true) > bags then return "bank" end
  return "none"
end
FLT.GearSetWhere = whereIs -- (for the tests)

function UI.CreateGearSetView(body)
  -- (looked up when used: the Value code may load after this page is built)
  local GV = setmetatable({}, { __index = function(_, k) return FLT.GearValue and FLT.GearValue[k] end })
  local view = CreateFrame("Frame", nil, body); view:SetAllPoints(); view:Hide()
  -- beta16 (user 07.12.2026: "die button dann oben nur 'Save' und 'New set' nennen ... es soll nicht mehr am gear haengen"): the
  -- page edits a COPY of the chosen set (draft: name, icon, specs, items); "Save" makes it the set. Picking another set or leaving
  -- the page drops unsaved changes.
  local selected -- the chosen set (its table)
  local draft, dirty -- its edited copy; true = differs from the saved set
  local refresh
  local function pick(set)
    selected, dirty, draft = set, false, nil
    if set then
      draft = { name = set.name, icon = set.icon, specs = {}, items = {} }
      for k, v in pairs(set.specs or {}) do draft.specs[k] = v end
      for k, v in pairs(set.items or {}) do draft.items[k] = v end
    end
  end

  local function specText(set)
    local t = {}
    for _, o in ipairs(GV.OtherSpecs()) do if set.specs and set.specs[o.key] then t[#t + 1] = o.label end end
    return #t > 0 and table.concat(t, ", ") or nil
  end
  -- the set's own icon, else the one of its weapon / chest / head
  local function setIcon(set) return GV.SetIcon(set) end

  -- LEFT: the character, as in the Gear Planner (same size, picture, model and slot places) ------------------------------------
  local doll = CreateFrame("Frame", nil, view); doll:SetPoint("TOPLEFT", 0, -7); doll:SetSize(350, 474) -- (beta22: as the Gear Planner's panel now)
  UI.Column(doll, 4)
  local bgClip = UI.RaceBackdrop(doll, 3, -3, -3, 3)
  do -- the picture's top fades into the dark, so the name stays readable (as in the Gear Planner)
    local r, g, b = 0.045, 0.045, 0.055
    local tf = CreateFrame("Frame", nil, bgClip); tf:SetAllPoints(); tf:SetFrameLevel(bgClip:GetFrameLevel() + 3)
    local STOPS = { { 0, 0.92 }, { 18, 0.85 }, { 38, 0.6 }, { 62, 0.25 }, { 90, 0 } }
    for i = 1, #STOPS - 1 do
      local y1, a1, y2, a2 = STOPS[i][1], STOPS[i][2], STOPS[i + 1][1], STOPS[i + 1][2]
      local t = tf:CreateTexture(nil, "BACKGROUND"); t:SetColorTexture(1, 1, 1, 1)
      t:SetPoint("TOPLEFT", 0, -y1); t:SetPoint("TOPRIGHT", 0, -y1); t:SetHeight(y2 - y1)
      if not (t.SetGradient and CreateColor and pcall(t.SetGradient, t, "VERTICAL", CreateColor(r, g, b, a2), CreateColor(r, g, b, a1))) then
        if t.SetGradientAlpha then t:SetGradientAlpha("VERTICAL", r, g, b, a2, r, g, b, a1) else t:SetColorTexture(r, g, b, (a1 + a2) / 2) end
      end
    end
  end
  -- the head as in the Gear Planner (beta45, user 07.12.2026: "den gleichen header auch in gear sets, aber ohne den spec ... nur als
  -- anzeige das aktuelle set mit dem icon davor ... keinen pfeil"): face, name, level and class, and the shown set with its icon
  local FACE = 50
  local head = CreateFrame("Frame", nil, doll); head:SetSize(330, 54); head:SetPoint("TOP", 0, -10)
  head:SetFrameLevel(bgClip:GetFrameLevel() + 5)
  local face = head:CreateTexture(nil, "ARTWORK"); face:SetSize(FACE, FACE); face:SetPoint("LEFT")
  local who = newText(head, "GameFontNormal", nil, { 1, 0.82, 0 }); who:SetPoint("LEFT", head, "LEFT", FACE + 8, 1)
  local nameFS = newText(head, "GameFontNormalLarge", nil, { 1, 0.82, 0 }); nameFS:SetPoint("BOTTOMLEFT", who, "TOPLEFT", 0, 1)
  local setTex = head:CreateTexture(nil, "ARTWORK"); setTex:SetSize(15, 15); setTex:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -2)
  setTex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local setFS = newText(head, "GameFontHighlight", nil, { 0.78, 0.78, 0.78 }); setFS:SetPoint("LEFT", setTex, "RIGHT", 5, 0)
  local function refreshHead()
    if SetPortraitTexture then SetPortraitTexture(face, "player") end
    local className, cls = UnitClass("player")
    local cc = type(RAID_CLASS_COLORS) == "table" and cls and RAID_CLASS_COLORS[cls]
    nameFS:SetText(FLT.MyName()) -- first and surname (6.15.0-beta2)
    who:SetText(string.format(L["Level %s"], UnitLevel and UnitLevel("player") or 0) .. " |c" .. (cc and cc.colorStr or "ffffffff") .. (className or "") .. "|r")
    setTex:SetShown(draft ~= nil); setFS:SetText(draft and draft.name or "")
    if draft then setTex:SetTexture(GV.SetIcon(draft)) end
    head:SetWidth(FACE + 8 + math.max(nameFS:GetStringWidth() or 80, who:GetStringWidth() or 100, draft and (20 + (setFS:GetStringWidth() or 60)) or 0))
  end
  local model = CreateFrame("DressUpModel", nil, doll)
  model:SetPoint("TOPLEFT", 58, -52); model:SetPoint("BOTTOMRIGHT", -58, 60)
  -- Gear Score and average item level of the set shown (without a set: of what you wear), bottom right (6.19.0-beta5, QoL "gearScore")
  local gsLabel = FLT.GearScore and FLT.GearScore.Label(doll, function()
    if not draft then return FLT.GearScore.Player() end
    local _, class = UnitClass("player")
    return FLT.GearScore.Of(function(slot) return draft.items[slot] end, class)
  end)
  if gsLabel then gsLabel:SetPoint("BOTTOMRIGHT", -12, 27) end -- (right of the weapon slots, on their height)
  local zoom, modelFor = 0, nil
  -- the model wears the chosen set; reloaded only when the set or its items change (a reload on every redraw flickers)
  local function loadModel(force)
    local sig = draft and "set" or ""
    if draft then for _, s in ipairs(DOLL) do sig = sig .. "," .. tostring(draft.items[s[1]]) end end
    if not force and sig == modelFor then return end
    modelFor = sig
    if model.SetUnit then pcall(model.SetUnit, model, "player") end
    if draft and model.TryOn then
      if model.Undress then pcall(model.Undress, model) end -- (empty means empty: only the set's items)
      for _, s in ipairs(DOLL) do local l = draft.items[s[1]]; if l then pcall(model.TryOn, model, l) end end
    end
    zoom = 0; if model.SetPortraitZoom then model:SetPortraitZoom(0) end
    if model.SetFacing then model:SetFacing(0) end
  end
  model:EnableMouse(true); model:EnableMouseWheel(true)
  model:SetScript("OnMouseWheel", function(self, delta)
    zoom = math.max(0, math.min(0.9, zoom + delta * 0.1))
    if self.SetPortraitZoom then self:SetPortraitZoom(zoom) end
  end)
  local function dragUpdate(self)
    local x = GetCursorPosition()
    self:SetFacing(self.dragFacing + (x - self.dragX) / (80 * self:GetEffectiveScale()))
  end
  model:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" or not self.GetFacing then return end
    self.dragX = GetCursorPosition(); self.dragFacing = self:GetFacing() or 0
    self:SetScript("OnUpdate", dragUpdate)
  end)
  local function stopDrag(self) self:SetScript("OnUpdate", nil) end
  model:SetScript("OnMouseUp", stopDrag); model:SetScript("OnHide", stopDrag)

  -- the items a slot can take: what is worn there (or on its twin slot), what the bags and the bank hold -> { link, where }
  local function candidates(slot)
    local out, seen = {}, {}
    local function add(link, id, where)
      id = id or itemID(link)
      if not id then return end
      local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
      local slots = loc and FLT.GEAR_LOC_SLOTS and FLT.GEAR_LOC_SLOTS[loc]
      local fits = false
      for _, s in ipairs(slots or {}) do if s == slot then fits = true end end
      if loc == "INVTYPE_WEAPON" and slot == 17 and not (FLT.CanDualWield and FLT.CanDualWield()) then fits = false end
      if not fits or (FLT.GearCanUse and not FLT.GearCanUse(loc, cid, sub)) then return end
      local str = link and link:match("item:[%-%d:]+") or ("item:" .. id)
      local sig = GV.ItemSig(str)
      if seen[sig] then return end
      seen[sig] = true
      out[#out + 1] = { link = str, where = where }
    end
    for _, s in ipairs(PAIR[slot] or { slot }) do add(FLT.Str(GetInventoryItemLink and GetInventoryItemLink("player", s)), nil, L["worn"]) end
    local C = C_Container
    local n, lk = (C and C.GetContainerNumSlots) or GetContainerNumSlots, (C and C.GetContainerItemLink) or GetContainerItemLink
    if n and lk then
      for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
        for i = 1, tonumber(n(bag)) or 0 do add(FLT.Str(lk(bag, i))) end
      end
    end
    for id in pairs(FLT.bankItems or {}) do if type(id) == "number" then add(nil, id, L["bank"]) end end
    return out
  end

  -- The fold-out next to a slot: the other items the player owns for it, as icons; the first one empties the slot.
  local fly = CreateFrame("Frame", nil, view); fly:SetFrameStrata("FULLSCREEN_DIALOG"); fly:SetFrameLevel(20); fly:EnableMouse(true); fly:Hide()
  UI.FramedPanel(fly)
  fly.buttons = {}
  local FB, FGAP, FROW = 36, 3, 6
  local function flyButton(i)
    local b = fly.buttons[i]; if b then return b end
    b = iconButton(fly, FB)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip.ofaNoCompare = true
      if self.link then
        GameTooltip:SetHyperlink(self.link)
        if self.where then GameTooltip:AddLine(self.where, 0.62, 0.62, 0.62) end
      else
        GameTooltip:AddLine(L["Empty the slot"], 1, 0.82, 0)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip.ofaNoCompare = nil; GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
      local slot = fly.slot
      fly:Hide(); GameTooltip:Hide()
      if draft and slot then GV.PutItem(draft.items, slot, self.link); dirty = true; refresh() end
    end)
    fly.buttons[i] = b
    return b
  end
  -- closes when the mouse has left both the slot and the fold-out (checked a few times a second, only while it is open)
  fly:SetScript("OnUpdate", function(self, dt)
    self.t = (self.t or 0) + dt
    if self.t < 0.15 then return end
    self.t = 0
    local over = self:IsMouseOver() or (self.owner and self.owner:IsMouseOver())
    self.away = over and 0 or ((self.away or 0) + 1)
    if self.away >= 2 then self:Hide() end
  end)
  fly:SetScript("OnHide", function(self) self.owner, self.slot = nil, nil end)
  local function openFly(b)
    if not draft or b.grey then fly:Hide(); return end
    local cur = draft.items[b.slot]
    local list = {}
    if cur then list[1] = {} end -- (no link: empties the slot)
    for _, c in ipairs(candidates(b.slot)) do if not (cur and GV.SameItem(c.link, cur)) then list[#list + 1] = c end end
    if #list == 0 then fly:Hide(); return end
    for _, fb in ipairs(fly.buttons) do fb:Hide() end
    for i, c in ipairs(list) do
      local fb = flyButton(i)
      fb.link, fb.where = c.link, c.where
      fb.icon:SetTexture(c.link and itemIcon(c.link) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
      FLT.Desat(fb.icon, not c.link)
      local best = c.link and b.better and GV.SameItem(c.link, b.better)
      if best and not fb.up then
        fb.up = fb:CreateTexture(nil, "OVERLAY", nil, 7); fb.up:SetSize(15, 15); fb.up:SetPoint("TOPLEFT", 1, -1)
        FLT.SetTex(fb.up, UI.ASSET_ROOT .. "icon_arrow_up")
      end
      if fb.up then fb.up:SetShown(best and true or false) end
      local q = c.link and GetItemInfo and select(3, GetItemInfo(c.link))
      local r, g, bl = qcolor(q)
      if r and q and q >= 1 then fb.card:SetBorder(r, g, bl, 1) else fb.card:SetBorder(0.28, 0.25, 0.20, 0.90) end
      local col, line = (i - 1) % FROW, math.floor((i - 1) / FROW)
      fb:ClearAllPoints(); fb:SetPoint("TOPLEFT", 6 + col * (FB + FGAP), -6 - line * (FB + FGAP)); fb:Show()
    end
    local cols, lines = math.min(#list, FROW), math.ceil(#list / FROW)
    fly:SetSize(12 + cols * (FB + FGAP) - FGAP, 12 + lines * (FB + FGAP) - FGAP)
    fly:ClearAllPoints()
    if b.side == "left" then fly:SetPoint("TOPLEFT", b, "TOPRIGHT", 2, 5)
    elseif b.side == "right" then fly:SetPoint("TOPRIGHT", b, "TOPLEFT", -2, 5)
    else fly:SetPoint("BOTTOM", b, "TOP", 0, 2) end
    fly.owner, fly.slot, fly.away, fly.t = b, b.slot, 0, 0
    fly:Show()
  end

  local slotButtons = {}
  local function slotButton(s, x, y, anchor, side)
    local b = iconButton(doll, 38); b:SetPoint(anchor, x, y)
    b.slot, b.slotName, b.grey, b.side = s[1], s[2], s[3], side
    if b.grey then b:SetAlpha(0.45) end
    -- beta19: red = the player owns something better for this set's slot (b.better = that item)
    -- (beta22, user 07.12.2026: the red veil over the whole slot "wirkt so aufdringlich, muesste etwas schlichter sein" - a muted red
    -- rim and a small red mark in the slot's top right corner instead)
    b.warn = UI.makeTexture(b, "OVERLAY", 0.86, 0.24, 0.20, 0.95); b.warn:SetSize(7, 7); b.warn:SetPoint("TOPRIGHT", -3, -3); b.warn:Hide()
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self)
      local link = draft and draft.items[self.slot]
      -- (above the slot: the fold-out opens beside it; the three weapon slots fold out upwards, so theirs goes below - beta47)
      -- (beta49, user 07.12.2026: "bei den linken symbolen den tooltip nach links weg, und rechts nach rechts" - away from the
      -- picture, so no slot is covered)
      if self.side == "bottom" then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      else
        GameTooltip:SetOwner(self, "ANCHOR_NONE"); GameTooltip:ClearAllPoints()
        if self.side == "left" then GameTooltip:SetPoint("TOPRIGHT", self, "TOPLEFT", -4, 0)
        else GameTooltip:SetPoint("TOPLEFT", self, "TOPRIGHT", 4, 0) end
      end
      GameTooltip.ofaNoCompare = true
      if link then GameTooltip:SetHyperlink(link)
      else
        GameTooltip:AddLine(slotWord(self.slot), 1, 0.82, 0)
        if not self.grey then GameTooltip:AddLine(L["Empty in this set"], 1, 1, 1) end
      end
      if self.better then
        local name = GetItemInfo and GetItemInfo(self.better)
        GameTooltip:AddLine(L["You own a better item for this set:"] .. " " .. (name or "?"), 1, 0.35, 0.30, true)
      end
      GameTooltip:Show()
      openFly(self)
    end)
    b:SetScript("OnLeave", function() GameTooltip.ofaNoCompare = nil; GameTooltip:Hide() end)
    -- the small field beside the slot (toward the character, like the enchant fields of the Gear Planner): where its item is
    if not b.grey then
      local e = CreateFrame("Frame", nil, doll); e:SetSize(17, 17); e:Hide(); e:EnableMouse(true)
      e:SetFrameLevel((b:GetFrameLevel() or 1) + 6) -- (above the character model)
      if side == "bottom" then e:SetPoint("BOTTOM", b, "TOP", 0, 3)
      elseif side == "left" then e:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 3, 0)
      else e:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -3, 0) end
      e.card = UI.Card(e, e, 3, { 0.28, 0.25, 0.20, 0.90 }, { 0.05, 0.05, 0.06, 0.95 }, "BACKGROUND", 0)
      e.icon = e:CreateTexture(nil, "ARTWORK"); e.icon:SetPoint("TOPLEFT", 2, -2); e.icon:SetPoint("BOTTOMRIGHT", -2, 2)
      e:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.where == "worn" then GameTooltip:AddLine(L["You are wearing it."], 0.5, 1, 0.5)
        elseif self.where == "bags" then GameTooltip:AddLine(L["It is in your bags."], 1, 1, 1)
        elseif self.where == "bank" then
          GameTooltip:AddLine(L["It is in your bank."], 1, 0.4, 0.35)
          GameTooltip:AddLine(L["Take it out before you put the set on."], 1, 1, 1, true)
        else
          GameTooltip:AddLine(L["Not in your gear, bags or bank."], 1, 0.4, 0.35)
          GameTooltip:AddLine(L["The bank counts as it was on your last visit."], 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
      end)
      e:SetScript("OnLeave", function() GameTooltip:Hide() end)
      b.loc = e
    end
    b:SetScript("OnClick", function(self, button)
      if self.grey or not draft then return end
      if button == "RightButton" then fly:Hide(); GV.PutItem(draft.items, self.slot, nil); dirty = true; refresh() -- empties the slot
      elseif IsModifiedClick and IsModifiedClick() and HandleModifiedItemClick then
        local link = draft.items[self.slot]
        link = link and GetItemInfo and select(2, GetItemInfo(link))
        if link then HandleModifiedItemClick(link) end
      else openFly(self) end
    end)
    slotButtons[#slotButtons + 1] = b
    return b
  end
  for i = 1, 8 do slotButton(DOLL[i], 12, -52 - (i - 1) * 46, "TOPLEFT", "left") end
  for i = 9, 16 do slotButton(DOLL[i], -12, -52 - (i - 9) * 46, "TOPRIGHT", "right") end
  for i = 17, 19 do slotButton(DOLL[i], (i - 18) * 46, 14, "BOTTOM", "bottom") end
  -- where each item of the set is now (also redrawn when gear, bags or the bank change)
  local function paintLoc()
    for _, b in ipairs(slotButtons) do
      local e = b.loc
      if e then
        local where = draft and whereIs(itemID(draft.items[b.slot]))
        e.where = where
        if where then
          local d = LOC[where]
          e.icon:SetTexture(d[1])
          if d[2] then e.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else e.icon:SetTexCoord(0, 1, 0, 1) end
          if where == "bank" or where == "none" then e.card:SetBorder(0.85, 0.22, 0.18, 1) else e.card:SetBorder(0.28, 0.25, 0.20, 0.90) end
        end
        e:SetShown(where ~= nil)
      end
    end
  end
  do -- everything else of the character panel stays above the picture
    local lv = bgClip:GetFrameLevel() + 4
    for _, c in ipairs({ doll:GetChildren() }) do
      if c ~= bgClip and (c:GetFrameLevel() or 0) < lv then c:SetFrameLevel(lv) end
    end
  end

  -- RIGHT: the chosen set on a card (icon, name, specs; Equip / Save / Delete), below it the sets -----------------------------
  -- beta16 (user: "kopfbereich musst du noch umgestalten dass der optisch besser aussieht"): one framed card - the icon large on the
  -- left, name and specs as two labelled fields side by side, a thin line, then the buttons with Delete apart on the right.
  local right = CreateFrame("Frame", nil, view); right:SetPoint("TOPLEFT", 358, 0); right:SetPoint("BOTTOMRIGHT")
  local function tip(b, title, text)
    b:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(title, 1, 0.82, 0)
      if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end
  local detail = CreateFrame("Frame", nil, right); detail:SetPoint("TOPLEFT", 14, -10); detail:SetPoint("TOPRIGHT", -14, -10); detail:SetHeight(142)
  UI.Card(detail, detail, 6, { 0.28, 0.25, 0.20, 0.90 }, { 0.07, 0.07, 0.08, 0.92 }, "BACKGROUND", 0)
  -- the set's icon: a click folds out the icons to pick from (its items' and a few general ones)
  local iconBtn = iconButton(detail, 56); iconBtn:SetPoint("TOPLEFT", 12, -12)
  tip(iconBtn, L["Icon of the set"], L["Click to pick an icon: one of the set's items or a general one."])
  local picker = CreateFrame("Frame", nil, view); picker:SetFrameStrata("FULLSCREEN_DIALOG"); picker:SetFrameLevel(20); picker:EnableMouse(true); picker:Hide()
  UI.FramedPanel(picker)
  picker.buttons = {}
  picker:SetScript("OnUpdate", function(self, dt) -- closes when the mouse has left it and its button
    self.t = (self.t or 0) + dt
    if self.t < 0.2 then return end
    self.t = 0
    local over = self:IsMouseOver() or iconBtn:IsMouseOver()
    self.away = over and 0 or ((self.away or 0) + 1)
    if self.away >= 3 then self:Hide() end
  end)
  iconBtn:SetScript("OnClick", function()
    if picker:IsShown() or not draft then picker:Hide(); return end
    local list, seen = {}, {}
    local function add(tex) if tex and not seen[tex] then seen[tex] = true; list[#list + 1] = tex end end
    for _, s in ipairs(DOLL) do add(itemIcon(draft.items[s[1]])) end
    for _, n in ipairs(ICONS) do add("Interface\\Icons\\" .. n) end
    for _, pb in ipairs(picker.buttons) do pb:Hide() end
    local PER = 8
    for i, tex in ipairs(list) do
      local pb = picker.buttons[i]
      if not pb then
        pb = iconButton(picker, FB)
        pb:SetScript("OnClick", function(self) picker:Hide(); if draft then draft.icon = self.tex; dirty = true; refresh() end end)
        picker.buttons[i] = pb
      end
      pb.tex = tex; pb.icon:SetTexture(tex)
      local col, line = (i - 1) % PER, math.floor((i - 1) / PER)
      pb:ClearAllPoints(); pb:SetPoint("TOPLEFT", 6 + col * (FB + FGAP), -6 - line * (FB + FGAP)); pb:Show()
    end
    picker:SetSize(12 + math.min(#list, PER) * (FB + FGAP) - FGAP, 12 + math.ceil(#list / PER) * (FB + FGAP) - FGAP)
    picker:ClearAllPoints(); picker:SetPoint("TOPLEFT", iconBtn, "BOTTOMLEFT", 0, -2)
    picker.away, picker.t = 0, 0
    picker:Show()
  end)
  -- name and specs: two fields side by side, each under its small label
  local nameLabel = newText(detail, "GameFontHighlightSmall", nil, DIM); nameLabel:SetPoint("TOPLEFT", 82, -11); nameLabel:SetText(L["Name"])
  local nameBox = FLT.SkinBlizz(CreateFrame("EditBox", nil, detail, "InputBoxTemplate"))
  nameBox:SetSize(170, 22); nameBox:SetPoint("TOPLEFT", 88, -26); nameBox:SetAutoFocus(false); nameBox:SetMaxLetters(24)
  nameBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  nameBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  local saveLook -- forward
  nameBox:SetScript("OnTextChanged", function(self, user)
    if user and draft then draft.name = self:GetText() or ""; dirty = true; saveLook() end
  end)
  local specLabel = newText(detail, "GameFontHighlightSmall", nil, DIM); specLabel:SetPoint("TOPLEFT", 274, -11); specLabel:SetText(L["Spec"])
  local specBtn = UI.GoldButton(detail, "", 200, 22, nil, 11); specBtn:SetPoint("TOPLEFT", 272, -26); specBtn:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
  tip(specBtn, L["Spec of this set"], L["The spec or own weight profile this set is for. While you are not playing it, item tooltips get a line that compares with this set, and upgrades for it get a blue arrow. The spec you play is always compared with what you wear."])
  -- beta27 (user 07.12.2026: "dass wir doch jedem set nur einen spec zuweisen"): ONE spec per set - a plain choice, "None" takes it off
  local function openSpecs(self)
    if not draft then return end
    local opts, cur = { { key = "#", label = L["None"] } }, "#"
    for _, o in ipairs(GV.OtherSpecs()) do
      opts[#opts + 1] = { key = o.key, label = o.pawn and ("Pawn: " .. o.label) or o.label }
      if draft.specs[o.key] then cur = o.key end
    end
    UI.OpenDropDown(self, opts, cur, function(k)
      wipe(draft.specs); if k ~= "#" then draft.specs[k] = true end
      dirty = true; refresh()
    end, 220)
  end
  specBtn:SetScript("OnClick", openSpecs)
  -- red while the set has no spec, green with one (beta17, user 07.12.2026): a tint over the button and its text
  specBtn.tint = specBtn:CreateTexture(nil, "OVERLAY"); specBtn.tint:SetPoint("TOPLEFT", 2, -2); specBtn.tint:SetPoint("BOTTOMRIGHT", -2, 2)
  UI.UnmarkBG(specBtn.tint)
  local rule = UI.makeTexture(detail, "ARTWORK", 0.28, 0.25, 0.20, 0.6); rule:SetHeight(1); rule:SetPoint("TOPLEFT", 82, -62); rule:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
  local equipBtn = UI.GoldButton(detail, L["Equip"], 100, 24, nil, 12); equipBtn:SetPoint("TOPLEFT", 12, -76) -- (beta33: at the far left, under the icon)
  tip(equipBtn, L["Equip"], L["Puts this set on as you see it here. Items in the bank cannot be put on from here. Not in combat."])
  equipBtn:SetScript("OnClick", function()
    if draft then GV.EquipTold(draft) end
  end)
  -- Auto switch (6.23.0-beta8, UI/GearSwitch.lua); under Equip since beta10 (user 28.12.2026: "dann waeren die zwei button zusammen die
  -- equippen koennen")
  local autoBtn = UI.GoldButton(detail, L["Auto switch"], 100, 24, nil, 12); autoBtn:SetPoint("TOPLEFT", equipBtn, "BOTTOMLEFT", 0, -6)
  tip(autoBtn, L["Auto switch"], L["Switches to a gear set when you change your talents or enter a dungeon, raid or battleground - with a question first or by itself."])
  autoBtn:SetScript("OnClick", function() if FLT.GearSwitch then FLT.GearSwitch.Toggle() end end)
  local saveBtn = UI.GoldButton(detail, L["Save"], 100, 24, nil, 12); saveBtn:SetPoint("LEFT", equipBtn, "RIGHT", 8, 0)
  tip(saveBtn, L["Save"], L["Saves the name, icon, specs and items as you set them here. Picking another set or leaving the page drops unsaved changes."])
  -- (under the button: beside it Delete covered it, user 07.12.2026)
  local unsaved = newText(detail, "GameFontHighlightSmall", nil, { 1, 0.82, 0.25 }); unsaved:SetPoint("TOP", saveBtn, "BOTTOM", 0, -4); unsaved:SetText(L["Unsaved changes"])
  -- beta33 (user 07.12.2026: "bei unsaved changes den button gelb pulsieren lassen ... oefter passiert dass ich vergessen habe zu
  -- speichern"): a yellow shade over the Save button that fades in and out while there are unsaved changes (an animation, no OnUpdate)
  local savePulse
  if saveBtn.CreateAnimationGroup then
    local glow = saveBtn:CreateTexture(nil, "OVERLAY"); glow:SetPoint("TOPLEFT", 2, -2); glow:SetPoint("BOTTOMRIGHT", -2, 2)
    glow:SetColorTexture(1, 0.82, 0.20, 0.30); glow:SetBlendMode("ADD"); glow:Hide()
    local ag = glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local al = ag:CreateAnimation("Alpha"); al:SetFromAlpha(1); al:SetToAlpha(0.15); al:SetDuration(0.7); al:SetSmoothing("IN_OUT")
    savePulse = { glow = glow, ag = ag }
  end
  saveLook = function()
    unsaved:SetShown(dirty and true or false)
    saveBtn:SetEnabled(dirty and true or false); if saveBtn.SetLook then saveBtn:SetLook(dirty and true or false) end
    if savePulse then
      savePulse.glow:SetShown(dirty and true or false)
      if dirty then if not savePulse.ag:IsPlaying() then savePulse.ag:Play() end else savePulse.ag:Stop() end
    end
  end
  saveBtn:SetScript("OnClick", function()
    if not (selected and draft) then return end
    if GV.SaveSet(selected, draft) then pick(selected); refresh()
    elseif FLT.Msg then FLT.Msg(L["A gear set needs a name no other set has."]) end
  end)
  local delBtn = UI.GoldButton(detail, L["Delete"], 90, 24, nil, 12); delBtn:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -12, -76)
  -- beta33 (user 07.12.2026: "den save button neben den delete button und den equip button ganz nach links"; "den delete button noch
  -- ganz leicht rot hinterlegen")
  saveBtn:ClearAllPoints(); saveBtn:SetPoint("RIGHT", delBtn, "LEFT", -8, 0)
  delBtn.tint = delBtn:CreateTexture(nil, "OVERLAY"); delBtn.tint:SetPoint("TOPLEFT", 2, -2); delBtn.tint:SetPoint("BOTTOMRIGHT", -2, 2)
  delBtn.tint:SetColorTexture(0.90, 0.15, 0.10, 0.12)
  delBtn:SetScript("OnClick", function()
    local set = selected
    if not set then return end
    UI.Confirm(string.format(L["Delete the gear set \"%s\"?"], set.name), function() if selected == set then pick(nil) end; GV.DeleteSet(set) end)
  end)
  local note = newText(right, "GameFontHighlightSmall", nil, DIM); note:SetPoint("TOPLEFT", 16, -160); note:SetPoint("RIGHT", -16, 0); note:SetWordWrap(true)
  -- 6.14.0-beta25 (user 10.12.2026: "Quicktip ... SHIFT-Rightclick auf ein upgrade in den bags"): under the list, while that switch is on
  local quick = newText(right, "GameFontHighlightSmall", nil, DIM); quick:SetPoint("BOTTOMLEFT", 16, 8); quick:SetPoint("RIGHT", -16, 0)
  quick:SetWordWrap(true)
  quick:SetText(string.format("|cffffd100%s|r %s", L["Quick tip:"], L["Shift + right-click an upgrade in your bags to add it to the gear set you wear."]))
  -- (beta51, user 07.12.2026: the old explanation "braucht man nicht"; the macro line of beta50 in the card read as if a macro was needed)
  local empty = newText(right, "GameFontHighlight", nil, DIM); empty:SetPoint("TOPLEFT", 16, -20); empty:SetPoint("RIGHT", -16, 0); empty:SetWordWrap(true)

  -- the sets: the title with "New set" at its right end, then the list
  local listTitle = UI.SectionTitle(right, L["Your gear sets"], 14, -200, -262)
  local newBtn = UI.GoldButton(right, L["New set"], 110, 22, nil, 11); newBtn:SetPoint("TOPRIGHT", -14, -196)
  -- (here and not beside "Auto switch": it needs no gear set)
  local rideBtn = UI.GoldButton(right, L["Riding gear"], 110, 22, nil, 11); rideBtn:SetPoint("RIGHT", newBtn, "LEFT", -8, 0)
  tip(rideBtn, L["Riding gear"], L["Single items that go on while you are mounted. Your own gear comes back when you dismount."])
  rideBtn:SetScript("OnClick", function() if FLT.RidingGear then FLT.RidingGear.Toggle() end end)
  UI.NewMark(rideBtn, string.format(L["New in OneForAll %s."], "6.24.0")):SetPoint("RIGHT", rideBtn, "LEFT", -1, 0)
  local lsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate"))
  lsf:SetPoint("TOPLEFT", 14, -226); lsf:SetPoint("BOTTOMRIGHT", -30, 36)
  local list = CreateFrame("Frame", nil, lsf); list:SetSize(300, 1); lsf:SetScrollChild(list)
  UI.AutoHideScrollBar(lsf); UI.WheelStep(lsf, 52)
  -- beta22 (user 07.12.2026: "unten rechts in der ecke ... einen button 'Fill with equipped' der gleich alle plaetze befuellt mit
  -- dem was ich momentan anhabe"): every slot of the copy takes what is worn now (an empty slot stays empty); "Save" keeps it
  local fillBtn = UI.GoldButton(right, L["Fill with equipped"], 150, 22, nil, 11); fillBtn:SetPoint("TOPRIGHT", doll, "BOTTOMRIGHT", 0, -6) -- (beta46, user 07.12.2026: under the character, flush with its right edge)
  tip(fillBtn, L["Fill with equipped"], L["Puts everything you wear right now into this set, slot by slot. \"Save\" keeps it."])
  fillBtn:SetScript("OnClick", function()
    if not draft then return end
    for _, slot in ipairs(GV.SET_SLOTS or {}) do
      GV.PutItem(draft.items, slot, FLT.WornLink and FLT.WornLink(slot) or nil)
    end
    dirty = true; refresh()
  end)
  local rows = {}
  local function row(i)
    local r = rows[i]; if r then return r end
    r = CreateFrame("Button", nil, list); r:SetHeight(44)
    r.card = UI.CardRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(30, 30); r.icon:SetPoint("LEFT", 8, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = newText(r, "GameFontHighlight"); r.name:SetPoint("TOPLEFT", 46, -7); r.name:SetPoint("RIGHT", -60, 0)
    r.sub = newText(r, "GameFontHighlightSmall", nil, DIM); r.sub:SetPoint("TOPLEFT", 46, -24); r.sub:SetPoint("RIGHT", -10, 0)
    r.worn = newText(r, "GameFontHighlightSmall", nil, { 0.25, 1, 0.38 }); r.worn:SetPoint("TOPRIGHT", -8, -8); r.worn:SetText(L["worn"])
    r:SetScript("OnClick", function(self) pick(self.set); refresh() end)
    rows[i] = r
    return r
  end

  refresh = function()
    if not view:IsVisible() or not GV.Sets then return end
    local sets = GV.Sets()
    if GV.SetPairs then GV.SetPairs() end -- (old sets with several specs are cut to one there)
    local found = false
    for _, s in ipairs(sets) do if s == selected then found = true end end
    if not found then pick(sets[1]) elseif not dirty then pick(selected) end -- (no unsaved changes: follow the saved set)
    -- the list
    for _, r in ipairs(rows) do r:Hide() end
    -- the rows end where the card and "New set" end; only a list long enough to scroll leaves room for its scroll bar
    local scroll = #sets * 48 - 4 > (lsf:GetHeight() or 0) + 0.5
    lsf:SetPoint("BOTTOMRIGHT", scroll and -30 or -14, 36)
    local w = math.max(200, (right:GetWidth() or 328) - 14 - (scroll and 30 or 14))
    list:SetWidth(w)
    local y = 0
    local wornSet = GV.WornSet and GV.WornSet()
    for i, set in ipairs(sets) do
      local r = row(i); r.set = set
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:SetWidth(w); r:Show(); y = y - 48
      r.icon:SetTexture(setIcon(set))
      r.name:SetText(set.name); r.name:SetTextColor(FLT.TextC(1, 0.88, 0.55))
      r.sub:SetText(specText(set) or L["No spec yet"])
      r.worn:SetShown(set == wornSet) -- (beta29: only THE set that is on, not every set with the same items)
      r.card:SetSelected(set == selected)
    end
    list:SetHeight(math.max(1, -y))
    detail:SetShown(draft ~= nil); note:SetShown(draft ~= nil); fillBtn:SetShown(draft ~= nil); empty:SetShown(draft == nil)
    quick:SetShown(#sets > 0 and FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("gearSetQuick") and true or false)
    -- the character
    refreshHead()
    if gsLabel then gsLabel.Refresh() end
    note:SetText(string.format(L["You can change your gear on the info bar or with this macro: %s"], "/ofa set " .. (selected and tostring(selected.name) or "\"setname\"")))
    local hints = draft and GV.SetHints and GV.SetHints(draft)
    for _, b in ipairs(slotButtons) do
      local link = draft and draft.items[b.slot]
      b.better = hints and not b.grey and hints[b.slot] or nil
      b.warn:SetShown(b.better ~= nil)
      local tex = itemIcon(link)
      if not tex and GetInventorySlotInfo then local _, emptyTex = GetInventorySlotInfo(b.slotName); tex = emptyTex end
      b.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
      local q = link and GetItemInfo and select(3, GetItemInfo(link))
      local r, g, bl = qcolor(q)
      if b.better then b.card:SetBorder(0.72, 0.22, 0.18, 1)
      elseif r and q >= 1 then b.card:SetBorder(r, g, bl, 1) else b.card:SetBorder(0.28, 0.25, 0.20, 0.90) end
    end
    paintLoc()
    loadModel()
    if not draft then
      fly:Hide(); picker:Hide()
      empty:SetText(L["No gear sets yet. Click \"New set\", give it a name and its spec, then point at each slot of the character and pick the item for it. \"Save\" keeps it. Item tooltips then compare with that set for the specs you are not playing."])
      return
    end
    iconBtn.icon:SetTexture(setIcon(draft))
    if not nameBox:HasFocus() then nameBox:SetText(draft.name) end
    local sp = specText(draft)
    specBtn:SetLabel(sp and ("|cff7dff8a" .. sp .. "|r") or ("|cffff7a6a" .. L["Pick a spec..."] .. "|r"))
    if sp then specBtn.tint:SetColorTexture(0.15, 0.75, 0.25, 0.16) else specBtn.tint:SetColorTexture(0.90, 0.15, 0.10, 0.22) end
    saveLook()
  end
  newBtn:SetScript("OnClick", function() if GV.NewSet then pick(GV.NewSet()); refresh() end end)
  -- a set changed (here, by the planner or a rename): redraw while shown
  local hooked
  local function hook() if not hooked and GV.OnSets then hooked = true; GV.OnSets(function() refresh() end) end end
  function view:Refresh() hook(); refresh() end
  -- beta18 (user 07.12.: "nachdem man ein anderes set equiped wird der character nicht mehr angezeigt"): the client drops the
  -- model's look when the player's gear changes - load it again, once after the burst of swaps, only while the page is open
  local waiting = 0
  local function reload() waiting = waiting - 1; if waiting == 0 and view:IsVisible() then loadModel(true); paintLoc() end end
  local function bankLater() if view:IsVisible() then paintLoc() end end
  view:SetScript("OnEvent", function(_, event, unit)
    if event == "BAG_UPDATE_DELAYED" then refresh(); return end -- (the red slots: what the bags hold changed)
    -- (the bank: Core.lua takes its snapshot on the same event - look a moment later)
    if event == "BANKFRAME_OPENED" or event == "PLAYERBANKSLOTS_CHANGED" then if C_Timer then C_Timer.After(0.3, bankLater) else paintLoc() end; return end
    if unit and unit ~= "player" and type(unit) == "string" then return end
    if not C_Timer then return end
    waiting = waiting + 1; C_Timer.After(0.5, reload) -- (the last change of the burst counts)
  end)
  view:SetScript("OnShow", function(self)
    hook(); modelFor = nil; dirty = false; refresh()
    if self.RegisterEvent then self:RegisterEvent("UNIT_MODEL_CHANGED"); self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED"); self:RegisterEvent("BAG_UPDATE_DELAYED")
      self:RegisterEvent("BANKFRAME_OPENED"); self:RegisterEvent("PLAYERBANKSLOTS_CHANGED") end
  end)
  view:SetScript("OnHide", function(self) fly:Hide(); picker:Hide(); if FLT.GearSwitch then FLT.GearSwitch.Close() end; if FLT.RidingGear then FLT.RidingGear.Close() end; if self.UnregisterAllEvents then self:UnregisterAllEvents() end end)
  return view
end
