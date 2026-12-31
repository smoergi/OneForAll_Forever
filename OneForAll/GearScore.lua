local _, FLT = ...

-- Gear Score (6.19.0-beta5, user 19.12.2026: "Koennen wir die Anzeige vom gear Score ins addon aufnehmen ... ueber qol einschaltbar ...
-- im Charakter Fenster unten rechts. Inkl. dem durchschnittlichen Itemlevel. Ebenso im gear Planer ... im gear set Fenster ... in der
-- Kachel der charactere"; "Die Formel von taco tip"): the number players know from the GearScore addons - item level, quality and slot
-- of every item worn - and the average item level.
-- The formula and its numbers (slot weights, the three level tables, 1.8618, the hunter and two-hand rules, the colour steps of 200)
-- are those of TacoTip's GearScore module (MIT; kebabstorm / AcidBomb, based on GearScoreLite by Mirrikat45) - THIRD_PARTY_LICENSES.txt.
-- The same number as there is the point: a score of our own could not be compared with other players'.
-- Lean: one score per worn gear, kept until the gear changes; the labels are only redrawn while they are visible.
local GS = {}
FLT.GearScore = GS

local SLOT = {
  INVTYPE_RELIC = 0.3164, INVTYPE_TRINKET = 0.5625, INVTYPE_2HWEAPON = 2, INVTYPE_WEAPONMAINHAND = 1, INVTYPE_WEAPONOFFHAND = 1,
  INVTYPE_RANGED = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164, INVTYPE_SHIELD = 1, INVTYPE_WEAPON = 1,
  INVTYPE_HOLDABLE = 1, INVTYPE_HEAD = 1, INVTYPE_NECK = 0.5625, INVTYPE_SHOULDER = 0.75, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1,
  INVTYPE_WAIST = 0.75, INVTYPE_LEGS = 1, INVTYPE_FEET = 0.75, INVTYPE_WRIST = 0.5625, INVTYPE_HAND = 0.75, INVTYPE_FINGER = 0.5625,
  INVTYPE_CLOAK = 0.5625, INVTYPE_BODY = 0,
}
-- { A, B } per quality: score = (item level - A) / B
local HIGH = { [4] = { 91.45, 0.65 }, [3] = { 81.375, 0.8125 }, [2] = { 73, 1 } }
local LOW = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2 }, [1] = { 0, 2.25 } }
local EPIC_LOW = { [4] = { 0.25, 1.6275 } }
local floor = math.floor
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

local function secret(...) return FLT.IsSecret and FLT.IsSecret(...) or false end

-- score, item level and equip place of one item (link, "item:..." or item ID); nil while the game does not know the item yet (it is
-- asked for, so a later call has it)
function GS.Item(item)
  if type(item) == "number" then item = "item:" .. item end
  if type(item) ~= "string" then return nil end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not get then return nil end
  local ok, name, _, q, lv, _, _, _, _, loc = pcall(get, item)
  if not ok or secret(name, q, lv, loc) then return nil end
  if not name then
    local id = tonumber(item:match("item:(%d+)"))
    if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
  end
  local mod = SLOT[loc]
  if not (mod and q and lv) then return 0, 0, loc end
  local scale = 1
  if q == 5 then scale, q = 1.3, 4
  elseif q == 1 or q == 0 then scale, q = 0.005, 2
  elseif q == 7 then q, lv = 3, 187.05 end
  local t
  if lv < 100 and q == 4 then t = EPIC_LOW
  elseif (lv < 168 and q == 4) or (lv < 148 and q == 3) or (lv < 138 and q == 2) or lv <= 120 then t = LOW
  else t = HIGH end
  local f = (q >= 2 and q <= 4) and t[q]
  if not f then return 0, 0, loc end
  local score = floor(((lv - f[1]) / f[2]) * mod * 1.8618 * scale)
  if lv == 187.05 then lv = 0 end
  return score < 0 and 0 or score, lv, loc
