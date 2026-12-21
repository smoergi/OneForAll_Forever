local ADDON, FLT = ...
-- 6.12.0-beta4 (user 08.12.2026: "einen questtracker innerhalb des dungeons. wir haben den tracker der bosse schon, moeglich waere ein
-- modul zum aufklappen, aehnlich wie der loot roll, nur an der seite, z.b. rechts. sollte alle verfuegbaren quests anzeigen und den
-- status ... quests die im dungeon erst begonnen werden koennen markieren wir ja bereits ... mit einem dungeon symbol"; "alle quest
-- teilen per button ... oben im kopfbereich"; "standardmaessig an, aber man kann es auf- und zu klappen ueber die funktion die wir auch
-- beim loot roll nutzen"): the quests of the dungeon you are in, as a list at the side of the dungeon tracker - what is in your log
-- with its objectives, what is ready to turn in, what you did not take, what is done. Own code; the idea of an on-screen quest list
-- is common. No events of its own: the dungeon tracker repaints it (RT.Paint, debounced on
-- QUEST_LOG_UPDATE) and nothing runs while the list is folded or you are outside a dungeon.
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local TQ = {}
FLT.TrackerQuests = TQ

local W, ROW_GAP, MAX_H = 236, 6, 460 -- (as wide as the tracker, so it also fits above and below it, beta25)
local MIN_H, TOP_H = 100, 760 -- own height (drag the grip)
local function Dock() return FLT.TrackerDock end
local panel, rows = nil, {}
local function cfg() return FLT.RunTracker and FLT.RunTracker.Cfg and FLT.RunTracker.Cfg() or {} end
local function plain(v) if FLT.IsSecret and FLT.IsSecret(v) then return nil end return v end

local function dungeon()
  local RT = FLT.RunTracker
  local c = RT and RT.Current and RT.Current()
  return c and (RT.active or (RT.DungeonByKey and RT.DungeonByKey(c.key))) or nil
end

-- the objective lines of a quest in the log: { text, done }
local function objectives(id)
  local out = {}
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    for _, o in ipairs(ok and type(list) == "table" and list or {}) do
      local text = type(o) == "table" and plain(o.text)
      if type(text) == "string" and text ~= "" then out[#out + 1] = { text, o.finished and true or false } end
    end
    if #out > 0 then return out end
  end
  local index = GetQuestLogIndexByID and plain(GetQuestLogIndexByID(id))
  if index and index > 0 and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
    for i = 1, plain(GetNumQuestLeaderBoards(index)) or 0 do
      local text, _, done = GetQuestLogLeaderBoard(i, index)
      text = plain(text)
      if type(text) == "string" and text ~= "" then out[#out + 1] = { text, done and true or false } end
    end
  end
  return out
end
TQ.Objectives = objectives -- also the quest preparation's "Do:" steps (6.14.0-beta11)

local function startsInside(q)
  local s = q.starts
  return type(s) == "string" and (s:find(" inside ", 1, true) or s:find("dropped by ", 1, true)) and true or false
end

-- the list: ready first, then the log, then what can still be taken inside, then what was not taken, done last
-- 6.14.0-beta17 (user 10.12.2026: "erledigte quests, bzw. fertige quests ... nach unten geschoben werden. dass man oben nur aktuelle hat"):
-- the quests still to do first, then the ones ready to turn in, done last (before: ready first)
local ORDER = { inlog = 1, inside = 2, open = 3, ready = 4, completed = 5 }
function TQ.List(d)
  local H = UI.DungeonHelpers
  local out, have, total = {}, 0, 0
  if not (d and H and H.getDungeonQuestStatus) then return out, 0, 0 end
  -- the boss a quest names in its objective: its place in the dungeon's boss order (beta5, user 08.12.2026: "reihenfolge waere schon
  -- sinnvoll") - inside a group the quests follow the way through the dungeon; a quest that names no boss comes after them
  local bossAt = {}
  for i, b in ipairs(d.bosses or {}) do if type(b.name) == "string" then bossAt[#bossAt + 1] = { b.name:lower(), i } end end
  local function bossOf(q)
    local text = type(q.objective) == "string" and q.objective:lower() or ""
    local best
    for _, b in ipairs(bossAt) do if text:find(b[1], 1, true) and (not best or b[2] < best) then best = b[2] end end
    return best or 999
  end
  -- beta25 (user 08.12.2026: "welche dungeonquests ich noch holen muss ... durch einen dungeonwirbel"): a quest whose next step is
  -- taken inside the dungeon (a chain step dropped by a boss) is one to fetch here, with that step named
  local stepIn = {}
  local QP = FLT.QuestPrep
  if QP and QP.Steps then
    local _, _, _, _, _, _, ins = QP.Steps(d) -- (6.14.0-beta13: the preparation leaves these steps out and hands them over here)
    for qid, e in pairs(ins or {}) do stepIn[qid] = e end
  end
  for _, q in ipairs(d.quests or {}) do
    local s = H.getDungeonQuestStatus(d, q)
    local kind
    if s == "ready" or s == "inlog" or s == "completed" then kind = s
    elseif s == "available" or s == "chain" then kind = (stepIn[q.id] or startsInside(q)) and "inside" or "open" end
    if kind then
      total = total + 1
      if kind ~= "open" and kind ~= "inside" then have = have + 1 end
      out[#out + 1] = { q = q, kind = kind, n = #out, boss = bossOf(q), step = kind == "inside" and stepIn[q.id] or nil }
    end
  end
  table.sort(out, function(a, b)
    if ORDER[a.kind] ~= ORDER[b.kind] then return ORDER[a.kind] < ORDER[b.kind] end
    if a.boss ~= b.boss then return a.boss < b.boss end
    return a.n < b.n
  end)
  return out, have, total
end

local COL = { ready = { 0.35, 1, 0.4 }, inlog = { 1, 0.82, 0.2 }, inside = { 0.95, 0.92, 0.82 }, open = { 0.62, 0.62, 0.62 }, completed = { 0.45, 0.62, 0.45 } }
local ICON = { ready = "Interface\\GossipFrame\\ActiveQuestIcon", inlog = "Interface\\GossipFrame\\IncompleteQuestIcon",
  inside = "Interface\\GossipFrame\\AvailableQuestIcon", open = "Interface\\GossipFrame\\AvailableQuestIcon",
  completed = "Interface\\RaidFrame\\ReadyCheck-Ready" }

local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, panel.child)
  r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetColorTexture(1, 1, 1, 0.045)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(14, 14); r.icon:SetPoint("TOPLEFT", 4, -4)
  r.door = r:CreateTexture(nil, "ARTWORK"); r.door:SetSize(16, 16); r.door:SetPoint("TOPRIGHT", -3, -3)
  r.hasDoor = r.door.SetAtlas and pcall(r.door.SetAtlas, r.door, "dungeon") or false
  r.name = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.name:SetPoint("TOPLEFT", 22, -4)
  r.name:SetPoint("RIGHT", -22, 0); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
  r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
  r.sub:SetPoint("RIGHT", -6, 0); r.sub:SetJustifyH("LEFT"); r.sub:SetSpacing(2)
  -- 6.14.0-beta16 (user 10.12.2026: "nur die fertigen quests die gruen sind!!!!"): a quest ready to turn in gets one small line
  r.tiny = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightExtraSmall"); r.tiny:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
  r.tiny:SetPoint("RIGHT", -6, 0); r.tiny:SetJustifyH("LEFT"); r.tiny:SetSpacing(1)
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0.3, 0.06)
  r:SetScript("OnClick", function(self)
    local d = dungeon()
    if d and self.q and UI.OpenDungeon then UI.OpenDungeon(d, nil, "quests", self.q.id) end
  end)
  r:SetScript("OnEnter", function(self)
    if not self.q then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(FLT.Name and FLT.Name(self.q.name) or self.q.name, 1, 0.82, 0.2)
    if self.q.objective then GameTooltip:AddLine(FLT.Name and FLT.Name(self.q.objective) or self.q.objective, 0.9, 0.9, 0.9, true) end
    if self.kind == "inside" then GameTooltip:AddLine(L["Starts inside the dungeon."], 0.4, 0.8, 1) end
    GameTooltip:AddLine(L["Click: open the quest in OneForAll"], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- dragging a row drags the list (the rows cover most of it)
  if Dock() then Dock().Drag(r, "quests") end
  rows[i] = r
  return r
end

-- where it hangs: UI/TrackerDock.lua (docked to the tracker or to the loot rolls, or free)
local function place() if Dock() then Dock().Place("quests") end end

function TQ.Refresh()
  if not (panel and panel:IsShown()) then return end
  local d = dungeon()
  local list, have, total = TQ.List(d)
  panel.count:SetText(total > 0 and string.format("%d / %d", have, total) or "")
  -- "Quests - <dungeon>", cut short when it would run into the count and the buttons
  local dn = d and (FLT.DungeonName and FLT.DungeonName(d.name) or d.name)
  panel.title:SetWidth(0); panel.title:SetText(dn and (L["Quests"] .. " - " .. dn) or L["Quests"])
  local room = W - 10 - 46 - (panel.count:GetStringWidth() or 0) - 12
  if (panel.title:GetStringWidth() or 0) > room then panel.title:SetWidth(room) end
  -- 6.14.0-beta17 (user 10.12.2026: "der kasten einer quest schliesst nun zu weit links ab, also rechts ist zu viel platz zum rand"):
  -- the rows take the whole width while there is no scroll bar, and leave its room only when it shows
  local function layout(w)
    local y = 0
    for i, e in ipairs(list) do
      local r = row(i)
      local q, c = e.q, COL[e.kind]
      r.q, r.kind = q, e.kind
      r.icon:SetTexture(ICON[e.kind]); r.icon:SetDesaturated(e.kind == "open")
      r.door:SetShown(r.hasDoor and (e.kind == "inside" or startsInside(q)) and e.kind ~= "completed")
      r.name:SetText(FLT.Name and FLT.Name(q.name) or q.name); r.name:SetTextColor(c[1], c[2], c[3])
      local sub, tiny
      if e.kind == "inlog" then
        local parts = {}
        for _, o in ipairs(objectives(q.id)) do parts[#parts + 1] = (o[2] and "|cff8fcf8f" or "|cffe0e0e0") .. o[1] .. "|r" end
        sub = #parts > 0 and table.concat(parts, "\n") or nil
      elseif e.kind == "ready" then
        -- 6.14.0-beta16 (user 10.12.2026: "nur den quest ueberschrift belaesst und eine zeile ... ausser bei dungeon turn ins" - "nur die
        -- fertigen quests die gruen sind!!!!"): only "Ready to turn in", small; a turn-in inside the dungeon also names its place
        local QP = FLT.QuestPrep
        local where = q.turnin and q.turnin ~= "" and QP and QP.InsidePlace and QP.InsidePlace(q.turnin)
          and (FLT.PlaceText and FLT.PlaceText(q.turnin) or q.turnin):gsub("%s*%(%-?[%d%.]+, %-?[%d%.]+%)$", "") or nil
        tiny = "|cff59ff66" .. L["Ready to turn in"] .. "|r" .. (where and ("\n|cffb0b0b0" .. where .. "|r") or "")
      elseif e.kind == "inside" and e.step then
        local st = e.step
        local label = st.kind == "turnin" and L["Turn in: %s"] or st.kind == "do" and L["Do: %s"] or L["Accept: %s"]
        sub = "|cff66ccff" .. string.format(label, FLT.Name and FLT.Name(st.name) or st.name)
          .. (st.place and ("\n" .. (FLT.PlaceText and FLT.PlaceText(st.place) or st.place)) or "") .. "|r"
      elseif e.kind == "inside" then
        sub = "|cff66ccff" .. (q.starts and (FLT.PlaceText and FLT.PlaceText(q.starts) or q.starts) or L["Starts inside the dungeon."]) .. "|r"
      elseif e.kind == "open" then
        sub = "|cff8a8a8a" .. L["Not in your quest log"] .. "|r"
      end
      r.sub:SetWidth(w - 28); r.sub:SetText(sub or ""); r.sub:SetShown(sub ~= nil)
      r.tiny:SetWidth(w - 28); r.tiny:SetText(tiny or ""); r.tiny:SetShown(tiny ~= nil)
      local h = tiny and (8 + (r.name:GetStringHeight() or 12) + (r.tiny:GetStringHeight() or 10))
        or (22 + (sub and ((r.sub:GetStringHeight() or 12) + 4) or 0))
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetSize(w, h); r:Show()
      y = y + h + ROW_GAP
    end
    return y
  end
  local h = tonumber(cfg().questsH)
  local y = layout(W - 12)
  h = h and math.max(MIN_H, math.min(TOP_H, h)) or math.max(70, math.min(MAX_H, y + 50))
  local over = y - ROW_GAP > h - 44
  if over then y = layout(W - 30) end
  panel.scroll:SetPoint("BOTTOMRIGHT", over and -24 or -6, 14)
  panel.child:SetWidth(over and W - 30 or W - 12)
  for i = #list + 1, #rows do rows[i]:Hide() end
  panel.empty:SetShown(#list == 0)
  panel.child:SetHeight(math.max(1, y))
  panel:SetHeight(h); panel.h = h
  -- the scroll bar only while there is something to scroll (user 08.12.2026: "da ist ein scrollbalken aber man kann nicht scrollen")
  local bar = panel.scroll.ScrollBar
  if type(bar) == "table" and bar.SetShown then bar:SetShown(over) end
  if not over and panel.scroll.SetVerticalScroll then panel.scroll:SetVerticalScroll(0) end
  local g = IsInGroup and IsInGroup() and true or false
  if panel.share.plate then panel.share.plate:SetEnabledLook(g) end
  if panel.share.icon then panel.share.icon:SetAlpha(g and 1 or 0.4); if FLT.Desat then FLT.Desat(panel.share.icon, not g) end end
  place()
end

function TQ.Toggle()
  if not panel then return end
  local open = not panel:IsShown()
  cfg().questsFolded = (not open) or nil -- (kept: folded stays folded in the next dungeon)
  panel:SetShown(open)
  if open then TQ.Refresh() end
  if Dock() then Dock().PlaceAll() end -- (what hangs on the list moves to the list's place)
end

-- on the tracker's side line: the handle that folds the list (UI/RunTracker.lua calls this once it built its window)
function TQ.Attach(f)
  if panel then return end
  panel = CreateFrame("Frame", nil, f); panel._ofaNoBG = true; panel.owner = f
  panel.bg = UI.UnmarkBG(UI.FramedPanel(panel))
  panel:SetSize(W, 120); panel:SetFrameStrata("MEDIUM"); panel:EnableMouse(true)
  local title = FLT.NewFS(panel, nil, "OVERLAY", "GameFontNormal"); title:SetPoint("TOPLEFT", 10, -8); title:SetText(L["Quests"])
  title:SetWordWrap(false); panel.title = title
  panel.count = FLT.NewFS(panel, nil, "OVERLAY", "GameFontHighlightSmall"); panel.count:SetPoint("LEFT", title, "RIGHT", 6, 0)
  panel.count:SetTextColor(0.75, 0.75, 0.75)
  -- "Share" in the head: the next quest your group can still take (the game lets an addon share one quest per click)
  -- 6.13.0-beta15 (user 09.12.2026: a list dragged off the tracker was taken for a window of its own): an X that switches the list
  -- off (the same as its tick in the tracker's "+" menu) and the dungeon's name in the head
  local x = UI.CloseButton(panel, function() if panel:IsShown() then TQ.Toggle() end end); x:SetPoint("TOPRIGHT", -5, -6); x:SetSize(18, 16)
  panel.close = x
  -- 6.13.0-beta17 (user 09.12.2026: "share button ... als symbol anzeigen wie in den dungeon quests, aber in der gleichen groesse wie das
  -- X"): the share arrow, always there - greyed out while you are not in a group
  local share = UI.GoldButton(panel, "", 18, 16, (UI.ASSET_ROOT or "") .. "icon_share", 10); share.iconGap = 0
  if share.icon then share.icon:ClearAllPoints(); share.icon:SetSize(12, 12); share.icon:SetPoint("CENTER", 0, 0) end
  share:SetPoint("RIGHT", x, "LEFT", -2, 0)
  local function grouped() return IsInGroup and IsInGroup() and true or false end
  share:SetScript("OnClick", function() local d = dungeon(); if grouped() and d and FLT.ShareAllQuests then FLT.ShareAllQuests(d) end end)
  share:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Share all Quests"], 1, 0.82, 0.2)
    GameTooltip:AddLine(L["Shares your quests of this dungeon with the group members who can still take them. The game shares one quest per click: click again for the next one."], 0.9, 0.9, 0.9, true)
    if not grouped() then GameTooltip:AddLine(L["You are not in a group."], 1, 0.4, 0.4) end
    GameTooltip:Show()
  end)
  share:SetScript("OnLeave", function() GameTooltip:Hide() end)
  panel.share = share
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 6, -30); sf:SetPoint("BOTTOMRIGHT", -24, 14)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(W - 30, 1); sf:SetScrollChild(child)
  panel.scroll, panel.child = sf, child
  panel.empty = FLT.NewFS(panel, nil, "OVERLAY", "GameFontDisableSmall"); panel.empty:SetPoint("TOPLEFT", 12, -36)
  panel.empty:SetPoint("RIGHT", -12, 0); panel.empty:SetJustifyH("LEFT"); panel.empty:SetText(L["No quests for you in this dungeon."])
  -- docking, dragging and the height grip are the tracker modules' common ones (UI/TrackerDock.lua); shown / hidden with the "+"
  -- in the tracker's head (the handle on the tracker's side line is gone, beta25)
  if Dock() then
    Dock().Register("quests", panel, f, L["Quests"], function() return panel:IsShown() end, TQ.Toggle)
    panel.grip = Dock().Grip("quests", "questsH", MIN_H, TOP_H, TQ.Refresh)
  end
  panel:SetShown(not cfg().questsFolded) -- open when the player switched it on (off by default since 6.13.0-beta16, see RunTracker.lua cfg)
  place()
end
function TQ.SetAlpha(a) if panel and panel.bg then panel.bg:SetColor(0.045, 0.045, 0.055, a) end end
TQ._panel = function() return panel end -- tests
