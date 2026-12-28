local _, FLT = ...
-- Quality of Life, Quests: Quests: accept / turn in by themselves, gossip; XP of completed quests on the experience bar.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local msg, paused = P.msg, P.paused

-- ---------------------------------------------------------------------------
-- Quests
-- ---------------------------------------------------------------------------
-- grey quests are not accepted by themselves (6.1.5, user 05.11.)
local function grey(id, level, trivial)
  if trivial then return true end
  return FLT.IsQuestGrey and FLT.IsQuestGrey(id, level) or false
end
local function questDetail()
  if not (QoL.Get("autoAccept") and not QoL.QuestPaused() and AcceptQuest) then return end
  if grey(GetQuestID and GetQuestID()) then return end
  AcceptQuest()
end
-- quests that take battleground marks (Warsong Gulch, Arathi Basin, Alterac Valley) are not turned in by themselves:
-- the marks are worth keeping for other rewards (user 05.11.)
QoL.MARKS = { [20558] = true, [20559] = true, [20560] = true } -- (a table field: the file is at 200 locals)
local function takesMarks()
  if not (GetNumQuestItems and GetQuestItemLink) then return false end
  for i = 1, GetNumQuestItems() or 0 do
    local link = GetQuestItemLink("required", i)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if id and QoL.MARKS[id] then return true end
  end
  return false
end
local function questProgress()
  if not (QoL.Get("autoTurnIn") and not QoL.QuestPaused() and IsQuestCompletable and IsQuestCompletable() and CompleteQuest) then return end
  if takesMarks() then msg(L["Not turned in automatically: this quest takes your battleground marks."]); return end
  CompleteQuest()
end
-- 6.2.10-beta16 (Discord thunderous_one 16.11.: a quest with two reward choices handed out the cloth head by itself after
-- the player came back to the NPC): reward choices were already left alone (n > 1), but a count read too early (0) would
-- have turned the quest in with GetQuestReward(0). Now the turn-in waits a moment, reads the count again, asks the quest
-- log too (its reward data is there since the quest was accepted) and gives up on any doubt.
function QoL.ChoicesInLog(id)
  if not (id and id > 0 and GetNumQuestLogChoices) then return 0 end
  local ok, n = pcall(GetNumQuestLogChoices, id, true)
  return ok and tonumber(n) or 0
