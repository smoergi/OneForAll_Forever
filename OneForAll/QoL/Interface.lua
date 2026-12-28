local _, FLT = ...
-- Quality of Life, Interface: The game's own interface: durability warning, camera, chat font, class colours, movable windows, free bag slots, hidden error messages, quest sparkles.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local db, msg, inCombat, NUM_BAGS, lootError = P.db, P.msg, P.inCombat, P.NUM_BAGS, P.lootError

-- ---------------------------------------------------------------------------
-- Durability warning
-- ---------------------------------------------------------------------------
P.warnedDurability = false
local function checkDurability()
  if not QoL.Get("durability") or not GetInventoryItemDurability then return end
  local low = 1
  for slot = 1, 19 do
    local cur, max = GetInventoryItemDurability(slot)
    if cur and max and max > 0 then low = math.min(low, cur / max) end
  end
  local limit = (QoL.Get("durabilityPct") or 20) / 100
  if low <= limit and not P.warnedDurability then
    P.warnedDurability = true
    local text = string.format(L["Your gear is at %d%% durability - time to repair."], math.floor(low * 100 + 0.5))
    if UIErrorsFrame then UIErrorsFrame:AddMessage(text, 1, 0.35, 0.3) end
    msg(text)
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING) end
  elseif low > limit + 0.05 then
    P.warnedDurability = false
  end
end

-- ---------------------------------------------------------------------------
-- Camera zoom, chat font, raid frame CVars
-- ---------------------------------------------------------------------------
local function applyCamera(on)
  if not GetCVar or not SetCVar then return end
  local d = db(); if not d then return end
  if on then
    if not d.cameraOrig then d.cameraOrig = GetCVar("cameraDistanceMaxZoomFactor") end
    if not pcall(SetCVar, "cameraDistanceMaxZoomFactor", "4") then pcall(SetCVar, "cameraDistanceMaxZoomFactor", "2.6") end
  elseif d.cameraOrig then
    pcall(SetCVar, "cameraDistanceMaxZoomFactor", d.cameraOrig); d.cameraOrig = nil
  end
end

-- The game keeps a chat window's font size for good, so "off" has to put the old one back (6.12.0-beta11, Discord samwise126 04.12.2026:
-- the chat stayed at our size after switching it off): the sizes found at the first change are remembered per character
-- (OneForAllCharDB.chatFontOrig) and restored when the option goes off. Who had it on before this version gets back what the game
-- holds now (our size) - the chat tab's own "Font Size" menu sets it then.
local function applyChatFont(size)
  size = tonumber(size); if size and size <= 0 then size = nil end
  local c = type(OneForAllCharDB) == "table" and OneForAllCharDB or nil
  local orig = c and c.chatFontOrig
  if not size and not orig then return end
  if size and c and not orig then orig = {}; c.chatFontOrig = orig end
  for i = 1, tonumber(NUM_CHAT_WINDOWS) or 10 do
    local cf = _G["ChatFrame" .. i]
    if type(cf) == "table" then
      local f, cur, fl = cf:GetFont()
      if size and orig and not orig[i] and cur then orig[i] = math.floor(cur + 0.5) end
      local to = size or (orig and orig[i])
      if to then
        if FCF_SetChatWindowFontSize then pcall(FCF_SetChatWindowFontSize, nil, cf, to)
        elseif f then cf:SetFont(f, to, fl) end
      end
    end
  end
  if not size and c then c.chatFontOrig = nil end
end

-- Game settings (CVars) shown as switches; they stay in sync with the game menu.
QoL.CVARS = { raidClassColor = "raidFramesDisplayClassColor", raidPowerBars = "raidFramesDisplayPowerBars", autoLoot = "autoLootDefault" }
function QoL.GetCVarSwitch(key)
  local name = QoL.CVARS[key]
  return name and GetCVarBool and GetCVarBool(name) or false
end
-- Item comparison only with Shift: the game setting alwaysCompareItems, inverted
-- (switch on = 0, the same as /console alwaysCompareItems 0). It is read from the
-- game every time, so the switch always shows the current state.
function QoL.GetCompareShift()
  return not (GetCVarBool and GetCVarBool("alwaysCompareItems"))
end
function QoL.SetCompareShift(on)
  if SetCVar then pcall(SetCVar, "alwaysCompareItems", on and "0" or "1") end
end
function QoL.SetCVarSwitch(key, value)
  local name = QoL.CVARS[key]
  if not name or not SetCVar then return end
  if inCombat() and key ~= "autoLoot" then msg(L["This can be changed after combat."]); return end
  pcall(SetCVar, name, value and "1" or "0")
  if CompactUnitFrameProfiles_ApplyCurrentSettings then pcall(CompactUnitFrameProfiles_ApplyCurrentSettings) end
end

