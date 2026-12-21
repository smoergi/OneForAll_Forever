local ADDON, FLT = ...
-- 6.12.0-beta25 (user 08.12.2026: "das loot roll fenster die gleiche funktionalitaet mit dem anheften und losloesen ... wie das
-- questfenster. Zudem sollte man beide auch unten und oben am tracker anheften koennen ... jedes modul an ein anderes anheften ...
-- irgendwo ein Plussymbol + ... um module einzublenden"): the modules of the dungeon tracker (the loot rolls, the quests) share one
-- way to hang on it. A module is docked to the tracker or to another module at one of four sides (left, right, top, bottom), or it
-- stands free where the player dropped it. Dragging it shows a gold line at the edge it would snap to. Saved per module in the
-- tracker's settings (dock[name] = { to, side, x, y }). Nothing runs here unless a module is dragged or sized.
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local D = {}
FLT.TrackerDock = D

local SNAP, GAP = 26, 2
local DEFAULT = { quests = { to = "tracker", side = "R" }, rolls = { to = "tracker", side = "B" } }
local mods, order = {}, {} -- name -> { name, panel, owner, title, isOn, toggle, grip, side }
local function cfg() return FLT.RunTracker and FLT.RunTracker.Cfg and FLT.RunTracker.Cfg() or {} end

local function state(name)
  local c = cfg()
  if type(c.dock) ~= "table" then c.dock = {} end
  local s = c.dock[name]
  if type(s) ~= "table" then
    local def = DEFAULT[name] or DEFAULT.quests
    s = { to = def.to, side = def.side }
    if name == "quests" then -- (the keys of beta22, when only the quests could be moved)
      if type(c.questsPos) == "table" then s.to, s.side, s.x, s.y = nil, nil, tonumber(c.questsPos[1]), tonumber(c.questsPos[2])
      elseif c.questsSide == "L" then s.side = "L" end
      c.questsPos, c.questsSide = nil, nil
    end
    c.dock[name] = s
  end
  return s
end
D.State = state

-- which side of a frame a dropped module docks to: its edge within snap of the frame's edge while the two overlap along that
-- edge; the nearest one wins. Returns side ("R" / "L" / "B" / "T") and the distance, or nil. All values in screen pixels.
function D.Side(pl, pr, pt, pb, fl, fr, ft, fb, snap)
  if not (pl and pr and pt and pb and fl and fr and ft and fb) then return nil end
  local best, bd
  local function try(side, dist) if dist <= snap and (not bd or dist < bd) then best, bd = side, dist end end
  if pb <= ft and pt >= fb then try("R", math.abs(pl - fr)); try("L", math.abs(pr - fl)) end
  if pl <= fr and pr >= fl then try("B", math.abs(pt - fb)); try("T", math.abs(pb - ft)) end
  return best, bd
end

local function shown(name) local m = mods[name]; return m and m.panel:IsShown() end
-- what a module really hangs on: "tracker" or a shown module, and the side; nil = free. A hidden module passes on what it hangs on.
local function resolve(name)
  local s = state(name)
  local to, guard = s.to, 0
  if not to then return nil end
  while to ~= "tracker" and guard < 4 do
    if to ~= name and shown(to) then return to, s.side end
    local ts = mods[to] and state(to)
    to = ts and ts.to or "tracker"
    guard = guard + 1
  end
  return "tracker", s.side
end
D._resolve = resolve -- tests
local function frameOf(name, to) return to == "tracker" and mods[name].owner or mods[to].panel end
local function rect(f)
  local s = f:GetEffectiveScale() or 1
  local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if not (l and r and t and b) then return nil end
  return l * s, r * s, t * s, b * s
end

function D.Place(name)
  local m = mods[name]
  if not m then return end
  local p, s = m.panel, state(name)
  p:ClearAllPoints()
  local to, side = resolve(name)
  if not to then
    p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x or 0, s.y or 0)
    side = nil
  else
    local t = frameOf(name, to)
    -- no room on that side of the screen: the other side
    local l, r, top, b = rect(t)
    local ps = p:GetEffectiveScale() or 1
    local w, h = (p:GetWidth() or 0) * ps, (p:GetHeight() or 0) * ps
    local sw = (UIParent:GetRight() or 0) * (UIParent:GetEffectiveScale() or 1)
    local sh = (UIParent:GetTop() or 0) * (UIParent:GetEffectiveScale() or 1)
    if l and sw > 0 and sh > 0 then
      if side == "R" and r + w > sw and l - w >= 0 then side = "L"
      elseif side == "L" and l - w < 0 and r + w <= sw then side = "R"
      elseif side == "B" and b - h < 0 and top + h <= sh then side = "T"
      elseif side == "T" and top + h > sh and b - h >= 0 then side = "B" end
    end
    if side == "L" then p:SetPoint("TOPRIGHT", t, "TOPLEFT", -GAP, 0)
    elseif side == "B" then p:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -GAP)
    elseif side == "T" then p:SetPoint("BOTTOMLEFT", t, "TOPLEFT", 0, GAP)
    else side = "R"; p:SetPoint("TOPLEFT", t, "TOPRIGHT", GAP, 0) end
  end
  m.side = side
  if m.grip then -- the height grip sits at the edge that moves (the top one when the module hangs above something)
    m.grip:ClearAllPoints(); m.grip:SetPoint(side == "T" and "TOP" or "BOTTOM", 0, side == "T" and -1 or 1)
  end
