-- The next talent of a preset marked in the game's own talent window (N) - 6.24.0, user 29.12.2026: "anhand unserer reihenfolge ein glow
-- kommt, welches talent das naechste ist". A small bar at the bottom left of that window chooses the preset (OneForAllCharDB.talentGuide
-- [specialization 1 / 2] = the preset's id; nothing chosen = no mark) and says what comes next; the talent itself gets a pulsing frame.
-- All of it only with the Quality of Life option "talentGuide" (off by default, user 29.12.2026).
-- Only reads the game's window and lays own frames over it - it never clicks, buys or changes anything there.
local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local UI = FLT.UI
local TG = {}
FLT.TalentGuide = TG

-- What to take next. rankOf(nodeID) = the points the character has there (nil = no such talent), openTo(nodeID) = its row and arrows
-- allow a point. -> list of { nodeID=, rank= }, exact (one entry = exactly the next one; empty list = nothing is missing),
-- target (with one entry: the rank to reach there before the order goes on with another talent)
function TG.Next(preset, rankOf, openTo)
  local ordered, closed, target, ref = nil, nil, nil, {}
  local run -- still in the row of points of the ordered one (points the character has already do not break it)
  for _, e in ipairs(FLT.TalentPresets.Order(preset)) do
    ref[e.nodeID] = e.rank
    local have = rankOf(e.nodeID)
    if ordered then
      if run and e.nodeID == ordered.nodeID then target = e.rank elseif have and have < e.rank then run = false end
    else
      -- (an order can ask for a talent too early, after a point was taken out of its middle: then the next one that is open)
      if have and have < e.rank then if openTo(e.nodeID) then ordered, target, run = e, e.rank, true else closed = closed or e end end
    end
  end
  -- points without a place in the order (older presets, links without one): any of them that can be taken
  local loose, any, known = {}, false, next(preset.ranks) == nil
  for nodeID, rank in pairs(preset.ranks) do
    local have = rankOf(nodeID)
    known = known or have ~= nil
    if have and have < rank and rank > (ref[nodeID] or 0) then
      any = true
      if openTo(nodeID) then loose[#loose + 1] = { nodeID = nodeID, rank = have + 1 } end
    end
  end
  if not ordered and #loose == 0 then ordered, target = closed, closed and closed.rank end
  if ordered then return { ordered }, true, target end
  table.sort(loose, function(a, b) return a.nodeID < b.nodeID end)
  return loose, known and not any
end

local bar, frame
local marks = {}
local pending
local function enabled() return FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("talentGuide") and true or false end

local function classID() return select(3, UnitClass("player")) end
-- the specialization whose talents the window shows (dual specialization: each has its own preset). Asked by the configuration, not by
-- the tab: opened again, the window shows the active one while the tab still says the other
local function group()
  local shown, get = frame:GetConfigID(), C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup
  if shown and get then
    for g = 1, 2 do local ok, id = pcall(get, g); if ok and id == shown then return g end end
  end
  local ok, tab = pcall(frame.GetTab, frame); return ok and tonumber(tab) or 1
end
local function chosen()
  local g = type(OneForAllCharDB) == "table" and OneForAllCharDB.talentGuide
  local id = g and g[group()]
  if not id then return nil end
  for _, p in ipairs(FLT.TalentPresets.List(classID())) do if p.id == id then return p end end
end

local function mark(i)
  local m = marks[i]
  if m then return m end
  m = CreateFrame("Frame", nil, frame); m:Hide()
  local glow = m:CreateTexture(nil, "OVERLAY"); FLT.SetTex(glow, UI.ASSET_ROOT .. "talent_glow")
  glow:SetPoint("TOPLEFT", -14, 14); glow:SetPoint("BOTTOMRIGHT", 14, -14); glow:SetVertexColor(1, 0.85, 0.2, 1); glow:SetBlendMode("ADD")
  local ring = m:CreateTexture(nil, "OVERLAY", nil, 1); FLT.SetTex(ring, UI.ASSET_ROOT .. "talent_frame")
  ring:SetPoint("TOPLEFT", -4, 4); ring:SetPoint("BOTTOMRIGHT", 4, -4); ring:SetVertexColor(1, 0.9, 0.35, 1); ring:SetBlendMode("ADD")
  local ag = m:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
  local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(1); a:SetToAlpha(0.35); a:SetDuration(0.7); a:SetSmoothing("IN_OUT")
  m:SetScript("OnShow", function() ag:Play() end); m:SetScript("OnHide", function() ag:Stop() end)
  marks[i] = m
  return m
end

local function update()
  pending = nil
  if not (bar and frame:IsVisible() and enabled()) then return end
  local n, text = 0, ""
  local inspecting = frame.IsInspecting and frame:IsInspecting()
  bar:SetShown(not inspecting)
  if not inspecting then
    local p, configID = chosen(), frame:GetConfigID()
    bar.pick:SetLabel(p and FLT.TalentPresets.Name(p) or L["No preset"]); bar.pick:SetWidth(150)
    if p and configID then
      local infos = {}
      local function info(nodeID)
        if infos[nodeID] == nil then
          local ok, ni = pcall(C_Traits.GetNodeInfo, configID, nodeID)
          infos[nodeID] = ok and type(ni) == "table" and (ni.ID or 1) ~= 0 and ni or false
        end
        return infos[nodeID]
      end
      local function rankOf(nodeID)
        local ni = info(nodeID); if not ni then return nil end
        local have = ni.ranksPurchased or ni.currentRank or 0
        return ni.maxRanks and have >= ni.maxRanks and math.huge or have -- full: a preset from before a patch may want more ranks
      end
      local function openTo(nodeID) local ni = info(nodeID); return ni and ni.isAvailable ~= false and ni.meetsEdgeRequirements ~= false end
      local list, exact, target = TG.Next(p, rankOf, openTo)
      if #list == 0 then
        text = next(p.ranks) and (exact and "|cff66ff66" .. L["You have every point of this preset."] .. "|r" or L["Nothing of this preset can be taken right now."])
          or L["This preset is empty."]
      elseif exact then
        local ni = info(list[1].nodeID)
        local _, _, _, name = FLT.TalentPresets.Details(configID, ni, p.entries[list[1].nodeID])
        text = string.format(L["Next: %s  %s"], string.format("|cffffd200%s|r %d/%d", name or "?", rankOf(list[1].nodeID), ni.maxRanks or target),
          string.format("|cff7fd5ff%d/%d|r", math.min(target, ni.maxRanks or target), ni.maxRanks or target)) -- the points it has now, as on its button, and where to go (user 29.12.2026)
      else
        text = L["No point order here: take any marked talent."]
      end
      for _, e in ipairs(list) do
        local b = frame:GetTalentButtonByNodeID(e.nodeID)
        if b and b:IsShown() then
          n = n + 1
          local m = mark(n)
          m:ClearAllPoints(); m:SetAllPoints(b); m:SetFrameLevel((b:GetFrameLevel() or 1) + 5); m:Show()
        end
      end
    end
  end
  for i = n + 1, #marks do marks[i]:Hide() end
  bar.text:SetText(text)
end
-- the game's window redraws its buttons one frame after its events: look at them after that, once per burst
function TG.Refresh()
  if pending or not (bar and frame:IsVisible() and enabled()) then return end
  pending = true
  C_Timer.After(0.05, function() FLT.SafeCall("TalentGuide", update) end)
end

local function pick(owner)
  local opts = { { key = 0, label = L["No preset"] } }
  for _, p in ipairs(FLT.TalentPresets.List(classID())) do opts[#opts + 1] = { key = p.id, label = FLT.TalentPresets.Name(p) } end
  local p = chosen()
  UI.OpenDropDown(owner, opts, p and p.id or 0, function(id)
    if type(OneForAllCharDB) ~= "table" then return end
    OneForAllCharDB.talentGuide = OneForAllCharDB.talentGuide or {}
    OneForAllCharDB.talentGuide[group()] = id ~= 0 and id or nil
    TG.Refresh()
  end)
end

local EVENTS = { "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED", "INSPECT_READY",
  "TRAIT_TREE_CHANGED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" }
-- the window opens or the option is switched: with it off nothing is shown and nothing listened to
function TG.Apply()
  if not bar then return end
  if frame:IsVisible() and enabled() then
    for _, e in ipairs(EVENTS) do pcall(bar.RegisterEvent, bar, e) end
    TG.Refresh() -- (shows the bar, but not over an inspected player's talents)
  else
    bar:UnregisterAllEvents(); bar:Hide()
    for _, m in ipairs(marks) do m:Hide() end
  end
end
local function attach()
  local psf = _G.PlayerSpellsFrame
  local tf = type(psf) == "table" and psf.TalentsFrame
  if type(tf) ~= "table" then return false end
  if bar then return true end
  if not (tf.GetTalentButtonByNodeID and tf.GetConfigID and tf.GetTab and C_Traits and C_Traits.GetNodeInfo) then return true end -- another client
  frame = tf
  local b = CreateFrame("Frame", nil, tf); b:SetSize(420, 24); b:SetFrameLevel((tf:GetFrameLevel() or 1) + 950)
  b:SetPoint("BOTTOMLEFT", tf, "BOTTOMLEFT", 14, 7)
  local logo = b:CreateTexture(nil, "ARTWORK"); logo:SetSize(20, 20); logo:SetPoint("LEFT")
  logo:SetTexture(FLT.LogoTexture and FLT.LogoTexture("round") or (UI.ASSET_ROOT .. "logo_round_teal")); if FLT.TintLogo then FLT.TintLogo(logo) end
  b.pick = UI.GoldButton(b, L["No preset"], 150, 22, nil, 11); b.pick:SetPoint("LEFT", 26, 0)
  b.pick._label:SetWidth(118); if b.pick._label.SetWordWrap then b.pick._label:SetWordWrap(false) end
  local ar = b.pick:CreateTexture(nil, "OVERLAY"); ar:SetSize(12, 12); ar:SetPoint("RIGHT", -6, 0)
  FLT.SetTex(ar, UI.ASSET_ROOT .. "chevron"); ar:SetTexCoord(0, 0.5, 0, 1)
  UI.NewMark(b.pick, string.format(L["New in OneForAll %s."], "6.24.0")):SetPoint("RIGHT", b.pick, "TOPRIGHT", 2, -1)
  b.text = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlight"); b.text:SetPoint("LEFT", b.pick, "RIGHT", 10, 0); b.text:SetWidth(320); if b.text.SetWordWrap then b.text:SetWordWrap(false) end; b.text:SetJustifyH("LEFT")
  b.pick:SetScript("OnClick", pick)
  b.pick:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["OneForAll: talent preset"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Choose one of your Talent Trees presets: the talent for your next point gets a glowing frame, in the point order of the preset."], 1, 1, 1, true)
    GameTooltip:AddLine(L["Light blue: the points to reach there before another talent comes."], 0.5, 0.84, 1, true)
    GameTooltip:AddLine(L["Each specialization remembers its own preset. OneForAll never spends a point for you."], 0.7, 0.7, 0.7, true); GameTooltip:Show()
  end)
  b.pick:SetScript("OnLeave", function() GameTooltip:Hide() end)
  bar = b
  -- listens only while the window is open
  b:SetScript("OnEvent", TG.Refresh)
  tf:HookScript("OnShow", TG.Apply)
  tf:HookScript("OnHide", function() TG.Apply(); b:UnregisterAllEvents(); if enabled() then UI.CloseDropDown() end end)
  -- the specialization tabs only load another configuration into the same window
  if hooksecurefunc then
    if tf.SetConfigID then hooksecurefunc(tf, "SetConfigID", TG.Refresh) end
    if tf.SetTab then hooksecurefunc(tf, "SetTab", TG.Refresh) end
  end
  -- the game builds all buttons anew after some changes: the marks have to find theirs again
  if EventRegistry and EventRegistry.RegisterCallback then EventRegistry:RegisterCallback("TalentFrameBase.ButtonsUpdated", TG.Refresh, TG) end
  TG.Apply()
  return true
end
-- the talent window comes with a load-on-demand addon of the game: look for it after each one loads, stop once it is there
do
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("ADDON_LOADED"); ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function(self)
    local ok, done = pcall(attach)
    if not ok then FLT.SafeCall("TalentGuide", error, done) end
    if not ok or done then self:UnregisterAllEvents() end
  end)
end
