local _, FLT = ...
-- Quality of Life, Buffs: Buff reminder.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local db, inCombat, now = P.db, P.inCombat, P.now

-- ---------------------------------------------------------------------------
-- Buff reminder (6.0.1, user 31.10.): own buffs (e.g. Demon Skin) with a time in seconds. When one has less time
-- left - or ran out after it was up - a small popup says so; a click on its icon casts the buff again. It goes away by
-- itself once the buff is back. The popup can be dragged, its place is remembered (qol.buffPopupPos).
-- Checks: UNIT_AURA (player, short debounce) plus ONE timer to the next moment a buff reaches its time; the 1 s
-- countdown only runs while the popup is shown. The list lives in OneForAllCharDB.buffReminders = { [spell name] = seconds }
-- (per character since 6.2.13; before: qol.buffReminders for the whole account, copied to each character once).
-- ---------------------------------------------------------------------------
local checkBuffs, buffAura, syncBuffButton, inCapital, layoutCard, noteRanks -- set in the block below (keeps the file under 200 locals)
do
  -- per character since 6.2.13 (user 20.11.: "den buff-reminder characterbezogen machen"): OneForAllCharDB.buffReminders /
  -- .buffIDs; a character without its own list starts with a copy of the old account-wide one (qol.buffReminders), so
  -- nobody loses entries - then each character keeps its own. Without the character table (very early): the account one.
  local function charList(field)
    local c = OneForAllCharDB
    if type(c) ~= "table" then
      local d = db(); if not d then return {} end
      d[field] = d[field] or {}
      return d[field]
    end
    if type(c[field]) ~= "table" then
      local d, copy = db(), {}
      -- (only a character from before 6.2.13 takes the old account list over; a new character - c.fresh, Core.lua - starts empty:
      -- 6.12.0, user 08.12.2026: his new paladin showed his priest's buffs)
      if not c.fresh then for k, v in pairs(d and d[field] or {}) do copy[k] = v end end
      c[field] = copy
    end
    return c[field]
  end
  local function buffList() return charList("buffReminders") end
  -- the spell / item ID of each watched buff (6.2.0, user 07.11.: after switching the client from English to German the
  -- saved English names matched nothing): qol.buffIDs[key] = spell ID or "i<item ID>". The list keys stay names in the
  -- client's language (the cast buttons need them); migrateBuffs() renames them when the client language changed.
  local function buffIDs() return charList("buffIDs") end
  -- Where a buff reminds (6.10.0-beta15, user 06.12.2026: presets for raid / dungeon / PvP - "pro buff vier schalter"; Discord
  -- coholic2110 "Seperate Buff reminder for Raids / Dungeons / Open World"): OneForAllCharDB.buffWhere[key] = mask of
  -- 1 open world, 2 dungeon, 4 raid, 8 battleground / arena; no entry = everywhere. A buff not wanted where you are gives no card.
  local function buffWhere() return charList("buffWhere") end
  local function situation()
    local inside, kind
    if IsInInstance then inside, kind = IsInInstance() end
    if not inside then return 1 end
    return (kind == "party" and 2) or (kind == "raid" and 4) or ((kind == "pvp" or kind == "arena") and 8) or 1
  end
  function QoL.BuffWhere(name)
    local m = tonumber(buffWhere()[name])
    return (m and m > 0 and m < 15) and m or 15
  end
  -- For which specs a buff reminds (6.13.0-beta2 / beta3, user 08.12.2026: "eine spalte spec ... standardmaessig auf all ... dann gilt
  -- der buff reminder nur wenn man diesen spec im gearplanner ausgewaehlt hat", "dropdown mit multi auswahl"):
  -- OneForAllCharDB.buffSpecs[key] = mask of the class's specs (bit 2^(i-1) = spec i of the Gear Planner's list), no entry = every
  -- spec. The spec in use: the one picked there, else (active spec, an own weight profile, a Pawn scale) the one your talents make.
  local function buffSpecs() return charList("buffSpecs") end
  local function specNow()
    local GV = FLT.GearValue
    if not (GV and GV.Specs) then return nil end
    local ok, _, pick, auto = pcall(GV.Specs)
    if not ok then return nil end
    return type(pick) == "number" and pick or auto
  end
  function QoL.BuffSpecs(name) local m = tonumber(buffSpecs()[name]); return m and m > 0 and m or nil end
  -- mask nil / 0 / every spec of the class = every spec (no entry)
  function QoL.SetBuffSpecs(name, mask, count)
    if not buffList()[name] then return end
    mask = tonumber(mask)
    if mask and (mask <= 0 or (count and mask >= 2 ^ count - 1)) then mask = nil end
    buffSpecs()[name] = mask
    checkBuffs()
  end
  function QoL.BuffSpecChanged() if QoL.Get("buffReminder") and next(buffSpecs()) then checkBuffs() end end
  -- weapon enchants (6.0.3, user 01.11.: oils, sharpening stones, poisons): key "<item name>@mh" / "@oh"
  local SLOTS = { mh = 16, oh = 17 }
  local SLOT_LABEL = { mh = N"main hand", oh = N"off hand" } -- shown with L[...]
  local function weapon(key) -- item name, slot id, "mh"/"oh" (nil for normal buffs)
    local item, hand = tostring(key):match("^(.+)@(%a%a)$")
    if item and SLOTS[hand] then return item, SLOTS[hand], hand end
  end
  QoL.BuffWeapon = weapon
  local function label(key)
    local item, _, hand = weapon(key)
    return item and (item .. " (" .. L[SLOT_LABEL[hand]] .. ")") or key
  end
  QoL.BuffLabel = label
  function QoL.GetBuffReminders()
    local out = {}
    for name, sec in pairs(buffList()) do out[#out + 1] = { name = name, sec = sec, label = label(name) } end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
  end
  -- icons of buffs that are no spell of yours (Well Fed, flasks, buffs from others; user 05.11.: question mark):
  -- taken from the aura when it is up, kept in OneForAllDB.qol.buffIcons
  local function noteIcon(name, icon)
    if not icon or FLT.IsSecret(icon) then return end
    local d = db(); if not d then return end
    d.buffIcons = d.buffIcons or {}
    if d.buffIcons[name] ~= icon then d.buffIcons[name] = icon end
  end
  local function spellIcon(name)
    local item, slot = weapon(name)
    if item then
      local ok, tex = pcall(function()
        local id = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(item) or (GetItemInfoInstant and GetItemInfoInstant(item))
        local icon = id and (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or (GetItemIcon and GetItemIcon(id)))
        return icon or (GetInventoryItemTexture and GetInventoryItemTexture("player", slot))
      end)
      return ok and tex or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local ok, tex = pcall(function()
      if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(name) end
      return GetSpellTexture and GetSpellTexture(name)
    end)
    if ok and tex then return tex end
    local d = db()
    return d and d.buffIcons and d.buffIcons[name] or "Interface\\Icons\\INV_Misc_QuestionMark"
  end
  QoL.BuffIcon = spellIcon
  -- expiration time (0 = no duration) and duration; nil when not on you; false when the game does not tell (in combat
  -- newer clients may keep aura data secret - then the card keeps its state, see checkBuffs)
  local weaponDur = {} -- the longest time seen per weapon key = the full duration for the bar
  -- shaman weapon imbues (user 05.11., Discord "Flametongue Weapon"): the spell puts an enchant on the main hand weapon,
  -- not a buff on you - read like an oil on the main hand
  -- user 05.11.: matched by name in the client's language (German "Waffe der Flammenzunge"): the names of the rank 1
  -- spells Rockbiter 8017, Flametongue 8024, Frostbrand 8033, Windfury 8232; "Weapon" / "Waffe" in the name as fallback
  local imbueNames
  local function imbue(name)
    if type(name) ~= "string" or not (UnitClass and select(2, UnitClass("player")) == "SHAMAN") then return false end
    if not imbueNames then
      imbueNames = {}
      for _, id in ipairs({ 8017, 8024, 8033, 8232 }) do
        local ok, n = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or (GetSpellInfo and GetSpellInfo(id)) end)
        if ok and type(n) == "string" then imbueNames[n] = true end
      end
    end
    return imbueNames[name] or name:find("Weapon") or name:find("Waffe") or false
  end
  -- tracking (6.2.2, user 09.11.: Find Herbs / Find Minerals as suggestions for gatherers): not a buff on you but the
  -- minimap's tracking - read from there (no duration: 0 = on, nil = off; nil from tracking() = not a tracking spell)
  local TRACKING = { 2383, 2580, 2481 } -- Find Herbs, Find Minerals, Find Treasure (dwarves)
  QoL.TRACKING = TRACKING
  local trackNames, trackCount = {}, 0
  local function tracking(name)
    if trackCount < #TRACKING then -- (again until the client has named all three)
      trackCount = 0
      for _, id in ipairs(TRACKING) do
        local ok, n = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or (GetSpellInfo and GetSpellInfo(id)) end)
        if ok and type(n) == "string" then trackNames[n] = id; trackCount = trackCount + 1 end
      end
    end
    local id = trackNames[name]
    if not id then return nil end
    local M = C_Minimap
    if M and M.GetNumTrackingTypes and M.GetTrackingInfo then
      local ok, num = pcall(M.GetNumTrackingTypes)
      for i = 1, (ok and tonumber(num) or 0) do
        local ok2, a, _, c = pcall(M.GetTrackingInfo, i) -- Classic: name, texture, active; newer: one table
        if ok2 then
          local n, active, sid = a, c, nil
          if type(a) == "table" then n, active, sid = a.name, a.active, a.spellID end
          if sid == id or n == name then return active and true or false end
        end
      end
    end
    if GetTrackingTexture then
      local ok, tex = pcall(GetTrackingTexture)
      local ok2, mine = pcall(function() return C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or (GetSpellTexture and GetSpellTexture(id)) end)
      if ok and ok2 then return tex ~= nil and tex == mine end
    end
    return nil
  end
  -- Buff families (6.10.0-beta15, user 06.12.2026: "ein magier hat zum beispiel arkane brillianz und arkane intelligenz. das
  -- funktioniert aber zusammen nicht"): buffs that replace each other count as one. A watched buff is up as soon as ANY buff of its
  -- family is on you (Arcane Brilliance took Arcane Intellect off - the reminder said it had run out). When both of a family are
  -- watched and due, only one card is shown: the group version while you are in a group, else the single one; of two that
  -- follow each other (Demon Skin -> Demon Armor) the later one once you know it. Rank 1 spell IDs, named by the client in its
  -- language. { single, group } - or { earlier, later, up = true }.
  local FAMILIES = {
    { 1459, 23028 }, -- Arcane Intellect / Arcane Brilliance
    { 1243, 21562 }, -- Power Word: Fortitude / Prayer of Fortitude
    { 14752, 27681 }, -- Divine Spirit / Prayer of Spirit
    { 976, 27683 }, -- Shadow Protection / Prayer of Shadow Protection
    { 1126, 21849 }, -- Mark of the Wild / Gift of the Wild
    { 19740, 25782 }, { 19742, 25894 }, { 20217, 25898 }, { 20911, 25899 }, { 1038, 25895 }, { 19977, 25890 }, -- Blessing / Greater Blessing of Might, Wisdom, Kings, Sanctuary, Salvation, Light
    { 687, 706, up = true }, -- Demon Skin -> Demon Armor
    { 168, 7302, up = true }, -- Frost Armor -> Ice Armor
  }
  local famOf, famNamed = {}, 0 -- [buff name] = { first name, second name, fam }
  local function family(name)
    if famNamed < #FAMILIES then -- (again until the client has named them all)
      famNamed = 0
      for _, f in ipairs(FAMILIES) do
        local a, b
        pcall(function()
          local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
          if get then a, b = get(f[1]), get(f[2]) end
        end)
        if type(a) == "string" and type(b) == "string" and not FLT.IsSecret(a, b) and a ~= b then
          famNamed = famNamed + 1
          local e = { a, b, f }
          famOf[a], famOf[b] = e, e
        end
      end
    end
    return famOf[name]
  end
  QoL._buffFamily = family -- tests
  -- 6.11.0-beta35 (Discord r1dic 07.12.2026: "Mage Armors override each other but are tracked independently"): buffs of which only
  -- ONE can be up, though none is the other's group or later version - with one of them on you the others are not due, and of
  -- several watched ones that are due only one card shows. Rank 1 spell IDs.
  local RIVALS = { { 168, 7302, 6117 } } -- Frost Armor, Ice Armor, Mage Armor
  local rivalOf, rivalsNamed = {}, false
  local function rivals(name)
    if not rivalsNamed then
      rivalsNamed = true
      for _, r in ipairs(RIVALS) do
        local names = {}
        pcall(function()
          local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
          for _, id in ipairs(r) do
            local n = get and get(id)
            if type(n) == "string" and not FLT.IsSecret(n) then names[#names + 1] = n end
          end
        end)
        if #names < #r then rivalsNamed = false end -- (again until the client has named them all)
        for _, n in ipairs(names) do rivalOf[n] = names end
      end
    end
    return rivalOf[name]
  end
  QoL._buffRivals = rivals -- tests
  -- of two watched buffs of one family that are both due: the one whose card is shown
  local function familyPick(e)
    local f = e[3]
    if f.up then
      local known = (IsPlayerSpell and IsPlayerSpell(f[2])) or (IsSpellKnown and IsSpellKnown(f[2]))
      return known and e[2] or e[1]
    end
    local grouped = (IsInGroup and IsInGroup()) or (GetNumGroupMembers and (GetNumGroupMembers() or 0) > 0)
    return grouped and e[2] or e[1]
  end
  local findBuff
  local castDur = {} -- [buff name] = how long that very buff lasts (the group version lasts longer than the single one)
  local function findOne(name, sibling)
    local tr = tracking(name)
    if tr ~= nil then if tr then return 0, 0 end return end
    local item, slot = weapon(name)
    if not item and imbue(name) then item, slot = name, 16 end
    if item then -- expiration, duration, charges of the temporary enchant on that weapon
      if not GetWeaponEnchantInfo then return end
      local hasMH, mhMs, mhCharges, _, hasOH, ohMs, ohCharges = GetWeaponEnchantInfo()
      local has, ms, charges
      if slot == 16 then has, ms, charges = hasMH, mhMs, mhCharges else has, ms, charges = hasOH, ohMs, ohCharges end
      if FLT.IsSecret(has, ms, charges) then return false end
      if not has then return end
      local left = (tonumber(ms) or 0) / 1000
      if left > (weaponDur[name] or 0) then weaponDur[name] = left end
      return now() + left, weaponDur[name], tonumber(charges) or 0
    end
    -- go through the buffs ourselves (idea from GitHub #34, 05.11.): in combat the live client keeps some aura
    -- names secret; AuraUtil.FindAuraByName then just finds nothing ("run out"), here a secret one means "unknown"
    local get = type(C_UnitAuras) == "table" and C_UnitAuras.GetAuraDataByIndex
    if get then
      for i = 1, 40 do
        local ok, a = pcall(get, "player", i, "HELPFUL")
        if not ok then return false end
        if not a then return end
        if FLT.IsSecret(a.name) then return false end
        if a.name == name then
          noteIcon(name, a.icon)
          if not sibling and a.spellId and not FLT.IsSecret(a.spellId) and not buffIDs()[name] then buffIDs()[name] = a.spellId end
          if FLT.IsSecret(a.expirationTime, a.duration) then return false end
          if (a.duration or 0) > 0 then castDur[name] = a.duration end
          return a.expirationTime or 0, a.duration or 0
        end
      end
      return
    end
    if type(AuraUtil) == "table" and AuraUtil.FindAuraByName then
      local ok, n, icon, _, _, dur, exp = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
      if ok and n and not FLT.IsSecret(n) then noteIcon(name, icon) end
      if not ok or FLT.IsSecret(n) then return false end
      if n and FLT.IsSecret(exp, dur) then return false end
      if n and (dur or 0) > 0 then castDur[name] = dur end
      if n then return exp or 0, dur or 0 end
      return
    end
    for i = 1, 40 do
      local n, _, _, _, dur, exp = UnitBuff("player", i)
      if not n then return end
      if FLT.IsSecret(n, exp, dur) then return false end
      if n == name then return exp or 0, dur or 0 end
    end
  end
  -- the buff itself, else the other one of its family
  findBuff = function(name)
    local exp, dur, charges = findOne(name)
    if exp == false then -- not all readable: the other one of the family may be among the buffs that are
      local e = family(name)
      local exp2, dur2, charges2
      if e then exp2, dur2, charges2 = findOne(e[1] == name and e[2] or e[1], true) end
      if exp2 then return exp2, dur2, charges2 end
    end
    if exp == nil then
      local e = family(name)
      if e then exp, dur, charges = findOne(e[1] == name and e[2] or e[1], true) end
      if exp == nil then
        for _, n in ipairs(rivals(name) or {}) do
          if exp == nil and n ~= name then exp, dur, charges = findOne(n, true) end
        end
      end
    end
    return exp, dur, charges
  end
  -- buffs you cast again in combat (user 01.11.: the card stayed after rebuffing in combat): the card goes away at once;
  -- after combat the real check takes over again
  local renewed, wasDue = {}, {}
  local oldExp = {} -- [buff name] = its end before the cast: the cast's event comes before the new aura, the old one is still read then

  -- Cards (user 31.10. mock-up): gold frame, big icon, the buff's name in gold, a grey line, a thin time bar at the
  -- bottom. Up to 4 under each other (the most urgent on top). Left-click the icon: cast it (secure button, made /
  -- changed only out of combat); right-click a card: not now; drag a card: move all (place in qol.buffPopupPos).
  local MAXC, CARD_W, CARD_H, GAP, ICON = 4, 270, 64, 6, 46
  local holder, cards, secures, due = nil, {}, {}, {}
  local testUntil = 0 -- "Test" in Quality of Life shows the cards for 10 s (user 01.11.)
  local buffSeen, buffDur, buffExp = {}, {}, {}
  -- snoozed (6.1.4, user 05.11.: Battle Shout while fishing): no card until the buff is up again or cast again
  local snoozed = {}
  local buffToken, buffDebounce, buffTicker = 0, false, nil
  local function scheduleBuffCheck(delay)
    buffToken = buffToken + 1
    local my = buffToken
    C_Timer.After(math.max(0.1, delay), function() if my == buffToken then checkBuffs() end end)
  end
  local function barColor()
    local c = type(RAID_CLASS_COLORS) == "table" and UnitClass and RAID_CLASS_COLORS[select(2, UnitClass("player")) or ""]
    if c then return c.r, c.g, c.b end
    return 0.58, 0.51, 0.79
  end
  local function paintCard(c)
    local exp, dur, charges = findBuff(c.spell)
    if exp == false then exp, dur, charges = nil, nil, nil end
    if not exp and buffExp[c.spell] then exp = buffExp[c.spell] end -- not readable (combat): the time we know
    local left = exp and exp > 0 and (exp - now()) or 0
    local item, _, hand = weapon(c.spell)
    local pre = item and ((L[SLOT_LABEL[hand]]:gsub("^%l", string.upper)) .. "  ") or ""
    local extra = (charges and charges > 0) and ("  |cff9d9d9d" .. string.format(L["%d charges"], charges) .. "|r") or ""
    if item and QoL.Count(item) == 0 then extra = extra .. "  |cffff6040" .. L["none in bags"] .. "|r" end
    if left > 0 then
      c.sub:SetText(pre .. L["Running out"] .. string.format("  |cffffd100%d:%02d|r", math.floor(left / 60), math.floor(left % 60)) .. extra)
    else
      c.sub:SetText(item and (pre .. L["run out"] .. extra) or L["Buff has run out"])
    end
    c.charges:SetText((charges and charges > 0) and tostring(charges) or "")
    if left > 0 then
      c.time:SetText(left >= 60 and (math.ceil(left / 60) .. "m") or tostring(math.floor(left)))
    else c.time:SetText("|cffff5050!|r") end
    dur = (dur and dur > 0) and dur or buffDur[c.spell]
    local frac = (dur and dur > 0) and math.max(0, math.min(1, left / dur)) or 0
    c.bar:SetWidth(math.max(1, (c.barW or (CARD_W - 24)) * frac)); c.bar:SetShown(frac > 0)
  end
  local function tick() for _, c in ipairs(cards) do if c:IsShown() then paintCard(c) end end end
  local function scale() return math.max(0.5, math.min(1.5, (tonumber(QoL.Get("buffScale")) or 100) / 100)) end
  local function makeHolder()
    holder = CreateFrame("Frame", "OneForAllBuffReminder", UIParent)
    holder:SetScale(scale())
    holder:SetSize(CARD_W, CARD_H); holder:SetFrameStrata("MEDIUM"); holder:SetClampedToScreen(true); holder:SetMovable(true)
    local pos = QoL.Get("buffPopupPos")
    if type(pos) == "table" then holder:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos[1], pos[2]) else holder:SetPoint("TOP", UIParent, "TOP", 0, -160) end
    holder:SetScript("OnShow", function() if not buffTicker and C_Timer.NewTicker then buffTicker = C_Timer.NewTicker(1, tick) end end)
    holder:SetScript("OnHide", function() if buffTicker then buffTicker:Cancel(); buffTicker = nil end end)
    holder:Hide()
  end
  -- normal: a card with name and time (cards under each other); icon only (user 01.11.): the icon with the time on
  -- it and the bar as wide as the icon (icons next to each other)
  function layoutCard(c)
    local only = QoL.Get("buffIconOnly")
    local i = c.i
    c.iconX, c.iconY = only and 4 or 10, only and -4 or -6
    c:SetSize(only and (ICON + 8) or CARD_W, only and (ICON + 16) or CARD_H)
    c:ClearAllPoints()
    if i == 1 then c:SetPoint("TOPLEFT")
    elseif only then c:SetPoint("TOPLEFT", cards[i - 1], "TOPRIGHT", GAP, 0)
    else c:SetPoint("TOPLEFT", cards[i - 1], "BOTTOMLEFT", 0, -GAP) end
    c.icon:ClearAllPoints(); c.icon:SetPoint("TOPLEFT", c.iconX, c.iconY)
    if c.zz then c.zz:ClearAllPoints(); if only then c.zz:SetPoint("BOTTOMRIGHT", c, "TOPRIGHT", 0, 0) else c.zz:SetPoint("TOPRIGHT", -6, -4) end end
    c.title:SetShown(not only); c.sub:SetShown(not only); c.time:SetShown(only and true or false); c.charges:SetShown(only and true or false)
    c.barBg:ClearAllPoints()
    if only then c.barBg:SetPoint("TOPLEFT", c.icon, "BOTTOMLEFT", 0, -4); c.barBg:SetPoint("TOPRIGHT", c.icon, "BOTTOMRIGHT", 0, -4); c.barW = ICON
    else c.barBg:SetPoint("BOTTOMLEFT", 12, 6); c.barBg:SetPoint("BOTTOMRIGHT", -12, 6); c.barW = CARD_W - 24 end
  end
  local function setFlash(c, on) if FLT.UI.Glow then FLT.UI.Glow(c.iconBox, on) end end -- (UI/Widgets.lua)
  local function card(i)
    if cards[i] then return cards[i] end
    local c = CreateFrame("Frame", nil, holder); c.i = i
    c:EnableMouse(true); c:RegisterForDrag("LeftButton")
    -- no frame any more, a plain dark card (user 01.11.: cleaner)
    c.back = c:CreateTexture(nil, "BACKGROUND"); c.back:SetAllPoints(); c.back:SetColorTexture(0.04, 0.04, 0.05, 0.78)
    c.icon = c:CreateTexture(nil, "ARTWORK"); c.icon:SetSize(ICON, ICON)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = CreateFrame("Frame", nil, c); ring:SetPoint("TOPLEFT", c.icon, -1, 1); ring:SetPoint("BOTTOMRIGHT", c.icon, 1, -1)
    FLT.UI.RoundRect(c, ring, "OVERLAY", 0, 6, 0, 0.62, 0.48, 0.26, 0.9, FLT.UI.ASSET_ROOT .. "window_ring")
    c.title = FLT.NewFS(c, nil, "OVERLAY", "GameFontNormalLarge"); c.title:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, -5)
    c.title:SetTextColor(1, 0.82, 0.20)
    c.sub = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlight"); c.sub:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -4)
    c.sub:SetTextColor(0.80, 0.78, 0.72)
    -- icon only: the time left on the icon
    c.time = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlight"); c.time:SetPoint("BOTTOM", c.icon, "BOTTOM", 0, 2)
    do local font = c.time:GetFont(); if font then c.time:SetFont(font, 13, "OUTLINE") end end
    c.charges = FLT.NewFS(c, nil, "OVERLAY", "GameFontHighlightSmall"); c.charges:SetPoint("TOPRIGHT", c.icon, "TOPRIGHT", -2, -2)
    do local font = c.charges:GetFont(); if font then c.charges:SetFont(font, 11, "OUTLINE") end end
    c.barBg = c:CreateTexture(nil, "ARTWORK"); c.barBg:SetColorTexture(0.12, 0.12, 0.14, 0.95); c.barBg:SetHeight(4)
    c.bar = c:CreateTexture(nil, "OVERLAY"); c.bar:SetColorTexture(barColor()); c.bar:SetHeight(4); c.bar:SetPoint("BOTTOMLEFT", c.barBg, "BOTTOMLEFT")
    c:SetScript("OnDragStart", function() if not inCombat() then holder:StartMoving() end end)
    c:SetScript("OnDragStop", function()
      holder:StopMovingOrSizing()
      local x, y = holder:GetCenter()
      if x and y then QoL.Set("buffPopupPos", { math.floor(x + 0.5), math.floor(y + 0.5) }) end
      syncBuffButton() -- the cast buttons follow
    end)
    c:SetScript("OnMouseUp", function(self, button)
      if button == "RightButton" and self.spell then QoL.SnoozeBuff(self.spell) end -- snooze: until it is up again
    end)
    c:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(label(self.spell or ""), 1, 0.82, 0)
      GameTooltip:AddLine(L["Click the icon to cast it again."], 1, 1, 1)
      GameTooltip:AddLine(L["Zz or right-click: snooze until you cast it again. Drag: move."], 0.75, 0.75, 0.75); GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- snooze button (user 05.11.): sleeps until the buff is up again
    c.zz = CreateFrame("Button", nil, c); c.zz:SetSize(18, 16)
    local zt = FLT.NewFS(c.zz, nil, "OVERLAY", "GameFontNormalSmall"); zt:SetAllPoints(); zt:SetText("Zz"); zt:SetTextColor(0.75, 0.75, 0.80)
    c.zz:SetScript("OnEnter", function(self)
      zt:SetTextColor(1, 0.82, 0.2)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(L["Snooze"], 1, 0.82, 0)
      GameTooltip:AddLine(L["No reminder for this buff until you cast it again (or it is up again)."], 1, 1, 1, true); GameTooltip:Show()
    end)
    c.zz:SetScript("OnLeave", function() zt:SetTextColor(0.75, 0.75, 0.80); GameTooltip:Hide() end)
    c.zz:SetScript("OnClick", function() if c.spell then QoL.SnoozeBuff(c.spell); GameTooltip:Hide() end end)
    -- "Flash cards" (Discord 05.11.; user: the soft glow was hardly visible): the game's own proc glow of the action
    -- bars around the icon when the client has it, else the bright action button border, pulsing (an animation, no
    -- OnUpdate). c.iconBox = a frame on the icon for the proc glow.
    c.iconBox = CreateFrame("Frame", nil, c); c.iconBox:SetSize(ICON, ICON); c.iconBox:SetPoint("TOPLEFT", c.icon); c.iconBox:SetPoint("BOTTOMRIGHT", c.icon)
    cards[i] = c
    layoutCard(c)
    return c
  end
  -- 6.13.0-beta1 (user 08.12.2026: "dass dieser well fed buff angeklickt werden kann und dann isst man buff-food aus der tasche ...
  -- es gibt verschiedene buff-food"): a watched buff that is no spell of yours and no weapon item, but that an item in your bags
  -- GIVES - its "Use:" text names the buff (any food that makes you "well fed"). The card's click uses that item. Of several the
  -- one with the highest required level you can use, then the one you carry most of. Found per buff and kept until the bags change.
  local buffItems = {} -- buff name -> { id, name } or false
  local buffRetry, buffRetryOn = 0, false
  -- 6.20.0-beta9 (user 21.12.2026: "er schlaegt mir nichts mehr vor ... muss ich dafuer einmal die taschen oeffnen? danach hat es
  -- geklappt"): right after login the game has the item but not yet its "Use:" spell - the tooltip then has the name and no use
  -- line, we read "gives nothing" and kept that until the bags changed. So: the caller asks only for items the game knows, an item
  -- without a use spell is skipped at once, and while the use spell is not loaded the answer is nil = "ask again" (buffItem retries).
  local function useText(bag, slot, id)
    local itemSpell = C_Item and C_Item.GetItemSpell or GetItemSpell
    if not itemSpell then return "" end
    local _, spellID = itemSpell(id) -- (name, spell ID)
    if not spellID then return "" end -- nothing to use
    if C_Spell and C_Spell.IsSpellDataCached and not C_Spell.IsSpellDataCached(spellID) then
      if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, spellID) end
      return nil
    end
    local out, n = nil, 0
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then -- the item's own tooltip lines
      local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
      if ok and type(data) == "table" and type(data.lines) == "table" then
        for _, l in ipairs(data.lines) do
          if type(l.leftText) == "string" and not FLT.IsSecret(l.leftText) then out = (out or "") .. " " .. l.leftText; n = n + 1 end
        end
      end
    end
    if out and n > 1 then return out end -- (one line = only the name: not loaded, take the spell's text)
    local desc = (C_Spell and C_Spell.GetSpellDescription or GetSpellDescription)
    local ok, text = pcall(function() return desc and desc(spellID) end)
    if ok and type(text) == "string" and text ~= "" then return text end
    return nil -- not loaded yet: ask again later
  end
  -- buffs given by an item whose use text does not name the buff (6.17.0-beta27, Discord tamorand 13.12.2026: the Soulstone card's
  -- click did nothing - it tried to cast the buff). Buff spell ID -> items, best first; used on yourself (target = true)
  local ITEM_BUFFS = {
    [20707] = { 16896, 16895, 16893, 16892, 5232 }, -- Soulstone Resurrection: Major, Greater, (plain), Lesser, Minor Soulstone
  }
  local function namedItemBuff(buff)
    for spellID, items in pairs(ITEM_BUFFS) do
      local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spellID)
      local name = (type(info) == "table" and info.name) or (GetSpellInfo and GetSpellInfo(spellID))
      if name and name:lower() == buff:lower() then
        for _, id in ipairs(items) do
          if QoL.Count(id) > 0 then
            local info2 = C_Item and C_Item.GetItemInfo or GetItemInfo
            return { id = id, name = (info2 and info2(id)) or ("item:" .. id), target = true }
          end
        end
        return false
      end
    end
  end
  local function buffItem(buff)
    if buffItems[buff] ~= nil then return buffItems[buff] or nil end
    local named = namedItemBuff(buff)
    if named ~= nil then return named or nil end -- (not cached: the bags decide each time, and the check is a few lookups)
    local numSlots = C_Container and C_Container.GetContainerNumSlots or GetContainerNumSlots
    local itemID = C_Container and C_Container.GetContainerItemID or GetContainerItemID
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not (numSlots and itemID and info) then return nil end
    local low, level = buff:lower(), UnitLevel and UnitLevel("player") or 60
    local seen, best, complete = {}, nil, true
    for bag = 0, 4 do
      for slot = 1, numSlots(bag) or 0 do
        local id = itemID(bag, slot)
        if id and not seen[id] then
          seen[id] = true
          local name, _, _, _, minLevel = info(id)
          local text = name and useText(bag, slot, id) or nil
          if text == nil then complete = false -- the item or its use spell is not loaded yet
          elseif text:lower():find(low, 1, true) then
            if (minLevel or 0) <= level then
              local n = QoL.Count(id)
              if not best or (minLevel or 0) > best.lvl or ((minLevel or 0) == best.lvl and n > best.n) then
                best = { id = id, name = name, lvl = minLevel or 0, n = n }
              end
            end
          end
        end
      end
    end
    if complete or best then buffItems[buff] = best or false end -- (an item not loaded yet and nothing found: look again next time)
    if complete then buffRetry = 0
    elseif not best and not buffRetryOn and buffRetry < 8 and C_Timer and C_Timer.After then
      -- nothing found, something still loading: look again by ourselves (at most 8 times, 2 s apart; the bags reset the count)
      buffRetry, buffRetryOn = buffRetry + 1, true
      C_Timer.After(2, function()
        buffRetryOn = false
        if syncBuffButton and holder and holder:IsShown() then syncBuffButton() end
      end)
    end
    return best
  end
  QoL._buffItem = buffItem -- tests
  -- a spell of yours (in your spellbook)? Then the card casts it, whatever your bags hold.
  local function knownSpell(name)
    local ok, known = pcall(function()
      local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
      return (type(info) == "table" and info.name) or (GetSpellInfo and GetSpellInfo(name))
    end)
    return ok and known and true or false
  end
  -- the bags changed: look again (and set the cast buttons anew when cards are up)
  function QoL.BuffBags()
    buffRetry = 0
    if next(buffItems) == nil then return end
    wipe(buffItems)
    if syncBuffButton and holder and holder:IsShown() then syncBuffButton() end
  end
  -- the cast buttons: made, set, placed and shown / hidden only out of combat. Placed on UIParent at the icon's
  -- spot, NOT anchored to the card: a frame that a protected button hangs on becomes protected itself, and then the
  -- cards could not be hidden in combat (beta20 ADDON_ACTION_BLOCKED; beta18: no anchoring to textures either).
  -- In combat (user 01.11.): the cards stay and keep counting, only the cast buttons are hidden when combat starts
  -- (PLAYER_REGEN_DISABLED still allows it) - the icons cannot be clicked then; after combat they are set again.
  syncBuffButton = function()
    if inCombat() then return end
    for i = 1, MAXC do
      local c = cards[i]
      local on = c and c:IsShown() and holder:IsShown() and c.spell and c.spell ~= "Example buff"
      local sb = secures[i]
      if on and not sb then
        sb = CreateFrame("Button", "OneForAllBuffReminderCast" .. i, UIParent, "SecureActionButtonTemplate")
        sb:SetSize(ICON, ICON); sb:SetFrameStrata("MEDIUM"); sb:SetFrameLevel(c:GetFrameLevel() + 20)
        sb:RegisterForClicks("AnyUp", "AnyDown"); sb:SetAttribute("type", "spell")
        sb:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        sb:SetScript("OnEnter", function(self)
          local it = self:GetAttribute("item")
          GameTooltip:SetOwner(self, "ANCHOR_TOP")
          local slot = self:GetAttribute("target-slot")
          GameTooltip:AddLine(it and string.format(slot == 17 and L["Click: use %s on your off hand"] or slot and L["Click: use %s on your main hand"] or L["Click: use %s"], self.itemName or it)
            or string.format(L["Click: cast %s"], self:GetAttribute("spell") or ""), 1, 0.82, 0)
          GameTooltip:Show()
        end)
        sb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        secures[i] = sb
      end
      if sb then
        if on and c:GetLeft() then
          -- same scale as the cards, so the card's own numbers fit (size slider, user 01.11.)
          sb:SetScale(holder:GetScale()); sb:ClearAllPoints()
          sb:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", c:GetLeft() + c.iconX, c:GetTop() + c.iconY)
          local item, slot = weapon(c.spell)
          if item then -- use the item on that weapon (the game's own "target-slot")
            sb:SetAttribute("type", "item"); sb:SetAttribute("item", item); sb:SetAttribute("target-slot", slot); sb:SetAttribute("spell", nil)
            sb:SetAttribute("unit", nil); sb.itemName = nil
          elseif not knownSpell(c.spell) and buffItem(c.spell) then -- an item in your bags gives this buff (buff food): use it
            local it = buffItem(c.spell)
            sb:SetAttribute("type", "item"); sb:SetAttribute("item", "item:" .. it.id); sb:SetAttribute("target-slot", nil); sb:SetAttribute("spell", nil)
            -- an item used on someone (Soulstone): on yourself, your target stays (6.17.0-beta27)
            sb:SetAttribute("unit", it.target and "player" or nil); sb.itemName = it.name
          else
            sb.itemName = nil
            -- always on yourself (6.2.2, user 09.11.: with a friendly target the buff went on the target)
            sb:SetAttribute("type", "spell"); sb:SetAttribute("spell", c.spell); sb:SetAttribute("item", nil); sb:SetAttribute("target-slot", nil)
            sb:SetAttribute("unit", "player")
          end
          sb:Show()
        else sb:Hide() end
      end
      if c and c:IsShown() then paintCard(c) end
    end
  end
  -- "Sleep in cities" (user 31.10.): no reminder in the six capitals (also their sub-maps)
  local CAPITALS = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }
  function inCapital()
    local id = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    for _ = 1, 4 do
      if not id then return false end
      if CAPITALS[id] then return true end
      local info = C_Map.GetMapInfo and C_Map.GetMapInfo(id)
      id = info and info.parentMapID
    end
    return false
  end
  -- names of the watched buffs in the client's language: by the stored ID; old entries without an ID by the spellbook
  -- name or, for an English name, by the class trainer list (Data/TrainerSpells.lua, English names + spell IDs)
  local migrated = false
  local function migrateBuffs()
    local list, ids, d, again = buffList(), buffIDs(), db(), false
    local en
    local keys = {}
    for key in pairs(list) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
      local item, _, hand = weapon(key)
      local id = ids[key]
      if not id and not item then
        local ok, info = pcall(function() return C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(key) end)
        id = ok and type(info) == "table" and info.spellID or nil
        if not id then
          if not en then
            en = {}
            local cid = UnitClass and select(3, UnitClass("player"))
            for _, s in ipairs(FLT.TRAINER_SPELLS and FLT.TRAINER_SPELLS[cid] or {}) do en[s[3]] = en[s[3]] or s[2] end
          end
          id = en[key]
        end
      elseif not id and item then
        local ok, iid = pcall(function() return C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(item) or (GetItemInfoInstant and GetItemInfoInstant(item)) end)
        id = ok and iid and ("i" .. iid) or nil
      end
      if id then
        local cur
        if type(id) == "string" then
          local iid = tonumber(id:sub(2))
          pcall(function() cur = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(iid)) or (GetItemInfo and GetItemInfo(iid)) end)
          if type(cur) ~= "string" then cur = nil; again = true; if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, iid) end
          else cur = cur .. "@" .. (hand or "mh") end
        else
          pcall(function() cur = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) end)
          if type(cur) ~= "string" or FLT.IsSecret(cur) then cur = nil end
        end
        if cur and cur ~= key and not list[cur] then
          list[cur], list[key] = list[key], nil
          ids[key] = nil
          local wh = buffWhere(); wh[cur], wh[key] = wh[key], nil
          local bs = buffSpecs(); bs[cur], bs[key] = bs[key], nil
          if d and d.buffIcons and d.buffIcons[key] then d.buffIcons[cur], d.buffIcons[key] = d.buffIcons[key], nil end
          key = cur
        end
        if cur or not ids[key] then ids[key] = id end
      end
    end
    migrated = not again
  end
  QoL._migrateBuffs = migrateBuffs -- tests
  checkBuffs = function()
    buffToken = buffToken + 1 -- an older timer is no longer needed
    -- the buffs seen on this character are kept over logging out (6.2.1, user 08.11. "A": a buff that ran out while
    -- logged out gives its card right after the login); the session's list joins the saved one once
    local cdb = OneForAllCharDB
    if type(cdb) == "table" and buffSeen ~= cdb.buffSeen then
      cdb.buffSeen = type(cdb.buffSeen) == "table" and cdb.buffSeen or {}
      for n in pairs(buffSeen) do cdb.buffSeen[n] = true end
      buffSeen = cdb.buffSeen
      for n in pairs(buffSeen) do if buffList()[n] == nil then buffSeen[n] = nil end end -- no longer watched
    end
    if not migrated and not inCombat() then migrateBuffs() end
    local list = buffList()
    for i = #due, 1, -1 do due[i] = nil end
    if QoL.Get("buffReminder") and next(list) then
      local t, nextAt = now(), nil
      local fight = inCombat()
      if not fight then
        for n, at in pairs(renewed) do if t - at > 5 then renewed[n] = nil end end
        noteRanks()
      end
      for name, sec in pairs(list) do
        local exp, dur = findBuff(name)
        sec = tonumber(sec) or 30
        local z = snoozed[name]
        if z and exp and (z == true or (exp > 0 and exp > z + 1)) then snoozed[name] = nil; z = nil end -- up again / renewed
        if QoL.OtherClassBuff and QoL.OtherClassBuff(name) then -- 6.2.14: another class's own buff (e.g. Battle Shout from a warrior in the group)
        elseif z then -- snoozed (user 05.11.): no card until the buff is up again or renewed
        elseif exp and exp > 0 and renewed[name] and t - renewed[name] <= 5 and oldExp[name] and exp <= oldExp[name] + 1 then
          -- just cast, still the old aura: its time says nothing any more (looked at again after the 5 s)
          local g = renewed[name] + 5.05 - t
          if not nextAt or g < nextAt then nextAt = g end
        elseif exp then
          renewed[name] = nil; snoozed[name] = nil; oldExp[name] = nil
          buffSeen[name] = true
          buffExp[name] = exp > 0 and exp or nil
          if dur and dur > 0 then buffDur[name] = dur end
          if exp > 0 then -- buffs without a duration need no reminder
            local left = exp - t
            if left <= sec then due[#due + 1] = name
            elseif not nextAt or left - sec < nextAt then nextAt = left - sec end
          end
        elseif buffExp[name] and (fight or exp == false or renewed[name]) then
          -- a cast counts 5 s out of combat; look again then - a buff cast on someone else is not on you, and no
          -- aura event of yours would bring the card back (6.2.2, user 09.11.)
          local g = renewed[name] and not fight and renewed[name] + 5.05 - t
          if g and g > 0 and (not nextAt or g < nextAt) then nextAt = g end
          -- the game does not tell (combat, or the aura of a cast is not there yet): go by the time the buff has -
          -- from when it was last seen, or cast time + its duration (6.1.3/6.1.4, Discord 05.11.: a Seal cast before
          -- the pull gave no card at 10 s)
          local left = buffExp[name] - t
          if left <= sec then due[#due + 1] = name
          elseif not nextAt or left - sec < nextAt then nextAt = left - sec end
        elseif renewed[name] then -- cast again, its time not known: done for now (look again after the 5 s)
          local g = not fight and renewed[name] + 5.05 - t
          if g and g > 0 and (not nextAt or g < nextAt) then nextAt = g end
        elseif fight or exp == false then -- not readable and no time known (idea from PR #36): keep the card as it was
          if wasDue[name] then due[#due + 1] = name end
        elseif buffSeen[name] then due[#due + 1] = name; buffExp[name] = nil -- ran out after it was up
        end
      end
      if nextAt then scheduleBuffCheck(nextAt + 0.05) end
      -- not where you are (buffWhere): no card
      local here = situation()
      for i = #due, 1, -1 do
        if math.floor(QoL.BuffWhere(due[i]) / here) % 2 == 0 then table.remove(due, i) end
      end
      -- for another spec than the one in use (buffSpec): no card
      local bs = buffSpecs()
      if next(bs) then
        local sp = specNow()
        for i = #due, 1, -1 do
          local want = tonumber(bs[due[i]])
          if want and want > 0 and sp and math.floor(want / 2 ^ (sp - 1)) % 2 == 0 then table.remove(due, i) end
        end
      end
      -- two watched buffs of one family both due: one card (familyPick)
      for i = #due, 1, -1 do
        local e = family(due[i])
        if e and list[e[1]] and list[e[2]] and due[i] ~= familyPick(e) then
          local other = e[1] == due[i] and e[2] or e[1]
          for _, n in ipairs(due) do if n == other then table.remove(due, i); break end end
        end
      end
      -- several watched buffs of which only one can be up (rivals), all due: the first one's card
      for i = #due, 2, -1 do
        local r = rivals(due[i])
        if r then
          local dup = false
          for j = 1, i - 1 do if rivals(due[j]) == r then dup = true end end
          if dup then table.remove(due, i) end
        end
      end
      -- the most urgent first: run out, then the least time left
      table.sort(due, function(a, b)
        local ea, eb = findBuff(a) or 0, findBuff(b) or 0
        if ea == eb then return a < b end
        return ea < eb
      end)
    end
    wipe(wasDue); for _, n in ipairs(due) do wasDue[n] = true end
    local test = testUntil > now()
    if test and #due == 0 then -- Test: the watched buffs (or an example) so the size and place can be set
      for _, e in ipairs(QoL.GetBuffReminders()) do if #due < 2 then due[#due + 1] = e.name end end
      if #due == 0 then due[1] = "Example buff" end
    end
    -- dead or a ghost (user 07.11.): no cards, nothing can be cast; UNIT_AURA after the resurrection checks again
    local dead = not test and UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
    -- on a flight path (6.17.0-beta27, Discord svish 14.12.2026 "Sleep during flight"): nothing can be cast there - no cards;
    -- PLAYER_CONTROL_GAINED after landing checks again
    local flying = not test and UnitOnTaxi and UnitOnTaxi("player")
    if #due == 0 or dead or flying or (not test and QoL.Get("buffSleepCities") and inCapital()) then
      if holder then holder:Hide() end
    else
      if not holder then makeHolder() end
      for i = 1, MAXC do
        local name = due[i]
        if name then
          local c = card(i)
          c.spell = name; c.title:SetText((weapon(name)) or (name == "Example buff" and L["Example buff"]) or name); FLT.SetTex(c.icon, spellIcon(name)); layoutCard(c); c:Show()
          setFlash(c, QoL.Get("buffFlash") and true or false)
          c.zz:SetShown(QoL.Get("buffSnoozeBtn") and true or false)
          paintCard(c)
        elseif cards[i] then
          setFlash(cards[i], false); cards[i]:Hide(); cards[i].spell = nil
        end
      end
      holder:Show()
    end
    syncBuffButton()
  end
  buffAura = function(weaponsOnly)
    if buffDebounce or not QoL.Get("buffReminder") then return end
    if weaponsOnly then -- only when a weapon enchant is watched
      local any = false
      for name in pairs(buffList()) do if weapon(name) or imbue(name) then any = true; break end end
      if not any then return end
    end -- also in combat (user 01.11.), debounced
    buffDebounce = true
    C_Timer.After(0.2, function() buffDebounce = false; checkBuffs() end)
  end
  function QoL.AddBuffReminder(name, sec)
    name = tostring(name or ""):match("^%s*(.-)%s*$")
    if name == "" then return end
    do -- "Superior Wizard Oil (main hand)" as typed or picked from the suggestions
      -- also in the chosen language ("(Haupthand)", 6.2.0)
      local it, h = name:match("^(.-)%s*%((.-)%)$")
      h = h and h:lower()
      local mh = h == "main hand" or h == L["main hand"]:lower()
      if it and (mh or h == "off hand" or h == L["off hand"]:lower()) then name = it .. (mh and "@mh" or "@oh") end
    end
    local item, _, hand = weapon(name)
    if item then -- an item for a weapon: the game's spelling when it knows the item
      pcall(function()
        local n = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(item) or (GetItemInfo and GetItemInfo(item))
        if type(n) == "string" and n ~= "" then name = n .. "@" .. hand end
      end)
      buffList()[name] = math.max(5, math.min(3600, math.floor(tonumber(sec) or 30)))
      pcall(function()
        local iid = C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(item) or (GetItemInfoInstant and GetItemInfoInstant(item))
        if iid then buffIDs()[name] = "i" .. iid end
      end)
      checkBuffs()
      return name
    end
    -- the game's spelling when the spell is known ("demon skin" -> "Demon Skin")
    pcall(function()
      local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
      local n = type(info) == "table" and info.name or (GetSpellInfo and GetSpellInfo(name))
      if type(n) == "string" and n ~= "" then name = n end
      if type(info) == "table" and info.spellID then buffIDs()[name] = info.spellID end
    end)
    buffList()[name] = math.max(5, math.min(3600, math.floor(tonumber(sec) or 30)))
    checkBuffs()
    return name
  end
  function QoL.RemoveBuffReminder(name) buffList()[name] = nil; buffIDs()[name] = nil; buffWhere()[name] = nil; buffSpecs()[name] = nil; buffSeen[name] = nil; checkBuffs() end
  function QoL.ClearBuffReminders() wipe(buffList()); wipe(buffIDs()); wipe(buffWhere()); wipe(buffSpecs()); wipe(buffSeen); checkBuffs() end
  -- a place (1 / 2 / 4 / 8) on or off for a watched buff; false when it would be the last one (one place always stays)
  function QoL.SetBuffWhere(name, bit, on)
    if not buffList()[name] then return false end
    local m = QoL.BuffWhere(name)
    local has = math.floor(m / bit) % 2 == 1
    if on and not has then m = m + bit elseif not on and has then m = m - bit end
    if m <= 0 then return false end
    buffWhere()[name] = m < 15 and m or nil
    checkBuffs()
    return true
  end
  QoL.CheckBuffs = checkBuffs
  QoL._buffCard = function(i) return cards[i] end -- tests
  -- snooze: remember the end time it has now (a buff still running low stays quiet until it is cast again);
  -- true = it is not up (quiet until it is up again)
  function QoL.SnoozeBuff(name)
    local exp = findBuff(name)
    if not exp and buffExp[name] then exp = buffExp[name] end
    snoozed[name] = (type(exp) == "number" and exp > 0) and exp or true
    checkBuffs()
  end
  -- combat starts: everything away (the secure buttons may still be hidden in this event)
  -- UNIT_SPELLCAST_SUCCEEDED (player): only in combat and only for a watched buff
  -- 6.1.4 (seal re-cast in combat, 05.11.): the spell name can be secret in combat, so spell ID -> name of the watched
  -- buffs is noted out of combat (own casts and the spellbook rank of each name) and used in combat
  local castName, noted = {}, {}
  -- the current spellbook rank of every watched buff (once per name, out of combat)
  noteRanks = function()
    if inCombat() or not (C_Spell and C_Spell.GetSpellInfo) then return end
    local function note(n)
      if not n or noted[n] then return end
      local ok, info = pcall(C_Spell.GetSpellInfo, n)
      local id = ok and type(info) == "table" and info.spellID
      if id and not FLT.IsSecret(id) then castName[id] = n; noted[n] = true end -- (not learned yet: again next time)
    end
    for n in pairs(buffList()) do
      note(n)
      local e = family(n) -- (the group version renews it too, see BuffCast)
      if e then note(e[1]); note(e[2]) end
    end
  end
  local function spellName(id)
    local n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
    if type(n) == "string" and not FLT.IsSecret(n) then return n end
  end
  -- whom a buff was cast on (UNIT_SPELLCAST_SENT: also mouseover and click casts), noted for the UNIT_SPELLCAST_SUCCEEDED after it
  local sentID, sentTo
  function QoL.BuffSent(target, spellID)
    if not QoL.Get("buffReminder") then return end
    if FLT.IsSecret(target, spellID) then sentID, sentTo = nil, nil else sentID, sentTo = spellID, target end
  end
  -- true = surely not on you: a single buff on somebody else, a group version on another raid group, a Greater Blessing on another
  -- class. Anything unclear (name hidden, unknown or twice in the group) = false, then the cast counts
  local function notForMe(spellID, groupVersion)
    local to = sentID == spellID and sentTo or nil
    sentID, sentTo = nil, nil
    if type(to) ~= "string" or to == "" or not UnitName then return false end
    local raid = IsInRaid and IsInRaid()
    local unit, hits, index = nil, 0, nil
    local function look(u, i)
      local name, sur = UnitName(u) -- (first names repeat in WoW Forever; the second value is the surname)
      if FLT.IsSecret(name, sur) or type(name) ~= "string" then return end
      local long = type(sur) == "string" and sur ~= ""
      if to == name or to:sub(1, #name + 1) == name .. "-" or (long and to == name .. " " .. sur)
        or (not long and to:sub(1, #name + 1) == name .. " ") then unit, index, hits = u, i, hits + 1 end
    end
    if raid then for i = 1, 40 do look("raid" .. i, i) end
    else look("player"); for i = 1, 4 do look("party" .. i) end end
    if hits ~= 1 then return false end
    local me = UnitIsUnit and UnitIsUnit(unit, "player")
    if FLT.IsSecret(me) then return false end
    if me or unit == "player" then return false end
    if not groupVersion then return true end
    local mine, his = select(2, UnitClass("player")), select(2, UnitClass(unit))
    if mine == "PALADIN" then return not FLT.IsSecret(his) and his ~= nil and his ~= mine end
    if not raid or not GetRaidRosterInfo then return false end
    local group, own = select(3, GetRaidRosterInfo(index)), nil
    for i = 1, 40 do
      local is = UnitIsUnit and UnitIsUnit("raid" .. i, "player")
      if not FLT.IsSecret(is) and is then own = select(3, GetRaidRosterInfo(i)) break end
    end
    if FLT.IsSecret(group, own) then return false end
    return group ~= nil and own ~= nil and group ~= own
  end
  function QoL.BuffCast(spellID)
    if not QoL.Get("buffReminder") or not spellID or FLT.IsSecret(spellID) then return end
    local list = buffList()
    local n = castName[spellID] or spellName(spellID)
    if not n or not next(list) then return end
    -- the watched buffs this cast renews: itself and the other one of its family (6.20.0-beta14, Discord puz0tron 21.12.2026: Power
    -- Word: Fortitude watched, Prayer of Fortitude cast in a raid - the card stayed where the game keeps the buffs unreadable)
    local e = family(n)
    local other = e and (e[1] == n and e[2] or e[1])
    if not list[n] and not (other and list[other]) then return end
    if not inCombat() then castName[spellID] = n end
    if e and not e[3].up and notForMe(spellID, e[2] == n) then return end -- (only buffs others can get too)
    -- also out of combat (05.11.: cast and pulled at once - the aura was not read yet when combat began); with a
    -- known duration the new end time counts, so the card still comes when it runs low in the fight
    for i = 1, 2 do
      local b = i == 1 and n or other
      if b and list[b] then
        local dur = castDur[n] or (not e and buffDur[b]) -- (a group version never seen: its time is not known, no guess)
        renewed[b] = now(); snoozed[b] = nil; oldExp[b] = buffExp[b]
        buffExp[b] = dur and (now() + dur) or nil
      end
    end
    -- its rivals are gone now (6.19.0-beta2, Discord r1dic 19.12.2026: in a battleground Mage Armor cast -> "Frost Armor missing"):
    -- where the game keeps the buffs unreadable (battlegrounds, combat) the old armor's remembered time made it due
    for _, r in ipairs(rivals(n) or {}) do
      if r ~= n and r ~= other then buffExp[r] = nil; buffSeen[r] = nil; wasDue[r] = nil end
    end
    checkBuffs()
  end
  function QoL.BuffCombatStart()
    for _, sb in pairs(secures) do sb:Hide() end
    noteRanks()
  end
  -- size / icon only changed: the cards and the cast buttons follow
  function QoL.BuffLayout()
    if not holder then return end
    holder:SetScale(scale())
    for _, c in ipairs(cards) do layoutCard(c) end
    syncBuffButton()
  end
  function QoL.BuffTest()
    testUntil = now() + 10
    checkBuffs()
    C_Timer.After(10.1, checkBuffs)
  end
  -- Suggestions for the name box (user 31.10.): the class's usual self buffs first, then the spellbook. As spell IDs
  -- (rank 1), the names come from the client in its language (6.2.0: the English names matched nothing in German)
  local PRESETS = {
    WARLOCK = { 687, 706, 6229 }, -- Demon Skin, Demon Armor, Shadow Ward
    MAGE = { 168, 7302, 6117, 1459, 11426, 1463, 604, 1008 }, -- Frost / Ice / Mage Armor, Arcane Intellect, Ice Barrier, Mana Shield, Dampen / Amplify Magic
    PRIEST = { 1243, 588, 14752, 976, 6346 }, -- Power Word: Fortitude, Inner Fire, Divine Spirit, Shadow Protection, Fear Ward
    DRUID = { 1126, 467, 16864 }, -- Mark of the Wild, Thorns, Omen of Clarity
    PALADIN = { 25780, 19740, 19742, 20217, 20911 }, -- Righteous Fury, Blessing of Might / Wisdom / Kings / Sanctuary (Light and Salvation removed in Forever, bluepost 02.11.)
    SHAMAN = { 324 }, -- Lightning Shield
    WARRIOR = { 6673 }, -- Battle Shout
    HUNTER = { 19506 }, -- Trueshot Aura
  }
  -- weapon items suggested even when none is in the bags (main hand; type "(off hand)" for the other weapon); item IDs
  -- named by the client in its language (6.2.0; IDs checked against QuestieDB)
  local WEAPON_ITEMS = {
    2862, 2863, 2871, 7964, 12404, 18262, -- Rough / Coarse / Heavy / Solid / Dense / Elemental Sharpening Stone
    3239, 3240, 3241, 7965, 12643, -- Rough / Coarse / Heavy / Solid / Dense Weightstone
    20744, 20746, 20750, 20749, 20745, 20747, 20748, 3824, 3829, -- Wizard and Mana Oils, Shadow Oil, Frost Oil
  }
  local POISONS = { 6947, 2892, 3775, 5237, 10918 } -- Instant, Deadly, Crippling, Mind-numbing, Wound Poison
  -- warlock stones imbue the weapon in Forever (Discord 08.11., Knucklarn: only suggested with a stone in the bags):
  -- Spellstone, Greater / Major Spellstone, Lesser / - / Greater / Major Firestone (Wowhead dataEnv=16)
  local WARLOCK_STONES = { 5522, 13602, 13603, 1254, 13699, 13700, 13701 }
  local function spellNameOf(id)
    local n
    pcall(function() n = (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) end)
    return type(n) == "string" and n or nil
  end
  -- 6.2.14 (Discord yanthir 22.11.: "Why does it remind my hunter to cast Battle Shout?" - a new character's list starts as a
  -- copy of the account's old list, so a warrior's buffs came along): the own buffs of the other classes (their presets,
  -- by name - every rank) give no reminder; the names are read once the client knows them
  function QoL.OtherClassBuff(name)
    local mine = UnitClass and select(2, UnitClass("player"))
    if not mine then return false end
    if QoL._otherBuffsFor ~= mine then QoL._otherBuffs, QoL._otherBuffsFor = nil, mine end
    if not QoL._otherBuffs then
      local set, own, ok = {}, {}, true
      for _, id in ipairs(PRESETS[mine] or {}) do local n = spellNameOf(id); if n then own[n] = true end end
      for cls, ids in pairs(PRESETS) do
        if cls ~= mine then
          for _, id in ipairs(ids) do local n = spellNameOf(id); if n then if not own[n] then set[n] = true end else ok = false end end
        end
      end
      if not ok then return set[name] or false end -- names not all there yet: ask again next time
      QoL._otherBuffs = set
    end
    return QoL._otherBuffs[name] or false
  end
  local function itemNameOf(id)
    local n
    pcall(function() n = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)) end)
    if type(n) ~= "string" and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return type(n) == "string" and n or nil
  end
  function QoL.BuffSuggestions(text)
    text = (text or ""):lower()
    local out, seen = {}, {}
    local function add(name, preset, active)
      if #out >= 8 or seen[name] or buffList()[name] then return end
      if text ~= "" and not name:lower():find(text, 1, true) then return end
      seen[name] = true; out[#out + 1] = { name = name, preset = preset, active = active }
    end
    -- the buffs you have right now (with a duration) come first (user 05.11.); out of combat only (secret in combat)
    if not inCombat() then
      local get = type(C_UnitAuras) == "table" and C_UnitAuras.GetAuraDataByIndex
      for i = 1, 40 do
        local n, dur
        if get then
          local ok, a = pcall(get, "player", i, "HELPFUL")
          if not ok or not a then break end
          n, dur = a.name, a.duration
          if type(n) == "string" and not FLT.IsSecret(n) then noteIcon(n, a.icon) end
        elseif UnitBuff then
          local ok, bn, _, _, _, bdur = pcall(UnitBuff, "player", i)
          if not ok or not bn then break end
          n, dur = bn, bdur
        else break end
        if type(n) == "string" and not FLT.IsSecret(n, dur) and (tonumber(dur) or 0) > 0 and #out < 6 then add(n, false, true) end
      end
    end
    local known = {}
    local book = BOOKTYPE_SPELL or "spell"
    pcall(function()
      if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
          local _, _, offset, num = GetSpellTabInfo(tab)
          for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
            local n = GetSpellBookItemName(i, book)
            if n and not FLT.IsSecret(n) then known[#known + 1] = n end
          end
        end
      elseif C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
          local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
          for i = (li and li.itemIndexOffset or 0) + 1, (li and li.itemIndexOffset or 0) + (li and li.numSpellBookItems or 0) do
            local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
            if type(info) == "table" and info.name and not FLT.IsSecret(info.name) then known[#known + 1] = info.name end
          end
        end
      end
    end)
    local isKnown = {}
    for _, n in ipairs(known) do isKnown[n] = true end
    local class = UnitClass and select(2, UnitClass("player"))
    for _, id in ipairs(PRESETS[class or ""] or {}) do
      local n = spellNameOf(id)
      if n and (isKnown[n] or #known == 0) then add(n, true) end
    end
    -- gatherers: Find Herbs / Find Minerals (and Find Treasure) when you know them (user 09.11.)
    for _, id in ipairs(TRACKING) do
      local n = spellNameOf(id)
      if n and isKnown[n] then add(n, true) end
    end
    if text ~= "" then for _, n in ipairs(known) do add(n, false) end end
    -- usable items in the bags (oils, sharpening stones, poisons ...) for the main / off hand, from 2 letters on
    -- (user 03.11.: "sh" showed nothing); then the usual weapon items even when none is in the bags
    local items = {}
    if #text >= 2 and C_Container and C_Container.GetContainerNumSlots then
      -- each slot on its own (beta4: one missing global stopped the whole scan, user 01.11.); the name from the bag
      -- info, a "Use:" effect when the client can tell (sharpening stones are trade goods, not consumables)
      local itemName = C_Item and C_Item.GetItemNameByID or C_Item and C_Item.GetItemInfo or GetItemInfo
      local itemSpell = C_Item and C_Item.GetItemSpell or GetItemSpell
      for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
          pcall(function()
            local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
            local id = type(info) == "table" and info.itemID or (C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot))
            if not id then return end
            local n = type(info) == "table" and info.itemName or (itemName and itemName(id))
            if type(n) ~= "string" or items[n] or not n:lower():find(text, 1, true) then return end
            if itemSpell and not itemSpell(id) then return end
            items[n] = true; items[#items + 1] = n
          end)
        end
      end
      table.sort(items)
      for _, n in ipairs(items) do
        for _, hand in ipairs({ "mh", "oh" }) do
          local key = n .. "@" .. hand
          if #out < 8 and not buffList()[key] then out[#out + 1] = { name = key, label = label(key), item = true } end
        end
      end
    end
    if #text >= 2 then
      local function suggest(ids)
        for _, id in ipairs(ids) do
          if #out >= 8 then return end
          local n = itemNameOf(id)
          if n and not items[n] and n:lower():find(text, 1, true) then
            local key = n .. "@mh"
            if not buffList()[key] then out[#out + 1] = { name = key, label = label(key), item = true, notInBags = true } end
          end
        end
      end
      suggest(WEAPON_ITEMS)
      if class == "ROGUE" then suggest(POISONS) elseif class == "WARLOCK" then suggest(WARLOCK_STONES) end
    end
    return out
  end
end

-- used by the other parts
P.checkBuffs, P.buffAura = checkBuffs, buffAura
