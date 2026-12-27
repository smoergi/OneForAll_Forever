local ADDON, FLT = ...
-- Attunements (6.8.0-beta8, user 02.12.2026: "einen attune reiter, wo man alle keys und attunements schoen aufgelistet hat mit allen
-- quests die dazu gehoeren. zusaetzlich sollte angezeigt werden bei welchem step auch ein gildenmitglied ist, und welches gildenmitglied
-- schon attuned ist"; always on, no switch - user 02.12.). The keys and attunements are FLT.DUNGEON_KEYS (Data/DungeonKeys.lua,
-- Data/RaidAttunements.lua), the order of their quests FLT.ATTUNE_PRE (Data/AttunementGraph.lua). Guild members who use OneForAll
-- tell each other which of these quests they finished and which key items they have (addon messages, prefix "OFAAtt"):
--   S <tab> 1 <tab> part/parts <tab> quest IDs base 36 (comma) | key item IDs base 36   - my state (GUILD at login and after a step,
--                                                                                         WHISPER as an answer)
--   R <tab> 1                                                                           - asks the guild for their states (when the
--                                                                                         Attunements page opens, at most every 5 min)
-- Nothing runs on a timer; the page reads everything when it is shown. UI: UI/Attunements.lua.
local A = {}
FLT.Attune = A
local PREFIX, PROTO = "OFAAtt", "1"
local function now() return time and time() or 0 end
local function short(n) if not n then return nil end; if Ambiguate then return Ambiguate(n, "short") end; return (n:gsub("%-.*$", "")) end

-- the dungeon by name (FLT.DUNGEONS; the registry is freed after loading)
local byName
function A.Dungeon(name)
  if not byName then byName = {}; for _, d in ipairs(FLT.DUNGEONS or {}) do byName[d.name] = d end end
  return byName[name]
