local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local UI = FLT.UI

-- Quality of Life: "Check low spell ranks" (switch "lowRank", on by default since 5.6.1).
-- Finds spells on the action bars whose rank is lower than a rank you already
-- know (spellbook) and offers to put the highest rank there ("Update all").
-- Not right away: after a class trainer visit the check waits until the trainer
-- window is closed (you usually learn several spells), otherwise a few seconds
-- after the last spell was learned. Runs out of combat only.
-- Spells you keep low on purpose (downranking): "Keep" puts that rank on a
-- list (OneForAllDB.qol.lowRankKeep[spellID] = true), managed in the tab.
-- Macros are not checked, only spells placed on the bars directly.

local LR = {}
FLT.LowRank = LR

-- action slots: 1-120 = bars 1-5 and the class / stance pages, 145-180 = bars 6-8 of the newer client (MultiBar5-7;
-- user report 09.11.: Thorns rank 1 on bar 6 was not found). 121-144 are the override / skyriding pages: skipped.
local RANGES = { 1, 120, 145, 180 }
-- 6.2.14 (Discord evilyntent 21.11., samuraijack42 18.11.: with the Gamepad UI the button kept the old rank although the popup
-- said it was updated - the popup had found and changed the same spell on the hidden normal bars): the gamepad bars use other
-- slots, so with the controller switched on all slots up to 240 are checked (slots past 180 guarded, they may not exist)
local PAD_RANGES = { 1, 240 }
local function ranges() return (GetCVar and GetCVar("GamePadEnable") == "1") and PAD_RANGES or RANGES end
local MAX_ROWS = 8
local LEARN_DELAY, LOGIN_DELAY, TRAINER_DELAY = 4, 8, 0.8
local LOGIN_CONFIRM = 12 -- 6.4.1: a second look after login before the popup (see LR.Check)

local function Q() return FLT.QoL end
local function enabled() return Q() and Q().Get("lowRank") and true or false end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function msg(text) if FLT.Msg then FLT.Msg(text) end end

local function keepList()
  if type(OneForAllDB) ~= "table" then return {} end
  OneForAllDB.qol = OneForAllDB.qol or {}
  OneForAllDB.qol.lowRankKeep = OneForAllDB.qol.lowRankKeep or {}
  return OneForAllDB.qol.lowRankKeep
end

local function rankOf(sub)
  return tonumber(type(sub) == "string" and sub:match("(%d+)") or nil)
end

local function spellNameRank(id)
  local name, sub
  if C_Spell and C_Spell.GetSpellName then pcall(function() name = C_Spell.GetSpellName(id) end) end
  if not name and GetSpellInfo then pcall(function() name = GetSpellInfo(id) end) end
  if C_Spell and C_Spell.GetSpellSubtext then pcall(function() sub = C_Spell.GetSpellSubtext(id) end) end
  if not sub and GetSpellSubtext then pcall(function() sub = GetSpellSubtext(id) end) end
  return name, rankOf(sub)
end

