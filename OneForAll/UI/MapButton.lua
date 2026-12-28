local ADDON, FLT = ...
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)

-- OneForAll button on the world map (6.0.2, user 01.11.; the idea from RareScanner's map button): the round logo at
-- the top left of the map opens a list with every switch of Quality of Life > World Map (Map Landmarks and its parts,
-- Remove Fog, Dungeon map on M). The list stays open for more clicks; the map redraws at once.
-- Switch qol.mapButton. Placed below other addons' buttons in that corner (RareScanner ...), built on the first
-- map open. Nothing runs while the map is closed.

local btn -- FLT.UI is read when used: Widgets.lua loads after this file (beta12 error "upvalue UI nil")

local function Q() return FLT.QoL end

-- the rows: key = QoL key (or a function pair for the Dungeon map on M, which is not in qol)
local ROWS = {
  { key = "mapLandmarks", label = N"Map Landmarks" },
  { key = "lmDungeons", label = N"Dungeon & raid entrances", sub = true },
  { key = "lmFlight", label = N"Flight masters", sub = true },
  { key = "lmFlightCont", label = N"Flight masters on the continent map", sub = true }, -- 6.9.0-beta17 (user 04.12.: "in dem menue nicht drin?")
  { key = "lmTransport", label = N"Zeppelins, ships & tram", sub = true },
  { key = "lmTransitions", label = N"Zone transitions", sub = true },
  { key = "mapBooks", label = N"Library Books", sub = true },
  { key = "lmRecipes", label = N"Vendors with recipes you lack", sub = true },
  { key = "lmSkyborne", label = N"Skyborne: Ley Lines & Convergences", sub = true },
  { key = "mapQuests", label = N"Quest icons (! and ?)" },
  { key = "mapQuestGivers", label = N"Quest givers (!)", sub = true, parent = "mapQuests" }, -- 6.1.9 (user 07.11.)
  { key = "mapQuestTurnins", label = N"Turn-ins (?)", sub = true, parent = "mapQuests" },
  { key = "mapQuestsContinent", label = N"Also on the continent map", sub = true, parent = "mapQuests" },
  { key = "mapQuestNoRoutes", label = N"Hide walking routes", sub = true, parent = "mapQuests" }, -- 6.2.12-beta5
  { key = "mapQuestsGrey", label = N"Low level quests (grey)", sub = true, parent = "mapQuests" }, -- 6.2.12-beta15
  -- the quests hidden with Shift + right-click: ticked = some are hidden, a click shows them all again (6.21.0-beta2)
  { key = "hiddenQuests", label = N"Hidden quest icons", sub = true, parent = "mapQuests",
    count = function() return FLT.MapQuests and FLT.MapQuests.HiddenCount() or 0 end,
    get = function() return FLT.MapQuests and FLT.MapQuests.HiddenCount() > 0 end,
    set = function(v) if not v and FLT.MapQuests then FLT.MapQuests.ShowHidden() end end },
  { key = "guildMap", label = N"Guild members" }, -- 6.2.2 (user 09.11.: a switch for it on the map)
  { key = "mapFog", label = N"Remove Fog" },
  -- the colour for the unexplored parts, a drop-down like in Quality of Life (6.23.0, user 27.12.2026: "mir fehlt ... die Einstellung mit Tint")
  { key = "mapFogTint", label = N"Tint unexplored areas", sub = true, new = "6.23.0", choices = function() return Q().FOG_TINT_OPTIONS or {} end },
  { key = "mapFade", label = N"See-through map while moving" }, -- 6.17.0-beta28 (user 15.12.2026 "ja dann mach rein")
  { key = "mapZoneLevel", label = N"Zone level range" },
  { key = "dungeonMapKey", label = N"Dungeon map on M",
    get = function() return type(OneForAllDB) == "table" and OneForAllDB.dungeonMapKey ~= false end,
    set = function(v)
      if type(OneForAllDB) == "table" then OneForAllDB.dungeonMapKey = v and true or false end
      if FLT.ApplyDungeonMapKey then FLT.ApplyDungeonMapKey() end
    end },
}

local function value(r) if r.get then return r.get() end return Q().Get(r.key) and true or false end

local function redraw()
  -- only our own layers: refreshing the map's data providers from addon code made its pins count as addon code
  -- (ADDON_ACTION_BLOCKED SetPassThroughButtons when the map opened in combat, user 06.11.)
  if FLT.MapQuests and FLT.MapQuests.Refresh then FLT.MapQuests.Refresh() end
  if FLT.MapLandmarks then FLT.MapLandmarks.Apply() end
  if FLT.RefreshMapFog then FLT.RefreshMapFog() end
end

-- The list (user 01.11.: calmer, like RareScanner's): its own small menu that opens to the RIGHT of the button (the
-- map's left edge is near the screen edge), white text with tick boxes, the parts of Map Landmarks indented, a line
-- before Remove Fog. Stays open for more clicks; a click outside or Escape closes it. Built on first use.
local menu
local ROW_H = 21 -- slim (user 01.11.: covered too much of the map)
local function paintMenu()
  local landmarks = Q().Get("mapLandmarks")
  for _, row in ipairs(menu.rows) do
    row.check:SetShown(not row.r.choices and value(row.r))
    if row.r.choices then
      local cur = Q().Get(row.r.key) or "off"
      for _, o in ipairs(row.r.choices()) do if o.key == cur then row.val:SetText(L[o.label]) end end
    end
    -- the parts only work with their main switch on (Map Landmarks, or Quest icons for the continent switch)
    local dim = row.r.sub and not row.r.choices and not (row.r.parent and Q().Get(row.r.parent) or (not row.r.parent and landmarks))
    if row.r.count then
      local n = row.r.count()
      row.text:SetText(L[row.r.label] .. (n > 0 and (" (" .. n .. ")") or "")); dim = dim or n == 0
    end
    row.text:SetTextColor(dim and 0.5 or 0.92, dim and 0.5 or 0.90, dim and 0.5 or 0.84)
  end
  local fogOn = (Q().Get("mapFog") or (Q().Get("mapFogTint") or "off") ~= "off") and true or false -- (a tint draws them without Remove Fog too)
  local v = Q().Get("mapFogAlpha") or 100
  menu.fog:SetValue(v); menu.fogVal:SetText(v .. " %")
  menu.fog:SetAlpha(fogOn and 1 or 0.4); menu.fog:EnableMouse(fogOn); menu.fog:EnableMouseWheel(fogOn)
  if menu.fade then
    local on = Q().Get("mapFade") and true or false
    local a = Q().Get("mapFadeAlpha") or 50
    menu.fade:SetValue(a); menu.fadeVal:SetText(a .. " %")
    menu.fade:SetAlpha(on and 1 or 0.4); menu.fade:EnableMouse(on); menu.fade:EnableMouseWheel(on)
  end
end
local function buildMenu()
  menu = CreateFrame("Frame", "OneForAllWorldMapMenu", UIParent)
  menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:EnableMouse(true); menu:Hide()
  FLT.UI.FramedPanel(menu); menu:SetAlpha(0.9) -- a little see-through (user 01.11.)
  local catcher = CreateFrame("Button", nil, UIParent); catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:SetFrameLevel(1); catcher:RegisterForClicks("AnyUp"); catcher:Hide()
  catcher:SetScript("OnClick", function() menu:Hide() end)
  menu:SetFrameLevel(20)
  menu:SetScript("OnShow", function() catcher:Show() end)
  menu:SetScript("OnHide", function() catcher:Hide(); if FLT.UI.CloseDropDown then FLT.UI.CloseDropDown() end end)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllWorldMapMenu") end
  menu.rows = {}
  local y, w = -6, 0
  for i, r in ipairs(ROWS) do
    if r.key == "mapQuests" then -- a fine line before the other map switches
      local ln = menu:CreateTexture(nil, "ARTWORK"); ln:SetColorTexture(0.50, 0.42, 0.30, 0.6); ln:SetHeight(1)
      ln:SetPoint("TOPLEFT", 10, y - 4); ln:SetPoint("TOPRIGHT", -10, y - 4); y = y - 9
    end
    local row = CreateFrame("Button", nil, menu); row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", 4, y); row:SetPoint("TOPRIGHT", -4, y); y = y - ROW_H
    local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(0.90, 0.66, 0.22, 0.10)
    local x = r.sub and 20 or 6
    local box = row:CreateTexture(nil, "ARTWORK"); box:SetSize(15, 15); box:SetPoint("LEFT", x, 0)
    box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    row.check = row:CreateTexture(nil, "OVERLAY"); row.check:SetSize(15, 15); row.check:SetPoint("CENTER", box)
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.text = FLT.NewFS(row, nil, "OVERLAY", "GameFontHighlight")
    if r.sub then local font, _, flags = row.text:GetFont(); if font then row.text:SetFont(font, 11, flags) end end -- beta16 small font was too small (user 01.11.)
    row.text:SetPoint("LEFT", box, "RIGHT", 4, 0); row.text:SetText(L[r.label])
    w = math.max(w, x + 18 + (row.text:GetStringWidth() or 150) + 14 + (r.new and 12 or 0) + (r.count and 26 or 0))
    if r.new and FLT.UI.NewMark then -- yellow "!" for one release (CLAUDE.md "New" marks)
      local m = FLT.UI.NewMark(row, string.format(L["New in OneForAll %s."], r.new)); m:SetPoint("LEFT", row.text, "RIGHT", 3, 0)
    end
    if r.choices then -- no tick box: the chosen entry on the right, a click opens the list
      box:Hide()
      local arrow = row:CreateTexture(nil, "OVERLAY"); arrow:SetSize(12, 12); arrow:SetPoint("RIGHT", -8, 0)
      FLT.SetTex(arrow, FLT.UI.ASSET_ROOT .. "chevron"); arrow:SetTexCoord(0, 0.5, 0, 1)
      row.val = FLT.NewFS(row, nil, "OVERLAY", "GameFontNormal"); row.val:SetPoint("RIGHT", arrow, "LEFT", -4, 0)
      local most = 0
      for _, o in ipairs(r.choices()) do row.val:SetText(L[o.label]); most = math.max(most, row.val:GetStringWidth() or 0) end
      w = math.max(w, x + 18 + (row.text:GetStringWidth() or 150) + (r.new and 12 or 0) + 12 + most + 4 + 12 + 16)
    end
    row.r = r
    row:SetScript("OnClick", function()
      if r.choices then
        local list = {}
        for n, o in ipairs(r.choices()) do list[n] = { key = o.key, label = L[o.label] } end
        FLT.UI.OpenDropDown(row, list, Q().Get(r.key) or "off", function(v) Q().Set(r.key, v); redraw(); paintMenu() end, 120)
        return
      end
      if r.set then r.set(not value(r)) else Q().Set(r.key, not value(r)) end
      redraw(); paintMenu()
    end)
    menu.rows[i] = row
    if r.key == "mapFog" then -- how visible the unexplored parts are, 0-100 % (user 01.11.: also in this menu)
      local sl = FLT.UI.Slider(menu, 100, 0, 100, 5, function(v)
        menu.fogVal:SetText(v .. " %")
        if Q().Get("mapFogAlpha") ~= v then Q().Set("mapFogAlpha", v) end
      end)
      sl:SetPoint("TOPLEFT", 26, y - 1); y = y - ROW_H - 2
      menu.fogVal = FLT.NewFS(menu, nil, "OVERLAY", "GameFontHighlight"); menu.fogVal:SetPoint("LEFT", sl, "RIGHT", 8, 0)
      sl:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Unexplored areas"], 1, 0.82, 0)
        GameTooltip:AddLine(L["How visible the parts you have not explored yet are: 0 % hidden, 100 % fully shown."], 1, 1, 1, true); GameTooltip:Show()
      end)
      sl:SetScript("OnLeave", function() GameTooltip:Hide() end)
      menu.fog = sl
    end
    if r.key == "mapFade" then -- how visible the map stays while you move, 10-90 % (6.17.0-beta28, as in Quality of Life)
      local sl = FLT.UI.Slider(menu, 100, 10, 90, 5, function(v)
        menu.fadeVal:SetText(v .. " %")
        if Q().Get("mapFadeAlpha") ~= v then Q().Set("mapFadeAlpha", v) end
      end)
      sl:SetPoint("TOPLEFT", 26, y - 1); y = y - ROW_H - 2
      menu.fadeVal = FLT.NewFS(menu, nil, "OVERLAY", "GameFontHighlight"); menu.fadeVal:SetPoint("LEFT", sl, "RIGHT", 8, 0)
      sl:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Map while moving"], 1, 0.82, 0)
        GameTooltip:AddLine(L["How visible the world map stays while you move: 10 % nearly gone, 90 % nearly solid. Mouse wheel or drag."], 1, 1, 1, true); GameTooltip:Show()
      end)
      sl:SetScript("OnLeave", function() GameTooltip:Hide() end)
      menu.fade = sl
    end
  end
  menu:SetSize(math.max(170, w), -y + 6)
