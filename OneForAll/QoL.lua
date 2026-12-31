local _, FLT = ...
-- a readable text from the game or nil (FLT.Str in Core.lua; the same here for the mock tests, no extra local)
FLT.Str = FLT.Str or function(v) if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end return v end

-- Quality of Life: small automations and tooltip additions. Every feature has
-- its own switch in the Quality of Life tab. The default (on/off) is decided by
-- the user per option (DEFAULTS); most are off so they do not clash with other
-- QoL addons. Holding Shift pauses the automations
-- (repair, junk, quests, invites, duels).
-- Settings: OneForAllDB.qol[key].

local QoL = {}
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
FLT.QoL = QoL
-- The features are in QoL/*.lua (6.23.0, user 27.12.2026: one file was at Lua's limit of 200 locals), loaded after this file in the
-- order of the toc, Events last. QoL.P: what the parts share - functions are put there at the end of a file and taken as locals at the
-- top of a later one; values that change (P.helper, P.lootSeq, P.lastMoney ...) are always read and written as P.<name>.
local P = {}
QoL.P = P

local DEFAULTS = {
  lootFeedQuality = 1, lootFeedMoney = true, lootFeedScale = 100,
  lootFeedSkillWeapon = true, lootFeedSkillProf = true, -- skill-ups in the loot feed (6.2.17-beta29): on (user 25.11.: "standard an")
  inviteMode = "friendsguild", keywordMode = "friendsguild", keyword = "inv", duelMode = "friendsguild",
  durabilityPct = 20, mmDir = "auto", logoColor = "teal", -- logo color: turquoise by default (user 27.10.)
  logoSize = 100, -- size of the minimap / collector button in % (6.2.11, user 17.11.; 100 = as before)
  junkKey = "alt-right", -- the click that marks junk in the bags (6.2.12-beta3, user 18.11.: default stays Alt + right-click)
  lowRank = true, -- on by default (user 15.10.)
  tipMousePos = "BOTTOMRIGHT", -- Tooltip at the mouse: off, bottom right preselected (user 13.11.; the list showed "Top left" before)
  mapLandmarks = true, lmDungeons = true, lmFlight = true, lmTransport = true, lmTransitions = true, -- transitions: on like all landmarks (user 01.11.) -- Map Landmarks: on with all parts (user 16.10.)
  gearValue = true, -- Gear Planner Value in item tooltips: on (user 16.10.)
  tipItemLevel = false, -- "Item Level n" in the tooltip of gear (6.19.0-beta9): off (user 20.12.2026: "dieser standardmaessig aus")
  tipSet = true, -- "Set: Shadow, Heal" in the tooltip of gear in your gear sets (6.23.0-beta3): on (user 27.12.2026: "Ja einschalten")
  setGuard = true, -- asks before an item of a gear set is sold or destroyed (6.23.0-beta3): on (user 27.12.2026: "Ja einschalten")
  tipSpec = true, -- talent spec of other players in their tooltip (6.20.0-beta4; on: user 22.12.2026)
  tipGearScore = true, -- Gear Score of other players in their tooltip (6.20.0-beta2): on (user 20.12.2026 18:35: "an")
  gsNearby = false, -- reads the Gear Score of players around you in the background (6.21.0-beta1): off (user 22.12.2026: "standardmaessig aus")
  gearScore = true, -- Gear Score and average item level in the character window, Gear Planner, Gear Sets and Characters (6.19.0-beta5): on (user 19.12.2026: "Standard ist an")
  gearSetQuick = true, -- Shift + right-click on gear in the bags adds it to the worn set and equips it (6.14.0-beta3): on (user 09.12.2026: "ja mit option, standardmaessig an")
  gearSetSpec = true, -- equipping a gear set picks its spec for the Gear Value (6.11.0-beta21): on (user 07.12.2026: "standardmaessig an")
  bisTip = true, -- the BiS lists in item tooltips (6.7.0-beta24): on (user 01.12.2026: "standardmaessig eingeschaltet")
  bisTipList = "preraid", -- which BiS list the tooltips show (6.7.0-beta27, user 01.12.: "Standard liste Pre-Raid")
  dungeonPos = true, -- your position on the dungeon maps (6.4.0-beta7; on by default, user 28.11.2026 14:51)
  miniDungeonMap = true, -- M in a dungeon opens only the map in a small window (6.4.0-beta10; on by default, user 28.11.2026 14:51)
  dungeonPath = false, -- the way through the dungeon on the dungeon maps (6.6.0-beta5; off by default since beta9, user 30.11.2026 17:07: "wir lassen
  -- die routen erstmal standardmaessig aus")
  ahSource = "auto", -- auction prices from Auctionator or TSM (6.4.0-beta1): "auto" = the fresher one (user 27.11.)
  bagsAH = true, -- full bags helper values by auction price when higher (6.5.0; on by default, user 29.11.2026 22:50)
  ahScan = true, -- "Cheap Upgrade Scan" button in the auction house (6.2.13-beta19): on (user 21.11.)
  runTracker = true, -- dungeon tracker (6.2.14): on (user 23.11.: "ja an")
  gvMode = "overall", -- which % the Gear Value line shows (6.2.13): the whole gear's, as before (user 20.11.)
  spellbookTrainer = true, -- trainer button in the spellbook: on (user 22.10.)
  talentGuide = false, -- preset choice and next talent in the talent window: off (user 29.12.2026)
  classBright = true, -- brighter class colors: on (user 22.10.)
  mapFog = true, -- Remove Fog: on (user 22.10.)
  hideAppearance = false, -- hide "You haven't collected this appearance" in item tooltips: off (user 01.11.)
  questSellCoin = true, -- gold coin on the quest reward with the best sell price: on (user 02.11.)
  infoBarScale = 100, -- info bar size in % (6.2.2, slider; 100 = as before)
  infoBarAlpha = 100, -- info bar opacity in % (whole bar, 6.2.2-beta43, user 09.11.); infoBarColor { r, g, b } = background, nil = default
  infoBarDelay = 3, -- seconds the info bar stays open after the mouse left it, when not pinned (user 09.11.: default 3)
  buffScale = 100, buffIconOnly = false, -- buff reminder size in % and icon only (6.0.3, user 01.11.)
  flightMapNow = true, -- open the flight map at once at a flight master (6.1.5): on (user 05.11.)
  -- skip the talk at service NPCs (6.2.13): every service off at first start (user 20.11.)
  gossipVendor = false, gossipBank = false, gossipTrainer = false, gossipAuction = false,
  gossipStable = false, gossipGuildBank = false, gossipTabard = false, gossipBattle = false,
  flightTimes = true, -- flight times: bar while flying, times on the flight map (6.1.5): on (user 05.11.)
  buffFlash = true, -- buff reminder cards glow (6.1.4, Discord 05.11.): on (user 05.11.)
  buffSnoozeBtn = false, -- "Zz" snooze button on the cards (6.1.4): off (user 05.11.)
  mapZoneLevel = true, -- level range of the zone on the world map: on (user 01.11.)
  mapQuests = true, -- quest icons on the world map: on (user 01.11., first off)
  npcQuestTip = true, -- quests to take / turn in on NPC tooltips (6.2.2): on, off while Questie is loaded (user 08.11.)
  mapQuestsContinent = true, -- quest icons also on the continent map: on (user 04.11.)
  mapQuestsGrey = false, -- also grey (low level) quests on the map (6.2.12-beta15, user 18.11.: "standard: Aus")
  mapQuestNoRoutes = false, -- hide the routes of walking quest givers (6.2.12-beta5; off = routes shown as before)
  mapQuestGivers = true, mapQuestTurnins = true, -- "!" and "?" each on their own: both on (user 07.11.)
  guildGames = false, -- Guild Games (6.2.12-beta4, user 14.11.: "standard aus")
  guildMap = true, -- guild members on the map, sends and shows (MapGuild.lua, 6.2.2): on (user 09.11.)
  questShiftOnly = false, -- quests are accepted / turned in only while Shift is held (6.9.0-beta7; off)
  profCdAlert = true, craftTimeLeft = true, -- on (user 04.12.2026 21:49: "an" for both)
  mapFade = false, mapFadeAlpha = 50, -- 6.9.0-beta7, off (no decision)
  deMats = false, nodeSkillTip = true --[[ user 04.12.2026 22:18: "ja" ]], flightRemind = true, lmFlightCont = true, --[[ both on: user 05.12.2026, release questions of 6.9.0 ]] dockTimer = true --[[ user 05.12.2026: "standardmaessig AN" ]], -- 6.9.0-beta9, off (no decision yet)
  mapFogAlpha = 100, -- how visible the unexplored parts are, 0-100 %; 100 (user 01.11.)
  mapBooks = true, -- Library Books on the world map: on (user 23.10.)
  mapButton = true, -- OneForAll button on the world map: on (user 01.11.)
  -- 6.21.0 (Discord suggestions; user 24.12.2026, release questions: only the wishlist clean-up on)
  lmRecipes = false, recipeAlert = false, wishClean = true, tipPetTeach = false, fishWarn = false, growlWarn = false,
  petAlertLower = false, -- pet ability alert also for missing lower ranks: off (user 17.11.)
  questMarkPos = "right", -- quest marks on nameplates: the switch is off, the mark right of the bar (user 01.11.)
  tipMouseNoCombat = false, tipMouseNoFade = false, -- Tooltip at the mouse: "Not in combat" / "Don't fade" both off (user 03.12.)
  questMarkOwn = false, -- quest marks: only my own objectives in a group (6.8.0-beta18, user 03.12.: "einen schalter"); off = party members' too, as before
  chatHistory = true, -- last sent messages with arrow up / down: on (user 31.10.)
  chatHide = true, chatAutoHide = 0, -- hide chat button: on, "Hide chat after": Never (user 27.10., 6.0.0)
}

local function db()
  if type(OneForAllDB) ~= "table" then return nil end
  OneForAllDB.qol = OneForAllDB.qol or {}
  return OneForAllDB.qol
end

-- 5.3: Social got own switches; keep what older settings did
local function migrate()
  local d = db(); if not d or d.socialMigrated then return end
  d.socialMigrated = true
  if d.inviteMode == "off" then d.inviteMode = nil elseif d.inviteMode then d.inviteOn = true end
  if d.keywordMode == "off" then d.keywordMode = nil elseif d.keywordMode then d.keywordOn = true end
  if d.duelMode == "all" then d.duelMode = nil elseif d.duelMode then d.duelOn = true end
end
QoL.Migrate = migrate

QoL.DEFAULTS = DEFAULTS -- read by the profile import (types)
-- Skyborne map pins (6.4.1, Discord starlynk: "showing for all races" - the settings are shared by all characters, so switching
-- them on with a Skyborne turned them on for every race): Skyborne characters and the other races keep their own setting.
function QoL.IsSkyborne()
  if QoL._sky == nil and UnitRace then
    local _, r = UnitRace("player")
    if r then QoL._sky = r == "Skyborne" end
  end
  return QoL._sky or false
end
function QoL.Get(key)
  if key == "lmSkyborne" and not QoL.IsSkyborne() then key = "lmSkyborneOther" end
  local d = db()
  local v = d and d[key]
  if v == nil then v = DEFAULTS[key] end
  -- Skyborne map pins: on by default for Skyborne characters, off for the other races (user 30.10.)
  if v == nil and key == "lmSkyborne" then v = true end
  if v == nil and key == "lmSkyborneOther" then v = false end
  -- all ammo on the quiver: on by default for hunters, off for the other classes (user 09.11.)
  if v == nil and key == "quiverAmmo" then v = UnitClass and select(2, UnitClass("player")) == "HUNTER" or false end
  return v
end

local listeners = {}
-- In combat (6.2.2, user 08.11.: "fehler weil jemand waehrend des kampfes irgendwas im addon umstellt") a change is
-- saved at once but put into effect after combat: many switches touch Blizzard frames that are locked in combat.
function QoL.Set(key, value)
  local d = db()
  if not d then return end
  d[(key == "lmSkyborne" and not QoL.IsSkyborne()) and "lmSkyborneOther" or key] = value
  -- "Only my class" and "Only my spec" of the BiS tooltip: only one of the two can be on (user 06.12.2026)
  if value and (key == "bisTipClass" or key == "bisTipSpec") then d[key == "bisTipClass" and "bisTipSpec" or "bisTipClass"] = false end
  if QoL._watch then QoL._watch(key, value) end -- (the public API's OnOptionChanged, UI/Plugins.lua; set only while a plugin watches)
  if not listeners[key] then return end
  if InCombatLockdown and InCombatLockdown() then QoL._waiting = QoL._waiting or {}; QoL._waiting[key] = true; return end
  listeners[key](value)
end
function QoL.ApplyWaiting()
  local w, d = QoL._waiting, db()
  QoL._waiting = nil
  if not (w and d) then return end
  for key in pairs(w) do if listeners[key] then listeners[key](QoL.Get(key)) end end
end
local function on(key, fn) listeners[key] = fn end
QoL.On = on
QoL.LOGO_COLORS = { { key = "red", label = N"Red" }, { key = "blue", label = N"Blue" }, { key = "green", label = N"Green" },
  { key = "teal", label = N"Turquoise" }, { key = "violet", label = N"Violet" },
  { key = "bronze", label = N"Bronze" }, { key = "black", label = N"Black" } }
QoL.CHAT_HIDE_OPTIONS = { { key = 0, label = N"Never" }, { key = 10, label = N"10 seconds" }, { key = 20, label = N"20 seconds" },
  { key = 30, label = N"30 seconds" }, { key = 60, label = N"1 minute" } }
QoL.MM_CLOSE_OPTIONS = { { key = 0, label = N"Never" }, { key = 5, label = N"5 seconds" }, { key = 10, label = N"10 seconds" }, { key = 15, label = N"15 seconds" } }
QoL.MM_DIR_OPTIONS = { { key = "auto", label = N"Automatic" }, { key = "top", label = N"Top" }, { key = "bottom", label = N"Bottom" },
  { key = "left", label = N"Left" }, { key = "right", label = N"Right" } }
-- the click that puts a bag item on the junk list (6.2.12-beta3, user 18.11.: some addons use Alt + right-click themselves).
-- Always with a modifier: a plain right-click uses the item. Not Shift + left (link to chat) or Ctrl + left (try on).
QoL.JUNK_KEY_OPTIONS = { { key = "alt-right", label = N"Alt + right-click" }, { key = "ctrl-right", label = N"Ctrl + right-click" },
  { key = "alt-left", label = N"Alt + left-click" }, { key = "ctrl-alt-right", label = N"Ctrl + Alt + right-click" },
  { key = "shift-alt-right", label = N"Shift + Alt + right-click" } }
-- Gear Value in tooltips: which % it shows (6.2.13, user 20.11.: drop-down "item<>item, overall, both"; default "Overall" =
-- as players had it): % of the replaced item, % of the whole gear, or both ("65% (overall 6%)")
-- auction prices (6.4.0-beta1, user 27.11.: "ein Schalter in QOL Auto/TSM/Auctionator"), see SkillUp.lua SU.AHPriceSrc
-- the BiS list the item tooltips show (6.7.0-beta27, user 01.12.: "ein drop down, wo momentan nur die pre-raid liste drin ist. spaeter kommt
-- ja noch mehr"); a key of Data/BisLists.lua's lists
QoL.BIS_TIP_LISTS = { { key = "preraid", label = N"Pre Raid" }, { key = "t1", label = "T1" } } -- T1 since 6.16.0 (user 14.12.2026)
QoL.AH_SOURCE_OPTIONS = { { key = "auto", label = N"Auto (the fresher price)" }, { key = "tsm", label = "TSM" },
  { key = "auctionator", label = "Auctionator" } }
QoL.GV_MODE_OPTIONS = { { key = "overall", label = N"Whole gear" }, { key = "item", label = N"Item against item" },
  { key = "both", label = N"Both" } }
QoL.JUNK_KEYS = { ["alt-right"] = { alt = true, b = "RightButton" }, ["ctrl-right"] = { ctrl = true, b = "RightButton" },
  ["alt-left"] = { alt = true, b = "LeftButton" }, ["ctrl-alt-right"] = { ctrl = true, alt = true, b = "RightButton" },
  ["shift-alt-right"] = { shift = true, alt = true, b = "RightButton" } }
function QoL.JunkKeyText() -- the chosen click in the player's language (tooltips)
  local k = QoL.Get("junkKey")
  for _, o in ipairs(QoL.JUNK_KEY_OPTIONS) do if o.key == k then return L[o.label] end end
  return L["Alt + right-click"]
end

local function msg(text) if FLT.Msg then FLT.Msg(text) end end
local function paused() return IsShiftKeyDown and IsShiftKeyDown() end
-- quests: with "Only while holding Shift" (questShiftOnly, 6.9.0-beta7, Discord appleberries, 5 votes) it is the other way round
function QoL.QuestPaused() -- (a field: this file is at the 200 locals limit)
  local shift = IsShiftKeyDown and IsShiftKeyDown() and true or false
  if QoL.Get("questShiftOnly") then return not shift end
  return shift
end
local COIN = {
  g = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t",
  s = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t",
  c = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t",
}
-- 13940 -> "1g 39s 40c" with coin icons (zero parts are left out)
local function money(c)
  c = math.floor(tonumber(c) or 0)
  local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. COIN.g end
  if s > 0 then parts[#parts + 1] = s .. COIN.s end
  if cu > 0 or #parts == 0 then parts[#parts + 1] = cu .. COIN.c end
  return table.concat(parts, " ")
end
QoL.Money = money
local function inCombat() return InCombatLockdown and InCombatLockdown() end

-- ---------------------------------------------------------------------------
-- Friends / guild checks (name may include a realm)
-- ---------------------------------------------------------------------------
local function short(n) return n and (tostring(n):match("^([^%-]+)") or n) or nil end

local function isFriend(name, guid)
  if guid and C_FriendList and C_FriendList.IsFriend then
    local ok, r = pcall(C_FriendList.IsFriend, guid); if ok and r then return true end
  end
  if guid and C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID then
    local ok, r = pcall(C_BattleNet.GetGameAccountInfoByGUID, guid); if ok and r then return true end
  end
  local s = short(name)
  if s and C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
    for i = 1, C_FriendList.GetNumFriends() or 0 do
      local info = C_FriendList.GetFriendInfoByIndex(i)
      if info and short(info.name) == s then return true end
    end
  end
  return false
end

local function isGuild(name, guid)
  if not (IsInGuild and IsInGuild()) then return false end
  if guid and IsGuildMember then
    local ok, r = pcall(IsGuildMember, guid); if ok and r then return true end
  end
  local s = short(name)
  if s and GetNumGuildMembers and GetGuildRosterInfo then
    for i = 1, GetNumGuildMembers() or 0 do
      if short(GetGuildRosterInfo(i)) == s then return true end
    end
  end
  return false
end

-- mode: off/none, friends, guild, friendsguild, all
local function allowed(mode, name, guid)
  if mode == "all" then return true end
  if mode == "friends" then return isFriend(name, guid) end
  if mode == "guild" then return isGuild(name, guid) end
  if mode == "friendsguild" then return isFriend(name, guid) or isGuild(name, guid) end
  return false
end
QoL.WHO_OPTIONS = {
  { key = "friends", label = N"Friends" }, { key = "guild", label = N"Guild" },
  { key = "friendsguild", label = N"Friends & guild" }, { key = "all", label = N"Everyone" },
}

-- ---------------------------------------------------------------------------
-- Bags
-- ---------------------------------------------------------------------------
local NUM_BAGS = tonumber(NUM_BAG_SLOTS) or 4
local function numSlots(bag)
  local f = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  return f and f(bag) or 0
end
local function itemInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if i then return i.hyperlink, i.stackCount or 1, i.quality, i.hasNoValue, i.isLocked, i.iconFileID end
    return nil
  end
  if GetContainerItemInfo then
    local icon, count, locked, quality, _, _, link, _, noValue = GetContainerItemInfo(bag, slot)
    return link, count or 1, quality, noValue, locked, icon
  end
end
-- vendor price of an item (C_Item first; GetItemInfo can be missing or wrapped)
local function sellPrice(item)
  if C_Item and C_Item.GetItemInfo then
    local ok, p = pcall(function() return select(11, C_Item.GetItemInfo(item)) end)
    if ok and tonumber(p) then return p end
  end
  if GetItemInfo then
    local ok, p = pcall(function() return select(11, GetItemInfo(item)) end)
    if ok and tonumber(p) then return p end
  end
  return 0
end
local function useItem(bag, slot)
  local f = (C_Container and C_Container.UseContainerItem) or UseContainerItem
  if f then pcall(f, bag, slot) end
end

-- used by the other parts
P.db, P.migrate, P.on, P.msg, P.paused, P.money = db, migrate, on, msg, paused, money
P.inCombat, P.short, P.allowed, P.NUM_BAGS, P.numSlots, P.itemInfo = inCombat, short, allowed, NUM_BAGS, numSlots, itemInfo
P.sellPrice, P.useItem = sellPrice, useItem

-- 6.23.0: the parts are new files; the game only finds those after a restart. Updated while it runs and then only /reload: say so.
if C_Timer and C_Timer.After then
  C_Timer.After(5, function()
    if not QoL._ev then msg(L["OneForAll was updated with new files. Please close the game and start it again - a /reload is not enough."]) end
  end)
end