local function spellIcon(id)
  local tex
  if C_Spell and C_Spell.GetSpellTexture then pcall(function() tex = C_Spell.GetSpellTexture(id) end) end
  if not tex and GetSpellTexture then pcall(function() tex = GetSpellTexture(id) end) end
  return tex or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- the spell a bar slot really holds (6.2.18, Discord zaelrath 25.11.: since the client builds of 24./25.11. GetActionInfo gives
-- the spell's first rank - Fireball rank 6 counted as rank 1, Ice Armor as Frost Armor rank 1). The slot's tooltip data names
-- the rank the button casts (what its tooltip shows); without it the game's override of that spell. Old clients: unchanged.
local SPELL_TIP = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Spell
local function slotSpell(slot, id)
  if C_TooltipInfo and C_TooltipInfo.GetAction then
    local ok, d = pcall(C_TooltipInfo.GetAction, slot)
    local tid = ok and type(d) == "table" and d.id
    if tid and not FLT.IsSecret(tid) and (SPELL_TIP == nil or d.type == SPELL_TIP) and tonumber(tid) then return tonumber(tid) end
  end
  local o
  if C_Spell and C_Spell.GetOverrideSpell then local ok, v = pcall(C_Spell.GetOverrideSpell, id); if ok then o = v end end
  if not o and FindSpellOverrideByID then local ok, v = pcall(FindSpellOverrideByID, id); if ok then o = v end end
  if tonumber(o) and o ~= 0 and not FLT.IsSecret(o) then return o end
  return id
end
LR._slotSpell = slotSpell -- tests

-- highest known rank per spell name from the spellbook: name -> { rank =, id = }
local function bestRanks()
  local best = {}
  local function note(name, sub, id)
    local r = rankOf(sub)
    id = tonumber(id)
    if not name or not r or not id then return end
    if FLT.IsSecret(name, id) then return end
    if not best[name] or best[name].rank < r then best[name] = { rank = r, id = id } end
  end
  local book = BOOKTYPE_SPELL or "spell"
  if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
    for tab = 1, GetNumSpellTabs() do
      local _, _, offset, num = GetSpellTabInfo(tab)
      for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
        local name, sub = GetSpellBookItemName(i, book)
        local id
        if GetSpellBookItemInfo then id = select(2, GetSpellBookItemInfo(i, book)) end
        note(name, sub, id)
      end
    end
  elseif C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
      local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
      if li then
        for i = (li.itemIndexOffset or 0) + 1, (li.itemIndexOffset or 0) + (li.numSpellBookItems or 0) do
          local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
          if type(info) == "table" then note(info.name, info.subName, info.spellID or info.actionID) end
        end
      end
    end
  end
  return best
end

-- the game's Click Casting bindings (6.2.11-beta23, Discord pjizzle 17.11.: bound spells stayed low): nil without the API
local function clickBindings()
  local CB, T = C_ClickBindings, Enum and Enum.ClickBindingType
  if not (CB and CB.GetProfileInfo and T and T.Spell) then return nil end
  local ok, info = pcall(CB.GetProfileInfo)
  if ok and type(info) == "table" then return info, T.Spell end
end

-- low ranks on the bars (slots) and in Click Casting (clicks = number of bindings), grouped by spell:
-- { id, name, rank, newID, newRank, slots = {..}, clicks }
function LR.Scan()
  local out, byID = {}, {}
  if not GetActionInfo then return out end
  local best, keep = bestRanks(), keepList()
  local function low(id)
    if not id or FLT.IsSecret(id) or keep[id] then return nil end
    local e = byID[id]
    if e then return e end
    local name, r = spellNameRank(id)
    local b = name and best[name]
    if r and b and b.rank > r and b.id ~= id then
      e = { id = id, name = name, rank = r, newID = b.id, newRank = b.rank, slots = {}, clicks = 0 }
      byID[id] = e; out[#out + 1] = e
      return e
    end
  end
  local rg = ranges()
  for r = 1, #rg, 2 do for slot = rg[r], rg[r + 1] do
    local kind, id
    if slot <= 180 then kind, id = GetActionInfo(slot) else local ok, k, i = pcall(GetActionInfo, slot); if ok then kind, id = k, i end end
    local e = kind == "spell" and not FLT.IsSecret(kind, id) and low(slotSpell(slot, id))
    if e then e.slots[#e.slots + 1] = slot end
  end end
  local binds, SPELL = clickBindings()
  for _, b in ipairs(binds or {}) do
    local e = type(b) == "table" and b.type == SPELL and low(b.actionID)
    if e then e.clicks = e.clicks + 1 end
  end
  table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.rank < b.rank end)
  return out
end

-- /ofa ranks (6.14.0-beta30, user 10.12.2026: a player is told about two spells that are not on his bars - "kann man das irgendwie
-- pruefen?"): every lower rank found and where it is - bar slot (with the page / stance or form bar) and Click Casting
local function slotPlace(slot)
  if slot > 180 then return string.format(L["slot %d (gamepad bar)"], slot) end
  if slot >= 145 then return string.format(L["slot %d (action bar %d)"], slot, 6 + math.floor((slot - 145) / 12)) end
  if slot >= 73 then return string.format(L["slot %d (stance / form bar %d)"], slot, 1 + math.floor((slot - 73) / 12)) end
  if slot >= 13 and slot <= 24 then return string.format(L["slot %d (action bar 1, page 2)"], slot) end
  return string.format(L["slot %d (bar page %d)"], slot, 1 + math.floor((slot - 1) / 12))
end
function LR.Report()
  local list = LR.Scan()
  if #list == 0 then msg(L["No lower spell ranks found on your bars or in Click Casting."]); return end
  msg(string.format(L["Lower spell ranks found: %d"], #list))
  for _, e in ipairs(list) do
    local where = {}
    for _, s in ipairs(e.slots) do where[#where + 1] = slotPlace(s) end
    if (e.clicks or 0) > 0 then where[#where + 1] = string.format(L["Click Casting (%d)"], e.clicks) end
    msg(string.format(L["%s rank %d -> %d: %s"], e.name, e.rank, e.newRank, table.concat(where, ", ")))
  end
end

-- put the highest rank into the slots (out of combat). Returns how many slots changed.
local function pickup(id)
  if C_Spell and C_Spell.PickupSpell then return pcall(C_Spell.PickupSpell, id) end
  if PickupSpell then return pcall(PickupSpell, id) end
  return false
end
local function update(e)
  if inCombat() or not PlaceAction then return 0 end
  local n = 0
  for _, slot in ipairs(e.slots) do
    if ClearCursor then ClearCursor() end
    if pickup(e.newID) and (not GetCursorInfo or GetCursorInfo()) then
      -- counted when placing worked (6.4.1, Discord eth0s_: 12 buttons changed, "11 updated" - right after placing, the slot's
      -- tooltip data can still name the old rank; the check that follows shows anything really left)
      if pcall(PlaceAction, slot) then n = n + 1 end
      if ClearCursor then ClearCursor() end -- the old rank lands on the cursor: drop it
    end
  end
  if ClearCursor then ClearCursor() end
  -- Click Casting: the same profile with the new rank's spell ID
  if (e.clicks or 0) > 0 and C_ClickBindings and C_ClickBindings.SetProfileByInfo then
    local binds, SPELL = clickBindings()
    local changed = 0
    for _, b in ipairs(binds or {}) do if b.type == SPELL and b.actionID == e.id then b.actionID = e.newID; changed = changed + 1 end end
    if changed > 0 and pcall(C_ClickBindings.SetProfileByInfo, binds) then n = n + changed end
  end
  return n
end

-- ---------------------------------------------------------------------------
-- Popup
-- ---------------------------------------------------------------------------
local popup, current = nil, {}
local seen = {} -- this session: "id>newID" already shown (closing the popup = not again)

local function key(e) return e.id .. ">" .. e.newID end

local function fill()
  local f = popup
  for _, r in ipairs(f.rows) do r:Hide() end
  local y = -58
  for i, e in ipairs(current) do
    if i > MAX_ROWS then break end
    local r = f.rows[i]
    if not r then
      r = CreateFrame("Frame", nil, f); r:SetSize(f:GetWidth() - 36, 30)
      r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(24, 24); r.icon:SetPoint("LEFT", 2, 0); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 34, 0); r.text:SetJustifyH("LEFT")
      r.keep = UI.GoldButton(r, L["Keep"], 64, 20, nil, 11); r.keep:SetPoint("RIGHT", 0, 0)
      r.keep:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Keep this rank"], 1, 0.82, 0)
        GameTooltip:AddLine(L["For spells you use in a low rank on purpose. This rank is not reported again; Quality of Life > Tools > Check low spell ranks lists the kept ranks."], 1, 1, 1, true)
        GameTooltip:Show()
      end)
      r.keep:SetScript("OnLeave", function() GameTooltip:Hide() end)
      r:EnableMouse(true)
      r:SetScript("OnEnter", function(self)
        if not self.e then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.e.newID) then GameTooltip:SetText(self.e.name) end
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() GameTooltip:Hide() end)
      f.rows[i] = r
    end
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 18, y); y = y - 32
    r.e = e
    r.icon:SetTexture(spellIcon(e.newID))
    -- "(2 buttons, Click Casting)": where the low rank is (user 17.11. 22:10: a hint for Click Casting in the popup)
    local where = #e.slots > 1 and string.format(L["%d buttons"], #e.slots) or nil
    if (e.clicks or 0) > 0 then where = (where and where .. ", " or "") .. L["Click Casting"] end
    local slots = where and ("  |cff9d9d9d(" .. where .. ")|r") or ""
    r.text:SetText(e.name .. "   |cff9d9d9d" .. string.format(L["Rank %s"], e.rank) .. "|r  >  " .. FLT.SkinHex("ffd35a") .. string.format(L["Rank %s"], e.newRank) .. "|r" .. slots)
    r.keep:SetScript("OnClick", function()
      keepList()[e.id] = true
      LR.Check(true)
    end)
    r:Show()
  end
  local more = #current - MAX_ROWS
  f.more:SetText(more > 0 and string.format(L["+%d more"], more) or "")
  f:SetHeight(-y + 58)
end

local function createPopup()
  local f = CreateFrame("Frame", "OneForAllLowRank", UIParent)
  f:SetSize(440, 200); f:SetPoint("CENTER", 0, 120)
  f:SetFrameStrata("DIALOG"); f:SetToplevel(true); f:EnableMouse(true); f:SetClampedToScreen(true)
  f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  UI.FramedPanel(f)
  for _, t in ipairs(UI.OrnateFrame(f, f, 16, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
  local title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 18, -16)
  title:SetText(L["Low spell ranks"]); title:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  local sub = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); sub:SetPoint("TOPLEFT", 18, -38)
  sub:SetText(L["These action buttons use a lower rank than you know."]); sub:SetTextColor(FLT.TextC(0.80, 0.77, 0.70))
  local close = UI.CloseButton(f); close:SetPoint("TOPRIGHT", -12, -12)
  f.rows = {}
  f.more = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); f.more:SetPoint("BOTTOMLEFT", 20, 22)
  local upd = UI.GoldButton(f, L["Update all"], 120, 24, nil, 12); upd:SetPoint("BOTTOMRIGHT", -18, 16)
  local later = UI.GoldButton(f, L["Later"], 90, 24, nil, 12); later:SetPoint("RIGHT", upd, "LEFT", -8, 0)
  upd:SetScript("OnClick", function()
    if inCombat() then msg(L["Spells can be updated after combat."]); return end
    local n = 0
    for _, e in ipairs(current) do n = n + update(e) end
    if n > 0 then msg(n == 1 and L["1 action button updated to the highest rank."] or string.format(L["%d action buttons updated to the highest rank."], n)) end
    LR.Check(true)
  end)
  upd:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Update all"], 1, 0.82, 0)
    GameTooltip:AddLine(L["Puts the highest rank you know on these buttons (same place, same key)."], 1, 1, 1, true); GameTooltip:Show()
  end)
  upd:SetScript("OnLeave", function() GameTooltip:Hide() end)
  later:SetScript("OnClick", function() f:Hide() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllLowRank") end
  f:Hide()
  return f
end

-- force: show the popup even for entries shown before (button "Check now", after Keep/Update)
function LR.Check(force, list)
  if inCombat() then LR.pending = true; return end
  LR.pending = false
  current = list or LR.Scan()
  -- 6.4.1 (Discord nitsujyn / toristorii: "Raptor Strike rank 1 > rank 6" on every login, on many characters): right after login
  -- the bars can still report a spell's first rank. The login check looks twice and shows only what both looks found.
  if force == "login" and #current > 0 and C_Timer and C_Timer.After then
    local first = {}
    for _, e in ipairs(current) do first[key(e)] = true end
    C_Timer.After(LOGIN_CONFIRM, function()
      if not enabled() or inCombat() then return end
      local both = {}
      for _, e in ipairs(LR.Scan()) do if first[key(e)] then both[#both + 1] = e end end
      LR.Check(nil, both)
    end)
    return
  end
  if #current == 0 then
    if popup and popup:IsShown() then popup:Hide() end
    if force == "button" then msg(L["No low spell ranks on your action bars."]) end
    return
  end
  local new = false
  for _, e in ipairs(current) do if not seen[key(e)] then new = true end end
  if not new and not force and not (popup and popup:IsShown()) then return end
  for _, e in ipairs(current) do seen[key(e)] = true end
  if not popup then popup = createPopup() end
  fill()
  popup:Show()
end

-- ---------------------------------------------------------------------------
-- Timing
-- ---------------------------------------------------------------------------
local trainerOpen, token = false, 0
local function later(delay, how)
  token = token + 1
  local my = token
  if C_Timer and C_Timer.After then
    C_Timer.After(delay, function() if my == token and enabled() and not trainerOpen then LR.Check(how) end end)
  elseif enabled() and not trainerOpen then LR.Check(how) end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "TRAINER_SHOW", "TRAINER_CLOSED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB",
  "PLAYER_LEVEL_UP", "ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_ENABLED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local learned = false
local function onEvent(_, event)
  if event == "TRAINER_SHOW" then
    -- profession trainers do not count
    trainerOpen = not (IsTradeskillTrainer and IsTradeskillTrainer())
    return
  end
  if event == "TRAINER_CLOSED" then
    if trainerOpen then trainerOpen = false; if learned then learned = false; later(TRAINER_DELAY) end end
    return
  end
  if not enabled() then return end
  if event == "PLAYER_LOGIN" then later(LOGIN_DELAY, "login")
  elseif event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" or event == "PLAYER_LEVEL_UP" then
    learned = true
    if not trainerOpen then later(LEARN_DELAY) end
  elseif event == "ACTIONBAR_SLOT_CHANGED" then
    -- keep an open list up to date (e.g. a button changed by hand)
    if popup and popup:IsShown() and not inCombat() then later(0.3) end
  elseif event == "PLAYER_REGEN_ENABLED" then
    if LR.pending then later(1) end
  end
end
ev:SetScript("OnEvent", function(...) FLT.SafeCall("LowRank", onEvent, ...) end)
if FLT.QoL and FLT.QoL.On then FLT.QoL.On("lowRank", function(on) if on then later(0.5) elseif popup then popup:Hide() end end) end

-- kept ranks for the QoL tab: sorted { id, label }
function LR.GetKept()
  local out = {}
  for id in pairs(keepList()) do
    id = tonumber(id)
    if id then
      local name, r = spellNameRank(id)
      out[#out + 1] = { key = id, label = (name or (L["Spell"] .. " " .. id)) .. (r and ("  (" .. string.format(L["Rank %s"], r) .. ")") or "") }
    end
  end
  table.sort(out, function(a, b) return a.label < b.label end)
  return out
end
function LR.RemoveKept(id) keepList()[id] = nil end
function LR.ClearKept()
  if type(OneForAllDB) == "table" and OneForAllDB.qol then OneForAllDB.qol.lowRankKeep = {} end
end
-- test hooks
LR._bestRanks, LR._update, LR._onEvent = bestRanks, update, onEvent
LR._state = function() return popup ~= nil and popup._shown ~= false, #current end