end
local function questComplete()
  if not QoL.Get("autoTurnIn") or QoL.QuestPaused() or not GetQuestReward then return end
  local n = GetNumQuestChoices and GetNumQuestChoices() or 0
  local id = GetQuestID and GetQuestID() or 0
  if n > 1 or QoL.ChoicesInLog(id) > 1 then return end -- reward choices stay manual
  local title = GetTitleText and GetTitleText()
  local function turnIn()
    if QoL.QuestPaused() or not (QuestFrame and QuestFrame:IsShown()) then return end
    if (GetTitleText and GetTitleText()) ~= title or (GetQuestID and GetQuestID() or 0) ~= id then return end
    local now = GetNumQuestChoices and GetNumQuestChoices() or 0
    if now ~= n or now > 1 or QoL.ChoicesInLog(id) > 1 then return end
    if title and GetTime then QoL.recentTurnIn[title] = GetTime() end
    GetQuestReward(now)
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.3, turnIn) else turnIn() end
end
-- repeatable quests are left alone (6.2.5, Discord kersey 11.11.: Mangletooth's repeatable Blood Shard quests were turned
-- in again and again, the other quests never). Gossip and the available list say "repeatable"; for the active list of a
-- quest greeting the quest log is asked, and a quest turned in a moment ago is not picked again (the loop's safety net)
-- (table fields, not locals: the file is at 200 locals)
QoL.recentTurnIn = {} -- [title] = GetTime() of the automatic turn-in
function QoL.RepeatableID(id)
  return id and C_QuestLog and C_QuestLog.IsRepeatableQuest and C_QuestLog.IsRepeatableQuest(id) or false
end
function QoL.JustTurnedIn(title)
  local t = title and QoL.recentTurnIn[title]
  return t and GetTime and GetTime() - t < 60 or false
end
local function questGreeting()
  if QoL.QuestPaused() then return end
  if QoL.Get("autoTurnIn") and GetNumActiveQuests then
    for i = 1, GetNumActiveQuests() or 0 do
      local title, complete = GetActiveTitle(i)
      local id = GetActiveQuestID and GetActiveQuestID(i)
      if complete and not QoL.RepeatableID(id) and not QoL.JustTurnedIn(title) then SelectActiveQuest(i); return end
    end
  end
  if QoL.Get("autoAccept") and GetNumAvailableQuests then
    for i = 1, GetNumAvailableQuests() or 0 do
      local trivial, _, rep, _, id
      if GetAvailableQuestInfo then trivial, _, rep, _, id = GetAvailableQuestInfo(i) end
      if not rep and not grey(id, nil, trivial) then SelectAvailableQuest(i); return end
    end
  end
end
-- flight master: straight to the flight map (6.1.5, user 05.11.) - not when it also has quests, not with Shift
local function taxiOption()
  if not (C_GossipInfo and C_GossipInfo.GetOptions) then return nil end
  if #(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) > 0 then return nil end
  if #(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) > 0 then return nil end
  for _, o in ipairs(C_GossipInfo.GetOptions() or {}) do
    local icon = o.icon
    if o.type == "taxi" or icon == 132057 or (type(icon) == "string" and icon:lower():find("taxi")) then return o end
  end
end
-- skip the talk at service NPCs (6.2.13, user 20.11.: "gossip ueberspringen wie Dialoge, Bank, etc"; a drop-down with each
-- service on its own, all off at first start): only when the NPC has no quests for you and exactly ONE option, and that
-- one is the service; Shift talks normally. The client's gossip icons (Interface\GossipFrame\*GossipIcon, Mainline file
-- IDs) - auctioneer / stable master / guild bank by the icon path where the client gives one (im Spiel pruefen)
QoL.GOSSIP_SERVICES = {
  { "gossipVendor", { [132060] = true }, "vendor" },
  { "gossipBank", { [132050] = true }, "banker" },
  { "gossipTrainer", { [132058] = true }, "trainer" },
  { "gossipAuction", {}, "auction" },
  { "gossipStable", {}, "stable" },
  { "gossipGuildBank", {}, "guildbank" },
  { "gossipTabard", { [132056] = true }, "tabard" },
  { "gossipBattle", { [132051] = true }, "battlemaster" },
}
function QoL.ServiceOption() -- (a field, not a local: this file is at the 200 locals limit)
  if not (C_GossipInfo and C_GossipInfo.GetOptions) then return nil end
  if #(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) > 0 then return nil end
  if #(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) > 0 then return nil end
  local opts = C_GossipInfo.GetOptions() or {}
  if #opts ~= 1 then return nil end
  local o = opts[1]
  local icon = o.icon
  local path = type(icon) == "string" and icon:lower() or nil
  for _, sv in ipairs(QoL.GOSSIP_SERVICES) do
    if QoL.Get(sv[1]) and (sv[2][icon] or (path and path:find(sv[3], 1, true)) or o.type == sv[3]) then return o end
  end
end
local function gossipShow()
  if not C_GossipInfo then return end
  if not paused() then -- (Shift: no shortcuts to the flight map / the services)
    if QoL.Get("flightMapNow") then
      local o = taxiOption()
      if o and o.gossipOptionID and C_GossipInfo.SelectOption then C_GossipInfo.SelectOption(o.gossipOptionID); return end
    end
    local o = QoL.ServiceOption()
    if o and o.gossipOptionID and C_GossipInfo.SelectOption then C_GossipInfo.SelectOption(o.gossipOptionID); return end
  end
  if QoL.QuestPaused() then return end
  if QoL.Get("autoTurnIn") and C_GossipInfo.GetActiveQuests then
    for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
      if q.isComplete and q.questID and not q.repeatable and (q.frequency or 0) == 0 and not QoL.RepeatableID(q.questID)
        and not QoL.JustTurnedIn(q.title) then C_GossipInfo.SelectActiveQuest(q.questID); return end
    end
  end
  if QoL.Get("autoAccept") and C_GossipInfo.GetAvailableQuests then
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
      if q.questID and not q.repeatable and (q.frequency or 0) == 0 and not grey(q.questID, q.questLevel, q.isTrivial) then
        C_GossipInfo.SelectAvailableQuest(q.questID); return
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- XP from completed quests (marker on the experience bar + tooltip line)
-- ---------------------------------------------------------------------------
local fallbackXP
local function questFallbackXP(questID)
  if not fallbackXP then
    fallbackXP = {}
    for _, d in ipairs(FLT.DUNGEONS or {}) do
      for _, q in ipairs(d.quests or {}) do if q.id and q.liveXPFallback then fallbackXP[q.id] = q.liveXPFallback end end
    end
  end
  return fallbackXP[questID]
