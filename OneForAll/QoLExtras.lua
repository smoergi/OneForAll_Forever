local _, FLT = ...
local L = FLT.L

-- Small Quality of Life helpers in their own file (QoL.lua is at Lua's limit of 200 top-level locals). 6.9.0-beta7, from the
-- Discord suggestions with the most votes (user 04.12.2026: "dann mach deine vorschlaege"); both are off until switched on.
local QoL = FLT.QoL
if not QoL then return end
local X = {}
FLT.QoLExtras = X

-- See-through world map while you move (QoL "mapFade" + "mapFadeAlpha" %; Discord apricus_, 4 votes) -----------------------------
-- Listens for moving only while the map is shown.
-- 6.17.0-beta27 (Discord pacokeks 14.12.2026: "works when opening the map while running, but when the map is open and you start running
-- it doesn't"): the game fades the world map itself (Blizzard's PlayerMovementFrameFader, added on each OnShow, active after the next
-- start / stop of moving) and every frame pulls its alpha back to 1 when its own setting (CVar mapFade) is off - over ours. So the
-- game's fader is told our alpha instead (its AddFrame replaces its entry); only without that fader we fade ourselves.
local fade = CreateFrame("Frame")
local function fadeAlpha() return math.max(0.1, (tonumber(QoL.Get("mapFadeAlpha")) or 50) / 100) end
local function fadeApply(moving)
  local m = WorldMapFrame
  if type(m) ~= "table" or not m.SetAlpha then return end
  m:SetAlpha((QoL.Get("mapFade") and moving) and fadeAlpha() or 1)
end
local function ourWhen() return QoL.Get("mapFade") and not (WorldMapFrame and WorldMapFrame:IsMouseOver()) end
local function gameWhen() return GetCVarBool and GetCVarBool("mapFade") and not (WorldMapFrame and WorldMapFrame:IsMouseOver()) end
-- true when the game's fader took it
local function fadeGame(on)
  local F, m = PlayerMovementFrameFader, WorldMapFrame
  if type(F) ~= "table" or not F.AddFrame or type(m) ~= "table" then return false end
  if on then F.AddFrame(m, fadeAlpha(), 1.0, 0.5, ourWhen) else F.AddFrame(m, 0.5, 1.0, 0.5, gameWhen) end -- (off: the game's own again)
  return true
end
local function moving() return IsPlayerMoving and IsPlayerMoving() and true or false end
fade:SetScript("OnEvent", function(_, e) fadeApply(e == "PLAYER_STARTED_MOVING") end)
local fadeHooked, fadeWasOn
local function fadeSetup()
  local m = WorldMapFrame
  if type(m) ~= "table" or not m.HookScript then return end
  if not fadeHooked and QoL.Get("mapFade") then
    fadeHooked = true
    m:HookScript("OnShow", function()
      if not QoL.Get("mapFade") then return end
      if fadeGame(true) then return end
      fade:RegisterEvent("PLAYER_STARTED_MOVING"); fade:RegisterEvent("PLAYER_STOPPED_MOVING")
      fadeApply(moving())
    end)
    m:HookScript("OnHide", function() fade:UnregisterAllEvents() end)
  end
  if m:IsShown() then
    local on = QoL.Get("mapFade") and true or false
    if on or fadeWasOn then
      if fadeGame(on) then fade:UnregisterAllEvents()
      else
        if on then fade:RegisterEvent("PLAYER_STARTED_MOVING"); fade:RegisterEvent("PLAYER_STOPPED_MOVING")
        else fade:UnregisterAllEvents() end
        fadeApply(moving())
      end
    end
  end
  fadeWasOn = QoL.Get("mapFade") and true or false
end
X.FadeSetup, X._fadeApply = fadeSetup, fadeApply
QoL.On("mapFade", fadeSetup)
QoL.On("mapFadeAlpha", fadeSetup)

-- Time left while crafting several in a row (QoL "craftTimeLeft"; Discord deaders, 5 votes): "12 left - 0:36" above the cast bar.
-- Worked out again at the start of every craft (crafts left x this craft's time); events only while the option is on.
-- X.CraftLeft() = crafts left, seconds left, the spell being crafted (nil while nothing runs); X.OnCraft = a listener told when
-- that starts, ticks (4 x a second) and ends - the open Skill-Up guide shows the same text at its step (beta9, user 05.12.2026).
local craft = CreateFrame("Frame")
local label, finishAt, leftN, craftSpell
function X.CraftLeft()
  if label and label:IsShown() and finishAt then return leftN or 0, math.max(0, finishAt - GetTime()), craftSpell end
end
local function told() if X.OnCraft then X.OnCraft() end end
-- the crafts left, this one included. 6.10.0-beta8 (user 05.12.2026, screenshot: 22 Light Armor Kits in a row, no text over the
-- cast bar): the Forever client has neither GetRecipeRepeatCount nor (it seems) the classic GetTradeskillRepeatCount - its name
-- for it is C_TradeSkillUI.GetRemainingRecasts (Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua). Every name a
-- client has is asked, the biggest answer counts.
local REPEAT = { "GetRemainingRecasts", "GetRecipeRepeatCount" }
local function repeatCount()
  local n = 0
  local function take(fn)
    if type(fn) ~= "function" then return end
    local ok, v = pcall(fn)
    if ok and type(v) == "number" and not (FLT.IsSecret and FLT.IsSecret(v)) and v > n then n = v end
  end
  local T = C_TradeSkillUI
  if type(T) == "table" then for _, name in ipairs(REPEAT) do take(T[name]) end end
  take(GetTradeskillRepeatCount)
  return n
end
X.CraftCount = repeatCount -- (tests)
local function makeLabel()
  label = CreateFrame("Frame", nil, UIParent); label:SetSize(200, 16); label:SetFrameStrata("HIGH")
  label.text = label:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); label.text:SetPoint("CENTER")
  local acc = 0
  label:SetScript("OnUpdate", function(self, dt) -- (only while shown)
    acc = acc + dt; if acc < 0.25 then return end; acc = 0
    local left = (finishAt or 0) - GetTime()
    if left < -0.5 then self:Hide(); return end
    left = math.max(0, left)
    self.text:SetText(string.format(L["%d left - %d:%02d"], leftN or 0, math.floor(left / 60), math.floor(left % 60)))
    told()
  end)
  label:SetScript("OnHide", told)
  label:Hide()
end
local function place()
  local bar = PlayerCastingBarFrame or CastingBarFrame
  label:ClearAllPoints()
  if type(bar) == "table" and bar.IsShown then label:SetPoint("BOTTOM", bar, "TOP", 0, 6) else label:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190) end
end
craft:SetScript("OnEvent", function(_, e)
  if e == "UNIT_SPELLCAST_INTERRUPTED" or e == "UNIT_SPELLCAST_FAILED" then if label then label:Hide() end return end
  local n = repeatCount()
  if n < 2 then if label then label:Hide() end return end
  local _, _, _, s, en, _, _, _, spell = UnitCastingInfo("player")
  if not (s and en) or (FLT.IsSecret and FLT.IsSecret(s, en)) then return end
  if not label then makeLabel() end
  leftN, finishAt = n, GetTime() + n * (en - s) / 1000
  craftSpell = type(spell) == "number" and not (FLT.IsSecret and FLT.IsSecret(spell)) and spell or nil
  place(); label:Show(); told()
end)
local function craftSetup()
  craft:UnregisterAllEvents()
  if not QoL.Get("craftTimeLeft") or not UnitCastingInfo then if label then label:Hide() end return end
  for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
    pcall(craft.RegisterUnitEvent or craft.RegisterEvent, craft, e, "player")
  end
end
X.CraftSetup = craftSetup
QoL.On("craftTimeLeft", craftSetup)
QoL.On("profCdAlert", function() if FLT.InfoBar and FLT.InfoBar.CdAlert then FLT.InfoBar.CdAlert() end end)

-- Skill needed on herbs and ore veins (QoL "nodeSkillTip"; Discord leahuk, 7 votes): the tooltip of a herb / vein in the world gets "Herbalism 150 (your skill: 132)". The game gives such a tooltip only its text, so nodes are found by name:
-- the English names below, and the herbs also by their item name in the client's language (a herb's node is named like the herb).
local NODES = { Herbalism = { ["Peacebloom"] = 1, ["Silverleaf"] = 1, ["Earthroot"] = 15, ["Mageroyal"] = 50, ["Briarthorn"] = 70,
    ["Stranglekelp"] = 85, ["Bruiseweed"] = 100, ["Wild Steelbloom"] = 115, ["Grave Moss"] = 120, ["Kingsblood"] = 125,
    ["Liferoot"] = 150, ["Fadeleaf"] = 160, ["Goldthorn"] = 170, ["Khadgar's Whisker"] = 185, ["Wintersbite"] = 195,
    ["Firebloom"] = 205, ["Purple Lotus"] = 210, ["Arthas' Tears"] = 220, ["Sungrass"] = 230, ["Blindweed"] = 235,
    ["Ghost Mushroom"] = 245, ["Gromsblood"] = 250, ["Golden Sansam"] = 260, ["Dreamfoil"] = 270, ["Mountain Silversage"] = 280,
    ["Plaguebloom"] = 285, ["Icecap"] = 290, ["Black Lotus"] = 300 },
  Mining = { ["Copper Vein"] = 1, ["Tin Vein"] = 65, ["Incendicite Mineral Vein"] = 65, ["Silver Vein"] = 75,
    ["Lesser Bloodstone Deposit"] = 75, ["Iron Deposit"] = 125, ["Indurium Mineral Vein"] = 150, ["Gold Vein"] = 155,
    ["Mithril Deposit"] = 175, ["Truesilver Deposit"] = 230, ["Dark Iron Deposit"] = 230, ["Small Thorium Vein"] = 245,
    ["Rich Thorium Vein"] = 275, ["Hakkari Thorium Vein"] = 275, ["Ooze Covered Silver Vein"] = 75, ["Ooze Covered Gold Vein"] = 155,
    ["Ooze Covered Mithril Deposit"] = 175, ["Ooze Covered Truesilver Deposit"] = 230, ["Ooze Covered Thorium Vein"] = 245,
    ["Ooze Covered Rich Thorium Vein"] = 275 } }