-- ---------------------------------------------------------------------------
-- Class colours on the default unit frames (player, target, party ...)
-- ---------------------------------------------------------------------------
-- "Brighter colors" (5.6.8, user 22.10.): the client's health bar art is dark, desaturated and tinted it makes
-- the class colors dull; a plain bar instead, the original art is put back when it is switched off
-- 6.16.0-beta1 (Discord oftiel 11.12.2026, Gamepad UI: 91x SetPreferredGamepadInteractTarget() blocked in one session, on every
-- target change): what we remember about the game's bars lives in OUR tables (weak keys), never as fields on Blizzard's frames -
-- a field written onto them taints them
-- (on FLT, not a new local: QoL.lua is at Lua's limit of 200 locals)
FLT._barMem = { tex = setmetatable({}, { __mode = "k" }),    -- [texture] = { atlas, file }
                 on = setmetatable({}, { __mode = "k" }),     -- [bar] = true
                 color = setmetatable({}, { __mode = "k" }) } -- [bar] = { r, g, b }
local function plainBar(tex, on)
  if on then
    if not FLT._barMem.tex[tex] then FLT._barMem.tex[tex] = { tex.GetAtlas and tex:GetAtlas(), tex:GetTexture() } end
    tex:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
  elseif FLT._barMem.tex[tex] then
    local o = FLT._barMem.tex[tex]; FLT._barMem.tex[tex] = nil
    if o[1] and tex.SetAtlas then tex:SetAtlas(o[1]) elseif o[2] then tex:SetTexture(o[2]) end
  end
end
local function restoreBar(bar)
  if not FLT._barMem.on[bar] then return end
  FLT._barMem.on[bar] = nil
  local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  if tex and tex.SetDesaturated then tex:SetDesaturated(false) end
  if tex then plainBar(tex, false) end
  local o = FLT._barMem.color[bar]
  if o then bar:SetStatusBarColor(o[1], o[2], o[3]) end
end
local function colorBar(bar, unit)
  if not bar or not bar.SetStatusBarColor then return end
  unit = unit or bar.unit
  -- only the player, target, focus and party frames: nameplate bars are left alone
  -- (their values are hidden in combat and touching them taints the nameplates)
  if type(unit) ~= "string" or FLT.IsSecret(unit) or unit:find("^nameplate") then return end
  -- a value the game hides (enemy players on battlegrounds): the bar goes back to the game's colour - it kept the class colour of
  -- the target before (6.9.0-beta5, Discord kevboizm 04.12.: "colors often do not match the actual class" on enemy target frames)
  local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
  if FLT.IsSecret(isPlayer) then restoreBar(bar); return end
  if not QoL.Get("classColors") or not isPlayer then restoreBar(bar); return end
  local _, cls = UnitClass(unit)
  if FLT.IsSecret(cls) then restoreBar(bar); return end
  local c = cls and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS or {})[cls]
  if not c then restoreBar(bar); return end
  if not FLT._barMem.on[bar] and bar.GetStatusBarColor then
    local r, g, b = bar:GetStatusBarColor()
    FLT._barMem.color[bar] = { r or 1, g or 1, b or 1 }
  end
  FLT._barMem.on[bar] = true
  local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  if tex then plainBar(tex, QoL.Get("classBright") and true or false) end
  if tex and tex.SetDesaturated then tex:SetDesaturated(true) end
  bar:SetStatusBarColor(c.r, c.g, c.b)
end
local function setupClassColors()
  if type(UnitFrameHealthBar_Update) == "function" and hooksecurefunc then
    hooksecurefunc("UnitFrameHealthBar_Update", function(bar, unit) FLT.SafeCall("ClassColors", colorBar, bar, unit) end)
  end
  if type(HealthBar_OnValueChanged) == "function" and hooksecurefunc then
    hooksecurefunc("HealthBar_OnValueChanged", function(bar) FLT.SafeCall("ClassColors", colorBar, bar) end)
  end