end

-- item level and equip place of one item as the Gear Score counts it (for the tooltip line); nil = not known yet or no gear
local NO_LEVEL = { [""] = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_NON_EQUIP = true }
function GS.ItemLevel(item)
  if type(item) == "number" then item = "item:" .. item end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(item) ~= "string" or not get then return nil end
  local ok, name, _, _, lv, _, _, _, _, loc = pcall(get, item)
  if not ok or secret(name, lv, loc) or type(lv) ~= "number" or type(loc) ~= "string" or NO_LEVEL[loc] then return nil end
  return lv, loc
end

-- Gear Score and average item level of a whole gear: get(slot) = the item in inventory slot 1-18 (link, "item:..." or ID; nil =
-- empty), class = "HUNTER" ... Returns nil while an item is not known to the game yet; 0, 0 for no gear.
-- Hunters: the ranged weapon counts 5.3224 times, the melee weapons 0.3164 times while a ranged weapon is worn. Two two-handers at
-- once count half each. The shirt does not count.
local ORDER = { 17, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 18 }
function GS.Of(get, class)
  local hunter = class == "HUNTER"
  local melee = (hunter and get(18)) and 0.3164 or 1
  local mh, oh = get(16), get(17)
  local halfMain, halfOff = 1, 1
  if mh and oh then
    local s1, _, l1 = GS.Item(mh)
    local s2, _, l2 = GS.Item(oh)
    if not (s1 and s2) then return nil end
    if l1 == "INVTYPE_2HWEAPON" then halfMain = 0.5 end
    if l2 == "INVTYPE_2HWEAPON" then halfOff = 0.5 end
  end
  local total, count, levels = 0, 0, 0
  for _, slot in ipairs(ORDER) do
    local item = get(slot)
    if item then
      local s, lv = GS.Item(item)
      if not s then return nil end
      if hunter then
        if slot == 16 or slot == 17 then s = s * melee elseif slot == 18 then s = s * 5.3224 end
      end
      if slot == 16 then s = s * halfMain elseif slot == 17 then s = s * halfOff end
      total, count, levels = total + s, count + 1, levels + lv
    end
  end
  if count == 0 or total <= 0 then return 0, 0 end
  return math.max(1, floor(total)), levels / count -- (the average is shown with one decimal, user 20.12.2026)
end

-- the colour of a total: a step every 200 points (grey, white, green, blue, purple, orange, red)
local STEPS = { { 0.50, 0.50, 0.50 }, { 1, 1, 1 }, { 0.12, 0.81, 0.04 }, { 0.12, 0.40, 0.83 }, { 0.63, 0.20, 0.83 }, { 1, 0.63, 0 }, { 0.92, 0.10, 0.10 } }
function GS.Color(score)
  local c = STEPS[math.max(1, math.min(7, math.ceil((tonumber(score) or 0) / 200)))]
  return c[1], c[2], c[3]
