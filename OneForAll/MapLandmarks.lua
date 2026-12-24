local ADDON, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)

-- Map Landmarks (Quality of Life, on by default with all parts, user 16.10.): icons on the world map for dungeon and raid
-- entrances, flight masters, zeppelin towers, ship docks, the Deeprun Tram and zone transitions (6.0.2). Entrances come from DungeonData.lua,
-- the rest from Data/MapLandmarks.lua. Click an entrance to open that dungeon in OneForAll; the other icons only
-- have a tooltip (user 16.10.; the Shift-click map pin went in 5.7.3, user 23.10.: no use). Flight masters: own
-- faction + neutral; ships and zeppelins: all, the other faction's marked "(Alliance only)" / "(Horde only)".
-- Library Books (part "mapBooks", on by default, user 23.10./24.10.): a book icon where each book lies (FLT.BOOKS),
-- only while it is "missing" (not in bags / bank, not turned in or marked); click opens it in the Library Books tab.
-- Lean: nothing runs while the switch is off; with it on, pins are only placed when the world map
-- shows or changes map (no OnUpdate), reused from a pool, and the per-map index is built once.

local LM = {}
FLT.MapLandmarks = LM

local ASSET = FLT.ASSET_ROOT or ("Interface\\AddOns\\" .. ADDON .. "\\Assets\\")
-- icons: client atlases (dungeon/raid) and our assets made from client art (tools note in DESIGN.md)
local KINDS = {
  -- sizes user 01.11.: entrances larger (and on top, a book hid Wailing Caverns), ships / zeppelins / books smaller
  dungeon = { atlas = "dungeon", w = 34, h = 34, key = "lmDungeons", top = true },
  raid = { atlas = "raid", w = 36, h = 36, key = "lmDungeons", top = true },
  -- the game's own flight master tracking icon (user 01.11.: our copy of the atlas kept a light halo)
  flight = { file = "Interface\\Minimap\\Tracking\\FlightMaster", w = 20, h = 20, key = "lmFlight" },
  -- ship / zeppelin: the user's drawings (tools/art/landmarks.py, 24.10.), one ship for both factions
  shipA = { file = ASSET .. "landmark_ship", w = 28, h = 28, key = "lmTransport" },
  shipH = { file = ASSET .. "landmark_ship", w = 28, h = 28, key = "lmTransport" },
  zeppelin = { file = ASSET .. "landmark_zeppelin", w = 31, h = 31, key = "lmTransport" },
  tram = { file = ASSET .. "landmark_tram", w = 28, h = 28, key = "lmTransport" },
  book = { file = ASSET .. "landmark_book", w = 22, h = 22, key = "mapBooks" }, -- own art, tools/art/landmark_book.py
  recipe = { file = ASSET .. "landmark_recipe", w = 22, h = 22, key = "lmRecipes" }, -- vendors with recipes you lack (MapRecipes.lua), own art
  -- Skyborne (6.0.1): the user's icons (tools/art/skyborne_pins.py); the switch is on by default for Skyborne, off
  -- for the other races (QoL.Get), who see them too when they switch it on (user 30.10.)
  leyline = { file = ASSET .. "landmark_leyline", w = 31, h = 31, key = "lmSkyborne" }, -- 24 -> 31 (user 30.10.)
  convergence = { file = ASSET .. "landmark_convergence", w = 31, h = 31, key = "lmSkyborne" },
  -- zone transitions (6.0.2): the user's signpost (tools/art/zone_transition.py), places from Carbonite (GPL-3)
  transition = { file = ASSET .. "landmark_transition", w = 21, h = 21, key = "lmTransitions" },
}
local SIDE_NAME = { A = N"Alliance", H = N"Horde" }

local function Q(key) return FLT.QoL and FLT.QoL.Get(key) end