end
function D.PlaceAll() for _, name in ipairs(order) do D.Place(name) end end

-- where a dragged module would dock now: to, side
local function nearest(name)
  local m = mods[name]
  local pl, pr, pt, pb = rect(m.panel)
  if not pl then return nil end
  local snap = SNAP * (m.owner:GetEffectiveScale() or 1)
  local bestTo, bestSide, bd
  local function try(to, f)
    local fl, fr, ft, fb = rect(f)
    local side, dist = D.Side(pl, pr, pt, pb, fl, fr, ft, fb, snap)
    if side and (not bd or dist < bd) then bestTo, bestSide, bd = to, side, dist end
  end
  try("tracker", m.owner)
  for _, n in ipairs(order) do
    if n ~= name and shown(n) and state(n).to ~= name then try(n, mods[n].panel) end -- (never onto a module that hangs on this one)
  end
  return bestTo, bestSide
end

local line
local function hint(name)
  local to, side = nearest(name)
  if to and not line then
    line = CreateFrame("Frame", nil, mods[name].owner); line:SetFrameStrata("TOOLTIP")
    line.t = line:CreateTexture(nil, "OVERLAY"); line.t:SetAllPoints(); line.t:SetColorTexture(1, 0.82, 0.3, 0.9)
  end
  if not line then return end
  line:SetShown(to ~= nil)
  if not to then line.key = nil; return end
  local key = to .. side
  if key == line.key then return end
  line.key = key
  local f = frameOf(name, to)
  line:ClearAllPoints()
  if side == "R" or side == "L" then
    line:SetWidth(3)
    line:SetPoint("TOP", f, side == "L" and "TOPLEFT" or "TOPRIGHT", 0, -4)
    line:SetPoint("BOTTOM", f, side == "L" and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, 4)
  else
    line:SetHeight(3)
    line:SetPoint("LEFT", f, side == "T" and "TOPLEFT" or "BOTTOMLEFT", 4, 0)
    line:SetPoint("RIGHT", f, side == "T" and "TOPRIGHT" or "BOTTOMRIGHT", -4, 0)
  end
end

local function dragStart(name)
  local m = mods[name]
  if cfg().locked or m.moving then return end
  m.moving = true
  m.panel:StartMoving()
  m.panel:SetScript("OnUpdate", function() hint(name) end)