end
function GS.Hex(score)
  local r, g, b = GS.Color(score)
  return string.format("|cff%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end
-- "GS 512" in its colour and "ilvl 40.0" (user 20.12.2026: "bitte auch so bezeichnen GS ilvl ... bei ilvl bitte immer mit einer
-- dezimalstelle"), joined by sep (two lines in the character window, one elsewhere). The two short names are not translated.
function GS.Ilvl(level) return string.format("ilvl %.1f", tonumber(level) or 0) end
function GS.Line(score, level, sep)
  return GS.Hex(score) .. "GS " .. score .. "|r" .. (sep or ("  " .. (FLT.DOT or "-") .. "  ")) .. GS.Ilvl(level)
end

function GS.On() return not (FLT.QoL and FLT.QoL.Get) or FLT.QoL.Get("gearScore") ~= false end

-- the player's own: kept until the gear changes
local mine
function GS.Player()
  if mine then return mine[1], mine[2] end
  if not GetInventoryItemLink then return nil end
  local _, class = UnitClass("player")
  local hidden = false
  local s, lv = GS.Of(function(slot)
    local l = FLT.RidingGear and FLT.RidingGear.Under(slot) -- (under a riding item: the item that comes back)
    if l ~= nil then return l or nil end
    l = GetInventoryItemLink("player", slot)
    if secret(l) then hidden = true; return nil end -- (a value the game hides: no number now, none kept)
    return l
  end, class)
  if hidden then return nil end
  if s then mine = { s, lv } end
  return s, lv
end
-- a stored character (OneForAllDB.chars entry: gear = { [slot] = "item:..." }, class): kept per gear
local byGear = setmetatable({}, { __mode = "k" })
function GS.Char(d, class)
  local gear = type(d) == "table" and d.gear
  if type(gear) ~= "table" then return nil end
  local sig = ""
  for slot = 1, 18 do sig = sig .. (gear[slot] or "") .. ";" end
  local hit = byGear[gear]
  if hit and hit[3] == sig then return hit[1], hit[2] end
  local s, lv = GS.Of(function(slot) return gear[slot] end, class or d.class)
  if s then byGear[gear] = { s, lv, sig } end
  return s, lv
end

-- a label of ours: fs.Refresh() writes what get() gives (score, level; nil = not known yet - asked again a second later, a few
-- times). Labels are redrawn when the worn gear changes, only while visible.
-- The text sits on a frame of its own above the parent's children: written straight onto the panel it lay UNDER the character model
-- and its shade (20.12.2026: "sieht man es fast gar nicht").
local labels = {}
function GS.Label(parent, get, sep, font, strata)
  local host = CreateFrame("Frame", nil, parent)
  if host.SetAllPoints then host:SetAllPoints(parent) end
  if strata and host.SetFrameStrata then host:SetFrameStrata(strata) end
  if host.SetFrameLevel and parent.GetFrameLevel then host:SetFrameLevel((parent:GetFrameLevel() or 1) + 30) end
  font = font or "GameFontHighlightSmall"
  local fs = FLT.NewFS and FLT.NewFS(host, nil, "OVERLAY", font) or host:CreateFontString(nil, "OVERLAY", font)
  fs:SetJustifyH("RIGHT")
  local tries = 0
  function fs.Refresh()
    if not GS.On() then fs:SetText(""); return end
    local s, lv = get()
    if s == nil and tries < 5 and C_Timer and C_Timer.After then
      tries = tries + 1
      C_Timer.After(1, function() if fs.IsVisible and fs:IsVisible() then fs.Refresh() end end)
    elseif s then tries = 0 end
    fs:SetText((s and s > 0) and GS.Line(s, lv, sep) or "")
  end
  labels[#labels + 1] = fs
  return fs
end

-- the character window (C): two lines right of the weapon slots, below the right column of slots (the user's red frame, 20.12.2026).
-- Hung on the WINDOW with fixed offsets (measured in his screenshot: the weapon slots end 230 from the left, the free field is 7-41
-- above the bottom), on a layer above the window's own frames. beta5 hung it on the model, beta6 on the last weapon slot - both times
-- nothing showed and no error came: this client seems to drop anchors to those frames. /ofa gs tells what the label does.
local charFS
local function charLabel()
  if charFS or type(PaperDollFrame) ~= "table" or not PaperDollFrame.HookScript then return end
  charFS = GS.Label(PaperDollFrame, GS.Player, "\n", "GameFontHighlight", "HIGH")
  -- right-aligned in the corner below the right column of slots (beta7 began at 246 and lay over the third weapon slot; user
  -- 20.12.2026 10:23: "etwas weiter nach rechts, damit sie rechts unten in der ecke sind" - the column ends 382 from the left)
  charFS:SetPoint("RIGHT", PaperDollFrame, "BOTTOMLEFT", 382, 28)
  PaperDollFrame:HookScript("OnShow", function() if FLT.SafeCall then FLT.SafeCall("GearScore", charFS.Refresh) else charFS.Refresh() end end)
  if PaperDollFrame.IsVisible and PaperDollFrame:IsVisible() then charFS.Refresh() end
end
-- /ofa gs: what the label in the character window does (to find out why it does not show)
function GS.Debug()
  local function out(...) print("|cffffd100OneForAll GS|r", ...) end
  local function try(o, m, ...) if type(o) ~= "table" or type(o[m]) ~= "function" then return "-" end local ok, a, b, c, d, e = pcall(o[m], o, ...); if not ok then return "ERR" end return tostring(a), b, c, d, e end
  out("on", tostring(GS.On()), "player", tostring((GS.Player())), "window", type(PaperDollFrame), "shown", try(PaperDollFrame, "IsVisible"))
  out("window size", try(PaperDollFrame, "GetWidth"), try(PaperDollFrame, "GetHeight"), "left/bottom", try(PaperDollFrame, "GetLeft"), try(PaperDollFrame, "GetBottom"),
    "strata", try(PaperDollFrame, "GetFrameStrata"), "level", try(PaperDollFrame, "GetFrameLevel"))
  if not charFS then charLabel() end
  if not charFS then out("label: not made"); return end
  charFS.Refresh()
  local host = charFS.GetParent and charFS:GetParent()
  out("label text", (tostring(try(charFS, "GetText")):gsub("|", "||"):gsub("\n", " / ")), "visible", try(charFS, "IsVisible"), "shown", try(charFS, "IsShown"), "alpha", try(charFS, "GetAlpha"))
  out("label points", try(charFS, "GetNumPoints"), "left/bottom", try(charFS, "GetLeft"), try(charFS, "GetBottom"), "width", try(charFS, "GetStringWidth"))
  out("host visible", try(host, "IsVisible"), "strata", try(host, "GetFrameStrata"), "level", try(host, "GetFrameLevel"), "scale", try(host, "GetEffectiveScale"))
  for _, n in ipairs({ "CharacterFrame", "PaperDollItemsFrame", "CharacterModelScene", "CharacterModelFrame", "CharacterRangedSlot", "CharacterSecondaryHandSlot", "CharacterMainHandSlot", "CharacterStatsPaneScrollBox" }) do
    local f = _G[n]
    if type(f) == "table" then out(n, "visible", try(f, "IsVisible"), "left/right/bottom", try(f, "GetLeft"), try(f, "GetRight"), try(f, "GetBottom"), "level", try(f, "GetFrameLevel")) else out(n, "missing") end
  end
end
GS._charLabel = function() return charFS end -- tests

-- Gear Score, item level and spec of OTHER players in their tooltip (6.20.0-beta2 / beta4, user 20.12.2026: "Gearscore im tooltip bei
-- Spielern", "auch ilvl wie im screenshot ... auch optional mit schalter der spec"; QoL "tipGearScore" and "tipSpec", both on). The game
-- only tells another player's gear and talents after an inspect request, so: pointing at a player asks for it (NotifyInspect - in
-- inspect range, out of combat, not while the inspect window is open, at most one request every 1.5 s), INSPECT_READY reads both and
-- the lines are added to the tooltip that is still open.
-- 6.21.0-beta1 (Discord zersae: "you have to hover over people for a few seconds"): what was read is kept between sessions
-- (OneForAllDB.gsSeen, at most 1000 players, 60 days) and shows at once, also in combat; older than 10 minutes it is asked for anew and
-- the lines are rewritten in place. An answer counts for whoever asked (another addon, the player before) as long as the game still
-- has a unit for that player. Values the game hides (secret) = no line.
--   Balance (37/0/13)                 <- tipSpec: the tree with the most points and the points per tree
--   Gear Score: 502 (3 d)    iLvl 43  <- tipGearScore: the score in its colour (how old, from one day on), the average item level
do
  local seen, count = {}, 0 -- [guid] = { score, level, time, points per tree or false, classID }
  local KEEP, GAP = 600, 1.5
  local MAX, DAYS = 1000, 60 -- the players kept between sessions
  local quiet = false -- the last request was one of "Read players around you": the mouse only waits a moment for it
  local asked, lastAsk, watch, latest = nil, 0, nil, nil -- latest = whose answer came last (the talents the game has are his)
  local function now() return (GetTime and GetTime()) or 0 end
  local function opt(k) return FLT.QoL and FLT.QoL.Get and FLT.QoL.Get(k) and true or false end
  local function tipOn() return opt("tipGearScore") or opt("tipSpec") end
  -- the GUID of a unit that is a player (nil: no player, or hidden by the game)
  local function playerGuid(unit)
    if not (unit and UnitIsPlayer and UnitGUID) then return nil end
    local isP = UnitIsPlayer(unit)
    if secret(isP) or not isP then return nil end
    local guid = UnitGUID(unit)
    if secret(guid) or type(guid) ~= "string" then return nil end
    return guid
  end
  -- kept between sessions: [guid] = "score;item level;time();points per tree (37/0/13);classID"
  local store, added = nil, 0
  local function clock() return time and time() or 0 end
  local function book()
    if type(OneForAllDB) ~= "table" then return nil end
    if store and store == OneForAllDB.gsSeen and added < 500 then return store end
    if type(OneForAllDB.gsSeen) ~= "table" then OneForAllDB.gsSeen = {} end
    store, added = OneForAllDB.gsSeen, 0
    -- once per session and after 500 new players: the old ones go, then the oldest above the limit
    local list, limit = {}, clock() - DAYS * 86400
    for guid, v in pairs(store) do
      local at = type(v) == "string" and tonumber(v:match("^%d+;[%d%.]+;(%d+);"))
      if not at or at < limit then store[guid] = nil else list[#list + 1] = { guid, at } end
    end
    if #list > MAX then
      table.sort(list, function(a, b) return a[2] > b[2] end)
      for i = MAX + 1, #list do store[list[i][1]] = nil end
    end
    return store
  end
  -- an entry like in seen, 6th value = its age in seconds
  local function known(guid)
    local v = book() and store[guid]
    if type(v) ~= "string" then return nil end
    local s, lv, at, pts, cid = v:match("^(%d+);([%d%.]+);(%d+);([%d/]*);(%d*)$")
    if not s then return nil end
    local a, b, c = pts:match("^(%d+)/(%d+)/(%d+)$")
    local age = clock() - tonumber(at)
    if age < 0 then age = KEEP end -- (written while the PC's clock was ahead: read anew)
    return { tonumber(s), tonumber(lv), 0, a and { tonumber(a), tonumber(b), tonumber(c) } or false, tonumber(cid), age }
  end
  local function keep(guid, hit)
    if not book() then return end
    local p = hit[4]
    if not store[guid] then added = added + 1 end
    store[guid] = string.format("%d;%.1f;%d;%s;%s", hit[1], floor(hit[2] * 10) / 10, clock(), p and string.format("%d/%d/%d", p[1] or 0, p[2] or 0, p[3] or 0) or "", hit[5] or "")
  end
  local function inspectOpen() return type(InspectFrame) == "table" and InspectFrame.IsShown and InspectFrame:IsShown() or false end
  -- score, level of the inspected unit; nil while the game has not sent every item yet
  local function read(unit)
    local _, class = UnitClass(unit)
    if secret(class) then return nil end
    local missing = false
    -- every item once first: GS.Of stops at the first one the client does not know, so each look would load only that one
    for _, slot in ipairs(ORDER) do
      local l = GetInventoryItemLink(unit, slot)
      if l and not secret(l) then GS.Item(l) end
    end
    local s, lv = GS.Of(function(slot)
      local l = GetInventoryItemLink(unit, slot)
      if secret(l) then missing = true; return nil end
      if not l and GetInventoryItemID then
        local id = GetInventoryItemID(unit, slot)
        if secret(id) then missing = true; return nil end
        if id then missing = true; GS.Item(id) end -- (worn, but its link is not there yet: asks the game for the item)
      end
      return l
    end, class)
    if missing then return nil end
    return s, lv
  end
  -- "Balance (37/0/13)" from the points per tree (nil: none)
  function GS.SpecText(classID, pts)
    if type(pts) ~= "table" then return nil end
    local a, b, c = tonumber(pts[1]) or 0, tonumber(pts[2]) or 0, tonumber(pts[3]) or 0
    if a + b + c <= 0 then return nil end
    local best = (a >= b and a >= c) and 1 or (b >= c and 2 or 3)
    local data = FLT.TALENT_DATA and FLT.TALENT_DATA[classID]
    local name = data and data.trees and data.trees[best]
    local nums = string.format("%d/%d/%d", a, b, c)
    return name and (L[name] .. " (" .. nums .. ")") or nums
  end
  -- writes a line of ours: over the one that is there already (i = its number in the tooltip), else a new one; returns its number
  local function line(tt, i, left, right, r, g, b)
    local n = i and tt.GetName and tt:GetName()
    local fl = n and _G[n .. "TextLeft" .. i]
    if fl then
      fl:SetText(left); fl:SetTextColor(r, g, b)
      local fr = right and _G[n .. "TextRight" .. i]
      if fr then fr:SetText(right) end
      return i
    end
    if i then return i end -- (its text cannot be reached: it stays as it is, never a second one)
    if right then tt:AddDoubleLine(left, right, r, g, b, 1, 0.82, 0) else tt:AddLine(left, r, g, b) end
    return tt.NumLines and tt:NumLines() or 0
  end
  -- the lines of one player (hit = his entry); true when one was written
  local function addLines(tt, guid, hit)
    if tt._ofaGS ~= guid then tt._ofaGS, tt._ofaGSspec, tt._ofaGSscore = guid, nil, nil end
    local added = false
    if opt("tipSpec") then
      local text = GS.SpecText(hit[5], hit[4])
      if text then tt._ofaGSspec = line(tt, tt._ofaGSspec, text, nil, 1, 1, 1); added = true end
    end
    local s, lv = hit[1], hit[2]
    if opt("tipGearScore") and s and s > 0 then
      local r, g, b = GS.Color(s)
      local days = floor((hit[6] or 0) / 86400)
      tt._ofaGSscore = line(tt, tt._ofaGSscore, L["Gear Score"] .. ": " .. s .. (days > 0 and (" |cff909090(" .. days .. " d)|r") or ""), "iLvl " .. floor(tonumber(lv) or 0), r, g, b)
      added = true
    end
    return added
  end
  -- a unit the game has for this player right now (nil: none - his gear cannot be read)
  local UNITS = { "mouseover", "target", "focus" }
  local function unitOf(guid)
    for _, u in ipairs(UNITS) do if playerGuid(u) == guid then return u end end
    if UnitTokenFromGUID then
      local ok, u = pcall(UnitTokenFromGUID, guid)
      if ok and not secret(u) and type(u) == "string" and playerGuid(u) == guid then return u end
    end
  end
  local reading = {} -- [guid] = when his answer came, while his items are still loading
  local function busy(guid) return reading[guid] and now() - reading[guid] < 5 or false end
  local function finish(guid)
    reading[guid] = nil
    if asked == guid then
      asked = nil
      -- (InspectFrame.unit: the player is just opening the game's inspect window on somebody - its data must stay)
      if ClearInspectPlayer and latest == guid and not inspectOpen() and not (type(InspectFrame) == "table" and InspectFrame.unit ~= nil) then pcall(ClearInspectPlayer) end
    end
  end
  local function look(guid, try, pts)
    local _
    -- somebody else's answer came meanwhile: the game may have dropped his gear, a part of it would be a wrong score
    if latest ~= guid then return finish(guid) end
    local unit = unitOf(guid)
    if not unit and asked ~= guid then return finish(guid) end -- (asked by us: the mouse may be back in a moment)
    local classID
    if unit then _, _, classID = UnitClass(unit) end
    if secret(classID) then classID = nil end
    if not pts and classID and FLT.TalentPointsPerTree then
      local ok, p = pcall(FLT.TalentPointsPerTree, unit)
      pts = ok and p or nil
    end
    local s, lv
    if unit then s, lv = read(unit) end
    if not s or s <= 0 then -- items still loading (or none came at all): look again, soon at first
      if try < 8 and C_Timer and C_Timer.After then
        C_Timer.After(try == 0 and 0.1 or try == 1 and 0.2 or 0.4, function()
          if FLT.SafeCall then FLT.SafeCall("GearScore", look, guid, try + 1, pts) else look(guid, try + 1, pts) end
        end)
      else finish(guid) end
      return
    end
    finish(guid)
    if count > 300 then seen, count = {}, 0 end
    if not seen[guid] then count = count + 1 end
    if not pts then local old = known(guid); pts = old and old[5] == classID and old[4] or nil end -- (no talents this time: the last ones)
    local hit = { s, lv, now(), pts or false, classID }
    seen[guid] = hit
    keep(guid, hit)
    -- the tooltip still shows this player: write the lines (only while the mouse is on him - a Show() would stop a fading tooltip)
    local tt = GameTooltip
    if tt and tt.IsShown and tt:IsShown() and tipOn() and playerGuid("mouseover") == guid and tt.GetUnit then
      local _, u = tt:GetUnit()
      u = FLT.Str and FLT.Str(u) or u
      if not secret(u) and playerGuid(u) == guid and addLines(tt, guid, hit) then tt:Show() end
    end
  end
  -- the game has the data of a player (asked for by us, another addon or the game's inspect window)
  local function ready(guid)
    if secret(guid) or type(guid) ~= "string" then return end
    latest = guid
    if busy(guid) or not (tipOn() or opt("gsNearby")) then return end
    local hit = seen[guid]
    if guid ~= asked and hit and now() - hit[3] < KEEP then return end
    reading[guid] = now()
    look(guid, 0)
  end
  local ask
  -- too early for a request (moved quickly from one player to the next): one look again a moment later, as long as the mouse stays on a
  -- player who has no fresh lines yet
  local waiting = false
  local function askLater(delay)
    if waiting or not (C_Timer and C_Timer.After) then return end
    waiting = true
    C_Timer.After(delay, function()
      waiting = false
      local guid = playerGuid("mouseover")
      local tt = GameTooltip
      if not guid or not tipOn() or not (tt and tt.IsShown and tt:IsShown()) then return end
      local hit = seen[guid]
      if hit and now() - hit[3] < KEEP then return end
      ask("mouseover", guid)
    end)
  end
  function ask(unit, guid, background)
    local t = now()
    local gap = quiet and not background and 0.5 or GAP
    if not (NotifyInspect and CanInspect) or inspectOpen() then return end
    if busy(guid) or (asked == guid and t - lastAsk < 3) then return end -- (his answer is still on its way; nobody else's holds him up)
    if t - lastAsk < gap then if not background then askLater(gap - (t - lastAsk) + 0.05) end return end
    if InCombatLockdown and InCombatLockdown() then return end
    local ok, can = pcall(CanInspect, unit)
    if not ok or secret(can) or not can then return end
    if not watch then
      watch = CreateFrame("Frame")
      if not pcall(watch.RegisterEvent, watch, "INSPECT_READY") then return end
      watch:SetScript("OnEvent", function(_, _, g)
        if FLT.SafeCall then FLT.SafeCall("GearScore", ready, g) else ready(g) end
      end)
    end
    asked, lastAsk, quiet = guid, t, background or false
    pcall(NotifyInspect, unit)
    return true
  end
  -- from the unit tooltip (QoL.lua setupTooltips)
  function GS.UnitTip(tt)
    if type(tt) ~= "table" then return end
    tt._ofaGS, tt._ofaGSspec, tt._ofaGSscore = nil, nil, nil
    if not tipOn() or not tt.GetUnit then return end
    local _, unit = tt:GetUnit()
    unit = FLT.Str and FLT.Str(unit) or unit
    local guid = playerGuid(unit)
    if not guid then return end
    local mineToo = UnitIsUnit and UnitIsUnit(unit, "player")
    if not secret(mineToo) and mineToo then
      local s, lv = GS.Player()
      local _, _, classID = UnitClass("player")
      local pts
      if opt("tipSpec") and FLT.TalentPointsPerTree then local ok, p = pcall(FLT.TalentPointsPerTree); pts = ok and p or nil end
      addLines(tt, guid, { s, lv, 0, pts or false, classID })
      return
    end
    local hit = seen[guid]
    if hit and now() - hit[3] < KEEP then addLines(tt, guid, hit); return end
    local old = known(guid)
    if old then addLines(tt, guid, old) end -- (the last value at once; the new one is written over it)
    if not old or old[6] >= KEEP then ask(unit, guid) end
  end

  -- players around you, one every 5 s (QoL "gsNearby", 6.21.0-beta1; off - user 22.12.2026: "so schmal wie moeglich halten ... standardmaessig
  -- aus"): group members and players whose nameplate shows, out of combat, only while nothing was asked for the mouse; everybody at
  -- most once an hour. No timer while the option is off.
  local near, tried = nil, {}
  local function nearby()
    if not opt("gsNearby") then if near then near:Cancel(); near = nil end return end
    if (InCombatLockdown and InCombatLockdown()) or now() - lastAsk < 4 or inspectOpen() then return end
    local function try(u)
      local guid = playerGuid(u)
      if not guid or guid == playerGuid("player") or (tried[guid] and now() - tried[guid] < 300) then return end
      local hit = known(guid)
      if hit and hit[6] < 3600 then return end
      if ask(u, guid, true) then tried[guid] = now(); return true end
    end
    for i = 1, 4 do if try("party" .. i) then return end end
    for i = 1, 40 do if try("nameplate" .. i) then return end end
  end
  function GS.Nearby()
    if opt("gsNearby") and not near and C_Timer and C_Timer.NewTicker then
      near = C_Timer.NewTicker(5, function() if FLT.SafeCall then FLT.SafeCall("GearScore", nearby) else nearby() end end)
    end
  end
  GS._ready, GS._seen, GS._known, GS._nearby = ready, function() return seen end, known, nearby -- tests
end

local pending
local function changed()
  pending = nil
  mine = nil
  local function run()
    charLabel()
    for _, fs in ipairs(labels) do if fs.IsVisible and fs:IsVisible() then fs.Refresh() end end
  end
  if FLT.SafeCall then FLT.SafeCall("GearScore", run) else run() end -- (an error lands in /ofa errors)
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD"); ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:SetScript("OnEvent", function(_, e)
  if e == "PLAYER_ENTERING_WORLD" and GS.Nearby then
    GS.Nearby()
    if FLT.QoL and FLT.QoL.On and not GS._near then GS._near = true; FLT.QoL.On("gsNearby", GS.Nearby) end
  end
  -- (a gear swap fires once per slot: one pass a moment later)
  if pending then return end
  if C_Timer and C_Timer.After then pending = true; C_Timer.After(0.3, changed) else changed() end
end)
GS._changed = changed -- tests
-- (the character window may be made only when it is first opened)
if type(ToggleCharacter) == "function" and hooksecurefunc then
  hooksecurefunc("ToggleCharacter", function() if not charFS then charLabel() end end)
end