end
-- the list: one entry per key item (the Scarlet Key opens two wings, the Crescent Key two Dire Maul parts) -----------------------
local list
function A.List()
  if list then return list end
  list = {}
  local byItem = {}
  local names = {}
  for dn in pairs(FLT.DUNGEON_KEYS or {}) do names[#names + 1] = dn end
  table.sort(names)
  for _, dn in ipairs(names) do
    local d = A.Dungeon(dn)
    for _, k in ipairs(FLT.DUNGEON_KEYS[dn]) do
      local e = byItem[k.item]
      if k.noAttune then e = { dungeons = {} } -- (used up in every run: only on the dungeon's Key page)
      elseif not e then
        e = { item = k.item, name = k.name, key = k, dungeons = {}, raid = d and d.raid or false, required = k.required,
              level = d and (d.minLevel or tonumber(tostring(d.level or ""):match("^(%d+)"))) or 0 }
        byItem[k.item] = e; list[#list + 1] = e
      end
      e.dungeons[#e.dungeons + 1] = dn
    end
  end
  -- the name in the list: the dungeon (user 02.12.: "vorne der jeweilige dungeon ... nicht der schluessel"); a key for two parts of one
  -- dungeon (Scarlet Monastery: Armory / Cathedral, Dire Maul: West / North) shows the common name
  for _, e in ipairs(list) do
    local first = e.dungeons[1]
    local base = first:match("^(.-):") or first
    local same = #e.dungeons > 1
    for _, dn in ipairs(e.dungeons) do if (dn:match("^(.-):") or dn) ~= base then same = false end end
    e.place = same and base or first
    e.placeDungeon = not same -- (only a real dungeon name is translated with FLT.DungeonName)
  end
  -- raids first, then the keys by level
  table.sort(list, function(a, b)
    if a.raid ~= b.raid then return a.raid end
    if a.level ~= b.level then return a.level < b.level end
    return a.name < b.name
  end)
  return list
end
-- every quest of every key (what a state message lists)
local allQuests
local function questSet()
  if allQuests then return allQuests end
  allQuests = {}
  for _, e in ipairs(A.List()) do for _, s in ipairs(e.key.steps or {}) do if s.quest then allQuests[#allQuests + 1] = s.quest end end end
  table.sort(allQuests)
  return allQuests
end
A._questSet = questSet -- tests

-- the flow chart of a key for one side: nodes with their parents, children, row and place in the row --------------------------------
local graphs = {}
function A.Graph(e, side)
  local ck = e.item .. side
  if graphs[ck] then return graphs[ck] end
  local nodes, byQuest = {}, {}
  for _, s in ipairs(e.key.steps or {}) do
    if not s.faction or s.faction == side then
      local n = { step = s, parents = {}, children = {} }
      nodes[#nodes + 1] = n
      if s.quest then byQuest[s.quest] = n end
    end
  end
  local PRE = FLT.ATTUNE_PRE or {}
  for i, n in ipairs(nodes) do
    local pre = n.step.quest and PRE[n.step.quest]
    if pre then for _, q in ipairs(pre) do if byQuest[q] then n.parents[#n.parents + 1] = byQuest[q] end end
    elseif i > 1 then n.parents[1] = nodes[i - 1] end
  end
  -- the key / attunement itself at the end, after every step nothing else follows
  local fin = { final = true, parents = {}, children = {} }
  for _, n in ipairs(nodes) do for _, p in ipairs(n.parents) do p.children[#p.children + 1] = n end end
  for _, n in ipairs(nodes) do if #n.children == 0 then fin.parents[#fin.parents + 1] = n; n.children[1] = fin end end
  nodes[#nodes + 1] = fin
  local rows = {}
  for _, n in ipairs(nodes) do
    local r = 1
    for _, p in ipairs(n.parents) do if p.row and p.row + 1 > r then r = p.row + 1 end end
    n.row = r
    rows[r] = rows[r] or {}
    rows[r][#rows[r] + 1] = n
    n.col = #rows[r]
  end
  local g = { nodes = nodes, rows = rows, final = fin, steps = #nodes - 1 }
  graphs[ck] = g
  return g
end

-- progress: q = set of finished quest IDs, i = set of key items carried -------------------------------------------------------------
function A.Progress(e, g, q, i)
  local attuned = i[e.item] and true or false
  local lastQuest
  for _, n in ipairs(g.nodes) do if n.step and n.step.quest then lastQuest = n.step.quest end end
  if lastQuest and q[lastQuest] then attuned = true end
  local done, cur, nDone = {}, {}, 0
  for _, n in ipairs(g.nodes) do
    local d
    if n.final then d = attuned
    elseif attuned then d = true
    elseif n.step.quest then d = q[n.step.quest] and true or false
    else
      d = false
      for _, id in ipairs(n.step.items or {}) do if i[id] then d = true end end -- (a step that ends with an item: the Sacred Mallet)
    end
    done[n] = d
    if d and not n.final then nDone = nDone + 1 end
  end
  if not attuned then
    for _, n in ipairs(g.nodes) do
      if not done[n] then
        local ready = true
        for _, p in ipairs(n.parents) do if not done[p] then ready = false; break end end
        if ready then cur[n] = true end
      end
    end
  end
  return { done = done, current = cur, attuned = attuned, count = nDone, total = g.steps }
end

-- my own state -------------------------------------------------------------------------------------------------------------------
local function hasItem(id)
  local n
  if GetItemCount then local ok, c = pcall(GetItemCount, id, true); if ok then n = c end end
  if (not n or n == 0) and C_Item and C_Item.GetItemCount then local ok, c = pcall(C_Item.GetItemCount, id, true); if ok then n = c end end
  return (n or 0) > 0
end
local mineQ, mineI, mineL = {}, {}, {}
-- my finished step quests, key items and (6.8.0-beta12) the step quests in my quest log
function A.Mine()
  wipe(mineQ); wipe(mineI); wipe(mineL)
  local H = FLT.UI and FLT.UI.DungeonHelpers
  if H and H.getQuestLogInfo then
    for _, e in ipairs(A.List()) do
      for _, s in ipairs(e.key.steps or {}) do
        if s.quest and not mineL[s.quest] and H.getQuestLogInfo({ id = s.quest, name = s.name }) then mineL[s.quest] = true end
      end
    end
  end
  for _, id in ipairs(questSet()) do if FLT.IsQuestDone and FLT:IsQuestDone(id) then mineQ[id] = true end end
  local cdb = type(OneForAllCharDB) == "table" and OneForAllCharDB or nil
  local had = cdb and cdb.attuneItems
  for _, e in ipairs(A.List()) do
    -- a key once carried counts on (some are used up or put in the bank)
    if hasItem(e.item) then mineI[e.item] = true; if cdb then cdb.attuneItems = cdb.attuneItems or {}; cdb.attuneItems[e.item] = true end
    elseif had and had[e.item] then mineI[e.item] = true end
    for _, s in ipairs(e.key.steps or {}) do for _, id in ipairs(s.items or {}) do if hasItem(id) then mineI[id] = true end end end -- (mine only, never sent)
  end
  return mineQ, mineI, mineL
end

-- guild states ---------------------------------------------------------------------------------------------------------------------
local function guildKey()
  local g = GetGuildInfo and GetGuildInfo("player")
  if not g then return nil end
  local realm = (GetNormalizedRealmName and GetNormalizedRealmName()) or (GetRealmName and GetRealmName()) or ""
  return g .. "-" .. realm
end
local function store(create)
  local gk = guildKey()
  if not gk or type(OneForAllDB) ~= "table" then return nil end
  OneForAllDB.attuneGuild = OneForAllDB.attuneGuild or {}
  if create and not OneForAllDB.attuneGuild[gk] then OneForAllDB.attuneGuild[gk] = {} end
  return OneForAllDB.attuneGuild[gk]
end
-- the members of the guild roster: name -> class (only those are shown; members who left drop out)
local roster = {}
function A.Roster()
  wipe(roster)
  if not (GetNumGuildMembers and GetGuildRosterInfo) then return roster end
  for n = 1, GetNumGuildMembers() or 0 do
    local name, _, _, level, _, _, _, _, online, _, cls = GetGuildRosterInfo(n)
    if name then roster[short(name)] = { class = cls, level = level, online = online } end
  end
  return roster
end
-- name -> { q = set, i = set, t = time } of the guild members (not me) still in the guild
function A.Guild()
  local db, out = store(false), {}
  if not db then return out end
  local me = short(UnitName and UnitName("player"))
  local r = A.Roster()
  local any = next(r) ~= nil
  for name, st in pairs(db) do
    if name ~= me and (not any or r[name]) then out[name] = st end
  end
  return out
end

-- messages -------------------------------------------------------------------------------------------------------------------------
local function b36(n)
  local s, d = "", "0123456789abcdefghijklmnopqrstuvwxyz"
  repeat local m = n % 36; s = d:sub(m + 1, m + 1) .. s; n = (n - m) / 36 until n == 0
  return s
end
local function send(msg, dist, target)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, dist, target)
end
-- my state in parts of at most 230 characters: finished quests, then a last part "|key items|quests in the log"
function A.StateMessages()
  local q, i, l = A.Mine()
  local qs, is, ls = {}, {}, {}
  for _, id in ipairs(questSet()) do if q[id] then qs[#qs + 1] = b36(id) end; if l[id] then ls[#ls + 1] = b36(id) end end
  for _, e in ipairs(A.List()) do if i[e.item] then is[#is + 1] = b36(e.item) end end
  local parts, cur = {}, ""
  for _, t in ipairs(qs) do
    if #cur + #t + 1 > 200 then parts[#parts + 1] = cur; cur = "" end
    cur = cur == "" and t or (cur .. "," .. t)
  end
  if cur ~= "" or #parts == 0 then parts[#parts + 1] = cur end
  parts[#parts + 1] = "|" .. table.concat(is, ",") .. "|" .. table.concat(ls, ",")
  local out = {}
  for n, p in ipairs(parts) do out[n] = "S\t" .. PROTO .. "\t" .. n .. "/" .. #parts .. "\t" .. p end
  return out
end
local lastSent
local function broadcast(dist, target)
  if not (IsInGuild and IsInGuild()) then return end
  local msgs = A.StateMessages()
  local sig = table.concat(msgs, "\n")
  if dist == "GUILD" then if sig == lastSent then return end; lastSent = sig end
  for _, m in ipairs(msgs) do send(m, dist or "GUILD", target) end
end
A.Broadcast = broadcast
local lastAsk = 0
function A.Ask()
  if not (IsInGuild and IsInGuild()) or now() - lastAsk < 300 then return end
  lastAsk = now()
  send("R\t" .. PROTO, "GUILD")
  broadcast("GUILD") -- (only when it changed since the last time)
end

local partial = {}
local answered = {}
function A.OnMessage(msg, channel, sender)
  if type(msg) ~= "string" then return end
  local name = short(sender)
  if not name or name == short(UnitName and UnitName("player")) then return end
  local kind, proto, rest = msg:match("^(%a)\t(%d+)\t?(.*)$")
  if not kind or proto ~= PROTO then return end
  if kind == "R" then
    if channel ~= "GUILD" then return end
    if answered[name] and now() - answered[name] < 60 then return end
    answered[name] = now()
    local function go() broadcast("WHISPER", sender) end
    if C_Timer and C_Timer.After then C_Timer.After(0.5 + math.random() * 2.5, go) else go() end
  elseif kind == "S" then
    local n, total, data = rest:match("^(%d+)/(%d+)\t(.*)$")
    n, total = tonumber(n), tonumber(total)
    if not (n and total and total >= 1 and total <= 10 and n <= total) then return end
    local p = partial[name]
    if not p or p.total ~= total or now() - p.t > 30 then p = { total = total, got = {}, t = now() }; partial[name] = p end
    p.got[n] = data
    for k = 1, total do if not p.got[k] then return end end
    partial[name] = nil
    local all = table.concat(p.got, ",", 1, total)
    local qpart, ipart, lpart = all:match("^(.-),?|([^|]*)|?(.*)$")
    if not qpart then return end
    local st = { q = {}, i = {}, l = {}, t = now() }
    for t in (lpart or ""):gmatch("[%w]+") do local id = tonumber(t, 36); if id then st.l[id] = true end end
    for t in qpart:gmatch("[%w]+") do local id = tonumber(t, 36); if id then st.q[id] = true end end
    for t in (ipart or ""):gmatch("[%w]+") do local id = tonumber(t, 36); if id then st.i[id] = true end end
    local db = store(true)
    if db then db[name] = st end
    if A.onChange then A.onChange() end
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "CHAT_MSG_ADDON", "QUEST_TURNED_IN", "QUEST_ACCEPTED" }) do pcall(ev.RegisterEvent, ev, e) end
local stepQuest
local pending = false
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    if C_Timer and C_Timer.After then C_Timer.After(25, function() broadcast("GUILD") end) end
  elseif event == "CHAT_MSG_ADDON" then
    if a1 ~= PREFIX or (FLT.IsSecret and FLT.IsSecret(a1, a2, a3)) then return end
    A.OnMessage(a2, a3, a4)
  else -- QUEST_TURNED_IN (questID), QUEST_ACCEPTED (questID, or log index + questID on older clients)
    if not stepQuest then stepQuest = {}; for _, id in ipairs(questSet()) do stepQuest[id] = true end end
    if not (stepQuest[a1] or stepQuest[a2]) or pending then return end
    pending = true
    local function go() pending = false; broadcast("GUILD"); if A.onChange then A.onChange() end end
    if C_Timer and C_Timer.After then C_Timer.After(3, go) else go() end
  end
end)
