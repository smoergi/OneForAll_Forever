local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local UI = FLT.UI
local unpack = unpack or table.unpack

-- Quality of Life "Collect minimap buttons": the minimap buttons of other addons
-- move into one bar that opens from a free floating "1" button. The button is
-- not tied to the minimap and can be dragged anywhere. Switching it off puts
-- every button back where it was. Blizzard's own minimap elements (tracking,
-- mail, calendar, zoom ...) and map pins are left alone.
-- Setting: QoL "mmCollect"; position: OneForAllDB.qol.mmCollectPos.
-- Shift + Alt + drag in the bar (6.9.0-beta5; Alt since beta9, user 04.12.: "manche button haben shift klick schon belegt"), user 03.12.: "die button zu verschieben ... per drag mit gedrueckter UMSCHALT taste ...
-- einzelne button ... wieder an der minimap zu verankern"): reorders (OneForAllDB.qol.mmOrder = names); dropped outside the
-- bar a button goes back to the minimap and stays there (OneForAllDB.qol.mmKeep[name]); Quality of Life brings it back.

local collector, bar
local collected = {}   -- frame -> saved state while it sits in the bar
local hooked = {}      -- frames that already have our OnShow/OnHide hooks
local PER_ROW = 8
local SLOT = 34
local PAD = 6      -- left / right
local PADY = 4     -- top / bottom: one row is exactly as high as the 42 px button
local SCALE = 0.9  -- button and bar 10 % smaller than designed (user 16.10.)

