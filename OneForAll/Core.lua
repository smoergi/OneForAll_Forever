-- Item API: newer clients only have these under C_Item.
local GetItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
local ADDON, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

local function msg(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cff66ccff" .. tostring(FLT.DISPLAY_NAME or "OneForAll") .. ":|r " .. tostring(text))
end
FLT.Msg = msg

-- The English profession key (our data and saved data use it) for a profession name in the client's language (6.2.0:
-- "Schneiderei" -> "Tailoring"; the trainer and the old skill list give the name only). From the profession spells,
-- whose names the client knows in its language.
local PROF_SPELLS = { Alchemy = 2259, Blacksmithing = 2018, Enchanting = 7411, Engineering = 4036, Leatherworking = 2108,
  Tailoring = 3908, Cooking = 2550, ["First Aid"] = 3273, Mining = 2575, Herbalism = 2366, Skinning = 8613, Fishing = 7620 }
FLT.PROF_SPELLS = PROF_SPELLS
local profByName
function FLT.ProfKey(name)
  if type(name) ~= "string" then return nil end
  if PROF_SPELLS[name] then return name end
  if not profByName then
    local t, all = {}, true
    for key, id in pairs(PROF_SPELLS) do
      local n
      pcall(function() n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) end)
      if type(n) == "string" then t[n] = key else all = false end
    end
    -- 6.11.0-beta35 (Discord pintoresco 05.12.2026: "Herbalism (Botany) not detected in Spanish client"): Herbalism's spell 2366 is
    -- "Herb Gathering", not the profession's name - in other languages the skill line is called differently ("Botánica" /
    -- "Herboristería", "Kräuterkunde" ...). Its names by hand, plus the client's own name of the skill line where it tells it.
    for _, n in ipairs({ "Kräuterkunde", "Herboristerie", "Herboristería", "Botánica", "Herborismo", "Herbalismo", "Erbalismo", "Травничество", "약초채집", "草药学", "草藥學" }) do
      t[n] = t[n] or "Herbalism"
    end
    pcall(function()
      local n = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and C_TradeSkillUI.GetTradeSkillDisplayName(182)
      if type(n) == "string" and n ~= "" then t[n] = t[n] or "Herbalism" end
    end)
    if not all then return t[name] end -- spell data not ready yet: try again next time
    profByName = t
  end
  return profByName[name]
end
-- true once the client knows every profession spell's name (ProfKey can map all of them; early after login it can't)
function FLT.ProfKeyReady() if not profByName then FLT.ProfKey("") end; return profByName ~= nil end

-- Safe calls for event handlers: an error is caught instead of popping up again and
-- again (e.g. in combat, when the Forever client hands out "secret" values). The
-- last errors are kept in OneForAllDB.errors; /ofa errors prints them so
-- players can copy them into a bug report.
local errorSaid = false
local function keepError(tag, err)
  local db = type(OneForAllDB) == "table" and OneForAllDB
  if db then
    db.errors = db.errors or {}
    local ver = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
    local line = string.format("%s | %s | %s | %s | %s", date and date("%Y-%m-%d %H:%M") or "", tostring(ver), GetLocale and GetLocale() or "?", tostring(tag), tostring(err))
    if db.errors[1] ~= line then table.insert(db.errors, 1, line) end
    while #db.errors > 20 do table.remove(db.errors) end
  end
end
local function logError(tag, err)
  keepError(tag, err)
  if not errorSaid then
    errorSaid = true
    msg(L["An error was caught and the feature skipped. Type /ofa errors to see it (for a bug report)."])
  end
end
function FLT.SafeCall(tag, fn, ...)
  -- (6.11.0-beta3: "attempt to call a nil value" alone said nothing - when no function is handed over, the log names the caller)
  if type(fn) ~= "function" then
    logError(tag, "SafeCall got a " .. type(fn) .. (debugstack and (" @ " .. tostring(debugstack(2, 1, 0)):gsub("%s+", " "):sub(1, 200)) or ""))
    return false
  end
  local ok, err = pcall(fn, ...)
  if not ok then logError(tag, err) end
  return ok
end
-- true when any of the values is a "secret" (newer clients hide some values in combat)
function FLT.IsSecret(...)
  if not issecretvalue then return false end
  for i = 1, select("#", ...) do if issecretvalue((select(i, ...))) then return true end end
  return false
end
-- a text the game handed us, only when we may read it: a plain string, else nil (6.2.18-beta2, user 26.11.2026: check every place
-- that reads names, tooltip text, chat lines, GUIDs - "secret" values cannot be searched, compared or cut and raise errors)
function FLT.Str(v)
  if type(v) ~= "string" or (issecretvalue and issecretvalue(v)) then return nil end
  return v
end

