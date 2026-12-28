local _, FLT = ...
-- Quality of Life, Events: The events, handed on to the parts above, and the live reaction to switches in the tab. Loaded last.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local migrate, on, inCombat, allowed, quickLoot, autoRepair = P.migrate, P.on, P.inCombat, P.allowed, P.quickLoot, P.autoRepair
local junkChanged, sellJunk, questDetail, questProgress, questComplete, questGreeting = P.junkChanged, P.sellJunk, P.questDetail, P.questProgress, P.questComplete, P.questGreeting
local gossipShow, updateXP, partyInvite, whisper, duelRequested, thanksSettle = P.gossipShow, P.updateXP, P.partyInvite, P.whisper, P.duelRequested, P.thanksSettle
local playerAura, setupCopyButtons, setupChatHistory, checkBuffs, buffAura, addItemLines = P.playerAura, P.setupCopyButtons, P.setupChatHistory, P.checkBuffs, P.buffAura, P.addItemLines
local setupTooltips, lootMessage, moneyChanged, moneyMessage, helperFrame, bagsChanged = P.setupTooltips, P.lootMessage, P.moneyChanged, P.moneyMessage, P.helperFrame, P.bagsChanged
local checkDurability, applyCamera, applyChatFont, setupClassColors, refreshClassColors, scales = P.checkDurability, P.applyCamera, P.applyChatFont, P.setupClassColors, P.refreshClassColors, P.scales
local makeMovable, setupMovable, updateBagSlots, applyHideErrors, errorMessage, SPK = P.makeMovable, P.setupMovable, P.updateBagSlots, P.applyHideErrors, P.errorMessage, P.SPK
local applySparkles, sparkleSwitch, cvarChanged = P.applySparkles, P.sparkleSwitch, P.cvarChanged

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local ev = CreateFrame("Frame")

local EVENTS = {
  "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "ADDON_LOADED",
  "LOOT_READY", "LOOT_OPENED", "MERCHANT_SHOW", "MERCHANT_CLOSED",
  "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_GREETING", "GOSSIP_SHOW", "QUEST_ACCEPT_CONFIRM",
  "PARTY_INVITE_REQUEST", "CHAT_MSG_WHISPER", "DUEL_REQUESTED",
  "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "QUEST_WATCH_LIST_CHANGED",
  "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_SKILL", "PLAYER_MONEY", "UI_ERROR_MESSAGE", "LOOT_CLOSED", "CVAR_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "ZONE_CHANGED_NEW_AREA",
}
for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player") else pcall(ev.RegisterEvent, ev, "UNIT_AURA") end
pcall(ev.RegisterEvent, ev, "MINIMAP_UPDATE_TRACKING") -- Find Herbs / Minerals in the buff reminder (6.2.2)
pcall(ev.RegisterEvent, ev, "PLAYER_CONTROL_LOST"); pcall(ev.RegisterEvent, ev, "PLAYER_CONTROL_GAINED") -- buff reminder: flight paths (6.17.0-beta27)
-- buff reminder: weapon enchants are no aura (user 05.11.: Flametongue clicked off gave no card until another buff
-- changed) - the weapon enchant / inventory events check too (debounced)
pcall(ev.RegisterEvent, ev, "WEAPON_ENCHANT_CHANGED")
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_INVENTORY_CHANGED", "player") end
-- buff reminder: a watched buff cast again in combat (6.0.3)
if ev.RegisterUnitEvent then
  pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
  pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SENT", "player")
end