end
FLT._mapMenu = function() if not menu then buildMenu() end; paintMenu(); return menu end -- (tests)
local function openList(self)
  if not menu then buildMenu() end
  if menu:IsShown() then menu:Hide(); return end
  menu:ClearAllPoints(); menu:SetPoint("TOPLEFT", self, "TOPRIGHT", 6, 0) -- always to the right
  paintMenu(); menu:Show()
end

-- other addons' buttons in the top left corner of the map (RareScanner ...): ours sits right under the lowest one,
-- centred under it and a bit smaller than its frame (the logo fills its square, their art has a margin). Looked
-- for among the map's overlay frames and the children of the map and its canvas, by position (user 01.11.: ours
-- covered RareScanner's). Placed on every map open and once more a moment later (they may come later).
local function cornerButton()
  local canvas = WorldMapFrame.ScrollContainer or WorldMapFrame
  local cl, ct = canvas:GetLeft(), canvas:GetTop()
  if not (cl and ct) then return end
  local best
  local function check(f)
    if f == btn or type(f) ~= "table" or not (f.IsShown and f:IsShown() and f.GetLeft) then return end
    local l, t, wd, ht = f:GetLeft(), f:GetTop(), f:GetWidth() or 0, f:GetHeight() or 0
    if not (l and t) or wd < 12 or wd > 60 or ht < 12 or ht > 60 then return end
    if math.abs(l - cl) < 50 and ct - t > -12 and ct - t < 220 then
      if not best or f:GetBottom() < best:GetBottom() then best = f end
    end
  end
  for _, f in ipairs(WorldMapFrame.overlayFrames or {}) do check(f) end
  for _, f in ipairs({ WorldMapFrame:GetChildren() }) do check(f) end
  if canvas ~= WorldMapFrame then for _, f in ipairs({ canvas:GetChildren() }) do check(f) end end
  return best