-- [charkey] (tools/tests/charkey.lua loads this block)
-- Account-wide data per character (gold of the info bar, recipes and stock of the alts). 6.2.5 (user 11.11.2026): on WoW
-- Forever characters share a first name (surnames: "Smörgi Rogue", "Smörgi Hunt"; UnitName gives "Smörgi" only), so the
-- old key "Name-Realm" made all of them one character -> the key is the GUID, name / realm / class are stored in the
-- entry. Old entries ("Name-Realm", info bar "Realm|Name") are still read; a character drops its old one when it saves.
local function oldKey()
  local n = UnitName and UnitName("player")
  return n and (n .. "-" .. (GetRealmName and GetRealmName() or "")) or nil
end
function FLT.CharKey() return (UnitGUID and UnitGUID("player")) or oldKey() end
function FLT.IsMyChar(key) return key == FLT.CharKey() or key == oldKey() end
-- a character of the same world as the one we play (6.8.0-beta17, Discord zuklar 02.12.: Silk Cloth of his PvP character counted
-- for his normal one): same realm name and - the realms of both rule sets carry the same name (6.2.18) - the same server number
-- in the GUID ("Player-<server>-<id>"); old name keys only by the realm name
function FLT.SameWorld(key, realm)
  if realm ~= (GetRealmName and GetRealmName() or "") then return false end
  local s = tostring(FLT.CharKey() or ""):match("^Player%-(%d+)%-")
  local ks = tostring(key):match("^Player%-(%d+)%-")
  return not (s and ks and s ~= ks)
end
-- this character's full name with surname ("Smörgi Bank"), learned from the guild roster or our own status echo; set = store it.
-- Kept per GUID (6.9.0-beta5, Discord silverwf 04.12. "all my alts has wrong names ... from already deleted characters"): characters
-- that share a first name share OneForAllCharDB (the game names the per-character file by the first name), so one name for the file
-- gave every "Licher" the surname of whoever learned his last. The old field fullName is no longer read.
-- 6.15.0-beta1 (user 11.12.2026: "Manche haben sich schon beschwert dass nur der Vorname dran steht ... immer vor und Nachname
-- dauerhaft zu ermitteln. Auch ohne Gilde"): on WoW Forever UnitName / UnitFullName give the SURNAME as their second value (there
-- are no realms there), so every character knows its full name itself - asked here, stored for the alts' lists
function FLT.FullName(set)
  local c = OneForAllCharDB
  if type(c) ~= "table" then return nil end
  local g = (UnitGUID and UnitGUID("player")) or "?"
  if set == nil and UnitName then
    local first, sur = UnitName("player")
    if type(first) == "string" and first ~= "" and type(sur) == "string" and sur ~= "" then
      local own = first .. " " .. sur
      if not (type(c.fullNames) == "table" and c.fullNames[g] == own) then set = own end
    end
  end
  if set ~= nil then
    if type(c.fullNames) ~= "table" then c.fullNames = {} end
    c.fullNames[g] = set or nil; c.fullName = nil
  end
  return type(c.fullNames) == "table" and c.fullNames[g] or nil
end
-- the same surname on two characters of a realm can only be the old mix-up: taken off both (each learns his own again when played)
function FLT.DropDoubleNames(tbl)
  if type(tbl) ~= "table" then return end
  local seen = {}
  for k, d in pairs(tbl) do
    if type(d) == "table" and type(d.full) == "string" then
      local id = d.full .. "|" .. tostring(d.realm) .. "|" .. tostring(tostring(k):match("^Player%-(%d+)%-"))
      if seen[id] then seen[id].full = nil; d.full = nil else seen[id] = d end
    end
  end
end
-- name, realm, class token of an entry
function FLT.CharOf(key, d)
  local t = type(d) == "table"
  if t and d.name then return d.name, d.realm, d.class or d[2] end
  local r, n = tostring(key):match("^(.-)|(.*)$")
  if not r then n, r = tostring(key):match("^(.-)%-(.*)$") end
  return n or key, r, t and (d.class or d[2]) or nil
end
-- save this character's entry d in tbl (stamps name, realm, class; removes its old key)
function FLT.CharSave(tbl, d, legacy)
  local key = FLT.CharKey(); if not key then return end
  local _, cls = UnitClass("player")
  d.name, d.realm, d.class = UnitName("player"), GetRealmName and GetRealmName() or "", cls
  d.full = FLT.FullName() -- with surname; nil until it is known for THIS character (clears a wrong one, beta5)
  tbl[key] = d
  local old = legacy or oldKey()
  if old and old ~= key then tbl[old] = nil end
end
-- the name to show; with the class when another of my characters (or this one) has the same name
-- 6.15.0-beta2 (user 11.12.2026: "da wird nur vorname angezeigt, bitte alle stellen durchschauen"): the name shown for a character -
-- first and surname when known (its own entry, else its info bar entry - every list keeps the same GUID key), else the first name
local function plainFull(f)
  if type(f) ~= "string" then return nil end
  f = f:gsub("%-.*$", "")
  return f:find(" ", 1, true) and f or nil
