local _, FLT = ...
FLT.DOT = FLT.DOT or "·" -- separator dot (Locales/Locale.lua; another one on Russian clients)
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local unpack = unpack or table.unpack

-- Armory > Characters (6.7.0, user 01.12.2026): every character of the account - level, gold, rested XP, last seen,
-- professions and their cooldowns on the left; a click shows gear, reputation, bags and bank on the right.
-- Data: Characters.lua (OneForAllDB.chars), OneForAllDB.infoGold / profCD (UI/InfoBar.lua). Built when the view opens first.

local GOLD = UI.GOLD
local TEXT = {0.92, 0.90, 0.84}
local DIM = {0.62, 0.60, 0.56}
local GREEN = "|cff40ff60"
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
-- equipment slots in the order of the character window
local SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

local function newText(parent, template, w, color)
  local fs = FLT.NewFS(parent, nil, "OVERLAY", template or "GameFontHighlightSmall")
  if w then fs:SetWidth(w) end
  fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
  if color then fs:SetTextColor(FLT.TextC(unpack(color))) end
  return fs
end
local function money(c) if FLT.QoL and FLT.QoL.Money then return FLT.QoL.Money(math.floor(c or 0)) end return tostring(c) end
local function classHex(cls)
  local cc = type(RAID_CLASS_COLORS) == "table" and cls and RAID_CLASS_COLORS[cls]
  if not cc then return "|cffebe5d6" end
  return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255), math.floor(cc.g * 255), math.floor(cc.b * 255))
end
local function className(cls) return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls or "" end
local function classIcon(tex, cls)
  tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
  local tc = type(CLASS_ICON_TCOORDS) == "table" and cls and CLASS_ICON_TCOORDS[cls]
  if tc then tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) else tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); tex:SetTexCoord(0, 1, 0, 1) end
end
local function ago(t, mine)
  if mine then return GREEN .. L["Online now"] .. "|r" end
  if not t then return "?" end
  local s = math.max(0, time() - t)
  if s < 3600 then return string.format(L["%d min ago"], math.max(1, math.floor(s / 60))) end
  if s < 86400 then return string.format(L["%d h ago"], math.floor(s / 3600)) end
  if s < 172800 then return L["1 day ago"] end
  return string.format(L["%d days ago"], math.floor(s / 86400))
end
local function cdName(g, entry)
  if FLT.CraftCdName then return FLT.CraftCdName(g, entry) end -- (UI/InfoBar.lua: the transmute's own name, beta9)
  if g == "transmute" then return L["Transmute"] end
  local ok, n = pcall(function() return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(g)) or (GetSpellInfo and GetSpellInfo(g)) end)
  return ok and n or tostring(g)