end
local function place()
  local canvas = WorldMapFrame.ScrollContainer or WorldMapFrame
  local above = cornerButton()
  btn:ClearAllPoints()
  if above then
    -- 0.9 and 2 px to the right: their round art sits a little right of their frame's centre (user 01.11., beta14
    -- looked a few pixels too small and too far left)
    local size = math.floor(math.min(above:GetWidth(), above:GetHeight()) * 0.9 + 0.5)
    btn:SetSize(size, size)
    btn:SetPoint("TOP", above, "BOTTOM", 2, -3)
  else
    btn:SetSize(24, 24)
    btn:SetPoint("TOPLEFT", canvas, "TOPLEFT", 8, -8)
  end
end

local function create()
  btn = CreateFrame("Button", "OneForAllWorldMapButton", WorldMapFrame.ScrollContainer or WorldMapFrame)
  btn:SetSize(24, 24); btn:SetFrameStrata("HIGH"); btn:SetFrameLevel(510)
  btn.icon = btn:CreateTexture(nil, "ARTWORK"); btn.icon:SetAllPoints()
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
  btn:SetScript("OnClick", openList)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("OneForAll", 1, 0.82, 0)
    GameTooltip:AddLine(L["Click: map icons, quest icons, Remove Fog and the dungeon map."], 1, 1, 1, true); GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function refresh()
  if not WorldMapFrame then return end
  local on = Q() and Q().Get("mapButton")
  if not on then if btn then btn:Hide() end; return end
  if not btn then create() end
  btn.icon:SetTexture(FLT.LogoTexture and FLT.LogoTexture("round") or (FLT.UI.ASSET_ROOT .. "logo_round_teal"))
  if FLT.TintLogo then FLT.TintLogo(btn.icon) end
  place(); btn:Show()
  C_Timer.After(0.2, function() if btn:IsShown() then place() end end) -- other addons may add their button later