end
function FLT.ShowName(key, d)
  local full = plainFull(type(d) == "table" and d.full)
  if not full and key ~= nil and type(OneForAllDB) == "table" and type(OneForAllDB.infoGold) == "table" then
    local g = OneForAllDB.infoGold[key]
    full = plainFull(type(g) == "table" and g.full)
  end
  if full then return full end
  return (FLT.CharOf(key, d))
end
-- this character's name to show: first and surname (from the game, FLT.FullName)
function FLT.MyName()
  return plainFull(FLT.FullName and FLT.FullName()) or (UnitName and (UnitName("player"))) or ""
end
function FLT.CharLabel(tbl, key, d)
  local name, _, cls = FLT.CharOf(key, d)
  -- 6.15.0-beta1: first and surname whenever the character's full name is known (before: only when two shared a first name)
  local full = FLT.ShowName(key, d)
  if full and full ~= name and full:find(" ", 1, true) then return full end
  local dup = name == (UnitName and UnitName("player"))
  if not dup then
    for k, o in pairs(tbl) do if k ~= key and FLT.CharOf(k, o) == name then dup = true; break end end
  end
  local cn = dup and cls and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]
  return cn and (name .. " (" .. cn .. ")") or name
end
-- [/charkey]

local function numSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
  if GetContainerNumSlots then return GetContainerNumSlots(bag) or 0 end
  return 0
end

local function itemID(bag, slot)
  if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
  if GetContainerItemID then return GetContainerItemID(bag, slot) end
  local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
  if link then return tonumber(link:match("item:(%d+)")) end
end

function FLT:IsQuestDone(qid)
  if not qid then return false end
  if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then return C_QuestLog.IsQuestFlaggedCompleted(qid) and true or false end
  if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(qid) and true or false end
  return false
end

function FLT:FindBookByQuestID(qid)
  qid = tonumber(qid)
  if not qid then return nil end
  for _, book in ipairs(self.BOOKS) do
    if book.questId == qid then return book end
  end
end

function FLT:RecordObservedTurnIn(qid)
  local book = self:FindBookByQuestID(qid)
  if not book then return end
  OneForAllCharDB.confirmedDone[book.itemId] = true
  msg(string.format(L["Confirmed turn-in: %s (quest %d)."], FLT.ItemName and FLT.ItemName(book.itemId, book.name) or book.name, book.questId))
end

function FLT:ScanBags()
  -- reuse the table: bag updates come often
  self.bagItems = self.bagItems or {}
  for k in pairs(self.bagItems) do self.bagItems[k] = nil end
  for bag = 0, 4 do
    for slot = 1, numSlots(bag) do
      local id = itemID(bag, slot)
      if id then self.bagItems[id] = true end
    end
  end
end

