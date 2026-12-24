local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

-- Vendors that sell recipes you do not know (6.21.0-beta2, user 23.12.2026; Discord wolf.prints 11 + petrovafired 8 votes): a scroll icon
-- on the zone map (QoL "lmRecipes", drawn by MapLandmarks.lua) and a chat line when you come close (QoL "recipeAlert"). Both off.
-- Counted: recipes of your professions whose window was opened once with this character (else nobody knows what you know), of your
-- side, not known, not in your bags or bank, not for another specialization, sold for money (no Merchant's Favor recipes - they have
-- their own page - and no centaur tokens). Vendors and places: src.v of Data/Professions.
-- Lean: the list is made anew at most every 10 s while the map asks for it; the alert looks every 2 s, only in a zone with such a
-- vendor.
local MR = {}
FLT.MapRecipes = MR
local ALERT_YD = 60

local function Q(key) return FLT.QoL and FLT.QoL.Get(key) end
local function now() return GetTime and GetTime() or 0 end
local function secret(...) return FLT.IsSecret and FLT.IsSecret(...) end

-- the Winter Veil vendors, only there for the holiday (15 December - 5 January)
local WINTER = { [13420] = true, [13429] = true, [13432] = true, [13433] = true, [13435] = true }
local function winter() local d = date and tonumber(date("%m%d")); return d and (d >= 1215 or d <= 105) or false end