end
local COLOR_FRAMES = { "PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame",
  "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }
local function refreshClassColors()
  for _, name in ipairs(COLOR_FRAMES) do
    local f = _G[name]
    local bar = type(f) == "table" and (f.healthbar or f.HealthBar)
    if bar then colorBar(bar, bar.unit or f.unit) end
  end
end

-- ---------------------------------------------------------------------------
-- Move Blizzard windows (positions are remembered)
-- ---------------------------------------------------------------------------
local MOVABLE = {
  "CharacterFrame", "SpellBookFrame", "QuestLogFrame", "FriendsFrame", "GossipFrame", "QuestFrame",
  "MerchantFrame", "MailFrame", "OpenMailFrame", "BankFrame", "TradeFrame", "TaxiFrame", "PetStableFrame",
  "DressUpFrame", "ItemTextFrame", "TabardFrame", "GuildRegistrarFrame", "PetitionFrame",
  -- (the loot window "LootFrame" was in here up to 6.11.0; out since 6.12.0-beta11: the game's Edit Mode places it ("Loot Window"),
  -- and our saved place nailed it to one spot - Discord daperdude 08.12.2026)
  "ClassTrainerFrame", "TradeSkillFrame", "CraftFrame", "PlayerTalentFrame", "TalentFrame", "InspectFrame",
  "AuctionFrame", "AuctionHouseFrame", "MacroFrame", "KeyBindingFrame", "GuildFrame", "CommunitiesFrame",
  "ContainerFrameCombinedBags", -- the "Combined Backpack" (user 27.10.)
  -- the newer (Mainline) windows of the Forever client (user 27.10.: map, professions, spellbook did not move)
  "WorldMapFrame", "ProfessionsFrame", "ProfessionsBookFrame", "PlayerSpellsFrame", "ClassTalentFrame", "CollectionsJournal",
  "EncounterJournal", "AchievementFrame", "PVEFrame", "QuestLogPopupDetailFrame", "ItemSocketingFrame", "GuildBankFrame",
  "LFGParentFrame", -- Looking For Group (user 31.10.)
  "AddonList", -- the AddOns window (user 02.11.)
  "SettingsPanel", "HelpFrame", "GameMenuFrame", -- Options, Customer Support, Game Menu (user 02.11.)
  "SocialUIFrame", "CalendarFrame", "CatalogShopFrame", -- Social (Friends), Calendar, Shop (Discord Stiandresius 06.11.)
  "LegacySystemFrame", -- Forever's Legacy System (user 09.11.)
  "CooldownViewerSettings", -- Cooldown Settings (6.2.10, Discord sumomo8681 15.11.)
  "ClickBindingFrame", -- Click Casting (6.5.0-beta2, user 29.11.: "das fenster an sich koennen wir noch nicht verschieben")
  "GroupLootContainer", -- the loot roll windows (6.5.0-beta10, user 29.11.: "kannst du das loot fenster auch movable machen?")
}
-- windows whose pages cover them completely: the pages take the mouse, so they are grips as well
local GRIPS = { LFGParentFrame = { "LFGWhoListFrame", "LFGListingFrame", "LFGBrowseFrame" },
  -- the roll windows are grabbed by their item picture (6.6.0-beta11; the container itself has no face). Until beta10 the whole roll
  -- window was a grip and got EnableMouse - since then Need / Greed / Pass did not react for players (Discord geezy1 30.11., 6.5.0,
  -- "reverted to 6.4.0 and it works again"; also DaylightUI's roll windows): the item picture already takes the mouse itself
  GroupLootContainer = { "GroupLootFrame1.IconFrame", "GroupLootFrame2.IconFrame", "GroupLootFrame3.IconFrame", "GroupLootFrame4.IconFrame" } }
local function positions()
  local d = db(); if not d then return {} end
  d.windowPos = d.windowPos or {}
  return d.windowPos
end
-- with a controller connected the bags stay where the game puts them (Discord 06.11.: the controller's cursor jumped
-- between the bag slots while the bag was moved / resized); GamePadEnable alone is 1 also without one (user 06.11.)
local function padBag(name)
  if name ~= "ContainerFrameCombinedBags" or not GetCVar or GetCVar("GamePadEnable") ~= "1" then return false end
  local ok, ids = pcall(function() return C_GamePad and C_GamePad.GetAllDeviceIDs and C_GamePad.GetAllDeviceIDs() end)
  return ok and type(ids) == "table" and #ids > 0
end
-- another addon hides the game's window by moving it off the screen or making it invisible (TSM's crafting / vendor
-- view, Discord Levixa 09.11.: both windows showed): leave it where that addon put it
local function hiddenByAddon(f)
  if f.GetAlpha and (f:GetAlpha() or 1) < 0.05 then return true end
  local sc = f.GetScale and f:GetScale()
  if sc and sc < 0.1 then return true end
  local l, t, r, b = f:GetLeft(), f:GetTop(), f.GetRight and f:GetRight(), f.GetBottom and f:GetBottom()
  if not (l and t and UIParent.GetWidth) then return false end
  local k = (f.GetEffectiveScale and f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  local W, H = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
  if W <= 0 or H <= 0 then return false end
  return l * k >= W or t * k <= 0 or (r and r * k <= 0) or (b and b * k >= H) or false
end
-- a saved place inside the screen (6.2.13-beta14, user 20.11.: "fenster einfach nicht im sichtbaren bereich" - Discord again and
-- again: map, bags, game menu gone after a new resolution / UI scale or a size from "Resize Blizzard windows"): the whole window
-- on the screen when it fits, else its top left corner. x, y = TOPLEFT offsets from UIParent's BOTTOMLEFT, in the window's
-- own units (as saved). (A field, not a local: this file is at the 200 locals limit.)
function QoL.OnScreen(f, x, y)
  if not (f.GetWidth and f.GetHeight and UIParent.GetEffectiveScale) then return x, y end
  local ue, fe = UIParent:GetEffectiveScale() or 1, f.GetEffectiveScale and f:GetEffectiveScale() or 1
  if ue <= 0 or fe <= 0 then return x, y end
  local W, H = (UIParent:GetWidth() or 0) * ue / fe, (UIParent:GetHeight() or 0) * ue / fe
  if W <= 0 or H <= 0 then return x, y end
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  x = math.max(0, math.min(x, W - math.min(w, W)))
  y = math.min(H, math.max(y, math.min(h, H)))
  return math.floor(x + 0.5), math.floor(y + 0.5)
end
local function applyPos(f, name)
  local p = positions()[name]
  -- a window that is off the screen because of OUR saved place is not "hidden by another addon" (6.2.13-beta14: such a
  -- window was then never put back)
  local ours = false
  if p and f.GetPoint then
    local pt, rel, rp, x, y = f:GetPoint(1)
    ours = pt == "TOPLEFT" and rel == UIParent and rp == "BOTTOMLEFT" and x and y and math.abs(x - p[1]) < 1 and math.abs(y - p[2]) < 1
  end
  if padBag(name) or (not ours and hiddenByAddon(f)) then return end
  -- the full screen map has its own place (6.2.13-beta15, Discord kritch 21.11.: "if you move the quest map it changes the
  -- alignment of the fullscreen map") - the saved place is only for the small map
  if f.IsMaximized and f:IsMaximized() then return end
  if not p or not QoL.Get("moveWindows") then return end
  if inCombat() and f:IsProtected() then return end
  local x, y = QoL.OnScreen(f, p[1], p[2])
  if x ~= p[1] or y ~= p[2] then p[1], p[2] = x, y end -- the corrected place is kept
  f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end
-- Resize Blizzard windows (6.0.1, Discord the_txab, own switch): drag with the right mouse button on a window -
-- right / down = larger, left / up = smaller (50 - 150 %); the size shows at the cursor while dragging and is
-- remembered per window. The OnUpdate only runs while the right button is held.
local function scales()
  local d = db(); if not d then return {} end
  d.windowScale = d.windowScale or {}
  return d.windowScale
end
local function applyScale(f, name)
  if padBag(name) or hiddenByAddon(f) then return end
  local sc = scales()[name]
  if not sc or not QoL.Get("resizeWindows") then return end
  if inCombat() and f:IsProtected() then return end
  f:SetScale(sc)
end
local sizer -- the window being resized: { f =, name =, x =, y =, s =, pct = }
local sizerFrame = CreateFrame("Frame")
local sizeStop -- below
local function sizeUpdate()
  local z = sizer
  if not z then return end
  -- fail-safe (user 01.11.): the window closed or the button was let go somewhere else (the loot window went away
  -- while dragging and the "100 %" stayed on screen): stop; and the % goes away after 3 s without a change
  if not z.f:IsShown() or (IsMouseButtonDown and not IsMouseButtonDown("RightButton")) then sizeStop(); return end
  if z.tip and GetTime() - z.t > 3 then z.tip = nil; if GameTooltip:GetOwner() == z.f then GameTooltip:Hide() end end
  local x, y = GetCursorPosition()
  local ui = UIParent:GetEffectiveScale()
  local d = ((x - z.x) - (y - z.y)) / ui -- right or down = larger
  local sc = math.max(0.5, math.min(1.5, z.s + d / 400))
  sc = math.floor(sc * 20 + 0.5) / 20 -- steps of 5 %
  local pct = math.floor(sc * 100 + 0.5)
  if pct == z.pct then return end
  z.pct, z.t, z.tip = pct, GetTime(), true
  -- keep the top left corner where it is (not for a window the game's Edit Mode places: the loot window, sizeOnly below)
  local f, old = z.f, z.f:GetScale()
  local left, top = f:GetLeft(), f:GetTop()
  f:SetScale(sc)
  if left and top and not z.noMove and not (inCombat() and f:IsProtected()) then
    f:ClearAllPoints(); f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / sc, top * old / sc)
  end
  GameTooltip:SetOwner(f, "ANCHOR_CURSOR"); GameTooltip:SetText(pct .. " %", 1, 0.82, 0); GameTooltip:Show()
end
local function sizeStart(f, name, noMove)
  if inCombat() and f:IsProtected() then return end
  local x, y = GetCursorPosition()
  sizer = { f = f, name = name, x = x, y = y, s = f:GetScale() or 1, noMove = noMove }
  sizerFrame:SetScript("OnUpdate", sizeUpdate)
end
QoL._sizerUpdate = sizeUpdate -- (tests)
sizeStop = function()
  local z = sizer
  if not z then return end
  sizer = nil; sizerFrame:SetScript("OnUpdate", nil)
  if GameTooltip:GetOwner() == z.f then GameTooltip:Hide() end
  if z.pct then -- it was dragged: remember the size (and the place, when windows are moved too)
    local sc = z.f:GetScale()
    scales()[z.name] = (math.abs(sc - 1) > 0.001) and sc or nil
    if QoL.Get("moveWindows") and not z.noMove then
      local left, top = z.f:GetLeft(), z.f:GetTop()
      if left and top then positions()[z.name] = { math.floor(left + 0.5), math.floor(top + 0.5) } end
    end
  end
end

P.movablePending = nil -- windows that loaded in combat (protected ones can only be changed after it), user 05.11.
local function makeMovable(name)
  local f = _G[name]
  if type(f) ~= "table" then return end
  -- windows the game closes to addons (the shop can be one): touching them would be an error - left as they are
  if f.IsForbidden and f:IsForbidden() then return end
  if f.ofaMovable or not f.HookScript or padBag(name) then return end
  if inCombat() and f.IsProtected and f:IsProtected() then
    P.movablePending = P.movablePending or {}; P.movablePending[name] = true
    return
  end
  f.ofaMovable = true
  -- kept on the screen only while it is dragged (6.2.2, Discord Levixa 09.11.: always clamped, TSM's off-screen hiding
  -- pulled the game's crafting / vendor window back into the corner - both windows showed)
  f:SetMovable(true)
  -- (not the roll container: it may be larger than its roll windows and would swallow clicks into the world around them)
  if f.EnableMouse and name ~= "GroupLootContainer" then f:EnableMouse(true) end
  local function down(_, button)
    if button == "RightButton" then
      -- Ctrl + right mouse button (6.2.12-beta2, user 18.11.: a plain right-click inside windows started resizing them)
      if QoL.Get("resizeWindows") and IsControlKeyDown and IsControlKeyDown() then sizeStart(f, name) end
      return
    end
    if button ~= "LeftButton" or not QoL.Get("moveWindows") then return end
    if inCombat() and f:IsProtected() then return end
    if f.IsMaximized and f:IsMaximized() then return end -- the full screen map is not dragged
    if f.SetClampedToScreen then f.ofaClamp = f.IsClampedToScreen and f:IsClampedToScreen() or false; f:SetClampedToScreen(true) end
    f.ofaMoving = true; f:StartMoving()
  end
  local function up(_, button)
    if button == "RightButton" then sizeStop(); return end
    if not f.ofaMoving then return end
    f.ofaMoving = nil; f:StopMovingOrSizing()
    if f.SetClampedToScreen and not (inCombat() and f:IsProtected()) then f:SetClampedToScreen(f.ofaClamp and true or false) end
    if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
    local left, top = f:GetLeft(), f:GetTop()
    if left and top then positions()[name] = { math.floor(left + 0.5), math.floor(top + 0.5) } end
  end
  -- newer windows: the title bar (TitleContainer, on the map inside BorderFrame) lies on top and takes the mouse.
  -- Only the title bar, never BorderFrame itself: it spans the whole map and would swallow every click and tooltip
  -- (user 27.10., beta45-58)
  local border = type(f.BorderFrame) == "table" and f.BorderFrame or nil
  local handles = { f, f.TitleContainer or false, border and border.TitleContainer or false, false }
  for _, g in ipairs(GRIPS[name] or {}) do
    local top, key = g:match("^([^%.]+)%.?(.*)$")
    local h = _G[top]
    if type(h) == "table" and key ~= "" then h = h[key] end
    handles[#handles + 1] = type(h) == "table" and h or false
  end
  for i = 1, #handles do
    local h = handles[i]
    if type(h) == "table" and h.HookScript then
      if h ~= f and h.EnableMouse then
        h:EnableMouse(true)
        -- 6.2.9 (Discord Nigel 14.11.: Leatrix Plus' Wowhead link at the top of the map could no longer be copied): the
        -- title bar now takes the mouse, so hovering stays on it and never reaches what other addons put beneath it.
        -- Passing the hover on lets their text boxes get the mouse again; clicks (dragging) stay with the title bar.
        -- 6.2.10 (Discord fightincowboy 15.11.): only on the world map, where Leatrix' link is - on every window it was
        -- blocked when a window loaded during a protected action (Inspect from the player menu) and the chat menu broke
        if name == "WorldMapFrame" and h.SetPropagateMouseMotion and not (h.IsProtected and h:IsProtected()) then
          pcall(h.SetPropagateMouseMotion, h, true)
        end
      end
      h:HookScript("OnMouseDown", down); h:HookScript("OnMouseUp", up)
    end
  end
  -- a title bar that takes the mouse may lie over the close button (AddOns window: the X could not be clicked, user
  -- 02.11.): the close button goes above it
  local close = f.CloseButton or f.ClosePanelButton or _G[name .. "CloseButton"]
  local title = f.TitleContainer
  if type(close) == "table" and close.SetFrameLevel and type(title) == "table" and title.GetFrameLevel
    and not (close.IsProtected and close:IsProtected()) and close:GetFrameLevel() <= title:GetFrameLevel() then
    close:SetFrameLevel(title:GetFrameLevel() + 2)
  end
  -- the world map switching to full screen: back to the middle when it still sits at our place of the small map; back to
  -- small: our place again (6.2.13-beta15)
  if name == "WorldMapFrame" and f.Maximize and f.Minimize then
    hooksecurefunc(f, "Maximize", function(self)
      local p = positions()[name]
      if not p or (inCombat() and self:IsProtected()) then return end
      local pt, rel, rp, x, y = self:GetPoint(1)
      if pt == "TOPLEFT" and rel == UIParent and rp == "BOTTOMLEFT" and x and y and math.abs(x - p[1]) < 1 and math.abs(y - p[2]) < 1 then
        self:ClearAllPoints(); self:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
      end
    end)
    hooksecurefunc(f, "Minimize", function(self) applyPos(self, name) end)
  end
  -- at once (Discord 09.11., Faith: the window showed at its default place for a moment, then jumped), and once more a
  -- frame later in case the game places it again after its OnShow
  f:HookScript("OnShow", function(self)
    applyScale(self, name); applyPos(self, name)
    if C_Timer and C_Timer.After then C_Timer.After(0, function() applyScale(self, name); applyPos(self, name) end) end
  end)
  -- the roll container is placed again by the game's own layout of the frames at the bottom (beta11, user 29.11.: "das fenster hatte
  -- ich verschoben und ist dann wieder runter gesprungen"): whenever the game sets its point, our place right after
  if name == "GroupLootContainer" then
    hooksecurefunc(f, "SetPoint", function(self)
      if self.ofaPlacing or self.ofaMoving or not positions()[name] or not QoL.Get("moveWindows") then return end
      self.ofaPlacing = true; applyPos(self, name); self.ofaPlacing = nil
    end)
  end
  -- set up a moment after its addon loaded (ADDON_LOADED below): the window may already be open
  if f:IsShown() then applyScale(f, name); applyPos(f, name) end
end
-- the loot window: its SIZE only (6.18.0-beta10, Discord iis4insomnia 13.12.2026 "Loot Window unable to be re-scaled", user 18.12.: "ja"):
-- the game's Edit Mode places it but cannot scale it. Ctrl + right mouse button drag like the other windows; its place is never ours
function QoL.SizeOnly(name) -- (a table field: the file is at 200 locals)
  local f = _G[name]
  if type(f) ~= "table" or f.ofaSizeOnly or not f.HookScript or (f.IsForbidden and f:IsForbidden()) then return end
  f.ofaSizeOnly = true
  f:HookScript("OnMouseDown", function(_, button)
    if button == "RightButton" and QoL.Get("resizeWindows") and IsControlKeyDown and IsControlKeyDown() then sizeStart(f, name, true) end
  end)
  f:HookScript("OnMouseUp", function(_, button) if button == "RightButton" then sizeStop() end end)
  f:HookScript("OnShow", function(self) applyScale(self, name) end)
  if f:IsShown() then applyScale(f, name) end
end
local function setupMovable()
  if not QoL.Get("moveWindows") and not QoL.Get("resizeWindows") then return end
  for _, name in ipairs(MOVABLE) do makeMovable(name) end
  QoL.SizeOnly("LootFrame")
  positions().LootFrame = nil -- no longer ours (6.12.0-beta11): the place saved for the loot window is dropped (its size is ours again)
  -- the game lines up its windows (UIParent panels) again whenever one opens: our places again after that
  if type(UpdateUIPanelPositions) == "function" and not QoL._panelHook then
    QoL._panelHook = true
    hooksecurefunc("UpdateUIPanelPositions", function()
      if not QoL.Get("moveWindows") then return end
      for name in pairs(positions()) do
        local f = _G[name]
        if type(f) == "table" and f.ofaMovable and not f.ofaMoving and f:IsShown() then applyPos(f, name) end
      end
    end)
  end
  -- the game puts the combined bag back at the right edge every time bags open or change: our place again after it
  if type(UpdateContainerFrameAnchors) == "function" and type(ContainerFrameCombinedBags) == "table" and not QoL._bagHook then
    QoL._bagHook = true
    hooksecurefunc("UpdateContainerFrameAnchors", function()
      local f = ContainerFrameCombinedBags
      if f.ofaMovable and not f.ofaMoving and f:IsShown() then applyPos(f, "ContainerFrameCombinedBags") end
    end)
  end
end
function QoL.ResetWindowSizes()
  local d = db(); if d then d.windowScale = {} end
  for _, name in ipairs(MOVABLE) do
    local f = _G[name]
    if type(f) == "table" and f.ofaMovable and f.SetScale and not (inCombat() and f:IsProtected()) then f:SetScale(1) end
  end
  msg(L["Window sizes reset."])
end
function QoL.ResetWindowPositions()
  local d = db(); if d then d.windowPos = {} end
  msg(L["Window positions reset. They return to their default place the next time they open."])
end

-- ---------------------------------------------------------------------------
-- Free bag slots (normal bags only: no quivers, ammo or profession bags)
-- ---------------------------------------------------------------------------
local bagText
function QoL.FreeBagSlots()
  local f = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not f then return nil end
  local free = 0
  for bag = 0, NUM_BAGS do
    local n, family = f(bag)
    if n and (family == 0 or family == nil) then free = free + n end
  end
  return free
end
local function updateBagSlots()
  local btn = MainMenuBarBackpackButton
  if type(btn) ~= "table" then return end
  local on = QoL.Get("bagSlots")
  if not bagText then
    bagText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    bagText:SetPoint("BOTTOMRIGHT", -2, 3)
  end
  local blizz = btn.Count or _G["MainMenuBarBackpackButtonCount"]
  if blizz and blizz.SetAlpha then blizz:SetAlpha(on and 0 or 1) end
  if not on then bagText:Hide(); return end
  local free = QoL.FreeBagSlots()
  bagText:SetText(free and tostring(free) or "")
  if free and free <= 2 then bagText:SetTextColor(1, 0.3, 0.3) else bagText:SetTextColor(1, 1, 1) end
  bagText:Show()
end

-- Ammo on the bag bar (beta48/49, user 09.11.): a quiver / ammo pouch slot (and the ammo slot) shows ALL arrows / bullets
-- in the bags, the same number as the info bar's Class reagent ("wie im info panel alle aus den taschen"), not only
-- what the quiver holds, and never the game's "*" (more than 999; above 9999 as "12k"). A hook after
-- SetItemButtonCount: returns at once for item buttons that are not the bag bar / ammo slot.
function QoL._bagBarCount(btn, count) -- a field, not a local: QoL.lua is at Lua's 200 locals
  if type(count) ~= "number" or count < 1 then return end
  local ammoSlot = btn == _G.CharacterAmmoSlot
  if not (ammoSlot or btn.isBag) or not QoL.Get("quiverAmmo") then return end
  if not ammoSlot then -- bag slots: only quivers and ammo pouches (item class 11)
    local GII = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local id = GetInventoryItemID and btn.GetID and GetInventoryItemID("player", btn:GetID())
    if not (id and GII and select(6, GII(id)) == 11) then return end
  end
  local IB = FLT.InfoBar
  local n = IB and IB.AmmoCount and IB.AmmoCount() or count
  local fs = btn.Count or (btn.GetName and btn:GetName() and _G[btn:GetName() .. "Count"])
  if fs and fs.SetText then fs:SetText(n > 9999 and (math.floor(n / 1000) .. "k") or tostring(n)) end
end
if hooksecurefunc and type(SetItemButtonCount) == "function" then hooksecurefunc("SetItemButtonCount", QoL._bagBarCount) end
-- switched on or off: the bag slots draw their count again (the game's own number when off)
function QoL._bagBarRedraw()
  if type(SetItemButtonCount) ~= "function" or not GetInventoryItemCount then return end
  for _, n in ipairs({ "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot", "CharacterAmmoSlot" }) do
    local b = _G[n]
    if type(b) == "table" and b.GetID then pcall(SetItemButtonCount, b, GetInventoryItemCount("player", b:GetID()) or 0) end
  end
end

-- ---------------------------------------------------------------------------
-- Hide error messages (6.0.1, CurseForge comment 29.10.): the red messages in the middle of the screen ("Out of
-- range", "Not enough rage" ...). The game's error frame stops listening to UI_ERROR_MESSAGE; the few messages worth
-- seeing are shown again from our own handler. Our own messages (AddMessage) are not affected.
-- ---------------------------------------------------------------------------
local KEEP_ERRORS -- built on first use (the global strings exist then)
local function keepError(message)
  if not KEEP_ERRORS then
    KEEP_ERRORS = {}
    for _, k in ipairs({ "ERR_INV_FULL", "ERR_BAG_FULL", "ERR_LOOT_NO_SPACE", "ERR_QUEST_LOG_FULL", "ERR_ITEM_MAX_COUNT",
      "ERR_NOT_ENOUGH_MONEY" }) do
      local v = _G[k]; if type(v) == "string" then KEEP_ERRORS[v] = true end
    end
    KEEP_ERRORS["Inventory is full."] = true
  end
  return KEEP_ERRORS[message]
end
local function applyHideErrors(on)
  if type(UIErrorsFrame) ~= "table" or not UIErrorsFrame.UnregisterEvent then return end
  -- another addon or the game may register the event again (Discord punchline5958 16.11.: "There is nothing to attack."
  -- still shown): undo that while the option is on (hook set once, only when the option is used)
  if on and not QoL._errHook and hooksecurefunc then
    QoL._errHook = true
    hooksecurefunc(UIErrorsFrame, "RegisterEvent", function(f, e)
      if e == "UI_ERROR_MESSAGE" and QoL.Get("hideErrors") and not QoL._errOff then f:UnregisterEvent(e) end
    end)
  end
  QoL._errOff = not on -- our own RegisterEvent below must not be undone
  if on then UIErrorsFrame:UnregisterEvent("UI_ERROR_MESSAGE") else UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE") end
end
local function errorMessage(a1, a2)
  local message = type(a1) == "string" and a1 or a2 -- (errorType, message) on newer clients, (message) on old ones
  lootError(nil, message)
  if QoL.Get("hideErrors") and type(message) == "string" and keepError(message) and type(UIErrorsFrame) == "table" then
    UIErrorsFrame:AddMessage(message, 1, 0.1, 0.1)
  end
end

-- ---------------------------------------------------------------------------
-- Quest loot sparkles: the game's loot glow on quest items (game settings)
-- ---------------------------------------------------------------------------
-- Only the loot glow setting (6.2.1, user 08.11. tested: quest items sparkle also with the outline on, Self Highlight
-- stays). Up to 6.2.0 the four outline settings went off too - that took the player outline away (Discord
-- [d:1568607243702640721]); those players get their saved outline values back once (outlineBack).
local SPK = { cvars = { outlineModeShowLootEffectWhenDisabled = "1" },
  outline = { "graphicsOutlineMode", "OutlineEngineMode", "raidGraphicsOutlineMode", "RAIDOutlineEngineMode" },
  -- graphics presets set the glow back: only these and our own setting are watched
  watch = { graphicsquality = true, raidgraphicsquality = true, outlinemodeshowlooteffectwhendisabled = true },
  pending = false, setting = false, timer = false }
function SPK.outlineBack(d)
  local o = d.sparkleOrig
  if not o then return end
  for _, k in ipairs(SPK.outline) do
    -- only while it is still our "0": a value the player chose since then stays
    if o[k] ~= nil and o[k] ~= "0" and GetCVar(k) == "0" then pcall(SetCVar, k, o[k]) end
    o[k] = nil
  end
end
local function applySparkles()
  if not QoL.Get("questSparkles") or not SetCVar or not GetCVar then return end
  if inCombat() then SPK.pending = true; return end
  SPK.pending = false
  local d = db(); if not d then return end
  d.sparkleOrig = d.sparkleOrig or {}
  SPK.setting = true
  SPK.outlineBack(d)
  for k, v in pairs(SPK.cvars) do
    local cur = GetCVar(k)
    if cur ~= nil then
      if d.sparkleOrig[k] == nil then d.sparkleOrig[k] = cur end
      if cur ~= v then pcall(SetCVar, k, v) end
    end
  end
  SPK.setting = false
end
local function sparkleSwitch(on)
  if on then applySparkles(); return end
  local d = db(); if not d then return end
  if not d.sparkleOrig and GetCVar and GetCVar("outlineModeShowLootEffectWhenDisabled") ~= "1" then return end -- already off
  if inCombat() then msg(L["This can be changed after combat."]); return end
  d.sparkleOrig = d.sparkleOrig or {}
  SPK.outlineBack(d)
  d.sparkleOrig = nil
  -- back to the game's default "0", not to a saved value (6.2.10, Discord locksmite 16.11.: NPCs kept glowing - a saved
  -- "1" from earlier versions came back; players needed /console outlineModeShowLootEffectWhenDisabled 0)
  for k in pairs(SPK.cvars) do pcall(SetCVar, k, "0") end
  msg(L["Quest loot sparkles switched off. Restart the game for it to take full effect."])
end
local function cvarChanged(name)
  if SPK.setting or SPK.timer or type(name) ~= "string" or not SPK.watch[name:lower()] then return end
  if not QoL.Get("questSparkles") then return end
  if not (C_Timer and C_Timer.After) then applySparkles(); return end
  SPK.timer = true -- one check for a whole preset change
  C_Timer.After(1, function() SPK.timer = false; applySparkles() end)
end

-- used by the other parts
P.checkDurability, P.applyCamera, P.applyChatFont, P.setupClassColors, P.refreshClassColors, P.scales = checkDurability, applyCamera, applyChatFont, setupClassColors, refreshClassColors, scales
P.makeMovable, P.setupMovable, P.updateBagSlots, P.applyHideErrors, P.errorMessage, P.SPK = makeMovable, setupMovable, updateBagSlots, applyHideErrors, errorMessage, SPK
P.applySparkles, P.sparkleSwitch, P.cvarChanged = applySparkles, sparkleSwitch, cvarChanged
