local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Quality of Life "chatHide" (5.7.3, user 27.10., off by default): a small button next to the chat and a key binding
-- (Key Bindings > OneForAll) hide / show all chat windows with their tabs. "chatAutoHide" (seconds, 0 = off) hides
-- the chat after that long without a new message; a new message or opening the chat input shows it again.
-- Lean: one AddMessage hook per chat window (returns at once while auto-hide is off), one timer that is restarted.

local CH = {}
FLT.ChatHide = CH
local Q = FLT.QoL
local hidden, saved = false, {} -- saved[frame] = true (hidden) or its alpha before (made invisible)
local windowID = {} -- [chat window] = its number
local byAuto = false -- hidden by "Hide chat after" (shown again when that is set back to Never)
local button, timer

local function frames()
  local list = {}
  for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
    -- EditBox: with the chat style "IM Style" the input line stays shown all the time (user 27.10.)
    for _, suffix in ipairs({ "", "Tab", "ButtonFrame", "EditBox" }) do
      local f = _G["ChatFrame" .. i .. suffix]
      if type(f) == "table" and f.SetShown then
        list[#list + 1] = f
        if suffix == "" then windowID[f] = i end
      end
    end
  end
  if type(GeneralDockManager) == "table" then list[#list + 1] = GeneralDockManager end
  -- the "Social (O)" friends button left of the chat (user 12.11.2026)
  if type(QuickJoinToastButton) == "table" and QuickJoinToastButton.SetShown then list[#list + 1] = QuickJoinToastButton end
  return list
end

-- With the game's Gamepad UI the chat is only made invisible (alpha 0), never hidden (6.9.0-beta19, Discord oftiel / samuraijack42 /
-- theroboto "Conflict when using Gamepad Interface"): a chat window's OnHide and its input line losing focus call the game's
-- GamepadMode.FrameControlsManager (FloatingChatFrame.lua ClearGamepadFocus -> FrameHidden -> binding sets -> the active action bar).
-- Hidden from addon code, all of that ran tainted by OneForAll and the pad's buttons were blocked until /reload
-- ("SetPreferredGamepadInteractTarget()", "SetActiveActionBar()"). Invisible windows still take the mouse.
local function padUI()
  local ok, on = pcall(function() return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() end)
  if ok and on then return true end
  return (FLT.PadActive and FLT.PadActive()) and true or false
end
-- A chat window's OnHide tells the game "closed" (SetChatWindowShown(id, false)): after a /reload or logout with the chat hidden, or at the
-- next UPDATE_CHAT_WINDOWS, the game then closes every undocked window for good and empties its channels (6.24.0-beta1, Discord bloodeki).
-- So right after hiding a window we tell the game that it is still open.
local function hideAll()
  local soft = padUI()
  for _, f in ipairs(frames()) do
    if f:IsShown() then
      if soft or type(saved[f]) == "number" then
        if type(saved[f]) ~= "number" then saved[f] = f:GetAlpha() or 1 end
        f:SetAlpha(0)
      else
        saved[f] = true
        f:Hide()
        local id = windowID[f]
        if id and SetChatWindowShown then SetChatWindowShown(id, true) end
      end
    end
  end
end
local function setHidden(on)
  if on == hidden then return end
  hidden = on
  byAuto = false
  if on then hideAll() else
    local selected = FCFDock_GetSelectedWindow and GENERAL_CHAT_DOCK and FCFDock_GetSelectedWindow(GENERAL_CHAT_DOCK)
    for f, was in pairs(saved) do -- only what was shown before
      if type(was) == "number" then f:SetAlpha(was)
      -- the game may have picked another tab of the dock meanwhile: only that one is shown
      elseif not (windowID[f] and f.isDocked and selected and selected ~= f) then f:Show()
      elseif SetChatWindowShown then SetChatWindowShown(windowID[f], false) end
    end
    wipe(saved)
  end
  if button then button.icon:SetDesaturated(on) end
end
function CH.Toggle() setHidden(not hidden) end
function CH.IsHidden() return hidden end

-- auto-hide: (re)start the timer
local function autoSeconds() return tonumber(Q.Get("chatAutoHide")) or 0 end
local function restart()
  if timer then timer:Cancel(); timer = nil end
  local s = autoSeconds()
  if s <= 0 or not (C_Timer and C_Timer.NewTimer) then return end
  timer = C_Timer.NewTimer(s, function()
    timer = nil
    -- not while typing or with the mouse on the chat
    local active = type(ChatFrameUtil) == "table" and ChatFrameUtil.GetActiveWindow or ChatEdit_GetActiveWindow
    local eb = active and active()
    if (eb and (not eb.HasFocus or eb:HasFocus())) or (type(ChatFrame1) == "table" and ChatFrame1.IsMouseOver and ChatFrame1:IsMouseOver()) then restart(); return end
    setHidden(true); byAuto = true
  end)
end
local function onMessage()
  if autoSeconds() <= 0 then return end
  setHidden(false); restart()
end

-- the button left of the chat, next to the chat menu button (it stays visible while the chat is hidden)
local function makeButton()
  local b = CreateFrame("Button", "OneForAllChatHideButton", UIParent); b:SetSize(22, 22)
  local anchor = ChatFrameMenuButton or ChatFrame1
  if anchor == ChatFrameMenuButton then b:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
  else b:SetPoint("TOPRIGHT", ChatFrame1, "TOPLEFT", -6, 0) end
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnClick", CH.Toggle)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(hidden and L["Show chat"] or L["Hide chat"], 1, 0.82, 0)
    GameTooltip:AddLine(L["A key for it: Key Bindings > OneForAll."], 1, 1, 1, true); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function CH.Apply()
  if Q.Get("chatHide") then
    if not button then button = makeButton() end
    button:Show()
  elseif button then button:Hide() end
  if autoSeconds() > 0 then restart() else
    if timer then timer:Cancel(); timer = nil end
    -- "Never" again (user 27.10.): bring back a chat that the timer hid; also when no button is left to show it
    if hidden and (byAuto or not Q.Get("chatHide")) then setHidden(false) end
  end
end

local hooked
local function hookAll()
  if hooked then return end
  hooked = true
  for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
    local cf = _G["ChatFrame" .. i]
    if type(cf) == "table" and cf.AddMessage then hooksecurefunc(cf, "AddMessage", onMessage) end
  end
  -- typing always brings the chat back; an input line inside a hidden window may not have got the focus
  local function typing(eb)
    if hidden then
      setHidden(false)
      if type(eb) == "table" and eb.HasFocus and not eb:HasFocus() then eb:SetFocus() end
    end
    restart()
  end
  -- the game calls ChatFrameUtil.ActivateChat; ChatEdit_ActivateChat is only its old name, a hook there never runs
  if type(ChatFrameUtil) == "table" and ChatFrameUtil.ActivateChat then hooksecurefunc(ChatFrameUtil, "ActivateChat", typing)
  elseif type(ChatEdit_ActivateChat) == "function" then hooksecurefunc("ChatEdit_ActivateChat", typing) end
  -- a window closed while the chat is hidden stays closed (it is hidden already: no OnHide tells the game)
  if type(FCF_Close) == "function" then
    hooksecurefunc("FCF_Close", function(frame, fallback)
      local f = fallback or frame
      if not hidden or not f or f == DEFAULT_CHAT_FRAME or not saved[f] then return end
      saved[f] = nil
      local id = windowID[f]
      if not id then return end
      local tab = _G["ChatFrame" .. id .. "Tab"]
      if tab then saved[tab] = nil end
      if SetChatWindowShown then SetChatWindowShown(id, false) end
    end)
  end
end

-- key binding (Bindings.xml)
-- (BINDING_HEADER_ONEFORALL: UI/KeyBindings.lua)
BINDING_NAME_ONEFORALL_TOGGLECHAT = "Hide / show chat"
function OneForAll_ToggleChat() CH.Toggle() end

-- the game sets its chat windows up anew (and shows them) at these events: a hidden chat stays hidden
local waiting
local function again() waiting = nil; if hidden then hideAll() end end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event)
  if event ~= "PLAYER_LOGIN" then
    if hidden and not waiting and C_Timer then waiting = true; C_Timer.After(0, again) end
    return
  end
  self:UnregisterEvent("PLAYER_LOGIN")
  self:RegisterEvent("UPDATE_CHAT_WINDOWS"); self:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
  BINDING_NAME_ONEFORALL_TOGGLECHAT = L["Hide / show chat"] -- the chosen language is known from ADDON_LOADED on
  hookAll()
  Q.On("chatHide", CH.Apply); Q.On("chatAutoHide", CH.Apply)
  CH.Apply()
end)
