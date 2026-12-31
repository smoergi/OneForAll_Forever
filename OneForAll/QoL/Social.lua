local _, FLT = ...
-- Quality of Life, Social: Social: invites, keyword invites, duels, thanks for buffs; copy chat, chat history.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local msg, paused, inCombat, short, allowed = P.msg, P.paused, P.inCombat, P.short, P.allowed

-- ---------------------------------------------------------------------------
-- Social: invites, keyword invites, duels, thanks for buffs
-- ---------------------------------------------------------------------------
local function partyInvite(name, ...)
  if not QoL.Get("inviteOn") or paused() then return end
  local mode = QoL.Get("inviteMode")
  local guid = select(6, ...)
  if allowed(mode, name, guid) and AcceptGroup then
    AcceptGroup()
    if StaticPopup_Hide then StaticPopup_Hide("PARTY_INVITE") end
    msg(string.format(L["Accepted the group invite from %s."], tostring(short(name))))
  end
end

local function whisper(text, sender, ...)
  if not QoL.Get("keywordOn") or type(text) ~= "string" then return end
  local mode = QoL.Get("keywordMode")
  local kw = tostring(QoL.Get("keyword") or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if kw == "" or text:lower():gsub("^%s+", ""):gsub("%s+$", "") ~= kw then return end
  local guid = select(10, ...)
  if not allowed(mode, sender, guid) then return end
  if IsInGroup and IsInGroup() and not ((UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) then return end
  local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if invite then pcall(invite, sender) end
end

local function duelRequested(name)
  if not QoL.Get("duelOn") then return end
  local mode = QoL.Get("duelMode")
  if not allowed(mode, name) and CancelDuel then
    CancelDuel()
    if StaticPopup_Hide then StaticPopup_Hide("DUEL_REQUESTED") end
    msg(string.format(L["Declined a duel from %s."], tostring(short(name))))
  end
end
QoL.DUEL_OPTIONS = {
  { key = "friendsguild", label = N"Friends & guild" },
  { key = "friends", label = N"Friends" }, { key = "guild", label = N"Guild" }, { key = "off", label = N"No one" },
}

-- Thanks for buffs (5.6.2): a /thank emote for players outside the group who give
-- you a longer buff. The caster comes from the buff itself
-- (C_UnitAuras.GetAuraCasterGUID), so he does not have to be your target, under the
-- mouse or on a nameplate; the unit token the game sometimes passes is a fallback.
-- Rules: helpful buff > 2 minutes, just applied or refreshed (not an old buff the
-- game reports again after login, /reload or a loading screen), another player,
-- not in your group or raid. The emote goes out THANKS_DELAY seconds later, out of
-- combat, at most once per THANKS_PLAYER_CD per player and one every THANKS_GAP s.
-- The combat log cannot be used: registering COMBAT_LOG_EVENT_UNFILTERED is
-- forbidden in the Forever client (5.5.0-beta11). /ofa thanks shows what happened.
local THANKS_DELAY, THANKS_GAP, THANKS_PLAYER_CD = 1, 3, 300 -- 1 s delay (user 16.10.)
local THANKS_MIN_DURATION, THANKS_FRESH, THANKS_SETTLE = 120, 3, 6
local thanked, thanksPending, lastThanks, settleUntil = {}, {}, 0, 0
local thanksLog = {} -- last few buffs for /ofa thanks
local function logThanks(text)
  table.insert(thanksLog, 1, date and (date("%H:%M:%S ") .. text) or text)
  thanksLog[9] = nil
end
function QoL.PrintThanksLog()
  if #thanksLog == 0 then msg(L["Thanks for buffs: no buffs seen yet."]); return end
  for i = #thanksLog, 1, -1 do msg(string.format(L["Thanks: %s"], thanksLog[i])) end
end
local function now() return GetTime and GetTime() or 0 end
local function readable(...) return not FLT.IsSecret(...) end

-- after a loading screen the game reports all buffs again: wait until it is quiet
local function thanksSettle() settleUntil = now() + THANKS_SETTLE end

local function inMyGroup(guid)
  if not guid or not UnitGUID then return false end
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do if FLT.Str(UnitGUID("raid" .. i)) == guid then return true end end
  elseif IsInGroup and IsInGroup() then
    for i = 1, 4 do if FLT.Str(UnitGUID("party" .. i)) == guid then return true end end
  end
  return false
end

local function nameFromGUID(guid)
  local name
  if UnitNameFromGUID then pcall(function() name = UnitNameFromGUID(guid) end) end
  if not name and GetPlayerInfoByGUID then pcall(function() name = select(6, GetPlayerInfoByGUID(guid)) end) end
  if type(name) ~= "string" or name == "" or not readable(name) then return nil end
  return (name:match("^([^%-]+)")) -- the emote wants the plain name
end

-- what is sent (6.2.17-beta28, user 25.11.: "ein eigenes emote senden ... /thank sollte standard sein ... z.B. /hello oder sogar
-- "/emote says thank you""): qol.thanksText empty = /thank; another emote command (/hello, /bow, also the client's own words) = that
-- emote at the player; /e, /emote, /me or plain text = an emote line in the chat, %n = the player's name - since 6.9.0-beta5 the /thank
-- instead (the game blocks chat lines an addon sends without a key press)
do -- (in a block: the file is near Lua's limit of 200 locals)
local emoteTokens -- "/hello" -> "HELLO", from the game's EMOTEn_CMDm / EMOTEn_TOKEN, built once when needed
local function emoteToken(cmd)
  if not emoteTokens then
    emoteTokens = {}
    for i = 1, tonumber(MAXEMOTEINDEX) or 1000 do
      local tok = _G["EMOTE" .. i .. "_TOKEN"]
      if type(tok) == "string" then
        for j = 1, 9 do local c = _G["EMOTE" .. i .. "_CMD" .. j]; if type(c) == "string" then emoteTokens[c:lower()] = tok end end
      end
    end
  end
  return emoteTokens[cmd]
end
local function isEmoteCmd(cmd)
  if cmd == "/e" or cmd == "/em" or cmd == "/emote" or cmd == "/me" then return true end
  for j = 1, 9 do local c = _G["SLASH_EMOTE" .. j]; if type(c) == "string" and c:lower() == cmd then return true end end
  return false
end
-- kind ("emote" / "text"), the token or the text, what the log shows; nil for an unknown command
function QoL.ThankAction(text)
  text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
  if text == "" then return "emote", "THANK", "/thank" end
  local cmd, rest = text:match("^(/%S+)%s*(.*)$")
  if not cmd then return "text", text, text end
  cmd = cmd:lower()
  if isEmoteCmd(cmd) then if rest == "" then return nil end return "text", rest, text end
  local tok = emoteToken(cmd)
  if tok then return "emote", tok, cmd end
  return nil
end
end
local function sendThank(name)
  local kind, v = QoL.ThankAction(QoL.Get("thanksText"))
  -- an own text line can not be sent (6.9.0-beta5, user 03.12.: ADDON_ACTION_BLOCKED at SendChatMessage - the game lets an addon send
  -- chat lines only from a key press or click, and a buff comes without one): the /thank instead, said so in /ofa thanks
  v = kind == "emote" and v or "THANK" -- (also an unknown command: the /thank as before)
  if C_ChatInfo and C_ChatInfo.PerformEmote then
    local ok, restricted = pcall(C_ChatInfo.PerformEmote, v, name)
    return ok and not (readable(restricted) and restricted)
  end
  if DoEmote then return (pcall(DoEmote, v, name)) end
  return false
end

local function fireThanks(guid)
  local p = thanksPending[guid]
  if not p then return end
  if not QoL.Get("thanksBuff") then thanksPending[guid] = nil; return end
  local t = now()
  -- in combat or right after another thank: try again a little later
  if inCombat() or t - lastThanks < THANKS_GAP then
    if C_Timer and C_Timer.After then C_Timer.After(THANKS_GAP, function() fireThanks(guid) end) end
    return
  end
  thanksPending[guid] = nil
  if thanked[guid] and t - thanked[guid] < THANKS_PLAYER_CD then logThanks(string.format(L["%s from %s: thanked recently"], p.spell, p.name)); return end
  thanked[guid], lastThanks = t, t
  local kind, _, shown = QoL.ThankAction(QoL.Get("thanksText"))
  if kind ~= "emote" then shown = "/thank" end
  if sendThank(p.name) then logThanks(string.format(L["%s from %s: %s"], p.spell, p.name, shown or "/thank"))
  else logThanks(string.format(L["%s from %s: the game did not allow the emote"], p.spell, p.name)) end
end

local function considerAura(a)
  if type(a) ~= "table" then return end
  local helpful, id, duration, expires, spell = a.isHelpful, a.auraInstanceID, a.duration, a.expirationTime, a.name
  if not readable(helpful, id, duration, expires, spell) then logThanks(L["buff hidden by the game"]); return end
  if not helpful or type(duration) ~= "number" or type(expires) ~= "number" then return end
  spell = type(spell) == "string" and spell or L["a buff"]
  if duration <= THANKS_MIN_DURATION then return end -- short effects (Renew, procs ...)
  local t = now()
  if math.abs((expires - duration) - t) > THANKS_FRESH then return end -- not just applied
  -- the caster: from the buff itself, else the unit the game named
  local guid
  if C_UnitAuras and C_UnitAuras.GetAuraCasterGUID and id then
    pcall(function() guid = C_UnitAuras.GetAuraCasterGUID("player", id) end)
  end
  if not guid and type(a.sourceUnit) == "string" and readable(a.sourceUnit) and UnitGUID then guid = UnitGUID(a.sourceUnit) end
  if not readable(guid) then logThanks(string.format(L["%s: caster hidden by the game"], spell)); return end
  if type(guid) ~= "string" then logThanks(string.format(L["%s: the game gave no caster"], spell)); return end
  if not guid:match("^Player%-") or (UnitGUID and guid == UnitGUID("player")) then return end
  local name = nameFromGUID(guid)
  if not name then logThanks(string.format(L["%s: caster name unknown"], spell)); return end
  if inMyGroup(guid) then logThanks(string.format(L["%s from %s: group member, no emote"], spell, name)); return end
  if thanksPending[guid] then return end -- several buffs from one player: one thank
  thanksPending[guid] = { name = name, spell = spell }
  if C_Timer and C_Timer.After then C_Timer.After(THANKS_DELAY, function() fireThanks(guid) end) else fireThanks(guid) end
end

local function scanAuraUpdate(info)
  if type(info) ~= "table" or not readable(info.isFullUpdate) or info.isFullUpdate then return end
  if type(info.addedAuras) == "table" and readable(info.addedAuras) then
    for _, a in ipairs(info.addedAuras) do considerAura(a) end
  end
  -- refreshed buffs (same aura, new duration)
  local upd = info.updatedAuraInstanceIDs
  if type(upd) == "table" and readable(upd) and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
    for _, id in ipairs(upd) do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", id)
      if ok and readable(a) then considerAura(a) end
    end
  end
end
local function playerAura(unit, info)
  if unit ~= "player" or not QoL.Get("thanksBuff") or inCombat() or now() < settleUntil then return end
  pcall(scanAuraUpdate, info)
end
QoL._thanks = { consider = considerAura, fire = fireThanks, settle = thanksSettle, pending = thanksPending,
  reset = function() for k in pairs(thanked) do thanked[k] = nil end; lastThanks, settleUntil = 0, 0 end }

-- ---------------------------------------------------------------------------
-- Copy chat: a small button on every chat window opens its text in a window
-- where it can be selected and copied (Ctrl+C).
-- ---------------------------------------------------------------------------
local copyFrame, copyButtons = nil, {}
-- keeps item / spell link colours, marks web addresses blue, drops the rest
local function cleanLine(t)
  if type(t) ~= "string" then return nil end
  if issecretvalue and issecretvalue(t) then return nil end
  -- colour of a link stays, other colour codes go
  t = t:gsub("(|c%x%x%x%x%x%x%x%x)|H.-|h(.-)|h|r", "%1%2|r")
  t = t:gsub("|H.-|h(.-)|h", "%1")
  t = t:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|K.-|k", "?")
  local keep = {}
  t = t:gsub("(|c%x%x%x%x%x%x%x%x)(%b[])|r", function(c, name) keep[#keep + 1] = c .. name .. "|r"; return "\001" .. #keep .. "\002" end)
  t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  t = t:gsub("\001(%d+)\002", function(i) return keep[tonumber(i)] end)
  -- web addresses
  t = t:gsub("(https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+)", "|cff4fb3ff%1|r")
  t = t:gsub("([^/%w])(www%.[%w%-%.]+%.%a%a+[%w%-%._~:/%?#@!%$&'%*%+,;=%%]*)", "%1|cff4fb3ff%2|r")
  return t
end
local function copyWindow()
  if copyFrame then return copyFrame end
  local UI = FLT.UI
  local f = CreateFrame("Frame", "OneForAllCopyChat", UIParent)
  f:SetSize(620, 420); f:SetPoint("CENTER"); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
  f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UI and UI.FramedPanel then UI.FramedPanel(f) end
  if UI and UI.OrnateFrame then for _, t in ipairs(UI.OrnateFrame(f, f, 16, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end end
  local title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 18, -14); title:SetText(L["Copy chat"])
  title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  local hint = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("LEFT", title, "RIGHT", 12, -1)
  hint:SetText(L["Ctrl+C copies the selected text.  Esc closes."])
  local close = UI and UI.GoldButton and UI.GoldButton(f, L["Close"], 90, 22, nil, 12)
  if close then close:SetPoint("TOPRIGHT", -14, -12); close:SetScript("OnClick", function() f:Hide() end) end
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate"))
  sf:SetPoint("TOPLEFT", 16, -44); sf:SetPoint("BOTTOMRIGHT", -34, 14)
  local eb = CreateFrame("EditBox", nil, sf)
  eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
  eb:SetWidth(560); eb:SetMaxLetters(0)
  eb:SetScript("OnEscapePressed", function() f:Hide() end)
  eb:SetScript("OnTextChanged", function(self, user) if user then self:SetText(f.text or "") ; self:HighlightText() end end)
  sf:SetScrollChild(eb)
  if UI and UI.AutoHideScrollBar then UI.AutoHideScrollBar(sf) end
  f.eb, f.sf = eb, sf
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllCopyChat") end
  f:Hide()
  copyFrame = f
  return f
end
function QoL.OpenCopyChat(chatFrame)
  chatFrame = chatFrame or (SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME)
  if type(chatFrame) ~= "table" or not chatFrame.GetNumMessages then return end
  local lines = {}
  local n = chatFrame:GetNumMessages() or 0
  for i = math.max(1, n - 299), n do
    local ok, text = pcall(chatFrame.GetMessageInfo, chatFrame, i)
    local line = ok and cleanLine(text)
    if line then lines[#lines + 1] = line end
  end
  local f = copyWindow()
  f.text = table.concat(lines, "\n")
  f.eb:SetText(f.text)
  f:Show()
  f.eb:SetFocus(); f.eb:HighlightText()
  if C_Timer and C_Timer.After then C_Timer.After(0, function() f.sf:SetVerticalScroll(f.sf:GetVerticalScrollRange() or 0) end) end
end
local function setupCopyButtons()
  local on = QoL.Get("copyChat")
  for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
    local cf = _G["ChatFrame" .. i]
    if type(cf) == "table" then
      local b = copyButtons[i]
      if not b and on then
        b = CreateFrame("Button", nil, cf); b:SetSize(18, 18); b:SetPoint("TOPRIGHT", cf, "TOPRIGHT", 2, 2)
        b:SetFrameLevel((cf:GetFrameLevel() or 1) + 10)
        local tex = b:CreateTexture(nil, "ARTWORK"); tex:SetAllPoints(); tex:SetTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up")
        b:SetHighlightTexture("Interface\\Buttons\\UI-GuildButton-PublicNote-Up", "ADD")
        b:SetAlpha(0.35)
        b:SetScript("OnEnter", function(self) self:SetAlpha(1); GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetText(L["Copy chat"]); GameTooltip:Show() end)
        b:SetScript("OnLeave", function(self) self:SetAlpha(0.35); GameTooltip:Hide() end)
        b:SetScript("OnClick", function() QoL.OpenCopyChat(cf) end)
        copyButtons[i] = b
      end
      if b then b:SetShown(on and true or false) end
    end
  end
end

-- Chat history with the arrow keys (6.0.1, user 31.10.): arrow up / down in the chat box brings back the last
-- 5 sent messages (with their chat type / whisper target). Own list: the game's built-in history did not answer
-- in the Forever client (beta12). The arrow keys only reach the box with SetAltArrowKeyMode(false); while typing
-- they then move the cursor / history instead of the character. Hooks on the chat boxes only, nothing runs idle.
local chatHist, histPos = {}, 0
local function histPush(eb)
  local text = eb.ofaTyped
  eb.ofaTyped = nil
  if not text or not text:find("%S") then return end
  -- no commands (user 06.11., Discord /focus): a recalled "/focus" counts as addon code for the game and is blocked
  -- (ADDON_ACTION_FORBIDDEN FocusUnit) - only messages come back
  if text:find("^%s*/") then return end
  for i = #chatHist, 1, -1 do if chatHist[i].text == text then table.remove(chatHist, i) end end
  table.insert(chatHist, 1, { text = text, type = eb.ofaType, tell = eb.ofaTell, chan = eb.ofaChan })
  chatHist[6] = nil
end
local function histRecall(eb, key)
  if (key ~= "UP" and key ~= "DOWN") or not QoL.Get("chatHistory") or #chatHist == 0 then return end
  histPos = key == "UP" and math.min(histPos + 1, #chatHist) or math.max(histPos - 1, 0)
  local e = chatHist[histPos]
  if e and e.type then
    eb:SetAttribute("chatType", e.type); eb:SetAttribute("tellTarget", e.tell); eb:SetAttribute("channelTarget", e.chan)
    if type(ChatEdit_UpdateHeader) == "function" then pcall(ChatEdit_UpdateHeader, eb) end
  end
  eb:SetText(e and e.text or ""); eb:SetCursorPosition(#(e and e.text or ""))
end
local function chatHistoryBox(eb)
  if type(eb) ~= "table" or not eb.HookScript or not eb.SetAltArrowKeyMode then return end
  if not eb.ofaHist then
    if not QoL.Get("chatHistory") then return end
    eb.ofaHist = true
    local m = eb.GetAltArrowKeyMode and eb:GetAltArrowKeyMode()
    if m == nil then m = true end
    eb.ofaArrow = m
    eb:HookScript("OnTextChanged", function(self, user)
      -- (6.24.0-beta9, Discord dopeone 29.12.2026: in a dungeon the text can be a secret value - then nothing is remembered)
      local raw = self:GetText()
      local t = FLT.Str(raw)
      if t and t:find("%S") then
        self.ofaTyped, self.ofaType = t, self:GetAttribute("chatType")
        self.ofaTell, self.ofaChan = FLT.Str(self:GetAttribute("tellTarget")), self:GetAttribute("channelTarget")
        if not self.ofaTell and (self.ofaType == "WHISPER" or self.ofaType == "BN_WHISPER") then self.ofaTyped = nil end -- (to whom is hidden)
      elseif user or (raw and not t) then self.ofaTyped = nil end -- emptied by hand: nothing to remember
    end)
    eb:HookScript("OnEnterPressed", function(self) if QoL.Get("chatHistory") then histPush(self) end; self.ofaTyped = nil; histPos = 0 end)
    eb:HookScript("OnEscapePressed", function(self) self.ofaTyped = nil; histPos = 0 end)
    eb:HookScript("OnEditFocusGained", function(self)
      self.ofaTyped = nil; histPos = 0
      if QoL.Get("chatHistory") then self:SetAltArrowKeyMode(false) end
    end)
    eb:HookScript("OnArrowPressed", histRecall)
  end
  eb:SetAltArrowKeyMode((not QoL.Get("chatHistory")) and eb.ofaArrow or false)
end
local function setupChatHistory()
  for i = 1, (tonumber(NUM_CHAT_WINDOWS) or 10) + 10 do chatHistoryBox(_G["ChatFrame" .. i .. "EditBox"]) end
  -- whisper windows get their own box later: set it up when it opens
  -- (the game calls ChatFrameUtil.ActivateChat; ChatEdit_ActivateChat is only its old name, a hook there never runs)
  if not QoL._histHook and QoL.Get("chatHistory") then
    QoL._histHook = true
    if type(ChatFrameUtil) == "table" and ChatFrameUtil.ActivateChat then hooksecurefunc(ChatFrameUtil, "ActivateChat", chatHistoryBox)
    elseif type(ChatEdit_ActivateChat) == "function" then hooksecurefunc("ChatEdit_ActivateChat", chatHistoryBox) end
  end
end
-- /ofa chathistory: what the chat history sees (for bug reports)
function QoL.ChatHistoryInfo()
  local eb = _G.ChatFrame1EditBox
  msg(string.format("Message history: %s, %d saved, box hooked: %s, Alt arrow mode: %s, ActivateChat: %s",
    QoL.Get("chatHistory") and "on" or "off", #chatHist, tostring(eb and eb.ofaHist or false),
    tostring(eb and eb.GetAltArrowKeyMode and eb:GetAltArrowKeyMode()), type(type(ChatFrameUtil) == "table" and ChatFrameUtil.ActivateChat or ChatEdit_ActivateChat)))
end

-- used by the other parts
P.partyInvite, P.whisper, P.duelRequested, P.now, P.thanksSettle, P.playerAura = partyInvite, whisper, duelRequested, now, thanksSettle, playerAura
P.setupCopyButtons, P.setupChatHistory = setupCopyButtons, setupChatHistory