-- the real methods, taken from a plain frame (collected buttons get no-op
-- SetPoint/ClearAllPoints so their own addon cannot pull them back)
local probe = CreateFrame("Frame")
local realSetPoint, realClearAllPoints = probe.SetPoint, probe.ClearAllPoints
-- also parent, strata and level (6.2.11-beta23, Discord chezzo 17.11.: WIM's own button calls SetParent(Minimap),
-- SetFrameStrata and SetFrameLevel in its UpdatePosition - on start and on every drag - and left the bar)
local realSetParent, realSetStrata, realSetLevel = probe.SetParent, probe.SetFrameStrata, probe.SetFrameLevel
-- and the alpha (6.4.0-beta6, Discord fleonard 28.11. with his fix: many icons were blank in the bar - buttons that fade
-- themselves out next to the minimap, e.g. LibDBIcon's "show on mouseover", set their alpha to 0 and stayed invisible there)
local realSetAlpha = probe.SetAlpha
local function noop() end

-- names of Blizzard minimap parts and of map pins, never collected
local SKIP_PREFIX = {
  "MiniMap", "Minimap", "GameTimeFrame", "TimeManager", "QueueStatus", "GarrisonLandingPage",
  "ExpansionLandingPage", "LFGMinimap", "BattlefieldMinimap", "AddonCompartment", "HelpOpenWeb",
  "FeedbackUIButton", "OneForAll",
}
-- "^TTMinimapButton": TomTom's waypoint pins on the minimap (6.2.5, Discord franknol 10.11.: a waypoint landed in our bar)
local SKIP_WORD = { "Pin", "Questie", "HandyNotes", "GatherMate", "TomTom", "^TTMinimapButton", "Arrow", "Ping", "Blip", "Node",
  "Icon%d+$" }

local function qol() return FLT.QoL end
local function enabled() return qol() and qol().Get("mmCollect") and true or false end
local function db()
  if type(OneForAllDB) ~= "table" then return nil end
  OneForAllDB.qol = OneForAllDB.qol or {}
  return OneForAllDB.qol
end

local function keepDB() local d = db(); return d and d.mmKeep end

local function isCandidate(f)
  if not f or collected[f] or f == collector or f == bar then return false end
  if f.IsForbidden and f:IsForbidden() then return false end
  local name = f.GetName and f:GetName()
  if type(name) ~= "string" or name == "" then return false end
  local keep = keepDB(); if keep and keep[name] then return false end -- the player put it back on the minimap
  if name == "LibDBIcon10_OneForAll" then return false end -- our own (Minimap.lua, with Leatrix Plus)
  if name:find("^LibDBIcon10_") then return true end
  -- D4Lib buttons (MapUtils, ImproveAny ... by D4KiR): "MinimapButton_D4Lib_LibDBIcon_<name>"; they start with
  -- "Minimap" and fell through SKIP_PREFIX (user 25.10.)
  if name:find("^MinimapButton_") and name:find("LibDBIcon", 1, true) then return true end
  -- 6.14.0-beta18 (Discord dodgyrog3783 09.12.: "several add-on buttons remain around the minimap" - SKIP_PREFIX dropped every frame
  -- named "Minimap..." / "MiniMap..."): such a name is Blizzard's own part only when the game made its global (issecurevariable);
  -- an addon's button with that name is a candidate like any other
  local mmName = name:sub(1, 7) == "Minimap" or name:sub(1, 7) == "MiniMap"
  if mmName and issecurevariable and not issecurevariable(name) then mmName = "addon" end
  for _, p in ipairs(SKIP_PREFIX) do
    if name:sub(1, #p) == p and not (mmName == "addon" and (p == "Minimap" or p == "MiniMap")) then return false end
  end
  for _, w in ipairs(SKIP_WORD) do if name:find(w) then return false end end
  local clickable = (f.IsObjectType and f:IsObjectType("Button"))
    or (f.HasScript and f:HasScript("OnMouseUp") and f:GetScript("OnMouseUp"))
  if not clickable then return false end
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  if w < 18 or w > 48 or h < 18 or h > 48 or math.abs(w - h) > 10 then return false end
  return true
end

-- the player's order first (names in OneForAllDB.qol.mmOrder), the rest by name behind it
local orderIdx = {}
local function sortedFrames()
  local list = {}
  for f in pairs(collected) do list[#list + 1] = f end
  wipe(orderIdx)
  local d = db()
  for i, n in ipairs(d and d.mmOrder or {}) do orderIdx[n] = i end
  table.sort(list, function(a, b)
    local na, nb = a:GetName() or "", b:GetName() or ""
    local ia, ib = orderIdx[na] or 10000, orderIdx[nb] or 10000
    if ia ~= ib then return ia < ib end
    return na < nb
  end)
  return list
end

local layout -- below

local function hookFrame(f)
  if hooked[f] or not f.HookScript then return end
  hooked[f] = true
  f:HookScript("OnShow", function() if collected[f] then realSetAlpha(f, 1); layout() end end)
  f:HookScript("OnHide", function() if collected[f] then layout() end end)
  if f.HasScript and f:HasScript("OnDragStop") then
    f:HookScript("OnDragStop", function() if collected[f] then layout() end end)
  end
end

-- fade-out animations (6.18.0-beta10, Discord gonzohearth 13.12. / mr.fps 17.12.2026: "my whole top row disappears after a few
-- seconds"): LibDBIcon's "show on mouseover" fades its buttons with an Alpha animation when the mouse leaves the minimap - that goes
-- past SetAlpha. Such an animation is stopped while the button sits in the bar (other animations, a glow or a pulse, stay)
local hookedAG = {}
local function stopFades(f)
  if not f.GetAnimationGroups then return end
  for _, ag in ipairs({ f:GetAnimationGroups() }) do
    local fades = false
    for _, a in ipairs(ag.GetAnimations and { ag:GetAnimations() } or {}) do
      if a.GetObjectType and a:GetObjectType() == "Alpha" and a.GetToAlpha and (a:GetToAlpha() or 1) < ((a.GetFromAlpha and a:GetFromAlpha()) or 1) then
        fades = true
      end
    end
    if fades then
      if ag.IsPlaying and ag:IsPlaying() then ag:Stop() end
      if not hookedAG[ag] and hooksecurefunc then
        hookedAG[ag] = true
        hooksecurefunc(ag, "Play", function(self) if collected[f] then self:Stop(); realSetAlpha(f, 1) end end)
      end
    end
  end
end
FLT._mmcStopFades = stopFades -- (tests)

local function collect(f)
  local s = { parent = f:GetParent(), scale = f:GetScale(), strata = f:GetFrameStrata(), level = f:GetFrameLevel(),
    alpha = f.GetAlpha and f:GetAlpha() or 1, points = {} }
  -- many buttons (LibDBIcon) fix strata and level; unfix them while they sit in the bar
  if f.IsFrameStrataFixed and f.SetFixedFrameStrata then s.fixedStrata = f:IsFrameStrataFixed(); f:SetFixedFrameStrata(false) end
  if f.IsFrameLevelFixed and f.SetFixedFrameLevel then s.fixedLevel = f:IsFrameLevelFixed(); f:SetFixedFrameLevel(false) end
  for i = 1, (f:GetNumPoints() or 0) do s.points[i] = { f:GetPoint(i) } end
  collected[f] = s
  f.SetPoint, f.ClearAllPoints = noop, noop
  f.SetParent, f.SetFrameStrata, f.SetFrameLevel, f.SetAlpha = noop, noop, noop, noop
  realSetParent(f, bar)
  realSetStrata(f, "MEDIUM"); realSetLevel(f, math.max(bar:GetFrameLevel() + 5, f:GetFrameLevel() or 0))
  realSetAlpha(f, 1)
  local size = math.max(f:GetWidth() or 31, f:GetHeight() or 31)
  f:SetScale(size > 0 and math.min(1, 31 / size) or 1)
  hookFrame(f)
  stopFades(f)
end

local function release(f)
  local s = collected[f]; if not s then return end
  collected[f] = nil
  f.SetPoint, f.ClearAllPoints = nil, nil
  f.SetParent, f.SetFrameStrata, f.SetFrameLevel, f.SetAlpha = nil, nil, nil, nil
  f:SetParent(s.parent or Minimap)
  f:SetScale(s.scale or 1)
  f:SetAlpha(s.alpha or 1)
  if s.strata then f:SetFrameStrata(s.strata) end
  if s.level then f:SetFrameLevel(s.level) end
  if s.fixedStrata then f:SetFixedFrameStrata(true) end
  if s.fixedLevel then f:SetFixedFrameLevel(true) end
  f:ClearAllPoints()
  for _, p in ipairs(s.points) do pcall(f.SetPoint, f, unpack(p)) end
end

-- the children of one frame; nil when there are too many to hand back (6.8.0-beta17, Discord aranud87 02.12.: "stack overflow"
-- at {Minimap:GetChildren()} - map pin addons can put thousands of pins on the minimap)
local function childrenOf(parent)
  local ok, list = pcall(function() return { parent:GetChildren() } end)
  return ok and list or nil
end

local function scan()
  if not enabled() or not bar then return end
  local found = false
  for _, parent in ipairs({ Minimap, MinimapBackdrop, MinimapCluster }) do
    if type(parent) == "table" and parent.GetChildren then
      for _, f in ipairs(childrenOf(parent) or {}) do
        if isCandidate(f) then collect(f); found = true end
      end
    end
  end
  -- LibDBIcon's own list: its buttons are found even when they no longer sit on the minimap (or the minimap has too many children)
  local ldb = LibStub and LibStub("LibDBIcon-1.0", true)
  if ldb and type(ldb.objects) == "table" then
    for _, f in pairs(ldb.objects) do
      if type(f) == "table" and isCandidate(f) then collect(f); found = true end
    end
  end
  if found then layout() end
end

local drag, dragGap -- the button being dragged and the slot it would land in
local shownList = {}
layout = function()
  if not bar then return end
  local list = shownList
  wipe(list)
  for _, f in ipairs(sortedFrames()) do if f:IsShown() then realSetAlpha(f, 1); list[#list + 1] = f end end
  local n = #list
  local dir = qol() and qol().Get("mmDir") or "auto"
  local vertical = dir == "top" or dir == "bottom"
  -- opening up or down: one column, otherwise rows of PER_ROW
  local perLine = PER_ROW
  local cols = math.max(1, math.min(perLine, n))
  local rows = math.max(1, math.ceil(n / perLine))
  if vertical then cols, rows = rows, cols end
  bar:SetSize(cols * SLOT + PAD * 2, rows * SLOT + PADY * 2)
  bar.empty:SetShown(n == 0)
  if n == 0 then bar:SetSize(220, 42) end
  -- open towards the middle of the screen
  local cx, cy = collector:GetCenter()
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  local left = cx and sw and cx > sw / 2
  local down = cy and sh and cy > sh / 2
  realClearAllPoints(bar)
  if dir == "top" then realSetPoint(bar, "BOTTOM", collector, "TOP", 0, 4)
  elseif dir == "bottom" then realSetPoint(bar, "TOP", collector, "BOTTOM", 0, -4)
  else
    if dir == "left" then left = true elseif dir == "right" then left = false end
    local vp = rows == 1 and "" or (down and "TOP" or "BOTTOM")
    if left then realSetPoint(bar, vp .. "RIGHT", collector, vp .. "LEFT", -4, 0)
    else realSetPoint(bar, vp .. "LEFT", collector, vp .. "RIGHT", 4, 0) end
  end
  bar.vertical = vertical
  local slot = 0
  for _, f in ipairs(list) do
    if f ~= drag then -- (the dragged one follows the mouse; the others leave its gap free)
      slot = slot + 1
      if drag and dragGap and slot == dragGap then slot = slot + 1 end
      local col, row = (slot - 1) % PER_ROW, math.floor((slot - 1) / PER_ROW)
      if vertical then col, row = row, col end
      local sc = f:GetScale() or 1
      realClearAllPoints(f)
      realSetPoint(f, "CENTER", bar, "TOPLEFT", (PAD + col * SLOT + SLOT / 2) / sc, -(PADY + row * SLOT + SLOT / 2) / sc)
    end
  end
end

-- Shift + drag ---------------------------------------------------------------------------------------------------------------
local mover -- a see-through layer over the bar, shown only while Shift is held and the bar is open
local function slotUnderMouse()
  local x, y = GetCursorPosition()
  local s = bar:GetEffectiveScale()
  local l, t = bar:GetLeft(), bar:GetTop()
  if not (x and l and t and s and s > 0) then return 1 end
  local col = math.floor((x / s - l - PAD) / SLOT)
  local row = math.floor((t - y / s - PADY) / SLOT)
  if bar.vertical then col, row = row, col end
  col = math.max(0, math.min(PER_ROW - 1, col)); row = math.max(0, row)
  return math.max(1, math.min(#shownList, row * PER_ROW + col + 1))
end
-- the button whose middle is nearest to the mouse, measured on the screen (6.9.0-beta7, user 04.12.: still the neighbour with the
-- grid of beta6 / the frames' own mouse-over of beta5); what was picked is kept for /ofa buttons
local lastPick
local function buttonUnderMouse()
  if not bar:IsMouseOver() then return nil end
  local x, y = GetCursorPosition()
  local best, bestD
  local info = {}
  for i, f in ipairs(shownList) do
    local cx, cy = f:GetCenter()
    local e = f:GetEffectiveScale() or 1
    if cx and cy then
      cx, cy = cx * e, cy * e
      local d = (cx - x) ^ 2 + (cy - y) ^ 2
      if not bestD or d < bestD then best, bestD = f, d end
      info[#info + 1] = ("%d %s %.0f,%.0f"):format(i, tostring(f:GetName()), cx, cy)
    end
  end
  lastPick = ("cursor %.0f,%.0f, grid slot %d, picked %s | %s"):format(x or 0, y or 0, slotUnderMouse(), best and tostring(best:GetName()) or "-",
    table.concat(info, "; "))
  return best
end
local function niceName(name)
  return (tostring(name or "?"):gsub("^LibDBIcon10_", ""):gsub("^MinimapButton_D4Lib_LibDBIcon_", ""):gsub("MinimapButton$", ""):gsub("_", " "))
end
FLT.MinimapCollectorName = niceName
local function followMouse()
  if not drag then return end
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  local sc = drag:GetEffectiveScale() / s
  realClearAllPoints(drag)
  realSetPoint(drag, "CENTER", UIParent, "BOTTOMLEFT", x / s / sc, y / s / sc)
  local inside = bar:IsMouseOver(10, -10, -10, 10)
  local gap = inside and slotUnderMouse() or nil
  if gap ~= dragGap then dragGap = gap; layout() end
  realSetAlpha(drag, inside and 1 or 0.6)
end
local function dropDrag()
  local f = drag; if not f then return end
  local gap = dragGap
  drag, dragGap = nil, nil
  if mover then mover:SetScript("OnUpdate", nil) end
  realSetLevel(f, math.max(bar:GetFrameLevel() + 5, 1)); realSetAlpha(f, 1)
  local d = db()
  if not gap then
    -- out of the bar: back to the minimap, and kept there
    local name = f:GetName()
    if d and name then d.mmKeep = d.mmKeep or {}; d.mmKeep[name] = true end
    release(f)
    if FLT.Msg then FLT.Msg(string.format(L["%s is back on the minimap. Quality of Life > Minimap brings it back into the bar."], niceName(name))) end
  elseif d then
    -- the new order: the shown buttons without it, it at the gap; hidden ones keep their place behind
    local order = {}
    for _, b in ipairs(shownList) do if b ~= f then order[#order + 1] = b:GetName() end end
    table.insert(order, math.min(gap, #order + 1), f:GetName())
    for _, b in ipairs(sortedFrames()) do if not b:IsShown() then order[#order + 1] = b:GetName() end end
    d.mmOrder = order
  end
  layout()
end
local function moverShown()
  if not mover then return end
  local on = bar:IsShown() and IsShiftKeyDown and IsShiftKeyDown() and IsAltKeyDown and IsAltKeyDown() and true or false
  if drag then on = true end -- (Shift let go while dragging: the drag goes on until the drop)
  mover:SetShown(on)
end
local function createMover()
  mover = CreateFrame("Button", nil, bar)
  mover:SetAllPoints(bar); mover:SetFrameStrata("HIGH"); mover:Hide()
  mover:RegisterForDrag("LeftButton"); mover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- the button is taken where the mouse button went DOWN (6.9.0-beta8, user's /ofa buttons line 04.12.: the buttons are only ~20 px
  -- wide on screen, and the game starts a drag only after the mouse moved a bit - by then the cursor was over the neighbour)
  local downOn
  mover:SetScript("OnMouseDown", function(_, mouse) downOn = mouse == "LeftButton" and buttonUnderMouse() or nil end)
  mover:SetScript("OnDragStart", function()
    local f = downOn or buttonUnderMouse(); downOn = nil
    if not f then return end
    drag, dragGap = f, slotUnderMouse()
    realSetLevel(f, bar:GetFrameLevel() + 40)
    mover:SetScript("OnUpdate", followMouse)
    layout()
  end)
  mover:SetScript("OnDragStop", function() dropDrag(); moverShown() end)
  -- a Shift-click still reaches the button below (some addons use it)
  mover:SetScript("OnClick", function(_, mouse)
    if drag then return end
    local f = downOn or buttonUnderMouse(); downOn = nil
    if f and f.Click and f.IsObjectType and f:IsObjectType("Button") then pcall(f.Click, f, mouse) end
  end)
  mover:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L["Shift + Alt + drag: move a button"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Drop it outside the bar to put it back on the minimap."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  mover:SetScript("OnLeave", function() GameTooltip:Hide() end)
  mover:SetScript("OnHide", function() GameTooltip:Hide(); if drag then dropDrag() end end)
  -- Shift pressed / let go: only listened to while the bar is open
  bar:HookScript("OnShow", function() bar:RegisterEvent("MODIFIER_STATE_CHANGED"); moverShown() end)
  bar:HookScript("OnHide", function() bar:UnregisterEvent("MODIFIER_STATE_CHANGED"); if drag then dropDrag() end; mover:Hide() end)
  bar:SetScript("OnEvent", function() moverShown() end)
end

FLT._mmc = { sorted = function() return sortedFrames() end, drop = function(f, gap) layout(); drag, dragGap = f, gap; dropDrag() end } -- (tests)

-- the buttons kept on the minimap (Quality of Life): their names, and back into the bar
function FLT.MinimapCollectorKept()
  local out = {}
  for name in pairs(keepDB() or {}) do out[#out + 1] = name end
  table.sort(out)
  return out
end
function FLT.MinimapCollectorUnkeep(name)
  local d = db(); local keep = d and d.mmKeep
  if not keep then return end
  if name then keep[name] = nil else wipe(keep) end
  if next(keep) == nil then d.mmKeep = nil end
  if enabled() and bar then scan(); layout() end
end

local function savePos()
  local d = db(); if not d or not collector then return end
  local p, _, rp, x, y = collector:GetPoint(1)
  d.mmCollectPos = { p, rp, x, y, SCALE } -- offsets are in the button's scale
end

local function placeCollector()
  local d = db()
  local pos = d and d.mmCollectPos
  collector:ClearAllPoints()
  -- positions saved before 5.6.2 were taken at scale 1: same place on screen at the new scale
  local k = (pos and pos[5]) and 1 or (1 / SCALE)
  if pos and pos[1] then collector:SetPoint(pos[1], UIParent, pos[2] or pos[1], (pos[3] or 0) * k, (pos[4] or 0) * k)
  else collector:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -232, -36) end
end

-- closes by itself (6.5.0, Discord netzero / lorixaine: "fade away or close after 5-10 seconds"): QoL "mmAutoClose" seconds
-- without the mouse on the bar or the button (0 = stays open); a 1 s check only while the bar is open
local idleTicker
local function watchIdle()
  if idleTicker then idleTicker:Cancel(); idleTicker = nil end
  local secs = tonumber(qol() and qol().Get("mmAutoClose")) or 0
  if secs <= 0 or not (C_Timer and C_Timer.NewTicker) then return end
  local idle = 0
  idleTicker = C_Timer.NewTicker(1, function()
    if not bar:IsShown() then idleTicker:Cancel(); idleTicker = nil; return end
    if bar:IsMouseOver() or (collector and collector:IsMouseOver()) then idle = 0 else idle = idle + 1 end
    if idle >= secs then bar:Hide() end
  end)
end
local function toggleBar()
  if bar:IsShown() then bar:Hide(); return end
  scan(); layout(); bar:Show(); watchIdle()
end

local function create()
  if collector then return end
  collector = CreateFrame("Button", "OneForAllMinimapCollector", UIParent)
  collector:SetSize(34, 42); collector:SetScale(SCALE) -- the card logo (5.7.3, user 26.10.)
  collector:SetFrameStrata("MEDIUM"); collector:SetFrameLevel(20)
  collector:SetMovable(true); collector:SetClampedToScreen(true)
  collector:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  collector:RegisterForDrag("LeftButton")
  -- soft round shadow around the gold ring
  -- the card logo in the chosen color (QoL "logoColor"); the picture sits in the middle 46 of 64 pixels
  local icon = collector:CreateTexture(nil, "ARTWORK"); icon:SetAllPoints()
  icon:SetTexture(FLT.LogoTexture and FLT.LogoTexture("card") or (UI.ASSET_ROOT .. "logo_card_teal")); icon:SetTexCoord(9 / 64, 55 / 64, 0, 1)
  if FLT.TintLogo then FLT.TintLogo(icon) end
  FLT.collectorIcon = icon
  local hi = collector:CreateTexture(nil, "HIGHLIGHT"); hi:SetAllPoints()
  hi:SetTexture(icon:GetTexture() or (UI.ASSET_ROOT .. "logo_card_teal")); hi:SetTexCoord(9 / 64, 55 / 64, 0, 1); hi:SetBlendMode("ADD"); hi:SetAlpha(0.3)
  if FLT.TintLogo then FLT.TintLogo(hi) end
  FLT.collectorHi = hi
  if FLT.ApplyLogoSize then FLT.ApplyLogoSize() end -- QoL "logoSize" (Minimap.lua)

  bar = CreateFrame("Frame", "OneForAllMinimapCollectorBar", UIParent)
  -- MEDIUM like LibDBIcon buttons (their strata/level may be fixed), low level so they draw on top
  bar:SetFrameStrata("MEDIUM"); bar:SetFrameLevel(2); bar:SetClampedToScreen(true); bar:EnableMouse(true); bar:Hide()
  bar:SetScale(SCALE)
  -- smooth gold rim like the ring of the OneForAll button, dark inside
  if UI.RoundRect then
    UI.RoundRect(bar, bar, "BACKGROUND", 0, 10, 0, 0.95, 0.76, 0.32, 1)     -- thin gold rim
    UI.RoundRect(bar, bar, "BACKGROUND", 1, 9, 1.5, 0.06, 0.05, 0.04, 0.97) -- dark inside
  else
    UI.FramedPanel(bar)
  end
  bar.empty = FLT.NewFS(bar, nil, "OVERLAY", "GameFontDisableSmall"); bar.empty:SetPoint("CENTER")
  bar.empty:SetText(L["No minimap buttons of other addons found."])
  createMover()

  collector:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
      if IsShiftKeyDown and IsShiftKeyDown() then if FLT.CraftList then FLT.CraftList.Toggle() end -- user 24.10.
      elseif IsAltKeyDown and IsAltKeyDown() then if FLT.SkillUp and FLT.SkillUp.ToggleLastGuide then FLT.SkillUp.ToggleLastGuide() end
      elseif FLT.ToggleUI then FLT:ToggleUI() end
      return
    end
    toggleBar()
  end)
  collector:SetScript("OnDragStart", function(self) if bar:IsShown() then bar:Hide() end; self:StartMoving() end)
  collector:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos() end)
  collector:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(FLT.DISPLAY_NAME or "OneForAll", 1, 0.82, 0)
    GameTooltip:AddLine(L["Left-click: Minimap buttons"], 1, 1, 1)
    GameTooltip:AddLine(L["Right-click: Open / close OneForAll"], 1, 1, 1)
    GameTooltip:AddLine(L["Shift-right-click: Crafting List"], 1, 1, 1)
    GameTooltip:AddLine(L["Alt-right-click: last Skill-Up guide"], 1, 1, 1)
    GameTooltip:AddLine(L["Drag: Move"], 0.75, 0.75, 0.75)
    GameTooltip:AddLine(L["In the bar: Shift + Alt + drag moves a button, dropped outside it goes back to the minimap."], 0.75, 0.75, 0.75, true)
    GameTooltip:Show()
  end)
  collector:SetScript("OnLeave", function() GameTooltip:Hide() end)
  placeCollector()
end

-- switch on / off (also called after login and when our own minimap button is made)
function FLT.MinimapCollectorRefresh()
  local own = FLT.minimapButton
  local ldbi = FLT.ldbIcon -- the LibDBIcon button for Leatrix Plus (Minimap.lua): replaces ours
  if enabled() then
    create()
    collector:Show()
    if own then own:Hide() end
    if ldbi then pcall(ldbi.Hide, ldbi, "OneForAll") end
    scan()
  else
    if bar then bar:Hide() end
    if collector then collector:Hide() end
    for _, f in ipairs(sortedFrames()) do release(f) end
    -- QoL "mmHide" (5.7.3, user 23.10., off by default): no button of ours at the minimap; OneForAll stays
    -- reachable from the game's AddOns list at the minimap and /ofa. With the collector on, its button stays.
    local show = not (qol() and qol().Get("mmHide"))
    if ldbi then
      if own then own:Hide() end
      pcall(show and ldbi.Show or ldbi.Hide, ldbi, "OneForAll")
    elseif own then own:SetShown(show) end
  end
end

-- /ofa buttons: what the collector found (for bug reports)
function FLT.PrintMinimapCollector()
  local say = FLT.Msg or print
  if not bar then say(L["Minimap button collector is off."]); return end
  say(("Collector bar: strata %s, level %d, shown %s"):format(bar:GetFrameStrata(), bar:GetFrameLevel(), tostring(bar:IsShown())))
  if lastPick then say("Last Shift-drag: " .. lastPick) end
  for _, f in ipairs(sortedFrames()) do
    local p, _, _, x, y = f:GetPoint(1)
    say(("  %s: shown %s, alpha %.2f, strata %s, level %d, scale %.2f, point %s %.0f %.0f, parent ok %s"):format(
      f:GetName() or "?", tostring(f:IsShown()), f:GetAlpha() or 0, f:GetFrameStrata() or "?", f:GetFrameLevel() or 0,
      f:GetScale() or 0, tostring(p), x or 0, y or 0, tostring(f:GetParent() == bar)))
  end
end

function FLT.ResetMinimapCollector()
  local d = db(); if d then d.mmCollectPos = nil end
  if collector then placeCollector(); if bar:IsShown() then layout() end end
end

-- buttons of other addons appear at different times after login: look again a few times
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
local pending = false
local function onEventSafe(_, event)
  if event == "PLAYER_LOGIN" then
    if C_Timer and C_Timer.After then
      C_Timer.After(1, FLT.MinimapCollectorRefresh)
      C_Timer.After(5, scan)
      C_Timer.After(15, scan)
    else
      FLT.MinimapCollectorRefresh()
    end
  elseif event == "ADDON_LOADED" and enabled() and collector and not pending and C_Timer and C_Timer.After then
    pending = true
    C_Timer.After(2, function() pending = false; scan() end)
  end
end
ev:SetScript("OnEvent", function(...) FLT.SafeCall("Collector", onEventSafe, ...) end)

if FLT.QoL and FLT.QoL.On then
  FLT.QoL.On("mmCollect", FLT.MinimapCollectorRefresh); FLT.QoL.On("mmHide", FLT.MinimapCollectorRefresh)
  FLT.QoL.On("mmDir", function() if bar and bar:IsShown() then layout() end end)
end