end
-- the drop: docked where the gold line was, else free. Two modules never share a side of the same frame - the second one hangs
-- on the first (dropped under the tracker with the loot rolls already there: under the loot rolls).
function D.Drop(name, to, side, x, y)
  local s = state(name)
  if to then
    for _, n in ipairs(order) do
      if n ~= name and shown(n) and state(n).to ~= name then
        local nt, ns = resolve(n)
        if nt == to and ns == side then to = n; break end
      end
    end
    s.to, s.side, s.x, s.y = to, side, nil, nil
  else
    s.to, s.side, s.x, s.y = nil, nil, x, y
  end
  D.PlaceAll()
end
local function dragStop(name)
  local m = mods[name]
  if not m.moving then return end
  m.moving = nil
  local p = m.panel
  p:SetScript("OnUpdate", nil); p:StopMovingOrSizing()
  if line then line:Hide(); line.key = nil end
  local to, side = nearest(name)
  D.Drop(name, to, side, math.floor((p:GetLeft() or 0) + 0.5), math.floor((p:GetTop() or 0) + 0.5))
end
-- a part of the module (its rows cover most of it) drags the module too
function D.Drag(frame, name)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function() dragStart(name) end)
  frame:SetScript("OnDragStop", function() dragStop(name) end)
end

-- a module: its panel (a child of the tracker's window), a title for the "+" menu, isOn() / toggle() for that menu
function D.Register(name, panel, owner, title, isOn, toggle)
  if mods[name] then return end
  mods[name] = { name = name, panel = panel, owner = owner, title = title, isOn = isOn, toggle = toggle }
  order[#order + 1] = name
  panel:SetMovable(true); panel:SetClampedToScreen(true)
  D.Drag(panel, name)
end

-- the height grip at the module's bottom: drag = its own height (saved under key), right-click = automatic again
function D.Grip(name, key, minH, maxH, onSize)
  local m = mods[name]
  local p = m.panel
  local g = CreateFrame("Button", nil, p); g:SetSize(90, 12)
  g:RegisterForClicks("RightButtonUp")
  for _, layer in ipairs({ "ARTWORK", "HIGHLIGHT" }) do
    local bar = g:CreateTexture(nil, layer); bar:SetSize(44, 11); bar:SetPoint("CENTER")
    FLT.SetTex(bar, UI.ASSET_ROOT .. "grip_height")
    if layer == "ARTWORK" then bar:SetDesaturated(true); bar:SetVertexColor(0.62, 0.44, 0.22); bar:SetAlpha(0.9) else bar:SetBlendMode("ADD") end
  end
  local function size()
    local _, cy = GetCursorPosition()
    local eff = p:GetEffectiveScale() or 1
    local h = m.side == "T" and (cy - (p:GetBottom() or 0) * eff) / eff or ((p:GetTop() or 0) * eff - cy) / eff
    h = math.floor(math.max(minH, math.min(maxH, h)) + 0.5)
    if h ~= cfg()[key] then cfg()[key] = h; onSize() end
  end
  g:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then self:SetScript("OnUpdate", size) end end)
  g:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
  g:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
  g:SetScript("OnClick", function() cfg()[key] = nil; onSize() end)
  g:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:AddLine(L["Height"], 1, 0.82, 0.2)
    GameTooltip:AddLine(L["Drag up or down to show more or fewer rows."], 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine(L["Right-click: automatic height"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  m.grip = g
  return g
end

-- the "+" in the tracker's head: which modules show. The shared drop-down with ticks (6.13.0-beta8: an own popup did not close
-- cleanly on a click elsewhere, user 09.12.2026); it is opened again after a pick, so several can be switched in a row.
function D.Menu(anchor)
  if not UI.OpenDropDown then return end
  local opts = {}
  for _, name in ipairs(order) do
    local m = mods[name]
    opts[#opts + 1] = { key = name, label = m.title, checked = m.isOn and m.isOn() and true or false }
  end
  UI.OpenDropDown(anchor, opts, nil, function(name)
    local m = mods[name]
    if m and m.toggle then m.toggle() end
    D.Menu(anchor)
  end, 150)
end
D._mods = mods -- tests
