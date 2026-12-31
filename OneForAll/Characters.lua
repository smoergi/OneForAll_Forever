local _, FLT = ...

-- Characters (6.7.0, user 01.12.2026: "im armory gerne eine uebersicht meiner alts ... am besten alle charactere"):
-- what the Armory's "Characters" view shows of every character of the account, kept when he logs in and plays:
-- OneForAllDB.chars[FLT.CharKey()] = { name, realm, class, full (FLT.CharSave), lv, maxLv, xp, xpMax, rested, resting,
--   zone, seen (epoch), race, faction, gear = {[slot] = item string}, profs = {{name, rank, max}}, rep = {{n, id, st, v, m, h}},
--   bags = {[item ID] = count}, bank = {[item ID] = count}, bankAt (epoch) }
-- Gold and profession cooldowns stay where they are (OneForAllDB.infoGold / profCD, UI/InfoBar.lua).
-- Lean: one debounced pass (3 s) after the events, only the parts that changed; nothing runs on a timer.

local C = {}
FLT.Chars = C

local function db()
  if type(OneForAllDB) ~= "table" or not FLT.CharKey then return nil end
  OneForAllDB.chars = OneForAllDB.chars or {}
  local t, key = OneForAllDB.chars, FLT.CharKey()
  if not key then return nil end
  local d = t[key]
  if type(d) ~= "table" then d = {}; FLT.CharSave(t, d) end
  return d
end

