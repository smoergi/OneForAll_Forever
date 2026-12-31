local _, FLT = ...

-- Skill-Up Helper (6.2.6, user 12.11.2026; Tailoring pilot, all crafting professions since beta15): the cheapest way
-- from the current skill to a target.
-- Prices: Auctionator's public API or TSM's (TSM_API, 6.4.0; whichever is installed - see SU.AHPrice), vendor prices (seen at a merchant > Data/ProfessionFees.lua from the
-- client), trainer fees (seen at the trainer > CMaNGOS data). Materials you have (bags, bank, other characters - the
-- Crafting List's stock) count as free (user's choice 1). Resale value is shown, never counted (choice 2).
-- The plan picks per skill point the recipe with the lowest expected cost (chance per craft: orange 1, then falling
-- to 0 at grey), one-time costs (recipe, fee) included, by dynamic programming over the skill points. Buffer: the
-- number of crafts that reaches the target in 9 of 10 cases (normal approximation of the sum of geometric draws),
-- spread over the steps by their variance - orange steps get none.
-- Lean: nothing runs until a plan is asked for; merchant prices are read once per MERCHANT_SHOW (only items of the
-- planned professions).

local SU = {}
FLT.SkillUp = SU
SU.PROFS = { Alchemy = true, Blacksmithing = true, Enchanting = true, Engineering = true, Leatherworking = true,
  Tailoring = true, Cooking = true, ["First Aid"] = true }
SU.Z90 = 1.2816 -- one-sided 90 %
local CALLER = "OneForAll"
local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetItemCount = GetItemCount or (C_Item and C_Item.GetItemCount)