local function onEventSafe(_, event, ...)
  -- chat texts can be "secret" in combat on newer clients: nothing to read then
  if (event:find("^CHAT_MSG") or event == "UI_ERROR_MESSAGE") and FLT.IsSecret(...) then return end
  if event == "PLAYER_LOGIN" then
    junkChanged()
    migrate()
    setupClassColors(); setupTooltips(); setupMovable(); setupCopyButtons(); setupChatHistory()
    if QoL.Get("cameraZoom") then applyCamera(true) end
    if QoL.Get("hideErrors") then applyHideErrors(true) end
    if QoL.Get("questSparkles") then applySparkles() end
    QoL.SnapshotRecipes()
    P.lastMoney = GetMoney and GetMoney() or 0
    if C_Timer and C_Timer.After then
      C_Timer.After(2, function() applyChatFont(QoL.Get("chatFont")); updateBagSlots(); updateXP(); checkDurability() end)
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    thanksSettle()
    if QoL.Get("hideErrors") then applyHideErrors(true) end
    if QoL.Get("buffReminder") then C_Timer.After(2, checkBuffs) end
    updateBagSlots(); checkDurability()
  elseif event == "PLAYER_LOGOUT" then
    QoL.SnapshotRecipes()
  elseif event == "ADDON_LOADED" then
    -- a moment later (6.2.10): a window addon can load inside a protected action of the game (Inspect from the player
    -- menu loads Blizzard_InspectUI) - touching its window right there taints that action
    if C_Timer and C_Timer.After then C_Timer.After(0, setupMovable) else setupMovable() end
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    P.lootSeq = P.lootSeq + 1
    quickLoot()
    -- the helper still shown from the last loot (a right-click on the open corpse reopens it): checked again at once,
    -- so it stays, sits at the new loot window and shows the loot (user 06.11. video: it blinked, and an early
    -- "Inventory is full" had switched it to "loot again" while the loot was open)
    if event == "LOOT_OPENED" and P.helper and P.helper:IsShown() then QoL.ScheduleBagsFull(0.05) end
  elseif event == "MERCHANT_SHOW" then
    QoL._merchantOpen = true
    autoRepair(); sellJunk(QoL.Restock)
  elseif event == "MERCHANT_CLOSED" then QoL._merchantOpen = nil
  elseif event == "QUEST_DETAIL" then questDetail()
  elseif event == "QUEST_PROGRESS" then questProgress()
  elseif event == "QUEST_COMPLETE" then questComplete()
  elseif event == "QUEST_GREETING" then questGreeting()
  elseif event == "GOSSIP_SHOW" then gossipShow()
  elseif event == "QUEST_ACCEPT_CONFIRM" then
    if QoL.Get("autoAccept") and not QoL.QuestPaused() and ConfirmAcceptQuest then ConfirmAcceptQuest(); if StaticPopup_Hide then StaticPopup_Hide("QUEST_ACCEPT") end end
  elseif event == "PARTY_INVITE_REQUEST" then partyInvite(...)
  elseif event == "CHAT_MSG_WHISPER" then whisper(...)
  elseif event == "DUEL_REQUESTED" then duelRequested(...)
  elseif event == "UNIT_AURA" then playerAura(...); if (...) == "player" then buffAura() end
  elseif event == "MINIMAP_UPDATE_TRACKING" then buffAura()
  elseif event == "WEAPON_ENCHANT_CHANGED" or event == "UNIT_INVENTORY_CHANGED" then buffAura(true)
  elseif event == "UNIT_SPELLCAST_SENT" then
    local _, target, _, id = ...
    QoL.BuffSent(target, id)
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local id = select(3, ...)
    QoL.BuffCast(id)
    -- Drain Soul started (its name: all ranks, any client language); the bags full helper skips its Soul Shard
    if QoL._drainName == nil and GetSpellInfo then QoL._drainName = GetSpellInfo(1120) or false end
    if QoL._drainName and id and GetSpellInfo and GetSpellInfo(id) == QoL._drainName then QoL._drainAt = GetTime() end
  elseif event == "UI_ERROR_MESSAGE" then errorMessage(...)
  elseif event == "LOOT_CLOSED" then
    P.pendingLoot = nil; QoL._quickLootAt = nil
    -- 6.1.6 (CurseForge comment 06.11.): a right-click on an open corpse closes and reopens the loot, and the "Inventory
    -- is full" error showed the helper again - it blinked. Hidden a moment later, and not when the loot is open again
    -- (user 06.11. video: 0.3 s was too short - the server reopens the loot later; now 1.5 s and only when no loot
    -- window opened in between)
    if P.helper and not P.helper.noLoot then
      if C_Timer and C_Timer.After then
        local seq = P.lootSeq
        C_Timer.After(1.5, function()
          local open = (GetNumLootItems and (GetNumLootItems() or 0) > 0) or (type(LootFrame) == "table" and LootFrame:IsShown())
          if P.helper and not P.helper.noLoot and not open and seq == P.lootSeq then P.helper:Hide() end
        end)
      else P.helper:Hide() end
    end
  elseif event == "CVAR_UPDATE" then cvarChanged(...)
  elseif event == "PLAYER_REGEN_ENABLED" then if QoL._waiting then QoL.ApplyWaiting() end
    if SPK.pending then applySparkles() end; if QoL.Get("buffReminder") then checkBuffs() end
    if P.movablePending then local l = P.movablePending; P.movablePending = nil; for name in pairs(l) do makeMovable(name) end end
  elseif event == "PLAYER_REGEN_DISABLED" then QoL.BuffCombatStart()
  elseif event == "PLAYER_CONTROL_LOST" or event == "PLAYER_CONTROL_GAINED" then
    if QoL.Get("buffReminder") then C_Timer.After(0.5, checkBuffs) end -- a flight path starts / ends (UnitOnTaxi is set a moment later)
  elseif event == "ZONE_CHANGED_NEW_AREA" then if QoL.Get("buffReminder") and QoL.Get("buffSleepCities") then checkBuffs() end
  elseif event == "CHAT_MSG_LOOT" then lootMessage(...)
  elseif event == "CHAT_MSG_MONEY" then moneyMessage()
  elseif event == "CHAT_MSG_SKILL" then QoL.SkillMessage(...)
  elseif event == "PLAYER_MONEY" then moneyChanged()
  elseif event == "UPDATE_INVENTORY_DURABILITY" then checkDurability()
  elseif event == "BAG_UPDATE_DELAYED" then updateBagSlots(); bagsChanged(); if QoL.BuffBags then QoL.BuffBags() end
  elseif event == "QUEST_LOG_UPDATE" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "QUEST_WATCH_LIST_CHANGED" then
    -- QUEST_LOG_UPDATE fires very often; read the quest log at most twice a second
    if QoL.Get("questXP") and not P.xpPending then
      P.xpPending = true
      if C_Timer and C_Timer.After then C_Timer.After(0.5, function() P.xpPending = false; updateXP() end) else P.xpPending = false; updateXP() end
    elseif not QoL.Get("questXP") then updateXP() end
  elseif event == "PLAYER_TARGET_CHANGED" or event == "GROUP_ROSTER_UPDATE" then refreshClassColors()
  end
