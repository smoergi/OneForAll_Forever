local ADDON, FLT = ...
-- 6.12.0-beta6 (user 08.12.2026: "Eine vorbereitungsliste, aehnlich wie crafting list oder skillup helper, der schritt fuer schritt
-- die quests anzeigt fuer einen ausgewaehlten dungeon. damit ich im dungeon selbst dann alle quests habe. Questchains, breadcrump
-- quests ... Man sollte quests aber auch entfernen koennen aus der liste, oder die liste neu erstellen ... kuerzeste weg ... abhaengig
-- von der jetzigen position"; 09:52: "relativ klug ... nicht stur eine quest fertig abarbeiten, sondern immer schritte in der naehe
-- suchen"): the steps to have every quest of a dungeon in the log before you enter it.
-- A step = ONE thing at ONE place: accept a quest, turn a chain step in, or - without a place - do a chain step's objective. Per
-- dungeon quest only its next open step is listed (a turn-in after its accept, chain step 2 after 1; an optional lead-in next to
-- the step after it), so the list is the set of things you can do NOW. Order: your zone first, nearest step first and from there
-- the nearest again; then the other zones of your continent, zone by zone; then the other continent. Travel between zones (flight
-- paths, boats) is not worked out. Nothing runs while the window is closed: events and the position check live only while it shows.
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local QP = {}
FLT.QuestPrep = QP

local W, MAX_H, LOG_MAX = 340, 540, 40 -- (WoW Forever's quest log holds 40 quests, user 08.12.2026)
local GOLD = { 1, 0.82, 0.2 }
local frame, rows, dungeonNow = nil, {}, nil
local function plain(v) if FLT.IsSecret and FLT.IsSecret(v) then return nil end return v end

-- removed quests, per character and dungeon
local function skipped(d, create)
  if type(OneForAllCharDB) ~= "table" then return {} end
  local s = OneForAllCharDB.questPrepSkip
  if type(s) ~= "table" then if not create then return {} end; s = {}; OneForAllCharDB.questPrepSkip = s end
  if type(s[d.key]) ~= "table" then if not create then return {} end; s[d.key] = {} end
  return s[d.key]
end

local function startsInside(q)
  local s = q.starts
  return type(s) == "string" and (s:find(" inside ", 1, true) or s:find("dropped by ", 1, true)) and true or false
end

-- a map position in world coordinates (continent, x, y), nil where the client cannot tell
local function wpos(m, x, y)
  if not (m and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
  local ok, c, w = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D((x or 50) / 100, (y or 50) / 100))
  if not (ok and c and type(w) == "table") then return nil end
  local wx, wy = plain(w.x), plain(w.y)
  if wx and wy then return plain(c), wx, wy end
end

-- 6.14.0-beta12: a breadcrumb several NPCs give (the class trainers of every capital) lists them all (det.pickups = { {side, text} }):
-- the giver of your side ("" = both) that is nearest to you, else the first of your side
local function pickupFor(det)
  local list = det.pickups
  if type(list) ~= "table" or #list == 0 then return det.pickup, false end
  local side = UnitFactionGroup and ({ Alliance = "A", Horde = "H" })[UnitFactionGroup("player") or ""]
  local mine = {}
  for _, g in ipairs(list) do if g[1] == "" or not side or g[1] == side then mine[#mine + 1] = g[2] end end
  if #mine == 0 then return det.pickup, false end
  if #mine == 1 then return mine[1], true end
  local m = C_Map and C_Map.GetBestMapForUnit and plain(C_Map.GetBestMapForUnit("player"))
  local pos = m and C_Map.GetPlayerMapPosition and select(2, pcall(C_Map.GetPlayerMapPosition, m, "player"))
  local px, py
  if type(pos) == "table" and pos.GetXY then px, py = pos:GetXY() end
  local pc, wx, wy = wpos(m, px and plain(px) and px * 100, py and plain(py) and py * 100)
  if not pc then return mine[1], true end
  local best, bd = mine[1], nil
  for _, text in ipairs(mine) do
    local loc = FLT.QuestLoc and FLT:QuestLoc(nil, text)
    -- (6.17.0-beta13, Discord #help 15.12.2026: "loc and wpos(...)" kept only the first of wpos's three values, so x / y were nil
    -- for a giver with a known place - Zul'Farrak's preparation)
    local c, x, y
    if loc then c, x, y = wpos(loc.mapID, loc.x, loc.y) end
    if c then
      local dd = (c == pc and 0 or 1e12) + (x - wx) ^ 2 + (y - wy) ^ 2
      if not bd or dd < bd then best, bd = text, dd end
    end
  end
  return best, true
end
FLT.QuestPickupFor = pickupFor -- the dungeon quest pane's "Chain starts at"
-- who gives a dungeon quest: the giver of your side when its step text lists several (Tabetha's Task, A Lesson in Literacy), else q.starts
local function startText(q)
  local det = FLT.QUEST_PREREQ_DETAILS and FLT.QUEST_PREREQ_DETAILS[q.id]
  if det and det.pickups then return pickupFor(det) end
  return q.starts, false
end
FLT.QuestStartText = startText

-- 6.14.0-beta13 (user 10.12.2026: "der prep ist damit beendet, wenn man alles hat um in den dungeon zu kommen. das bedeutet alle
-- schritte innerhalb eines dungeons sollten hier nicht auftauchen"): a place inside a dungeon - an "inside" / "dropped by" text, or
-- "Name, <dungeon>" (Maur Grimtotem, Ragefire Chasm: the turn-in of Searching for the Lost Satchel)
local dungeonNames
local function insidePlace(s)
  if type(s) ~= "string" or s == "" then return false end
  if startsInside({ starts = s }) then return true end
  if not dungeonNames then
    dungeonNames = {}
    for _, dd in ipairs(FLT.DUNGEONS or {}) do -- (6.22.0-beta4: read from DUNGEON_REGISTRY before, which is gone once the data is loaded)
      local name = dd.name
      dungeonNames[name] = true
      local a = name:match("^(.-):"); if a then dungeonNames[a] = true end -- Scarlet Monastery, Dire Maul
      local b = name:match("^Lower (.+)$") or name:match("^Upper (.+)$"); if b then dungeonNames[b] = true end -- Blackrock Spire
    end
  end
  local zone = s:gsub("%s*%(%-?[%d%.]+, %-?[%d%.]+%)%s*$", ""):match(",%s*([^,]+)$")
  return zone and dungeonNames[zone] or false
end
QP.InsidePlace = insidePlace -- tests

-- 6.22.0-beta4 (user 25.12.2026: "Ziel soll es sein sich auf alle dungeon quests vorzubereiten"): a quest that comes after another quest
-- done in a dungeon cannot be had before that run - its steps are not listed, the window's foot names it ("After a run:").
-- Is a dungeon quest done outside? Its objective has a place in the open world (Data/QuestObjectives.lua) or it is only a talk there
local function doneOutside(id)
  return FLT.QUEST_OBJECTIVE_LOCS and FLT.QUEST_OBJECTIVE_LOCS[id] or FLT.QUEST_TALK and FLT.QUEST_TALK[id]
end
-- the dungeon a step needs when it is not a quest of d's own: the dungeon whose quest it is (unless it is done outside), else the one its
-- giver or turn-in stands in; nil = none. Wings of one instance count as each other's (a step done there is named all the same)
local function wing(name) return name:match("^(.-):") or name:gsub("^Lower ", ""):gsub("^Upper ", "") end
local function stepDungeon(d, id, det)
  local _, name = nil, nil
  if FLT.DungeonQuestById then _, name = FLT.DungeonQuestById(id) end
  -- (taken and turned in inside a wing of the same instance: part of the same visit - Aurius in Stratholme)
  if name and wing(name) == wing(d.name) and insidePlace(det.pickup) and insidePlace(det.turnin) then return nil end
  if name and not doneOutside(id) then return name end
  for _, s in ipairs({ det.pickup or "", det.turnin or "" }) do
    local at = s:match(" inside (.+)$")
    if at and at:sub(1, #wing(d.name)) ~= wing(d.name) then
      for _, o in ipairs(FLT.DUNGEONS or {}) do if at:sub(1, #o.name) == o.name then return o.name end end -- ("... Shadowforge City")
      return at
    end
  end
  return startsInside({ starts = det.pickup }) and name or nil
end

-- the steps of a dungeon: steps (what to do now), inside (quests that start in the dungeon), later (level too low), removed (count),
-- have / want (quests in the log / you can have before you enter), insideStep (quest id -> its next step, done inside the dungeon:
-- the tracker's quest list names it, beta13), after ({ q, dungeon }: quests you only get after a run, of another dungeon when named)
function QP.Steps(d)
  local H = UI.DungeonHelpers
  local steps, inside, later, removed, insideStep, after = {}, {}, {}, 0, {}, {}
  local have, want = 0, 0 -- of the quests you can have before you enter: how many are in your log (beta22, user: "in log 1/7")
  if not (d and H and H.getDungeonQuestStatus) then return steps, inside, later, removed, have, want, insideStep, after end
  local skip = skipped(d)
  local own = {} -- the quests of this dungeon
  for _, q in ipairs(d.quests or {}) do if q.id then own[q.id] = q end end
  -- one step per quest and kind (beta23, user's screenshot 08.12.2026: "Accept: The Wayward Warrior" stood there three times, once
  -- for each dungeon quest it leads to): the later ones only add their quest to the step's list (e.qs)
  local seen = {}
  local function add(e)
    local key = e.kind .. ":" .. tostring(e.id)
    local old = seen[key]
    if old then
      old.qs[#old.qs + 1] = e.q
      -- a lead-in that is a quest of this dungeon itself: the quest, not a step towards another one (still optional)
      if e.main then old.main, old.q = true, e.q end
      old.optional = old.optional or e.optional
      return
    end
    seen[key] = e
    e.qs = { e.q }
    steps[#steps + 1] = e
  end
  local function logOf(id) if H.getQuestLogInfo then return H.getQuestLogInfo({ id = id }) end return false, false end
  local function isDone(id) return FLT.IsQuestDone and FLT:IsQuestDone(id) and true or false end
  for _, q in ipairs(d.quests or {}) do
    local s = H.getDungeonQuestStatus(d, q)
    if skip[q.id] then
      if s == "available" or s == "chain" then removed = removed + 1 end
    elseif s == "inlog" or s == "ready" then have = have + 1; want = want + 1
    elseif s == "available" or s == "chain" then
      local open, goesIn, wait, set, elsewhere = false, false, false, false, nil
      local chain = FLT.QUEST_PREREQ_CHAINS and FLT.QUEST_PREREQ_CHAINS[q.id] or {}
      -- a lead-in nobody took is no longer offered once a required step AFTER it is done or in the log (6.14.0-beta12: after it -
      -- a breadcrumb in the middle of a chain, like Speak with Thun'grim after Trial at the Field of Giants, is still offered), nor
      -- when the other breadcrumb of an exclusive pair (excl) is taken or done (Starfall / To Winterspring!)
      local function passed(i, step)
        if step.optional and own[step.id] and skip[step.id] then return true end -- (taken off the list by you)
        if not step.optional or logOf(step.id) then return false end
        for k = i + 1, #chain do local s2 = chain[k]; if s2.id and not s2.optional and (isDone(s2.id) or logOf(s2.id)) then return true end end
        for _, x in ipairs(step.excl or {}) do if isDone(x) or logOf(x) then return true end end
        return false
      end
      -- a quest of this dungeon comes before it (done in there, not ready yet)
      for _, step in ipairs(chain) do
        if own[step.id] and step.id ~= q.id and not step.optional and not isDone(step.id) and not doneOutside(step.id)
          and not insidePlace(own[step.id].turnin) and not select(2, logOf(step.id)) then wait = true; break end
      end
      -- a step done in another dungeon is ahead: what can be fetched outside until then is still listed, the quest itself waits
      local function detailOf(id) return FLT.QuestStepDetail and FLT.QuestStepDetail(id) or FLT.QUEST_PREREQ_DETAILS and FLT.QUEST_PREREQ_DETAILS[id] or {} end
      local function blocker(step)
        if own[step.id] or step.id == q.id or step.optional or step.id == q.inside or isDone(step.id) or select(2, logOf(step.id)) then return nil end
        return stepDungeon(d, step.id, detailOf(step.id))
      end
      if not wait then for _, step in ipairs(chain) do elsewhere = blocker(step); if elsewhere then break end end end
      for i, step in ipairs(wait and {} or chain) do
        if step.id and step.id ~= q.id and not isDone(step.id) and not passed(i, step) then
          -- a step after an open one only when both can be taken now (par = true)
          if open and not step.par then break end
          local det = detailOf(step.id)
          local inLog, ready = logOf(step.id)
          local e = { id = step.id, name = step.name, q = q, optional = step.optional }
          if not inLog then
            local place, chosen = pickupFor(det)
            e.kind, e.place, e.loc = "accept", place, FLT:QuestLoc(not chosen and step.id or nil, place)
          elseif ready then e.kind, e.place, e.loc = "turnin", det.turnin, FLT:QuestEndLoc(step.id, det.turnin)
          else
            -- 6.14.0-beta9 (user 10.12.2026: "die quest hidden enemies ist ja viel naeher bei mir dran, die sollte ich eigentlich
            -- zuerst machen"): a chain step you are working on goes into the route; beta10 ("Wieso wissen wir nicht wo man die quest
            -- macht?"): at the place of its objective (Data/QuestObjectives.lua, QuestieDB), else where you turn it in
            e.kind, e.text = "do", det.objective
            local o = FLT.QUEST_OBJECTIVE_LOCS and FLT.QUEST_OBJECTIVE_LOCS[step.id]
            if o then e.loc, e.atObjective = { mapID = o[1], x = o[2], y = o[3] }, true
            else e.loc = FLT:QuestEndLoc(step.id, det.turnin); e.atTurnin = e.loc ~= nil end
          end
          -- a step inside the dungeon (taken, turned in or turned in after its objective there): the preparation ends here, the
          -- quest is one you get inside (beta13; before: listed last under the dungeon's name)
          if (e.kind == "do" and insidePlace(det.turnin)) or (e.kind ~= "do" and insidePlace(e.place)) then
            if e.kind == "do" then e.place = det.turnin end
            if not elsewhere then goesIn = true; insideStep[q.id] = e end
            break
          end
          if e.kind == "do" and blocker(step) then break end
          -- the last step is the one done in the dungeon, the quest itself only its turn-in (q.inside): you have all it takes
          if e.kind == "do" and q.inside == step.id then set = true; break end
          -- an optional lead-in nobody took is offered next to the step after it; once taken it is a step like any other
          -- (6.22.0-beta6: also when it is a quest of this dungeon itself - beta4 held the next quest back until it was done, and whoever
          -- was not offered Tabetha's Task never saw Tiara of the Deep)
          if not (step.optional and not inLog) then open = true end
          add(e)
        end
      end
      if wait or elsewhere then after[#after + 1] = { q = q, dungeon = elsewhere }
      elseif set then have = have + 1; want = want + 1
      elseif goesIn then inside[#inside + 1] = q
      elseif open or not startsInside(q) then want = want + 1 end
      if not (open or goesIn or wait or elsewhere or set) then
        if startsInside(q) then inside[#inside + 1] = q
        else
          local place, chosen = startText(q)
          -- a lead-in that is a quest of this dungeon too is gone once this one is taken: the row says so
          local lead
          for i, step in ipairs(chain) do
            if step.optional and own[step.id] and not passed(i, step) and H.getDungeonQuestStatus(d, own[step.id]) == "available" then lead = step.name end
          end
          add({ lead = lead, id = q.id, name = q.name, q = q, kind = "accept", place = place, loc = FLT:QuestLoc(not chosen and q.id or nil, place), main = true })
        end
      end
    elseif s == "unavailable" and H.getUnavailableReason then
      local why, need = H.getUnavailableReason(q)
      if why == "level" then later[#later + 1] = { q = q, level = need } end
    end
  end
  -- 6.22.0-beta5 (user 25.12.2026: "auch optional im prepare quest"): the item that summons an optional boss (the Mallet of Zul'Farrak), until
  -- it is in your bags or bank: its next step, for the quest of that boss (key.prepFor) while that is not done
  for _, k in ipairs(FLT.DUNGEON_KEYS and FLT.DUNGEON_KEYS[d.name] or {}) do
    -- without a quest (prepLevel, 6.22.0-beta7: Lyn the Ignored, the Power Crystals): from that level on
    local q = k.prepFor and own[k.prepFor]
    local s = q and H.getDungeonQuestStatus(d, q)
    local wanted = q and s ~= "completed" and s ~= "ready" and s ~= "unavailable" and not skip[k.prepFor] -- (its quest off the list: it goes along)
      or not k.prepFor and k.prepLevel and (UnitLevel and UnitLevel("player") or 0) >= k.prepLevel
    if wanted and FLT.KeyDone and not FLT.KeyDone(k) then
      if skip["item" .. k.item] then removed = removed + 1
      else
        local e = { id = -k.item, name = k.name, q = q, qs = q and { q } or {}, kind = "get", optional = true, key = k }
        if k.all then -- all colours in one row, with what you have
          local parts = {}
          for _, st in ipairs(k.steps or {}) do
            local ok, n = FLT.KeyStepDone(st)
            if st.items then parts[#parts + 1] = (ok and "|cff66f080" or "") .. (FLT.Name and FLT.Name(st.name) or st.name) .. " " .. n .. " / " .. (st.count or 1) .. (ok and "|r" or "") end
          end
          e.place, e.text, e.noTarget, e.noMap = k.place, table.concat(parts, "\n"), true, true
          local m = k.zone and FLT.FindMapID and FLT:FindMapID(k.zone)
          e.loc = m and { mapID = m, x = 50, y = 50 } or nil -- (only for its place in the route: they lie everywhere there)
          steps[#steps + 1] = e
        else
          for _, st in ipairs(k.steps or {}) do
            if st.items and FLT.KeyStepDone(st) then
              e.got = e.got or {}; e.got[#e.got + 1] = st.name -- (6.22.0-beta8, user 25.12.2026: with the Sacred Mallet it looked as if nothing was done)
            elseif st.items then
              e.name, e.place, e.text, e.noTarget = st.name, st.pickup, st.objective, st.noTarget
              e.loc = st.map and { mapID = st.map.mapID, x = st.map.x, y = st.map.y, label = st.pickup } or FLT:QuestLoc(nil, st.pickup)
              steps[#steps + 1] = e
              break
            end
          end
        end
      end
    end
  end
  table.sort(later, function(a, b) return (a.level or 0) < (b.level or 0) end)
  return steps, inside, later, removed, have, want, insideStep, after
end

-- where the player is: mapID, x, y (0-100), continent
local function continentOf(mapID)
  local guard = 0
  while mapID and C_Map and C_Map.GetMapInfo and guard < 6 do
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    if not (ok and info) then return nil end
    if info.mapType == 2 then return mapID end
    mapID = info.parentMapID; guard = guard + 1
  end
end
local function me()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local m = plain(C_Map.GetBestMapForUnit("player"))
  local x, y
  if m and C_Map.GetPlayerMapPosition then
    local ok, p = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if ok and p and p.GetXY then x, y = p:GetXY(); x, y = plain(x), plain(y) end
  end
  return m, x and x * 100 or nil, y and y * 100 or nil, continentOf(m)
end
local function mapName(mapID)
  if not (C_Map and C_Map.GetMapInfo) then return "?" end
  local ok, info = pcall(C_Map.GetMapInfo, mapID)
  return ok and info and plain(info.name) or "?"
end

-- the route: steps in the order to do them, with a "zone" field (mapID, or false = no place)
function QP.Route(steps, myMap, mx, my, myCont)
  local here, zones, noPlace = {}, {}, {}
  local placed = {}
  for _, e in ipairs(steps) do
    local m = e.loc and e.loc.mapID
    if not m then noPlace[#noPlace + 1] = e
    else placed[#placed + 1] = e
      if m == myMap then here[#here + 1] = e else zones[m] = zones[m] or {}; table.insert(zones[m], e) end
    end
  end
  local out = {}
  -- 6.14.0-beta9: with world positions the zones follow the distance - next comes the zone whose nearest step is closest to where
  -- you are (at first your position, then the last step), inside it the nearest step again (before: your zone, then the zone with
  -- the most steps - Thunder Bluff before Orgrimmar although you stood next to Orgrimmar)
  local cc, cx, cy = wpos(myMap, mx, my)
  local world = cc ~= nil
  if world then for _, e in ipairs(placed) do e._c, e._x, e._y = wpos(e.loc.mapID, e.loc.x, e.loc.y); if not e._c then world = false end end end
  if world then
    local left = {}
    for _, e in ipairs(placed) do local m = e.loc.mapID; left[m] = left[m] or {}; table.insert(left[m], e) end
    local function dist(e) return (e._c == cc and 0 or 1e12) + (e._x - cx) ^ 2 + (e._y - cy) ^ 2 end
    while next(left) do
      local bz, bd
      for m, list in pairs(left) do
        for _, e in ipairs(list) do local dd = dist(e); if not bd or dd < bd or (dd == bd and m < bz) then bz, bd = m, dd end end
      end
      local list = left[bz]; left[bz] = nil
      while #list > 0 do
        local bi, bdd
        for i, e in ipairs(list) do local dd = dist(e); if not bdd or dd < bdd then bi, bdd = i, dd end end
        local e = table.remove(list, bi)
        e.zone = bz; out[#out + 1] = e
        cc, cx, cy = e._c, e._x, e._y
      end
    end
    here, zones = {}, {}
  end
  -- my zone: the nearest step, then the nearest from there
  local x, y = mx or 50, my or 50
  while #here > 0 do
    local best, bd
    for i, e in ipairs(here) do
      local dx, dy = (e.loc.x or 50) - x, (e.loc.y or 50) - y
      local dd = dx * dx + dy * dy
      if not bd or dd < bd then best, bd = i, dd end
    end
    local e = table.remove(here, best)
    e.zone, e.dist = myMap, math.sqrt(bd)
    x, y = e.loc.x or x, e.loc.y or y
    out[#out + 1] = e
  end
  -- the other zones: my continent first, the zone with the most steps first; inside a zone along the map (north to south)
  local order = {}
  for m, list in pairs(zones) do order[#order + 1] = { m = m, list = list, near = (continentOf and myCont and continentOf(m) == myCont) and 0 or 1 } end
  table.sort(order, function(a, b)
    if a.near ~= b.near then return a.near < b.near end
    if #a.list ~= #b.list then return #a.list > #b.list end
    return a.m < b.m
  end)
  for _, z in ipairs(order) do
    table.sort(z.list, function(a, b) if (a.loc.y or 0) ~= (b.loc.y or 0) then return (a.loc.y or 0) < (b.loc.y or 0) end return (a.id or 0) < (b.id or 0) end)
    for _, e in ipairs(z.list) do e.zone = z.m; out[#out + 1] = e end
  end
  -- a chain step you are working on (in your log, no place of ours): under its own head, before the steps without a place
  for _, e in ipairs(noPlace) do if e.kind == "do" then e.zone = "log"; out[#out + 1] = e end end
  for _, e in ipairs(noPlace) do if e.kind ~= "do" then e.zone = false; out[#out + 1] = e end end
  return out
end

local function logCount()
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then local _, n = C_QuestLog.GetNumQuestLogEntries(); return plain(n) or 0 end
  if GetNumQuestLogEntries then local _, n = GetNumQuestLogEntries(); return plain(n) or 0 end
  return 0
end

local KIND = {
  accept = { "Interface\\GossipFrame\\AvailableQuestIcon", "Accept: %s" },
  turnin = { "Interface\\GossipFrame\\ActiveQuestIcon", "Turn in: %s" },
  get = { "Interface\\GossipFrame\\AvailableQuestIcon", "Get: %s" },
  ["do"] = { "Interface\\GossipFrame\\IncompleteQuestIcon", "Do: %s" },
}
local function N(s) return s end
N"Accept: %s"; N"Turn in: %s"; N"Do: %s"; N"Get: %s" -- (translated where they are shown)

-- who to target at a step: the name before the zone ("Trenton Lighthammer, Tanaris (51.4, 28.8)"); nil for a "do" step / no name
function QP.Who(e)
  if not e or e.kind == "do" or e.noTarget or type(e.place) ~= "string" then return nil end
  local who = e.place:match("^(.-), ")
  if not who or who == "" then return nil end
  return FLT.Name and FLT.Name(who) or who
end
-- "Target" (beta22, user 08.12.2026: "einen button der den questgeber ins target nimmt und ein gelben marker gibt"): targeting and
-- marking are protected, so ONE secure button lies over the row's star while the mouse is on it (placed by screen position, never
-- anchored to the list or a child of it - the window stays free to move and close in combat; before combat it goes away)
local over
local function overTarget(fake)
  if (InCombatLockdown and InCombatLockdown()) or not fake.who then return end
  if not over then
    over = CreateFrame("Button", "OneForAllQuestPrepTarget", UIParent, "SecureActionButtonTemplate"); over:Hide()
    over:RegisterForClicks("AnyUp", "AnyDown") -- the game's "cast on key down" setting needs both
    over:SetAttribute("type1", "macro")
    local hl = over:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0.3, 0.25)
    over:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(string.format(L["Target: %s"], self.who or ""), 1, 0.82, 0.2)
      if not self.noGiver then GameTooltip:AddLine(L["Targets the quest giver when it is near you and gives it the yellow star."], 0.9, 0.9, 0.9, true) end; GameTooltip:Show()
    end)
    over:SetScript("OnLeave", function(self) GameTooltip:Hide(); if not (InCombatLockdown and InCombatLockdown()) then self:Hide() end end)
    if UI.CombatDetach then UI.CombatDetach(over, function() over:Hide() end) end
  end
  local l, b, w, h = fake:GetLeft(), fake:GetBottom(), fake:GetWidth(), fake:GetHeight()
  if not (l and b and w and h) then return end
  local k = (fake:GetEffectiveScale() or 1) / (over:GetEffectiveScale() or 1)
  over:ClearAllPoints(); over:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * k, b * k); over:SetSize(w * k, h * k)
  over:SetFrameStrata("FULLSCREEN_DIALOG")
  over.noGiver = fake.noGiver
  if over.who ~= fake.who then
    over.who = fake.who
    -- (/cleartarget first: without the quest giver near you nothing is targeted, so the star never lands on something else)
    over:SetAttribute("macrotext1", "/cleartarget\n/targetexact " .. fake.who .. "\n/targetmarker 1")
  end
  over:Show()
end
QP._over = function() return over end -- tests

-- 6.14.0-beta11 (user 10.12.2026: "besser waere es wenn es so wie im questlog dran stehen wuerde oder zusaetzlich.. - 0/1
-- Lieutnants Insignia"): the progress lines of a quest in your log, written as the quest log writes them ("- 0/1 Lieutenant's
-- Insignia"; the game gives "Lieutenant's Insignia: 0/1"), done ones green
function QP.Progress(id)
  local TQ = FLT.TrackerQuests
  local list = TQ and TQ.Objectives and TQ.Objectives(id) or {}
  local out = {}
  for _, o in ipairs(list) do
    local text = o[1]
    local name, n = text:match("^(.-):%s*(%d+%s*/%s*%d+)$")
    if name and name ~= "" then text = n .. " " .. name end
    out[#out + 1] = (o[2] and "|cff40c040" or "|cffe8e0c8") .. "- " .. text .. "|r"
  end
  return #out > 0 and table.concat(out, "\n") or nil
end

local function forNames(e)
  local names = {}
  for _, q in ipairs(e.qs or { e.q }) do names[#names + 1] = FLT.Name and FLT.Name(q.name) or q.name end
  return table.concat(names, ", ")
end

local refresh
local function row(i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, frame.child)
  r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
  r.num = FLT.NewFS(r, nil, "OVERLAY", "GameFontDisableSmall"); r.num:SetPoint("TOPLEFT", 3, -5); r.num:SetWidth(16); r.num:SetJustifyH("RIGHT")
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(14, 14); r.icon:SetPoint("TOPLEFT", 22, -4)
  r.title = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.title:SetPoint("TOPLEFT", 40, -4)
  r.title:SetPoint("RIGHT", -22, 0); r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
  r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlightSmall"); r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
  r.sub:SetJustifyH("LEFT"); r.sub:SetSpacing(2)
  r.x = CreateFrame("Button", nil, r); r.x:SetSize(14, 14); r.x:SetPoint("TOPRIGHT", -3, -4)
  r.x.t = FLT.NewFS(r.x, nil, "OVERLAY", "GameFontDisableSmall"); r.x.t:SetPoint("CENTER"); r.x.t:SetText("x")
  r.x:SetScript("OnEnter", function(self)
    self.t:SetTextColor(1, 0.4, 0.4)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); local e = self:GetParent().e; GameTooltip:AddLine(e and e.key and L["Take this step off the list"] or L["Take this quest off the list"], 1, 1, 1); GameTooltip:Show()
  end)
  r.x:SetScript("OnLeave", function(self) self.t:SetTextColor(0.5, 0.5, 0.5); GameTooltip:Hide() end)
  r.x:SetScript("OnClick", function(self)
    local e = self:GetParent().e
    if e and dungeonNow and e.key then skipped(dungeonNow, true)["item" .. e.key.item] = true; refresh()
    elseif e and dungeonNow then
      local skip = skipped(dungeonNow, true)
      local own = false
      for _, q in ipairs(dungeonNow.quests or {}) do if q.id == e.id then own = true; skip[e.id] = true end end
      for _, q in ipairs(e.qs or { e.q }) do
        -- (a quest of the dungeon that is only a lead-in to another one: that one stays)
        local lead = false
        if own and q.id ~= e.id then
          for _, s in ipairs(FLT.QUEST_PREREQ_CHAINS and FLT.QUEST_PREREQ_CHAINS[q.id] or {}) do if s.id == e.id and s.optional then lead = true end end
        end
        if not lead then skip[q.id] = true end
      end
      refresh()
    end
  end)
  -- "Map" instead of the coordinates in the text, and "Target" (the star), left of the x
  r.map = CreateFrame("Button", nil, r); r.map:SetSize(18, 18); r.map:SetPoint("TOPRIGHT", -22, -2)
  r.map.icon = r.map:CreateTexture(nil, "ARTWORK"); r.map.icon:SetAllPoints(); FLT.SetTex(r.map.icon, UI.ASSET_ROOT .. "icon_map")
  r.map:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  r.map:SetScript("OnClick", function(self) local e = self:GetParent().e; if e and e.loc and FLT.ShowOnMap then FLT:ShowOnMap(e.loc) end end)
  r.map:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Map"], 1, 0.82, 0.2)
    local e = self:GetParent().e
    GameTooltip:AddLine(e and e.atObjective and L["Click: show where the objective is"] or e and e.atTurnin and L["Click: show where you turn it in"]
      or L["Click: show the place on the map"], 0.9, 0.9, 0.9); GameTooltip:Show()
  end)
  r.map:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- a step you are working on: opens it in the quest log, where the game shows where to go (beta28, user 08.12.2026)
  r.log = CreateFrame("Button", nil, r); r.log:SetSize(18, 18); r.log:SetPoint("TOPRIGHT", -22, -2)
  r.log.icon = r.log:CreateTexture(nil, "ARTWORK"); r.log.icon:SetAllPoints(); r.log.icon:SetTexture("Interface\\QuestFrame\\UI-QuestLog-BookIcon")
  r.log:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  r.log:SetScript("OnClick", function(self)
    local e = self:GetParent().e
    if e and FLT.OpenQuestInLog then FLT.OpenQuestInLog(e.id, FLT.Name and FLT.Name(e.name) or e.name) end
  end)
  r.log:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Open in quest log"], 1, 0.82, 0.2); GameTooltip:Show()
  end)
  r.log:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.tgt = CreateFrame("Button", nil, r); r.tgt:SetSize(18, 18); r.tgt:SetPoint("RIGHT", r.map, "LEFT", -4, 0)
  r.tgt.icon = r.tgt:CreateTexture(nil, "ARTWORK"); r.tgt.icon:SetPoint("TOPLEFT", 2, -2); r.tgt.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  r.tgt.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
  r.tgt:SetScript("OnEnter", function(self)
    overTarget(self)
    if InCombatLockdown and InCombatLockdown() then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Not in combat"], 1, 0.4, 0.4); GameTooltip:Show()
    end
  end)
  r.tgt:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0.3, 0.06)
  -- a click opens the quest in OneForAll (beta24, user 08.12.2026: "der klick auf die quest sollte unser addon bei der quest oeffnen")
  r:SetScript("OnClick", function(self)
    local e = self.e
    if e and dungeonNow and UI.OpenDungeon and e.key then UI.OpenDungeon(dungeonNow, nil, "key")
    elseif e and dungeonNow and UI.OpenDungeon then UI.OpenDungeon(dungeonNow, nil, "quests", e.q.id) end
  end)
  r:SetScript("OnEnter", function(self)
    local e = self.e
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(FLT.Name and FLT.Name(e.name) or e.name, 1, 0.82, 0.2)
    if not e.main and forNames(e) ~= "" then GameTooltip:AddLine(string.format(L["A step towards: %s"], forNames(e)), 0.8, 0.8, 0.8, true) end
    if e.key then
      GameTooltip:AddLine(string.format(L["Optional: summons %s"], FLT.Name and FLT.Name(e.key.summons) or e.key.summons), 0.6, 0.85, 1, true)
      GameTooltip:AddLine(L["Click: show all steps"], 0.6, 0.6, 0.6)
    else GameTooltip:AddLine(L["Click: open the quest in OneForAll"], 0.6, 0.6, 0.6) end
    if e.optional and not e.key and e.kind == "accept" then GameTooltip:AddLine(L["Optional: a lead-in. You can take the next step without it."], 0.6, 0.85, 1, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

refresh = function()
  if not (frame and frame:IsShown() and dungeonNow) then return end
  local d = dungeonNow
  frame.title:SetText(string.format(L["Quest preparation: %s"], FLT.DungeonName and FLT.DungeonName(d.name) or d.name))
  local steps, inside, later, removed, inLog, want, _, after = QP.Steps(d)
  frame.inlog:SetText(string.format(L["In your log: %d / %d"], inLog, want))
  local myMap, mx, my, myCont = me()
  local route = QP.Route(steps, myMap, mx, my, myCont)
  local w = W - 44
  local y, i, n, lastZone = 0, 0, 0, nil
  local function header(text)
    i = i + 1
    local r = row(i)
    r.e = nil; r.bg:SetColorTexture(0, 0, 0, 0)
    r.num:SetText(""); r.icon:Hide(); r.x:Hide(); r.sub:Hide(); r.map:Hide(); r.tgt:Hide(); r.log:Hide(); if r.new then r.new:Hide() end
    r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", 4, -4); r.title:SetPoint("RIGHT", -4, 0)
    r.title:SetText(text); r.title:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    r:EnableMouse(false)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetSize(w, 20); r:Show()
    y = y + 20
  end
  for _, e in ipairs(route) do
    if e.zone ~= lastZone then
      lastZone = e.zone
      header(e.zone == false and L["Without a place on the map"] or e.zone == "log" and L["In your quest log (chain)"]
        or ((e.zone == myMap and (L["Here"] .. ": ") or "") .. mapName(e.zone)))
    end
    i = i + 1; n = n + 1
    local r = row(i)
    local k = KIND[e.kind]
    r.e = e; r.bg:SetColorTexture(1, 1, 1, 0.045); r:EnableMouse(true)
    r.num:SetText(n .. "."); r.icon:SetTexture(k[1]); r.icon:Show(); r.x:Show()
    r.tgt.who, r.tgt.noGiver = QP.Who(e), e.kind == "get"
    local map = e.loc ~= nil and not e.noMap
    local log = e.kind == "do"
    r.log:SetShown(log); r.log:ClearAllPoints(); r.log:SetPoint("TOPRIGHT", map and -44 or -22, -2)
    r.map:SetShown(map); r.tgt:SetShown(r.tgt.who ~= nil)
    r.tgt:ClearAllPoints(); r.tgt:SetPoint("TOPRIGHT", map and -44 or -22, -2)
    r.title:ClearAllPoints(); r.title:SetPoint("TOPLEFT", 40, -4); r.title:SetPoint("RIGHT", -22 - (map and 22 or 0) - ((r.tgt.who or log) and 22 or 0), 0)
    r.title:SetText(string.format(L[k[2]], FLT.Name and FLT.Name(e.name) or e.name) .. (e.optional and (" |cff99d9ff(" .. L["optional"] .. ")|r") or ""))
    r.title:SetTextColor(0.95, 0.92, 0.82)
    local sub = e.kind == "do" and (e.text and (FLT.Name and FLT.Name(e.text) or e.text)) or (e.place and (FLT.PlaceText and FLT.PlaceText(e.place) or e.place))
    if e.kind == "do" then local pr = QP.Progress(e.id); if pr then sub = pr .. (sub and ("\n" .. sub) or "") end end
    if e.kind == "get" then sub = sub:gsub("%s*%([%d%.]+, [%d%.]+%)$", "") .. "\n" .. (FLT.Name and FLT.Name(e.text) or e.text)
      for k = #(e.got or {}), 1, -1 do -- the steps done, on top with a green tick
        sub = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13|t |cff66f080" .. (FLT.Name and FLT.Name(e.got[k]) or e.got[k]) .. "|r\n" .. sub
      end
    elseif sub and e.loc and e.kind ~= "do" then sub = sub:gsub("%s*%(%-?[%d%.]+, %-?[%d%.]+%)$", "") end -- the Map button shows the place
    if e.lead then sub = (sub and (sub .. "\n") or "") .. "|cff99d9ff" .. string.format(L["Take %s first: it is gone once you have this quest."], FLT.Name and FLT.Name(e.lead) or e.lead) .. "|r" end
    if not e.main and forNames(e) ~= "" then sub = (sub and (sub .. "\n") or "") .. "|cff808080" .. string.format(L["for: %s"], forNames(e)) .. "|r" end
    if e.kind == "get" and not r.new then r.new = UI.NewMark(r, string.format(L["New in OneForAll %s."], "6.22.0")); r.new:SetPoint("BOTTOMRIGHT", -4, 4) end
    if r.new then r.new:SetShown(e.kind == "get") end
    r.sub:SetWidth(w - 46 - (e.kind == "get" and map and 40 or 0)); -- (a long text not under the buttons)
    r.sub:SetText(sub or ""); r.sub:SetShown(sub ~= nil and sub ~= ""); r.sub:SetTextColor(0.72, 0.72, 0.72)
    local h = 22 + ((sub and sub ~= "") and ((r.sub:GetStringHeight() or 12) + 4) or 0)
    r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetSize(w, h); r:Show()
    y = y + h + 4
  end
  for k = i + 1, #rows do rows[k]:Hide() end
  frame.child:SetHeight(math.max(1, y))
  -- the foot: quest log, what starts inside, what comes with a higher level, removed quests
  local foot = {}
  local have, need = logCount(), 0
  for _, e in ipairs(steps) do if e.kind == "accept" and e.main and not e.optional then need = need + 1 end end
  need = need + #inside
  foot[#foot + 1] = string.format(L["Quest log: %d / %d"], have, LOG_MAX)
    .. ((have + need > LOG_MAX) and ("  |cffff6060" .. string.format(L["%d places short for all quests"], have + need - LOG_MAX) .. "|r") or "")
  if #inside > 0 then
    local names = {}
    for _, q in ipairs(inside) do names[#names + 1] = FLT.Name and FLT.Name(q.name) or q.name end
    foot[#foot + 1] = "|cff66ccff" .. L["Start inside the dungeon:"] .. "|r " .. table.concat(names, ", ")
  end
  if #after > 0 then
    local names = {}
    for _, a in ipairs(after) do
      names[#names + 1] = (FLT.Name and FLT.Name(a.q.name) or a.q.name) .. (a.dungeon and (" (" .. (FLT.DungeonName and FLT.DungeonName(a.dungeon) or a.dungeon) .. ")") or "")
    end
    foot[#foot + 1] = "|cffc8b48c" .. L["After a run:"] .. "|r " .. table.concat(names, ", ")
  end
  if #later > 0 then
    local names = {}
    for k = 1, math.min(4, #later) do names[#names + 1] = (FLT.Name and FLT.Name(later[k].q.name) or later[k].q.name) .. " (" .. tostring(later[k].level) .. ")" end
    foot[#foot + 1] = "|cff909090" .. L["With a higher level:"] .. " " .. table.concat(names, ", ") .. (#later > 4 and " ..." or "") .. "|r"
  end
  frame.foot:SetText(table.concat(foot, "\n"))
  frame.empty:SetShown(n == 0)
  frame.rebuild:SetShown(removed > 0)
  if removed > 0 then frame.rebuild:SetLabel(string.format(L["Rebuild list (%d removed)"], removed)) end
  local footH = (frame.foot:GetStringHeight() or 14) + (removed > 0 and 30 or 0) + 14
  frame.scroll:ClearAllPoints(); frame.scroll:SetPoint("TOPLEFT", 12, -60); frame.scroll:SetPoint("BOTTOMRIGHT", -30, footH + 4)
  local fh = math.max(150, math.min(MAX_H, y + 68 + footH + (n == 0 and 40 or 0)))
  frame:SetHeight(fh)
  -- the scroll bar only while there is something to scroll (user 08.12.2026: "ein scrollbalken aber man kann nicht scrollen")
  local scrolls = y - 4 > fh - 64 - footH
  local bar = frame.scroll.ScrollBar
  if type(bar) == "table" and bar.SetShown then bar:SetShown(scrolls) end
  if not scrolls and frame.scroll.SetVerticalScroll then frame.scroll:SetVerticalScroll(0) end
end
QP._refresh = function() refresh() end -- tests

local due
local function soon()
  if due or not (C_Timer and C_Timer.After) then return end
  due = true
  C_Timer.After(0.5, function() due = nil; refresh() end)
end

local function create()
  frame = CreateFrame("Frame", "OneForAllQuestPrep", UIParent)
  frame:SetSize(W, 300); frame:SetFrameStrata("FULLSCREEN"); frame:SetClampedToScreen(true)
  frame:SetMovable(true); frame:EnableMouse(true); frame:RegisterForDrag("LeftButton")
  local pos = OneForAllDB and OneForAllDB.questPrepPos
  if type(pos) == "table" then frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else frame:SetPoint("LEFT", 60, 0) end
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    if type(OneForAllDB) == "table" then OneForAllDB.questPrepPos = { p, rp, x, y } end
  end)
  UI.FramedPanel(frame)
  for _, t in ipairs(UI.OrnateFrame(frame, frame, 16, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
  local close = UI.CloseButton(frame); close:SetPoint("TOPRIGHT", -12, -12)
  frame.title = FLT.NewFS(frame, nil, "OVERLAY", "GameFontNormal"); frame.title:SetPoint("TOPLEFT", 18, -15)
  frame.title:SetPoint("RIGHT", -40, 0); frame.title:SetJustifyH("LEFT"); frame.title:SetWordWrap(false)
  frame.title:SetTextColor(FLT.TextC(GOLD[1], GOLD[2], GOLD[3]))
  local sf = FLT.SkinBlizz(CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate"))
  frame.inlog = FLT.NewFS(frame, nil, "OVERLAY", "GameFontHighlightSmall"); frame.inlog:SetPoint("TOPLEFT", 18, -38)
  frame.inlog:SetTextColor(0.75, 0.75, 0.75)
  sf:SetPoint("TOPLEFT", 12, -60); sf:SetPoint("BOTTOMRIGHT", -30, 60)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(W - 44, 1); sf:SetScrollChild(child)
  frame.scroll, frame.child = sf, child
  frame.empty = FLT.NewFS(frame, nil, "OVERLAY", "GameFontHighlightSmall"); frame.empty:SetPoint("TOPLEFT", 18, -66)
  frame.empty:SetPoint("RIGHT", -18, 0); frame.empty:SetJustifyH("LEFT")
  frame.empty:SetText(L["Nothing left to fetch: you have every quest of this dungeon you can take before you enter."])
  frame.foot = FLT.NewFS(frame, nil, "OVERLAY", "GameFontHighlightSmall"); frame.foot:SetPoint("BOTTOMLEFT", 18, 14)
  frame.foot:SetPoint("RIGHT", -18, 0); frame.foot:SetJustifyH("LEFT"); frame.foot:SetSpacing(3)
  frame.rebuild = UI.GoldButton(frame, L["Rebuild list (%d removed)"], 200, 22, nil, 11)
  frame.rebuild:SetPoint("BOTTOMLEFT", frame.foot, "TOPLEFT", -2, 8)
  frame.rebuild:SetScript("OnClick", function()
    if dungeonNow and type(OneForAllCharDB) == "table" and type(OneForAllCharDB.questPrepSkip) == "table" then OneForAllCharDB.questPrepSkip[dungeonNow.key] = nil end
    refresh()
  end)
  -- alive only while it shows: the quest log, the zone, and every 5 seconds where you stand (the order follows you)
  local ev = CreateFrame("Frame", nil, frame)
  -- made to get ready BEFORE the dungeon: it closes when you enter one (beta25, user 08.12.2026)
  ev:SetScript("OnEvent", function()
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    if inside and (kind == "party" or kind == "raid") then frame:Hide() else soon() end
  end)
  local ticker
  frame:SetScript("OnShow", function()
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED" }) do pcall(ev.RegisterEvent, ev, e) end
    if C_Timer and C_Timer.NewTicker and not ticker then
      local lm, lx, ly
      ticker = C_Timer.NewTicker(5, function()
        if not frame:IsShown() then return end
        local m, x, y = me()
        x, y = x and math.floor(x + 0.5), y and math.floor(y + 0.5)
        if m ~= lm or x ~= lx or y ~= ly then lm, lx, ly = m, x, y; refresh() end -- (only when you moved)
      end)
    end
  end)
  frame:SetScript("OnHide", function()
    if over and not (InCombatLockdown and InCombatLockdown()) then over:Hide() end
    ev:UnregisterAllEvents()
    if ticker then ticker:Cancel(); ticker = nil end
  end)
  frame:Hide()
end

-- opens the list for a dungeon (again on the same dungeon: closes it)
function QP.Open(d)
  if not d then return end
  if not frame then create() end
  if frame:IsShown() and dungeonNow == d then frame:Hide(); return end
  dungeonNow = d
  frame:Show(); refresh()
end
QP._frame = function() return frame end -- tests