end
FLT.RefreshMapButton = refresh

-- the level range of the shown zone at the top right of the map, and behind the zone name when you hover a zone on
-- the continent map (user 01.11., switch qol.mapZoneLevel, on by default). The game's numbers when it has some
-- (C_Map.GetMapLevels, empty in Forever), else Data/ZoneLevels.lua.
local function levels(id)
  local lo, hi
  if C_Map and C_Map.GetMapLevels then lo, hi = C_Map.GetMapLevels(id) end
  if not (lo and hi and lo > 0 and hi > 0) then
    local z = FLT.ZONE_LEVELS and FLT.ZONE_LEVELS[id]
    if not z then return end
    lo, hi = z[1], z[2]
  end
  return lo, hi
end
local function rangeText(lo, hi) return lo == hi and tostring(lo) or (lo .. " - " .. hi) end
-- red when you are below it, grey when above, gold inside
local function color(lo, hi)
  local me = UnitLevel and UnitLevel("player") or lo
  if me < lo then return 1, 0.35, 0.3 elseif me > hi then return 0.62, 0.62, 0.62 end
  return 1, 0.82, 0.2
end
local zoneText
local function zoneLevel()
  if not WorldMapFrame then return end
  local id = Q() and Q().Get("mapZoneLevel") and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  local lo, hi
  if id then lo, hi = levels(id) end
  if not lo then if zoneText then zoneText:Hide() end; return end
  if not zoneText then
    local parent = WorldMapFrame.ScrollContainer or WorldMapFrame
    local f = CreateFrame("Frame", nil, parent); f:SetSize(1, 1); f:SetFrameStrata("HIGH"); f:SetFrameLevel(510)
    f:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -10)
    zoneText = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge")
    zoneText:SetPoint("TOPRIGHT"); zoneText:SetShadowOffset(1, -1)
    do local font, size = zoneText:GetFont(); if font then zoneText:SetFont(font, size or 15, "OUTLINE") end end
  end
  zoneText:SetText(string.format(L["Level %s"], rangeText(lo, hi)))
  zoneText:SetTextColor(color(lo, hi))
  zoneText:Show()