local byMap, builtAt
local function learnAt(r) return r.req or math.max(1, (r.y or 0) - 50) end
local function build()
  local out, seen = {}, {}
  local fac = UnitFactionGroup and UnitFactionGroup("player")
  local side = fac == "Horde" and "H" or fac == "Alliance" and "A" or nil
  local xmas = winter()
  local SU = FLT.SkillUp
  local token = SU and SU.TOKEN_VENDORS or {}
  local count = (C_Item and C_Item.GetItemCount) or GetItemCount
  for _, p in ipairs(FLT.MyProfessions and FLT.MyProfessions() or {}) do
    local prof, skill = FLT.SkillKey and FLT.SkillKey(p[1]) or p[1], p[2] or 0
    local list = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
    local state = list and FLT.GetProfessionState and FLT.GetProfessionState(prof)
    if state and state.scanned then
      for _, r in ipairs(list) do
        local v = r.src and r.src.v
        if v and not r.fav and not state.known[r.s] and (not side or not r.side or r.side == side)
          and not (IsPlayerSpell and IsPlayerSpell(r.s)) and not (r.ri and count and (count(r.ri, true) or 0) > 0) then
          local sp, _, have
          if FLT.RecipeSpec then sp, _, have = FLT.RecipeSpec(prof, r) end
          if not sp or have then
            for _, s in ipairs(v) do
              if s[4] and s[5] and s[6] and (not side or not s.fac or s.fac == side or s.fac == "AH") and not token[s[1]] and (xmas or not WINTER[s[1]]) then
                local key = s[4] .. ":" .. s[1]
                local e = seen[key]
                if not e then
                  e = { kind = "recipe", mapID = s[4], x = s[5], y = s[6], npc = s[1], name = s[2], recipes = {} }
                  seen[key] = e
                  out[s[4]] = out[s[4]] or {}
                  table.insert(out[s[4]], e)
                end
                local ok = skill >= learnAt(r) and (not (SU and SU.HasRep) or not r.ri or SU.HasRep(r.ri))
                e.ok = e.ok or ok
                e.recipes[#e.recipes + 1] = { prof = prof, r = r, ok = ok, at = learnAt(r) }
              end
            end
          end
        end
      end
    end
  end
  for _, e in pairs(seen) do
    table.sort(e.recipes, function(a, b)
      if a.ok ~= b.ok then return a.ok end
      if a.at ~= b.at then return a.at < b.at end
      return a.r.s < b.r.s
    end)
  end
  return out
end
-- the vendors of a map (nil: none); maxAge = how old the list may be (seconds)
function MR.For(mapID, maxAge)
  if not byMap or now() - builtAt > (maxAge or 10) then byMap, builtAt = build(), now() end
  return byMap[mapID]
end
function MR.Forget() byMap = nil end

local function recipeName(r) return FLT.ItemName and r.ri and FLT.ItemName(r.ri, r.rn or r.n) or r.rn or r.n or "?" end
local function vendorName(e) return FLT.Name and FLT.Name(e.name) or e.name end
-- the pin's tooltip (its owner is set by MapLandmarks.lua)
function MR.Tip(tt, e)
  tt:AddLine(vendorName(e), 1, 0.82, 0.2)
  tt:AddLine(L["Sells recipes you do not know:"], 0.8, 0.8, 0.8)
  for i, x in ipairs(e.recipes) do
    if i > 12 then tt:AddLine(string.format(L["... and %d more"], #e.recipes - 12), 0.6, 0.6, 0.6); break end
    local rep = FLT.RecipeRepText and FLT.RecipeRepText(x.r.ri)
    tt:AddDoubleLine(recipeName(x.r) .. (rep and ("  |cff9d9d9d" .. rep .. "|r") or ""), L[x.prof] .. " " .. x.at,
      x.ok and 1 or 0.6, x.ok and 1 or 0.6, x.ok and 1 or 0.6, x.ok and 0.45 or 1, x.ok and 1 or 0.35, x.ok and 0.45 or 0.35)
  end
end

-- the chat line near a vendor: once per vendor and session, only for recipes you can learn now
local told, ticker = {}, nil
local function near()
  if UnitOnTaxi and UnitOnTaxi("player") then return end
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = mapID and MR.For(mapID, 60)
  local pos = list and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
  if not (pos and pos.x) or secret(pos.x, pos.y) then return end
  local LM = FLT.MapLandmarks
  local sz = LM and LM.MapYards and LM.MapYards(mapID)
  for _, e in ipairs(list) do
    if e.ok and not told[e.npc] then
      local dx, dy = e.x / 100 - pos.x, e.y / 100 - pos.y
      local d = sz and ((dx * sz[1]) ^ 2 + (dy * sz[2]) ^ 2) or ((dx * 100) ^ 2 + (dy * 100) ^ 2) * 2500 -- (no size: 1 % = 50 yards)
      if d <= ALERT_YD * ALERT_YD then
        local names, more = {}, 0
        for _, x in ipairs(e.recipes) do
          if x.ok then
            if #names < 3 then names[#names + 1] = "|cffffd100" .. recipeName(x.r) .. "|r" else more = more + 1 end
          end
        end
        told[e.npc] = true
        if #names > 0 and FLT.Msg then
          FLT.Msg(string.format(L["Recipes you can learn nearby: %s sells %s"], vendorName(e), table.concat(names, ", "))
            .. (more > 0 and (" " .. string.format(L["... and %d more"], more)) or ""))
        end
      end
    end
  end
end
local function setup()
  local want = false
  if Q("recipeAlert") and not (IsInInstance and IsInInstance()) then
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    want = mapID and MR.For(mapID, 60) and true or false
  end
  if want and not ticker and C_Timer and C_Timer.NewTicker then
    ticker = C_Timer.NewTicker(2, function() if FLT.SafeCall then FLT.SafeCall("MapRecipes", near) else near() end end)
  elseif not want and ticker then ticker:Cancel(); ticker = nil end
end
MR._near, MR._setup, MR._told = near, setup, told -- tests

-- a recipe learned from a scroll or trainer with the profession window closed: known from now on (the next opening reads all anew)
local function learned(id)
  if type(id) ~= "number" or secret(id) then return end
  for prof, list in pairs(FLT.PROFESSION_RECIPES or {}) do
    for _, r in ipairs(list) do
      if r.s == id then
        local state = FLT.GetProfessionState and FLT.GetProfessionState(prof)
        if state and state.scanned then state.known[id] = true end
        MR.Forget(); return
      end
    end
  end
end
MR._learned = learned

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "NEW_RECIPE_LEARNED")
local pending = false
local function soon()
  if pending then return end
  pending = true
  C_Timer.After(2, function() pending = false; if FLT.SafeCall then FLT.SafeCall("MapRecipes", setup) else setup() end end) -- (the map follows a moment later)
end
local function listen()
  for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "TRADE_SKILL_CLOSE" }) do -- (closed: a profession may have been read for the first time)
    if Q("recipeAlert") then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
  end
end
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(_, event, id)
  if event == "NEW_RECIPE_LEARNED" then learned(id) return end
  if event == "PLAYER_ENTERING_WORLD" then listen()
  elseif event == "TRADE_SKILL_CLOSE" then MR.Forget() end
  if Q("recipeAlert") or ticker then soon() end
end)
if FLT.QoL and FLT.QoL.On then FLT.QoL.On("recipeAlert", function() listen(); MR.Forget(); setup() end) end
