local ADDON, FLT = ...
-- Dungeons & Raids > Attunements (6.8.0-beta9, user 02.12.2026: "einen attune reiter, wo man alle keys und attunements schoen
-- aufgelistet hat mit allen quests die dazu gehoeren ... bei welchem step auch ein gildenmitglied ist, und welches gildenmitglied schon
-- attuned ist ... keinen kompletten klon aber es sollte schon schoen aussehen und uebersichtlich"; the addon Attune was only looked at,
-- it has no license). The keys and attunements themselves are listed in the side list of Dungeons & Raids below "Attunements"
-- (6.8.0-beta11, user 03.12.: "links unter Attunements aufgelistet ... dann waere im eigentlichen fenster auch mehr platz"; UI/Dungeons.lua
-- browse._paintNav). Middle: what it opens, who in the guild has it,
-- and its steps as a flow chart - done green, in your quest log blue, your next step gold, a bubble with the guild members standing at a
-- step (on the key itself: who has it). Right: the picked step in full (6.8.0-beta10, user 02.12.: "alles auf der seite haben" instead of
-- jumping to the dungeon's key page). Data and messages: Attune.lua. Built when first opened; redrawn when shown and when a guild
-- member's state comes in.
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local DOT = "  " .. (FLT.DOT or "·") .. "  " -- (the Cyrillic font has no middle dot, Locale.lua)
local function NM(s) return FLT.Name and FLT.Name(s) or s end
local function DN(s) return FLT.DungeonName and FLT.DungeonName(s) or s end
local function PT(s) return FLT.PlaceText and FLT.PlaceText(s) or s end
local ICON_QUEST, ICON_STEP = "Interface\\Icons\\INV_Misc_Note_01", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
local function itemIcon(id) return (id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or "Interface\\Icons\\INV_Misc_Key_03" end
local function classHex(cls)
  local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
  if c then return string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
  return "d9d4c7"
end
local function zoneOf(place)
  if type(place) ~= "string" then return nil end
  local inside = place:match("inside (.+)$")
  if inside then return DN(inside:gsub("%s+%u%l+ City$", "")) end -- ("inside Blackrock Depths Shadowforge City")
  local z = place:match(",%s*([^,%(]+)%s*%(") or place:match(",%s*([^,]+)$")
  z = z and z:gsub("%s+$", "")
  return z and (FLT.ZoneName and FLT.ZoneName(z) or z)
end
local function side() local f = UnitFactionGroup and UnitFactionGroup("player"); return f == "Horde" and "Horde" or "Alliance" end
local function placeName(e) return e.placeDungeon and DN(e.place) or e.place end
-- the words of the page (kept for the translation check)
local function _words() return N"Raids", N"Keys" end
-- a quest step in your quest log: "inlog" / "ready" (UI/DungeonHelpers.lua reads the log once per frame)
local function logState(s)
  local H = UI.DungeonHelpers
  if not (s.quest and H and H.getQuestLogInfo) then return nil end
  local inLog, ready = H.getQuestLogInfo({ id = s.quest, name = s.name })
  if not inLog then return nil end
  return ready and "ready" or "inlog"
end
-- the boss a step is about (6.8.0-beta19, user 03.12.: "Bossportraets bei Kill-Schritten"): "dropped by X" of its item, or a boss of
-- any dungeon named in an objective that kills (slay / kill / defeat / destroy / a head)
local bossList, bossCache = nil, setmetatable({}, { __mode = "k" })
local KILL = { "slay", "kill", "defeat", "destroy", "head" }
local function bossFor(s)
  if not s then return nil end
  local c = bossCache[s]
  if c ~= nil then if c then return c[1], c[2] end return nil end
  if not bossList then
    bossList = {}
    for _, d in ipairs(FLT.DUNGEONS or {}) do
      for _, b in ipairs(d.bosses or {}) do if type(b.name) == "string" and #b.name > 3 then bossList[#bossList + 1] = { b.name, d, b } end end
    end
  end
  local hay = s.loot and type(s.loot.place) == "string" and s.loot.place:find("dropped by", 1, true) and s.loot.place or nil
  if not hay and type(s.objective) == "string" then
    local low = s.objective:lower()
    for _, w in ipairs(KILL) do if low:find(w, 1, true) then hay = s.objective; break end end
  end
  local best, at
  if hay then
    for _, e in ipairs(bossList) do
      local i = hay:find(e[1], 1, true)
      if i and (not at or i < at or (i == at and #e[1] > #best[1])) then best, at = e, i end
    end
  end
  bossCache[s] = best and { best[2], best[3] } or false
  if best then return best[2], best[3] end
end
local function qualityHex(id)
  local q = id and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and string.format("%02x%02x%02x", math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) or nil
end
local STATE_TEXT = { done = N"Done", ready = N"Ready to turn in", inlog = N"In your quest log", current = N"Your next step", open = N"Open" }
local STATE_COLOR = { done = { 0.35, 1, 0.45 }, ready = { 0.55, 1, 0.55 }, inlog = { 0.45, 0.75, 1 }, current = { 1, 0.82, 0.2 }, open = { 0.70, 0.68, 0.64 } }

function UI.CreateAttunements(parent)
  local A = FLT.Attune
  local pane = CreateFrame("Frame", nil, parent)
  -- no page header (6.8.0-beta18, user 03.12.: "oben die kopfzeile mit Attunements, koennen wir entfernen, dann haben wir in der mitte
  -- noch etwas mehr platz") - the side list says where you are

  local INFO_W = 300
  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", 8, -10); dsf:SetPoint("BOTTOMRIGHT", -(INFO_W + 40), 6); UI.PlaceScrollBar(dsf)
  local dchild = CreateFrame("Frame", nil, dsf); dchild:SetSize(600, 1); dsf:SetScrollChild(dchild)
  dsf:SetScript("OnSizeChanged", function()
    if pane.selected and pane:IsVisible() and pane.Show1 then pane.Show1(pane.selected) end
  end)
  local function text(p, tmpl) return FLT.NewFS(p, nil, "OVERLAY", tmpl or "GameFontHighlight") end

  -- the picked step on the right: a card of its own that stays while the chart scrolls -------------------------------------------------
  local info = CreateFrame("Frame", nil, pane)
  info:SetPoint("TOPRIGHT", -10, -10); info:SetPoint("BOTTOMRIGHT", -10, 6); info:SetWidth(INFO_W)
  UI.Card(info, info, 6, { 0.42, 0.34, 0.20, 0.95 }, { 0.055, 0.050, 0.045, 0.97 }, "BACKGROUND", 0)
  local isf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, info, "UIPanelScrollFrameTemplate"))
  isf:SetPoint("TOPLEFT", 12, -12); isf:SetPoint("BOTTOMRIGHT", -26, 10); UI.PlaceScrollBar(isf)
  local ichild = CreateFrame("Frame", nil, isf); ichild:SetSize(INFO_W - 40, 1); isf:SetScrollChild(ichild)
  local IW = INFO_W - 44
  local inf = {}
  inf.icon = ichild:CreateTexture(nil, "ARTWORK"); inf.icon:SetSize(34, 34); inf.icon:SetPoint("TOPLEFT", 0, 0); inf.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  if UI.CreateBossFrame then -- a boss step: the boss's round portrait in place of the icon (beta19)
    inf.boss = UI.CreateBossFrame(ichild, 38, false, true); inf.boss:SetPoint("CENTER", inf.icon, "CENTER"); inf.boss:Hide()
  end
  inf.title = text(ichild, "GameFontNormalLarge"); inf.title:SetPoint("TOPLEFT", 42, -1); inf.title:SetWidth(IW - 42); inf.title:SetJustifyH("LEFT")
  inf.title:SetTextColor(FLT.TextC(1, 0.82, 0.2)); inf.title:SetWordWrap(true)
  inf.state = text(ichild, "GameFontHighlightSmall"); inf.state:SetJustifyH("LEFT")
  -- the rows of the card: a gold label, the text below it and, where the place is known, a Map button next to the label (6.8.0-beta18,
  -- user 03.12.: "bei starts at und turn in, wo verfuegbarer npc da ist, einen map button machen")
  local irows = {}
  local function irow(i)
    local r = irows[i]
    if r then return r end
    r = {}
    r.label = text(ichild, "GameFontNormalSmall"); r.label:SetJustifyH("LEFT"); r.label:SetTextColor(FLT.TextC(0.82, 0.69, 0.40))
    r.value = text(ichild, "GameFontHighlightSmall"); r.value:SetWidth(IW); r.value:SetJustifyH("LEFT"); r.value:SetWordWrap(true)
    if r.value.SetSpacing then r.value:SetSpacing(2) end
    r.map = UI.GoldButton(ichild, L["Map"], 58, 18, UI.ASSET_ROOT and (UI.ASSET_ROOT .. "icon_map") or nil, 10)
    r.map:SetScript("OnClick", function(self) if self.loc and FLT.ShowOnMap then FLT:ShowOnMap(self.loc) end end)
    r.map:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.title or "", 1, 0.82, 0.20)
      if self.loc and (self.loc.label or self.loc.name) then GameTooltip:AddLine(self.loc.label or self.loc.name, 0.92, 0.90, 0.84, true) end
      GameTooltip:AddLine(L["Open the world map and mark this location with the golden OneForAll pin."], 0.72, 0.72, 0.72, true)
      GameTooltip:Show()
    end)
    r.map:SetScript("OnLeave", function() GameTooltip:Hide() end)
    irows[i] = r
    return r
  end
  local function noCoords(t) return type(t) == "string" and (t:gsub("%s*%(%-?[%d%.]+, %-?[%d%.]+%)", "")) or t end
  local function npcOf(t) return type(t) == "string" and t:match("^([^,]+),") or nil end
  -- the entrance of the key's dungeon for an NPC or a drop inside it (as on the dungeon's quest page)
  local function entrance(e, t)
    if type(t) ~= "string" or not (t:find(" inside ", 1, true) or t:find("dropped by ", 1, true)) then return nil end
    local d = e and e.dungeons and A.Dungeon and A.Dungeon(e.dungeons[1])
    if not (d and d.mapZone and d.mapX and d.mapY) then return nil end
    return { zone = d.mapZone, x = d.mapX, y = d.mapY, label = string.format(L["%s entrance"], DN(d.name)) }
  end
  -- where a step starts and ends: the step's own pin, the quest data (Map.lua), the same NPC at both ends, the dungeon entrance
  local function stepPlaces(e, s)
    local sl = s.map and { mapID = s.map.mapID, x = s.map.x, y = s.map.y, label = PT(noCoords(s.pickup or s.name)) } or nil
    sl = sl or (s.quest and FLT.QuestLoc and FLT:QuestLoc(s.quest, s.pickup)) or nil
    local el = s.turnin and (FLT.QuestEndLoc and FLT:QuestEndLoc(s.quest, s.turnin)) or nil
    if s.turnin and npcOf(s.turnin) and npcOf(s.turnin) == npcOf(s.pickup) then el = el or sl; sl = sl or el end
    return sl or entrance(e, s.pickup), el or (s.turnin and entrance(e, s.turnin)) or nil
  end

  -- the key in the middle: icon, dungeon, status, what it opens, who has it --------------------------------------------------------------
  local det = {}
  -- the dungeon's picture behind the head, fading out to the right (beta19, user 03.12.: "Dungeon-Bild als Banner"; the loading screens
  -- of Data/DungeonLoadscreens.lua like the dungeon pages, UI.SetDungeonPicture)
  det.banner = dchild:CreateTexture(nil, "BACKGROUND"); det.banner:SetPoint("TOPLEFT", 0, 0); det.banner:SetHeight(50); det.banner:Hide()
  det.shade = dchild:CreateTexture(nil, "BORDER"); det.shade:SetAllPoints(det.banner); det.shade:SetColorTexture(0, 0, 0, 1); det.shade:Hide()
  if UI.AlphaFade then UI.AlphaFade(det.shade, "HORIZONTAL", 0.55, 0.15) end
  det.icon = dchild:CreateTexture(nil, "ARTWORK"); det.icon:SetSize(40, 40); det.icon:SetPoint("TOPLEFT", 4, -4); det.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  det.iconHover = CreateFrame("Frame", nil, dchild); det.iconHover:SetAllPoints(det.icon)
  det.iconHover:SetScript("OnEnter", function(self)
    local e = pane.selected; if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.item) else GameTooltip:SetHyperlink("item:" .. e.item) end
    GameTooltip:Show()
  end)
  det.iconHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  det.title = text(dchild, "GameFontNormalLarge"); det.title:SetPoint("TOPLEFT", 54, -5); det.title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  det.chip = CreateFrame("Frame", nil, dchild); det.chip:SetHeight(20); det.chip:SetPoint("LEFT", det.title, "RIGHT", 10, 0)
  UI.Card(det.chip, det.chip, 4, { 0.50, 0.40, 0.24, 0.90 }, { 0.10, 0.09, 0.06, 0.96 }, "BACKGROUND", 0)
  det.chipText = text(det.chip, "GameFontHighlightSmall"); det.chipText:SetPoint("CENTER")
  det.sub = text(dchild, "GameFontHighlightSmall"); det.sub:SetPoint("TOPLEFT", 54, -28); det.sub:SetTextColor(FLT.TextC(0.80, 0.77, 0.70))
  det.sum = text(dchild, "GameFontHighlightSmall"); det.sum:SetPoint("TOPLEFT", 4, -54); det.sum:SetJustifyH("LEFT"); det.sum:SetWordWrap(true)
  det.stepsHead = UI.SectionTitle(dchild, L["Steps"], 4, 0, -4)
  det.hint = text(dchild, "GameFontDisableSmall"); det.hint:SetJustifyH("LEFT")

  -- the flow chart -----------------------------------------------------------------------------------------------------------------
  local boxes, lines = {}, {}
  local BW, BH, HG, VG = 214, 44, 16, 26
  local function box(i)
    local b = boxes[i]
    if b then return b end
    b = CreateFrame("Button", nil, dchild); b:SetSize(BW, BH)
    b.card = UI.Card(b, b, 5, { 0.35, 0.32, 0.27, 0.95 }, { 0.060, 0.062, 0.074, 0.97 }, "BACKGROUND", 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetPoint("TOPLEFT", 2, -2); hl:SetPoint("BOTTOMRIGHT", -2, 2); hl:SetColorTexture(1, 0.82, 0.3, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(30, 30); b.icon:SetPoint("LEFT", 7, 0); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if UI.CreateBossFrame then b.boss = UI.CreateBossFrame(b, 34, false, true); b.boss:SetPoint("CENTER", b.icon, "CENTER"); b.boss:Hide() end
    -- the step's number on the top left corner (beta19, user 03.12.: "Schritt-Nummern"; boxes side by side share one)
    b.num = CreateFrame("Frame", nil, b); b.num:SetSize(18, 18); b.num:SetPoint("CENTER", b, "TOPLEFT", 1, -1)
    b.num:SetFrameLevel((b:GetFrameLevel() or 1) + 3)
    b.numCard = UI.Card(b.num, b.num, 9, { 0.78, 0.62, 0.30, 1 }, { 0.10, 0.08, 0.05, 1 }, "ARTWORK", 0)
    b.numText = text(b.num, "GameFontHighlightSmall"); b.numText:SetPoint("CENTER", 0, 0)
    do local font, _, flags = b.numText:GetFont(); if font then b.numText:SetFont(font, 10, flags) end end
    b.check = b:CreateTexture(nil, "OVERLAY", nil, 2); b.check:SetSize(16, 16); b.check:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 5, -4)
    b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    b.name = text(b, "GameFontHighlight"); b.name:SetPoint("TOPLEFT", 44, -7); b.name:SetPoint("RIGHT", -8, 0)
    b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
    do local font, _, flags = b.name:GetFont(); if font then b.name:SetFont(font, 12, flags) end end
    b.sub = text(b, "GameFontDisableSmall"); b.sub:SetPoint("TOPLEFT", 44, -25); b.sub:SetPoint("RIGHT", -32, 0)
    b.sub:SetJustifyH("LEFT"); b.sub:SetWordWrap(false)
    -- the guild members at this step (on the key: who has it)
    b.bubble = CreateFrame("Frame", nil, b); b.bubble:SetSize(24, 16); b.bubble:SetPoint("BOTTOMRIGHT", -5, 5)
    b.bubbleCard = UI.Card(b.bubble, b.bubble, 4, { 0.45, 0.62, 0.95, 0.95 }, { 0.10, 0.16, 0.30, 0.97 }, "ARTWORK", 0)
    b.bubbleText = text(b.bubble, "GameFontHighlightSmall"); b.bubbleText:SetPoint("CENTER", 0, 0)
    b.sel = b:CreateTexture(nil, "OVERLAY"); b.sel:SetPoint("TOPLEFT", -3, 3); b.sel:SetPoint("BOTTOMRIGHT", 3, -3)
    b.sel:SetColorTexture(1, 0.85, 0.35, 0.10); b.sel:Hide()
    b:SetScript("OnEnter", function(self) if pane.BoxTip then pane.BoxTip(self) end end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self) if self.node and pane.Pick then pane.Pick(self.node) end end)
    boxes[i] = b
    return b
  end
  local nLines = 0
  local function line(x, y, w, h, ok)
    nLines = nLines + 1
    local t = lines[nLines]
    if not t then t = dchild:CreateTexture(nil, "BORDER"); lines[nLines] = t end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", x, y); t:SetSize(math.max(2, w), math.max(2, h))
    if ok then t:SetColorTexture(FLT.SkinC(0.32, 0.72, 0.36, 0.95)) else t:SetColorTexture(FLT.SkinC(0.42, 0.36, 0.26, 0.85)) end
    t:Show()
  end

  local function boxState(b, st)
    if st == "done" then b.card:SetBorder(0.32, 0.72, 0.36, 1); b.card:SetFill(FLT.SkinC(0.07, 0.15, 0.08, 0.97))
    elseif st == "ready" then b.card:SetBorder(0.45, 0.85, 0.45, 1); b.card:SetFill(FLT.SkinC(0.08, 0.17, 0.09, 0.97))
    elseif st == "inlog" then b.card:SetBorder(0.40, 0.65, 0.95, 1); b.card:SetFill(FLT.SkinC(0.07, 0.11, 0.18, 0.97))
    elseif st == "current" then b.card:SetBorder(1, 0.80, 0.30, 1); b.card:SetFill(FLT.SkinC(0.21, 0.15, 0.05, 0.98))
    else b.card:SetBorder(0.35, 0.32, 0.27, 0.95); b.card:SetFill(FLT.SkinC(0.060, 0.062, 0.074, 0.97)) end
    -- the key itself stands out: a gold frame until you have it (beta19)
    if b.node and b.node.final and st ~= "done" then b.card:SetBorder(0.95, 0.76, 0.32, 1); b.card:SetFill(FLT.SkinC(0.13, 0.10, 0.05, 0.98)) end
    b.check:SetShown(st == "done")
    b.icon:SetDesaturated(st == "open")
    if b.boss then b.boss.portrait:SetDesaturated(st == "open") end
    local dim = st == "open"
    b.name:SetTextColor(FLT.TextC(dim and 0.72 or 0.95, dim and 0.70 or 0.93, dim and 0.66 or 0.88))
  end

  -- the tooltip of a box: short, the full story is on the right
  function pane.BoxTip(b)
    local n = b.node; if not n then return end
    local e = pane.selected
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if n.final then
      GameTooltip:SetText(NM(e.name), 1, 0.82, 0.2)
      if b.who and #b.who > 0 then
        GameTooltip:AddLine(string.format(L["In your guild (%d):"], #b.who), 0.55, 1, 0.6)
        for _, w in ipairs(b.who) do GameTooltip:AddLine("  " .. w) end
      end
    else
      local s = n.step
      GameTooltip:SetText(NM(s.name), 1, 0.82, 0.2)
      if s.requires or s.level then GameTooltip:AddLine(string.format(L["From level %d"], s.requires or s.level), 0.8, 0.8, 0.8) end
      if s.pickup then GameTooltip:AddLine("|cffa8a8a8" .. L["Starts at"] .. ":|r " .. PT(s.pickup), 1, 1, 1, true) end
      if b.who and #b.who > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Guild members at this step"], 0.55, 0.75, 1)
        for _, w in ipairs(b.who) do GameTooltip:AddLine("  " .. w) end
      end
    end
    GameTooltip:AddLine(L["Click for the details on the right."], 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end

  -- the picked step in the card on the right
  local cache = {} -- what Show1 worked out: state per node, guild members per node, attuned members
  function pane.Pick(n)
    pane.picked = n
    for _, b in ipairs(boxes) do b.sel:SetShown(b.node == n and b:IsShown()) end
    local e = pane.selected
    if not (e and n) then info:Hide(); return end
    info:Show()
    local st = cache.state and cache.state[n] or "open"
    local col = STATE_COLOR[st] or STATE_COLOR.open
    local rows, plain = {}, {}
    local function add(label, value, loc)
      if value and value ~= "" then rows[#rows + 1] = { label, value, loc }; plain[#plain + 1] = label .. "\n" .. value end
    end
    local bd, bb
    if n.step then bd, bb = bossFor(n.step) end
    if inf.boss then
      inf.boss:SetShown(bb ~= nil); inf.icon:SetShown(bb == nil)
      if bb and UI.setBossPortrait then UI.setBossPortrait(inf.boss.portrait, bd, bb) end
    end
    if n.final then
      local qh = qualityHex(e.item)
      inf.icon:SetTexture(itemIcon(e.item)); inf.title:SetText(qh and ("|cff" .. qh .. NM(e.name) .. "|r") or NM(e.name))
      inf.state:SetText(cache.attuned and L["You have it"] or L["Not yet"])
      inf.state:SetTextColor(FLT.TextC(cache.attuned and 0.35 or 0.70, cache.attuned and 1 or 0.68, cache.attuned and 0.45 or 0.64))
      local d = e.dungeons and A.Dungeon and A.Dungeon(e.dungeons[1])
      add(L["Opens"], placeName(e), d and d.mapZone and d.mapX and { zone = d.mapZone, x = d.mapX, y = d.mapY, label = string.format(L["%s entrance"], DN(d.name)) } or nil)
      add(L["What it is"], e.key.summary)
      local names = cache.attunedNames or {}
      if IsInGuild and IsInGuild() then
        add(string.format(L["In your guild (%d):"], #names), #names > 0 and table.concat(names, "\n") or ("|cff9d9d9d" .. L["nobody yet (only members with OneForAll are seen)"] .. "|r"))
      end
    else
      local s = n.step
      inf.icon:SetTexture(s.quest and ICON_QUEST or (s.loot and itemIcon(s.loot.item)) or ICON_STEP)
      inf.title:SetText(NM(s.name))
      inf.state:SetText(L[STATE_TEXT[st] or N"Open"]); inf.state:SetTextColor(FLT.TextC(col[1], col[2], col[3]))
      if s.level then add(L["Quest level"], string.format(L["%d (from level %d)"], s.level, s.requires or s.level)) end
      local sl, el = stepPlaces(e, s)
      if s.pickup then add(L["Starts at"], PT(sl and noCoords(s.pickup) or s.pickup), sl) end
      if s.turnin then add(L["Turn in"], PT(el and noCoords(s.turnin) or s.turnin), el) end
      if s.loot then
        local m = s.loot.map
        add(L["Item"], NM(s.loot.name) .. (s.loot.place and ("\n" .. PT(m and noCoords(s.loot.place) or s.loot.place)) or ""),
          m and { mapID = m.mapID, x = m.x, y = m.y, label = NM(s.loot.name) } or nil)
      end
      add(L["Objective"], s.objective and NM(s.objective))
      local who = cache.at and cache.at[n]
      if who and #who > 0 then add(L["Guild members at this step"], table.concat(who, "\n")) end
    end
    local th = math.max(34, (inf.title:GetStringHeight() or 16) + 2)
    inf.state:ClearAllPoints(); inf.state:SetPoint("TOPLEFT", 42, -th - 2)
    local y = -math.max(40, th + 20) - 8
    for i, row in ipairs(rows) do
      local r = irow(i)
      r.label:ClearAllPoints(); r.label:SetPoint("TOPLEFT", 0, y); r.label:SetText(row[1]); r.label:Show()
      r.map.loc, r.map.title = row[3], row[1]
      r.map:ClearAllPoints(); r.map:SetPoint("TOPRIGHT", ichild, "TOPLEFT", IW, y + 3); r.map:SetShown(row[3] ~= nil)
      r.value:ClearAllPoints(); r.value:SetPoint("TOPLEFT", 0, y - (row[3] and 19 or 15)); r.value:SetText(row[2]); r.value:Show()
      y = y - (row[3] and 19 or 15) - math.max(12, r.value:GetStringHeight() or 12) - 12
    end
    for i = #rows + 1, #irows do irows[i].label:Hide(); irows[i].value:Hide(); irows[i].map:Hide() end
    pane._lastInfo = table.concat(plain, "\n\n")
    pane._lastLocs = {} -- (tests) label -> place of its Map button
    for _, row in ipairs(rows) do if row[3] then pane._lastLocs[row[1]] = row[3] end end
    ichild:SetHeight(math.max(1, -y + 4))
    isf:SetVerticalScroll(0)
  end

  function pane._infoText() return pane._lastInfo end -- (tests)
  pane._boxes, pane._bossFor = boxes, bossFor -- (tests)
  -- one key in the middle
  function pane.Show1(e)
    if pane.selected ~= e then pane.picked = nil end
    pane.selected = e
    if pane.onSelect then pane.onSelect(e) end
    local shown = e ~= nil
    for _, o in ipairs({ det.icon, det.iconHover, det.title, det.chip, det.sub, det.sum, det.stepsHead, det.hint }) do o:SetShown(shown) end
    if not e then for _, b in ipairs(boxes) do b:Hide() end; for _, t in ipairs(lines) do t:Hide() end; info:Hide(); return end
    -- the width of the visible area (beta10 drew on the scroll child's first 600 px and the chart ran out on the right)
    local W = math.floor((dsf:GetWidth() or 0) - 4)
    if W < 320 then W = 320 end
    dchild:SetWidth(W)
    local g = A.Graph(e, side())
    local q, i = A.Mine()
    local me = A.Progress(e, g, q, i)
    det.icon:SetTexture(itemIcon(e.item))
    det.title:SetText(placeName(e))
    local dd = e.dungeons and A.Dungeon and A.Dungeon(e.dungeons[1])
    local bw0 = math.min(W, 520)
    det.banner:SetWidth(bw0)
    local pic = dd and UI.SetDungeonPicture and UI.SetDungeonPicture(det.banner, dd.key, bw0, 50)
    if pic and not det.banner._fade and UI.AlphaFade then det.banner._fade = UI.AlphaFade(det.banner, "HORIZONTAL", 0.9, 0) end
    det.banner:SetShown(pic and true or false); det.shade:SetShown(pic and true or false)
    local col = me.attuned and { 0.35, 1, 0.45 } or (me.count > 0 and { 1, 0.82, 0.2 } or { 0.70, 0.68, 0.64 })
    det.chipText:SetText(me.attuned and L["Attuned"] or string.format(L["%d / %d steps"], me.count, me.total))
    det.chipText:SetTextColor(FLT.TextC(col[1], col[2], col[3]))
    det.chip:SetWidth((det.chipText:GetStringWidth() or 40) + 18)
    local dn = {}
    for _, n in ipairs(e.dungeons) do dn[#dn + 1] = DN(n) end
    det.sub:SetText(NM(e.name) .. "  |cff8a7a5a|||r  " .. (e.raid and L["Raid attunement"] or (e.required and L["Needed to enter"] or e.key.summons and L["Optional: summons a boss"] or L["Optional shortcut"]))
      .. (#e.dungeons > 1 and ("  |cff8a7a5a|||r  " .. table.concat(dn, ", ")) or ""))
    det.sum:SetWidth(W - 12); det.sum:SetText(e.key.summary or "")
    local y = -54 - math.max(14, det.sum:GetStringHeight() or 14) - 10
    -- the guild: who is attuned, who stands where
    local guild, roster = A.Guild(), A.Roster()
    wipe(cache)
    cache.at, cache.attunedNames, cache.attuned, cache.state = {}, {}, me.attuned, {}
    local names = {}
    for name in pairs(guild) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
      local p = A.Progress(e, g, guild[name].q or {}, guild[name].i or {})
      local r = roster[name]
      local label = "|cff" .. classHex(r and r.class) .. name .. "|r"
      -- at a step only with a sign of it (6.8.0-beta12, user 03.12.: "beim ersten step nicht einfach jedes gilden mitglied anzeigen"):
      -- its quest in their quest log, or their next step once they finished one of this key
      if p.attuned then cache.attunedNames[#cache.attunedNames + 1] = label
      else
        local log = guild[name].l or {}
        for _, n in ipairs(g.nodes) do
          if (n.step and n.step.quest and log[n.step.quest]) or (p.current[n] and p.count > 0) then
            cache.at[n] = cache.at[n] or {}; table.insert(cache.at[n], label)
          end
        end
      end
    end
    -- who in the guild has it: on the key's box (the green number) and in the card on the right when the key is picked - no list in the
    -- middle any more (6.8.0-beta18, user 03.12.: "wenn viele leute das haben wird es da schnell voll und unuebersichtlich")
    det.stepsHead:ClearAllPoints(); det.stepsHead:SetPoint("TOPLEFT", 4, y); y = y - 28
    -- the boxes, row by row, centred; each row as wide as it fits (beta19, user 03.12.: three side by side made every box of Onyxia's
    -- chain small), the key's row a little bigger
    local pos, ry = {}, y
    for r, row in ipairs(g.rows) do
      local k = #row
      local fin = k == 1 and row[1].final
      local bw = math.min(fin and BW + 40 or BW, math.floor((W - 8 - (k - 1) * HG) / k))
      local bh = fin and BH + 12 or BH
      local x0 = math.floor((W - (k * bw + (k - 1) * HG)) / 2)
      for c, n in ipairs(row) do pos[n] = { x = x0 + (c - 1) * (bw + HG), y = ry, w = bw, h = bh, r = r } end
      ry = ry - bh - VG
    end
    nLines = 0
    local bi, firstCur = 0, nil
    for _, n in ipairs(g.nodes) do
      bi = bi + 1
      local b = box(bi)
      b.node = n
      local P = pos[n]
      b:SetSize(P.w, P.h); b:ClearAllPoints(); b:SetPoint("TOPLEFT", P.x, P.y)
      b.numText:SetText(P.r); b.num:SetShown(not n.final)
      b.icon:SetSize(n.final and 38 or 30, n.final and 38 or 30)
      local tx = n.final and 52 or 44
      b.name:ClearAllPoints(); b.name:SetPoint("TOPLEFT", tx, n.final and -11 or -7); b.name:SetPoint("RIGHT", -8, 0)
      b.sub:ClearAllPoints(); b.sub:SetPoint("TOPLEFT", tx, n.final and -31 or -25); b.sub:SetPoint("RIGHT", -32, 0)
      local st = me.done[n] and "done" or nil
      if not st and n.step then st = logState(n.step) end
      if not st then st = me.current[n] and "current" or "open" end
      if (st == "current" or st == "inlog" or st == "ready") and not firstCur then firstCur = n end
      cache.state[n] = st
      boxState(b, st)
      local cnt
      local bd, bb
      if n.step then bd, bb = bossFor(n.step) end
      if b.boss then
        b.boss:SetShown(bb ~= nil); b.icon:SetAlpha(bb and 0 or 1)
        if bb and UI.setBossPortrait then UI.setBossPortrait(b.boss.portrait, bd, bb) end
      end
      if n.final then
        local qh = qualityHex(e.item)
        b.icon:SetTexture(itemIcon(e.item)); b.name:SetText(qh and ("|cff" .. qh .. NM(e.name) .. "|r") or NM(e.name))
        b.sub:SetText(e.raid and L["Raid attunement"] or L["Key"])
        b.who = cache.attunedNames; cnt = #cache.attunedNames
        b.bubbleCard:SetBorder(0.40, 0.85, 0.45, 0.95); b.bubbleCard:SetFill(0.08, 0.22, 0.10, 0.97)
      else
        local s = n.step
        b.icon:SetTexture(s.quest and ICON_QUEST or (s.loot and itemIcon(s.loot.item)) or ICON_STEP)
        b.name:SetText(NM(s.name))
        local where = zoneOf(s.pickup)
        local lvl = s.requires or s.level
        b.sub:SetText((s.quest and L["Quest"] or L["Step"]) .. (where and (DOT .. where) or "") .. (lvl and (DOT .. string.format(L["Lv %d"], lvl)) or ""))
        b.who = cache.at[n]; cnt = b.who and #b.who or 0
        b.bubbleCard:SetBorder(0.45, 0.62, 0.95, 0.95); b.bubbleCard:SetFill(0.10, 0.16, 0.30, 0.97)
      end
      b.bubble:SetShown(cnt > 0); b.bubbleText:SetText(cnt)
      b:Show()
      -- the lines to its children: down, across, down
      for _, ch in ipairs(n.children) do
        local px, py = pos[n].x + math.floor(pos[n].w / 2), pos[n].y - pos[n].h
        local cx, cy = pos[ch].x + math.floor(pos[ch].w / 2), pos[ch].y
        local my = py - math.floor(VG / 2)
        local ok = me.done[n]
        line(px - 1, py, 2, py - my, ok)
        if math.abs(cx - px) > 1 then line(math.min(px, cx) - 1, my + 1, math.abs(cx - px) + 2, 2, ok) end
        line(cx - 1, my, 2, my - cy, ok)
      end
    end
    for k = bi + 1, #boxes do boxes[k]:Hide(); boxes[k].node = nil end
    for k = nLines + 1, #lines do lines[k]:Hide() end
    y = ry + VG - 10
    det.hint:ClearAllPoints(); det.hint:SetPoint("TOPLEFT", 4, y); det.hint:SetWidth(W - 12)
    det.hint:SetText(L["Green = done, blue = in your quest log, gold = your next step. The blue number: guild members (with OneForAll) at that step, the green one on the key: who has it."])
    y = y - 34
    dchild:SetHeight(math.max(1, -y))
    -- the step on the right: the one picked before, else your next step, else the key
    local keep = pane.picked and cache.state[pane.picked] and pane.picked
    pane.Pick(keep or firstCur or g.final)
  end

  -- the side list (UI/Dungeons.lua) asks: the name and your progress of an entry; a place twice (Blackrock Depths) shows its key
  function pane.NavLabel(e)
    local twice = 0
    for _, o in ipairs(A.List()) do if o.place == e.place then twice = twice + 1 end end
    return twice > 1 and NM(e.name) or placeName(e)
  end
  function pane.NavCount(e)
    local q, i = A.Mine()
    local p = A.Progress(e, A.Graph(e, side()), q, i)
    if p.attuned then return "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12|t" end
    return (p.count > 0 and "|cffffd133" or "") .. p.count .. "/" .. p.total .. (p.count > 0 and "|r" or "")
  end
  function pane:Refresh()
    local list = A.List()
    local keep = false
    for _, e in ipairs(list) do if e == self.selected then keep = true end end
    self.Show1(keep and self.selected or list[1])
    if self.onRefresh then self.onRefresh() end
  end
  local queued = false
  A.onChange = function()
    if not pane:IsVisible() or queued then return end
    queued = true
    local function go() queued = false; if pane:IsVisible() then pane:Refresh() end end
    if C_Timer and C_Timer.After then C_Timer.After(0.5, go) else go() end
  end
  pane:SetScript("OnShow", function(self) A.Ask(); self:Refresh() end)
  -- hidden until Dungeons & Raids shows it, so OnShow fills it the first time too (beta11/12 stayed empty until an entry was clicked)
  pane:Hide()
  return pane
end