local nodeIdx -- [name] = { prof, skill }
local function nodeIndex()
  if nodeIdx then return nodeIdx end
  nodeIdx = {}
  for prof, t in pairs(NODES) do for name, sk in pairs(t) do nodeIdx[name] = { prof, sk } end end
  -- herbs by their item's name in this client (other languages; also new Forever herbs of the guide data)
  local g = FLT.GATHER_GUIDE and FLT.GATHER_GUIDE.Herbalism
  for _, n in ipairs(g and g.nodes or {}) do
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo -- (only C_Item's in the Forever client)
    local name = get and get(n[1])
    if type(name) == "string" and not nodeIdx[name] then nodeIdx[name] = { "Herbalism", n[2] } end
  end
  return nodeIdx
end
function X.NodeSkill(text) local e = type(text) == "string" and nodeIndex()[text]; if e then return e[1], e[2] end end
-- Not on the minimap (beta15, user 04.12. 22:44, BugGrabber "attempt to index a secret string value"): the Forever client gives addons
-- the text of the minimap's tooltip only as a secret value - it cannot be read, compared or looked up (FLT.Str drops it), so there is
-- nothing to find the node by. betas 11-14 tried other hooks in vain; this is the simple way again.
local function nodeTip(tt)
  if not QoL.Get("nodeSkillTip") or tt._ofaNode then return end
  if (tt.GetUnit and tt:GetUnit()) or (tt.GetItem and tt:GetItem()) then return end
  local fs = _G[(tt:GetName() or "GameTooltip") .. "TextLeft1"]
  local text = fs and fs.GetText and FLT.Str(fs:GetText())
  if not text or text == "" then return end
  local prof, need = X.NodeSkill((text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")))
  if not prof then return end
  tt._ofaNode = true
  local mine = FLT.ProfSkill and FLT.ProfSkill(prof)
  local left = L[prof] .. " " .. need
  if not mine then tt:AddLine(left, 0.62, 0.62, 0.62)
  else
    local ok = mine >= need
    tt:AddDoubleLine(left, string.format(L["your skill: %d"], mine), ok and 0.3 or 1, ok and 1 or 0.3, 0.3, 1, 1, 1)
  end
  tt:Show()
end
X._nodeTip = nodeTip
local nodeHooked
local function nodeSetup()
  if nodeHooked or not QoL.Get("nodeSkillTip") or not (GameTooltip and GameTooltip.HookScript) then return end
  nodeHooked = true
  GameTooltip:HookScript("OnShow", function(tt) FLT.SafeCall("NodeTip", nodeTip, tt) end)
  -- 6.22.0-beta1 (Discord starlynk, seekay1: "only works for the first hover"): off the node and back while the tooltip still fades out,
  -- the game fills the shown tooltip anew - no OnShow. Its own call after every world object's tooltip comes each time
  local P, T = TooltipDataProcessor, Enum and Enum.TooltipDataType
  if P and P.AddTooltipPostCall and T and T.Object then
    P.AddTooltipPostCall(T.Object, function(tt) if tt == GameTooltip then tt._ofaNode = nil; FLT.SafeCall("NodeTip", nodeTip, tt) end end)
  end
  GameTooltip:HookScript("OnTooltipCleared", function(tt) tt._ofaNode = nil end)
  GameTooltip:HookScript("OnHide", function(tt) tt._ofaNode = nil end)
end
QoL.On("nodeSkillTip", nodeSetup)

-- Flight masters learned / not learned (Discord suggestion; user 04.12.2026: "das auch machen") ---------------------------------
-- Read whenever the flight map opens: the flight master you stand at, and every flight point the map shows as known, matched to
-- our Map Landmarks by their place in the world (or, on clients without those positions, by the zone in the point's name).
-- Kept per character in OneForAllCharDB.taxi = { known = { ["mapID:NPC"] = true }, seen = { [continent map] = true } }; a flight
-- master only counts as "not learned" once the flight map of his continent was seen. MapLandmarks.lua tints those and names the
-- state in the tooltip; QoL "flightRemind" tells you once per zone and session when you enter a zone with one you lack.
local contOf = {}
local function continent(mapID)
  local c = contOf[mapID]
  if c ~= nil then return c end
  local id, found = mapID, false
  for _ = 1, 6 do
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(id)
    if not info then break end
    if info.mapType == 2 then found = id; break end
    if not info.parentMapID or info.parentMapID == 0 then break end
    id = info.parentMapID
  end
  contOf[mapID] = found
  return found
end
local function worldPos(mapID, x, y)
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
  local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
  if ok and inst and pos then return inst, pos.x, pos.y end
end
local function myLetter()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end
local function taxiStore()
  local c = OneForAllCharDB
  if type(c) ~= "table" then return end
  if type(c.taxi) ~= "table" then c.taxi = { known = {}, seen = {} } end
  return c.taxi
end
-- true = learned, false = not learned, nil = not known yet (the flight map of that continent was never opened)
-- 6.11.0-beta35 (Discord elbarto 06.12.2026: non-druids were told to learn Moonglade): the two druid flight masters of Moonglade
-- only fly druids to their capital and are no points of the flight map - never "not learned" (no red pin, no reminder)
local DRUID_FLIGHT = { ["Bunthen Plainswind"] = true, ["Silva Fil'naveth"] = true }
function X.TaxiKnown(mapID, name)
  if DRUID_FLIGHT[name] then return nil end
  local t = OneForAllCharDB and OneForAllCharDB.taxi
  if type(t) ~= "table" then return nil end
  if t.known[mapID .. ":" .. name] then return true end
  local c = continent(mapID)
  if c and t.seen[c] then return false end
  return nil
end
local function taxiScan()
  local t, flights = taxiStore(), FLT.MAP_LANDMARKS and FLT.MAP_LANDMARKS.flight
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if not (t and flights and here) then return end
  -- 1. the flight master in front of me: by his name, else the nearest one on my map
  local npc, pos = UnitName and UnitName("npc"), C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(here, "player")
  local px, py = pos and pos.x and pos.x * 100, pos and pos.y and pos.y * 100
  local best, bestD
  for _, f in ipairs(flights) do
    if f[1] == here then
      if npc and (f[5] == npc or (FLT.Name and FLT.Name(f[5]) == npc)) then best = f; break end
      local d = px and ((f[2] - px) ^ 2 + (f[3] - py) ^ 2)
      if d and d < 25 and (not bestD or d < bestD) then best, bestD = f, d end
    end
  end
  if best then t.known[here .. ":" .. best[5]] = true end
  -- 2. every point the flight map knows
  local cont, letter = continent(here), myLetter()
  if not cont then return end
  local nodes = C_TaxiMap and C_TaxiMap.GetAllTaxiNodes and C_TaxiMap.GetAllTaxiNodes(cont)
  local UNREACH = Enum and Enum.FlightPathState and Enum.FlightPathState.Unreachable or 2
  local pts = {}
  for _, n in ipairs(type(nodes) == "table" and nodes or {}) do
    if n.state ~= UNREACH and n.position then
      local inst, wx, wy = worldPos(cont, n.position.x, n.position.y)
      if inst then pts[#pts + 1] = { inst, wx, wy } end
    end
  end
  if #pts > 0 then
    for _, f in ipairs(flights) do
      if continent(f[1]) == cont then
        local inst, wx, wy = worldPos(f[1], f[2] / 100, f[3] / 100)
        for _, p in ipairs(inst and pts or {}) do
          if p[1] == inst and (p[2] - wx) ^ 2 + (p[3] - wy) ^ 2 < 150 * 150 then t.known[f[1] .. ":" .. f[5]] = true; break end
        end
      end
    end
    t.seen[cont] = true
  elseif NumTaxiNodes and TaxiNodeName and TaxiNodeGetType then
    -- the old flight map gives only names ("Crossroads, The Barrens"): a zone with a known point counts as learned (never a
    -- wrong "not learned"; a zone with two flight masters of my side may be too kind)
    local names = {}
    for i = 1, NumTaxiNodes() do
      if TaxiNodeGetType(i) ~= "NONE" then names[#names + 1] = FLT.Str(TaxiNodeName(i)) end
    end
    if #names == 0 then return end
    for _, f in ipairs(flights) do
      if continent(f[1]) == cont and (not letter or f[4]:find(letter, 1, true)) then
        local info = C_Map.GetMapInfo(f[1])
        local zone = info and info.name
        for _, n in ipairs(zone and names or {}) do
          local part = n:match(",%s*(.+)$")
          if n:find(zone, 1, true) or (part and zone:find(part, 1, true) == 1) then t.known[f[1] .. ":" .. f[5]] = true; break end
        end
      end
    end
    t.seen[cont] = true
  end
  if FLT.MapLandmarks and FLT.MapLandmarks.Refresh then FLT.MapLandmarks.Refresh() end
end
X._taxiScan = taxiScan
local taxiTold = {}
local function taxiRemind()
  if not QoL.Get("flightRemind") or (IsInInstance and IsInInstance()) then return end
  -- not while riding a flight path (beta18, user 04.12.: "sonst bekommt man ja beim ueberfliegen immer eine meldung"): the zone you
  -- land in is looked at when the flight ends (PLAYER_CONTROL_GAINED)
  if UnitOnTaxi and UnitOnTaxi("player") then return end
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  if not here or taxiTold[here] then return end
  local letter = myLetter()
  for _, f in ipairs(FLT.MAP_LANDMARKS and FLT.MAP_LANDMARKS.flight or {}) do
    if f[1] == here and (not letter or f[4]:find(letter, 1, true)) and X.TaxiKnown(here, f[5]) == false then
      taxiTold[here] = true
      FLT.Msg(string.format(L["You have not learned the flight path of this zone yet: %s (see the world map)."], FLT.Name and FLT.Name(f[5]) or f[5]))
      return
    end
  end
end
X._taxiRemind = taxiRemind
local taxi = CreateFrame("Frame")
taxi:RegisterEvent("TAXIMAP_OPENED")
taxi:SetScript("OnEvent", function(_, event)
  if event == "TAXIMAP_OPENED" then FLT.SafeCall("Taxi", taxiScan)
  elseif C_Timer and C_Timer.After then C_Timer.After(3, function() FLT.SafeCall("Taxi", taxiRemind) end) -- (the map follows a moment later)
  else FLT.SafeCall("Taxi", taxiRemind) end
end)
local function taxiSetup()
  for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "PLAYER_CONTROL_GAINED" }) do
    if QoL.Get("flightRemind") then taxi:RegisterEvent(e) else taxi:UnregisterEvent(e) end
  end
end
QoL.On("flightRemind", taxiSetup)

-- 6.21.0-beta2, three wishes from Discord (5 votes each, user 23.12.2026) - each listens only while its switch is on -----------------
-- a warning in the middle of the screen, in the chat and as a sound (like the durability warning)
local warn
function QoL.Warn(text) warn(text) end -- (QoL/SetGuard.lua)
warn = function(text)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 1, 0.35, 0.3) end
  if FLT.Msg then FLT.Msg(text) end
  if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
end
-- "wishClean" (rhendak): an item you get leaves the wishlist of this character. Only when its number goes UP while you play (6.21.0, on by
-- default): what you had already when you logged in or put it on the list stays - a list kept as a plan, a second ring of the same kind
local wishEv = CreateFrame("Frame")
local wishHad, wishFrom = {}, 0 -- [item ID] = how many at the last look; until wishFrom it only looks (the bags fill after the login)
local function wishClean()
  if not QoL.Get("wishClean") then return end
  local w = FLT.Chars and FLT.Chars.Wishlist and FLT.CharKey and FLT.Chars.Wishlist(FLT.CharKey())
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not w or not count then return end
  local gone
  local look = GetTime() < wishFrom
  for id in pairs(wishHad) do if not w[id] then wishHad[id] = nil end end
  for id in pairs(w) do
    if type(id) == "number" then
      local n, had = count(id) or 0, wishHad[id]
      wishHad[id] = n
      if had and n > had and not look then gone = gone or {}; gone[#gone + 1] = id end
    end
  end
  for _, id in ipairs(gone or {}) do
    w[id] = nil
    if FLT.Tell then FLT.Tell("WISHLIST_CHANGED", id, false) end -- (public API event, UI/Plugins.lua)
    FLT.Msg(string.format(L["%s is off your wishlist: you have it now."], "|cffffd100" .. (FLT.ItemName and FLT.ItemName(id) or ("item " .. id)) .. "|r"))
  end
  if gone and FLT.RunTracker and FLT.RunTracker.WishChanged then FLT.SafeCall("RunTracker", FLT.RunTracker.WishChanged) end
end
X._wishClean = wishClean
wishEv:SetScript("OnEvent", function() FLT.SafeCall("Wishlist", wishClean) end)
local function wishSetup()
  if QoL.Get("wishClean") then
    wishEv:RegisterEvent("BAG_UPDATE_DELAYED"); wipe(wishHad); wishFrom = GetTime() + 5; FLT.SafeCall("Wishlist", wishClean)
    if C_Timer and C_Timer.After then C_Timer.After(4.5, function() FLT.SafeCall("Wishlist", wishClean) end) end
  else wishEv:UnregisterEvent("BAG_UPDATE_DELAYED") end
end
QoL.On("wishClean", wishSetup)

-- "fishWarn" (marc8692): combat starts with a fishing pole in the hand - not within a minute of the last cast ("if you've recently
-- fished, it should not come up"); any channel with the pole in the hand is fishing
local fishEv, lastCast = CreateFrame("Frame"), nil
local function poleInHand()
  local id = GetInventoryItemID and GetInventoryItemID("player", 16)
  local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not id or FLT.IsSecret(id) or not instant then return false end
  local _, _, _, _, _, class, sub = instant(id)
  return class == 2 and sub == 20
end
fishEv:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_DISABLED" then
    if poleInHand() and not (lastCast and GetTime() - lastCast < 60) then warn(L["You are fighting with your fishing pole!"]) end
  elseif poleInHand() then lastCast = GetTime() end
end)
X._fishEv = fishEv
local function fishSetup()
  if QoL.Get("fishWarn") then
    fishEv:RegisterEvent("PLAYER_REGEN_DISABLED")
    for _, e in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
      if fishEv.RegisterUnitEvent then fishEv:RegisterUnitEvent(e, "player") else fishEv:RegisterEvent(e) end
    end
  else fishEv:UnregisterAllEvents() end
end
QoL.On("fishWarn", fishSetup)

-- "growlWarn" (petrovafired): in a dungeon or raid with a group while the pet's Growl casts by itself: once a reminder to switch it
-- off; after leaving, when it was on in there and is off now: one to switch it on. The switch itself is the player's (protected).
local growlEv = CreateFrame("Frame")
local inside, wasOn = false, false -- wasOn: Growl was seen on in the dungeon (and the reminder shown)
-- true / false = Growl casts by itself or not; nil = no pet, no Growl on its bar or hidden by the game
local function growlOn()
  if not (GetPetActionInfo and UnitExists and UnitExists("pet")) then return nil end
  local name = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(2649)) or (GetSpellInfo and GetSpellInfo(2649)) or "Growl"
  for i = 1, NUM_PET_ACTION_SLOTS or 10 do
    local n, _, _, _, _, auto = GetPetActionInfo(i)
    if not FLT.IsSecret(n, auto) and n and n == name then return auto and true or false end
  end
end
local function growlLook()
  if not QoL.Get("growlWarn") then return end
  local on = growlOn()
  if on == nil then return end -- (the pet is not out yet: UNIT_PET looks again)
  if inside then
    if not (IsInGroup and IsInGroup()) then return end
    if on and not wasOn then wasOn = true; warn(L["Your pet's Growl is on - switch it off in the dungeon."]) end
  elseif wasOn then
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end -- (on the way back to the body: the run goes on)
    wasOn = false
    if not on then warn(L["Your pet's Growl is still off - switch it on again."]) end
  end
end
local growlPending = false
local function growlWhere()
  local isIn, kind = false, nil
  if IsInInstance then isIn, kind = IsInInstance() end
  inside = isIn and (kind == "party" or kind == "raid") or false
  if inside then growlEv:RegisterEvent("PET_BAR_UPDATE") else growlEv:UnregisterEvent("PET_BAR_UPDATE") end -- (switched there)
end
growlEv:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" then growlWhere() end
  if growlPending then return end
  growlPending = true
  C_Timer.After(4, function() growlPending = false; FLT.SafeCall("Growl", growlLook) end) -- (the pet and its bar follow a moment later)
end)
X._growl = { ev = growlEv, look = growlLook }
local function growlSetup()
  local cls = UnitClass and select(2, UnitClass("player"))
  if QoL.Get("growlWarn") and cls == "HUNTER" then
    growlEv:RegisterEvent("PLAYER_ENTERING_WORLD")
    if growlEv.RegisterUnitEvent then growlEv:RegisterUnitEvent("UNIT_PET", "player") else growlEv:RegisterEvent("UNIT_PET") end
    growlWhere(); if inside then growlLook() end -- (switched on in the middle of a dungeon)
  else growlEv:UnregisterAllEvents() end
end
QoL.On("growlWarn", growlSetup)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() FLT.SafeCall("QoLExtras", wishSetup); FLT.SafeCall("QoLExtras", fishSetup); FLT.SafeCall("QoLExtras", growlSetup); FLT.SafeCall("QoLExtras", fadeSetup); FLT.SafeCall("QoLExtras", craftSetup); FLT.SafeCall("QoLExtras", nodeSetup); FLT.SafeCall("QoLExtras", taxiSetup) end)