-- Prices ---------------------------------------------------------------------------------------------------------
local function atr() local a = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1; return type(a) == "table" and a or nil end
function SU.HasAuctionator() local a = atr(); return a and type(a.GetAuctionPriceByItemID) == "function" or false end
local function call(fn, ...) if type(fn) ~= "function" then return nil end local ok, v = pcall(fn, ...); if ok then return v end end
local function atrPrice(id) local a = atr(); local p = a and call(a.GetAuctionPriceByItemID, CALLER, id); return type(p) == "number" and p > 0 and p or nil end
function SU.AHAge(id) local a = atr(); local d = a and call(a.GetAuctionAgeByItemID, CALLER, id); return type(d) == "number" and d or nil end
-- TradeSkillMaster (6.4.0-beta1, user 27.11.2026: "alles was auctionator kann sollte auch tsm koennen. es gibt viele leute die
-- haben kein auctionator aber tsm"): TSM_API.GetCustomPriceValue("DBMinBuyout", "i:<id>") - the cheapest buyout of the TSM
-- app's last auction house snapshot (user: "Mindestpreis"), DBMarket when there is none. TSM_API raises an error on unknown
-- keys, so it is read with rawget; without the TSM desktop app the DB sources give nothing.
local function tsm()
  local t = rawget(_G, "TSM_API")
  return type(t) == "table" and type(rawget(t, "GetCustomPriceValue")) == "function" and t or nil
end
function SU.HasTSM() return tsm() and true or false end
function SU.HasAHPrices() return SU.HasAuctionator() or SU.HasTSM() end
local tsmKey = {} -- "i:<id>" built once per item (hot loops: Profit, Skill-Up plan)
local function tsmPrice(id)
  local t = tsm()
  if not t or type(id) ~= "number" then return nil end
  local k = tsmKey[id]
  if not k then k = "i:" .. id; tsmKey[id] = k end
  local p = call(t.GetCustomPriceValue, "DBMinBuyout", k)
  if not (type(p) == "number" and p > 0) then p = call(t.GetCustomPriceValue, "DBMarket", k) end
  return type(p) == "number" and p > 0 and p or nil
end
-- which one counts (QoL "ahSource"): "auto" (user: "falls beide der aktuellere Preis") = Auctionator's price when it was seen
-- today and Auctionator scanned within the last hour (the TSM app's snapshot is about an hour old at most), else TSM's, else
-- Auctionator's older one; "tsm" / "auctionator" = that one first, the other when it has no price.
local lastScanAt, lastScanT = -100, nil
local function freshAtr()
  local now = GetTime and GetTime() or 0
  if now - lastScanAt > 5 then lastScanAt, lastScanT = now, SU.LastScan and SU.LastScan() or nil end
  return lastScanT and time and time() - lastScanT < 3600
end
local function mode()
  local q = FLT.QoL and FLT.QoL.Get and FLT.QoL.Get("ahSource")
  return (q == "tsm" or q == "auctionator") and q or "auto"
end
-- price and where it came from ("auctionator" / "tsm"), nil when neither knows the item
function SU.AHPriceSrc(id)
  local m = mode()
  if m == "tsm" then
    local p = tsmPrice(id); if p then return p, "tsm" end
    p = atrPrice(id); return p, p and "auctionator" or nil
  end
  local a = atrPrice(id)
  if m == "auctionator" then
    if a then return a, "auctionator" end
    local p = tsmPrice(id); return p, p and "tsm" or nil
  end
  if a and SU.AHAge(id) == 0 and freshAtr() then return a, "auctionator" end
  local p = tsmPrice(id); if p then return p, "tsm" end
  return a, a and "auctionator" or nil
end
function SU.AHPrice(id) local p = SU.AHPriceSrc(id); return p end
-- 6.4.0-beta2 (user 27.11.: switching "Auction prices from" with the Crafting List or Professions open changed their button only
-- after a reload): open pages that show prices or the list button register here and are painted again on a switch
local srcCB = {}
function SU.OnSourceChange(fn) srcCB[#srcCB + 1] = fn end
function SU.SourceChanged()
  lastScanAt = -100
  for _, fn in ipairs(srcCB) do pcall(fn) end
  if SU._onDB then SU._onDB() end -- the Skill-Up page (and its guide)
  if SU.RefreshGuide then pcall(SU.RefreshGuide) end -- the guide on its own (the page closed)
end
if FLT.QoL and FLT.QoL.On then FLT.QoL.On("ahSource", SU.SourceChanged) end
-- where shopping lists go: Auctionator (a real shopping list) or TSM (a search to paste into its Browse tab); nil = neither
function SU.ShoppingTarget()
  local a, t = SU.HasAuctionator(), SU.HasTSM()
  if a and (not t or mode() ~= "tsm") then return "auctionator" end
  if t then return "tsm" end
  return nil
end
local function seenDB(key) return type(OneForAllDB) == "table" and type(OneForAllDB[key]) == "table" and OneForAllDB[key] or nil end
function SU.VendorPrice(id)
  local seen = seenDB("merchantPrices")
  if seen and seen[id] then return seen[id] end
  return FLT.VENDOR_PRICES and FLT.VENDOR_PRICES[id] or nil
end
-- 6.2.13-beta3 (Discord Graham / gieq 20.11.: Peacebloom at 42c, Kingsblood at Maria Lumere - those vendors have 2-3 in stock;
-- user 20.11.: "die haendler mit begrenzter stueckzahl ... nicht erscheinen lassen"): a reagent every vendor has only in a
-- limited stock (Data/ProfessionFees.lua VENDOR_LIMITED, or seen so at a merchant) is never planned from a vendor;
-- merchantLimited[id] = true (only seen limited) / "u" (a merchant without a limit was seen - wins)
function SU.VendorLimited(id)
  local seen = seenDB("merchantLimited")
  local s = seen and seen[id]
  if s ~= nil then return s == true end
  return FLT.VENDOR_LIMITED and FLT.VENDOR_LIMITED[id] or false
end
local function vendorSells(id)
  return ((FLT.VENDOR_REAGENTS and FLT.VENDOR_REAGENTS[id]) or (FLT.VENDOR_PRICES and FLT.VENDOR_PRICES[id])) and not SU.VendorLimited(id)
end
-- price to buy one: the cheaper of vendor and auction house, else a rough guess (4x the vendor sell price).
-- 6.2.13-beta2 (Discord _emgi 19.11.: the guide sent him to a vendor for 63 Lesser Magic Essence at 8s - the vendor has one
-- in stock, the auction house sells it for 1s 91c): the vendor only wins when it is not dearer than the auction house
-- (vendors with a limited stock are not known from the data)
function SU.BuyPrice(id)
  local v = vendorSells(id) and SU.VendorPrice(id) or nil
  local p = SU.AHPrice(id)
  if v and (not p or v <= p) then return v, "vendor" end
  if p then return p, "ah" end
  local sell = GetItemInfo and select(11, GetItemInfo(id))
  if type(sell) == "number" and sell > 0 then return sell * 4, "guess" end
  return nil, "none"
end
-- fee of a trainer recipe (seen at a trainer > data); second value: only specialization trainers teach it (data)
function SU.Fee(prof, spell)
  local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
  f = f and f.fees and f.fees[spell]
  local spec = f and f[3] and true or false
  local seen = seenDB("trainerFees"); seen = seen and seen[prof]
  if seen and seen[spell] then return seen[spell], false end -- a trainer offered it to this character
  return f and f[1] or nil, spec
end

-- the switch "Without other characters' materials" (6.2.7, Discord 13.11.: twinks may need their materials themselves),
-- shared by the Skill-Up Helper and Profit; off = they count
function SU.NoAlts() local d = type(OneForAllDB) == "table" and OneForAllDB.skillUp; return d and d.noAlts == true or false end
-- what you have of an item (bags, bank, other characters of the realm / faction unless SU.NoAlts)
function SU.Have(id)
  local CL = FLT.CraftList
  if CL and CL.Stock then return (CL.Stock(id, SU.NoAlts())) or 0 end
  return GetItemCount and GetItemCount(id, true) or 0
end
-- the switch "Don't use own materials" (6.2.12-beta19, user 18.11.: "damit nichts aus der bank oder den eigenen taschen
-- verwendet wird", off by default): materials you have count as not there - the plan and the Profit shopping list buy or
-- farm everything. Tools (rods, hammers) are not used up and still count (SU.Have).
function SU.NoOwn() local d = type(OneForAllDB) == "table" and OneForAllDB.skillUp; return d and d.noOwn == true or false end
function SU.HaveMat(id)
  if SU.NoOwn() and not SU.IsToolItem(id) then return 0 end
  return SU.Have(id)
end

-- Recipes ----------------------------------------------------------------------------------------------------------
local function myFaction()
  local f = UnitFactionGroup and UnitFactionGroup("player")
  return f == "Alliance" and "A" or (f == "Horde" and "H" or nil)
end
-- Legacy perk Working Overtime (6.22.0-beta2, user 25.12.2026; Discord noel.puldon): +4 % skill-up chance per rank, tree 1187, node 110290,
-- spell 1225451. It MULTIPLIES the chance - measured by a player: 408 yellow and green crafts at 5/5 gave 183 points; x1.2 expects 176,
-- +20 points 228, no effect 148 (github cjber/skillup-forever issue 741; ranks 1 - 4 follow from it). Read once per frame: the planner
-- asks for thousands of chances
local otRank, otAt = 0, nil
function SU.Overtime()
  local t = GetTime and GetTime() or nil
  if not t or t ~= otAt then
    otAt = t
    otRank = FLT.LegacyRank and FLT.LegacyRank(1187, 110290) or otRank -- (not readable for a moment: as before)
  end
  return otRank
end
function SU.OvertimeText(rank) -- rank: the one a plan was made with
  local n = rank or SU.Overtime()
  if n <= 0 then return nil end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(1225451) or "Working Overtime"
  local L = FLT.L
  return string.format(L["%s %d/5 included: +%d%% skill-up chance"], name, n, n * 4)
end
-- chance for a skill point when crafting at skill s (orange 1, yellow ... green falling, grey 0)
function SU.Chance(r, s)
  local y, gr = r.y or r.req or 1, r.gr or 0
  if s < (r.req or r.y or 1) then return 0 end
  if s < y then return 1 end
  if s >= gr or gr <= y then return 0 end
  return math.min(1, (gr - s) / (gr - y) * (1 + 0.04 * SU.Overtime()))
end
-- vendors who sell their patterns for tokens and reputation, not for money (6.8.0-beta17, Discord trarre 01.12.: "Pattern: Mystic
-- Thick Armor Kit" from Gorhak for 35s - it needs Carved Centaur Totems and good standing): never planned from them
local TOKEN_VENDORS = { [253139] = true, [253140] = true } -- Gorhak, Molkar (Desolace centaurs)
SU.TOKEN_VENDORS = TOKEN_VENDORS
-- a vendor of my faction sells the recipe item
local function myVendor(r, fac)
  local v = r.src and r.src.v
  if not v then return nil end
  for _, e in ipairs(v) do
    if not TOKEN_VENDORS[e[1]] and (not e.fac or not fac or e.fac == fac or e.fac == "AH") then return e end
  end
  return nil
end
-- the reputation a recipe item asks for (Data/ProfessionFees.lua: ItemSparse standing 4 friendly ... 7 exalted) is met
function SU.HasRep(item)
  local need = item and FLT.RECIPE_REP and FLT.RECIPE_REP[item]
  if not need then return true end
  local standing
  if GetFactionInfoByID then standing = select(3, GetFactionInfoByID(need[1])) end -- 1 hated ... 8 exalted
  if not standing and type(C_Reputation) == "table" and C_Reputation.GetFactionDataByID then
    local d = C_Reputation.GetFactionDataByID(need[1]); standing = d and d.reaction
  end
  return type(standing) == "number" and standing - 1 >= need[2] or false
end
-- how to get a recipe: cost (copper, 0 = free), kind ("known", "trainer", "vendor", "ah", "bag") or nil = not plannable
-- recipes the player left out (6.5.0, Discord kovalsky. / reportt: "no way to tell the planner 'not this one'"): right-click a
-- step on the Skill-Up Helper page; OneForAllDB.skillUp.skip[prof][spell] = true (all characters)
function SU.Skipped(prof)
  if type(OneForAllDB) ~= "table" then return {} end
  local d = OneForAllDB.skillUp or {}; OneForAllDB.skillUp = d
  d.skip = d.skip or {}
  d.skip[prof] = d.skip[prof] or {}
  return d.skip[prof]
end
function SU.SetSkipped(prof, spell, on) SU.Skipped(prof)[spell] = on and true or nil end
function SU.SkippedCount(prof) local n = 0; for _ in pairs(SU.Skipped(prof)) do n = n + 1 end; return n end
function SU.ClearSkipped(prof) if type(OneForAllDB) == "table" and OneForAllDB.skillUp and OneForAllDB.skillUp.skip then OneForAllDB.skillUp.skip[prof] = nil end end
-- can the player put down this campsite station (its camping recipe known; p = the profession state)
function SU.HasStation(name, p)
  local s = FLT.STATION_SPELL and FLT.STATION_SPELL[name]
  if not s then return false end
  return (p and p.known and p.known[s]) or (IsPlayerSpell and IsPlayerSpell(s)) or false
end
-- the campsite station a recipe needs: name, the station as an item, the skill from which it can be put down (nil = none)
function SU.StationOf(r)
  local st = r and FLT.RECIPE_STATION and FLT.RECIPE_STATION[r.s]
  local it = st and FLT.STATION_ITEM and FLT.STATION_ITEM[st]
  return st, it and it[1], it and it[2]
end
-- a recipe with a station is plannable (6.18.0-beta12, user 18.12.2026: "man kann ja den fermenter auch einfach kaufen? preise im AH
-- haben wir ja. und den benötigten skill weißt du"): its camping recipe known, or the station item usable at the recipe's skill and
-- in the bags or with an auction house price - the plan then buys it (or makes it) like a tool, once
function SU.StationOK(r, p)
  local st, item, from = SU.StationOf(r)
  if not st then return true end
  if SU.HasStation(st, p) then return true end
  if not item or (from or 0) > (r.req or r.y or 0) then return false end
  return SU.Have(item) > 0 or SU.AHPrice(item) ~= nil
end
local stationItems -- item -> true (counted like a tool: one is enough, never used up)
function SU.IsToolItem(id)
  if FLT.TOOL_ITEMS and FLT.TOOL_ITEMS[id] then return true end
  if not stationItems then
    stationItems = {}
    for _, it in pairs(FLT.STATION_ITEM or {}) do stationItems[it[1]] = true end
  end
  return stationItems[id] or false
end
function SU.Acquire(prof, r, p, opts, fac)
  if r.side and fac and r.side ~= fac then return nil end
  if SU.Skipped(prof)[r.s] then return nil end
  if FLT.CRAFT_COOLDOWN and FLT.CRAFT_COOLDOWN[r.s] then return nil end -- Mooncloth & co.: days between crafts
  -- a campsite station (Fermenter, Spinning Wheel, Tanning Rack ... Sewing Machine / Iron Oven at 300; Data/ProfessionTools.lua):
  -- planned only when you can put it down (6.18.0-beta8, user 17.12.2026: Viridian Dye planned without a Fermenter)
  if not SU.StationOK(r, p) then return nil end
  if (p.known and p.known[r.s]) or r.start then return 0, "known" end
  if r.ri and not SU.HasRep(r.ri) then return nil end
  local spec = r.ri and FLT.RECIPE_SPEC and FLT.RECIPE_SPEC[r.ri] -- Weaponsmith / Goblin ... patterns: only that specialization
  if spec and not ((IsPlayerSpell and IsPlayerSpell(spec)) or (IsSpellKnown and IsSpellKnown(spec))) then return nil end
  if r.ri and GetItemCount and (GetItemCount(r.ri, true) or 0) > 0 then return 0, "bag" end
  if not r.ri and not r.src then
    local fee, spec = SU.Fee(prof, r.s)
    if spec then return nil end -- specialization recipe (Goblin, Gnomish ...): planned only when already known
    -- no fee known: a Classic recipe no trainer teaches (quest / raid patterns), or one of Forever's own new recipes
    -- (spell IDs from 1000000). 6.2.9 (Discord Aginda 14.11.: the guide sent people to their alchemy trainer for the
    -- Discolored Healing Potions, which only the Odd Child / Apothecary Renferrel teach): a Forever recipe is planned
    -- only when we know who teaches it (Data/ProfessionFees.lua teach) or a trainer offered it to you (its fee is seen)
    if not fee and (r.s < 1000000 or not SU.RecipeTrainers(prof, r.s)) then return nil end
    if opts.vendor ~= true and SU.RecipeSpecial(prof, r.s) then return nil end -- (a trip and quests, like a pattern from a vendor)
    return fee or 0, "trainer", fee == nil
  end
  if r.fav then return nil end -- Merchant's Favor: paid with Favor, not planned
  if opts.vendor == true and myVendor(r, fac) then
    local price = r.ri and SU.VendorPrice(r.ri)
    if price then return price, "vendor" end
  end
  if opts.ah and r.ri then
    local price = SU.AHPrice(r.ri)
    if price then return price, "ah" end
  end
  return nil
end

SU.TRAIN_SLACK = 5 -- a step that leads up to a rank's training goes this many points past the rank's learn level (see SU.Build)
-- Ranks: { name, spell, cap, copper, req, level }
function SU.Ranks(prof) local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]; return f and f.ranks or {} end
local function capFor(prof, p)
  if p.maxSkill and p.maxSkill > 0 then return p.maxSkill end
  local s = p.skill or 0
  for _, rk in ipairs(SU.Ranks(prof)) do if s < rk[3] then return rk[3] end end
  return 300
end

-- Plan -------------------------------------------------------------------------------------------------------------
-- unit cost of an item for the plan: owned share free (cover[id] 0..1), else the cheaper of buying and crafting it
-- leather is skinned or bought, never made from the leather below it as a material (6.5.1, Discord 30.11.2026: "telling me to buy
-- 100k leather scraps ... instead of plain leather"): Light from 3 scraps, Medium from 4 Light, Heavy from 5 Medium, Thick from
-- 6 Heavy - a cheap scrap price turned one Thick Leather into 360 scraps. The recipes stay as skill-up steps.
local SKINNED = { [2318] = true, [2319] = true, [4234] = true, [4304] = true, [8170] = true }
SU.SKINNED = SKINNED
local function makeCoster(prof, list, avail, cover)
  local byItem = {}
  -- a recipe with days between crafts (FLT.CRAFT_COOLDOWN: Mooncloth, Transmutes ...) is no way to make a material - it is bought
  -- (6.2.18, Discord sleaker 25.11.: Mooncloth Leggings cost 8g with Mooncloth counted at its Felcloth price)
  local cd = FLT.CRAFT_COOLDOWN or {}
  for _, r in ipairs(list) do if r.i and avail[r] and not cd[r.s] and not SKINNED[r.i] then byItem[r.i] = byItem[r.i] or r end end
  local memo, busy = {}, {}
  local function unit(id)
    if memo[id] then return memo[id] end
    local buy = SU.BuyPrice(id)
    local best = buy
    local mk = byItem[id]
    if mk and not busy[id] then
      busy[id] = true
      local c = 0
      for _, g in ipairs(mk.r or {}) do local u = unit(g[1]); if not u then c = nil; break end c = c + u * g[2] end
      busy[id] = nil
      if c then c = c / (mk.c or 1); if not best or c < best then best = c end end
    end
    best = best and best * (1 - (cover[id] or 0)) or nil
    memo[id] = best
    return best
  end
  local function craft(r)
    local c = 0
    for _, g in ipairs(r.r or {}) do local u = unit(g[1]); if not u then return nil end c = c + u * g[2] end
    return c
  end
  return craft, unit, byItem
end

-- Profit (6.2.6-beta28, user 12.11.: "ein weiterer Reiter ... Profit ... wo anhand des Herstellungspreises ein Profit
-- geholt werden kann indem man es im AH verkauft"): every recipe whose product has an auction house price; cost = the
-- materials at the cheaper of buying and crafting them (owned ones are not free here - they could be sold too), sale =
-- the AH price minus the 5 % auction house cut. onlyKnown: recipes this character knows (and intermediates it can make).
-- Returns a list sorted by profit: { r, cost, sale, profit, margin, guess } (guess: a material price is only estimated).
SU.AH_CUT = 0.05
-- only vendors of the other faction have the recipe item, and nothing else gives it (6.24.0-beta9, Discord dmagnificentkey 30.12.2026)
local function otherSide(r, fac)
  local v = r.src and r.src.v
  if not (v and v[1] and fac) or (r.ri and SU.AHPrice(r.ri)) then return false end -- (its pattern is in the auction house)
  for k in pairs(r.src) do if k ~= "v" then return false end end
  for _, e in ipairs(v) do if not e.fac or e.fac == fac or e.fac == "AH" then return false end end
  return true
end
function SU.Profit(prof, onlyKnown)
  local list = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
  if not list then return {} end
  local p = FLT.GetProfessionState and FLT.GetProfessionState(prof) or { known = {} }
  local fac = myFaction()
  local avail = {}
  for _, r in ipairs(list) do
    local known = r.start or (p.known and p.known[r.s])
    if not (r.side and fac and r.side ~= fac) and (known or not (onlyKnown or otherSide(r, fac))) then avail[r] = true end
  end
  local craft, unit, byItem = makeCoster(prof, list, avail, {})
  SU.profitCtx = { unit = unit, byItem = byItem }
  local out = {}
  -- why a list stays empty (6.2.12-beta17, user 18.11.: "im profit bei tailoring nichts drin? was mache ich gerade falsch?"):
  -- how many products have an AH price, and how many of those also a price for every material
  local stats = { checked = 0, priced = 0, costed = 0 }
  SU.profitStats = stats
  for r in pairs(avail) do
    stats.checked = stats.checked + 1
    local price = r.i and SU.AHPrice(r.i)
    if price then
      stats.priced = stats.priced + 1
      local cost = craft(r)
      if cost and cost > 0 then stats.costed = stats.costed + 1 end
      local sale0 = price * (r.c or 1) * (1 - SU.AH_CUT)
      if cost and cost > 0 and sale0 > cost then
        local sale = price * (r.c or 1) * (1 - SU.AH_CUT)
        local guess = false
        for _, g in ipairs(r.r or {}) do local _, src = SU.BuyPrice(g[1]); if src == "guess" or src == "none" then guess = true end end
        out[#out + 1] = { r = r, cost = cost, sale = sale, profit = sale - cost, margin = (sale - cost) / cost, guess = guess,
          known = (p.known and p.known[r.s]) or r.start or false }
      end
    end
  end
  table.sort(out, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.r.s < b.r.s end)
  return out
end

-- One recipe for the recipe details (6.19.0-beta10, user 20.12.2026: "bei details ... wieviel es 'to craft' kostet und 'Profit' also
-- verkaufsgewinne - kosten zum herstellen. so macht das auctionator auch. ... nur verfuegbar ... wenn auctionator oder tsm werte
-- verfuegbar sind"): the same numbers as the Profit page - the materials at the cheaper of buying them and making them with a recipe
-- you know, the sale at the AH price minus the cut. Returns cost, sale (each nil when a price is missing); nothing without AH prices.
function SU.RecipeMoney(prof, r)
  if not (r and SU.HasAHPrices()) then return nil end
  local list = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
  if not list then return nil end
  local p = FLT.GetProfessionState and FLT.GetProfessionState(prof) or { known = {} }
  local fac = myFaction()
  local avail = {}
  for _, x in ipairs(list) do
    if not (x.side and fac and x.side ~= fac) and (x.start or (p.known and p.known[x.s])) then avail[x] = true end
  end
  local cost = makeCoster(prof, list, avail, {})(r)
  if cost and cost <= 0 then cost = nil end
  local price = r.i and SU.AHPrice(r.i)
  return cost, price and price * (r.c or 1) * (1 - SU.AH_CUT) or nil
end

-- What to buy for crafts of the Profit page (beta37, user 12.11.: "der hat jetzt direkt bolt of silk cloth gekauft. prueft
-- die funktion ob normales silk cloth guenstiger ist?"): the same choice as the profit cost - a material that is cheaper to
-- make (from the last SU.Profit search) is broken down into its own materials; the bags are taken off first, on every level.
-- picks = { { r = recipe, n = crafts }, ... }; returns { [itemID] = count } of the materials to get.
function SU.ProfitBuyList(picks)
  local ctx = SU.profitCtx or {}
  local unit, byItem = ctx.unit, ctx.byItem or {}
  local out, bags, busy = {}, {}, {}
  local function have(id)
    if not bags[id] then -- bags, bank and the other characters (6.2.7-beta2/4, user 13.11.: "twinks natuerlich auch")
      local CL = FLT.CraftList
      bags[id] = SU.NoOwn() and 0 or CL and CL.Stock and (CL.Stock(id, SU.NoAlts())) or (CL and CL.InBags and CL.InBags(id)) or 0
    end
    return bags[id]
  end
  local function need(id, n)
    local take = math.min(have(id), n)
    bags[id] = bags[id] - take; n = n - take
    if n <= 0 then return end
    local mk = byItem[id]
    if mk and unit and not busy[id] then
      local c = 0
      for _, g in ipairs(mk.r or {}) do local u = unit(g[1]); if not u then c = nil; break end c = c + u * g[2] end
      local buy = SU.BuyPrice(id)
      if c and (not buy or c / (mk.c or 1) < buy) then
        local crafts = math.ceil(n / (mk.c or 1))
        busy[id] = true
        for _, g in ipairs(mk.r or {}) do need(g[1], g[2] * crafts) end
        busy[id] = nil
        return
      end
    end
    out[id] = (out[id] or 0) + n
  end
  for _, pk in ipairs(picks) do for _, g in ipairs(pk.r.r or {}) do need(g[1], g[2] * pk.n) end end
  return out
end

-- the route of the last plan is kept per character and profession (beta18, user 12.11.: after buying or a /reload the
-- plan picked other recipes - 18 Vision Dust became 19 - "es sollten immer die gleichen angezeigt werden"). It is used
-- again (cut to the current skill) while target and switches are the same and every recipe of it can still be had;
-- opts.fresh (the "Recalculate" button) works it out anew with today's prices and stock.
local function routeDB()
  if type(OneForAllCharDB) ~= "table" then return nil end
  OneForAllCharDB.skillUpRoute = OneForAllCharDB.skillUpRoute or {}
  return OneForAllCharDB.skillUpRoute
end
local function keptRoute(prof, opts, from, to, avail, list, minAt)
  local db = routeDB(); local k = db and db[prof]
  if opts.fresh or type(k) ~= "table" or k.to ~= to or k.ah ~= (opts.ah and true or false) or k.vendor ~= (opts.vendor == true) then return nil end
  local bySpell = {}
  for _, r in ipairs(list) do bySpell[r.s] = r end
  local segs = {}
  for _, g in ipairs(k.segs or {}) do
    local r = bySpell[g[1]]
    if not (r and avail[r]) then return nil end
    if g[3] > from then
      local a = math.max(g[2], from)
      if a < (minAt and minAt[r] or 0) then return nil end -- its trainer does not open yet at that skill (beta10)
      for x = a, g[3] - 1 do if SU.Chance(r, x) <= 0 then return nil end end -- grey or not yet learnable there
      segs[#segs + 1] = { r = r, a = a, b = g[3], a0 = g[2] } -- a0: where the step began (guide bar)
    end
  end
  if #segs == 0 or segs[1].a ~= from or segs[#segs].b ~= to then return nil end
  -- another rank of Working Overtime than when it was kept: the same recipes, their spread with the new chances (else the buffer is off)
  if (k.ot or 0) ~= SU.Overtime() then
    local tv = 0
    for _, g in ipairs(k.segs) do
      for x = g[2], g[3] - 1 do local ch = SU.Chance(bySpell[g[1]], x); if ch > 0 then tv = tv + (1 - ch) / (ch * ch) end end
    end
    k.totalV, k.ot = tv, SU.Overtime()
  end
  return segs, k.totalV
end
-- steps marked done by hand in the guide (right-click, beta19): OneForAllCharDB.skillUpDone[prof][key]; a new route
-- starts without them
function SU.StepDone(prof, key)
  local d = type(OneForAllCharDB) == "table" and OneForAllCharDB.skillUpDone
  return d and d[prof] and d[prof][key] and true or false
end
function SU.SetStepDone(prof, key, on)
  if type(OneForAllCharDB) ~= "table" then return end
  local d = OneForAllCharDB.skillUpDone or {}; OneForAllCharDB.skillUpDone = d
  d[prof] = d[prof] or {}
  d[prof][key] = on and true or nil
end
local function keepRoute(prof, opts, to, segs)
  local db = routeDB(); if not db then return end
  if type(OneForAllCharDB.skillUpDone) == "table" then OneForAllCharDB.skillUpDone[prof] = nil end
  local t = { to = to, ah = opts.ah and true or false, vendor = opts.vendor == true, segs = {} }
  -- totalV: the spread of the whole route (6.18.0-beta4) - the kept route takes its safety buffer from it, so the crafts and
  -- materials of the steps left do not grow while you skill (user 16.12.2026: "eigentlich moechte ich das nicht")
  local tv = 0
  for _, g in ipairs(segs) do
    t.segs[#t.segs + 1] = { g.r.s, g.a, g.b }
    if not g.toolStep then
      for x = g.a, g.b - 1 do local ch = SU.Chance(g.r, x); if ch > 0 then tv = tv + (1 - ch) / (ch * ch) end end
    end
  end
  t.totalV, t.ot = tv, SU.Overtime()
  db[prof] = t
end

-- opts: { from, to, ah = bool, vendor = bool, fresh = bool }; returns plan or nil, reason
function SU.Plan(prof, opts)
  opts = opts or {}
  local list = FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof]
  if not list then return nil, "noData" end
  local p = FLT.GetProfessionState and FLT.GetProfessionState(prof) or { known = {} }
  local from = math.floor(tonumber(opts.from) or p.skill or 1)
  local to = math.floor(tonumber(opts.to) or 300)
  if from < 1 then from = 1 end
  if to > 300 then to = 300 end
  if to <= from then return nil, "done" end
  local fac = myFaction()
  -- candidates and their one-time cost
  local avail, acqC, acqK, feeUnknown = {}, {}, {}, {}
  for _, r in ipairs(list) do
    local c, k, unknown = SU.Acquire(prof, r, p, opts, fac)
    if c then avail[r], acqC[r], acqK[r], feeUnknown[r] = true, c, k, unknown end
  end
  -- ranks to train on the way
  local cap, trainings = capFor(prof, p), {}
  for _, rk in ipairs(SU.Ranks(prof)) do
    if rk[3] > cap and rk[3] - 75 < to then -- the rank before it ends 75 points lower
      trainings[#trainings + 1] = { name = rk[1], cap = rk[3], cost = rk[4], req = rk[5], level = rk[6], book = rk.item, quest = rk.quest, at = math.max(from, rk[5]) }
    end
  end
  local function capAt(s) local c = cap; for _, t in ipairs(trainings) do if s >= t.at then c = t.cap end end return c end
  local ctx = { from = from, to = to, trainings = trainings, acqC = acqC, acqK = acqK, feeUnknown = feeUnknown, fac = fac, avail = avail, list = list, p = p }
  -- a recipe from a trainer can be started only once one of its teachers opens his window (SU.TrainerMinSkill / RecipeTeachers,
  -- beta10 / beta11)
  local minAt = {}
  for r in pairs(avail) do
    if acqK[r] == "trainer" then
      local m
      for _, t in ipairs(SU.RecipeTeachers(prof, r) or {}) do
        local x = SU.TrainerMinSkill(prof, t)
        if not m or x < m then m = x end
      end
      if m and m > 0 then minAt[r] = m end
    end
  end
  local kept, keptV = keptRoute(prof, opts, from, to, avail, list, minAt)
  ctx.totalV0 = kept and keptV or nil
  if kept then local pl = SU.Build(prof, kept, ctx); pl.kept = true; return pl end
  -- owned materials: pass 1 prices everything; later passes make the owned share of what the last plan needs free
  -- 6.24.0-beta4 (Discord alanore. 29.12.2026: 6g 28s picked, 2g 96s was there): the owned share is worked out for the LAST route's need -
  -- bars that covered a small step stay "free" for a route that wants ten times as many. So every pass's route is worked out in full
  -- (SU.Build charges what is missing) and the cheapest one is taken
  local cover = {}
  local plan, built, cheapest
  local function try(segs)
    local pl = SU.Build(prof, segs, ctx)
    if not built or pl.cost < built.cost then built, cheapest = pl, segs end
  end
  -- "Recalculate": the route so far is one of them, at today's prices and stock - what was bought for it is not thrown away for a dearer one
  if opts.fresh then
    local old = keptRoute(prof, { ah = opts.ah, vendor = opts.vendor }, from, to, avail, list, minAt)
    if old then try(old) end
  end
  for pass = 1, 3 do
    local craftCost = makeCoster(prof, list, avail, cover)
    local cc = {}
    for r in pairs(avail) do cc[r] = craftCost(r) end
    -- DP: best[s] = cheapest way to reach skill s; cont[r] = cheapest way to reach s with r as the running recipe
    local best, from_, cont, contFrom = { [from] = 0 }, {}, {}, {}
    for s = from, to - 1 do
      local b = best[s]
      if not b then break end
      local nb, nr = nil, nil
      local okCap = s < capAt(s)
      for r in pairs(avail) do
        local ch = okCap and cc[r] and s >= (minAt[r] or 0) and SU.Chance(r, s) or 0
        if ch > 0 then
          local startCost = b + acqC[r]
          local prev = cont[r]
          local base, how
          if prev and prev[s] and prev[s] <= startCost then base, how = prev[s], "c" else base, how = startCost, "s" end
          local v = base + cc[r] / ch
          prev = prev or {}; cont[r] = prev; prev[s + 1] = v
          local cf = contFrom[r] or {}; contFrom[r] = cf; cf[s + 1] = how
          if not nb or v < nb then nb, nr = v, r end
        end
      end
      best[s + 1], from_[s + 1] = nb, nr
    end
    if not best[to] then
      local reached = from
      for s = from, to do if best[s] then reached = s end end
      return nil, "stuck", reached
    end
    -- walk back: segments { r, a, b }
    local segs = {}
    local s, r = to, from_[to]
    while s > from do
      local b = s
      while s > from and contFrom[r][s] == "c" do s = s - 1 end
      s = s - 1 -- the start point of this segment
      table.insert(segs, 1, { r = r, a = s, b = b })
      if s > from then r = from_[s] end
    end
    -- merge neighbours with the same recipe
    local merged = {}
    for _, g in ipairs(segs) do
      local last = merged[#merged]
      if last and last.r == g.r and last.b == g.a then last.b = g.b else merged[#merged + 1] = g end
    end
    plan = merged
    try(merged)
    -- demand per material of this plan -> cover for the next pass
    if pass < 3 then
      local demand = {}
      for _, g in ipairs(plan) do
        local n = 0
        for x = g.a, g.b - 1 do n = n + 1 / SU.Chance(g.r, x) end
        for _, rg in ipairs(g.r.r or {}) do demand[rg[1]] = (demand[rg[1]] or 0) + rg[2] * n end
      end
      local changed = false
      local newCover = {}
      for id, need in pairs(demand) do
        local have = SU.HaveMat(id)
        local c = need > 0 and math.min(1, have / need) or 0
        newCover[id] = c
        if math.abs(c - (cover[id] or 0)) > 0.05 then changed = true end
      end
      if not changed and pass > 1 then break end
      cover = newCover
    end
  end
  keepRoute(prof, opts, to, cheapest)
  return built
end

-- crafts, buffer, materials and costs of the chosen segments
-- tools (beta21, user 12.11.: no Runed Golden Rod, the list could not go on - "wäre cool wenn der guide alles abdecken
-- wuerde"): Data/ProfessionTools.lua. An item fits a tool category of the same type when its mask covers the category's.
local function band(a, b) -- bit.band for small positive masks (the test runs without the bit library)
  local r, p = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + p end
    a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
  end
  return r
end
function SU.ToolFits(item, cat)
  local ic = FLT.TOOL_ITEMS and FLT.TOOL_ITEMS[item]
  local a, b = ic and FLT.TOOL_CATS[ic], FLT.TOOL_CATS and FLT.TOOL_CATS[cat]
  return a and b and a[1] == b[1] and b[2] > 0 and band(a[2], b[2]) == b[2] or false
end
-- the tool item a recipe needs: one I own (or the plan makes) when there is one, else the exact one; nil = no tool
local function toolFor(r, got)
  local direct = FLT.RECIPE_TOOL_ITEMS and FLT.RECIPE_TOOL_ITEMS[r.s]
  if direct then return direct end
  local cat = FLT.RECIPE_TOOLS and FLT.RECIPE_TOOLS[r.s]
  if not cat then return nil end
  local owned, exact
  for item, c in pairs(FLT.TOOL_ITEMS or {}) do
    if SU.ToolFits(item, cat) then
      if got[item] then return item end
      if not owned and SU.Have(item) > 0 then owned = item end
    end
    -- the plain tool of the category: one that can be bought before a made one, then the lowest ID (Discord zlobr1978 24.11.:
    -- Rough Copper Bomb asked for the Mithril Blacksmith Hammer - pairs() order picked any hammer of the category; 6.2.17-beta14)
    if c == cat then
      local bop = FLT.TOOL_BOP and FLT.TOOL_BOP[item] or false
      local ebop = exact and FLT.TOOL_BOP and FLT.TOOL_BOP[exact] or false
      if not exact or (ebop and not bop) or (bop == ebop and item < exact) then exact = item end
    end
  end
  return owned or exact
end
SU._toolFor = toolFor -- tests

-- buy an intermediate ready-made or craft it (6.2.12-beta18): OneForAllCharDB.skillUpPrep[prof][itemID] = "buy" / "craft";
-- nil = the cheaper way
function SU.PrepChoice(prof, id)
  local d = type(OneForAllCharDB) == "table" and OneForAllCharDB.skillUpPrep
  return type(d) == "table" and type(d[prof]) == "table" and d[prof][id] or nil
end
function SU.SetPrepChoice(prof, id, v)
  if type(OneForAllCharDB) ~= "table" then return end
  local d = type(OneForAllCharDB.skillUpPrep) == "table" and OneForAllCharDB.skillUpPrep or {}; OneForAllCharDB.skillUpPrep = d
  d[prof] = type(d[prof]) == "table" and d[prof] or {}
  d[prof][id] = (v == "buy" or v == "craft") and v or nil
end

function SU.Build(prof, segs, ctx)
  local _, unit, byItem = makeCoster(prof, ctx.list, ctx.avail, {})
  -- beta22 (user 12.11.: "die runed golden rod bringt auf jeden fall einen skillpunkt"): a runed rod the plan must make
  -- (bind on pickup, not owned) is its own step of one craft right before the step that needs it; when it is orange
  -- there, its point counts and the next step starts one higher
  local made, rows = {}, {}
  for _, g in ipairs(segs) do
    local item = toolFor(g.r, made)
    local mk = item and byItem[item]
    if mk and not made[item] and FLT.TOOL_BOP and FLT.TOOL_BOP[item] and mk ~= g.r and SU.Have(item) <= 0 then
      made[item] = true
      local ch = SU.Chance(mk, g.a)
      if ch > 0 then
        local up = (ch >= 1 and g.b - g.a > 1) and 1 or 0
        rows[#rows + 1] = { r = mk, a = g.a, b = g.a + up, toolStep = item, chance = ch }
        g = { r = g.r, a = g.a + up, b = g.b, a0 = g.a0 }
      end
    end
    rows[#rows + 1] = g
  end
  -- a step ends where a rank has to be trained (6.12.0-beta17, user 08.12.2026 + Discord a.cid 07.12.: "craft from 220 to 230", and
  -- only then "go to a trainer" - but without the next rank the skill stops at 225): the plan trains a rank at t.at, so a step that
  -- runs across that point is cut and the training comes between its two halves. The cut sits SU.TRAIN_SLACK points past t.at
  -- (beta18, user 08.12.2026 16:00: "man kann ja auch pech haben und nur auf 49 kommen ... 50 + puffer"): the planned crafts of
  -- the first half then reach the rank's learn level even with bad luck - never past the end of the rank before (cap - 75)
  do
    local cut = {}
    for _, g in ipairs(rows) do
      if not g.toolStep then
        for _, t in ipairs(ctx.trainings or {}) do
          local at = math.min(t.at + SU.TRAIN_SLACK, math.max(t.at, t.cap - 75))
          if g.a < t.at and at < g.b then
            cut[#cut + 1] = { r = g.r, a = g.a, b = at, a0 = g.a0 }
            g = { r = g.r, a = at, b = g.b }
          end
        end
      end
      cut[#cut + 1] = g
    end
    rows = cut
  end
  local steps, totalV = {}, 0
  for _, g in ipairs(rows) do
    local e, v = 0, 0
    if g.toolStep then e = 1
    else for x = g.a, g.b - 1 do local ch = SU.Chance(g.r, x); e = e + 1 / ch; v = v + (1 - ch) / (ch * ch) end end
    steps[#steps + 1] = { r = g.r, from = g.a, to = g.b, start = g.a0 or g.a, expected = e, var = v, toolStep = g.toolStep }
    totalV = totalV + v
  end
  -- a kept route: the buffer of the whole route, shared by spread - the steps left keep their share and it shrinks with progress
  -- (before beta4 the buffer was worked out for the steps left alone, so each of them got more crafts after skilling)
  if ctx.totalV0 and ctx.totalV0 > totalV then totalV = ctx.totalV0 end
  local buffer = SU.Z90 * math.sqrt(totalV)
  local pool, mats, shop = {}, {}, {}
  local function avail(id) if pool[id] == nil then pool[id] = SU.HaveMat(id) end return pool[id] end
  local plan = { prof = prof, overtime = SU.Overtime(), from = ctx.from, to = ctx.to, steps = {}, shop = shop, mats = mats, cost = 0, recipeCost = 0,
    trainCost = 0, resale = 0, expected = 0, safe = 0, guessed = false, feeUnknown = false, learned = {}, choices = {}, questsNoted = {} }
  local learned = plan.learned -- recipes learned on the way (once)
  local tools = {} -- tool items the plan already has (owned or made / bought once)
  local ensureTool
  -- materials of n crafts of r: from the pool (owned, made before), else crafted (when cheaper) or bought
  -- parent: the prep (intermediate craft) these materials are for (beta31: its reagents count only while it is not made)
  local function need(id, n, step, depth, parent)
    if n <= 0 then return end
    -- own = what the player had when the plan was made (6.18.0-beta2): m.have also counts bolts the plan itself crafts on the way
    local m = mats[id]
    if not m then local o = SU.HaveMat(id) or 0; m = { id = id, need = 0, have = 0, buy = 0, craft = 0, own = o, ownLeft = o }; mats[id] = m end
    m.need = m.need + n
    local take = math.min(avail(id), n); pool[id] = pool[id] - take; m.have = m.have + take
    -- of what the pool gives, the owned part first; the rest are bolts earlier steps of this plan craft (for skill) and pass
    -- on - they are not a bag material to fetch (6.18.0-beta3, user 16.12.2026: "193 / 215 in bags" after buying the 193)
    local takeOwn = math.min(m.ownLeft, take); m.ownLeft = m.ownLeft - takeOwn
    local rest = n - take
    local use = parent and parent.use or step.use -- what this step takes from the bags (owned + bought, not crafted on the way; beta25)
    if rest <= 0 then if takeOwn > 0 then use[id] = (use[id] or 0) + takeOwn end; return end
    local mk = byItem[id]
    local buy, src = SU.BuyPrice(id)
    local mustMake = FLT.TOOL_BOP and FLT.TOOL_BOP[id] and mk and depth < 4 -- runed rods: bind on pickup, only made
    local craftC
    if mk and depth < 4 then
      craftC = 0
      for _, g in ipairs(mk.r or {}) do local u = unit(g[1]); if not u then craftC = nil; break end craftC = craftC + u * g[2] end
      if craftC then craftC = craftC / (mk.c or 1) end
    end
    local doCraft = mustMake or (craftC and (not buy or craftC < buy))
    -- 6.2.12-beta18 (user 18.11.: "eine auswahl ... die fertigen bolt of mageweave zu kaufen. mit der differenz wie viel es
    -- mehr kosten wuerde"): an intermediate that can be crafted and bought (auction house / vendor) is a choice - the cheaper
    -- way unless the player picked the other one (SU.PrepChoice); plan.choices lists them with both unit prices
    if craftC and buy and not mustMake and (src == "ah" or src == "vendor") then
      local pick = SU.PrepChoice(prof, id)
      if pick == "buy" then doCraft = false elseif pick == "craft" then doCraft = true end
      local ch = plan.choices[id] or { id = id, n = 0, craftU = craftC, buyU = buy, src = src }; plan.choices[id] = ch
      ch.n = ch.n + rest; ch.buying = not doCraft
    end
    if doCraft then
      -- beta31 (user 12.11.: "dann gilt das als ganzer Schritt"): the owned part is not a bag material any more, the prep
      -- counts all n it needs (total) against the bags (SU.PrepStatus)
      local crafts = math.ceil(rest / (mk.c or 1))
      m.craft = m.craft + rest
      local pr = { r = mk, n = crafts, item = id, total = n, out = mk.c or 1, use = {}, parent = parent }
      if ctx.acqK[mk] ~= "known" and not learned[mk] then -- an intermediate (bolt) whose recipe must be learned first
        learned[mk] = true
        pr.learn, pr.learnCost = ctx.acqK[mk], ctx.acqC[mk] or 0
        plan.recipeCost = plan.recipeCost + pr.learnCost; plan.cost = plan.cost + pr.learnCost; step.cost = step.cost + pr.learnCost
      end
      if ensureTool then ensureTool(mk, step, depth) end
      step.prep[#step.prep + 1] = pr
      for _, g in ipairs(mk.r or {}) do need(g[1], g[2] * crafts, step, depth + 1, pr) end
      local extra = crafts * (mk.c or 1) - rest
      if extra > 0 then pool[id] = (pool[id] or 0) + extra end
    else
      use[id] = (use[id] or 0) + takeOwn + rest
      m.buy = m.buy + rest
      local sh = shop[id] or { id = id, n = 0, src = src, price = buy }; shop[id] = sh
      sh.n = sh.n + rest
      if buy then plan.cost = plan.cost + buy * rest; step.cost = step.cost + buy * rest end
      if src == "guess" or src == "none" then plan.guessed = true end
      step.buy[#step.buy + 1] = { id = id, n = rest, src = src, price = buy }
    end
  end
  -- the tool once: listed with the materials (owned) or crafted / bought like a reagent; a better rod also does
  ensureTool = function(r, step, depth)
    -- the campsite station as an item (6.18.0-beta12): bought or made once, unless its camping recipe is known
    local st, sItem = SU.StationOf(r)
    if sItem and not SU.HasStation(st, ctx.p) then
      if (depth or 0) == 0 then step.station = sItem end
      if not tools[sItem] then tools[sItem] = true; need(sItem, 1, step, (depth or 0) + 1) end
    end
    local item = toolFor(r, tools)
    if not item then return end
    if (depth or 0) == 0 then step.tool = item end
    if tools[item] then return end -- owned / made earlier in the plan
    tools[item] = true
    need(item, 1, step, (depth or 0) + 1)
  end
  local ti = 1
  local tr = ctx.trainings
  for _, st in ipairs(steps) do
    -- trainings due before this step
    while tr[ti] and tr[ti].at <= st.from do
      local t = tr[ti]
      plan.steps[#plan.steps + 1] = { kind = "train", rank = t.name, cap = t.cap, at = t.at, cost = t.cost, level = t.level, book = t.book, quest = t.quest }
      plan.trainCost = plan.trainCost + (t.cost or 0); plan.cost = plan.cost + (t.cost or 0)
      ti = ti + 1
    end
    local r = st.r
    local extra = totalV > 0 and buffer * st.var / totalV or 0
    local safe = st.toolStep and 1 or math.ceil(st.expected + extra - 1e-9)
    if st.toolStep then tools[st.toolStep] = true end -- the rod is made here (one craft is enough)
    local step = { kind = "craft", r = r, from = st.from, to = st.to, start = st.start, toolStep = st.toolStep, expected = st.expected, safe = safe, buy = {}, prep = {}, use = {}, cost = 0 }
    -- learning the recipe first (once)
    if not learned[r] and ctx.acqK[r] ~= "known" then
      learned[r] = true
      step.learn, step.learnCost = ctx.acqK[r], ctx.acqC[r]
      if ctx.feeUnknown[r] then plan.feeUnknown = true end
      plan.recipeCost = plan.recipeCost + (ctx.acqC[r] or 0); plan.cost = plan.cost + (ctx.acqC[r] or 0)
      step.cost = step.cost + (ctx.acqC[r] or 0)
    end
    -- the quests a special teacher wants first, once per plan: named in the step, their buyable items on the shopping list (beta20)
    if step.learn == "trainer" then
      local grp = SU.RecipeSpecial(prof, r.s)
      if grp and not plan.questsNoted[grp] then
        plan.questsNoted[grp] = true
        local qs = SU.SpecialQuests(prof, r.s, ctx.fac)
        if #qs > 0 then
          step.quests = qs
          local holder = { use = {} } -- (not the step's own materials: the guide counts those against the crafts)
          for _, q in ipairs(qs) do for _, m in ipairs(q[3] or {}) do need(m[1], m[2], step, 0, holder) end end
          step.questUse = holder.use
        end
      end
    end
    ensureTool(r, step, 0)
    for _, g in ipairs(r.r or {}) do need(g[1], g[2] * safe, step, 0) end
    -- what comes out goes into the pool (bolts made for skill can feed later steps)
    if r.i then pool[r.i] = avail(r.i) + safe * (r.c or 1) end
    local ah = r.i and SU.AHPrice(r.i)
    step.resale = ah and ah * safe * (r.c or 1) or nil
    if step.resale then plan.resale = plan.resale + step.resale end
    plan.expected = plan.expected + st.expected
    plan.safe = plan.safe + safe
    plan.steps[#plan.steps + 1] = step
  end
  while tr[ti] do
    local t = tr[ti]
    if t.at < ctx.to then
      plan.steps[#plan.steps + 1] = { kind = "train", rank = t.name, cap = t.cap, at = t.at, cost = t.cost, level = t.level, book = t.book, quest = t.quest }
      plan.trainCost = plan.trainCost + (t.cost or 0); plan.cost = plan.cost + (t.cost or 0)
    end
    ti = ti + 1
  end
  -- buy lists: auction house / vendor / unknown
  plan.ah, plan.vendor, plan.other = {}, {}, {}
  for _, sh in pairs(shop) do
    local l = sh.src == "ah" and plan.ah or (sh.src == "vendor" and plan.vendor or plan.other)
    l[#l + 1] = sh
  end
  for _, l in ipairs({ plan.ah, plan.vendor, plan.other }) do table.sort(l, function(a, b) return a.id < b.id end) end
  return plan
end

-- beta25 (user 12.11.: "die anzeige materials dynamisch waechst bzw. abnimmt"): the materials still needed from the
-- current skill on - finished steps need nothing, the current one its share of the crafts still to do (expected crafts
-- from the skill to its end / expected crafts of the whole step), later ones all. A tool counts while a step needs it.
function SU.StepFinished(plan, prof, st, skill)
  if st.toolStep then return SU.Have(st.toolStep) > 0 or SU.StepDone(prof, "c:" .. st.r.s .. ":" .. st.to) end
  return skill >= st.to or SU.StepDone(prof, "c:" .. st.r.s .. ":" .. st.to)
end
-- the share of a step still to do at this skill (expected crafts from the skill to its end / expected crafts of the step)
function SU.StepFrac(st, skill)
  if st.toolStep or skill <= st.from or (st.expected or 0) <= 0 then return 1 end
  local rem = 0
  for x = skill, st.to - 1 do local c = SU.Chance(st.r, x); rem = rem + (c > 0 and 1 / c or 0) end
  return math.min(1, rem / st.expected)
end
local function inBags(id)
  local CL = FLT.CraftList
  if CL and CL.InBags then return CL.InBags(id) or 0 end
  return GetItemCount and GetItemCount(id) or 0
end
-- beta31 (user 12.11.: "First craft 7x Bolt of Silk Cloth" was not ticked after making 7, and the 33x two steps further
-- down should shrink with the bolts I have): every prep of the unfinished steps, in route order, takes what it needs
-- from the bags. out[pr] = { want = units needed now, have = from the bags, left = crafts still to do, key }. A prep of
-- the first open step found complete is latched (key "p:<spell>:<to>:<item>") so crafting the step itself (which uses the bolts up) does not
-- open it again; right-click opens it. Nested preps (bars for tubes) scale with their parent's crafts left.
function SU.PrepStatus(plan, prof, skill, out)
  out = out or {}
  local bag = {}
  local function b(id) if bag[id] == nil then bag[id] = inBags(id) end return bag[id] end
  local first = true -- only the preps of the first open step are latched (later ones still share the bags)
  for _, st in ipairs(plan.steps) do
    if st.kind == "craft" and st.prep then
      local fin = SU.StepFinished(plan, prof, st, skill)
      local latch = first and not fin
      if not fin then first = false end
      local frac = fin and 0 or SU.StepFrac(st, skill)
      if not fin then for id, n in pairs(st.use or {}) do bag[id] = b(id) - math.ceil(n * frac - 1e-6) end end
      for _, pr in ipairs(st.prep) do
        local s = out[pr] or {}; out[pr] = s
        s.key = "p:" .. st.r.s .. ":" .. st.to .. ":" .. tostring(pr.item)
        local par = pr.parent and out[pr.parent]
        local scale = par and (pr.parent.n > 0 and par.left / pr.parent.n or 0) or frac
        s.want = math.max(0, math.ceil(pr.total * scale - 1e-6))
        s.have = math.max(0, math.min(b(pr.item), s.want))
        bag[pr.item] = b(pr.item) - s.have
        s.left = math.ceil((s.want - s.have) / (pr.out or 1) - 1e-6)
        if fin then s.left = 0
        elseif SU.StepDone(prof, s.key) then s.left = 0
        elseif latch and s.left <= 0 and s.want > 0 then SU.SetStepDone(prof, s.key, true) end
        if s.left < 0 then s.left = 0 end
      end
    end
  end
  return out
end
function SU.RemainingMats(plan, prof, skill, out, prep)
  out = out or {}
  for k in pairs(out) do out[k] = nil end
  prep = prep or SU.PrepStatus(plan, prof, skill)
  local function add(use, f)
    for id, n in pairs(use) do
      if SU.IsToolItem(id) then out[id] = 1 else out[id] = (out[id] or 0) + n * f end
    end
  end
  for _, st in ipairs(plan.steps) do
    if st.kind == "craft" and st.use and not SU.StepFinished(plan, prof, st, skill) then
      add(st.use, SU.StepFrac(st, skill))
      -- the reagents of an intermediate only for the crafts of it still to do
      for _, pr in ipairs(st.prep or {}) do
        local s = prep[pr]
        if s and pr.n > 0 and s.left > 0 then add(pr.use, s.left / pr.n) end
      end
      if st.tool then out[st.tool] = 1 end
      if st.station then out[st.station] = 1 end
    end
  end
  for id, n in pairs(out) do out[id] = math.ceil(n - 1e-6); if out[id] <= 0 then out[id] = nil end end
  return out
end

-- the vendors of a recipe for my faction (for the map button)
function SU.RecipeVendors(r)
  local out, fac = {}, myFaction()
  for _, e in ipairs(r.src and r.src.v or {}) do if not e.fac or e.fac == fac or e.fac == "AH" then out[#out + 1] = e end end
  return out
end
-- the trainers of my faction who teach a recipe (Data/ProfessionFees.lua teach groups, 6.2.6-beta25); nil = no data
local teachIdx = {}
-- a recipe only special NPCs teach, after their quests (Data/ProfessionFees.lua teach group with special = true: the Discolored
-- Healing Potions of the Odd Child / Apothecary Renferrel). 6.12.0-beta19 (user 08.12.2026: sent to Silverpine with "Patterns
-- from vendors" off, and the NPC taught nothing before his quest): planned only with that switch on, and the step says so
local specialIdx = {}
function SU.RecipeSpecial(prof, spell)
  if not prof then return false end -- (the guide's tooltip asks without a profession)
  local idx = specialIdx[prof]
  if not idx then
    idx = {}
    local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
    for _, g in ipairs(f and f.teach or {}) do if g.special then for _, s in ipairs(g[2]) do idx[s] = g end end end
    specialIdx[prof] = idx
  end
  return idx[spell] or false
end
-- the quests such an NPC wants first that this character has not done yet: { { questID, name, { { item, n } ... } } ... } in
-- order (beta20, user 08.12.2026: "dafuer auch materialien braucht z.B. murloc augen ... mit einberechnen und auch davor im AH kaufen")
function SU.SpecialQuests(prof, spell, fac)
  local g = SU.RecipeSpecial(prof, spell)
  local out = {}
  for _, q in ipairs(g and g.quests and g.quests[fac or myFaction() or ""] or {}) do
    if not (FLT.IsQuestDone and FLT:IsQuestDone(q[1])) then out[#out + 1] = q end
  end
  return out
end
function SU.RecipeTrainers(prof, spell)
  local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
  if not (f and f.teach) then return nil end
  local idx = teachIdx[prof]
  if not idx then
    idx = {}
    for _, g in ipairs(f.teach) do for _, s in ipairs(g[2]) do idx[s] = g[1] end end
    teachIdx[prof] = idx
  end
  local ids = idx[spell]
  if not ids then return nil end
  local out, fac = {}, myFaction()
  for _, t in ipairs(FLT.PROFESSION_TRAINERS and FLT.PROFESSION_TRAINERS[prof] or {}) do
    if not fac or t[4] == "AH" or t[4] == fac then
      for _, id in ipairs(ids) do if id == t[1] then out[#out + 1] = t; break end end
    end
  end
  -- NPCs who are no profession trainers but teach some Forever recipes (Odd Child ..., 6.2.9)
  for _, id in ipairs(ids) do
    local t = FLT.PROFESSION_RANK_NPCS and FLT.PROFESSION_RANK_NPCS[id]
    if t and (not fac or t[4] == "AH" or t[4] == fac) then out[#out + 1] = t end
  end
  return #out > 0 and out or nil
end
-- which ranks a trainer teaches (1 Apprentice, 2 Journeyman, 4 Expert, 8 Artisan): seen at that trainer in game
-- (OneForAllDB.trainerRanks, 6.2.18-beta13) > Data/ProfessionFees.lua > the title ("Junior ..." = Apprentice only, "Master" =
-- all); second value true = only guessed (no data, no title rule)
function SU.TrainerMask(prof, t)
  local seen = type(OneForAllDB) == "table" and type(OneForAllDB.trainerRanks) == "table" and OneForAllDB.trainerRanks[t[1]]
  if type(seen) == "number" and seen > 0 then return seen, false end
  local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
  local m = f and ((f.trainers and f.trainers[t[1]]) or (f.trainerNames and f.trainerNames[t[2]]))
  if m then return m, false end
  local title = t[3] or ""
  if title:find("Junior", 1, true) then return 1, false end
  if title:find("Master", 1, true) then return 15, false end
  return 1, true -- Forever's own trainers: Apprentice only until seen
end
-- From which skill a trainer opens his window. In WoW Forever a trainer of a higher tier sends you away ("It's been so long since
-- I was a novice myself ... Try talking to Tarn or Mak") until you can learn the rank he teaches:
-- - 6.8.0-beta17 (Discord panoramix 02.12.: Timothy Worthington / Drakk Stonehand "won't train anyone below 200"): whoever
--   teaches Artisan, from 200;
-- - 6.10.0-beta10 (user 05.12.2026, screenshot: Una <Artisan Leatherworker> at skill 115 - the guide sent him there for Hillman's
--   Shoulders): a trainer whose lowest rank is Expert from 125, Journeyman from 50. The same steps as the skill conditions of
--   the trainers' greetings in the CMaNGOS classic-db (Una 125, Tarn 50, Mak any).
-- The ranks seen at the trainer and the data's count together (a window read once may lack the lower ranks).
-- Second value: the highest learn level he covers - the start of the next rank after the highest one he teaches (beta11, user
-- 05.12.2026, Tarn's window: he teaches Journeyman and lists recipes of 25 ... 125): Apprentice 50, Journeyman 125, Expert 200,
-- Artisan 300.
function SU.TrainerMinSkill(prof, t)
  local m = SU.TrainerMask(prof, t)
  local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
  local d = f and ((f.trainers and f.trainers[t[1]]) or (f.trainerNames and f.trainerNames[t[2]])) or 0
  local function has(b) return math.floor(m / b) % 2 == 1 or math.floor(d / b) % 2 == 1 end
  local up = (has(8) and 300) or (has(4) and 200) or (has(2) and 125) or 50
  if has(8) then return 200, up end
  if has(1) then return 0, up end
  if has(2) then return 50, up end
  if has(4) then return 125, up end
  return 0, up
end
-- Who teaches a recipe in WoW Forever (beta11). The classic lists (SU.RecipeTrainers) say which trainers teach it - but Forever
-- lowered many learn levels, and a recipe whose level now lies below the skill at which all its classic teachers open has moved
-- down a tier: Hillman's Shoulders (classic 130, the Expert trainers Una / Telonis; Forever 105) is taught by Tarn, who teaches
-- Journeyman (user 05.12.2026, screenshot of Tarn's window). Then the ordinary trainers whose levels cover it are named too.
-- Everything else stays as the lists say (Runed Truesilver Rod: only some trainers; Forever's own recipes: their special NPCs).
local regular = {}
function SU.RecipeTeachers(prof, r)
  local data = SU.RecipeTrainers(prof, r.s)
  if not data or #data == 0 or r.s >= 1000000 or not r.req then return data end
  local low
  for _, t in ipairs(data) do
    local x = SU.TrainerMinSkill(prof, t)
    if not low or x < low then low = x end
  end
  if low <= r.req then return data end
  local reg = regular[prof]
  if not reg then -- the ordinary trainers: everyone who teaches something in the classic lists
    reg = {}
    for _, g in ipairs(FLT.PROFESSION_FEES[prof].teach) do for _, id in ipairs(g[1]) do reg[id] = true end end
    regular[prof] = reg
  end
  local out, fac = {}, myFaction()
  for _, t in ipairs(FLT.PROFESSION_TRAINERS and FLT.PROFESSION_TRAINERS[prof] or {}) do
    if reg[t[1]] and (not fac or t[4] == "AH" or t[4] == fac) then
      local lo, up = SU.TrainerMinSkill(prof, t)
      if lo <= r.req and up >= r.req then out[#out + 1] = t end
    end
  end
  if #out == 0 then return data end
  for _, t in ipairs(data) do out[#out + 1] = t end
  return out
end
-- the trainers of a list who open their window at that skill (all of them if none is left)
function SU.ForSkill(prof, list, skill)
  if not list or (skill or 0) >= 200 then return list end
  local out = {}
  for _, t in ipairs(list) do
    if SU.TrainerMinSkill(prof, t) <= (skill or 0) then out[#out + 1] = t end
  end
  return #out > 0 and out or list
end
-- the nearest trainer that teaches a rank (Data/ProfessionFees.lua trainers; NPCs without data by their title)
function SU.TrainersFor(prof, rankName)
  local f = FLT.PROFESSION_FEES and FLT.PROFESSION_FEES[prof]
  -- Cooking / First Aid Expert and Artisan: book vendors / quest givers (beta15)
  for _, rk in ipairs(f and f.ranks or {}) do
    if rk[1] == rankName and rk.npcs then
      local out, fac = {}, myFaction()
      for _, id in ipairs(rk.npcs) do
        local t = FLT.PROFESSION_RANK_NPCS and FLT.PROFESSION_RANK_NPCS[id]
        if t and (not fac or t[4] == "AH" or t[4] == fac) then out[#out + 1] = t end
      end
      return out
    end
  end
  local bit = ({ Apprentice = 1, Journeyman = 2, Expert = 4, Artisan = 8 })[rankName] or 1
  local out, fac = {}, myFaction()
  for _, t in ipairs(FLT.PROFESSION_TRAINERS and FLT.PROFESSION_TRAINERS[prof] or {}) do
    local side = t[4]
    if not fac or side == "AH" or side == fac then
      local m = SU.TrainerMask(prof, t)
      if math.floor(m / bit) % 2 == 1 then out[#out + 1] = t end
    end
  end
  return out
end

-- Auctionator shopping list ("OneForAll Skill-Up"): exact searches with the amount
-- (plan.ah = { { id, n } }; the Profit page passes its own list and name, 6.2.6-beta28).
-- 6.2.7-beta3 (user 13.11.: "pruefen ob der skill up guide das richtig uebergibt"): Auctionator searches by name, and an
-- item the client has not loaded yet has none - it fell out of the list without a word. Missing names are requested and
-- the list is sent up to 2 s later; done(ok, missing) is called once at the end (missing = items still without a name).
local function itemNameOf(id)
  local CI = C_Item -- looked up live (the file-level GetItemInfo is fixed at load)
  local n = CI and CI.GetItemNameByID and call(CI.GetItemNameByID, id)
  if not n then n = call((CI and CI.GetItemInfo) or _G.GetItemInfo, id) end
  return n
end
-- TSM has no shopping list API: the list as one TSM search (Browse tab) ("Name/exact/x20;Name/exact/x5") to copy and paste
function SU.TSMSearch(plan)
  local terms, missing = {}, 0
  for _, sh in ipairs(plan and plan.ah or {}) do
    local name = itemNameOf(sh.id)
    if name then terms[#terms + 1] = name .. "/exact" .. ((tonumber(sh.n) or 0) > 0 and ("/x" .. math.floor(sh.n)) or "")
    else
      missing = missing + 1
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, sh.id) end
    end
  end
  return table.concat(terms, ";"), #terms, missing
end
-- the patterns the plan buys at the auction house (6.18.0-beta7, user 17.12.2026: "wäre cool wenn man die auction house pattern auch
-- gleich an auctionator übergibt"), for the head of the shopping list: { {id = recipe item, n = 1} } - not those known (known =
-- spell -> true of the profession state), ticked off in the guide or already in the bags
function SU.AHPatterns(plan, prof, known)
  local out, seen = {}, {}
  local function add(s)
    local r = s.r
    if not (s.learn == "ah" and r and r.ri) or seen[r.ri] then return end
    seen[r.ri] = true
    if (known and known[r.s]) or (IsPlayerSpell and IsPlayerSpell(r.s)) or (SU.StepDone and SU.StepDone(prof, "l:" .. r.s)) then return end
    if GetItemCount and (GetItemCount(r.ri, true) or 0) > 0 then return end
    out[#out + 1] = { id = r.ri, n = 1 }
  end
  for _, st in ipairs(plan and plan.steps or {}) do
    if st.kind == "craft" then add(st); for _, pr in ipairs(st.prep or {}) do add(pr) end end
  end
  return out
end
-- the shopping list to Auctionator or, without it, to TSM (copy popup); done(ok, missing) as SendToAuctionator
function SU.SendShopping(plan, listName, done, tries)
  if SU.ShoppingTarget() ~= "tsm" then return SU.SendToAuctionator(plan, listName, done) end
  tries = tries or 0
  local text, n, missing = SU.TSMSearch(plan)
  if missing > 0 and tries < 4 and C_Timer and C_Timer.After then
    C_Timer.After(0.5, function() SU.SendShopping(plan, listName, done, tries + 1) end)
    return nil
  end
  local ok = n > 0 and FLT.UI and FLT.UI.ShowTSMSearch and (FLT.UI.ShowTSMSearch(text, listName) ~= false) or false
  if done then done(ok and true or false, missing, "tsm") end
  return ok
end
function SU.SendToAuctionator(plan, listName, done, tries)
  local a = atr()
  if not (a and a.CreateShoppingList and a.ConvertToSearchString and plan) then if done then done(false, 0) end return false end
  tries = tries or 0
  local missing = 0
  for _, sh in ipairs(plan.ah or {}) do
    if not itemNameOf(sh.id) then
      missing = missing + 1
      if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, sh.id) end
    end
  end
  if missing > 0 and tries < 4 and C_Timer and C_Timer.After then
    C_Timer.After(0.5, function() SU.SendToAuctionator(plan, listName, done, tries + 1) end)
    return nil -- sent later
  end
  local terms = {}
  for _, sh in ipairs(plan.ah or {}) do
    local name = itemNameOf(sh.id)
    if name then
      local s = call(a.ConvertToSearchString, CALLER, { searchString = name, isExact = true, quantity = sh.n })
      if s then terms[#terms + 1] = s end
    end
  end
  local ok = #terms > 0 and pcall(a.CreateShoppingList, CALLER, listName or "OneForAll Skill-Up", terms) or false
  if done then done(ok, missing) end
  return ok
end

-- Merchant prices (only items of the planned professions; once per merchant visit) ---------------------------------
local wanted
local function wantedItems()
  if wanted then return wanted end
  wanted = {}
  for prof in pairs(SU.PROFS) do
    for _, r in ipairs(FLT.PROFESSION_RECIPES and FLT.PROFESSION_RECIPES[prof] or {}) do
      for _, g in ipairs(r.r or {}) do wanted[g[1]] = true end
      if r.ri then wanted[r.ri] = true end
    end
  end
  return wanted
end
function SU.ReadMerchant()
  -- (6.5.0-beta7: through QoL.MerchantInfo - the modern client has no GetMerchantItemInfo, so prices were never read here)
  local Q = FLT.QoL
  if type(OneForAllDB) ~= "table" then return end
  if not (Q and Q.MerchantInfo) then -- (QoL.lua not loaded: the old calls)
    if not (GetMerchantNumItems and GetMerchantItemInfo) then return end
    Q = { MerchantNum = function() return GetMerchantNumItems() or 0 end,
      MerchantItemID = function(i) local id = GetMerchantItemID and GetMerchantItemID(i)
        if not id and GetMerchantItemLink then local l = GetMerchantItemLink(i); id = l and tonumber(l:match("item:(%d+)")) end; return id end,
      MerchantInfo = function(i) local n, _, p, q, a, pu, _, e = GetMerchantItemInfo(i); return n, p, q, a, pu, e end }
  end
  local w = wantedItems()
  for i = 1, Q.MerchantNum() do
    local id = Q.MerchantItemID(i)
    if id and w[id] then
      local _, price, qty, avail, _, extended = Q.MerchantInfo(i)
      if type(avail) == "number" then -- -1 = no limit, else the stock left
        OneForAllDB.merchantLimited = OneForAllDB.merchantLimited or {}
        local ml = OneForAllDB.merchantLimited
        if avail < 0 then ml[id] = "u" elseif ml[id] ~= "u" then ml[id] = true end
      end
      if type(price) == "number" and price > 0 and not extended then
        OneForAllDB.merchantPrices = OneForAllDB.merchantPrices or {}
        OneForAllDB.merchantPrices[id] = math.floor(price / math.max(1, tonumber(qty) or 1) + 0.5)
      end
    end
  end
end
-- when the auction house was last scanned: our own note of Auctionator's database updates, and Auctionator's own scan
-- times (its saved state; read only)
function SU.LastScan()
  local t = type(OneForAllDB) == "table" and type(OneForAllDB.skillUp) == "table" and OneForAllDB.skillUp.lastAH or nil
  local st = type(Auctionator) == "table" and type(Auctionator.SavedState) == "table" and Auctionator.SavedState or nil
  if st then
    for _, k in ipairs({ "TimeOfLastGetAllScan", "TimeOfLastReplicateScan", "TimeOfLastBrowseScan" }) do
      local v = tonumber(st[k]); if v and (not t or v > t) then t = v end
    end
  end
  return t
end
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "MERCHANT_SHOW")
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" then SU.ReadMerchant(); return end
  -- PLAYER_LOGIN: Auctionator is loaded by now; its database update (a scan or a search) is noted and the page refreshed
  local a = atr()
  if a and type(a.RegisterForDBUpdate) == "function" then
    pcall(a.RegisterForDBUpdate, CALLER, function()
      if type(OneForAllDB) == "table" then OneForAllDB.skillUp = OneForAllDB.skillUp or {}; OneForAllDB.skillUp.lastAH = time and time() or nil end
      if SU._onDB then SU._onDB() end
      if SU._onScan then SU._onScan() end -- Armory > T0.5 quests
    end)
  end
end)
SU._reset = function() wanted = nil end -- tests

-- (6.4.1 - 6.6.0-beta16: learn levels that were estimates (rw) were raised to the trainer requirement of CMaNGOS classic-db in
-- Data/ProfessionFees.lua. Removed in 6.6.0-beta17, user 30.11.2026 "passen die lernstufen jetzt?": for Blacksmithing, Leatherworking and
-- Tailoring WoW Forever teaches 204 recipes earlier than Classic (mostly 25 points) - our web-list values were right (wowforever.ninja,
-- questing.wiki; checked against the trainer requirements players recorded in game, 202 of 204 matching), the classic ones not. A
-- requirement read at a trainer in the game (TrainerSpells) still replaces an estimate.)
