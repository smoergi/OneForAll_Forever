local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local UI = FLT.UI

-- Dungeon maps: the game's own minimap pictures of the rooms, laid out with the
-- map data of Forever Simple World Map by Tarolg (MIT, see THIRD_PARTY_LICENSES.txt;
-- data in Data\DungeonMaps.lua). Shown in Dungeons & Raids ("Map") and, if the
-- player wants, on the world map key (M) inside a dungeon.

-- Texture corners for a right-angle turn (Texture:SetTexCoord with 8 values):
-- upper-left, lower-left, upper-right, lower-right.
local TURNS = {
  [0] = { 0, 0, 0, 1, 1, 0, 1, 1 },
  [1] = { 1, 0, 0, 0, 1, 1, 0, 1 },
  [2] = { 1, 1, 1, 0, 0, 1, 0, 0 },
  [3] = { 0, 1, 1, 1, 0, 0, 1, 0 },
}
local function quarterTurn(angle)
  local quarter = angle / (math.pi / 2)
  local nearest = math.floor(quarter + 0.5)
  if math.abs(quarter - nearest) * 90 > 0.5 then return nil end
  return nearest % 4
end

local MIN_ZOOM, MAX_ZOOM = 1, 6

-- Map widget: f:SetMap(map, dungeon, onBoss) draws a map from FLT.DUNGEON_MAPS;
-- onBoss(index) is called when a boss marker is clicked.
-- compact (6.4.0-beta10, the small dungeon map window): no hint line at the bottom
-- (6.17.0-beta9, user 14.12.2026 "rahmen bitte version 1 also mit leiste beim drueber hovern": compact = no frame at all, the map
-- fills the window and its buttons sit inside it - f.controls, shown by the small window only while the mouse is over it)
function UI.CreateDungeonMap(parent, compact)
  local f = CreateFrame("Frame", nil, parent)
  if not compact then UI.FramedPanel(f) end
  local vp = CreateFrame("Frame", nil, f)
  if compact then vp:SetAllPoints() else vp:SetPoint("TOPLEFT", 8, -8); vp:SetPoint("BOTTOMRIGHT", -8, 30) end
  f.viewport = vp
  if vp.SetClipsChildren then vp:SetClipsChildren(true) end
  vp:EnableMouse(true)
  if vp.EnableMouseWheel then vp:EnableMouseWheel(true) end
  local bg = vp:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.015, 0.015, 0.02, 1)
  -- 6.17.0-beta20 (user 15.12.2026 "einen transparenz schieber in den optionen des fensters um NUR den schwarzen bereich transparenter
  -- zu machen"): the small window's black area keeps its own opacity (OneForAllDB.miniDungeonMap.bgAlpha, 0 - 100; default 50, user
  -- 15.12.2026 16:46 "bitte den wert standardmaessig auf 50% stellen")
  local function bgAlpha()
    local c = compact and type(OneForAllDB) == "table" and OneForAllDB.miniDungeonMap
    local a = c and tonumber(c.bgAlpha)
    return a and math.max(0, math.min(100, a)) or 50
  end
  if compact then bg:SetAlpha(bgAlpha() / 100) end
  local canvas = CreateFrame("Frame", nil, vp); canvas:SetAllPoints()
  local pinLayer = CreateFrame("Frame", nil, vp); pinLayer:SetAllPoints(); pinLayer:SetFrameLevel((canvas:GetFrameLevel() or 1) + 5)

  local hint = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", 12, 10)
  hint:SetText(L["Mouse wheel: zoom  ·  drag: move  ·  click a boss to see its loot  ·  map layout: Forever Simple World Map by Tarolg"])
  if compact then hint:Hide() end
  local fit = UI.GoldButton(f, L["Fit"], 54, 20, nil, 11); fit:SetPoint("BOTTOMRIGHT", -10, 6)
  -- switch to the game's world map (user 05.11.: from the dungeon map on M there was no way to it)
  local wm = UI.GoldButton(f, L["World map"], 90, 20, nil, 11); wm:SetPoint("RIGHT", fit, "LEFT", -6, 0)
  wm:SetScript("OnClick", function()
    if UI.IsWindowShown and UI.IsWindowShown() then FLT:ToggleUI() end
    if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame then WorldMapFrame:Show() end
  end)
  -- (6.17.0-beta15: on the pin layer, over the map - on f they sat under the map's own frame and were not seen)
  local note = FLT.NewFS(pinLayer, nil, "OVERLAY", "GameFontHighlightSmall"); note:SetPoint("TOPLEFT", vp, "TOPLEFT", 10, -8)
  note:SetTextColor(0.75, 0.72, 0.66)

  -- your own position (6.4.0-beta7, DungeonLocator.lua): an arrow on the pin layer, a small status line top right
  local me = CreateFrame("Frame", nil, pinLayer); me:SetSize(31, 31); me:SetFrameLevel((pinLayer:GetFrameLevel() or 1) + 20); me:Hide()
  me.glow = me:CreateTexture(nil, "BACKGROUND"); me.glow:SetPoint("CENTER"); me.glow:SetSize(39, 39)
  me.glow:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); me.glow:SetVertexColor(0.2, 0.9, 1, 0.35)
  me.arrow = me:CreateTexture(nil, "ARTWORK"); me.arrow:SetAllPoints(); me.arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
  -- no tooltip on the arrow (user 28.11. 13:43: "den tooltip kannst ganz entfernen")
  -- the map's settings behind a small cog left of "World map" (6.4.0-beta14, user 28.11. 14:05: "ein kleines Zahnrad symbol wo ein
  -- kleines fenster aufploppt mit den zwei einstellungen" - switches in the bar did not fit a small window): "Show own position"
  -- (the same setting as in Quality of Life, only inside the dungeon of this map with known anchors) and "Smaller dungeon map"
  -- (QoL "miniDungeonMap", inside this map's dungeon; switching it moves you between OneForAll's window and the small window)
  local dungeon -- the dungeon of the map shown (SetMap)
  local okPos, okMini, okPath = false, false, false
  local alphaLbl, alphaVal, alphaSL
  local cog = UI.GoldButton(f, "", 24, 20, "Interface\\Buttons\\UI-OptionsButton", 11); cog.iconGap = 0
  if cog.icon then cog.icon:SetSize(14, 14); cog.icon:ClearAllPoints(); cog.icon:SetPoint("CENTER") end
  cog:SetPoint("RIGHT", wm, "LEFT", -6, 0); cog:Hide()
  cog:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Settings"], 1, 0.82, 0.2); GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local pop, posCB, miniCB, pathCB
  local function pathOn() local Q = FLT.QoL; return not (Q and Q.Get) or Q.Get("dungeonPath") and true or false end
  local function refreshPop()
    if not pop then return end
    local Q, DL = FLT.QoL, FLT.DungeonLocator
    posCB:SetChecked(DL and DL.On and DL.On() and true or false)
    miniCB:SetChecked(Q and Q.Get and Q.Get("miniDungeonMap") and true or false)
    pathCB:SetChecked(pathOn())
    local y, w = -36, 0
    for _, cb in ipairs({ pathCB, posCB, miniCB }) do
      local on = (cb == posCB and okPos) or (cb == miniCB and okMini) or (cb == pathCB and okPath)
      cb:SetShown(on); cb.label:SetShown(on)
      if on then
        cb:ClearAllPoints(); cb:SetPoint("TOPLEFT", 10, y); y = y - 26
        w = math.max(w, (cb:GetWidth() or 22) + 8 + (cb.label:GetStringWidth() or 0))
      end
    end
    if alphaSL then
      alphaLbl:ClearAllPoints(); alphaLbl:SetPoint("TOPLEFT", 14, y - 4)
      alphaSL:ClearAllPoints(); alphaSL:SetPoint("TOPLEFT", 12, y - 20)
      alphaVal:ClearAllPoints(); alphaVal:SetPoint("LEFT", alphaSL, "RIGHT", 8, 0)
      alphaSL:SetValue(bgAlpha()); alphaVal:SetText(("%d%%"):format(bgAlpha()))
      y = y - 46
      w = math.max(w, 130 + 8 + 40, (alphaLbl:GetStringWidth() or 0) + 20)
    end
    pop:SetSize(math.max(170, w + 26), -y + 8)
  end
  local function buildPop()
    pop = CreateFrame("Frame", nil, UIParent); pop._ofaNoBG = true; UI.FramedPanel(pop)
    for _, t in ipairs(UI.OrnateFrame(pop, pop, 12, 3, "OVERLAY", 4) or {}) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
    pop:SetFrameStrata("DIALOG"); pop:SetToplevel(true); pop:EnableMouse(true); pop:SetClampedToScreen(true); pop:Hide()
    local head = FLT.NewFS(pop, nil, "OVERLAY", "GameFontNormal"); head:SetPoint("TOPLEFT", 12, -10); head:SetText(L["Settings"])
    local x = UI.CloseButton(pop, function() pop:Hide() end); x:SetPoint("TOPRIGHT", -6, -6)
    local function row(text, onClick)
      local cb = FLT.SkinBlizz(CreateFrame("CheckButton", nil, pop, "UICheckButtonTemplate")); cb:SetSize(20, 20)
      cb.label = FLT.NewFS(pop, nil, "OVERLAY", "GameFontHighlightSmall"); cb.label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
      cb.label:SetText(text); cb:SetScript("OnClick", onClick)
      return cb
    end
    -- the way through the dungeon (6.6.0-beta5): QoL "dungeonPath"
    pathCB = row(L["Show path (beta)"], function(self)
      local Q = FLT.QoL
      if Q and Q.Set then Q.Set("dungeonPath", self:GetChecked() and true or false) end
      if f.Refresh then f.Refresh() end
    end)
    pathCB:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Show path (beta)"], 1, 0.82, 0.2)
      GameTooltip:AddLine(L["The usual way through the dungeon: gold the main way, thinner the side ways."], 1, 1, 1, true)
      if route and route.approx then GameTooltip:AddLine(L["This dungeon's path is approximate."], 1, 0.6, 0.3, true) end
      GameTooltip:AddLine(L["Paths: Forever Dungeon Routes by Checkov23"], 0.6, 0.6, 0.6, true)
      GameTooltip:Show()
    end)
    pathCB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    posCB = row(L["Show own position"], function(self)
      local Q = FLT.QoL
      if Q and Q.Set then Q.Set("dungeonPos", self:GetChecked() and true or false) end
      if f.Locate then f.Locate() end
    end)
    -- (6.17.0-beta2: back, from bearings - the tooltip says to stand still and look around)
    posCB:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Show own position"], 1, 0.82, 0.2)
      GameTooltip:AddLine(L["Stand still for a moment: the position is found from where the game's navigation marker of several flight masters appears on your screen. Turning the camera or walking starts the search again."], 1, 1, 1, true)
      GameTooltip:Show()
    end)
    posCB:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if compact then -- the black area's opacity (small window only)
      alphaLbl = FLT.NewFS(pop, nil, "OVERLAY", "GameFontHighlightSmall"); alphaLbl:SetText(L["Background opacity"])
      alphaVal = FLT.NewFS(pop, nil, "OVERLAY", "GameFontHighlightSmall")
      alphaSL = UI.Slider(pop, 130, 0, 100, 5, function(v)
        if type(OneForAllDB) == "table" then
          OneForAllDB.miniDungeonMap = OneForAllDB.miniDungeonMap or {}
          OneForAllDB.miniDungeonMap.bgAlpha = v
        end
        bg:SetAlpha(v / 100); alphaVal:SetText(("%d%%"):format(v))
      end)
    end
    miniCB = row(L["Smaller dungeon map"], function(self)
      local Q, on, d = FLT.QoL, self:GetChecked() and true or false, dungeon
      if Q and Q.Set then Q.Set("miniDungeonMap", on) end
      if not d then return end
      if on and not compact then
        pop:Hide()
        if UI.IsWindowShown and UI.IsWindowShown() then FLT:ToggleUI() end
        if FLT.ShowMiniDungeonMap then FLT.ShowMiniDungeonMap(d) end
      elseif not on and compact then
        pop:Hide()
        if FLT.HideMiniDungeonMap then FLT.HideMiniDungeonMap() end
        if FLT.ToggleDungeonMap then FLT.ToggleDungeonMap() end
      end
    end)
  end
  cog:SetScript("OnClick", function()
    if not pop then buildPop() end
    if pop:IsShown() then pop:Hide(); return end
    refreshPop()
    pop:ClearAllPoints(); pop:SetPoint("BOTTOMRIGHT", cog, "TOPRIGHT", 0, 4); pop:Show()
  end)
  f:HookScript("OnHide", function() if pop then pop:Hide() end end)
  -- the hint line ends before the cog (cut off in a narrow window)
  if hint.SetWordWrap then hint:SetWordWrap(false) end
  hint:SetJustifyH("LEFT")
  local function placeSwitches()
    local any = okPos or okMini or okPath or compact
    cog:SetShown(any)
    hint:SetPoint("RIGHT", cog:IsShown() and cog or wm, "LEFT", -12, 0)
    if pop then if any then refreshPop() else pop:Hide() end end
  end
  local posNote = FLT.NewFS(pinLayer, nil, "OVERLAY", "GameFontHighlightSmall"); posNote:SetPoint("TOPRIGHT", vp, "TOPRIGHT", -10, -8)
  local mine = false -- this map started the locator
  local floorBand -- the height band shown bright (nil = all rooms as usual)
  local groundShade -- the outdoor ground's brightness of the map shown (set floors darken it further)

  local tex, pins = {}, {}
  local items = {} -- { texture, u, v, width, height, turn } for everything drawn on the canvas
  local mask
  local map, data, onBoss
  local route -- FLT.DUNGEON_ROUTES[our dungeon] of the map shown (nil = none known)
  local lines, nLines, lineStyle = {}, 0, nil
  local zoom, ox, oy = 1, 0, 0
  local pinScale = 1
  local TILE = 1600 / 3 -- size of an outdoor minimap square in yards

  local function baseK()
    local b = map.bounds
    local w, h = vp:GetWidth() or 1, vp:GetHeight() or 1
    if w < 10 or h < 10 then return 1 end
    return math.min(w / (b[3] - b[1]), h / (b[4] - b[2])) * 0.94
  end
  -- screen offset (from the viewport centre) of canvas point u, v
  local function toScreen(u, v, k)
    local b = map.bounds
    local cu, cv = (b[1] + b[3]) / 2, (b[2] + b[4]) / 2
    return (u - cu) * k + ox, -(v - cv) * k + oy
  end

  local function layout()
    if not map then return end
    local k = baseK() * zoom
    local w, h = vp:GetWidth() or 0, vp:GetHeight() or 0
    for _, it in ipairs(items) do
      local x = it[1]
      if it[6] and it[6] % 2 == 1 then x:SetSize(it[5] * k + 0.5, it[4] * k + 0.5) else x:SetSize(it[4] * k + 0.5, it[5] * k + 0.5) end
      local sx, sy = toScreen(it[2], it[3], k)
      x:ClearAllPoints(); x:SetPoint("CENTER", vp, "TOPLEFT", w / 2 + sx, -h / 2 + sy)
    end
    -- pins grow and shrink with the window and the zoom (6.4.0-beta11, user 28.11.: on the small map the boss pictures covered
    -- everything): full size from a 600 px viewport, at least 45 %; names only while the pins are large enough (tooltip has them)
    local ps = math.max(0.45, math.min(1, math.min(w, h) / 600 * math.sqrt(zoom)))
    pinScale = ps
    f.PlacePath(k, w, h, ps)
    for _, p in ipairs(pins) do
      if p:IsShown() then
        local sx, sy = toScreen(p.u, p.v, k)
        p:SetScale(ps); p.label:SetShown(ps >= 0.7)
        p:ClearAllPoints(); p:SetPoint("CENTER", vp, "TOPLEFT", (w / 2 + sx) / ps, (-h / 2 + sy) / ps)
      end
    end
    f.PlaceMe()
  end
  -- the way through the dungeon (6.6.0-beta5, user 30.11.: "laufwege im dungeon ... mit Schalter 'show path' - standardmaessig an"; Data/
  -- DungeonRoutes.lua from Forever Dungeon Routes by Checkov23): one line per stretch, gold for the main way (with a dark edge so it
  -- reads on bright rooms), thinner and paler for side ways. Lines are reused; colour and thickness only change with the pin size.
  local function line(i)
    local l = lines[i]
    if not l then l = canvas:CreateLine(nil, "OVERLAY"); l:SetColorTexture(1, 1, 1, 1); lines[i] = l end
    return l
  end
  function f.PlacePath(k, w, h, ps)
    local n = 0
    if route and pathOn() and canvas.CreateLine then
      local style = math.floor(ps * 20 + 0.5)
      local restyle = style ~= lineStyle
      lineStyle = style
      for pass = 1, 2 do -- 1: dark edge under the main way, 2: the coloured lines
        for _, p in ipairs(route) do
          local main = p[1] == 1
          if pass == 2 or main then
            local px, py
            for i = 2, #p - 1, 2 do
              local sx, sy = toScreen(p[i], p[i + 1], k)
              local x, y = w / 2 + sx, -h / 2 + sy
              if px then
                n = n + 1
                local l = line(n)
                if restyle or l._ofaKind ~= pass * 2 + (main and 1 or 0) then
                  l._ofaKind = pass * 2 + (main and 1 or 0)
                  l:SetDrawLayer("OVERLAY", pass == 1 and 1 or (main and 3 or 2))
                  if pass == 1 then l:SetVertexColor(0, 0, 0, 0.55); l:SetThickness(math.max(3, 5 * ps))
                  elseif main then l:SetVertexColor(1, 0.8, 0.25, 0.95); l:SetThickness(math.max(1.5, 3 * ps))
                  else l:SetVertexColor(0.95, 0.88, 0.68, 0.6); l:SetThickness(math.max(1, 2 * ps)) end
                end
                l:SetStartPoint("TOPLEFT", vp, px, py); l:SetEndPoint("TOPLEFT", vp, x, y); l:Show()
              end
              px, py = x, y
            end
          end
        end
      end
    end
    for i = n + 1, nLines do lines[i]:Hide() end
    nLines = n
  end
  -- only the arrow (every new position; the rooms and pins stay where they are - keeps a long-open map cheap)
  function f.PlaceMe()
    if not (me.u and map) then return end
    local k = baseK() * zoom
    local w, h = vp:GetWidth() or 0, vp:GetHeight() or 0
    local sx, sy = toScreen(me.su or me.u, me.sv or me.v, k)
    -- (6.17.0-beta7, user 14.12.2026 "man koennte den pfeil groesser machen": bigger, and it shrinks less than the pins)
    local ps = math.max(0.8, pinScale or 1)
    me:SetScale(ps); me:ClearAllPoints(); me:SetPoint("CENTER", vp, "TOPLEFT", (w / 2 + sx) / ps, (-h / 2 + sy) / ps)
  end

  local nTex = 0
  local function nextTexture(image, layer, sub)
    nTex = nTex + 1
    local x = tex[nTex]
    if not x then x = canvas:CreateTexture(nil, layer); tex[nTex] = x end
    if x.RemoveMaskTexture and mask and x._ofaMasked then x:RemoveMaskTexture(mask); x._ofaMasked = nil end
    if type(image) == "string" then x:SetTexture(UI.ASSET_ROOT .. "Maps\\" .. image) else x:SetTexture(image) end
    x:SetDrawLayer(layer, sub or 0); x:SetVertexColor(1, 1, 1, 1)
    if x.SetRotation then x:SetRotation(0) end
    x:SetTexCoord(0, 1, 0, 1)
    x:Show()
    return x
  end
  local function useMask(x)
    if mask and x.AddMaskTexture then x:AddMaskTexture(mask); x._ofaMasked = true end
  end

  local function pin(i)
    local p = pins[i]; if p then return p end
    p = CreateFrame("Button", nil, pinLayer); p:SetSize(26, 26)
    local disc = p:CreateTexture(nil, "BACKGROUND"); disc:SetPoint("TOPLEFT", 3, -3); disc:SetPoint("BOTTOMRIGHT", -3, 3)
    disc:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"); disc:SetVertexColor(0.06, 0.05, 0.04, 0.92)
    local ring = p:CreateTexture(nil, "BORDER"); ring:SetAllPoints(); FLT.SetTex(ring, UI.ASSET_ROOT .. "ring_gold")
    p.disc, p.ring = disc, ring
    p.icon = p:CreateTexture(nil, "ARTWORK"); p.icon:SetSize(14, 14); p.icon:SetPoint("CENTER")
    p.num = FLT.NewFS(p, nil, "OVERLAY", "GameFontNormalSmall"); p.num:SetPoint("CENTER", 0, 0)
    -- boss portrait in the gold boss ring (same as Bosses & Loot), shown instead of the disc
    p.boss = UI.CreateBossFrame and UI.CreateBossFrame(p, 34, false, true)
    if p.boss then p.boss:SetPoint("CENTER"); p.boss:Hide() end
    -- a boss killed in your current run (dungeon tracker, 6.2.14): red X like on the tracker (user 23.11.)
    p.dead = p:CreateTexture(nil, "OVERLAY", nil, 3); p.dead:SetSize(24, 24); p.dead:SetPoint("CENTER")
    p.dead:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady"); p.dead:Hide()
    p.label = FLT.NewFS(p, nil, "OVERLAY", "GameFontHighlightSmall"); p.label:SetPoint("TOP", p, "BOTTOM", 0, -3)
    p.label:SetShadowColor(0, 0, 0, 1); p.label:SetShadowOffset(1, -1)
    local hl = p:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetBlendMode("ADD")
    FLT.SetTex(hl, UI.ASSET_ROOT .. "ring_plain"); hl:SetVertexColor(FLT.SkinC(1, 0.85, 0.45, 0.8)) -- matches the plain boss ring
    p:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(self.title, 1, 0.82, 0)
      if self.killed then GameTooltip:AddLine(string.format(L["Killed after %s"], FLT.RunTracker.Clock(self.killed)), 0.45, 1, 0.5) end
      if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
      GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() GameTooltip:Hide() end)
    pins[i] = p
    return p
  end

  -- the own position: runs while this map of the dungeon you are in is shown (option "dungeonPos")
  -- the floor you are on (6.4.0-beta9, room heights from Forever Simple World Map with Tarolg's OK): of the rooms under your
  -- position the one whose height range is nearest to your height decides the band; rooms in that band stay bright and on
  -- top, the others are dimmed. Rooms without heights (outdoor parts) stay as they are. Nothing changes while the band stays.
  -- a dungeon with set floors (Data/DungeonMapExtras.lua DUNGEON_FLOORS, 6.6.0-beta16, user 30.11.: "ebenen funktionieren in dalaran nicht.
  -- das schaltet nicht um"): the floor holding your height; a room is on the floor holding its lowest height; the other floors' rooms go,
  -- the floor named "under" shows faintly, the outdoor ground darkens by "ground" (City of Dalaran: its rooms' heights overlap, and the
  -- sewers' rooms do not lie under every corridor, so the nearest room could not tell the floor)
  local function floorAt(fls, z)
    for _, fl in ipairs(fls) do if (not fl.from or z >= fl.from) and (not fl.to or z < fl.to) then return fl end end
  end
  local function showSetFloor(fls, z, shade)
    local fl = z and floorAt(fls, z) or nil
    local key = fl and fl.name or nil
    if key == floorBand then return end
    floorBand = key
    for _, it in ipairs(items) do
      local x = it[1]
      if it.minZ then
        local on = it.maxZ - it.minZ <= 300 and floorAt(fls, it.minZ) or nil
        if not fl then x:SetVertexColor(1, 1, 1, 1); x:SetDrawLayer("ARTWORK", it.sub)
        elseif on == fl then x:SetVertexColor(1, 1, 1, 1); x:SetDrawLayer("ARTWORK", 7)
        elseif on and fl.under and on.name == fl.under then x:SetVertexColor(1, 1, 1, 0.25); x:SetDrawLayer("ARTWORK", math.min(it.sub, 6))
        else x:SetVertexColor(1, 1, 1, 0) end
      elseif it.ground then
        local g = (fl and fl.ground or 1) * shade
        x:SetVertexColor(g, g, g, 1)
      end
    end
  end
  function f.ShowFloor(u, v, z)
    local fls = map and FLT.DUNGEON_FLOORS and FLT.DUNGEON_FLOORS[map.map]
    if fls then return showSetFloor(fls, z, groundShade or 1) end
    local best, bestD
    if u and z then
      for _, it in ipairs(items) do
        if it.minZ then
          local hw, hh = it[4] / 2, it[5] / 2
          if it[6] % 2 == 1 then hw, hh = hh, hw end
          if math.abs(u - it[2]) <= hw and math.abs(v - it[3]) <= hh then
            local d = z < it.minZ and it.minZ - z or (z > it.maxZ and z - it.maxZ or 0)
            if not bestD or d < bestD then best, bestD = it, d end
          end
        end
      end
    end
    local lo, hi
    if best then lo, hi = best.minZ - 2, best.maxZ + 2 elseif z then lo, hi = z - 6, z + 6 end
    local key = lo and (math.floor(lo) .. ":" .. math.floor(hi)) or nil
    if key == floorBand then return end
    floorBand = key
    for _, it in ipairs(items) do
      if it.minZ then
        local x = it[1]
        if not lo or (it.maxZ >= lo and it.minZ <= hi) then
          x:SetVertexColor(1, 1, 1, 1); x:SetDrawLayer("ARTWORK", lo and 7 or it.sub)
        else
          x:SetVertexColor(0.32, 0.32, 0.34, 0.55); x:SetDrawLayer("ARTWORK", math.min(it.sub, 6))
        end
      end
    end
  end

  -- the arrow's direction (6.4.0-beta8, user 28.11.: "der pfeil schaut nicht in die richtige richtung"): the game's facing when
  -- it gives one inside the dungeon (FLT.DungeonLocator.Facing), else the way you walked - measured over at least 5 yards,
  -- not between two positions in a row (their few yards of noise turned the arrow at random)
  -- the rooms for DL.Snap (6.17.0-beta6): built once per map from the room pictures
  local rooms
  function me.Glide()
    local t = math.min(1, (GetTime() - me.g0) / 0.3)
    me.su, me.sv = me.fu + (me.u - me.fu) * t, me.fv + (me.v - me.fv) * t
    f.PlaceMe()
    if t >= 1 then me:SetScript("OnUpdate", nil) end
  end
  local function onFix(u, v, z, rms)
    local DL0 = FLT.DungeonLocator
    if not rooms then
      rooms = {}
      for _, it in ipairs(items) do
        if it.room then
          local hw, hh = it[4] / 2, it[5] / 2
          if it[6] % 2 == 1 then hw, hh = hh, hw end
          rooms[#rooms + 1] = { it[2], it[3], hw, hh }
        end
      end
    end
    if DL0 and DL0.Snap and #rooms > 0 then u, v = DL0.Snap(rooms, u, v, 30) end
    me.u, me.v, me.rms = u, v, rms
    me.z = me.z and (me.z * 0.6 + z * 0.4) or z -- the height is less sure than the place: smoothed
    f.ShowFloor(u, v, me.z)
    local DL = FLT.DungeonLocator
    -- the game's facing where it gives one, else the view direction from the screen (6.4.0-beta16), else the way you walk
    local facing = DL and DL.Facing and DL.Facing()
    if not facing and DL and DL.View then facing = DL.View() end
    if not facing then
      if not me.tu then me.tu, me.tv = u, v
      elseif (u - me.tu) ^ 2 + (v - me.tv) ^ 2 >= 25 then
        facing = math.atan2(-(u - me.tu), -(v - me.tv)) -- 0 = north, turning left (like the minimap arrow)
        me.tu, me.tv = u, v
      end
    end
    if facing then me.arrow:SetRotation(facing); me.facing = facing end
    me:Show(); me:SetAlpha(1); posNote:SetText("")
    me.at = GetTime()
    -- the arrow glides to the new place (6.17.0-beta7, user: "pfeil folgt zwar nicht fluessig"); OnUpdate only while it glides
    if not me.su then
      me.su, me.sv = u, v
      f.PlaceMe()
    else
      me.fu, me.fv, me.g0 = me.su, me.sv, me.at
      me:SetScript("OnUpdate", me.Glide)
    end
    f.WatchPos()
  end
  -- once a second while the locator runs for this map: an old position (no new one for 3 s) shows dimmer with the "finding" note,
  -- and a camera that looks down too steeply gets its own note (6.17.0-beta14: then no flight master can be on the screen)
  function f.WatchPos()
    if me.watch or not (C_Timer and C_Timer.NewTicker) then return end
    me.watch = C_Timer.NewTicker(1, function()
      local DL = FLT.DungeonLocator
      if not (mine and f:IsVisible() and DL and DL.IsRunning()) then if me.watch then me.watch:Cancel(); me.watch = nil end return end
      -- 6.17.0-beta24 (user 15.12.2026: standing still the note came back after 5 s): while nothing moves the locator does not solve
      -- again but keeps its place confirmed (DL.FixAge) - that counts as fresh too
      local age = DL.FixAge and DL.FixAge()
      -- (beta6: in combat the locator rests - the last place stays, dimmed, without a note)
      if DL.Paused and DL.Paused() then if me:IsShown() then me:SetAlpha(0.45) end posNote:SetText(""); return end
      local old = not me.at or (GetTime() - me.at > 3 and not (age and age <= 3))
      if me:IsShown() then me:SetAlpha(old and 0.45 or 1) end
      posNote:SetText((DL.Steep and DL.Steep() and L["Tilt the camera a little flatter to find your position."])
        or (old and L["Finding your position ..."]) or "")
    end)
  end
  function f.Locate()
    local DL = FLT.DungeonLocator
    local here = DL and map and DL.Available() and DL.InstanceMap() == map.map and FLT.DUNGEON_ANCHORS and FLT.DUNGEON_ANCHORS.maps[map.map]
    okPos = here and true or false
    local cur = FLT.FindCurrentDungeon and FLT.FindCurrentDungeon()
    okMini = cur and dungeon and cur.name == dungeon.name and true or false
    placeSwitches()
    local want = here and f:IsVisible() and DL.On()
    if want then
      local b = map.bounds
      if DL.Start(map.map, onFix, (b[1] + b[3]) / 2, (b[2] + b[4]) / 2) then
        mine = true
        if not me:IsShown() then posNote:SetText(L["Finding your position ..."]) end
        f.WatchPos()
        return
      end
    end
    if mine and DL then DL.Stop() end
    mine = false
    me:Hide(); me:SetScript("OnUpdate", nil); me.u, me.v, me.tu, me.tv, me.z, me.su, me.sv = nil, nil, nil, nil, nil, nil, nil; posNote:SetText("")
    f.ShowFloor(nil)
  end
  f:HookScript("OnShow", function() f.Locate() end)
  f:HookScript("OnHide", function()
    if mine and FLT.DungeonLocator then FLT.DungeonLocator.Stop() end
    mine = false; me:Hide(); me:SetScript("OnUpdate", nil); me.u, me.v, me.z, me.su, me.sv = nil, nil, nil, nil, nil
    f.ShowFloor(nil)
  end)

  -- m = FLT.DUNGEON_MAPS[name] (what to show of which map), d = our dungeon
  function f:SetMap(m, d, bossCallback)
    map, dungeon, onBoss = m, d, bossCallback
    rooms = nil
    data = FLT.DUNGEON_MAP_DATA and FLT.DUNGEON_MAP_DATA[m.map] or {}
    -- (6.16.0-beta9: the raid maps are the game's own minimap, not Tarolg's layout - the hint says so)
    hint:SetText(data.own and L["Mouse wheel: zoom  ·  drag: move  ·  click a boss to see its loot  ·  map: the game's minimap"]
      or L["Mouse wheel: zoom  ·  drag: move  ·  click a boss to see its loot  ·  map layout: Forever Simple World Map by Tarolg"])
    zoom, ox, oy = 1, 0, 0
    for _, x in ipairs(tex) do x:Hide() end
    nTex, items = 0, {}
    local part = m.part
    local function inPart(u, v) return not part or (u >= part[1] and u <= part[3] and v >= part[2] and v <= part[4]) end
    -- the outdoor ground and extra pictures are seen through the map's soft-edged mask
    if data.mask then
      mask = mask or (canvas.CreateMaskTexture and canvas:CreateMaskTexture())
      if mask then
        mask:SetTexture(UI.ASSET_ROOT .. "Maps\\" .. m.map .. "_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        local r = data.mask
        items[#items + 1] = { mask, (r[1] + r[3]) / 2, (r[2] + r[4]) / 2, r[3] - r[1], r[4] - r[2] }
      end
    end
    local shade = (#(data.tiles or {}) > 0 and not data.ground) and 0.6 or 1
    groundShade = shade
    if data.mask and mask then
      for cell, fid in pairs(data.terrain or {}) do
        local row, col = math.floor(cell / 64), cell % 64
        local x = nextTexture(fid, "BACKGROUND", 0); x:SetVertexColor(shade, shade, shade, 1); useMask(x)
        items[#items + 1] = { x, (col + 0.5) * TILE, (row + 0.5) * TILE, TILE, TILE, ground = true }
      end
      for _, a in ipairs(data.art or {}) do
        local x = nextTexture(a[1], "BACKGROUND", 1); useMask(x)
        items[#items + 1] = { x, (a[2] + a[4]) / 2, (a[3] + a[5]) / 2, a[4] - a[2], a[5] - a[3] }
      end
    end
    -- a mask over the room pictures too (Data/DungeonMapExtras.lua roomMask, 6.6.0-beta8: Razorfen Kraul's flat ground)
    local rm = m.roomMask
    if rm and not data.mask then
      mask = mask or (canvas.CreateMaskTexture and canvas:CreateMaskTexture())
      if mask then
        mask:SetTexture(UI.ASSET_ROOT .. "Maps\\" .. rm[1], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        items[#items + 1] = { mask, (rm[2] + rm[4]) / 2, (rm[3] + rm[5]) / 2, rm[4] - rm[2], rm[5] - rm[3] }
      end
    end
    for _, t in ipairs(data.tiles or {}) do
      if inPart(t[2], t[3]) then
        local x = nextTexture(t[1], "ARTWORK", t[7] or 0)
        if rm and not data.mask then useMask(x) end
        local turn = quarterTurn(t[6])
        if turn then
          local c = TURNS[turn]
          x:SetTexCoord(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
        elseif x.SetRotation then
          x:SetRotation(t[6])
        end
        local it = { x, t[2], t[3], t[4], t[5], turn or 0 }
        it.sub, it.minZ, it.maxZ = t[7] or 0, t[8], t[9] -- room heights (6.4.0-beta9) for the floor you are on
        it.room = true
        items[#items + 1] = it
      end
    end
    floorBand = nil
    route = d and FLT.DUNGEON_ROUTES and FLT.DUNGEON_ROUTES[d.name] or nil
    okPath = route and true or false
    for _, p in ipairs(pins) do p:Hide() end
    local n = 0
    -- our boss list decides the numbers (same order as Bosses & Loot)
    local order = {}
    for i, b in ipairs((d and d.bosses) or {}) do order[b.name or tostring(b)] = i end
    for i, b in ipairs(m.bosses or {}) do
      n = n + 1
      local p = pin(n); p:Show()
      local idx = order[b[1]] or i
      p.u, p.v, p.title = b[2], b[3], b[1]
      p.tip = L["Click: show its loot in Bosses & Loot."]
      p.icon:Hide(); p.label:SetText(b[1])
      local boss = d and d.bosses and d.bosses[idx]
      p.bossRec = boss
      if p.boss and boss and UI.setBossPortrait then
        UI.setBossPortrait(p.boss.portrait, d, boss)
        p.boss:Show(); p.disc:Hide(); p.ring:Hide(); p.num:Hide(); p:SetSize(34, 34)
      else
        if p.boss then p.boss:Hide() end
        p.disc:Show(); p.ring:Show(); p.num:Show(); p.num:SetText(tostring(idx)); p:SetSize(26, 26)
      end
      p:SetScript("OnClick", function() if onBoss then onBoss(idx) end end)
    end
    if m.entrance then
      n = n + 1
      local p = pin(n); p:Show()
      p.u, p.v, p.title, p.tip, p.bossRec = m.entrance[1], m.entrance[2], L["Entrance"], nil, nil
      -- the dungeon / raid swirl of the world map (same as Map Landmarks, user 16.10.)
      p.num:Hide(); p.label:SetText(""); p.icon:Show(); p.icon:ClearAllPoints(); p.icon:SetAllPoints(p)
      p.icon:SetDesaturated(false); p.icon:SetVertexColor(1, 1, 1) -- (the pin may have been a grey quest giver before)
      if not (p.icon.SetAtlas and pcall(p.icon.SetAtlas, p.icon, (d and d.raid) and "raid" or "dungeon")) then
        p.icon:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up"); p.icon:SetTexCoord(0, 1, 0, 1)
      end
      if p.boss then p.boss:Hide() end
      p.disc:Hide(); p.ring:Hide(); p:SetSize(42, 42)
      p:SetScript("OnClick", nil)
    end
    -- numbered marks (Data/DungeonMapExtras.lua, 6.2.13-beta13, user 20.11.: the Sunken Temple statues 1-6 "ohne symbol"):
    -- the number on the dark disc, no ring and no icon
    local mk = m.marks
    for _, e in ipairs(mk or {}) do
      n = n + 1
      local p = pin(n); p:Show()
      p.u, p.v, p.bossRec = e[2], e[3], nil
      p.title = mk.title and string.format(L[mk.title], e[1]) or e[1]
      p.tip = mk.tip and L[mk.tip] or nil
      p.icon:Hide(); p.label:SetText(""); if p.boss then p.boss:Hide() end
      p.ring:Hide(); p.disc:Show(); p.num:Show(); p.num:SetText(e[1]); p:SetSize(20, 20)
      p:SetScript("OnClick", nil)
    end
    -- rare mobs and quest givers inside the dungeon (6.6.0-beta2, user 30.11.: "toll wäre auch wenn raremobs und questgeber innerhalb
    -- eines dungeon auch auf der map angezeigt werden würden"; Data/DungeonMapNPCs.lua): a quest giver only with a quest of ours that
    -- you can do (side, class, race; not one missing in Forever) - "!" one to take, "?" one to hand in, grey "!" all done
    local H = UI.DungeonHelpers
    local byID = {}
    for _, q in ipairs((d and d.quests) or {}) do if q.id then byID[q.id] = q end end
    for _, e in ipairs((d and FLT.DUNGEON_MAP_NPCS and FLT.DUNGEON_MAP_NPCS[d.name]) or {}) do
      local kind, lines, take, hand, any = e[3], {}, false, false, false
      if kind ~= "r" then
        local seen = {}
        for part = 7, 8 do
          for _, id in ipairs(e[part] or {}) do
            local q = byID[id]
            if q and not seen[id] and not q.notInForever and (not H or not H.dungeonQuestEligible or H.dungeonQuestEligible(q)) then
              seen[id] = true; any = true
              local st = H and H.getDungeonQuestStatus and H.getDungeonQuestStatus(d, q)
              if part == 7 and st == "available" then take = true end
              if part == 8 and (st == "ready" or st == "inlog") then hand = true end
              local lbl = st and H.QUEST_STATUS_LABELS and H.QUEST_STATUS_LABELS[st]
              lines[#lines + 1] = (FLT.Name and FLT.Name(q.name) or q.name) .. (lbl and ("  |cff9a9a9a(" .. L[lbl] .. ")|r") or "")
            end
          end
        end
      end
      if kind == "r" or any then
        n = n + 1
        local p = pin(n); p:Show()
        p.u, p.v, p.bossRec, p.killed = e[4], e[5], nil, nil
        local nm = FLT.Name and FLT.Name(e[2]) or e[2]
        p.title = nm
        if kind == "r" then
          p.tip = L["Rare"] .. (e[6] and e[6] ~= 0 and (" · " .. string.format(L["Level %s"], tostring(e[6]))) or "")
        else
          p.tip = (kind == "o" and "" or (L["Quest giver"] .. "\n")) .. table.concat(lines, "\n")
        end
        p.icon:Show(); p.icon:ClearAllPoints(); p.icon:SetAllPoints(p); p.icon:SetTexCoord(0, 1, 0, 1); p.icon:SetDesaturated(false)
        p.icon:SetVertexColor(1, 1, 1)
        local atlas = kind == "r" and "VignetteKill" or (hand and not take and "QuestTurnin" or "QuestNormal")
        local ok, set = false, false
        if p.icon.SetAtlas then ok, set = pcall(p.icon.SetAtlas, p.icon, atlas) end
        if not ok or set == false then
          p.icon:SetTexture(kind == "r" and "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" or "Interface\\GossipFrame\\AvailableQuestIcon")
        end
        if kind ~= "r" and not take and not hand then p.icon:SetDesaturated(true); p.icon:SetVertexColor(0.75, 0.75, 0.75) end
        p.num:Hide(); p.label:SetText(""); if p.boss then p.boss:Hide() end
        p.disc:Hide(); p.ring:Hide(); p.dead:Hide(); p:SetSize(kind == "r" and 20 or 18, kind == "r" and 20 or 18)
        p:SetScript("OnClick", nil)
      end
    end
    note:SetText(#(m.bosses or {}) == 0 and L["Boss positions are not known yet for this dungeon."] or "")
    f.MarkKills()
    me:Hide(); me:SetScript("OnUpdate", nil); me.u, me.v, me.su, me.sv = nil, nil, nil, nil
    f.Locate()
    layout()
  end
  -- the bosses dead in your current run of this dungeon (its open run in the dungeon tracker; gone after a reset)
  function f.MarkKills()
    local RT = FLT.RunTracker
    local c = RT and RT.Current and RT.Current()
    if c and not (dungeon and c.key == dungeon.key) then c = nil end
    for _, p in ipairs(pins) do
      local k = c and p.bossRec and RT.Killed(c, p.bossRec) or nil
      p.killed = k
      p.dead:SetShown(k and p:IsShown() and true or false)
      if p.boss then p.boss.portrait:SetDesaturated(k and true or false) end
    end
  end
  f.Refresh = function() f.MarkKills(); layout() end
  if FLT.RunTracker then
    local RT = FLT.RunTracker
    RT.mapViews = RT.mapViews or setmetatable({}, { __mode = "k" })
    RT.mapViews[f] = true
  end

  vp:SetScript("OnSizeChanged", layout)
  vp:SetScript("OnMouseWheel", function(self, delta)
    if not map then return end
    local old = zoom
    zoom = math.max(MIN_ZOOM, math.min(MAX_ZOOM, zoom * (delta > 0 and 1.25 or 0.8)))
    -- keep the point under the cursor where it is
    local cx, cy = GetCursorPosition()
    local s = self:GetEffectiveScale()
    local left, top = self:GetLeft(), self:GetTop()
    if left and top and s and s > 0 then
      local mx = cx / s - left - (self:GetWidth() or 0) / 2
      local my = cy / s - top + (self:GetHeight() or 0) / 2
      ox = mx - (mx - ox) * zoom / old
      oy = my - (my - oy) * zoom / old
    end
    if zoom == MIN_ZOOM then ox, oy = 0, 0 end
    layout()
  end)
  -- dragging: OnUpdate runs only between mouse down and up (one reused table)
  local drag = {}
  local function dragUpdate()
    local cx, cy = GetCursorPosition()
    ox = drag.ox + (cx - drag.x) / drag.s
    oy = drag.oy + (cy - drag.y) / drag.s
    layout()
  end
  local function stopDrag(self) self:SetScript("OnUpdate", nil) end
  vp:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    drag.x, drag.y = GetCursorPosition()
    drag.ox, drag.oy, drag.s = ox, oy, self:GetEffectiveScale()
    self:SetScript("OnUpdate", dragUpdate)
  end)
  vp:SetScript("OnMouseUp", stopDrag)
  vp:SetScript("OnHide", stopDrag)
  fit:SetScript("OnClick", function() zoom, ox, oy = 1, 0, 0; layout() end)
  if compact then
    local holder = CreateFrame("Frame", nil, f); holder:SetAllPoints(); holder:SetFrameLevel((vp:GetFrameLevel() or 1) + 50)
    for _, b in ipairs({ fit, wm, cog }) do b:SetParent(holder); b:SetFrameLevel((holder:GetFrameLevel() or 1) + 1) end
    holder:Hide()
    f.controls = holder
  end
  function f.MenuShown() return pop and pop:IsShown() or false end
  return f
end

-- World map key (M) inside a dungeon ------------------------------------------
-- On by default, can be turned off (Settings > Dungeons | Raids): override bindings on the keys of "Toggle World
-- Map", owned by one button, only while we are in a dungeon that has a map.
-- Bindings cannot change in combat, so a change waits for the combat to end.
-- The button needs a global name for SetOverrideBindingClick.
local keyButton = CreateFrame("Button", "OneForAllDungeonMapKey", UIParent)
keyButton:SetScript("OnClick", function() FLT.SafeCall("DungeonMapKey", function() if FLT.ToggleDungeonMap then FLT.ToggleDungeonMap() end end) end)
local applied = ""

local function currentMapDungeon()
  local d = FLT.FindCurrentDungeon and FLT.FindCurrentDungeon()
  if d and FLT.DUNGEON_MAPS and FLT.DUNGEON_MAPS[d.name] then return d end
end

function FLT.ApplyDungeonMapKey()
  if type(SetOverrideBindingClick) ~= "function" or type(ClearOverrideBindings) ~= "function" or type(GetBindingKey) ~= "function" then return end
  if InCombatLockdown and InCombatLockdown() then keyButton:RegisterEvent("PLAYER_REGEN_ENABLED"); return end
  keyButton:UnregisterEvent("PLAYER_REGEN_ENABLED")
  local on = type(OneForAllDB) == "table" and OneForAllDB.dungeonMapKey ~= false and currentMapDungeon() ~= nil
  local keys = {}
  if on then for _, k in ipairs({ GetBindingKey("TOGGLEWORLDMAP") }) do if type(k) == "string" then keys[#keys + 1] = k end end end
  local sig = table.concat(keys, "\1")
  -- (re)binding fires UPDATE_BINDINGS again: nothing to do when it is unchanged
  if sig == applied then return end
  applied = sig
  ClearOverrideBindings(keyButton)
  for _, k in ipairs(keys) do SetOverrideBindingClick(keyButton, false, k, "OneForAllDungeonMapKey") end
end

-- Small dungeon map (6.4.0-beta10, user 28.11.: "dass wirklich nur die karte beim druecken von M innerhalb eines dungeons
-- aufgeht ... ohne kopfbereich ... skalierbar"; QoL "miniDungeonMap"): its own window with only the map - movable, sizable
-- at the corner (both kept), stays open until closed (also as a widget while you play), closes when you leave the dungeon.
local mini
local function miniCfg()
  if type(OneForAllDB) ~= "table" then return {} end
  OneForAllDB.miniDungeonMap = OneForAllDB.miniDungeonMap or {}
  return OneForAllDB.miniDungeonMap
end
local function buildMini()
  local f = CreateFrame("Frame", "OneForAllMiniDungeonMap", UIParent)
  local c = miniCfg()
  f:SetSize(tonumber(c.w) or 440, tonumber(c.h) or 400)
  f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", tonumber(c.x) or ((UIParent:GetWidth() or 1200) * 0.75), tonumber(c.y) or ((UIParent:GetHeight() or 800) * 0.55))
  f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:EnableMouse(true)
  f:SetMovable(true); f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(240, 200, 1400, 1100) end
  -- (6.17.0-beta9, user 14.12.2026: only the map, no frame - the title bar with the close button, the map's buttons and the size
  -- grip show while the mouse is over the window; the bar moves it)
  local function save()
    local cc = miniCfg()
    local x, y = f:GetCenter()
    cc.x, cc.y = x and math.floor(x + 0.5), y and math.floor(y + 0.5)
    cc.w, cc.h = math.floor((f:GetWidth() or 440) + 0.5), math.floor((f:GetHeight() or 400) + 0.5)
  end
  f.map = UI.CreateDungeonMap(f, true); f.map:SetAllPoints()
  -- the title bar over the map's top: moves the window
  local bar = CreateFrame("Frame", nil, f); bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(24)
  bar:SetFrameLevel((f.map.viewport:GetFrameLevel() or 1) + 60)
  UI.FramedPanel(bar)
  local close = UI.CloseButton(bar, function() f:Hide() end); close:SetPoint("RIGHT", -4, 0)
  -- (6.17.0-beta10, user: "rucken kann ich im kopfbereich auch nichts"): moves from the press on like OneForAll's window, no drag
  -- threshold; a sizing still running is stopped first
  bar:EnableMouse(true)
  bar:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    f:StopMovingOrSizing(); f.moving = true; f:StartMoving()
  end)
  bar:SetScript("OnMouseUp", function() if f.moving then f.moving = nil; f:StopMovingOrSizing(); save() end end)
  f.title = FLT.NewFS(bar, nil, "OVERLAY", "GameFontNormal"); f.title:SetPoint("LEFT", 8, 0); f.title:SetPoint("RIGHT", close, "LEFT", -4, 0)
  f.title:SetJustifyH("LEFT"); f.title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  local grip = CreateFrame("Button", nil, f); grip:SetSize(14, 14); grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetFrameLevel((f.map.viewport:GetFrameLevel() or 1) + 60)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  -- (6.17.0-beta10, user 14.12.2026: resizing never let go - the grip was hidden while sizing, so its OnMouseUp never came)
  local function stop() if f.moving then f.moving = nil; f:StopMovingOrSizing(); save() end end
  grip:SetScript("OnMouseDown", function() f:StopMovingOrSizing(); f.moving = true; f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", stop)
  grip:SetScript("OnHide", stop)
  -- shown while the mouse is over the window: OnEnter of its parts shows them; while shown a light 0.5 s ticker (no OnUpdate) hides
  -- them once the mouse is outside. 6.17.0-beta20 (user 15.12.2026: "zeigt es mir meistens nur kurz die balken und button an, dann
  -- werden die wieder ausgeblendet obwohl ich mit dem cursor noch drin bin"): the check used the FrameXML helper MouseIsOver, which
  -- this client does not have - so every OnLeave (onto a boss or a button) hid them; now the frame's own IsMouseOver
  local parts = { bar, grip, f.map.controls }
  local shown, ticker
  local function over() return f:IsMouseOver() or f.moving or (f.map.MenuShown and f.map.MenuShown()) end
  local function show(on)
    if shown == on then return end
    shown = on
    for _, p in ipairs(parts) do p:SetShown(on) end
    if on and not ticker and C_Timer and C_Timer.NewTicker then
      ticker = C_Timer.NewTicker(0.5, function()
        if f:IsShown() and over() then return end
        show(false)
      end)
    elseif not on and ticker then
      ticker:Cancel(); ticker = nil
    end
  end
  local function check()
    if not f:IsShown() then return end
    show(over() and true or false)
  end
  local function leave() if C_Timer and C_Timer.After then C_Timer.After(0.4, check) else check() end end
  local function enter() show(true) end
  for _, w in ipairs({ f, f.map.viewport, bar, grip }) do w:HookScript("OnEnter", enter); w:HookScript("OnLeave", leave) end
  for _, b in ipairs({ f.map.controls:GetChildren() }) do b:HookScript("OnEnter", enter); b:HookScript("OnLeave", leave) end
  bar:HookScript("OnMouseUp", leave)
  bar:HookScript("OnHide", stop)
  grip:HookScript("OnMouseUp", leave)
  f:HookScript("OnHide", stop)
  f:HookScript("OnShow", function() shown = nil; show(f:IsMouseOver() and true or false) end)
  f:HookScript("OnHide", function() show(false) end)
  show(false)
  f:Hide()
  return f
end
function FLT.ShowMiniDungeonMap(d)
  mini = mini or buildMini()
  mini.dungeon = d
  mini.title:SetText(FLT.DungeonName and FLT.DungeonName(d.name) or d.name)
  mini.map:SetMap(FLT.DUNGEON_MAPS[d.name], d, function(i)
    -- a boss click opens its loot in OneForAll's window
    local b = d.bosses and d.bosses[i]
    FLT:OpenPanel("dungeons")
    if UI.OpenDungeon then UI.OpenDungeon(d, b and b.name, "bosses") end
  end)
  mini:Show()
end
function FLT.HideMiniDungeonMap() if mini then mini:Hide() end end
function FLT.MiniDungeonMapShown() return mini and mini:IsShown() or false end
function FLT.MiniDungeonShown() return mini and mini.dungeon or nil end
-- the small map follows you: closed outside a dungeon with a map, the new dungeon's map when you enter another one, and the right wing as
-- soon as it is known (a room's name, the creatures you saw - RunTracker). A mere guess never takes the shown wing away (6.22.0-beta1,
-- Discord theboss1369: "in DM West the map keeps jumping back to DM North" - Dire Maul has no room names, its first wing was the guess)
function FLT.FollowDungeonMap()
  if not FLT.MiniDungeonMapShown() then return end
  local d, sure, room
  if FLT.FindCurrentDungeon then d, sure, room = FLT.FindCurrentDungeon() end
  if not (d and FLT.DUNGEON_MAPS and FLT.DUNGEON_MAPS[d.name]) then FLT.HideMiniDungeonMap(); return end
  local cur = mini.dungeon
  if cur == d or (cur and not sure and not room and cur.instanceID and cur.instanceID == d.instanceID) then return end
  FLT.ShowMiniDungeonMap(d)
end

-- test (/ofa dmap): any dungeon with a map when you are not in one
function FLT.ToggleDungeonMap(test, prepared)
  -- the small map instead of OneForAll's window (QoL "miniDungeonMap")
  local Q = FLT.QoL
  if not prepared and Q and Q.Get and Q.Get("miniDungeonMap") then
    if FLT.MiniDungeonMapShown() then FLT.HideMiniDungeonMap(); return end
    local md = currentMapDungeon()
    if not md and test and FLT.DUNGEONS and FLT.DUNGEON_MAPS then
      for _, x in ipairs(FLT.DUNGEONS) do if FLT.DUNGEON_MAPS[x.name] then md = x; break end end
    end
    if md and not test and FLT.DungeonToOpen then md = FLT.DungeonToOpen() or md end
    if md and FLT.DUNGEON_MAPS[md.name] then FLT.ShowMiniDungeonMap(md); return end
  end
  if UI.IsWindowShown and UI.IsWindowShown() then FLT:ToggleUI(); return end
  local d = currentMapDungeon()
  if not d and test and FLT.DUNGEONS and FLT.DUNGEON_MAPS then
    for _, x in ipairs(FLT.DUNGEONS) do if FLT.DUNGEON_MAPS[x.name] then d = x; break end end
  end
  if not d then if ToggleWorldMap then ToggleWorldMap() end return end
  -- 6.2.12-beta6 (Discord 18.11.: "script ran too long" on M in a dungeon): window, page and map one frame after the other
  if not prepared and UI.PrepareWindow then
    UI.PrepareWindow("dungeons", function() FLT.SafeCall("DungeonMapKey", FLT.ToggleDungeonMap, test, true) end)
    return
  end
  if not test and FLT.DungeonToOpen then d = FLT.DungeonToOpen() or d end -- the wing already shown stays (Scarlet Monastery)
  FLT:OpenPanel("dungeons")
  if UI.OpenDungeon then UI.OpenDungeon(d, nil, "map") end
end

keyButton:RegisterEvent("PLAYER_ENTERING_WORLD")
keyButton:RegisterEvent("ZONE_CHANGED_NEW_AREA")
keyButton:RegisterEvent("UPDATE_BINDINGS")
keyButton:RegisterEvent("ZONE_CHANGED"); keyButton:RegisterEvent("ZONE_CHANGED_INDOORS") -- (rooms: only the shown small map looks)
keyButton:SetScript("OnEvent", function(_, event)
  if event ~= "ZONE_CHANGED" and event ~= "ZONE_CHANGED_INDOORS" then FLT.SafeCall("DungeonMapKey", FLT.ApplyDungeonMapKey) end
  if event ~= "UPDATE_BINDINGS" then FLT.SafeCall("DungeonMap", FLT.FollowDungeonMap) end
end)

-- the path option switched in Quality of Life while a dungeon map is open (6.6.0-beta5)
if FLT.QoL and FLT.QoL.On then
  FLT.QoL.On("dungeonPath", function()
    local views = FLT.RunTracker and FLT.RunTracker.mapViews
    for v in pairs(views or {}) do if v.Refresh then pcall(v.Refresh) end end
  end)
end

-- the position option switched while a dungeon map is open (6.4.0-beta7)
if FLT.QoL and FLT.QoL.On then
  FLT.QoL.On("dungeonPos", function()
    local views = FLT.RunTracker and FLT.RunTracker.mapViews
    for v in pairs(views or {}) do if v.Locate then pcall(v.Locate) end end
    if FLT.DungeonLocator and not FLT.DungeonLocator.On() then FLT.DungeonLocator.Stop() end
  end)
end