-- own professions (and Lockpicking): { {name, rank, max}, ... } - also for the tooltip of the Professions tab (UI/InfoBar.lua)
function FLT.MyProfessions()
  local seen, rows = {}, {}
  local function add(name, rank, maxRank, key)
    key = key or (FLT.SkillKey and FLT.SkillKey(name)) or name
    rank = tonumber(rank)
    if not rank or not key or seen[key] or not ((FLT.PROF_SPELLS and FLT.PROF_SPELLS[key]) or key == "Lockpicking") then return end
    seen[key] = true; rows[#rows + 1] = { name, rank, tonumber(maxRank) }
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for k = 1, 6 do
      if list[k] then local ok, n, _, r, m = pcall(GetProfessionInfo, list[k]); if ok then add(n, r, m) end end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() or 0 do
      local n, header, _, r, _, _, m = GetSkillLineInfo(i)
      if not header then add(n, r, m) end
    end
  end
  if FLT.LockpickSkill then -- (UI/GatherUI.lua; the Forever client)
    local r, m, n = FLT.LockpickSkill()
    if r then add(n or "Lockpicking", r, m, "Lockpicking") end
  end
  return rows, seen.Lockpicking
end

-- resting when the player pressed Logout / Quit (6.9.0-beta9, user 04.12.: "smoergi temp hat sich im gasthaus ausgeloggt, steht aber auf
-- (out in the world)"): the last pass ran 3 s after the inn's PLAYER_UPDATE_RESTING - logging out at once in an inn never got there,
-- and the game takes the rest away while logging out. The event now writes "resting" right away; from Logout on it is kept.
local logoutRest
local function restNow()
  if logoutRest ~= nil then return logoutRest or nil end
  return IsResting and IsResting() and true or nil
end
if hooksecurefunc then
  for _, fn in ipairs({ "Logout", "Quit", "ForceQuit" }) do
    if type(_G[fn]) == "function" then hooksecurefunc(fn, function() logoutRest = (IsResting and IsResting()) and true or false end) end
  end
  if type(CancelLogout) == "function" then hooksecurefunc("CancelLogout", function() logoutRest = nil end) end
end
C._restHook = function(v) logoutRest = v end -- (tests)

-- the rank this character has in a Legacy perk (tree and node ID: client table TraitNode); nil = not readable (yet)
function FLT.LegacyRank(tree, nodeID)
  local TR = C_Traits
  if not (TR and TR.GetConfigIDByTreeID and TR.GetNodeInfo) then return nil end
  local ok, conf = pcall(TR.GetConfigIDByTreeID, tree)
  if not (ok and conf) then return nil end
  local ok2, node = pcall(TR.GetNodeInfo, conf, nodeID)
  return ok2 and type(node) == "table" and node.ID == nodeID and tonumber(node.activeRank) or nil
end
local function base(d, logout)
  d.seen = time()
  -- 6.7.0-beta2 (user 01.12.: the hunter showed no experience / rested XP): at logout the game gives 0 XP, 0 per level and no rest -
  -- only the time is taken there, the rest comes from the last pass while he played (PLAYER_UPDATE_RESTING keeps "resting" current)
  if logout then if logoutRest ~= nil then d.resting = logoutRest or nil end return end
  -- (beta4: IsResting() is false at logout too - a character logged out in Thunder Bluff showed "out in the world")
  d.resting = restNow()
  -- some realms give no name (user's screenshot 01.12.: an empty realm heading): the name without spaces then
  if d.realm == "" and GetNormalizedRealmName then d.realm = GetNormalizedRealmName() or "" end
  local lv, xpMax = UnitLevel and UnitLevel("player"), UnitXPMax and UnitXPMax("player")
  if not (lv and lv > 0 and xpMax and xpMax > 0) then return end -- not ready yet
  d.lv = lv
  d.maxLv = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or d.maxLv or 60
  d.xp, d.xpMax = UnitXP and UnitXP("player") or d.xp, xpMax
  d.rested = GetXPExhaustion and GetXPExhaustion() or 0
  -- Legacy perk Well Rested (6.22.0-beta1, Discord billiasmike "150 % although they are at 180 %"): each of its 5 ranks +4 % to how fast
  -- the rest grows and to its most. Its place in the Legacy tree: tree 1188, node 110301 (client tables TraitNode ..., spell 1225478)
  local rank = FLT.LegacyRank(1188, 110301)
  if rank then d.restRank = rank > 0 and rank or nil end -- (not readable yet: what was noted stays)
  local z = GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText())
  if z and z ~= "" then d.zone = z end
  if UnitRace then local rn, rf, rid = UnitRace("player"); d.race, d.raceFile, d.raceID = rn or d.race, rf or d.raceFile, rid or d.raceID end
  d.faction = UnitFactionGroup and UnitFactionGroup("player") or d.faction
  d.sex = UnitSex and UnitSex("player") or d.sex -- (the race / gender picture in the Gear Planner, beta6)
end

-- what the character wears, for everything that values or saves the gear: under a riding item the item that comes back after the ride
-- (UI/RidingGear.lua); an item string then, else the game's link
function FLT.WornLink(slot)
  local under = FLT.RidingGear and FLT.RidingGear.Under(slot)
  if under ~= nil then return under or nil end
  local l = GetInventoryItemLink and GetInventoryItemLink("player", slot)
  return type(l) == "string" and not (issecretvalue and issecretvalue(l)) and l or nil
end
local function gear(d)
  if not GetInventoryItemLink then return end
  d.gear = d.gear or {}
  for slot = 1, 19 do
    local link = FLT.WornLink(slot)
    d.gear[slot] = link and (link:match("|H(item:[^|]+)|h") or link:match("^item:.+")) or nil
  end
end

local function rep(d)
  local out, head = {}, nil
  local CR = type(C_Reputation) == "table" and C_Reputation
  local n = (CR and CR.GetNumFactions and CR.GetNumFactions()) or (GetNumFactions and GetNumFactions()) or 0
  for i = 1, n do
    local name, st, lo, hi, val, isHeader, hasRep, fid
    if CR and CR.GetFactionDataByIndex then
      local f = CR.GetFactionDataByIndex(i)
      if type(f) == "table" then
        name, st, lo, hi, val = f.name, f.reaction, f.currentReactionThreshold, f.nextReactionThreshold, f.currentStanding
        isHeader, hasRep, fid = f.isHeader, f.isHeaderWithRep, f.factionID
      end
    elseif GetFactionInfo then
      local _
      name, _, st, lo, hi, val, _, _, isHeader, _, hasRep, _, _, fid = GetFactionInfo(i)
    end
    if name then
      if isHeader and not hasRep then head = name
      elseif st then out[#out + 1] = { n = name, id = fid, st = st, v = (val or 0) - (lo or 0), m = (hi or 0) - (lo or 0), h = head } end
    end
  end
  if #out > 0 then d.rep = out end -- (an empty list right after login: keep the last one)
end

local function numSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local i = C_Container.GetContainerItemInfo(bag, slot)
    if type(i) == "table" then return i.itemID, i.stackCount or 1 end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, _, id = GetContainerItemInfo(bag, slot)
    id = id or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
    if id then return id, count or 1 end
  end
end
local BAGS, BANK = { 0, 1, 2, 3, 4 }, { -1, 5, 6, 7, 8, 9, 10, 11 }
local function count(list, old)
  local t = old or {}
  for k in pairs(t) do t[k] = nil end
  for _, bag in ipairs(list) do
    for slot = 1, numSlots(bag) do
      local id, n = slotItem(bag, slot)
      if id then t[id] = (t[id] or 0) + n end
    end
  end
  return t
end

-- the bank: read right away while it is open (the game already bundles its bag events), never after it closed - the slots
-- can read empty then (the Crafting List lost its bank counts that way, 6.2.6)
local function readBank()
  local d = db()
  if d and numSlots(-1) > 0 then
    d.bank = count(BANK, d.bank); d.bankAt = time()
    if C.onChange then FLT.SafeCall("Characters", C.onChange) end
  end
end

local dirty, pending, bankOpen = {}, false, false
local CFG_KEYS = { "gearSpec", "gearCustom", "gearCustomV", "gearProfiles", "gearProfile", "gearUsePawn", "gvOther" }
local function run()
  pending = false
  local d = db(); if not d then return end
  if dirty.base then
    FLT.CharSave(OneForAllDB.chars, d); base(d) -- (stamps the name again: the surname comes later)
    -- the Gear Value settings of this character, for planning for him from another one (6.7.0-beta5); the same tables while he plays
    if type(OneForAllCharDB) == "table" then
      d.cfg = d.cfg or {}
      for _, k in ipairs(CFG_KEYS) do d.cfg[k] = OneForAllCharDB[k] end
    end
  end
  if dirty.talents and FLT.TalentPointsPerTree then
    local ok, pts = pcall(FLT.TalentPointsPerTree)
    if ok and type(pts) == "table" then d.pts = { pts[1] or 0, pts[2] or 0, pts[3] or 0, bear = pts.bear } end
  end
  if dirty.gear then gear(d) end
  if dirty.profs then
    -- early after login the profession book can be empty: Lockpicking alone does not wipe what was noted
    local p, lock = FLT.MyProfessions()
    if #p > 1 or (#p == 1 and not (lock and #(d.profs or {}) > 1)) then d.profs = p end
  end
  if dirty.rep then rep(d) end
  if dirty.bags then d.bags = count(BAGS, d.bags) end
  if dirty.gold and FLT.SaveGold then FLT.SaveGold(dirty.gold == "money") end -- OneForAllDB.infoGold (UI/InfoBar.lua), also with the info bar off
  for k in pairs(dirty) do dirty[k] = nil end
  d.seen = time()
  if C.onChange then FLT.SafeCall("Characters", C.onChange) end
end
local function mark(...)
  for i = 1, select("#", ...) do dirty[select(i, ...)] = true end
  if pending then return end
  pending = true
  if C_Timer and C_Timer.After then C_Timer.After(3, function() FLT.SafeCall("Characters", run) end) else run() end
end
C._run, C._mark = run, mark -- (tests)
-- the played character's level, XP, rest and place right now (the Characters view, when it draws; no onChange)
function C.Snapshot() local d = db(); if d then base(d) end end

local EV = {
  CHARACTER_POINTS_CHANGED = "talents", TRAIT_CONFIG_UPDATED = "talents", PLAYER_TALENT_UPDATE = "talents",
  PLAYER_XP_UPDATE = "base", UPDATE_EXHAUSTION = "base", PLAYER_UPDATE_RESTING = "base", PLAYER_LEVEL_UP = "base",
  ZONE_CHANGED_NEW_AREA = "base", PLAYER_EQUIPMENT_CHANGED = "gear", SKILL_LINES_CHANGED = "profs", UPDATE_FACTION = "rep",
}
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN"); f:RegisterEvent("PLAYER_LOGOUT"); f:RegisterEvent("BAG_UPDATE_DELAYED")
f:RegisterEvent("BANKFRAME_OPENED"); f:RegisterEvent("BANKFRAME_CLOSED"); f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
f:RegisterEvent("PLAYER_MONEY")
for e in pairs(EV) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    mark("base", "gear", "profs", "rep", "bags", "talents", "gold")
    if FLT.Who then FLT.SafeCall("Who", FLT.Who.LoginUnhide) end -- (the GUID is known at PLAYER_LOGIN)
    if type(OneForAllDB) == "table" then OneForAllDB.modelTest = nil end -- (6.7.0-beta8's model check, no longer written)
  elseif event == "PLAYER_LOGOUT" then -- the last place and rest state (bags are not read here: they can be empty at logout)
    local d = db(); if d then base(d, true) end
  elseif event == "BAG_UPDATE_DELAYED" then mark("bags"); if bankOpen then readBank() end
  elseif event == "BANKFRAME_OPENED" then bankOpen = true; readBank()
  elseif event == "PLAYERBANKSLOTS_CHANGED" then if bankOpen then readBank() end
  elseif event == "BANKFRAME_CLOSED" then bankOpen = false
  elseif event == "PLAYER_MONEY" then mark("gold"); dirty.gold = "money"
  elseif event == "PLAYER_UPDATE_RESTING" then -- right away (beta9), the rest of "base" in the next pass
    local d = db(); if d then d.resting = restNow() end
    mark("base")
  elseif EV[event] then mark(EV[event]) end
end)

-- the rested XP now: what was stored at logout plus what came since (5 % of the level per 8 hours in an inn or a city,
-- a quarter of that outside), at most 150 % of the level, both more with the perk Well Rested; nil at the highest level. mine: the character played now (no estimate)
function C.RestedNow(d, mine, now)
  if type(d) ~= "table" or not d.xpMax or d.xpMax <= 0 then return nil end
  if d.lv and d.maxLv and d.lv >= d.maxLv then return nil end
  local r, perk = d.rested or 0, 1 + 0.04 * (tonumber(d.restRank) or 0)
  local most = math.max(d.xpMax * 1.5 * perk, r) -- (never less than what the game itself said)
  if d.seen and not mine then
    local hours = math.max(0, ((now or time()) - d.seen) / 3600)
    r = r + d.xpMax * 0.05 / 8 * hours * (d.resting and 1 or 0.25) * perk
  end
  return math.min(r, most)
end

-- forget a character everywhere (the list, gold, cooldowns, crafting bags, recipes); he comes back when he logs in again
function C.Forget(key)
  if type(OneForAllDB) ~= "table" or not key or (FLT.IsMyChar and FLT.IsMyChar(key)) then return end
  for _, t in ipairs({ "chars", "infoGold", "profCD", "craftInv", "altRecipes" }) do
    if type(OneForAllDB[t]) == "table" then OneForAllDB[t][key] = nil end
  end
end

-- PLANNING FOR ANOTHER CHARACTER (6.7.0-beta5, user 01.12.2026: "vom bankcharacter auch den gearplanner fuer einen anderen character
-- nutzen ... portraits von den eigenen characteren ... ausgewaehlt ist immer der aktuell gespielte"; "wishlist muss auch pro character
-- funktionieren"; "nur die eigene fraktion"). FLT.Who.key = the character the Gear Planner plans for (nil = the one played). While it is
-- set, the planner and the Gear Value read that character's saved data through the functions below instead of the game's - they keep
-- the game's names and arguments (UnitClass("player"), GetInventoryItemLink("player", slot) ...) and are used as locals there.
-- Set only while the Gear Planner is shown (it goes back to the played character when the planner closes).
local Who = {}
FLT.Who = Who
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function alt()
  local k = Who.key
  local t = k and type(OneForAllDB) == "table" and OneForAllDB.chars
  return type(t) == "table" and t[k] or nil
end
Who.Data = alt
function Who.Active() return alt() ~= nil end
local function real(name, ...) local fn = _G[name]; if fn then return fn(...) end end
local function gearOf(d, slot) return type(d.gear) == "table" and d.gear[slot] or nil end
local function idOf(link) return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil end
function Who.UnitClass(unit, ...)
  local d = unit == "player" and alt()
  if d then return (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[d.class]) or d.class, d.class, CLASS_ID[d.class] end
  return real("UnitClass", unit, ...)
end
function Who.UnitLevel(unit, ...) local d = unit == "player" and alt(); if d then return d.lv or 1 end return real("UnitLevel", unit, ...) end
function Who.UnitFactionGroup(unit, ...) local d = unit == "player" and alt(); if d then return d.faction, d.faction end return real("UnitFactionGroup", unit, ...) end
function Who.UnitRace(unit, ...) local d = unit == "player" and alt(); if d then return d.race, d.raceFile, d.raceID end return real("UnitRace", unit, ...) end
function Who.UnitName(unit, ...) local d = unit == "player" and alt(); if d then return d.name end return real("UnitName", unit, ...) end
-- (the played character: under a riding item the item that comes back; nil = none on)
local function under(unit, slot) if unit == "player" and FLT.RidingGear then return FLT.RidingGear.Under(slot) end end
function Who.GetInventoryItemLink(unit, slot, ...) local d = unit == "player" and alt(); if d then return gearOf(d, slot) end local u = under(unit, slot); if u ~= nil then return u or nil end return real("GetInventoryItemLink", unit, slot, ...) end
function Who.GetInventoryItemID(unit, slot, ...) local d = unit == "player" and alt(); if d then return idOf(gearOf(d, slot)) end local u = under(unit, slot); if u ~= nil then return idOf(u) end return real("GetInventoryItemID", unit, slot, ...) end
function Who.GetInventoryItemTexture(unit, slot, ...)
  local d = unit == "player" and alt()
  local u = nil
  if not d then u = under(unit, slot) end
  if d or u ~= nil then local id = idOf(d and gearOf(d, slot) or u); return id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or nil end
  return real("GetInventoryItemTexture", unit, slot, ...)
end
function Who.GetInventoryItemQuality(unit, slot, ...)
  local d = unit == "player" and alt()
  local u = nil
  if not d then u = under(unit, slot) end
  if d or u ~= nil then
    local link = d and gearOf(d, slot) or u; if not link then return nil end
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(link)
    local gii = (C_Item and C_Item.GetItemInfo) or GetItemInfo -- (the Forever client has only C_Item's)
    if not q and gii then q = select(3, gii(link)) end
    return q
  end
  return real("GetInventoryItemQuality", unit, slot, ...)
end
-- the per-character settings of the Gear Value (spec, own weights ...): the played character's OneForAllCharDB, else a copy kept
-- with the other character (choices made here stay for planning; when he plays, his own settings count again)
function Who.DB()
  local d = alt()
  if d then d.cfg = d.cfg or {}; return d.cfg end
  return OneForAllCharDB
end
function Who.TalentPoints()
  local d = alt()
  if d then return d.pts end
  return FLT.TalentPointsPerTree and FLT.TalentPointsPerTree() or nil
end
-- how many of an item the character has (bags, bank, worn)
function Who.ItemCount(id)
  local d = alt()
  if not d then local fn = GetItemCount or (C_Item and C_Item.GetItemCount); return fn and fn(id, true) or 0 end
  local n = (type(d.bags) == "table" and d.bags[id] or 0) + (type(d.bank) == "table" and d.bank[id] or 0)
  for slot = 1, 19 do if idOf(gearOf(d, slot)) == id then n = n + 1 end end
  return n
end
-- the items in bags and bank: { [id] = count } (nil = the played character: the planner reads the game itself)
function Who.Items()
  local d = alt(); if not d then return nil end
  local t = {}
  for _, src in ipairs({ d.bags, d.bank }) do if type(src) == "table" then for id, n in pairs(src) do t[id] = (t[id] or 0) + n end end end
  return t
end
-- the professions as the Skill-Up data keeps them: { [English name] = { skill = n } } (the played character: OneForAllCharDB.professions)
function Who.Professions()
  local d = alt()
  if not d then return type(OneForAllCharDB) == "table" and OneForAllCharDB.professions or nil end
  local t = {}
  for _, p in ipairs(type(d.profs) == "table" and d.profs or {}) do
    local key = (FLT.ProfKey and FLT.ProfKey(p[1])) or (FLT.SkillKey and FLT.SkillKey(p[1])) or p[1]
    if key then t[key] = { skill = p[2] } end
  end
  return t
end
-- characters taken off the list (6.9.0-beta4, user 03.12.: "eine moeglichkeit charactere links zu entfernen ... bis zum naechsten login
-- des characters entfernen oder dauerhaft ... wieder aktivieren"): OneForAllDB.whoHidden[key] = "login" (back when he logs in) / "perm"
local function hiddenDB()
  if type(OneForAllDB) ~= "table" then return {} end
  OneForAllDB.whoHidden = OneForAllDB.whoHidden or {}
  return OneForAllDB.whoHidden
end
function Who.Hide(key, mode)
  if not key or (FLT.IsMyChar and FLT.IsMyChar(key)) then return end -- never the played one
  hiddenDB()[key] = mode == "perm" and "perm" or "login"
  if Who.key == key then Who.Set(nil) end
end
function Who.Unhide(key) local h = hiddenDB(); h[key] = nil; if next(h) == nil and type(OneForAllDB) == "table" then OneForAllDB.whoHidden = nil end end
function Who.IsHidden(key) local h = type(OneForAllDB) == "table" and OneForAllDB.whoHidden; return h and h[key] or nil end
-- at login: a character hidden "until he logs in again" is back
function Who.LoginUnhide()
  local h = type(OneForAllDB) == "table" and OneForAllDB.whoHidden
  local k = FLT.CharKey and FLT.CharKey()
  if h and k and h[k] == "login" then Who.Unhide(k) end
end
-- the characters to plan for: the played one first, then the others of this server and faction with data, highest level first;
-- hidden = true: only the ones taken off the list (with .mode)
function Who.Candidates(hidden)
  local out = {}
  local t = type(OneForAllDB) == "table" and OneForAllDB.chars
  if type(t) ~= "table" then return out end
  local myKey = FLT.CharKey and FLT.CharKey()
  local server = tostring(myKey or ""):match("^Player%-(%d+)%-")
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  local me
  for k, d in pairs(t) do
    if type(d) == "table" and d.class and d.lv then
      if FLT.IsMyChar and FLT.IsMyChar(k) then me = { key = k, d = d, mine = true }
      elseif tostring(k):match("^Player%-(%d+)%-") == server and (not fac or d.faction == fac) then
        local m = Who.IsHidden(k)
        if (m ~= nil) == (hidden == true) then out[#out + 1] = { key = k, d = d, mode = m } end
      end
    end
  end
  table.sort(out, function(a, b) if (a.d.lv or 0) ~= (b.d.lv or 0) then return (a.d.lv or 0) > (b.d.lv or 0) end return tostring(a.d.name) < tostring(b.d.name) end)
  if me and not hidden then table.insert(out, 1, me) end
  return out
end
-- plan for a character (nil or the played one = back to him); the Gear Value forgets what it worked out for the other one
function Who.Set(key)
  if key and FLT.IsMyChar and FLT.IsMyChar(key) then key = nil end
  if key == Who.key then return end
  Who.key = key
  local GV = FLT.GearValue
  if GV and GV.Retarget then GV.Retarget() end
  if Who.onChange then FLT.SafeCall("Who", Who.onChange) end
end
-- the wishlist of a character (nil = the one the planner plans for; that is the played one outside the planner). Kept with the
-- account's character data since beta5 so another character can change it; the old per-character list moves over once.
function C.Wishlist(key)
  key = key or Who.key
  local d
  if not key or (FLT.IsMyChar and FLT.IsMyChar(key)) then
    -- not before the game knows the character's GUID: an entry under the old name key would be dropped at login with the list in it
    if not tostring(FLT.CharKey and FLT.CharKey() or ""):find("^Player%-") then return nil end
    d = db()
    if d and type(OneForAllCharDB) == "table" and type(OneForAllCharDB.wishlist) == "table" then
      d.wish = d.wish or {}
      for k, v in pairs(OneForAllCharDB.wishlist) do d.wish[k] = v end
      OneForAllCharDB.wishlist = nil
    end
  else
    d = type(OneForAllDB) == "table" and type(OneForAllDB.chars) == "table" and OneForAllDB.chars[key]
  end
  if type(d) ~= "table" then return nil end
  d.wish = d.wish or {}
  return d.wish
end

