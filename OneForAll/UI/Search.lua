local ADDON, FLT = ...
-- 6.13.0-beta11 (user 09.12.2026: "Suchfeld ganz oben ... neben dem einstellungssymbol links daneben. Ein symbol Lupe. wenn man drauf
-- klickt sollte nach links ein schwarzes Feld auf sliden ... mit animation ... der cursor sollte direkt dort drin sein ... Die suche
-- sollte ueber das ganze addon funktionieren ... vorschlaege ... maximal 5 treffer ... bester treffer sortiert. per klick soll dort
-- direkt hingesprungen werden. auch ... eine itemsuche, wenn ich thunderfury eingebe"): one search for the whole addon.
-- It finds: the tabs, dungeons and raids, their bosses, their loot, the dungeon quests, the Library Books, the recipes of all
-- professions and their materials, the Quality of Life options (beta12: "auch nach recipes suchen ... oder materialien ... das sollte
-- auch fuer qol moeglich sein") and every piece of gear of the game (Data/ItemNames.lua); a last line searches the settings' text. The index is built on the
-- first search and kept; nothing runs unless the field is open (the slide is an OnUpdate only while it moves).
-- 6.13.0-beta13 (user 09.12.2026: "wir koennen auch buecher, hunterpets, settings usw. durchsuchen? also alle funktionalitaeten in ofa?"
-- - "ja bitte"): also the pages in the tabs' side lists (UI.navEntries: Gear Planner, History, Attunements, Camping Buffs ...), the
-- sections of the Settings tab, the Hunter Pets (families, abilities, tameable beasts, rare tames), every talent, the dungeon keys,
-- the Skill-Up Helper / Profit, the profession trainers, the trainer window with the class quests and the flight masters, zeppelins,
-- ships and the tram. The side lists exist only once their tab is built: the first opening of the field builds the tabs one by one
-- (S.Warm, not in combat).
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end })
local function N(s) return s end
local S = {}
FLT.Search = S

local MAXR, WIDTH, SLIDE = 5, 260, 0.16 -- hits shown, the field's width, seconds it takes to open
local KIND = { tab = 6, dungeon = 5, page = 5, boss = 4, pet = 4, loot = 3, recipe = 3, setting = 3, talent = 3, key = 3, quest = 2, book = 2,
  material = 2, beast = 2, trainer = 2, place = 2, item = 1 } -- which kind wins a tie
local ICON = {
  tab = "Interface\\Icons\\INV_Misc_Note_01", dungeon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
  raid = "Interface\\Icons\\INV_Misc_Head_Dragon_01", boss = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull",
  quest = "Interface\\GossipFrame\\AvailableQuestIcon", book = "Interface\\Icons\\INV_Misc_Book_09",
  settings = "Interface\\Icons\\INV_Misc_Gear_01", pet = "Interface\\Icons\\Ability_Hunter_BeastTaming",
  talent = "Interface\\Icons\\Ability_Marksmanship", key = "Interface\\Icons\\INV_Misc_Key_14", trainer = "Interface\\Icons\\INV_Misc_Book_09",
  flight = "Interface\\Icons\\Ability_Mount_Gryphon_01", ship = "Interface\\Icons\\INV_Misc_Map_01", prof = "Interface\\Icons\\Trade_BlackSmithing",
}
local function low(s) return type(s) == "string" and s:lower() or "" end
local function DN(n) return FLT.DungeonName and FLT.DungeonName(n) or n end
local function NM(n) return FLT.Name and FLT.Name(n) or n end

local function openDungeon(d, boss, mode, quest)
  if not (UI.PrepareWindow and FLT.OpenPanel) then return end
  UI.PrepareWindow("dungeons", function()
    FLT:OpenPanel("dungeons")
    if UI.OpenDungeon then UI.OpenDungeon(d, boss, mode, quest) end
  end)
end