end
ev:SetScript("OnEvent", function(...) FLT.SafeCall("QoL", onEventSafe, ...) end)

-- live reaction to switches in the tab
on("cameraZoom", applyCamera)
on("hideErrors", applyHideErrors)
on("chatFont", applyChatFont)
on("questSparkles", sparkleSwitch)
on("copyChat", setupCopyButtons)
on("chatHistory", setupChatHistory)
on("buffReminder", function() checkBuffs() end)
on("buffSleepCities", function() checkBuffs() end)
on("buffScale", function() QoL.BuffLayout() end)
on("buffIconOnly", function() QoL.BuffLayout() end)
on("buffFlash", function() checkBuffs() end)
on("buffSnoozeBtn", function() checkBuffs() end) -- shown / hidden at once (user 05.11.)
on("moveWindows", setupMovable)
on("resizeWindows", function(v)
  setupMovable()
  -- switched off: back to the normal size (the remembered sizes stay for when it is switched on again)
  for name, sc in pairs(scales()) do
    local f = _G[name]
    if type(f) == "table" and f.ofaMovable and f:IsShown() and not (inCombat() and f:IsProtected()) then f:SetScale(v and sc or 1) end
  end
end)
on("bagSlots", updateBagSlots)
on("quiverAmmo", QoL._bagBarRedraw)
on("questXP", updateXP)
on("questXPTracked", updateXP)
on("classColors", refreshClassColors)
on("classBright", refreshClassColors)
on("mapFog", function() if FLT.RefreshMapFog then FLT.RefreshMapFog() end end)
on("mapFogAlpha", function() if FLT.RefreshMapFog then FLT.RefreshMapFog() end end)
on("mapFogTint", function() if FLT.RefreshMapFog then FLT.RefreshMapFog() end end)
-- tints for the unexplored parts (6.5.0): colour multiplied onto the map picture
QoL.FOG_TINTS = { red = { 1, 0.6, 0.6 }, gold = { 1, 0.9, 0.5 }, blue = { 0.6, 0.6, 1 }, green = { 0.6, 1, 0.6 }, grey = { 0.6, 0.6, 0.6 } } -- a colour cast (blue = Leatrix Maps)
QoL.FOG_TINT_OPTIONS = { { key = "off", label = N"No tint" }, { key = "red", label = N"Red" }, { key = "gold", label = N"Gold" },
  { key = "blue", label = N"Blue" }, { key = "green", label = N"Green" }, { key = "grey", label = N"Grey" } }
on("durability", function() P.warnedDurability = false; checkDurability() end)


-- test hooks
QoL._allowed, QoL._addItemLines, QoL._ev, QoL._sellJunk = allowed, addItemLines, ev, sellJunk
QoL._helperFrame = helperFrame
