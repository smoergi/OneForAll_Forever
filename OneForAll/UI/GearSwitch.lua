local _, FLT = ...
local UI, GV = FLT.UI, FLT.GearValue
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local N = function(k) return k end

-- Gear Sets > Auto switch (6.23.0-beta8, user 28.12.2026: "beim dualspec, wenn man den spec aendert, das automatisch oder halbautomatisch
-- (ueber popup) auch das jeweilige set geaendert werden kann"; Discord 1575910249532227734). One rule per row: the primary / secondary
-- talents, a dungeon, a raid, a battleground -> a gear set, asked first ("Ask") or put on right away ("Automatic").
-- The idea is ItemRack's events; nothing of that addon is used (it names no license).
-- OneForAllCharDB.gearSwitch = { rules = { [key] = { set = name, auto = true / nil } }, group, place = what was handled last,
-- placed = the set put on for a place, back = the set worn before it, backGroup = the talents then, backAuto, late = talents changed in a
-- battleground, their set comes after it }
-- - A place wins over the talents when it is entered; talents changed inside a dungeon or raid switch to their own set, in a battleground
--   with a set not. Leaving puts the set from before back on - only while the place's set is still the one equipped last.
-- - Never in combat, dead, while casting, with something on the cursor or while the Gear Planner shows another character: looked at again
--   every 2 s then (a timer only while something waits). Compared is always "handled last" with "now", so leaving and coming back
--   meanwhile (a ghost's way to its body) is no change, and neither is a login where nothing changed.
local GS = {}
FLT.GearSwitch = GS
local LABEL = { spec1 = N"Primary talents", spec2 = N"Secondary talents", dungeon = N"Dungeon", raid = N"Raid", pvp = N"Battleground" }
GS.KEYS = { "spec1", "spec2", "dungeon", "raid", "pvp" }
local KIND = { party = "dungeon", raid = "raid", pvp = "pvp", arena = "pvp" }

local function db() return type(OneForAllCharDB) == "table" and type(OneForAllCharDB.gearSwitch) == "table" and OneForAllCharDB.gearSwitch or nil end
local function setOf(name)
  for _, s in ipairs(name and GV.Sets() or {}) do if s.name == name then return s end end
end
-- a row's set (nil: none, or a set without any item - that would only undress) and its rule
local function rule(key)
  local d = db()
  local r = d and d.rules[key]
  local set = r and setOf(r.set)
  if set and next(set.items) ~= nil then return set, r end
end
local function now()
  local get = (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup) or GetActiveSpecGroup
  local _, kind
  if IsInInstance then _, kind = IsInInstance() end
  return get and tonumber((get())) or 1, KIND[kind or ""] or "none"
end

local asked, turn = nil, 0 -- our question's text; turn: an answer or a waiting switch from before the last change is dropped
local function question() -- "ours", "other" (another question of the addon is open) or nil
  local f = _G.OneForAllConfirm
  if not (type(f) == "table" and f:IsShown()) then return nil end
  return asked and f.text:GetText() == asked and "ours" or "other"
end
function GS.Busy()
  return (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or (GetCursorInfo and GetCursorInfo())
    or (SpellIsTargeting and SpellIsTargeting()) -- (Disenchant, a stone ... waiting for its item: moving gear could be its target)
    or (UnitCastingInfo and UnitCastingInfo("player")) or (UnitChannelInfo and UnitChannelInfo("player")) or false
end
local function busy() return GS.Busy() or (FLT.Who and FLT.Who.Data and FLT.Who.Data()) or false end
local function later(sec, fn) C_Timer.After(sec, function() FLT.SafeCall("GearSwitch", fn) end) end

-- kind = "spec" / "place": what the question (or a switch that waits) is about; before(): what is noted right before the set goes on
local pend
local function drop()
  if question() == "ours" then _G.OneForAllConfirm:Hide() end
  turn = turn + 1; pend = nil
end
local function go(kind, set, auto, text, before)
  drop()
  if GV.SetWorn(set) then return end
  pend = kind
  local mine = turn
  local function stale(d) -- (changed since: check() looks at it in a moment)
    local g, p = now()
    return kind == "spec" and g ~= d.group or kind == "place" and p ~= d.place
  end
  local function put()
    local d = db()
    if mine ~= turn or not d or setOf(set.name) ~= set or next(set.items) == nil then return end
    if stale(d) then return end
    if busy() then later(2, put); return end
    if GV.SetWorn(set) then return end
    if before then before(d) end
    if GV.EquipTold(set) and auto and FLT.Msg then FLT.Msg(string.format(L["Gear set \"%s\" put on."], set.name)) end
  end
  if auto then put(); return end
  asked = text
  UI.Confirm(text, put, L["Equip"])
  -- another question of the addon took its window (selling a set item ...): asked again when that one is answered
  local function again()
    local d = db()
    if mine ~= turn or not d or setOf(set.name) ~= set or stale(d) then return end
    if question() or busy() then later(2, again) else go(kind, set, auto, text, before) end
  end
  if _G.OneForAllConfirm then _G.OneForAllConfirm.lost = function() later(2, again) end end
end

local waiting, notBefore = false, 0
local check
local function soon(sec)
  if waiting then return end
  waiting = true
  later(sec, function() waiting = false; check() end)
end
check = function()
  local d = db()
  if not (d and next(d.rules)) then return end
  if GetTime() < notBefore then soon(1); return end
  local g, p = now()
  if not d.group then d.group, d.place = g, p; return end
  if g == d.group and p == d.place then return end
  if busy() or question() == "other" then soon(2); return end
  local newGroup, newPlace = g ~= d.group, p ~= d.place
  d.group, d.place = g, p
  if pend == "spec" and newGroup or pend == "place" and newPlace then drop() end
  local spec, specRule = rule("spec" .. g)
  local place, placeRule = rule(p)
  local last = OneForAllCharDB.gearSetLast
  local on = d.placed ~= nil and last == d.placed -- the set put on for a place is still the one equipped last
  if d.placed and not on then d.placed, d.back, d.backGroup, d.backAuto = nil, nil, nil, nil end
  if newPlace and place then
    go("place", place, placeRule.auto, string.format(L["%s: put on your gear set \"%s\"?"], L[LABEL[p]], place.name), function(o)
      -- (from one place to the next: the set from before the first one stays the one to go back to)
      if not (o.placed and OneForAllCharDB.gearSetLast == o.placed) then
        -- not exactly a set (another ring ...): the one equipped last
        local worn = GV.WornSet()
        o.back, o.backGroup = worn and worn.name or OneForAllCharDB.gearSetLast, g
        if o.back == place.name then o.back = nil end
      end
      o.placed, o.backAuto = place.name, placeRule.auto
    end)
    return
  end
  if newPlace and on then
    local before = setOf(d.back)
    if before and next(before.items) == nil then before = nil end
    local to = d.backGroup == g and before or spec or before
    d.late = nil
    -- (what it goes back to is forgotten only when that set is on: after "Cancel" it is asked again the next time)
    if to then
      go("place", to, d.backAuto, string.format(L["Put your gear set \"%s\" back on?"], to.name), function(o)
        o.placed, o.back, o.backGroup, o.backAuto = nil, nil, nil, nil
      end)
    end
    return
  end
  if newGroup or (newPlace and d.late) then
    -- in a battleground whose set is on, the talents' set waits until it is left
    if p == "pvp" and place and (on or GV.SetWorn(place)) then d.late = true; return end
    d.late = nil
    if spec then go("spec", spec, specRule.auto, string.format(L["%s: put on your gear set \"%s\"?"], L[LABEL["spec" .. g]], spec.name)) end
  end
end
GS.Check = function() check() end

-- a row's rule: name = the set (nil: none), auto = without asking
function GS.Rule(key) local d = db(); return d and d.rules[key] or nil end
function GS.SetRule(key, name, auto)
  if type(OneForAllCharDB) ~= "table" then return end
  local d = db()
  if not d then d = { rules = {} }; OneForAllCharDB.gearSwitch = d end
  if next(d.rules) == nil then d.group, d.place = now() end -- (the first rule: from here on)
  d.rules[key] = name and { set = name, auto = auto and true or nil } or nil
  if next(d.rules) == nil then OneForAllCharDB.gearSwitch = nil end
end
-- a set got another name / was deleted (new = nil), told by GearValue.lua
function GS.Renamed(old, new)
  local d = db()
  if not d or old == new then return end
  for _, key in ipairs(GS.KEYS) do
    local r = d.rules[key]
    if r and r.set == old then GS.SetRule(key, new, r.auto) end
  end
  if d.placed == old then d.placed = new end
  if d.back == old then d.back = new end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if not db() then return end
  if event == "PLAYER_ENTERING_WORLD" then notBefore = GetTime() + 3 end -- (talents and gear are there a moment after the loading screen)
  soon(1)
end)

-- the window: one row per rule ----------------------------------------------------------------------------------------------------------
-- a small window with a title, also for UI/RidingGear.lua -> the frame, text(y, s) = a small grey text over its whole width
function GS.Window(name, title, w, h)
  local win = CreateFrame("Frame", name, UIParent); win._ofaNoBG = true
  UI.FramedPanel(win)
  for _, t in ipairs(UI.OrnateFrame(win, win, 16, 3, "OVERLAY", 4) or {}) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
  win:SetSize(w, h); win:SetPoint("CENTER"); win:SetFrameStrata("DIALOG"); win:SetToplevel(true); win:EnableMouse(true); win:SetClampedToScreen(true)
  win:SetMovable(true); win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(self) self:StartMoving() end)
  win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  win:SetScript("OnHide", function() UI.CloseDropDown() end)
  win:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, name) end -- Escape closes it
  local head = FLT.NewFS(win, nil, "OVERLAY", "GameFontNormalLarge"); head:SetPoint("TOPLEFT", 16, -12); head:SetText(L["Gear Sets"] .. " - " .. title)
  UI.CloseButton(win, function() win:Hide() end):SetPoint("TOPRIGHT", -8, -8)
  local line = win:CreateTexture(nil, "ARTWORK"); line:SetColorTexture(0.50, 0.38, 0.19, 0.55); line:SetHeight(1)
  line:SetPoint("TOPLEFT", 16, -38); line:SetPoint("TOPRIGHT", -16, -38)
  local function text(y, s)
    local t = FLT.NewFS(win, nil, "OVERLAY", "GameFontHighlightSmall"); t:SetWidth(w - 32); t:SetJustifyH("LEFT"); t:SetWordWrap(true)
    t:SetTextColor(FLT.TextC(0.75, 0.73, 0.68)); t:SetText(s); t:SetPoint("TOPLEFT", 16, y)
    return t
  end
  return win, text