-- mapID -> list of { kind=, x=, y=, ... }; built on first use
local byMap
local function add(mapID, e)
  local l = byMap[mapID]
  if not l then l = {}; byMap[mapID] = l end
  e.mapID = e.mapID or mapID
  l[#l + 1] = e
end

-- When the boat / zeppelin / tram of a landmark leaves (6.9.0-beta23, user 05.12.2026; data: Data/TransportTimes.lua from Azeroth
-- Tripview, GPL-3.0). Every vessel follows the server's millisecond counter - Unix time in 32 bits, wrapping every 49.7 days: its
-- place in its loop is the time since the last wrap modulo the loop's length. No ride or sync needed; q = how far off (seconds) the
-- known loop length can leave it. Returns "dock" (it is here), seconds until it leaves, q - or "away", seconds until it arrives, q.
-- Several routes at one landmark (the tram's two tracks): the one that leaves first.
local WRAP = 4294967.296
function FLT.TransportTime(mapID, dest, now)
  local T = FLT.TRANSPORT_TIMES
  local list = T and mapID and dest and T.at[mapID .. ":" .. dest]
  if not list then return end
  now = now or (GetServerTime and GetServerTime())
  if not now then return end
  local since = now - math.floor((now - 1) / WRAP) * WRAP
  local state, secs, q, bestLeave
  for _, h in ipairs(list) do
    local r = T.routes[h[1]]
    local d = r and r[h[2]]
    if d then
      local t = since % r.period
      local stay, into = (d[2] - d[1]) % r.period, (t - d[1]) % r.period
      local leave = into <= stay and (stay - into) or ((d[1] - t) % r.period + stay)
      if not bestLeave or leave < bestLeave then
        bestLeave, q = leave, r.q
        if into <= stay then state, secs = "dock", stay - into else state, secs = "away", (d[1] - t) % r.period end
      end
    end
  end
  return state, secs, q
end
local function clock(s) s = math.max(0, math.floor(s + 0.5)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end

local function buildIndex()
  byMap = {}
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local letter = faction == "Horde" and "H" or faction == "Alliance" and "A" or nil
  local function mine(sides) return not letter or sides:find(letter, 1, true) ~= nil end
  -- entrances: dungeons that share an entrance (Scarlet Monastery, Dire Maul ...) get one icon
  local seen = {}
  for _, d in ipairs(FLT.DUNGEONS or {}) do
    local mapID = d.mapZone and d.mapX and d.mapY and FLT:FindMapID(d.mapZone)
    if mapID then
      local id = mapID .. ":" .. math.floor(d.mapX + 0.5) .. ":" .. math.floor(d.mapY + 0.5)
      local e = seen[id]
      if not e then
        e = { kind = "dungeon", x = d.mapX, y = d.mapY, mapID = mapID, list = {} }
        seen[id] = e; add(mapID, e)
      end
      e.list[#e.list + 1] = d
      if d.raid then e.kind = "raid" end
    end
  end
  local data = FLT.MAP_LANDMARKS or {}
  for _, f in ipairs(data.flight or {}) do
    if mine(f[4]) then add(f[1], { kind = "flight", x = f[2], y = f[3], mapID = f[1], name = f[5] }) end
  end
  for _, z in ipairs(data.zeppelin or {}) do
    add(z[1], { kind = "zeppelin", x = z[2], y = z[3], dest = { select(4, unpack(z)) }, only = letter == "A" and "Horde" or nil })
  end
  for _, s in ipairs(data.ship or {}) do
    add(s[1], { kind = s[4] == "A" and "shipA" or "shipH", x = s[2], y = s[3], dest = { select(5, unpack(s)) },
      only = not mine(s[4]) and SIDE_NAME[s[4]] or nil })
  end
  -- airships from Valanaar (5.7.3): zeppelin icon, sides like the ships
  for _, s in ipairs(data.air or {}) do
    add(s[1], { kind = "zeppelin", x = s[2], y = s[3], dest = { select(5, unpack(s)) }, only = not mine(s[4]) and SIDE_NAME[s[4]] or nil })
  end
  for _, t in ipairs(data.tram or {}) do add(t[1], { kind = "tram", x = t[2], y = t[3], dest = { t[4] } }) end
  -- Skyborne spots (Data/SkyborneSpots.lua): High Order (Alliance) read Ley Lines, Windshapers (Horde) use Elemental
  -- Convergences - the spots of your faction (other races too, when they switch it on)
  if FLT.SKYBORNE_SPOTS then
    local kind = letter == "H" and "convergence" or "leyline"
    for _, p in ipairs(FLT.SKYBORNE_SPOTS[letter == "H" and "conv" or "ley"] or {}) do add(p[1], { kind = kind, x = p[2], y = p[3] }) end
  end
  -- zone transitions (Data/ZoneTransitions.lua): a pin on each side, the other zone in the tooltip, a click shows it
  for _, t in ipairs(FLT.ZONE_TRANSITIONS or {}) do
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(t[4])
    add(t[1], { kind = "transition", x = t[2], y = t[3], to = t[4], dest = { info and info.name or "?" } })
  end
  for _, b in ipairs(FLT.BOOKS or {}) do
    local mapID = b.x and b.y and ((FLT.MAP_IDS and FLT.MAP_IDS[b.zone]) or (FLT.FindMapID and FLT:FindMapID(b.zone)))
    -- (not a book that nobody finds in Forever: Discord justcallmekai "gone for two books that didn't exist")
    if mapID and b.status ~= "not-in-forever" then add(mapID, { kind = "book", x = b.x, y = b.y, book = b }) end
  end
end

-- The flight masters of a continent's zones on the continent map (QoL "lmFlightCont", off; 6.9.0-beta16, user 04.12.2026: "ueber
-- einen toggle schaltbar auch fuer herausgezoomte karte"): each zone's place on the continent from C_Map.GetMapRectOnMap, built once
-- per continent; smaller icons, the zone's name in the tooltip. false = not a continent / nothing there.
local contFlights = {}
local function continentFlights(mapID)
  local c = contFlights[mapID]
  if c ~= nil then return c end
  c = false
  local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
  local CONT = Enum and Enum.UIMapType and Enum.UIMapType.Continent or 2
  if info and info.mapType == CONT and C_Map.GetMapRectOnMap then
    if not byMap then buildIndex() end
    c = {}
    local rects = {}
    for zone, list in pairs(byMap) do
      for _, e in ipairs(list) do
        if e.kind == "flight" then
          local r = rects[zone]
          if r == nil then
            r = false
            local ok, x0, x1, y0, y1 = pcall(C_Map.GetMapRectOnMap, zone, mapID)
            -- (a zone of another continent gives a rectangle outside 0-1)
            if ok and x0 and x1 and y0 and y1 and x1 > x0 and y1 > y0 and x0 >= 0 and x1 <= 1 and y0 >= 0 and y1 <= 1 then
              local zi = C_Map.GetMapInfo(zone)
              r = { x0, y0, x1 - x0, y1 - y0, zi and zi.name }
            end
            rects[zone] = r
          end
          if r then
            c[#c + 1] = { kind = "flight", small = true, mapID = zone, name = e.name, zone = r[5],
              x = (r[1] + e.x / 100 * r[3]) * 100, y = (r[2] + e.y / 100 * r[4]) * 100 }
          end
        end
      end
    end
    if #c == 0 then c = false end
  end
  contFlights[mapID] = c
  return c
end

-- Pins ------------------------------------------------------------------------
local pool, used = {}, 0
local NONE = {}
local tops = {} -- reused: x, y of the entrances on the shown map
local guildDots = {} -- [pin] = guild banner texture (guild members inside, MapGuild.lua)

-- the map is closed for our window - with the Gamepad UI it stays open and our window comes over it (6.16.0-beta1, Discord oftiel:
-- HideUIPanel(WorldMapFrame) from addon code tainted the map; the player closes it, the map watch puts our strata back then)
local function leaveMap()
  if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end
  if FLT.PadActive and FLT.PadActive() then return true end
  if HideUIPanel then pcall(HideUIPanel, WorldMapFrame) end
end
local function overMap(over)
  if over and _G.OneForAllFrame then _G.OneForAllFrame:SetFrameStrata("FULLSCREEN_DIALOG") end
end
local function openDungeon(d)
  local over = leaveMap()
  FLT:OpenPanel("dungeons")
  if FLT.UI and FLT.UI.OpenDungeon then FLT.UI.OpenDungeon(d) end
  overMap(over)
end

local function onClick(pin)
  local e = pin.entry
  if e and e.book then
    local over = leaveMap()
    FLT:OpenPanel("books")
    if FLT.UI and FLT.UI.ShowBook then FLT.UI.ShowBook(e.book) end
    overMap(over)
    return
  end
  if e and e.to then -- zone transition: show the other zone
    -- not with a controller (6.2.10, Discord carldini 14.11.): switching the map from our code tainted it, and closing /
    -- opening it again hit "blocked from an action only available to the Blizzard UI" in the pad controls
    -- 6.2.12-beta22: only when the controller cursor clicked (FLT.PadCursor) - a mouse click with a pad plugged in works again
    if FLT.PadCursor and FLT.PadCursor() then
      if FLT.Msg then FLT.Msg(L["With the controller the map is not switched from OneForAll (it would block the controller) - pick the zone on the map yourself."]) end
      return
    end
    if InCombatLockdown and InCombatLockdown() then if FLT.Msg then FLT.Msg(L["Not available in combat"]) end return end -- (see below)
    FLT.SwitchMap(e.to) -- (6.16.0-beta1: through the game's own map code, MapWatch.lua)
    return
  end
  if e and e.dest and not e.list then -- boat / zeppelin / tram: show where it goes (6.9.0-beta25, user 05.12.2026 - a Discord wish too)
    local T = FLT.TRANSPORT_TIMES
    local options = {}
    for _, d in ipairs(e.dest) do
      local at = T and T.at[tostring(e.mapID) .. ":" .. d]
      if at and at.map then options[#options + 1] = { key = at.map, label = FLT.PlaceText and FLT.PlaceText(d) or d } end
    end
    if #options == 0 then return end
    if FLT.PadCursor and FLT.PadCursor() then -- (as for the zone transitions above)
      if FLT.Msg then FLT.Msg(L["With the controller the map is not switched from OneForAll (it would block the controller) - pick the zone on the map yourself."]) end
      return
    end
    -- not in combat (beta26, user 05.12.2026, BugGrabber "tried to call the protected function Button:SetPassThroughButtons()"): the
    -- game's own map pins may not be rebuilt from addon code during a fight
    local function go(map)
      if InCombatLockdown and InCombatLockdown() then if FLT.Msg then FLT.Msg(L["Not available in combat"]) end return end
      FLT.SwitchMap(map)
    end
    if #options == 1 then go(options[1].key) else FLT.UI.OpenDropDown(pin, options, nil, go, 230) end
    return
  end
  if not (e and e.list) then return end
  if #e.list == 1 then openDungeon(e.list[1]); return end
  local options = {}
  for i, d in ipairs(e.list) do options[i] = { key = i, label = d.name } end
  FLT.UI.OpenDropDown(pin, options, nil, function(i) openDungeon(e.list[i]) end, 230)
end

local KIND_LABEL = { flight = N"Flight master", zeppelin = N"Zeppelin", shipA = N"Ship", shipH = N"Ship", tram = N"Deeprun Tram",
  leyline = N"Ley Line", convergence = N"Elemental Convergence", transition = N"Zone transition" }
local KIND_HINT = { leyline = N"Read Leyline here: Attuned for 1 hour (100% regeneration).",
  convergence = N"Skysight here: Charged for 1 hour (30% movement speed)." }
local function onEnter(pin)
  local e = pin.entry
  if not e or not GameTooltip then return end
  GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
  if e.list then
    for _, d in ipairs(e.list) do
      local lvl = d.level and d.level ~= "?" and ("  |cffb0b0b0" .. d.level .. "|r") or ""
      GameTooltip:AddLine((FLT.DungeonName and FLT.DungeonName(d.name) or d.name) .. lvl, 1, 0.82, 0.2)
    end
    GameTooltip:AddLine(e.kind == "raid" and L["Raid entrance"] or L["Dungeon entrance"], 0.8, 0.8, 0.8)
    GameTooltip:AddLine(#e.list > 1 and L["Click: choose one to open in OneForAll"] or L["Click: open in OneForAll"], 0.4, 0.8, 1)
    -- guild members with OneForAll inside (MapGuild.lua, user 09.11.)
    local GM = FLT.MapGuild
    local inside = GM and GM.Inside and GM.Inside(e.list)
    if inside and #inside > 0 then
      GameTooltip:AddLine(L["Guild members inside:"], 0.3, 1, 0.3)
      for _, n in ipairs(inside) do
        local m = GM.Member(n)
        local c = m and RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.cls]
        GameTooltip:AddLine("  " .. (Ambiguate and Ambiguate(n, "guild") or n), c and c.r or 1, c and c.g or 1, c and c.b or 1)
      end
    end
  elseif e.recipes then FLT.MapRecipes.Tip(GameTooltip, e)
  elseif e.book then
    local b = e.book
    GameTooltip:AddLine(FLT.ItemName and FLT.ItemName(b.itemId, b.name) or b.name, 1, 0.82, 0.2, true)
    GameTooltip:AddLine(L["Library Book"] .. (b.container and b.container ~= "Library Book" and (" (" .. b.container .. ")") or ""), 0.8, 0.8, 0.8)
    if b.subzone then GameTooltip:AddLine(FLT.ZoneName and FLT.ZoneName(b.subzone) or b.subzone, 1, 1, 1, true) end
    if b.note then GameTooltip:AddLine(b.note, 0.85, 0.85, 0.85, true) end
    GameTooltip:AddLine(L["Click: show in Library Books"], 0.4, 0.8, 1)
  else
    local title = (e.name and FLT.Name and FLT.Name(e.name) or e.name) or (KIND_LABEL[e.kind] and L[KIND_LABEL[e.kind]])
    if e.only then title = title .. "  |cffff6060(" .. string.format(L["%s only"], L[e.only]) .. ")|r" end
    GameTooltip:AddLine(title, 1, 0.82, 0.2)
    if e.name and KIND_LABEL[e.kind] then GameTooltip:AddLine(L[KIND_LABEL[e.kind]], 0.8, 0.8, 0.8) end
    if e.zone then GameTooltip:AddLine(e.zone, 1, 1, 1) end
    if e.kind == "flight" and FLT.QoLExtras and FLT.QoLExtras.TaxiKnown then -- learned or not (QoLExtras.lua, 6.9.0-beta9)
      local k = FLT.QoLExtras.TaxiKnown(e.mapID, e.name)
      if k then GameTooltip:AddLine(L["Learned"], 0.3, 1, 0.3) elseif k == false then GameTooltip:AddLine(L["Not learned yet"], 1, 0.3, 0.3) end
    end
    local worst
    for _, d in ipairs(e.dest or {}) do
      local to = string.format(L["To %s"], FLT.PlaceText and FLT.PlaceText(d) or d)
      local state, secs, q = FLT.TransportTime(e.mapID, d)
      GameTooltip:AddLine(to, 1, 1, 1)
      -- (its own line under the destination: user 05.12.2026 "eine zeile weiter runter, dann sieht es uebersichtlicher aus")
      if state == "dock" then GameTooltip:AddLine(string.format(L["leaves in %s"], clock(secs)), 0.45, 1, 0.45)
      elseif state then GameTooltip:AddLine(string.format(L["arrives in %s"], clock(secs)), 0.75, 0.75, 0.75) end
      if q and (not worst or q > worst) then worst = q end
    end
    if worst then GameTooltip:AddLine(string.format(L["Estimated times, up to about %d s off."], worst), 0.6, 0.6, 0.6) end
    if KIND_HINT[e.kind] then GameTooltip:AddLine(L[KIND_HINT[e.kind]], 1, 1, 1, true) end
    if e.to or (e.dest and FLT.TRANSPORT_TIMES and FLT.TRANSPORT_TIMES.at[tostring(e.mapID) .. ":" .. tostring(e.dest[1])]) then
      GameTooltip:AddLine(L["Click: show that zone"], 0.4, 0.8, 1)
    end
  end
  GameTooltip:Show()
end
-- a transport's times run: its tooltip is drawn again once a second while the mouse is on the pin (no OnUpdate otherwise)
local function tickTip(pin, el)
  pin._tipAcc = (pin._tipAcc or 0) + (el or 0)
  if pin._tipAcc < 1 then return end
  pin._tipAcc = 0
  if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(pin) then onEnter(pin) else pin:SetScript("OnUpdate", nil) end
end
local function onEnterPin(pin)
  onEnter(pin)
  local e = pin.entry
  local live = e and e.dest and e.dest[1] and FLT.TransportTime(e.mapID, e.dest[1])
  pin._tipAcc = 0
  pin:SetScript("OnUpdate", live and tickTip or nil)
end
local function onLeave(pin) if pin and pin.SetScript then pin:SetScript("OnUpdate", nil) end; if GameTooltip then GameTooltip:Hide() end end

local function acquire(parent)
  used = used + 1
  local pin = pool[used]
  if not pin then
    pin = CreateFrame("Button", nil, parent)
    pin.tex = pin:CreateTexture(nil, "OVERLAY"); pin.tex:SetAllPoints()
    pin:RegisterForClicks("LeftButtonUp")
    pin:SetScript("OnClick", onClick); pin:SetScript("OnEnter", onEnterPin); pin:SetScript("OnLeave", onLeave)
    pool[used] = pin
  end
  return pin
end

local function setIcon(pin, kind)
  if pin.kind == kind then return end
  pin.kind = kind
  local k = KINDS[kind]
  if k.atlas and pin.tex.SetAtlas and pcall(pin.tex.SetAtlas, pin.tex, k.atlas) then return end
  pin.tex:SetTexture(k.file or "Interface\\Minimap\\POIIcons"); pin.tex:SetTexCoord(0, 1, 0, 1)
end

local function hideAll()
  for i = 1, used do pool[i]:Hide(); pool[i].entry = nil end
  used = 0
end

-- the map canvas for our pins (also used by MapQuests.lua): child, width, height, pin scale, frame level
-- the game's exploration pin (it draws the explored parts, Remove Fog draws the rest on it), found once
local exPin
local function explorationLevel()
  if not exPin and type(WorldMapFrame.dataProviders) == "table" then
    for dp in pairs(WorldMapFrame.dataProviders) do
      local p = type(dp) == "table" and dp.pin
      if type(p) == "table" and p.RefreshOverlays and p.GetFrameLevel then exPin = p; break end
    end
  end
  return exPin and exPin:GetFrameLevel() or 0
end

function LM.Canvas()
  local child = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
  if not child then return end
  local w, h = child:GetWidth(), child:GetHeight()
  if not (w and h and w > 0 and h > 0) then return end
  local scale = 1
  local sc = WorldMapFrame.ScrollContainer
  if sc.GetCanvasScale then scale = 1 / math.max(0.1, sc:GetCanvasScale() or 1) end
  -- frame level: above all of the map's own pins (in the Barrens the icons were hidden under the map's area highlight
  -- although they got the mouse, 5.6.3). Not from the map's pin level manager: asking it fills its cache from addon
  -- code, and the map's own pins then counted as addon code - "Button:SetPassThroughButtons() blocked" when the map
  -- opened in combat (user 06.11.). The map's pins start at about level 2000 (the exploration pin: 2002 with the map
  -- at 3), so 1000 above the map was below them: with Remove Fog at 100 % our icons vanished under the drawn parts
  -- (user 06.11., 6.1.7) - now 1000 above the exploration pin, its level only read
  local level = math.min(math.max(child:GetFrameLevel(), explorationLevel()) + 1000, 9000)
  return child, w, h, scale, level
end

function LM.Refresh()
  if not WorldMapFrame then return end
  hideAll()
  if not Q("mapLandmarks") or not WorldMapFrame:IsShown() then return end
  local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if not mapID then return end
  if not byMap then buildIndex() end
  local list = byMap[mapID] or (Q("lmFlightCont") and continentFlights(mapID))
  local sellers = Q("lmRecipes") and FLT.MapRecipes and FLT.MapRecipes.For(mapID)
  if not list and not sellers then return end
  local child, w, h, scale, level = LM.Canvas()
  if not child then return end
  -- the game's map pin on this map (6.13.0-beta5, user 09.12.2026: "ist das dungeon bild ueber dem marker, den sieht man so gut wie
  -- gar nicht"): an icon of ours that sits on it turns faint and lets clicks through, so the pin shows and can be clicked
  local wx, wy
  if C_Map and C_Map.GetUserWaypoint then
    local ok, wp = pcall(C_Map.GetUserWaypoint)
    if ok and type(wp) == "table" and wp.uiMapID == mapID and type(wp.position) == "table" then
      wx, wy = (wp.position.x or 0) * 100, (wp.position.y or 0) * 100
    end
  end
  -- entrances first; an icon that would sit on an entrance (a Library Book right at Wailing Caverns, user 01.11.)
  -- moves next to it, so both can be seen
  wipe(tops)
  for pass = 1, 3 do -- (3: the vendors with recipes)
    for _, e in ipairs((pass == 3 and sellers) or (pass < 3 and list) or NONE) do
      local k = KINDS[e.kind]
      if (pass == 3 or (pass == 1) == (k.top and true or false)) and Q(k.key) ~= false and (not e.book or FLT:GetBookState(e.book) == "missing") then
        local x, y = (e.x / 100) * w / scale, -(e.y / 100) * h / scale
        if k.top then tops[#tops + 1] = x; tops[#tops + 1] = y
        else
          for i = 1, #tops, 2 do
            if math.abs(tops[i] - x) < 22 and math.abs(tops[i + 1] - y) < 22 then x, y = tops[i] + 24, tops[i + 1] + 8; break end
          end
        end
        local pin = acquire(child)
        setIcon(pin, e.kind)
        pin.entry = e
        -- a flight master this character has not learned yet is tinted red (pins are reused: always set)
        local lack = e.kind == "flight" and FLT.QoLExtras and FLT.QoLExtras.TaxiKnown and FLT.QoLExtras.TaxiKnown(e.mapID, e.name) == false
        if pin.tex.SetVertexColor then pin.tex:SetVertexColor(1, lack and 0.35 or 1, lack and 0.35 or 1) end
        if e.small then pin:SetSize(14, 14) else pin:SetSize(k.w, k.h) end
        pin:SetScale(scale)
        pin:SetFrameLevel(k.top and level + 5 or level) -- entrances above books and the rest
        local under = wx and math.abs(e.x - wx) < 2 and math.abs(e.y - wy) < 2 -- (pins are reused: always set)
        pin:SetAlpha(under and 0.25 or e.recipes and not e.ok and 0.55 or 1); pin:EnableMouse(not under)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", child, "TOPLEFT", x, y)
        pin:Show()
        -- the guild banner at the edge of an entrance while a guild member is inside (MapGuild.lua, user 09.11.)
        local GM = e.list and FLT.MapGuild
        local dot = guildDots[pin]
        if GM and GM.Inside and #GM.Inside(e.list) > 0 then
          if not dot then
            dot = pin:CreateTexture(nil, "OVERLAY", nil, 7); guildDots[pin] = dot
            -- the guild banner of the recipe list (UI.Mark, user 10.11.: "dann ist es einheitlich")
            local c, K = FLT.UI.MARK_CELL.guild, FLT.UI.KNOW_COLORS.guild
            dot:SetSize(14, 14); dot:SetPoint("CENTER", pin, "TOPRIGHT", -4, -4)
            FLT.SetTex(dot, ASSET .. "know_marks"); dot:SetTexCoord(c / 8, (c + 1) / 8, 0, 1); dot:SetVertexColor(FLT.SkinC(K[1], K[2], K[3]))
          end
          dot:Show()
        elseif dot then dot:Hide() end
      end
    end
  end
end

-- the switch in the QoL tab: hooks go in once, the first time it is on
local hooked
local function hook()
  if hooked or not WorldMapFrame then return end
  hooked = true
  FLT.OnMapShown(LM.Refresh) -- (MapWatch.lua: no hook on the map with the Gamepad UI)
  FLT.OnMapHidden(hideAll)
  if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", LM.Refresh) end
  if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", LM.Refresh) end
end

function LM.Apply()
  if Q("mapLandmarks") then hook() end
  LM.Refresh()
end
-- a book's state changed (bags, bank, turn-in, manual mark; FLT:Refresh): only while the map is open
function LM.BooksChanged()
  if Q("mapLandmarks") and Q("mapBooks") and WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then LM.Refresh() end
end

LM._pool = pool -- for tools/tests/t_landmarks.lua
-- Dock timer (QoL "dockTimer", on; 6.9.0-beta24, user 05.12.2026: "so ein popup waere gut, standardmaessig AN, mit switch in qol"):
-- a small window with the vessel's times while you stand at a ship dock, zeppelin tower or airship dock (within 100 yards of our
-- landmark, the vessel's stop). Looks once a second, and only while the zone you are in has such a dock at all; the tram is left
-- out (its landmark is the entrance in the city, not the platform). Closing it hides it until you leave the dock.
local DOCK_YD = 100
local dockFrame, dockTicker, dockClosed
local hasDock, mapSize = {}, {}
local function isDock(e) return e.dest and e.dest[1] and e.kind ~= "tram" and not e.only and FLT.TransportTime(e.mapID, e.dest[1], 0) end
local function mapYards(mapID) -- the map's width and height in yards (false: not known)
  local sz = mapSize[mapID]
  if sz ~= nil then return sz end
  sz = false
  if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok1, _, a = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(0, 0))
    local ok2, _, b = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(1, 1))
    -- (the world's x runs north = the map's height, its y west = the map's width)
    if ok1 and ok2 and a and b and a.x and b.x then sz = { math.abs(b.y - a.y), math.abs(b.x - a.x) } end
  end
  mapSize[mapID] = sz
  return sz
end
local function dockNear()
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = mapID and byMap and byMap[mapID]
  local pos = list and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
  if not (pos and pos.x) then return end
  local sz = mapYards(mapID)
  local best, bestD
  for _, e in ipairs(list) do
    if isDock(e) then
      local dx, dy = e.x / 100 - pos.x, e.y / 100 - pos.y
      local d = sz and ((dx * sz[1]) ^ 2 + (dy * sz[2]) ^ 2) or ((dx * 100) ^ 2 + (dy * 100) ^ 2) * 2500 -- (no size: 1 % = 50 yards)
      if d <= DOCK_YD * DOCK_YD and (not bestD or d < bestD) then best, bestD = e, d end
    end
  end
  return best
end
LM._dockNear, LM.MapYards = dockNear, mapYards
local function dockWindow()
  if dockFrame then return dockFrame end
  local UI = FLT.UI
  local f = CreateFrame("Frame", "OneForAllDockTimer", UIParent)
  f:SetSize(250, 60); f:SetPoint("TOP", UIParent, "TOP", 0, -285) -- (under the book / pet alerts' place)
  local pos = type(OneForAllDB) == "table" and OneForAllDB.dockTimerPos
  if type(pos) == "table" and pos[1] then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0) end
  f:SetFrameStrata("HIGH"); f:SetClampedToScreen(true); f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if self.SetUserPlaced then self:SetUserPlaced(false) end
    local p1, _, p2, x, y = self:GetPoint()
    if type(OneForAllDB) == "table" and p1 then OneForAllDB.dockTimerPos = { p1, p2, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) } end
  end)
  if UI and UI.FramedPanel then
    UI.FramedPanel(f)
    for _, t in ipairs(UI.OrnateFrame(f, f, 16, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
    local close = UI.CloseButton(f, function() dockClosed = f.entry; f:Hide() end); close:SetPoint("TOPRIGHT", -8, -8)
  end
  f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormal"); f.title:SetPoint("TOPLEFT", 14, -12)
  f.title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  f.lines = {}
  dockFrame = f
  return f
end
local function dockLine(f, i)
  local l = f.lines[i]
  if not l then
    l = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); l:SetPoint("TOPLEFT", 14, -14 - i * 17); l:SetPoint("RIGHT", -14, 0)
    l:SetJustifyH("LEFT"); l:SetWordWrap(false)
    f.lines[i] = l
  end
  return l
end
local function dockTick()
  if not (Q("dockTimer")) then if dockFrame then dockFrame:Hide() end return end
  local e = dockNear()
  if not e then dockClosed = nil; if dockFrame then dockFrame:Hide() end return end
  if dockClosed == e then return end
  local f = dockWindow()
  f.entry = e
  f.title:SetText(L[KIND_LABEL[e.kind]])
  local n, worst = 0, nil
  for _, d in ipairs(e.dest) do
    local state, secs, q = FLT.TransportTime(e.mapID, d)
    if q and (not worst or q > worst) then worst = q end
    n = n + 1
    local to = dockLine(f, n); to:SetText(string.format(L["To %s"], FLT.PlaceText and FLT.PlaceText(d) or d)); to:SetTextColor(FLT.TextC(1, 1, 1)); to:Show()
    if state then
      n = n + 1
      local tl = dockLine(f, n)
      tl:SetText(string.format(state == "dock" and L["leaves in %s"] or L["arrives in %s"], clock(secs))) -- (flush left, user 05.12.)
      if state == "dock" then tl:SetTextColor(0.45, 1, 0.45) else tl:SetTextColor(0.75, 0.75, 0.75) end
      tl:Show()
    end
  end
  -- a loop known only roughly (the Zephras Isle airships: 25 s; 6.18.0-beta10, Discord mrdgrim 18.12.2026 "zepplin timer is off"): say
  -- so here too, like the map tooltip
  if worst and worst >= 10 then
    n = n + 1
    local ql = dockLine(f, n); ql:SetText(string.format(L["Estimated times, up to about %d s off."], worst)); ql:SetTextColor(0.6, 0.6, 0.6); ql:Show()
  end
  for i = n + 1, #f.lines do f.lines[i]:Hide() end
  f:SetHeight(36 + n * 17)
  f:Show()
end
LM._dockTick = dockTick
local function dockZone() -- start / stop looking: only in a zone with a dock
  local on = Q("dockTimer") and true or false
  local mapID = on and C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local any = false
  if mapID then
    if not byMap then buildIndex() end
    any = hasDock[mapID]
    if any == nil then
      any = false
      for _, e in ipairs(byMap[mapID] or {}) do if isDock(e) then any = true; break end end
      hasDock[mapID] = any
    end
  end
  if any then
    if not dockTicker and C_Timer and C_Timer.NewTicker then dockTicker = C_Timer.NewTicker(1, function() FLT.SafeCall("DockTimer", dockTick) end) end
  else
    if dockTicker then dockTicker:Cancel(); dockTicker = nil end
    dockClosed = nil
    if dockFrame then dockFrame:Hide() end
  end
end
LM._dockZone = dockZone
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_ENTERING_WORLD"); ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  ev:SetScript("OnEvent", function() if C_Timer and C_Timer.After then C_Timer.After(2, dockZone) else dockZone() end end) -- (the map follows a moment later)
  if FLT.QoL and FLT.QoL.On then FLT.QoL.On("dockTimer", dockZone) end
end

function LM._reset() byMap = nil; wipe(contFlights); wipe(hasDock) end

local ev = CreateFrame("Frame")
-- the game's map pin was set or removed: the icons under it (see LM.Refresh)
do
  local wf = CreateFrame("Frame")
  if pcall(wf.RegisterEvent, wf, "USER_WAYPOINT_UPDATED") then
    wf:SetScript("OnEvent", function() if WorldMapFrame and WorldMapFrame:IsShown() then LM.Refresh() end end)
  end
end
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  local Qo = FLT.QoL
  if Qo and Qo.On then
    Qo.On("mapLandmarks", LM.Apply)
    Qo.On("lmDungeons", LM.Refresh); Qo.On("lmFlight", LM.Refresh); Qo.On("lmFlightCont", LM.Refresh); Qo.On("lmTransport", LM.Refresh); Qo.On("mapBooks", LM.Refresh); Qo.On("lmSkyborne", LM.Refresh); Qo.On("lmTransitions", LM.Refresh); Qo.On("lmRecipes", LM.Refresh)
  end
  if FLT.SafeCall then FLT.SafeCall("MapLandmarks", LM.Apply) else pcall(LM.Apply) end
end)