end
local function rewardXP(questID, index)
  if GetQuestLogRewardXP and questID then
    local ok, xp = pcall(GetQuestLogRewardXP, questID)
    if ok and tonumber(xp) and xp > 0 then return xp end
  end
  return questFallbackXP(questID) or 0
end
-- "Only tracked quests" (6.2.2, Discord 09.11., Deaders; off): a quest counts only while it is watched in the tracker
local function watched(questID, index)
  if C_QuestLog and C_QuestLog.GetQuestWatchType and questID then
    local ok, w = pcall(C_QuestLog.GetQuestWatchType, questID)
    if ok then return w ~= nil end
  end
  if IsQuestWatched and index then local ok, w = pcall(IsQuestWatched, index); if ok then return w and true or false end end
  return true
end
-- list (optional, 6.2.0, user 07.11.): filled with { title, xp } of each quest for the tooltip of the XP bar
function QoL.CompletedQuestXP(list)
  local total, n = 0, 0
  local onlyWatched = QoL.Get("questXPTracked")
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
      local info = C_QuestLog.GetInfo(i)
      if info and not info.isHeader and info.questID then
        local complete = C_QuestLog.IsComplete and C_QuestLog.IsComplete(info.questID)
        if complete and (not onlyWatched or watched(info.questID, i)) then
          local xp = rewardXP(info.questID, i)
          total = total + xp; n = n + 1
          if list then list[#list + 1] = { info.title or "?", xp } end
        end
      end
    end
  elseif GetNumQuestLogEntries and GetQuestLogTitle then
    for i = 1, GetNumQuestLogEntries() or 0 do
      local title, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
      if not isHeader and (isComplete == 1 or isComplete == true) and (not onlyWatched or watched(questID, i)) then
        local xp = rewardXP(questID, i)
        total = total + xp; n = n + 1
        if list then list[#list + 1] = { title or "?", xp } end
      end
    end
  end
  return total, n
end

local xpMarker, xpCap, xpBar, xpHooked -- xpHooked = { line = tooltip hook, done = { XP bars that have it } }
P.xpPending = nil
-- Each status bar container has its own XP bar: with a tracked reputation the game shows the
-- reputation in one container and the XP in the other, so take the XP bar that is shown
-- (Discord sparklebeard 09.11.: quest XP gone while a reputation was tracked).
local findXPBar
do
  -- XP bars below c (depth levels of children): the first shown one, else remember the first hidden one in acc
  local function scanXP(c, depth, acc)
    if type(c) ~= "table" or not c.GetChildren then return end
    for _, ch in ipairs({ c:GetChildren() }) do
      if ch.ExhaustionTick or ch.ExhaustionLevelFillBar then
        local sb = ch.StatusBar or ch
        if sb.GetMinMaxValues then
          if not ch.IsVisible or ch:IsVisible() then return sb, ch end
          if not acc[1] then acc[1], acc[2] = sb, ch end
        end
      elseif depth > 1 then
        local sb, h = scanXP(ch, depth - 1, acc)
        if sb then return sb, h end
      end
    end
  end
  local acc, lastBar, lastHolder = {}, nil, nil
  local function search()
    -- the old bar only while it is shown (6.2.11, Discord jadyn_karn 16.11.: quest XP gone for several players - a hidden
    -- MainMenuExpBar, e.g. from another addon, was taken although the game shows its status bars)
    local old = type(MainMenuExpBar) == "table" and MainMenuExpBar
    if old and (not old.IsVisible or old:IsVisible()) then return old, old end
    wipe(acc)
    for _, cname in ipairs({ "MainStatusTrackingBarContainer", "SecondaryStatusTrackingBarContainer", "StatusTrackingBarManager" }) do
      local sb, h = scanXP(_G[cname], 1, acc)
      if sb then return sb, h end
    end
    -- Bartender4 moves the game's XP bar into containers of its own under BT4BarStatus (6.2.11-beta23, Discord jadyn_karn
    -- 17.11., /fstack: BT4BarStatus.content.<frame>.<frame>.<bar>); the game's own containers stay hidden
    local sb, h = scanXP(_G.BT4BarStatus, 4, acc)
    if sb then return sb, h end
    if old and not acc[1] then return old, old end
    return acc[1], acc[2]
  end
  findXPBar = function()
    -- the bar found last time while it is still shown (no search on every XP / quest update)
    if lastHolder and (not lastHolder.IsVisible or lastHolder:IsVisible()) then return lastBar, lastHolder end
    local sb, h = search()
    if h and (not h.IsVisible or h:IsVisible()) then lastBar, lastHolder = sb, h else lastBar, lastHolder = nil, nil end
    return sb, h
  end
end
local function updateXP()
  if not QoL.Get("questXP") then if xpMarker then xpMarker:Hide(); xpCap:Hide() end; return end
  local bar, holder = findXPBar()
  if not bar then return end
  if not xpMarker then
    xpMarker = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    xpMarker:SetColorTexture(1, 0.82, 0.25, 0.45)
    -- the pointed end, like the bar's own end (user 11.11. 23:13: "am Ende abrunden")
    xpCap = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    if xpCap.SetTexture then FLT.SetTex(xpCap, "Interface\\AddOns\\OneForAll\\Assets\\xp_cap") end
    if xpCap.SetVertexColor then xpCap:SetVertexColor(1, 0.82, 0.25, 0.45) end
  elseif xpBar ~= bar then
    xpMarker:SetParent(bar); xpCap:SetParent(bar) -- the shown XP bar changed (reputation tracked / untracked)
  end
  xpBar = bar
  if not xpHooked then
    xpHooked = { done = {}, mgr = {} }
    -- the game swaps the bars when a reputation is tracked or untracked: follow it (fires only then)
    xpHooked.swap = function()
      if QoL.Get("questXP") and not P.xpPending and C_Timer and C_Timer.After then
        P.xpPending = true
        C_Timer.After(0.5, function() P.xpPending = false; updateXP() end)
      end
    end
    local quests = {} -- reused (only while the tooltip is built)
    local function byXP(a, b) return a[2] > b[2] end
    local function addLine(self)
      if not QoL.Get("questXP") then return end
      local function add()
        wipe(quests)
        local xp, n = QoL.CompletedQuestXP(quests)
        if n <= 0 or not GameTooltip:IsShown() or GameTooltip.ofaQuestXP then return end
        GameTooltip.ofaQuestXP = true
        local num = BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or tostring(xp)
        local max = UnitXPMax and UnitXPMax("player") or 0
        local pct = max > 0 and string.format("  (%d%%)", math.floor(xp / max * 100 + 0.5)) or ""
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(string.format(L["Finished quests: %d"], n), 1, 0.82, 0.25)
        GameTooltip:AddLine(string.format(L["Turn them in for +%s XP"], num) .. pct, 1, 1, 1)
        -- each quest with its XP (user 07.11.: the count looked too high - a talk quest counts as done in the game)
        table.sort(quests, byXP)
        for i = 1, math.min(10, #quests) do
          local q = quests[i]
          GameTooltip:AddDoubleLine("  " .. q[1], BreakUpLargeNumbers and BreakUpLargeNumbers(q[2]) or tostring(q[2]), 0.85, 0.85, 0.85, 0.85, 0.85, 0.85)
        end
        GameTooltip:Show()
      end
      if C_Timer and C_Timer.After then C_Timer.After(0, add) else add() end
    end
    xpHooked.line = addLine
    if GameTooltip and GameTooltip.HookScript then GameTooltip:HookScript("OnHide", function(t) t.ofaQuestXP = nil end) end
  end
  -- the manager that swaps the bars: the game's, and Bartender4's own one above the bar (each hooked once)
  local m = holder and holder.GetParent and holder:GetParent()
  for _, mgr in ipairs({ _G.StatusTrackingBarManager, m, m and m.GetParent and m:GetParent() }) do
    if hooksecurefunc and type(mgr) == "table" and type(mgr.UpdateBarsShown) == "function" and not xpHooked.mgr[mgr] then
      xpHooked.mgr[mgr] = true; hooksecurefunc(mgr, "UpdateBarsShown", xpHooked.swap)
    end
  end
  -- tooltip line on every XP bar we use (each container has its own); only frames that already
  -- show the game's tooltip (adding an OnEnter to another frame would catch the mouse and hide it)
  if not xpHooked.done[holder or bar] then
    xpHooked.done[holder or bar] = true
    for _, f in ipairs({ holder, bar }) do
      if f and f.HookScript and f.GetScript and f:GetScript("OnEnter") then pcall(f.HookScript, f, "OnEnter", xpHooked.line) end
    end
  end
  local xp = QoL.CompletedQuestXP()
  local cur, max = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
  local w = bar:GetWidth() or 0
  xpCap:Hide()
  if xp <= 0 or max <= 0 or w <= 0 then xpMarker:Hide(); return end
  -- measure the track on the game's own fill (user 11.11.2026: at a full bar the mark stuck out past the end cap, and
  -- guessing the cap with fixed insets put the mark on top of the fill in beta2): the fill starts where the track starts
  -- and its width is cur/max of the track, so the track's 100 % end is where the fill would end at a full bar
  local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  local bl = bar.GetLeft and bar:GetLeft()
  local fl, fr = fill and fill.GetLeft and fill:GetLeft(), fill and fill.GetRight and fill:GetRight()
  local frac = cur / max
  local start, full = 0, w
  if bl and fl and fr and frac >= 0.05 and fr > fl then
    local s0, f0 = fl - bl, (fr - fl) / frac
    if s0 >= 0 and f0 > w * 0.5 and s0 + f0 <= w * 1.05 then start, full = s0, math.min(f0, w - s0) end
  end
  local x1 = start + full * math.min(1, frac)
  local x2 = start + full * math.min(1, (cur + xp) / max)
  -- height of the game's own fill (the bar frame is taller: a full-height mark showed outside the frame, beta3);
  -- the track ends in a point: measured on the user's screenshots (11.11. 23:04 / 23:27, beta7 stopped ~5 px short)
  -- the point starts 0.27 fill heights before the 100 % end and ends 0.08 after it - the mark ends there with the same point (Assets/xp_cap.tga)
  local top, bottom, hf = 0, 0, bar.GetHeight and bar:GetHeight() or 0
  local bt, bb = bar.GetTop and bar:GetTop(), bar.GetBottom and bar:GetBottom()
  local ft, fb = fill and fill.GetTop and fill:GetTop(), fill and fill.GetBottom and fill:GetBottom()
  if bt and bb and ft and fb and ft > fb and ft <= bt + 1 and fb >= bb - 1 then top, bottom, hf = ft - bt, fb - bb, ft - fb end
  local tipStart, tipEnd = start + full - hf * 0.27, start + full + hf * 0.08
  local capped = x2 >= tipStart
  if capped then x2 = tipStart end
  if x2 - x1 < 1 and not capped then xpMarker:Hide(); return end
  xpMarker:ClearAllPoints()
  xpMarker:SetPoint("TOPLEFT", bar, "TOPLEFT", x1, top); xpMarker:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x1, bottom)
  xpMarker:SetWidth(math.max(x2 - x1, 0.01)); if x2 - x1 >= 1 then xpMarker:Show() else xpMarker:Hide() end
  if capped then
    local cx = math.max(x1, tipStart)
    xpCap:ClearAllPoints()
    xpCap:SetPoint("TOPLEFT", bar, "TOPLEFT", cx, top); xpCap:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", cx, bottom)
    xpCap:SetWidth(math.max(tipEnd - tipStart, 1)); xpCap:Show()
  end
end

-- used by the other parts
P.questDetail, P.questProgress, P.questComplete, P.questGreeting, P.gossipShow, P.updateXP = questDetail, questProgress, questComplete, questGreeting, gossipShow, updateXP
