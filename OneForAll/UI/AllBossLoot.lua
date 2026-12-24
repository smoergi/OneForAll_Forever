local _, FLT = ...
local UI = FLT.UI
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local function NM(s) return FLT.Name and FLT.Name(s) or s end

-- "All bosses" (6.21.0-beta1, user 22.12.2026): the loot of a whole dungeon or raid in one list, opened by the small row above the
-- first boss in Bosses & Loot (UI/Dungeons.lua, entry 0). One row per item: the boss (picture, number, name - a click opens him), the
-- item, its change in %, drop chance and wishlist star. An item of several bosses is one row ("3. + 7.").
-- Order: wishlist, upgrades by %, upgrades only for the spec of another gear set (blue arrow), the rest your class can use, what it
-- cannot use (dimmed) - inside the last three by boss. Without Gear Value: wishlist, then by boss. The recipes are at the bottom,
-- folded. "Only upgrades" (OneForAllDB.allLootUp) leaves the first three groups.
-- Lean: the list of a dungeon is made once; only the rows in view exist (at most 30, used again while scrolling); the item data event is
-- only listened to while something is missing and the page is open.

local ROW_H, W, ROWS = 36, 510, 30 -- ROWS: more than ever fit into the view
local TRASH_ICON = "Interface\\Icons\\INV_Misc_Bag_10_Blue"
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- the items (each once, with every boss that has it) and the recipes (the same) of a dungeon
local function collect(d, normalize)
  local items, recipes, byItem, byRecipe = {}, {}, {}, {}
  local bosses = d.bosses or {}
  local showRecipes = not (type(OneForAllDB) == "table" and OneForAllDB.dungeonRecipes == false)
  local function addRecipe(e, i)
    local key = e.r.ri or e.r.s
    local r = byRecipe[key]
    if not r then r = { e = e, from = {} }; byRecipe[key] = r; recipes[#recipes + 1] = r end
    for _, x in ipairs(r.from) do if x == i then return end end
    r.from[#r.from + 1] = i
  end
  local function add(item, i)
    local rec = normalize(item)
    local e = rec.id and FLT.RecipeOfItem and FLT.RecipeOfItem(rec.id)
    if e then return addRecipe(e, i) end -- (user: "Rezepte ganz unten" - also those in a boss's own loot or from the trash)
    local key = rec.id or rec.name
    if not key then return end
    local it = byItem[key]
    if not it then it = { rec = rec, from = {}, order = #items + 1 }; byItem[key] = it; items[#items + 1] = it end
    if it.from[#it.from] ~= i then it.from[#it.from + 1] = i end
  end
  for i, boss in ipairs(bosses) do
    for _, e in ipairs(showRecipes and FLT.GetBossRecipes and FLT.GetBossRecipes(boss.npcID) or {}) do addRecipe(e, i) end
  end
  for i, boss in ipairs(bosses) do
    for _, item in ipairs(boss.loot or (d.bossLoot and d.bossLoot[boss.name]) or {}) do add(item, i) end
  end
  for _, item in ipairs(d.trashLoot or {}) do add(item, #bosses + 1) end
  for _, r in ipairs(recipes) do table.sort(r.from) end
  table.sort(recipes, function(a, b)
    if a.e.prof ~= b.e.prof then return a.e.prof < b.e.prof end
    local x, y = a.e.r.rn or a.e.r.n or "", b.e.r.rn or b.e.r.n or ""
    if x ~= y then return x < y end
    return (a.e.r.ri or a.e.r.s or 0) < (b.e.r.ri or b.e.r.s or 0)
  end)
  return items, recipes
end

-- group (1 wishlist, 2 upgrade, 3 upgrade for another spec, 4 rest, 5 not for your class), % and its kind; 4th value: the game does
-- not know the item yet
local function rate(id, valueOn)
  local wish = id and FLT.IsOnWishlist and FLT.IsOnWishlist(id)
  if not (id and FLT.IsGearItem and FLT.IsGearItem(id) and GetItemInfoInstant) then return wish and 1 or 4 end
  local _, _, _, loc, _, cid, sub = GetItemInfoInstant(id)
  local GV = FLT.GearValue
  local can = not (FLT.GearCanUse and not FLT.GearCanUse(loc, cid, sub)) and not (GV and GV.ForMyClass and not GV.ForMyClass(id))
  if not valueOn then return wish and 1 or can and 4 or 5 end
  if not can then return wish and 1 or 5 end
  local kind, pct, _, _, _, _, iPct = GV.Change(id)
  if FLT.QoL.Get("gvMode") == "item" and iPct then pct = iPct end -- (the number the tooltip shows)
  local up, other = FLT.GearMarks.IsUpgrade(id)
  local missing = not kind and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) or false
  return wish and 1 or up and (other == "spec" and 3 or 2) or 4, pct, kind, missing
end

local function better(a, b)
  if a.group ~= b.group then return a.group < b.group end
  if a.group <= 2 and (a.first or false) ~= (b.first or false) then return a.first or false end
  if a.group <= 2 and a.gain ~= b.gain then return a.gain > b.gain end
  if a.from[1] ~= b.from[1] then return a.from[1] < b.from[1] end
  return a.order < b.order
end

-- "3. + 7. + ..." of the bosses an entry comes from
local function numbers(from, trash)
  local t = {}
  for k, i in ipairs(from) do
    if k > 3 then t[k] = "..."; break end
    t[k] = i == trash and L["Trash"] or (i .. ".")
  end
  return table.concat(t, " + ")
end

-- fills the detail pane p of dungeon d; h = the helpers of UI/Dungeons.lua. p.Fill() sorts and draws it (now, and every time it is shown)
function UI.AllBossLoot(p, d, h)
  local bosses = d.bosses or {}
  local TRASH = #bosses + 1
  local items, recipes = collect(d, h.normalize)
  local shown, rows, recItems = {}, {}, {}
  local waiting, refused, pending = {}, {}, false
  local recOpen, recBox = false, nil

  local ring = UI.CreateRingFrame(p, 72, "gold"); ring:SetPoint("TOPLEFT", 12, -10)
  if not h.picture(ring.portrait, d.key, 1, 1) then FLT.SetTex(ring.portrait, "Interface\\Icons\\INV_Box_01") end
  local head = FLT.NewFS(p, nil, "OVERLAY", "GameFontNormalLarge"); head:SetPoint("TOPLEFT", 112, -20); head:SetJustifyH("LEFT")
  head:SetText(L["All bosses"]); head:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  local sub = FLT.NewFS(p, nil, "OVERLAY", "GameFontHighlightSmall"); sub:SetPoint("TOPLEFT", 113, -50); sub:SetTextColor(FLT.TextC(0.84, 0.81, 0.74))
  local dv = p:CreateTexture(nil, "ARTWORK"); FLT.SetTex(dv, UI.ASSET_ROOT .. "divider_ornate")
  dv:SetPoint("TOPLEFT", 108, -66); dv:SetPoint("TOPRIGHT", -24, -66); dv:SetHeight(20)
  local only = UI.GoldButton(p, L["Only upgrades"], 112, 22, nil, 11); only:SetPoint("TOPRIGHT", -26, -14)

  local sf = CreateFrame("ScrollFrame", nil, p, "UIPanelScrollFrameTemplate"); sf:SetPoint("TOPLEFT", 12, -90); sf:SetPoint("BOTTOMRIGHT", -2, 8); h.tidyScroll(sf, h.panel)
  local child = CreateFrame("Frame", nil, sf); child:SetSize(515, 1); sf:SetScrollChild(child)
  local none = FLT.NewFS(child, nil, "OVERLAY", "GameFontDisable"); none:SetPoint("TOPLEFT", 8, -10); none:SetWidth(495); none:SetJustifyH("LEFT")

  local function name(i) if i == TRASH then return L["Trash"] end local b = bosses[i]; return NM(b.name or tostring(b)) end
  local function chanceOf(i, id) if FLT.GetDropChance then return FLT.GetDropChance(d.name, i == TRASH and "Trash" or bosses[i].name, id) end end

  local function makeRow(n)
    local row = CreateFrame("Button", nil, child); row:SetSize(W, 34)
    row._ofaTipFollow = true -- (the item tooltip hangs at the mouse)
    h.cardBg(row, 0.055, 0.067, 0.080, (n % 2 == 0) and 0.96 or 0.88)
    -- the boss: a button of its own over the left part
    local b = CreateFrame("Button", nil, row); b:SetSize(142, 34); b:SetPoint("LEFT", 0, 0)
    local ringB = UI.CreateRingFrame(b, 32, "gold"); ringB:SetPoint("LEFT", 2, 0); row.face = ringB.portrait
    row.from = FLT.NewFS(b, nil, "OVERLAY", "GameFontHighlightSmall"); row.from:SetPoint("LEFT", 37, 0); row.from:SetWidth(103); row.from:SetJustifyH("LEFT")
    if row.from.SetMaxLines then row.from:SetMaxLines(2) end
    b:SetScript("OnEnter", function(self)
      local it = row.it
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      for _, i in ipairs(it.from) do
        local c = chanceOf(i, it.rec.id)
        GameTooltip:AddDoubleLine((i == TRASH and "" or i .. ". ") .. name(i), c and h.chanceText(c) or " ", 1, 0.82, 0.20, 1, 1, 1)
      end
      GameTooltip:AddLine(string.format(L["Click to show %s."], name(it.from[1])), 0.8, 0.8, 0.8, true); GameTooltip:Show()
      row.from:SetTextColor(FLT.TextC(1, 0.82, 0.20))
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide(); row.from:SetTextColor(FLT.TextC(0.84, 0.81, 0.74)) end)
    b:SetScript("OnClick", function() h.select(row.it.from[1]) end)
    row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(26, 26); row.icon:SetPoint("LEFT", 149, 0)
    row.name = FLT.NewFS(row, nil, "OVERLAY", "GameFontNormal"); row.name:SetPoint("TOPLEFT", 184, -3); row.name:SetWidth(182); row.name:SetJustifyH("LEFT")
    if row.name.SetWordWrap then row.name:SetWordWrap(false) end
    row.slot = FLT.NewFS(row, nil, "OVERLAY", "GameFontDisableSmall"); row.slot:SetPoint("TOPLEFT", 184, -19); row.slot:SetWidth(182); row.slot:SetJustifyH("LEFT")
    if row.slot.SetWordWrap then row.slot:SetWordWrap(false) end
    row.pct = FLT.NewFS(row, nil, "OVERLAY", "GameFontHighlight"); row.pct:SetPoint("RIGHT", -94, 0); row.pct:SetJustifyH("RIGHT"); row.pct._ofaNoAnchor = true
    row.ch = FLT.NewFS(row, nil, "OVERLAY", "GameFontHighlightSmall"); row.ch:SetPoint("RIGHT", -48, 0); row.ch:SetJustifyH("RIGHT"); row.ch._ofaNoAnchor = true
    row.ch:SetTextColor(FLT.TextC(0.70, 0.68, 0.62))
    local cho = CreateFrame("Frame", nil, row); cho:SetPoint("RIGHT", -42, 0); cho:SetSize(46, 30); row.chHover = cho
    cho:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Drop chance"], 1, 0.82, 0.20)
      if #row.it.from > 1 and row.best then GameTooltip:AddLine(name(row.best), 1, 1, 1) end
      h.chanceNote(row.kills, row.scaled); GameTooltip:Show()
    end)
    cho:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if UI.WishStar then row.star = UI.WishStar(row); row.star:SetPoint("RIGHT", -12, 0) end
    row.b = b
    row:SetScript("OnEnter", function(self)
      h.tip(self, row.it.rec, N"Dungeon loot")
      h.color(row.name, row.it.rec, 0.55, 0.78, 1.00)
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(_, button) h.click(row.it.rec, button) end)
    row.vis = { { text = row.name, icon = row.icon, r = 0.55, g = 0.78, b = 1.00 } }
    rows[n] = row
    return row
  end

  local function fillRow(row, it)
    local rec, first = it.rec, it.from[1]
    row.it = it
    row:SetAlpha(it.dim and 0.5 or 1)
    if row.faceOf == first then -- (his picture is there already)
    elseif first == TRASH then row.face._ofaNpc = nil; FLT.SetTex(row.face, TRASH_ICON); row.face:SetTexCoord(0.04, 0.96, 0.04, 0.96)
    elseif UI.setBossPortrait then UI.setBossPortrait(row.face, d, bosses[first]) end
    row.faceOf = first
    row.from:SetText(#it.from > 1 and numbers(it.from, TRASH) or first == TRASH and L["Trash"] or (first .. ". " .. name(first)))
    row.name:SetText(rec.name or "")
    row.slot:SetText(rec.slot and (FLT.SlotText and FLT.SlotText(rec.slot) or rec.slot) or "")
    row.vis[1].rec = rec
    if row.ofaUp then row.ofaUp:Hide() end -- (the arrow of the item that was here before)
    h.refresh(row.vis) -- name in the client's language, quality colour, icon, arrow
    -- the change in %: green up, blue for another spec's set (no number: it would be the wrong spec's), pale red down
    local txt, r, g, b = "", 0.25, 1, 0.25
    if it.pct and FLT.GearValue then
      if it.kind == "up" or it.kind == "new" then txt = "+" .. FLT.GearValue.Pct(it.pct) .. "%"
      elseif it.kind == "down" and it.group ~= 3 then txt, r, g, b = "-" .. FLT.GearValue.Pct(it.pct) .. "%", 0.72, 0.42, 0.38 end
    end
    row.pct:SetText(txt); row.pct:SetTextColor(FLT.TextC(r, g, b))
    local best, kills, scaled
    for _, i in ipairs(it.from) do
      local c, k, s = chanceOf(i, rec.id)
      if c and (not best or c > best) then best, kills, scaled, row.best = c, k, s, i end
    end
    row.kills, row.scaled = kills, scaled
    row.ch:SetText(best and h.chanceText(best) or ""); row.chHover:SetShown(best and true or false)
    local tier = h.tierOf(rec)
    if tier and not row.tier then row.tier = h.tierButton(row) end
    if row.tier then row.tier.tier = tier; row.tier:SetShown(tier and true or false) end
    if row.star then if tier or not rec.id then row.star:Hide() else row.star:SetItem(rec.id) end end
    row:Show()
    -- the mouse is on a row that shows something else now: its tooltip follows
    for _, f in ipairs({ row, row.b }) do
      if GameTooltip.IsOwned and GameTooltip:IsOwned(f) and f:GetScript("OnEnter") then f:GetScript("OnEnter")(f) end
    end
  end

  -- the rows in view: entry i always sits on row (i - 1) % ROWS + 1; force = the list was sorted anew
  local function draw(force)
    local from = math.max(1, math.floor(((sf:GetVerticalScroll() or 0) - 2) / ROW_H) + 1)
    for i = from, from + ROWS - 1 do
      local n = (i - 1) % ROWS + 1
      local it, row = shown[i], rows[n]
      if it then
        row = row or makeRow(n)
        if force or row.index ~= i or row.it ~= it then
          row.index = i
          row:ClearAllPoints(); row:SetPoint("TOPLEFT", 0, -2 - (i - 1) * ROW_H)
          fillRow(row, it)
        end
      elseif row then row.index = nil; row:Hide() end
    end
  end
  sf:HookScript("OnVerticalScroll", function() draw() end)

  -- Recipes: folded at first, the rows are made when it is opened for the first time
  local hdr = CreateFrame("Button", nil, child); hdr:SetSize(W, 30)
  UI.MarkBG(UI.RoundRect(hdr, hdr, "BACKGROUND", 0, 7, 1, 0.075, 0.068, 0.058, 0.96))
  UI.RoundRect(hdr, hdr, "BORDER", 0, 8, 0, 0.42, 0.33, 0.20, 0.9, UI.ASSET_ROOT .. "window_ring")
  local chev = hdr:CreateTexture(nil, "OVERLAY"); chev:SetSize(14, 14); chev:SetPoint("LEFT", 10, 0); FLT.SetTex(chev, UI.ASSET_ROOT .. "chevron")
  local ht = FLT.NewFS(hdr, nil, "OVERLAY", "GameFontNormal"); ht:SetPoint("LEFT", 30, 0); ht:SetText(string.format(L["Recipes (%d)"], #recipes)); ht:SetTextColor(FLT.TextC(1, 0.82, 0.20))
  local hn = FLT.NewFS(hdr, nil, "OVERLAY", "GameFontDisableSmall"); hn:SetPoint("RIGHT", -10, 0); hn:SetText(L["rare drops from a shared recipe pool"])
  local function place()
    local upOnly = only:IsShown() and OneForAllDB.allLootUp and true or false
    local y = 2 + #shown * ROW_H
    if #shown == 0 then y = y + 34 end
    local rec = #recipes > 0 and not upOnly
    hdr:SetShown(rec)
    if rec then
      hdr:ClearAllPoints(); hdr:SetPoint("TOPLEFT", 0, -y - 8); y = y + 40
      if recOpen then chev:SetTexCoord(0, 0.5, 0, 1) else chev:SetTexCoord(0.5, 1, 0, 1) end
      if recOpen and not recBox then
        recBox = CreateFrame("Frame", nil, child); recBox:SetSize(W, #recipes * ROW_H)
        for j, r in ipairs(recipes) do
          h.recipeRow(recBox, j, r.e, -(j - 1) * ROW_H, recItems, #r.from == 1 and name(r.from[1]) or numbers(r.from, TRASH))
        end
      end
    end
    if recBox then
      recBox:SetShown(rec and recOpen)
      if rec and recOpen then recBox:ClearAllPoints(); recBox:SetPoint("TOPLEFT", 0, -y); y = y + #recipes * ROW_H; h.refresh(recItems) end
    end
    child:SetHeight(math.max(1, y))
  end
  hdr:SetScript("OnClick", function() recOpen = not recOpen; place() end)

  function p.Fill()
    local GM = FLT.GearMarks
    local valueOn = GM and GM.On and GM.On() and FLT.GearValue and FLT.GearValue.Change and true or false
    only:SetShown(valueOn)
    local upOnly = valueOn and type(OneForAllDB) == "table" and OneForAllDB.allLootUp and true or false
    only:SetActive(upOnly)
    wipe(shown); wipe(waiting)
    for _, it in ipairs(items) do
      local missing
      it.group, it.pct, it.kind, missing = rate(it.rec.id, valueOn)
      -- ("Item against item": a place that was empty has no such number - ahead of all the others)
      if it.kind == "new" and it.pct and FLT.QoL.Get("gvMode") == "item" then it.first = true else it.first = nil end
      it.gain = it.pct and ((it.kind == "up" or it.kind == "new") and it.pct or it.kind == "down" and -it.pct) or 0
      it.dim = it.group == 5
      if it.dim and not valueOn then it.group = 4 end -- (strictly by boss then)
      if missing and not refused[it.rec.id] then
        waiting[it.rec.id] = true
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(it.rec.id) end
      end
      if not upOnly or it.group <= 3 then shown[#shown + 1] = it end
    end
    table.sort(shown, better)
    draw(true)
    sub:SetText(string.format(L["%d items"], #shown) .. "  |  " .. (valueOn and L["wishlist first, then the best upgrades"] or L["wishlist first, then by boss"]))
    none:SetText(#shown == 0 and (upOnly and L["No upgrade and no wishlist item drops here."] or L["No loot is known here yet."]) or "")
    place()
    if next(waiting) then p:RegisterEvent("GET_ITEM_INFO_RECEIVED") else p:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
  end
  p:SetScript("OnEvent", function(_, _, id, ok)
    if not waiting[id] then return end
    waiting[id] = nil
    if ok == false then refused[id] = true end -- (the server does not know it: not asked for again)
    if pending then return end
    pending = true -- (many items come at once: one pass)
    C_Timer.After(0.3, function() pending = false; if p:IsVisible() then p.Fill() end end)
  end)
  p:SetScript("OnShow", p.Fill) -- (gear, wishlist or spec may have changed)
  p:SetScript("OnHide", function() p:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end)
  only:SetScript("OnClick", function()
    if type(OneForAllDB) ~= "table" then return end
    OneForAllDB.allLootUp = not OneForAllDB.allLootUp or nil
    sf:SetVerticalScroll(0); p.Fill()
  end)
  only:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(L["Only upgrades"], 1, 0.82, 0.20)
    GameTooltip:AddLine(L["Shows only upgrades for you and items on your wishlist."], 1, 1, 1, true); GameTooltip:Show()
  end)
  only:HookScript("OnLeave", function() GameTooltip:Hide() end)
  p._rows, p._shown, p._only, p._recipes = rows, shown, only, hdr:GetScript("OnClick") -- tests
  p.Fill()
end
UI._allLoot = { collect = collect, rate = rate, better = better, numbers = numbers } -- tests