end

-- continent map: the game's hover label ("The Barrens") gets the range behind the name. The label belongs to the map's
-- area label data provider; after it set its text we add ours (zone names in the client's language -> uiMapID, once).
local byName
local function nameIndex()
  byName = {}
  for id in pairs(FLT.ZONE_LEVELS or {}) do
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    if info and info.name then byName[info.name] = id end
  end
end
local function labelHook(label)
  local fs, extra = label.Name, label.ofaRange
  if extra then extra:Hide() end
  if not Q().Get("mapZoneLevel") then return end
  local text = fs and fs.GetText and FLT.Str(fs:GetText())
  if not text or text == "" or not fs:IsShown() then return end
  if not byName then nameIndex() end
  local id = byName[text]
  local lo, hi
  if id then lo, hi = levels(id) end
  if not lo then return end
  -- own smaller font string right of the name (user 01.11.: as large as the name was too large)
  if not extra then
    extra = label:CreateFontString(nil, "OVERLAY")
    local font, size, flags = fs:GetFont()
    extra:SetFont(font, math.floor((size or 20) * 0.8 + 0.5), flags) -- 0.7 was a tick too small (user 01.11.)
    extra:SetShadowOffset(fs:GetShadowOffset()); extra:SetShadowColor(fs:GetShadowColor())
    extra:SetPoint("LEFT", fs, "RIGHT", 6, 1) -- centred on the name (the baseline sat too low)
    label.ofaRange = extra
  end
  extra:SetText("(" .. rangeText(lo, hi) .. ")")
  extra:SetTextColor(color(lo, hi))
  extra:Show()
end
local labelHooked
local function hookLabel()
  if labelHooked then return end
  for dp in pairs(WorldMapFrame.dataProviders or {}) do
    local label = type(dp) == "table" and dp.Label
    if type(label) == "table" and label.Name and label.EvaluateLabels then
      hooksecurefunc(label, "EvaluateLabels", function(self) pcall(labelHook, self) end)
      labelHooked = true
      return
    end
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  if WorldMapFrame and WorldMapFrame.HookScript then
    FLT.OnMapShown(refresh) -- (MapWatch.lua: no hook on the map with the Gamepad UI)
    FLT.OnMapShown(function() hookLabel(); zoneLevel() end)
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", zoneLevel) end
    hookLabel()
    FLT.OnMapHidden(function() if menu then menu:Hide() end end)
  end
  if Q() and Q().On then
    Q().On("mapButton", refresh)
    Q().On("mapZoneLevel", zoneLevel)
  end
end)