end
local function cdText(ready)
  local s = math.max(0, (ready or 0) - time())
  if s <= 0 then return GREEN .. L["Ready"] .. "|r" end
  if s >= 86400 then return string.format("%dd %dh", math.floor(s / 86400), math.floor(s % 86400 / 3600)) end
  return string.format("%dh %02dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
end
local function itemID(s) return tonumber(tostring(s):match("item:(%d+)")) end
local function itemTip(owner, link)
  if UI.TipAtMouse then UI.TipAtMouse(owner) else GameTooltip:SetOwner(owner, "ANCHOR_RIGHT") end
  if not pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:AddLine(link) end
  GameTooltip:Show()
end

-- XP bar (6.7.0-beta3, user 01.12.: "experience und rested deutlicher sichtbar ... ueber eine Bar ... lila fuer exp und blau fuer
-- rested"): purple = XP of the level, blue = the rested XP after it (up to the end of the level), in the style of the Skill-Up bars
local XP_C, REST_C = { 0.58, 0.24, 0.82 }, { 0.16, 0.46, 0.96 }
local REST_HEX = "|cff4d8cff"
local function newBar(parent, w, h)
  local b = CreateFrame("Frame", nil, parent); b:SetSize(w, h)
  local rad = h >= 14 and 5 or 3
  UI.MarkBG(UI.RoundRect(b, b, "BACKGROUND", 0, rad, 1, 0.07, 0.06, 0.05, 0.95))
  UI.RoundRect(b, b, "BORDER", 0, rad + 1, 0, 0.62, 0.47, 0.24, 0.95, UI.ASSET_ROOT .. "window_ring")
  local ins = h >= 14 and 3 or 2
  local function fill(c)
    local t = b:CreateTexture(nil, "ARTWORK"); FLT.SetTex(t, "Interface\\TargetingFrame\\UI-StatusBar")
    t:SetVertexColor(FLT.SkinC(c[1], c[2], c[3])); t:SetHeight(h - 2 * ins)
    return t
  end
  b.xp, b.rest = fill(XP_C), fill(REST_C)
  if h >= 14 then
    b.text = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); b.text:SetPoint("CENTER", 0, 0)
    local font, size = b.text:GetFont(); if font then b.text:SetFont(font, size or 11, "OUTLINE") end
  end
  function b:Set(xp, max, rest)
    local inner = w - 2 * ins
    local fx = math.max(0, math.min(1, (xp or 0) / max))
    local fr = math.max(0, math.min(1 - fx, (rest or 0) / max))
    local wx, wr = math.floor(inner * fx + 0.5), math.floor(inner * fr + 0.5)
    self.xp:ClearAllPoints(); self.xp:SetPoint("LEFT", ins, 0); self.xp:SetWidth(math.max(0.01, wx)); self.xp:SetShown(wx > 0)
    self.rest:ClearAllPoints(); self.rest:SetPoint("LEFT", ins + wx, 0); self.rest:SetWidth(math.max(0.01, wr)); self.rest:SetShown(wr > 0)
  end
  return b
end

-- every character we know something about: { key, d (Characters.lua or nil), name, realm, class, gold, cds, mine, server }
local function allChars()
  local out, seen = {}, {}
  local DB = type(OneForAllDB) == "table" and OneForAllDB or {}
  local function add(key, src)
    if seen[key] or type(src) ~= "table" then return end
    seen[key] = true
    local d = type(DB.chars) == "table" and DB.chars[key] or nil
    local name, realm, cls = FLT.CharOf(key, d or src)
    local g = type(DB.infoGold) == "table" and DB.infoGold[key]
    local cd = type(DB.profCD) == "table" and DB.profCD[key]
    local server = tostring(key):match("^Player%-(%d+)%-")
    -- some realms give no name (beta2): "Server 6855"
    if not realm or realm == "" then realm = server and string.format(L["Server %s"], server) or "?" end
    local mine = FLT.IsMyChar and FLT.IsMyChar(key) or false
    -- only the cooldowns the player tracks (FLT.CraftCdOff, UI/InfoBar.lua; 6.9.0-beta10)
    local cds = type(cd) == "table" and cd.cds or nil
    if cds and FLT.CraftCdOff then
      local keep
      for g, t in pairs(cds) do if not FLT.CraftCdOff(g) then keep = keep or {}; keep[g] = t end end
      cds = keep
    end
    local gold = type(g) == "table" and g[1] or nil
    -- the character we play: his money now (6.8.0-beta17, Discord elbarto 02.12.: 42g shown, 329g in the bags - the stored
    -- amount is only written when the gold of the info bar updates)
    local live = mine and GetMoney and GetMoney() or 0
    if live > 0 then gold = live end
    out[#out + 1] = { key = key, d = d, name = name, realm = realm, class = cls, full = FLT.ShowName(key, d or src), -- first and surname, also from the info bar entry (6.15.0-beta2)
      gold = gold, cds = cds, cdEntry = type(cd) == "table" and cd or nil, mine = mine, server = server }
  end
  for _, t in ipairs({ "chars", "infoGold", "profCD" }) do
    if type(DB[t]) == "table" then for k, v in pairs(DB[t]) do add(k, v) end end
  end
  return out
end

function UI.CreateCharView(body)
  local view = CreateFrame("Frame", nil, body); view:SetAllPoints(); view:Hide()
  local ROW_W, DW = 258, 452
  local left = CreateFrame("Frame", nil, view); left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(300)
  UI.Column(left, 4)
  local lsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, left, "UIPanelScrollFrameTemplate"))
  lsf:SetPoint("TOPLEFT", 10, -10); lsf:SetPoint("BOTTOMRIGHT", -28, 8)
  local list = CreateFrame("Frame", nil, lsf); list:SetSize(262, 1); lsf:SetScrollChild(list)
  UI.AutoHideScrollBar(lsf); UI.WheelStep(lsf, 65)
  local right = CreateFrame("Frame", nil, view); right:SetPoint("TOPLEFT", 308, 0); right:SetPoint("BOTTOMRIGHT")
  local dsf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate"))
  dsf:SetPoint("TOPLEFT", 14, -12); dsf:SetPoint("BOTTOMRIGHT", -28, 10)
  local detail = CreateFrame("Frame", nil, dsf); detail:SetSize(DW, 1); dsf:SetScrollChild(detail)
  UI.AutoHideScrollBar(dsf); UI.WheelStep(dsf, 60)

  local selected, lastSel
  local rows, heads = {}, {}
  local function row(i)
    local r = rows[i]; if r then return r end
    r = CreateFrame("Button", nil, list); r:SetSize(ROW_W, 62)
    r.card = UI.CardRow(r)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(32, 32); r.icon:SetPoint("LEFT", 6, 0)
    r.name = newText(r, "GameFontHighlight", ROW_W - 70); r.name:SetPoint("TOPLEFT", 46, -5)
    r.sub = newText(r, "GameFontHighlightSmall", ROW_W - 54, TEXT); r.sub:SetPoint("TOPLEFT", 46, -22)
    r.sub2 = newText(r, "GameFontHighlightSmall", ROW_W - 54, DIM); r.sub2:SetPoint("TOPLEFT", 46, -37)
    r.bar = newBar(r, ROW_W - 56, 8); r.bar:SetPoint("BOTTOMLEFT", 46, 6)
    -- small marks at the top right, each with a tooltip (6.9.0-beta9, user 04.12.: "das Transmute icon ... nicht ganz klar ... beim drueber
    -- hovern zeigen, welche transmutes auf CD sind" / "ob er rested ... ausgeloggt hat ... mit einem schlaf icon ZZz"); a click selects the row
    local function mark(tex, coords)
      local m = CreateFrame("Frame", nil, r); m:SetSize(16, 16); m:EnableMouse(true)
      m.t = m:CreateTexture(nil, "OVERLAY"); m.t:SetAllPoints(); m.t:SetTexture(tex)
      if coords then m.t:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
      m:SetScript("OnMouseUp", function() if r.Click then r:Click() end end)
      m:SetScript("OnLeave", function() GameTooltip:Hide() end)
      return m
    end
    -- a profession cooldown of this character is ready: the tooltip lists them all
    r.cd = mark("Interface\\Icons\\INV_Fabric_Moonrag_01"); r.cd:SetPoint("TOPRIGHT", -6, -6)
    r.cd:SetScript("OnEnter", function(self)
      local c = r.char; if not (c and c.cds) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Profession cooldowns"])
      local cl = {}
      for g, ready in pairs(c.cds) do cl[#cl + 1] = { cdName(g, c.cdEntry), ready } end
      table.sort(cl, function(a, b) return a[2] < b[2] end)
      for _, x in ipairs(cl) do GameTooltip:AddDoubleLine(x[1], cdText(x[2]), 1, 1, 1, 1, 1, 1) end
      GameTooltip:Show()
    end)
    -- logged out resting (inn or city): the game's own Zzz of the player portrait
    r.rest = mark("Interface\\CharacterFrame\\UI-StateIcon", { 0, 0.5, 0, 0.421875 })
    r.rest:SetScript("OnEnter", function(self)
      local c = r.char; if not c then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(L["Resting"])
      GameTooltip:AddLine(c.mine and L["In an inn or a city right now: rested XP grows."] or L["Logged out in an inn or a city: rested XP grows four times as fast as out in the world."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    r:SetScript("OnClick", function(self) selected = self.key; view:Refresh(true) end)
    rows[i] = r
    return r
  end
  local function head(i)
    local h = heads[i]; if h then return h end
    h = CreateFrame("Frame", nil, list); h:SetSize(ROW_W, 22)
    h.text = newText(h, "GameFontNormalSmall", ROW_W - 100, UI.HEAD_GOLD); h.text:SetPoint("LEFT", 4, -2)
    h.gold = newText(h, "GameFontHighlightSmall", 110, DIM); h.gold:SetPoint("RIGHT", -4, -2); h.gold:SetJustifyH("RIGHT")
    local line = UI.makeTexture(h, "ARTWORK", 0.72, 0.50, 0.12, 0.45); line:SetPoint("BOTTOMLEFT", 2, 0); line:SetPoint("BOTTOMRIGHT", -2, 0); line:SetHeight(1)
    heads[i] = h
    return h
  end

  -- detail parts
  local dIcon = detail:CreateTexture(nil, "ARTWORK"); dIcon:SetSize(40, 40); dIcon:SetPoint("TOPLEFT", 2, -2)
  local dTitle = newText(detail, "GameFontNormalLarge", DW - 160, GOLD); dTitle:SetPoint("TOPLEFT", 50, -4)
  do local font, _, flags = dTitle:GetFont(); if font then dTitle:SetFont(font, 17, flags) end end
  local dSub = newText(detail, "GameFontHighlightSmall", DW - 60, TEXT); dSub:SetPoint("TOPLEFT", 50, -27)
  local forget = UI.GoldButton(detail, L["Forget"], 90, 22, nil, 11); forget:SetPoint("TOPRIGHT", -4, -4)
  forget:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine(L["Forget"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Takes the character off this list (and off the gold list). It comes back as soon as you log in with it again."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  forget:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local infos = {}
  local function info(i)
    local l = infos[i]; if l then return l end
    l = { label = newText(detail, "GameFontNormalSmall", 120, GOLD), text = newText(detail, "GameFontHighlightSmall", DW - 140) }
    infos[i] = l
    return l
  end
  local note = newText(detail, "GameFontDisableSmall", DW - 10); note:SetWordWrap(true)
  local bigBar = newBar(detail, 300, 18)
  local titles = {}
  local function title(i, text)
    local t = titles[i] or UI.SectionTitle(detail, text, 2, 0, -6); titles[i] = t
    t:SetText(text); t:Show(); t.divider:Show()
    return t
  end
  local lines = {}
  local function lineRow(i)
    local r = lines[i]; if r then return r end
    r = CreateFrame("Frame", nil, detail); r:SetSize(DW - 4, 18)
    r.a = newText(r, "GameFontHighlightSmall", DW - 150); r.a:SetPoint("LEFT", 6, 0)
    r.b = newText(r, "GameFontHighlightSmall", 140); r.b:SetPoint("RIGHT", -6, 0); r.b:SetJustifyH("RIGHT")
    lines[i] = r
    return r
  end
  local gearRows = {}
  local function gearRow(i)
    local r = gearRows[i]; if r then return r end
    r = CreateFrame("Button", nil, detail); r:SetSize(DW / 2 - 6, 26)
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 2, 0)
    r.name = newText(r, "GameFontHighlightSmall", DW / 2 - 40); r.name:SetPoint("LEFT", 30, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.08))
    r:SetScript("OnEnter", function(self) if self.link then itemTip(self, self.link) end end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self) if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
      local _, l = GetItemInfo(self.link); if l then ChatEdit_InsertLink(l) end end end)
    gearRows[i] = r
    return r
  end
  local cells = {}
  local CELL = 34
  local function cell(i)
    local c = cells[i]; if c then return c end
    c = CreateFrame("Button", nil, detail); c:SetSize(CELL - 2, CELL - 2)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetAllPoints()
    c.count = FLT.NewFS(c, nil, "OVERLAY", "NumberFontNormal"); c.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local hl = c:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15)
    c:SetScript("OnEnter", function(self) itemTip(self, "item:" .. self.id) end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[i] = c
    return c
  end

  local function render(c)
    local d = c.d
    for _, t in pairs(titles) do t:Hide(); t.divider:Hide() end
    for _, l in pairs(infos) do l.label:Hide(); l.text:Hide() end
    for _, r in pairs(lines) do r:Hide() end
    for _, r in pairs(gearRows) do r:Hide() end
    for _, r in pairs(cells) do r:Hide() end
    classIcon(dIcon, c.class)
    local nm = c.full or c.name
    dTitle:SetText(classHex(c.class) .. tostring(nm) .. "|r")
    local bits = {}
    if d and d.lv then bits[#bits + 1] = string.format(L["Level %d"], d.lv) end
    if d and d.race then bits[#bits + 1] = d.race end
    if c.class then bits[#bits + 1] = className(c.class) end
    bits[#bits + 1] = c.realm
    if d and d.faction then bits[#bits + 1] = d.faction == "Alliance" and L["Alliance"] or (d.faction == "Horde" and L["Horde"] or d.faction) end
    dSub:SetText(table.concat(bits, "  " .. FLT.DOT .. "  "))
    forget:SetShown(not c.mine)
    forget:SetScript("OnClick", function()
      UI.Confirm(string.format(L["Forget %s?"], tostring(nm)), function()
        if FLT.Chars then FLT.Chars.Forget(c.key) end
        selected = nil; view:Refresh()
      end)
    end)
    local y = -52
    local ni = 0
    bigBar:Hide()
    local function infoLine(label, text)
      ni = ni + 1; local l = info(ni)
      l.label:ClearAllPoints(); l.label:SetPoint("TOPLEFT", 6, y); l.text:ClearAllPoints(); l.text:SetPoint("TOPLEFT", 130, y)
      l.label:SetText(label); l.text:SetText(text); l.label:Show(); l.text:Show(); y = y - 18
    end
    if c.gold then infoLine(L["Gold"], money(c.gold)) end
    do -- Gear Score and average item level (6.19.0-beta5)
      local GS = FLT.GearScore
      local gs, lv = nil, nil
      if d and GS and GS.On() then gs, lv = GS.Char(d, c.class) end
      if gs and gs > 0 then infoLine(L["Gear Score"], GS.Line(gs, lv)) end
    end
    if d then
      if d.xpMax and d.xpMax > 0 and d.lv and d.maxLv and d.lv < d.maxLv then
        -- the bar in place of the text (beta3), the numbers on it
        infoLine(L["Experience"], "")
        bigBar:ClearAllPoints(); bigBar:SetPoint("TOPLEFT", 128, y + 20); bigBar:Show(); y = y - 6
        bigBar:Set(d.xp, d.xpMax, FLT.Chars and FLT.Chars.RestedNow(d, c.mine))
        bigBar.text:SetText(string.format("%d / %d  (%d%%)", d.xp or 0, d.xpMax, math.floor((d.xp or 0) / d.xpMax * 100)))
      end
      local r = FLT.Chars and FLT.Chars.RestedNow(d, c.mine)
      if r then
        local pct = math.floor(r / d.xpMax * 100 + 0.5)
        local where = d.resting and L["resting in an inn or a city"] or L["out in the world"]
        infoLine(L["Rested XP"], string.format("%s%s%d%%|r  |cff9d9d9d(%s)|r", REST_HEX, c.mine and "" or "~", pct, where))
      end
      infoLine(L["Last seen"], ago(d.seen, c.mine))
      if d.zone then infoLine(L["Location"], d.zone) end
    end
    local nl = 0
    local function textLine(a, b)
      nl = nl + 1; local lr = lineRow(nl); lr:ClearAllPoints(); lr:SetPoint("TOPLEFT", 0, y); lr:Show()
      lr.a:SetText(a); lr.b:SetText(b or ""); y = y - 19
    end
    if not d then
      y = y - 8
      note:ClearAllPoints(); note:SetPoint("TOPLEFT", 4, y); note:Show()
      note:SetText(L["Not recorded yet - log in with this character once."])
      y = y - 30
    else note:Hide() end
    local nt = 0
    local function section(text) y = y - 10; nt = nt + 1; local t = title(nt, text); t:ClearAllPoints(); t:SetPoint("TOPLEFT", 2, y); y = y - 26 end

    -- professions and their cooldowns
    local hasCd = c.cds and next(c.cds)
    if (d and d.profs and #d.profs > 0) or hasCd then
      section(L["Professions"])
      for _, p in ipairs(d and d.profs or {}) do textLine(p[1], (p[3] and p[3] > 0) and (p[2] .. " / " .. p[3]) or tostring(p[2])) end
      if hasCd then
        local cl = {}
        for g, ready in pairs(c.cds) do cl[#cl + 1] = { cdName(g, c.cdEntry), ready } end
        table.sort(cl, function(a, b) return a[2] < b[2] end)
        for _, x in ipairs(cl) do textLine("|cff9d9d9d" .. L["Cooldown"] .. ":|r " .. x[1], cdText(x[2])) end
      end
    end

    -- gear in two columns
    if d and d.gear then
      section(L["Gear"])
      local n = 0
      for _, slot in ipairs(SLOTS) do
        local link = d.gear[slot]
        if link then
          n = n + 1; local r = gearRow(n); r.link = link
          r:ClearAllPoints(); r:SetPoint("TOPLEFT", (n % 2 == 1) and 0 or (DW / 2), y - math.floor((n - 1) / 2) * 27); r:Show()
          local id = itemID(link)
          local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
          r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
          local name, _, q = GetItemInfo(link)
          if not name and id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
          r.name:SetText(name or (L["Item"] .. " " .. tostring(id)))
          local qc = q and type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q]
          if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(FLT.TextC(unpack(TEXT))) end
        end
      end
      y = y - math.ceil(n / 2) * 27 - 2
    end

    -- reputation: the factions of the game's list with their headers, standing coloured
    if d and d.rep and #d.rep > 0 then
      section(L["Reputation"])
      local lastHead
      for _, f in ipairs(d.rep) do
        if f.h and f.h ~= lastHead then lastHead = f.h; textLine("|cffc9a227" .. f.h .. "|r") end
        local label = _G["FACTION_STANDING_LABEL" .. tostring(f.st)]
        if type(label) ~= "string" then label = tostring(f.st) end
        local fc = type(FACTION_BAR_COLORS) == "table" and FACTION_BAR_COLORS[f.st]
        local hex = fc and string.format("|cff%02x%02x%02x", math.floor(fc.r * 255), math.floor(fc.g * 255), math.floor(fc.b * 255)) or "|cffffffff"
        textLine("   " .. f.n, ((f.m or 0) > 0 and ("|cff9d9d9d" .. (f.v or 0) .. " / " .. f.m .. "|r  ") or "") .. hex .. label .. "|r")
      end
    end

    -- bags and bank as icon grids (item class order)
    local nc = 0
    local function grid(items)
      local ids = {}
      for id in pairs(items) do ids[#ids + 1] = id end
      local cls = {}
      for _, id in ipairs(ids) do local _, _, _, _, _, ci = GetItemInfoInstant(id); cls[id] = ci or 99 end
      table.sort(ids, function(a, b) if cls[a] ~= cls[b] then return cls[a] < cls[b] end return a < b end)
      local per = math.floor(DW / CELL)
      for i, id in ipairs(ids) do
        nc = nc + 1; local cc = cell(nc); cc.id = id
        cc:ClearAllPoints(); cc:SetPoint("TOPLEFT", ((i - 1) % per) * CELL, y - math.floor((i - 1) / per) * CELL); cc:Show()
        cc.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        cc.count:SetText((items[id] or 1) > 1 and items[id] or "")
      end
      y = y - math.ceil(#ids / per) * CELL - 4
    end
    if d and d.bags then section(L["Bags"]); grid(d.bags) end
    if d then
      section(L["Bank"])
      if d.bank and d.bankAt then
        textLine("|cff9d9d9d" .. string.format(L["As of the last visit to the bank (%s)."], ago(d.bankAt)) .. "|r")
        grid(d.bank)
      else
        textLine("|cff9d9d9d" .. L["Open the bank once with this character to see it here."] .. "|r")
      end
    end
    detail:SetHeight(-y + 10)
  end

  function view:Refresh(keepScroll)
    if FLT.Chars and FLT.Chars.Snapshot then FLT.Chars.Snapshot() end -- the played character as he is now
    for _, r in ipairs(rows) do r:Hide() end
    for _, h in ipairs(heads) do h:Hide() end
    local chars = allChars()
    local myRealm
    for _, c in ipairs(chars) do if c.mine then myRealm = c.realm end end
    local myServer = tostring(FLT.CharKey and FLT.CharKey() or ""):match("^Player%-(%d+)%-")
    -- one group per realm (and server: realms of both rule sets carry the same name, 6.2.18)
    local groups, byKey = {}, {}
    for _, c in ipairs(chars) do
      local gk = c.realm .. "|" .. (c.server or "")
      local g = byKey[gk]
      if not g then g = { realm = c.realm, server = c.server, list = {}, gold = 0 }; byKey[gk] = g; groups[#groups + 1] = g end
      g.list[#g.list + 1] = c; g.gold = g.gold + (c.gold or 0)
    end
    local nameCount = {}
    for _, g in ipairs(groups) do nameCount[g.realm] = (nameCount[g.realm] or 0) + 1 end
    local function home(g) return g.realm == myRealm and (not myServer or not g.server or g.server == myServer) end
    table.sort(groups, function(a, b)
      local ha, hb = home(a), home(b)
      if ha ~= hb then return ha end
      if a.realm ~= b.realm then return a.realm < b.realm end
      return tostring(a.server) < tostring(b.server)
    end)
    local sel
    for _, c in ipairs(chars) do if c.key == selected then sel = c end end
    if not sel then for _, c in ipairs(chars) do if c.mine then sel = c end end end
    local y, nr = -2, 0
    for gi, g in ipairs(groups) do
      table.sort(g.list, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        local la, lb = a.d and a.d.lv or 0, b.d and b.d.lv or 0
        if la ~= lb then return la > lb end
        return tostring(a.name) < tostring(b.name)
      end)
      sel = sel or g.list[1]
      local h = head(gi); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, y); h:Show(); y = y - 25
      h.text:SetText(g.realm .. ((nameCount[g.realm] > 1 and g.server) and (" (" .. g.server .. ")") or ""))
      h.gold:SetText(g.gold > 0 and money(g.gold - g.gold % 100) or "")
      for _, c in ipairs(g.list) do
        nr = nr + 1; local r = row(nr); r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, y); r:Show(); y = y - 65
        r.key, r.char = c.key, c
        classIcon(r.icon, c.class)
        local nm = c.full or c.name
        r.name:SetText(classHex(c.class) .. tostring(nm) .. "|r")
        local d = c.d
        local s1 = {}
        if d and d.lv then s1[#s1 + 1] = string.format(L["Level %d"], d.lv) end
        if c.gold then s1[#s1 + 1] = money(c.gold - c.gold % 100) end
        -- Gear Score on the tile (6.19.0-beta5, user 19.12.2026: "direkt in der Kachel ... dass man es direkt sieht"), from the stored gear
        local GS = FLT.GearScore
        local gs = d and GS and GS.On() and GS.Char(d, c.class)
        if gs and gs > 0 then s1[#s1 + 1] = GS.Hex(gs) .. "GS " .. gs .. "|r" end -- (the item level: in the detail on the right)
        r.sub:SetText(#s1 > 0 and table.concat(s1, "  " .. FLT.DOT .. "  ") or className(c.class))
        if d then
          local s2 = {}
          local rv = FLT.Chars and FLT.Chars.RestedNow(d, c.mine)
          if rv and rv > 0 then s2[#s2 + 1] = REST_HEX .. string.format(L["Rested %s"], (c.mine and "" or "~") .. math.floor(rv / d.xpMax * 100 + 0.5) .. "%") .. "|r" end
          s2[#s2 + 1] = ago(d.seen, c.mine)
          r.sub2:SetText(table.concat(s2, "  " .. FLT.DOT .. "  "))
        else
          r.sub2:SetText(L["Not recorded yet"])
        end
        local leveling = d and d.xpMax and d.xpMax > 0 and d.lv and d.maxLv and d.lv < d.maxLv
        r.bar:SetShown(leveling and true or false)
        if leveling then r.bar:Set(d.xp, d.xpMax, FLT.Chars and FLT.Chars.RestedNow(d, c.mine)) end -- (beta4: the blue part was missing)
        local ready = false
        for _, t in pairs(c.cds or {}) do if (t or 0) <= time() then ready = true end end
        r.cd:SetShown(ready)
        local resting = leveling and (c.mine and (IsResting and IsResting()) or (not c.mine and d.resting)) and true or false
        r.rest:SetShown(resting)
        r.rest:ClearAllPoints(); r.rest:SetPoint("TOPRIGHT", ready and -26 or -6, -6)
        r.card:SetSelected(c == sel)
      end
      y = y - 4
    end
    list:SetHeight(math.max(1, -y))
    if not keepScroll then lsf:SetVerticalScroll(0) end
    if sel then
      selected = sel.key
      if sel.key ~= lastSel then dsf:SetVerticalScroll(0); lastSel = sel.key end
      render(sel)
    end
  end

  if FLT.Chars then FLT.Chars.onChange = function() if view:IsVisible() then view:Refresh(true) end end end
  return view
end