end
local win
local function build()
  local text
  win, text = GS.Window("OneForAllGearSwitch", L["Auto switch"], 540, 330)
  text(-46, L["Pick a gear set for each row. \"Ask\" shows a question first, \"Automatic\" puts the set on right away."])
  text(-272, L["When you leave the place, the set you wore before comes back. Nothing is switched in combat: it waits until the fight is over."])
  win.rows = {}
  for i, key in ipairs(GS.KEYS) do
    local y = -80 - (i - 1) * 37
    local r = { key = key }
    r.label = FLT.NewFS(win, nil, "OVERLAY", "GameFontHighlight"); r.label:SetPoint("LEFT", win, "TOPLEFT", 16, y - 13); r.label:SetWidth(150); r.label:SetJustifyH("LEFT")
    r.set = UI.GoldButton(win, "", 220, 26, nil, 12); r.set:SetPoint("TOPLEFT", 170, y)
    r.mode = UI.GoldButton(win, "", 106, 26, nil, 12); r.mode:SetPoint("LEFT", r.set, "RIGHT", 8, 0)
    r.set:SetScript("OnClick", function(self)
      local cur = GS.Rule(key)
      local opts = { { key = "#", label = L["Off"] } }
      for _, s in ipairs(GV.Sets()) do
        opts[#opts + 1] = { key = "=" .. s.name, label = "|T" .. tostring(GV.SetIcon(s)) .. ":16:16:0:0:64:64:5:59:5:59|t " .. s.name }
      end
      UI.OpenDropDown(self, opts, cur and "=" .. cur.set or "#", function(k)
        local c = GS.Rule(key)
        GS.SetRule(key, k ~= "#" and k:sub(2) or nil, c and c.auto); GS.Paint()
      end, 200)
    end)
    r.mode:SetScript("OnClick", function(self)
      local cur = GS.Rule(key)
      if not cur then return end
      UI.OpenDropDown(self, { { key = "ask", label = L["Ask"] }, { key = "auto", label = L["Automatic"] } }, cur.auto and "auto" or "ask", function(k)
        local c = GS.Rule(key)
        if c then GS.SetRule(key, c.set, k == "auto") end
        GS.Paint()
      end, 120)
    end)
    win.rows[i] = r
  end
end
function GS.Paint()
  if not (win and win:IsShown()) then return end
  local dual = not GetNumSpecGroups or (tonumber(GetNumSpecGroups()) or 1) > 1
  for _, r in ipairs(win.rows) do
    local cur, off = GS.Rule(r.key), r.key == "spec2" and not dual
    r.label:SetText(L[LABEL[r.key]] .. (off and ("\n|cff9a9a9a" .. L["Not learned yet"] .. "|r") or ""))
    r.set:SetLabel(cur and cur.set or ("|cff9a9a9a" .. L["Off"] .. "|r"))
    r.mode:SetShown(cur ~= nil)
    if cur then r.mode:SetLabel(cur.auto and L["Automatic"] or L["Ask"]) end
  end
end
function GS.Toggle()
  if not win then build() end
  if win:IsShown() then win:Hide() else win:Show(); GS.Paint() end
end
function GS.Close() if win then win:Hide() end end
if GV and GV.OnSets then GV.OnSets(function() GS.Paint() end) end