local index
local function add(text, label, sub, kind, go, icon, id, quality)
  if type(text) ~= "string" or text == "" then return end
  index[#index + 1] = { low = text:lower(), label = label, sub = sub, kind = kind, go = go, icon = icon, id = id, q = quality }
end
local function build()
  index = {}
  for _, p in ipairs(UI.panels or {}) do
    if p.key ~= "plugins" and p.label then
      local key = p.key
      add(L[p.label], L[p.label], L["Tab"], "tab", function() if FLT.OpenPanel then FLT:OpenPanel(key) end end, ICON.tab)
    end
  end
  local seen = {}
  for _, d in ipairs(FLT.DUNGEONS or {}) do
    local dn = DN(d.name)
    local icon = d.raid and ICON.raid or ICON.dungeon
    local what = L[d.raid and N"Raid" or N"Dungeon"]
    local function go() openDungeon(d) end
    add(dn, dn, what, "dungeon", go, icon)
    if d.name ~= dn then add(d.name, dn, what, "dungeon", go, icon) end
    if d.short and low(d.short) ~= low(dn) then add(d.short, dn, what, "dungeon", go, icon) end
    local function loot(list, bossName)
      for _, it in ipairs(list or {}) do
        local id = type(it) == "table" and (it.id or it[1])
        local name = type(it) == "table" and (it.name or it[2])
        if id and name and not seen[id] then
          seen[id] = true
          add(name, name, bossName and (NM(bossName) .. ", " .. dn) or dn, "loot", function() openDungeon(d, bossName) end, nil, id,
            type(it.quality or it[4]) == "number" and (it.quality or it[4]) or nil)
        end
      end
    end
    for _, b in ipairs(d.bosses or {}) do
      local bn = b.name
      add(NM(bn), NM(bn), dn, "boss", function() openDungeon(d, bn) end, ICON.boss)
      loot(b.loot, bn)
    end
    loot(d.trashLoot)
    for _, q in ipairs(d.quests or {}) do
      local qid = q.id
      add(NM(q.name), NM(q.name), string.format(L["Quest, %s"], dn), "quest", function() openDungeon(d, nil, "quests", qid) end, ICON.quest)
    end
  end
  for _, b in ipairs(FLT.BOOKS or {}) do
    local book = b
    add(NM(b.name), NM(b.name), L["Library Book"], "book", function()
      if not (UI.PrepareWindow and FLT.OpenPanel) then return end
      UI.PrepareWindow("books", function() FLT:OpenPanel("books"); if UI.ShowBook then UI.ShowBook(book) end end)
    end, ICON.book)
  end
  -- recipes (a click opens the recipe in Professions) and what they are made of (a click opens the profession's recipes with the
  -- material in their search); a recipe of the other faction is left out
  local side = UnitFactionGroup and UnitFactionGroup("player")
  side = side == "Horde" and "H" or (side == "Alliance" and "A" or nil)
  local function IN(id, name) if FLT.ItemName then return FLT.ItemName(id, name) end return name end
  local function professions(fn)
    if not (UI.PrepareWindow and FLT.OpenPanel) then return end
    UI.PrepareWindow("professions", function()
      FLT:OpenPanel("professions")
      if UI.EnsurePanel then UI.EnsurePanel("professions") end
      fn()
    end)
  end
  for prof, list in pairs(FLT.PROFESSION_RECIPES or {}) do
    local pl = L[prof]
    local done, mats = {}, {}
    for _, r in ipairs(list) do
      if type(r) == "table" and r.n and r.s and not (r.side and side and r.side ~= side) then
        local name = IN(r.i, r.n)
        if not done[name] then
          done[name] = true
          local spell = r.s
          add(name, name, string.format(L["Recipe, %s"], pl), "recipe", function()
            professions(function() if FLT.ShowRecipeInProfessions then FLT.ShowRecipeInProfessions(prof, spell) end end)
          end, nil, r.i)
        end
        for _, m in ipairs(r.r or {}) do
          local id = type(m) == "table" and m[1]
          if id then
            local e = mats[id]
            if not e then e = { n = 0, name = IN(id, m[3] or ("item:" .. id)) }; mats[id] = e end
            e.n = e.n + 1
          end
        end
      end
    end
    for id, e in pairs(mats) do
      local name = e.name
      add(name, name, string.format(e.n == 1 and L["Material, 1 recipe in %s"] or L["Material, %d recipes in %s"], e.n == 1 and pl or e.n, pl), "material", function()
        professions(function() if FLT.SearchRecipesInProfessions then FLT.SearchRecipesInProfessions(prof, name) end end)
      end, nil, id)
      index[#index].n = e.n
    end
  end
  S._seenItems = seen

  local function open(key, fn)
    if not (UI.PrepareWindow and FLT.OpenPanel) then return end
    UI.PrepareWindow(key, function() FLT:OpenPanel(key); if fn then fn() end end)
  end
  local function toMap(mapID, x, y, name)
    return function() if FLT.ShowOnMap then FLT:ShowOnMap({ mapID = mapID, x = x, y = y, name = name }) end end
  end
  local function zone(mapID)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return info and info.name or nil
  end
  local function PT(s) return FLT.PlaceText and FLT.PlaceText(s) or s end
  local function mine(sides) return not (side and type(sides) == "string" and not sides:find(side, 1, true)) end

  -- dungeon keys and attunement items: the dungeon's key page
  for dname, keys in pairs(FLT.DUNGEON_KEYS or {}) do
    local d
    for _, x in ipairs(FLT.DUNGEONS or {}) do if x.name == dname then d = x break end end
    if d then
      for _, k in ipairs(keys) do
        if type(k) == "table" and k.name then
          add(NM(k.name), NM(k.name), string.format(L["Key, %s"], DN(dname)), "key", function() openDungeon(d, nil, "key") end, ICON.key, k.item)
        end
      end
    end
  end

  -- Hunter Pets: families, the abilities a beast teaches, the beasts to tame and the rare tames
  local function pets(kind, key) return function() open("pets", function() if UI.PetsOpen then UI.PetsOpen(kind, key) end end) end end
  local beasts = {}
  for i, f in ipairs(FLT.PET_FAMILIES or {}) do
    if f.name then
      local fl = L[f.name]
      local icon = f.icon and ("Interface\\Icons\\" .. f.icon) or ICON.pet
      add(fl, fl, L["Pet family"], "pet", pets("families", i), icon)
      local function tames(list)
        for _, b in ipairs(list or {}) do
          if b.name and not beasts[b.name] then
            beasts[b.name] = true
            add(NM(b.name), NM(b.name), string.format(L["Tameable beast, %s"], fl), "beast", pets("families", i), icon)
          end
        end
      end
      tames(f.tames); tames(FLT.PET_TAMES_EXTRA and FLT.PET_TAMES_EXTRA[f.name])
    end
  end
  for _, a in ipairs(FLT.PET_ABILITIES or {}) do
    if a.name and a.source ~= "trainer" then
      add(L[a.name], L[a.name], L["Pet ability"], "pet", pets("abilities", a.name), a.icon and ("Interface\\Icons\\" .. a.icon) or ICON.pet)
    end
  end
  for i, r in ipairs(FLT.PET_RARES or {}) do
    if r.name then
      local found
      for _, e in ipairs(index) do if e.kind == "beast" and e.label == NM(r.name) then found = e break end end
      if found then found.sub, found.go = L["Rare tame"], pets("rares", i) -- (a rare is one hit, on its own page)
      else add(NM(r.name), NM(r.name), L["Rare tame"], "beast", pets("rares", i), ICON.pet) end
    end
  end

  -- talents of every class: the class's trees
  for id, c in pairs(FLT.TALENT_DATA or {}) do
    local cn = (type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[c.token]) or c.name or ""
    local once = {}
    for _, t in ipairs(c.talents or {}) do
      local name, tree = t[5], c.trees and c.trees[t[1]]
      if type(name) == "string" and not once[name] then
        once[name] = true
        add(name, name, string.format(L["Talent, %s"], cn .. (tree and (" - " .. L[tree]) or "")), "talent",
          function() open("talents", function() if UI.TalentsClass then UI.TalentsClass(id) end end) end, ICON.talent)
      end
    end
  end

  -- Professions: the Skill-Up Helper and Profit of your profession, the trainers of each profession and every trainer on the map
  for _, s in ipairs({ { "skillup", N"Skill-Up Helper" }, { "profit", N"Profit" } }) do
    local sub = s[1]
    add(L[s[2]], L[s[2]], string.format(L["Page, %s"], L["Professions"]), "page", function()
      professions(function() if FLT.ShowProfessionSub then FLT.ShowProfessionSub(sub) end end)
    end, ICON.prof)
  end
  for prof, list in pairs(FLT.PROFESSION_TRAINERS or {}) do
    local pl = L[prof]
    local label = string.format(L["%s trainers"], pl)
    add(label, label, string.format(L["Page, %s"], L["Professions"]), "page", function()
      professions(function() if FLT.OpenProfessionSub then FLT.OpenProfessionSub(prof, "trainers") end end)
    end, ICON.prof)
    local once = {}
    for _, t in ipairs(list) do
      local name = t[2]
      if type(name) == "string" and tonumber(t[5]) and mine(t[4]) and not once[name] then
        once[name] = true
        add(NM(name), NM(name), string.format(L["%s trainer"], pl) .. (t[8] and (", " .. PT(t[8])) or ""), "trainer", toMap(t[5], t[6], t[7], NM(name)), ICON.trainer)
      end
    end
  end

  -- the trainer window (spells per level, weapon skills, class quests) and your class's quest milestones
  local function trainer() if FLT.ToggleTrainerSpells then FLT.ToggleTrainerSpells() end end
  if FLT.ToggleTrainerSpells then
    for _, t in ipairs({ N"Trainer spells", N"Weapon skills", N"Class quests" }) do
      add(L[t], L[t], L["Trainer window"], "page", trainer, ICON.trainer)
    end
    local token
    if UnitClass then local _, t = UnitClass("player"); token = t end
    local ms = token and FLT.CLASS_QUESTS and FLT.CLASS_QUESTS.milestones and FLT.CLASS_QUESTS.milestones[token]
    for _, m in ipairs(ms or {}) do
      if type(m[1]) == "string" then
        add(L[m[1]], L[m[1]], L["Class quests"], "quest", trainer, m[3] and ("Interface\\Icons\\" .. m[3]) or ICON.quest)
      end
    end
  end

  -- flight masters, zeppelins, ships, airships and the tram: the place on the map
  local LM = FLT.MAP_LANDMARKS or {}
  for _, t in ipairs(LM.flight or {}) do
    if type(t[5]) == "string" and mine(t[4]) then
      local z = zone(t[1])
      add(NM(t[5]), NM(t[5]), L["Flight master"] .. (z and (", " .. z) or ""), "place", toMap(t[1], t[2], t[3], NM(t[5])), ICON.flight)
      if z then add(L["Flight master"] .. " " .. z, NM(t[5]), L["Flight master"] .. ", " .. z, "place", toMap(t[1], t[2], t[3], NM(t[5])), ICON.flight) end
    end
  end
  local function transports(list, what, first, sides)
    for _, t in ipairs(list or {}) do
      if not sides or mine(t[4]) then
        local z = zone(t[1])
        for i = first, #t do
          if type(t[i]) == "string" then
            local label = string.format(L["To %s"], PT(t[i]))
            add(what .. " " .. PT(t[i]), label, what .. (z and (", " .. z) or ""), "place", toMap(t[1], t[2], t[3], label), ICON.ship)
          end
        end
      end
    end
  end
  transports(LM.zeppelin, L["Zeppelin"], 4)
  transports(LM.ship, L["Ship"], 5, true)
  transports(LM.air, L["Airship"], 5, true)
  transports(LM.tram, L["Deeprun Tram"], 4)
end

-- the pages in the tabs' side lists and the sections of the Settings tab: known once their tab is built, so they are kept apart
-- from the index and listed again when more of them are there
local pages, pagesFor
local function buildPages()
  local nav, secs = UI.navEntries or {}, UI.settingsSections or {}
  local stamp = #nav * 1000 + #secs
  if pages and pagesFor == stamp then return pages end
  pages, pagesFor = {}, stamp
  local tabLabel = {}
  for _, p in ipairs(UI.panels or {}) do tabLabel[p.key] = p.label end
  local once = {}
  for _, b in ipairs(nav) do
    local label = b._searchLabel
    local key = not b._noSearch and type(label) == "string" and label ~= "" and b:GetScript("OnClick") and UI.PanelKeyOf and UI.PanelKeyOf(b)
    if key and tabLabel[key] and not once[key .. label] then
      once[key .. label] = true
      label = label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
      local btn = b
      pages[#pages + 1] = { low = label:lower(), label = label, sub = string.format(L["Page, %s"], L[tabLabel[key]]), kind = "page",
        icon = (b.icon and b.icon.GetTexture and b.icon:GetTexture()) or ICON.tab, go = function()
          if not (UI.PrepareWindow and FLT.OpenPanel) then return end
          UI.PrepareWindow(key, function()
            FLT:OpenPanel(key)
            if key == "dungeons" and UI.DungeonList then UI.DungeonList() end
            local f = btn:GetScript("OnClick"); if f then f(btn, "LeftButton") end
          end)
        end }
    end
  end
  for _, label in ipairs(secs) do
    if type(label) == "string" and label ~= "" then
      pages[#pages + 1] = { low = label:lower(), label = label, sub = string.format(L["Page, %s"], L["Settings"]), kind = "page", icon = ICON.settings,
        go = function() if FLT.OpenPanel then FLT:OpenPanel("settings") end end }
    end
  end
  return pages
end
-- builds the tabs that are not built yet, one after the other (not in combat), so their side lists can be searched
local warmed
function S.Warm()
  if warmed or not (UI.EnsurePanel and C_Timer and C_Timer.After) then return end
  warmed = true
  local keys = {}
  for _, p in ipairs(UI.panels or {}) do if p.key ~= "plugins" then keys[#keys + 1] = p.key end end
  local i = 0
  local function nextTab()
    i = i + 1
    local key = keys[i]
    if not key then return end
    if InCombatLockdown and InCombatLockdown() then warmed = nil; return end -- (the next opening of the field goes on)
    pcall(UI.EnsurePanel, key)
    C_Timer.After(0.1, nextTab)
  end
  C_Timer.After(0.2, nextTab)
end
-- the Quality of Life options: known once that page is built (it is built here when it can be - not in combat); kept apart from the
-- index so they are added as soon as they are there
local settings
local function buildSettings()
  if settings then return settings end
  if not UI.QoLOptions and UI.EnsurePanel then pcall(UI.EnsurePanel, "qol") end
  if not UI.QoLOptions then return nil end
  settings = {}
  for _, o in ipairs(UI.QoLOptions()) do
    if type(o.label) == "string" and o.label ~= "" then
      local name = o.name
      settings[#settings + 1] = { low = o.label:lower(), find = o.find, label = o.label, sub = string.format(L["Setting, %s"], o.cat or ""), kind = "setting",
        icon = ICON.settings, go = function()
          if not (UI.PrepareWindow and FLT.OpenPanel) then return end
          UI.PrepareWindow("qol", function() FLT:OpenPanel("qol"); if UI.QoLShow then UI.QoLShow(name) end end)
        end }
    end
  end
  return settings
end
function S.Reset() index, settings, pages, warmed = nil, nil, nil, nil end -- tests

-- how well a text fits: the whole text, its start, the start of a word, somewhere inside; a tie goes to the kind, then the shorter text
local function score(text, q, kind)
  local s = text:find(q, 1, true)
  if not s then return nil end
  local base = (text == q and 100) or (s == 1 and 80) or (text:sub(s - 1, s - 1):find("[%s%p]") and 60) or 40
  return base + (KIND[kind] or 0) - #text / 100
end

local hits = {}
-- the best hits for a text (at most MAXR), best first: { label, sub, kind, go, icon, id, q, score }
function S.Find(text)
  for i = #hits, 1, -1 do hits[i] = nil end
  local q = low(text):gsub("^%s+", ""):gsub("%s+$", "")
  if #q < 2 then return hits end
  if not index then build() end
  local labels = {}
  for _, e in ipairs(index) do
    local sc = score(e.low, q, e.kind)
    if sc then
      local key = e.kind .. ":" .. e.label .. ((e.kind == "material" or e.kind == "place" or e.kind == "trainer") and e.sub or "") -- (a dungeon is in the index under several names: once in the hits)
      local old = labels[key]
      if not old then e.score = sc; labels[key] = e; hits[#hits + 1] = e
      elseif sc > old.score then old.score = sc end
    end
  end
  for _, e in ipairs(buildPages()) do
    local sc = score(e.low, q, e.kind)
    if sc then e.score = sc; hits[#hits + 1] = e end
  end
  -- settings: by their name, or (weaker) by a word of their description
  for _, e in ipairs(buildSettings() or {}) do
    local sc = score(e.low, q, e.kind) or (type(e.find) == "string" and e.find:find(q, 1, true) and 30) or nil
    if sc then e.score = sc; hits[#hits + 1] = e end
  end
  -- every other piece of gear in the game: only by its name; a click shows the item
  if FLT.EachItemName then
    local n = 0
    FLT.EachItemName(q, function(id, name)
      if not S._seenItems[id] then
        n = n + 1
        hits[#hits + 1] = { label = name, sub = L["Item"], kind = "item", id = id, score = score(name:lower(), q, "item") or 0,
          go = function()
            if SetItemRef then pcall(SetItemRef, "item:" .. id, "|Hitem:" .. id .. "|h[" .. name .. "]|h", "LeftButton") end
          end }
      end
      return n >= 40
    end)
  end
  table.sort(hits, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if (a.n or 0) ~= (b.n or 0) then return (a.n or 0) > (b.n or 0) end -- (a material: the profession with more recipes first)
    if a.label ~= b.label then return a.label < b.label end
    return (a.sub or "") < (b.sub or "")
  end)
  for i = #hits, MAXR + 1, -1 do hits[i] = nil end
  return hits
end

-- the magnifier in the window's head (UI/MainFrame.lua calls this once): left of the given button
function UI.AttachSearch(frame, anchor)
  local btn = UI.GoldButton(frame, "", 30, 26, "Interface\\Common\\UI-Searchbox-Icon", 11)
  btn:SetPoint("RIGHT", anchor, "LEFT", -6, 0); btn:SetFrameLevel(frame:GetFrameLevel() + 25)
  if btn.icon then
    btn.icon:ClearAllPoints(); btn.icon:SetSize(14, 14); btn.icon:SetPoint("CENTER", 0, 0)
    btn.icon:SetVertexColor(FLT.SkinC(1, 0.80, 0.30))
  end
  btn:SetScript("OnMouseDown", nil); btn:SetScript("OnMouseUp", nil)

  -- the field: black, with a thin gold line (plain textures on purpose: it lies on the banner picture and must stay solid when
  -- the window is see-through). It is clipped, so the text does not run out while it slides open.
  local box = CreateFrame("Frame", nil, frame); box:SetHeight(26); box:SetWidth(1); box:SetPoint("RIGHT", btn, "LEFT", -6, 0)
  box:SetFrameLevel(frame:GetFrameLevel() + 25); box:Hide()
  if box.SetClipsChildren then box:SetClipsChildren(true) end
  -- 6.13.0-beta17 (user 09.12.2026: "search bar bitte mit den gleichen rundungen an den ecken machen wie die button daneben"): the
  -- buttons' plate, black inside (the inner fill keeps clear of the rounded corners)
  local plate = UI.Plate(box, 26)
  local fill = box:CreateTexture(nil, "BORDER"); fill:SetPoint("TOPLEFT", 3, -3); fill:SetPoint("BOTTOMRIGHT", -3, 3); fill:SetColorTexture(0, 0, 0, 0.85)
  local eb = CreateFrame("EditBox", nil, box); eb:SetAutoFocus(false); eb:SetFontObject("ChatFontNormal")
  eb:SetSize(WIDTH - 18, 20); eb:SetPoint("RIGHT", box, "RIGHT", -8, 0); eb:SetMaxLetters(40)
  local ph = FLT.NewFS(eb, nil, "ARTWORK", "GameFontDisableSmall"); ph:SetPoint("LEFT", 2, 0); ph:SetText(L["Search OneForAll..."])

  -- the hits, under the field
  local res = CreateFrame("Frame", nil, frame); res._ofaNoBG = true; UI.FramedPanel(res)
  res:SetFrameLevel(frame:GetFrameLevel() + 60); res:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -3); res:SetWidth(360); res:EnableMouse(true); res:Hide()
  res.rows = {}
  local close
  local function rowFor(i)
    local r = res.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, res); r:SetHeight(26); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 26); r:SetPoint("RIGHT", -4, 0)
    local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(FLT.SkinC(0.90, 0.66, 0.22, 0.18))
    r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", 4, 0)
    r.sub = FLT.NewFS(r, nil, "OVERLAY", "GameFontDisableSmall"); r.sub:SetPoint("RIGHT", -6, 0); r.sub:SetJustifyH("RIGHT")
    r.sub:SetWordWrap(false)
    r.text = FLT.NewFS(r, nil, "OVERLAY", "GameFontHighlight"); r.text:SetPoint("LEFT", 30, 0); r.text:SetPoint("RIGHT", r.sub, "LEFT", -6, 0)
    r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
      local go = self.hit and self.hit.go
      close(true)
      if go then FLT.SafeCall("Search", go) end
    end)
    r:SetScript("OnEnter", function(self)
      local id = self.hit and self.hit.id
      if not id then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if GameTooltip.SetItemByID then GameTooltip:SetItemByID(id) else GameTooltip:SetHyperlink("item:" .. id) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    res.rows[i] = r
    return r
  end
  local first
  local function paint()
    local q = eb:GetText() or ""
    ph:SetShown(q == "")
    local list = S.Find(q)
    local trimmed = q:gsub("^%s+", ""):gsub("%s+$", "")
    first = nil
    if #trimmed < 2 then res:Hide(); return end
    local n = 0
    for _, h in ipairs(list) do
      n = n + 1
      local r = rowFor(n)
      r.hit = h
      local quality = h.q or (h.id and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(h.id)) or nil
      local col = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
      r.text:SetText(h.label)
      if col then r.text:SetTextColor(col.r, col.g, col.b) else r.text:SetTextColor(FLT.TextC(0.95, 0.93, 0.88)) end
      -- (the kind on the right takes only the room it needs: the name was cut short next to a fixed 150 px column, 6.13.0-beta17)
      r.sub:SetWidth(0); r.sub:SetText(h.sub or "")
      r.sub:SetWidth(math.min(math.ceil(r.sub:GetStringWidth() or 0) + 2, 150))
      local icon = h.icon or (h.id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(h.id)) or "Interface\\Icons\\INV_Misc_QuestionMark"
      r.icon:SetTexture(icon)
      if h.id then r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else r.icon:SetTexCoord(0, 1, 0, 1) end
      r:Show()
      first = first or h
    end
    -- the last line: the same text in the Quality of Life settings (their own search)
    n = n + 1
    local r = rowFor(n)
    r.hit = { go = function()
      if not (UI.PrepareWindow and FLT.OpenPanel) then return end
      UI.PrepareWindow("qol", function() FLT:OpenPanel("qol"); if UI.QoLSearch then UI.QoLSearch(trimmed) end end)
    end }
    r.text:SetText(string.format(L["Search the settings for \"%s\""], trimmed)); r.text:SetTextColor(FLT.TextC(0.78, 0.75, 0.68))
    r.sub:SetText(""); r.sub:SetWidth(1); r.icon:SetTexture(ICON.settings); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92); r:Show()
    first = first or r.hit
    for i = n + 1, #res.rows do res.rows[i]:Hide() end
    res:SetHeight(n * 26 + 8)
    res:Show()
  end

  -- the slide: the width runs to its target; the OnUpdate is only set while it moves
  local cur, target = 0, 0
  local function step(self, el)
    local d = WIDTH / SLIDE * (el or 0)
    if cur < target then cur = math.min(target, cur + d) else cur = math.max(target, cur - d) end
    self:SetWidth(math.max(1, cur))
    if cur == target then
      self:SetScript("OnUpdate", nil)
      if target == 0 then self:Hide() end
    end
  end
  local function slide(to)
    target = to
    if to > 0 then box:Show() end
    box:SetScript("OnUpdate", step)
  end
  close = function(now)
    eb:ClearFocus(); eb:SetText(""); res:Hide(); GameTooltip:Hide()
    if now then cur, target = 0, 0; box:SetScript("OnUpdate", nil); box:SetWidth(1); box:Hide() else slide(0) end
  end
  local function open() slide(WIDTH); eb:SetFocus(); S.Warm() end -- (the cursor is in the field at once)

  local pending
  eb:SetScript("OnTextChanged", function(self, user)
    ph:SetShown((self:GetText() or "") == "")
    if pending then return end
    if not (C_Timer and C_Timer.After) then paint(); return end
    pending = true
    C_Timer.After(0.15, function() pending = nil; if box:IsShown() then paint() end end) -- (not on every key)
  end)
  eb:SetScript("OnEnterPressed", function()
    local go = first and first.go
    close(true)
    if go then FLT.SafeCall("Search", go) end
  end)
  eb:SetScript("OnEscapePressed", function() close() end)
  eb:SetScript("OnEditFocusLost", function(self)
    -- an empty field closes again; with a text it stays, so a hit can be clicked
    -- (not when the magnifier is clicked: its click closes the field - beta18, user 09.12.2026: it closed a bit and opened again)
    if (self:GetText() or "") == "" and target > 0 and not btn:IsMouseOver() then close() end
  end)
  btn:SetScript("OnClick", function()
    GameTooltip:Hide()
    if target > 0 then close() else open() end
  end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetText(L["Search"])
    GameTooltip:AddLine(L["Everything in OneForAll: pages, dungeons, bosses, loot, quests, recipes, materials, books, pets, talents, trainers, flight masters, items and settings - type at least two letters."], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  frame:HookScript("OnHide", function() close(true) end)
  UI.searchButton = btn
  S._ui = { open = open, close = close, box = box, eb = eb, res = res, paint = paint } -- tests
  return btn
end