-- 6.15.0-beta5: is an item worn / how many does the player have. The Forever client has no global IsEquippedItem / GetItemCount
-- (only C_Item's), so ask the gear slots themselves and C_Item first
function FLT.IsWorn(id)
  id = tonumber(id); if not id then return false end
  if GetInventoryItemID then
    for s = 0, 19 do local ok, w = pcall(GetInventoryItemID, "player", s); if ok and w == id then return true end end
  end
  local f = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
  if f then local ok, on = pcall(f, id); if ok and on then return true end end
  return false
end
function FLT.ItemCount(id, bank)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not (f and id) then return 0 end
  local ok, n = pcall(f, id, bank and true or false)
  return ok and tonumber(n) or 0
end

function FLT:ScanBank()
  self.bankItems = self.bankItems or {}
  wipe(self.bankItems)
  local bags = {-1, 5, 6, 7, 8, 9, 10, 11}
  for _, bag in ipairs(bags) do
    for slot = 1, numSlots(bag) do
      local id = itemID(bag, slot)
      if id then self.bankItems[id] = true end
    end
  end
  OneForAllCharDB.bankItems = self.bankItems
  OneForAllCharDB.bankScanned = time()
end

-- Deliberately conservative completion logic:
-- "done" is only used after this addon actually observed QUEST_TURNED_IN.
-- The server quest-completion flag is still shown, but as "questflag" because
-- some Forever beta characters appear to report unexpected completion flags.
function FLT:GetBookState(book)
  if OneForAllCharDB.confirmedDone[book.itemId] then return "done" end
  if OneForAllCharDB.manualDone[book.itemId] then return "manual" end
  if self.bagItems and self.bagItems[book.itemId] then return "bag" end
  if self.bankItems and self.bankItems[book.itemId] then return "bank" end
  if self:IsQuestDone(book.questId) then return "questflag" end
  return "missing"
end

function FLT:GetCounts()
  local done, owned = 0, 0
  for _, b in ipairs(self.BOOKS) do
    local s = self:GetBookState(b)
    -- "manual" = marked as turned in by hand (6.2.6, user 12.11.: turned in before OneForAll was installed - it counts)
    if s == "done" or s == "manual" then
      done = done + 1
      owned = owned + 1
    elseif s == "bag" or s == "bank" then
      owned = owned + 1
    end
  end
  return done, owned
end

function FLT:GetItemStorageState(id)
  if not id then return "unknown" end
  if self.bagItems and self.bagItems[id] then return "bag" end
  if self.bankItems and self.bankItems[id] then return "bank" end
  return "missing"
end


function FLT:GetRecipeFullName(recipe)
  if not recipe then return nil end
  return ((self.RECIPE_PREFIX or {})[recipe.profession] or "") .. (recipe.name or "")
end

function FLT:RequestRecipeItemData(id)
  id = tonumber(id)
  if not id then return end
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  elseif GetItemInfo then
    -- On older clients, querying by ID itself starts the server cache request.
    pcall(GetItemInfo, id)
  end
end

function FLT:GetRecipeItemLink(recipe)
  local id = self:GetRecipeItemID(recipe)
  if not id then return nil end
  self:RequestRecipeItemData(id)
  local _, link = GetItemInfo(id)
  return link or ("item:" .. tostring(id))
end

function FLT:Refresh()
  self:ScanBags()
  if self.UIRefresh then self:UIRefresh() end
  if self.MapLandmarks and self.MapLandmarks.BooksChanged then self.MapLandmarks.BooksChanged() end
end

function FLT:PrintDebug()
  msg("Debug: books where the server says the quest is completed but this addon did not observe the turn-in:")
  local n = 0
  for _, book in ipairs(self.BOOKS) do
    if self:IsQuestDone(book.questId) and not OneForAllCharDB.confirmedDone[book.itemId] then
      n = n + 1
      msg(string.format("%s | quest=%d | item=%d | state=%s", book.name, book.questId, book.itemId, self:GetBookState(book)))
    end
  end
  if n == 0 then msg("No unverified quest-completion flags found.") end
end

-- 5.6.2: own SavedVariables names. Up to 5.6.1 they were ForeverCompanionDB / ForeverCompanionCharDB
-- (from the old addon name), the same names as the addon "Forever Companion: Discovery Journal": both
-- addons then shared one table and our data replaced the journal's at every login or /reload.
-- This chunk runs before our SavedVariables are loaded, so whatever is in the old globals now belongs
-- to another addon. At ADDON_LOADED we take our old data over once and hand those globals back.
-- (The old names stay in the .toc for the 5.6 versions so old data can be moved; remove them in 5.7.)
local OLD_DB, OLD_CHAR = "ForeverCompanionDB", "ForeverCompanionCharDB"
local foreignDB, foreignChar = _G[OLD_DB], _G[OLD_CHAR]
local function moveOldSavedVariables()
  local old, oldChar = _G[OLD_DB], _G[OLD_CHAR]
  if OneForAllDB == nil and type(old) == "table" and old ~= foreignDB then OneForAllDB = old end
  if OneForAllCharDB == nil and type(oldChar) == "table" and oldChar ~= foreignChar then OneForAllCharDB = oldChar end
  _G[OLD_DB], _G[OLD_CHAR] = foreignDB, foreignChar
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
f:RegisterEvent("QUEST_TURNED_IN")
f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    moveOldSavedVariables()
    -- Migrate settings/progress from the old Forever Library Tracker name.
    if not OneForAllDB and ForeverLibraryTrackerDB then OneForAllDB = ForeverLibraryTrackerDB end
    OneForAllDB = OneForAllDB or {}

    -- Book progress and bank contents are per character (SavedVariablesPerCharacter).
    -- Before 4.3 they were stored account-wide: the first character that logs
    -- in with 4.3 takes over the old turn-ins/manual marks. The old bank scan is
    -- dropped because it may belong to another character; it is rebuilt on the
    -- next bank visit.
    -- a character that never had data of ours (a new one): marked, so it does not inherit old account-wide lists (6.12.0, the
    -- buff reminder gave every new character the list of the user's priest - QoL.lua charList)
    local newChar = OneForAllCharDB == nil
    OneForAllCharDB = OneForAllCharDB or {}
    local char = OneForAllCharDB
    if newChar then char.fresh = true end
    if not char.initialized then
      if OneForAllDB.confirmedDone or OneForAllDB.manualDone then
        char.confirmedDone = OneForAllDB.confirmedDone
        char.manualDone = OneForAllDB.manualDone
      end
      char.initialized = true
    end
    OneForAllDB.confirmedDone = nil
    OneForAllDB.manualDone = nil
    OneForAllDB.bankItems = nil
    OneForAllDB.bankScanned = nil
    char.manualDone = char.manualDone or {}
    char.confirmedDone = char.confirmedDone or {}
    char.bankItems = char.bankItems or {}
    OneForAllDB.recipeItemIDs = nil -- obsolete merchant cache (pre-4.1.2)
    OneForAllDB.talentPlans = OneForAllDB.talentPlans or {}
    FLT.bankItems = char.bankItems
    -- 6.0.1: the character's profile (UI/Profiles.lua) into the live settings, before the first-start defaults
    if FLT.Profiles then FLT.Profiles.Load() end
    -- 5.6.2: first start (no Quality of Life settings yet): these options start switched on
    -- (chosen by the user 16.10.); existing installs keep what they have
    if OneForAllDB.qol == nil then
      OneForAllDB.qol = {
        quickLoot = true, bagsFull = true,
        lootFeed = true, lootFeedMoney = true, lootFeedQuality = 0,
        questSparkles = true,
        bossDrops = true, recipeTip = true, unitTarget = true,
        classColors = true, thanksBuff = true,
        bagSlots = true, questXP = true, durability = true, copyChat = true, mmCollect = true,
        cameraZoom = true, moveWindows = true, -- 5.7.0 (user 22.10.)
      }
    end
    if OneForAllDB.nearbyAlertsEnabled == nil then OneForAllDB.nearbyAlertsEnabled = true end
    -- 5.7.3: one skin only (Gold Modern, user 27.10.); old skin choices are not read any more - clear them
    OneForAllDB.skin, OneForAllDB.frameStyle, OneForAllDB.skinDefault561 = nil, nil, nil
  elseif event == "PLAYER_LOGIN" then
    if type(OneForAllDB) == "table" then -- (6.9.0-beta5: surnames mixed up between characters with the same first name)
      for _, k in ipairs({ "chars", "craftInv", "altRecipes", "infoGold" }) do FLT.DropDoubleNames(OneForAllDB[k]) end
    end
    FLT:Refresh()
    if FLT.CreateMinimapButton then FLT:CreateMinimapButton() end
    if FLT.StartNearbyMonitor then FLT:StartNearbyMonitor() end
  elseif event == "BAG_UPDATE_DELAYED" then
    -- (6.12.0-beta12: with the bank open its content is read again - a book put into the bank counted as missing until the next visit;
    -- never while it is closed, the game gives no bank content then and the saved list would be emptied)
    if FLT._bankOpen then FLT:ScanBank() end
    FLT:Refresh()
  elseif event == "PLAYERBANKSLOTS_CHANGED" then
    -- comes once per changed slot: one scan a moment later
    if FLT._bankOpen and not FLT._bankScanQueued and C_Timer and C_Timer.After then
      FLT._bankScanQueued = true
      C_Timer.After(0.3, function() FLT._bankScanQueued = nil; if FLT._bankOpen then FLT:ScanBank(); FLT:Refresh() end end)
    end
  elseif event == "QUEST_TURNED_IN" then
    FLT:RecordObservedTurnIn(arg1)
    FLT:Refresh()
  elseif event == "BANKFRAME_OPENED" then
    FLT._bankOpen = true
    FLT:ScanBank(); FLT:Refresh()
  elseif event == "BANKFRAME_CLOSED" then
    FLT._bankOpen = nil
    FLT:Refresh()
  end
end)

SLASH_ONEFORALL1 = "/oneforall"
SLASH_ONEFORALL2 = "/ofa"
SLASH_ONEFORALL3 = "/forever"
SLASH_ONEFORALL4 = "/flt"
SLASH_ONEFORALL5 = "/librarybooks"
SlashCmdList.ONEFORALL = function(cmd)
  cmd = (cmd or ""):lower():match("^%s*(.-)%s*$")
  if cmd == "reset" then
    OneForAllCharDB.manualDone = {}
    msg(L["Manual marks reset. Observed turn-ins are kept."])
    FLT:Refresh()
  elseif cmd == "craft" then
    if FLT.CraftList then FLT.CraftList.Toggle() end
  elseif cmd == "tracker" then
    if FLT.RunTracker then FLT.RunTracker.Toggle() end
  elseif cmd == "tracker test" then
    if FLT.RunTracker then FLT.RunTracker.Test() end
  elseif cmd == "tracker roll" then
    if FLT.RunTracker then FLT.RunTracker.TestRoll() end
  elseif cmd == "where" then
    -- Prints the current map and coordinates, to correct map pins in the data.
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
    local info = mapID and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    if pos then
      local x, y = pos:GetXY()
      msg(string.format("%s (mapID %d): %.1f, %.1f", info and info.name or "?", mapID, x * 100, y * 100))
    else
      msg(L["No map position available here (e.g. inside an instance)."])
    end
  elseif cmd == "scale" or cmd:match("^scale%s") then
    local value = cmd:match("^scale%s+([%d%.]+)")
    if FLT.SetWindowScale then
      local applied = FLT:SetWindowScale(value)
      msg(string.format(L["Window size set to %d%%."], math.floor(applied * 100 + 0.5)) .. (value and "" or (" " .. L["Position reset to the screen center."])))
    end
  elseif cmd == "tabs reset" then
    if FLT.UI and FLT.UI.ResetTabs then FLT.UI.ResetTabs() end
    msg(L["Tab selection reset to the defaults for this character."])
  elseif cmd == "share test" then
    if FLT.QuestShareTest then FLT:QuestShareTest() end
  elseif cmd == "questmarks test" then
    if FLT.QuestMarks then FLT.QuestMarks.Test() end
  elseif cmd == "chathistory" then
    if FLT.QoL and FLT.QoL.ChatHistoryInfo then FLT.QoL.ChatHistoryInfo() end
  elseif cmd == "share" then
    if FLT.OpenQuestShare then FLT:OpenQuestShare() end
  elseif cmd == "share on" or cmd == "share off" then
    if FLT.SetQuestShareOption then FLT:SetQuestShareOption("popup", cmd == "share on") end
    msg(cmd == "share on" and L["Quest share popup enabled."] or L["Quest share popup disabled. /ofa share still opens it manually."])
  elseif cmd == "share emote on" or cmd == "share emote off" then
    if FLT.SetQuestShareOption then FLT:SetQuestShareOption("emote", cmd == "share emote on") end
    msg(cmd == "share emote on" and L["Share emote enabled."] or L["Share emote disabled."])
  elseif cmd == "mem" then
    -- memory check: the number includes garbage that Lua has not freed yet
    local get = (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage
    if UpdateAddOnMemoryUsage then UpdateAddOnMemoryUsage() end
    local kb = get and get("OneForAll")
    if kb then msg(string.format(L["Memory: %.1f MB (includes garbage the game has not cleaned up yet)."], kb / 1024)) end
  elseif cmd == "cpu" or cmd == "cpu reset" then
    -- which of our files use the CPU (6.2.17-beta54; only with /console scriptProfile 1 and a /reload, see Profiler.lua)
    if not (FLT.Profiler and FLT.Profiler.on) then msg(L["CPU check: type /console scriptProfile 1, then /reload, play a few minutes and type /ofa cpu again. Turn it off afterwards with /console scriptProfile 0 and /reload."])
    elseif cmd == "cpu reset" then FLT.Profiler.Reset() else FLT.Profiler.Report() end
  elseif cmd == "gv" or cmd:match("^gv%s") then
    if FLT.GearValue then FLT.GearValue.Debug(cmd:match("(item:[%-%d:]+)")) end
  elseif cmd == "trainer" then
    if FLT.PrintTrainerDebug then FLT.PrintTrainerDebug() end
  elseif cmd == "gs" then
    if FLT.GearScore and FLT.GearScore.Debug then FLT.GearScore.Debug() end
  elseif cmd == "buttons" then
    if FLT.PrintMinimapCollector then FLT.PrintMinimapCollector() end
  elseif cmd == "errors" then
    local list = type(OneForAllDB) == "table" and OneForAllDB.errors
    if not list or #list == 0 then msg(L["No errors caught."]) else
      msg(string.format(L["%d caught error(s), newest first (date | version | client language | where | error):"], #list))
      for i = 1, math.min(10, #list) do msg("  " .. list[i]) end
    end
  elseif cmd == "errors clear" then
    if type(OneForAllDB) == "table" then OneForAllDB.errors = nil end
    msg(L["Caught errors cleared."])
  elseif cmd == "bug" then
    if FLT.UI and FLT.UI.ShowBugReport then FLT.UI.ShowBugReport() end
  elseif cmd == "set" or cmd:match("^set%s") then
    -- /ofa set <name> (6.11.0-beta50, user 07.12.2026: "viele spieler legen sich makros an zum gear tauschen ... z.B /ofa set feral"):
    -- puts one of the own gear sets on, by its name (any case; the start of the name is enough when only one set fits)
    local GV = FLT.GearValue
    local sets, want = GV and GV.Sets and GV.Sets() or {}, cmd:match("^set%s+(.+)$")
    local hit, n, names = nil, 0, {}
    for _, set in ipairs(sets) do
      local name = tostring(set.name or ""):lower()
      names[#names + 1] = set.name
      if want and name == want then hit, n = set, 1; break end
      if want and name:sub(1, #want) == want then hit, n = set, n + 1 end
    end
    if #names == 0 then msg(L["You have no gear sets yet. Make them in Armory > Gear Sets."])
    elseif n ~= 1 then
      if want then msg(string.format(L["No gear set (or more than one) for \"%s\"."], want)) end
      msg(string.format(L["Your gear sets: %s. Put one on with /ofa set <name>."], table.concat(names, ", ")))
    else
      local missing, stuck = GV.EquipSet(hit)
      if stuck == "combat" then msg(L["You cannot change gear sets in combat."])
      else
        if missing and missing > 0 then msg(string.format(L["%d item(s) of the set are not in your bags."], missing)) end
        if type(stuck) == "number" and stuck > 0 then msg(string.format(L["%d item(s) could not be taken off: your bags are full."], stuck)) end
      end
    end
  elseif cmd == "play" then
    if FLT.GuildGames then FLT.GuildGames.Toggle() end
  elseif cmd == "play invite" then
    if FLT.GuildGames then FLT.GuildGames.TestInvite() end
  elseif cmd == "play debug" then
    if FLT.GuildGames and FLT.GuildGames.ToggleDebug then FLT.GuildGames.ToggleDebug() end
  elseif cmd == "play bots" then
    if FLT.GuildGames then FLT.GuildGames.ToggleBots(); FLT.GuildGames.Open() end
  elseif cmd == "rolltest" then
    if FLT.GearMarks then FLT.GearMarks.RollTest() end
  elseif cmd == "questtest" then
    if FLT.GearMarks then FLT.GearMarks.QuestTest() end
  elseif cmd == "cheapest" then
    if FLT.QoL and FLT.QoL.PrintCheapest then FLT.QoL.PrintCheapest() end
  elseif cmd == "thanks" then
    if FLT.QoL and FLT.QoL.PrintThanksLog then FLT.QoL.PrintThanksLog() end
  elseif cmd == "petscan" then
    if FLT.ScanPetAbilities then FLT.ScanPetAbilities() end
    local t = type(OneForAllCharDB) == "table" and OneForAllCharDB.petAbilities or {}
    local parts = {}
    for name, v in pairs(t) do -- each rank on its own since 6.2.11 (an old number = the highest rank)
      local rs = {}
      if type(v) == "table" then for r in pairs(v) do rs[#rs + 1] = r end; table.sort(rs) else rs[1] = v end
      parts[#parts + 1] = name .. " " .. table.concat(rs, "/")
    end
    table.sort(parts)
    msg(#parts > 0 and string.format(L["Known pet abilities: %s"], table.concat(parts, ", ")) or L["Open Beast Training once so OneForAll knows your ranks"])
  elseif cmd == "news" then
    if FLT.ShowNews then FLT.ShowNews() end
  elseif cmd == "setup" then
    if FLT.ShowWelcome then FLT.ShowWelcome() end
  elseif cmd == "channel" then
    local st = FLT.RecipeShareStatus and FLT.RecipeShareStatus()
    if not st then return end
    if FLT.RecipeChannelOff then msg(L["OneForAll no longer uses a chat channel: the game blocks channels with many players. Recipes are shared in your guild."]) return end
    if not st.enabled then msg(L["Recipe sharing with other OneForAll users is off (Settings)."]) return end
    msg(string.format("Recipe channel: %s. Other users online: %d, known recipe holders: %d. Own status sent: %s (every %d min).%s",
      st.channel and ("joined as channel " .. st.channel) or ("not joined (" .. st.tries .. " tries)"),
      st.online, st.known, st.lastStatus and (st.lastStatus .. " s ago") or "not yet", math.floor((st.every or 600) / 60),
      st.queued > 0 and (" Waiting to send: " .. st.queued .. ".") or ""))
    if st.recv then
      msg(string.format("Received: %d messages (this minute %d, peak %d per minute), dropped %d. Searches %d, players found %d, answers sent %d.",
        st.recv, st.recvMin, st.recvPeak, st.dropped, st.searches, st.hits, st.answers))
      if st.lastErr then msg("Last message the game refused: result " .. st.lastErr .. " (7 = channel refused, 3/8 = throttled).") end
      if st.refused then msg("The game refuses the channel for this character right now (low level?).") end
    end
  elseif cmd == "dpos" then -- position on the dungeon map (6.4.0-beta7, test): what the locator sees
    local DL = FLT.DungeonLocator
    if DL and DL.Status then for _, line in ipairs(DL.Status()) do print("|cff33ccffOneForAll|r " .. line) end end
  elseif cmd == "dpos probe" then -- 6.17.0-beta12 (test): what the client still tells inside the instance
    local DL = FLT.DungeonLocator
    if DL and DL.Probe then
      local lines = DL.Probe()
      for _, line in ipairs(lines) do print("|cff33ccffOneForAll|r " .. line) end
      if OneForAllDB then OneForAllDB.dposProbe = lines end
    end
  elseif cmd == "dpos log" then -- 6.17.0-beta3 (test): record the raw marker readings into OneForAllDB.dposLog, again to stop
    local DL = FLT.DungeonLocator
    if DL and DL.Log then
      local on = DL.Log(not DL.logging)
      print("|cff33ccffOneForAll|r dungeon position log " .. (on and "ON - stand still, then turn the camera slowly; /ofa dpos log again to stop, then /reload"
        or ("OFF - " .. #((OneForAllDB and OneForAllDB.dposLog) or {}) .. " lines; /reload saves them")))
    end
  elseif cmd == "dpos calib" then -- 6.17.0-beta17 (test): our own measurement of the marker at the screen's edge, outside instances
    local DL = FLT.DungeonLocator
    if DL and DL.Calib then
      local on, info = DL.Calib(not DL.Calibrating())
      if on then
        print("|cff33ccffOneForAll|r edge measurement ON (" .. info .. " targets) - stand still, hold the RIGHT mouse button and turn slowly, flat to steep; /ofa dpos calib again to stop, then /reload")
      elseif type(info) == "number" then
        print("|cff33ccffOneForAll|r edge measurement OFF - " .. info .. " lines; /reload saves them")
      else
        print("|cff33ccffOneForAll|r edge measurement only works outside dungeons (" .. tostring(info) .. ")")
      end
    end
  elseif cmd == "dmap" then -- the dungeon map as on M (outside a dungeon: the first one with a map), for testing
    if FLT.ToggleDungeonMap then FLT.ToggleDungeonMap(true) end
  elseif cmd == "profscan" then
    if not FLT.ScanProfessions then return end
    local r = FLT.ScanProfessions()
    local l = r.last or {}
    msg(string.format("Profession scan: new API %s, old API %s, profession API %s. Last: %s, %d recipes read, %d matched, skill %s.",
      tostring(r.newAPI), tostring(r.oldAPI), tostring(r.profAPI), tostring(l.prof or "none"), l.count or 0, l.matched or 0, tostring(l.skill)))
    if l.foreign then msg("The last profession window showed another player's recipes (a link or guild member) - not stored.") end
    local st = l.stats
    if st then msg(string.format("Recipe list: %d ids, learned %d, not learned %d, no flag %d, no info %d.", st.ids, st.yes, st.no, st.noField, st.noInfo)) end
  elseif cmd == "talentdump" then
    if not FLT.DumpTalents then return end
    local classes, talents = FLT:DumpTalents()
    if not classes then
      msg(string.format(L["Talent dump failed: %s"], tostring(talents)))
    else
      msg(string.format(L["Talent dump saved: %d classes, %d talents. Type /reload (or log out), then send WTF\\Account\\<account>\\SavedVariables\\OneForAll.lua."], classes, talents))
    end
  elseif cmd == "debug" then
    FLT:PrintDebug()
  elseif cmd == "ranks" then
    if FLT.LowRank and FLT.LowRank.Report then FLT.LowRank.Report() end
  elseif cmd == "portraits" then
    if FLT.PrintPortraitDebug then FLT:PrintPortraitDebug() else msg("Portrait diagnostics are not available until the UI module has loaded.") end
  elseif cmd == "bank" then
    msg(L["Bank status is refreshed whenever you open your bank. The last successful scan is kept after closing it."])
  elseif cmd == "profdb" or cmd == "profdata" then
    local resolved, total = FLT:GetProfessionResolutionCount()
    msg(string.format("Profession data: standalone and embedded. %d/%d Merchant's Favor recipes have built-in result mappings.", resolved, total))
  else
    if FLT.ToggleUI then FLT:ToggleUI() end
  end
end

-- /rl = reload the interface (6.2.18, Discord Merdos 27.11.2026, user: "dann aufnehmen bitte"). Many players have /rl from another
-- addon already: it is added at login (when every addon is loaded) and only when no other one uses it.
do
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if type(SlashCmdList) ~= "table" or not ReloadUI then return end
    for name in pairs(SlashCmdList) do
      for i = 1, 9 do
        local s = _G["SLASH_" .. name .. i]
        if s == nil then break end
        if type(s) == "string" and s:lower() == "/rl" then return end
      end
    end
    SLASH_OFARELOAD1 = "/rl"
    SlashCmdList.OFARELOAD = function() ReloadUI() end
  end)
end

-- an action of ours the game blocked (6.19.0-beta4): the game names only the addon and the function. BugSack shows it, /ofa errors
-- did not ("No errors caught" in the Discord reports of irisamelia / graphias: "OneForAll has been blocked from an action only
-- available to the Blizzard UI") - kept silently in the same list, so it comes with the bug report; the same function once a minute.
-- (At the end of the file: Core's event frame stays the first one made, tools/tests/t_firststart.lua.)
do
  local bf, last, lastAt = CreateFrame and CreateFrame("Frame"), nil, 0
  if bf and bf.RegisterEvent then
    pcall(bf.RegisterEvent, bf, "ADDON_ACTION_BLOCKED"); pcall(bf.RegisterEvent, bf, "ADDON_ACTION_FORBIDDEN")
    bf:SetScript("OnEvent", function(_, event, addon, func)
      if addon ~= ADDON then return end
      local t = GetTime and GetTime() or 0
      if func == last and t - lastAt < 60 then return end
      last, lastAt = func, t
      keepError(event == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked",
        tostring(func) .. ((InCombatLockdown and InCombatLockdown()) and " (in combat)" or " (out of combat)"))
    end)
    FLT._blockedFrame = bf -- tests
  end
end
