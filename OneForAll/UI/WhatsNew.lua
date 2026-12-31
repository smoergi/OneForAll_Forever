local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local UI = FLT.UI
local makeTexture, makeButton = UI.makeTexture, UI.makeButton

-- "Noteworthy changes" popup. Shown once per account after logging in with a
-- new NEWS_ID (change it for the next release with news). /ofa news reopens it.
-- 5.6.3 (user 16.10.): only the Gear Planner. 5.7.0 (user 22.10.): Quality of Life, enchants, set buttons.
-- 6.0.2 (user 01.11.): World Map, dungeon quests, Gear Planner filters, talent import - not shown automatically.

local NEWS_AUTO = true -- set true (and a new NEWS_ID) for the next release with news
-- 6.1.6 (agreed with the user 06.11.): more reagent sources and more quest "!" on the world map, not shown automatically.
-- 6.2.0 (user 07.11.): only the languages, shown automatically once.
-- 6.2.2 (user 09.11.): the info bar and guild members on the world map, shown automatically once.
-- 6.2.6 (user 12.11.): Skill-Up Helper, Profit, the new stat weights - shown automatically once.
-- 6.2.10 (user 16.11.): the new dungeon pictures and the armor / weapon type filter - NOT shown automatically.
-- 6.2.12 (user 19.11.): Guild Games with special thanks to Gaelda, Ritter Roulade and Deaders, and "Smaller changes"
-- (Skill-Up changes, low level quests, walking routes) - shown automatically once.
-- 6.2.13 (user 21.11.): BiS List, Cheap Upgrades with the Cheap Upgrade Scan, the new stat weights - shown automatically once.
-- 6.2.14 (user 23.11.): the dungeon tracker and OneForAll in colour (own window colours) - shown automatically once.
-- 6.3.0 (user 27.11.: "1. sollte mit rein, sollte aber nicht aufploppen beim start"): only the gathering professions with the
-- Trainers page - NOT shown automatically (NEWS_ID stays "6.2.14", so players who saw those news get no popup).
-- 6.4.0 (user 28.11.: "Position auf der Dungeonkarte, TSM-Unterstuetzung", "Ja, aufploppen"): shown automatically once.
-- 6.5.0 (user 29.11.: "Pawn + eigene Profile, Restock beim Haendler", "Ja, aufpoppen"): shown automatically once.
-- 6.6.0: no news (NEWS_ID stayed 6.5.0).
-- 6.7.0 (user 01.12.: "Armory > Characters, Planen fuer andere Charaktere, OFA-Reiter im Auktionshaus", "Ja, aufpoppen"): shown
-- automatically once.
-- 6.8.0 (user 03.12.: "Attunements-Seite, Hexenmeister-Grimoires, Abklingzeiten im Profit", "Nein, nur ueber /ofa news"): NOT shown
-- automatically (NEWS_ID stays "6.7.0", so players who saw those news get no popup).
-- 6.9.0 (user 05.12.: "Ja, diese drei" = boat / zeppelin times, flight masters learned, cooldown choice; "Nein, nur ueber /ofa news"):
-- NOT shown automatically (NEWS_ID stays "6.7.0").
-- 6.10.0 (user 06.12.: "Plugin-Tab und API, Data Broker in der Infoleiste, Buff Reminder, Dungeon-Position entfernt", "Ja, aufpoppen"):
-- shown automatically once.
-- 6.11.0 (user 07.12.: "Gear Sets", "Ja, aufpoppen"): shown automatically once; first version with the drop-down of older news.
-- 6.12.0 (user 08.12.: quest preparation, tracker modules, the quest list inside dungeons and the reworked dungeon data in ONE entry
-- ("die ganzen dungeon sachen zusammenfassen"), and last that the popup can be switched off; "Ja, aufpoppen"): shown automatically once.
-- 6.13.0: news (search, dungeon tiles / tracker portraits, the game's map pin), NOT shown automatically (user 09.12.2026: popup "Nein";
-- NEWS_ID stays "6.12.0").
-- 6.14.0: news (raids, gear sets quick add, quest preparation), NOT shown automatically (user 10.12.2026: popup "Nein"; NEWS_ID stays
-- "6.12.0").
-- 6.15.0: news (first and surname, where the items of a gear set are), NOT shown automatically (user 12.12.2026: popup "Nein";
-- NEWS_ID stays "6.12.0").
-- 6.16.0: news (raid maps and boss abilities, recipe materials after the hotfix, windows and tooltips like the game's), NOT shown
-- automatically (user 14.12.2026: popup "Nein"; NEWS_ID stays "6.12.0").
-- 6.17.0 (user 15.12.2026: only the dungeon position - "dass sie zurueck ist.. mal sehen wie lange.. und dass sie etwas ruckelig
-- ist, aber besser als gar nichts"; "Ja, aufpoppen"): shown automatically once.
-- 6.18.0 (user 18.12.2026: raid loot / Umbrinoth / BiS, Skill-Up, PvP prices + loot window; popup "Nein, nicht aufpoppen"): NOT shown
-- automatically (NEWS_ID stays "6.17.0").
-- 6.19.0 (user 20.12.2026: Gear Score, Hunter Pets "Current Zone", recipe details "To craft / Profit"; popup "Nein, kein Popup"): NOT
-- shown automatically (NEWS_ID stays "6.17.0").
-- 6.20.0 (user 22.12.2026: recipes of your alts, Gear Score and spec in the tooltip, flight times + auction house tab; popup "Nein, kein
-- Popup"): NOT shown automatically (NEWS_ID stays "6.17.0"). The block of 6.10.0 dropped out (10 blocks).
-- 6.21.0 (user 24.12.2026: All bosses, vendors with recipes, the new options; popup "Nein"): NOT shown automatically (NEWS_ID stays
-- "6.17.0"). The block of 6.11.0 dropped out.
-- 6.22.0 (user 27.12.2026: Tier 0.5 quests, quest preparation, class reagents, Working Overtime; popup "Nein, kein Popup"): NOT shown
-- automatically (NEWS_ID stays "6.17.0"). The block of 6.12.0 dropped out.
-- 6.23.0 (user 28.12.2026: Auto switch, leftover quest items, Community and support; "Ja, aufpoppen"): shown automatically once. The block of
-- 6.13.0 dropped out.
-- 6.24.0 (user 31.12.2026: Riding gear, talents, Gear Planner, biomes + dungeon tracker; popup "Nein, kein Popup"): NOT shown automatically
-- (NEWS_ID stays "6.23.0"). The block of 6.14.0 dropped out.
local NEWS_ID = "6.23.0"

-- images (optional): pictures in a row under the lines, each { tex, shown width, shown height, texcoord right,
-- texcoord bottom } (made by tools/art/proc_news.py from the user's screenshots in source_images/news)
-- qol = the Quality of Life group the button opens; shot = a screenshot behind a "Show me" button (user 09.11.):
-- { texture, shown width, shown height, texcoord right, texcoord bottom } (tools/art/proc_news.py)
-- NEWS = the last versions that had news, NEWEST FIRST, at most 10 (6.11.0-beta53, user 07.12.2026: "ein dropdown ... fuer die letzten
-- 10 versionen ... oben immer das aktuellste in gruen ... leere versionsnummer brauchen wir natuerlich nicht"): a release with news puts
-- its block { ver, entries } on top and drops the eleventh; the older blocks stay as they are (their buttons must still lead somewhere -
-- take a button out of an old block when its page is gone). The popup opens the newest block; the drop-down in its head shows the others.
local NEWS = {
 { ver = "6.24.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Foot_Kodo", title = N"Riding gear", tab = "armory", gearsets = true, button = N"Open Gear Sets",
    lines = {
      N"|cff7fd4ffWhile you ride|r - pick trinkets, gloves and boots that go on when you mount up. Your own gear comes back when you dismount.",
      N"|cff7fd4ffGear Sets > Riding gear|r - off until you pick something. It pauses in dungeons, raids and battlegrounds, and never switches in combat.",
    } },
  { icon = "Interface\\Icons\\Ability_Marksmanship", title = N"Talent presets and your next point", tab = "talents", button = N"Open Talent Trees",
    lines = {
      N"|cff7fd4ffPresets|r - up to 20 per class in a drop-down: create, rename and delete them.",
      N"|cff7fd4ffPoint order|r - a talentsforever.com link keeps the order of its points, and so does our own export.",
      N"|cff7fd4ffNext talent|r - the game's talent window (N) marks the talent for your next point. Off; switch it on under Spells in Quality of Life.",
    } },
  { icon = "Interface\\Icons\\INV_Chest_Plate16", title = N"Gear Planner and gear sets", tab = "armory", button = N"Open the Armory",
    lines = {
      N"|cff7fd4ffEnchants|r - symbols show who can make one: you, your other characters or your guild. The names are in the tooltip.",
      N"|cff7fd4ffCrafted|r - in the source filter crafted gear only shows while \"Crafted\" is ticked.",
      N"|cff7fd4ffBag addons|r - your gear sets show up as groups in Baganator and as tabs in Bagnon.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Map_01", title = N"Dungeon runs and biomes",
    lines = {
      N"|cff7fd4ffCompleted|r - the dungeon tracker and the History count a run as finished when all real boss fights are won.",
      N"|cff7fd4ffBiome|r - a new element of the info bar shows the biomes of the place you are in. Right-click the bar to add it.",
    } },
 } },
 { ver = "6.23.0", entries = {
  { icon = "Interface\\Icons\\INV_Chest_Plate16", title = N"Gear sets that switch by themselves", tab = "armory", gearsets = true, button = N"Open Gear Sets",
    lines = {
      N"|cff7fd4ffAuto switch|r - under \"Equip\" in the Gear Sets you pick a set for your primary and secondary talents, for dungeons, raids and battlegrounds.",
      N"|cff7fd4ffAsk or automatic|r - a question comes first, or the set goes on right away. Leave the place and your old set comes back. Never in combat.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Note_01", title = N"Leftover quest items light up in your bags", tab = "qol", qol = "quests", button = N"Open Quality of Life",
    lines = {
      N"|cff7fd4ffShow in bags|r - lights up the quest items you no longer need, in the game's bags, Baganator, Bagnon and EllesmereUI. You delete them yourself.",
      N"|cff7fd4ffInfo bar|r - the element \"Leftover quest items\" shows how many there are. Right-click the bar to add it.",
    } },
  { icon = UI.ASSET_ROOT .. "icon_heart", title = N"Community and support", tab = "community", button = N"Open the page",
    lines = {
      N"|cff7fd4ffThe heart|r - the button at the top of the window opens a page that thanks the supporters of OneForAll by name, with the Ko-fi and Discord links.",
    } },
 } },
 { ver = "6.22.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Gem_01", title = N"The Tier 0.5 quests and what they cost", tab = "armory", button = N"Open the Armory",
    lines = {
      N"|cff7fd4ffDungeon Sets > T0.5 quests|r - the whole chain of your class in four stages: the pieces to hand in, the new ones and every quest with its place.",
      N"|cff7fd4ffCosts|r - gold and materials you still need, with auction prices from Auctionator or TSM, the total and a shopping list.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Note_02", title = N"Quest preparation checked for every dungeon", tab = "dungeons", button = N"Open Dungeons",
    lines = {
      N"|cff7fd4ffComplete chains|r - missing steps added for every race and class; quests that only open after a run are named at the foot of the list.",
      N"|cff7fd4ffOptional bosses|r - the Mallet of Zul'Farrak, the Tome of Dalaran and the Power Crystals of Shaper's Terrace are listed step by step.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Candle_03", title = N"Info bar: the reagents your spells need",
    lines = {
      N"|cff7fd4ffClass reagent|r - shows the reagent of the spells you know, the tooltip lists all of them. Right-click the bar to pick several.",
    } },
  { icon = "Interface\\Icons\\Trade_Engineering", title = N"Skill-Up Helper: Working Overtime", tab = "professions", button = N"Open Professions",
    lines = {
      N"|cff7fd4ffLegacy perk|r - your rank in Working Overtime counts now, so the plan asks for fewer crafts and materials.",
    } },
 } },
 { ver = "6.21.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Bag_10", title = N"All bosses: the whole loot of a dungeon", tab = "dungeons", button = N"Open Dungeons",
    lines = {
      N"|cff7fd4ffAll bosses|r - the new row above the first boss lists the loot of the whole dungeon, with its boss, the change in % and the drop chance.",
      N"|cff7fd4ffBest first|r - your wishlist comes first, then the biggest upgrades. \"Only upgrades\" hides the rest.",
    } },
  { icon = "Interface\\Icons\\INV_Scroll_03", title = N"Vendors with recipes you lack", tab = "qol", qol = "map", button = N"Open Quality of Life",
    lines = {
      N"|cff7fd4ffWorld map|r - a scroll icon shows where a vendor sells a recipe your professions do not know yet.",
      N"|cff7fd4ffNearby|r - a chat line when you come close to one with something you can learn now. Both are off: World Map and Popups & Alerts in Quality of Life.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Gear_01", title = N"New helpers in Quality of Life", tab = "qol", button = N"Open Quality of Life",
    lines = {
      N"|cff7fd4ffQuest icons|r - Shift + right-click a yellow ! on the world map to hide it.",
      N"|cff7fd4ffWishlist|r - an item leaves your wishlist as soon as you have it. This is on; switch it off with \"Clean up the wishlist\".",
      N"|cff7fd4ffMore|r - a warning when you fight with your fishing pole; for hunters, what a beast can teach in its tooltip and a Growl reminder. These are off.",
    } },
 } },
 { ver = "6.20.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Book_09", title = N"Recipes of your other characters", tab = "professions", button = N"Open Professions",
    lines = {
      N"|cff7fd4ffAll recipes|r - a mark shows what your other characters on this server and faction can craft; the details name them with level and skill.",
      N"|cff7fd4ffMy alts|r - the filter next to the search shows only their recipes. A character shows up once he has opened his profession window with OneForAll.",
    } },
  { icon = "Interface\\Icons\\INV_Chest_Plate16", title = N"Gear Score and spec of players",
    lines = {
      N"|cff7fd4ffTooltip|r - point at another player: a moment later his Gear Score, average item level and talent spec appear.",
      N"|cff7fd4ffSwitches|r - both lines have their own in Quality of Life > Tooltips; they are on.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", title = N"Flight times and the auction house tab",
    lines = {
      N"|cff7fd4ffFlight times|r - a route now shows the real time of your last flight; times that were too short are corrected.",
      N"|cff7fd4ffOFA tab|r - it is back in the auction house for everyone. Version 6.19 hid it when the game saw a controller.",
    } },
 } },
 { ver = "6.19.0", entries = {
  { icon = "Interface\\Icons\\INV_Chest_Plate16", title = N"Gear Score", tab = "armory", button = N"Open the Armory",
    lines = {
      N"|cff7fd4ffGS and ilvl|r - your Gear Score and average item level at the bottom right of the character window, the Gear Planner and the Gear Sets.",
      N"|cff7fd4ffCharacters|r - every character of yours shows its GS in Armory > Characters.",
      N"|cff7fd4ffSwitch|r - \"Gear Score\" in Quality of Life > Tools > Gear Value; it is on.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Map_01", title = N"Hunter Pets: Current Zone", tab = "pets", button = N"Open Hunter Pets", buttonClass = "HUNTER",
    lines = {
      N"|cff7fd4ffCurrent Zone|r - a new page: the beasts of the zone you are in that teach an ability rank you have not learned yet, with a map button.",
      N"|cff7fd4ffTwo switches|r - only beasts you can tame at your level, and also abilities whose alert is off.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Coin_02", title = N"Recipes: cost and profit", tab = "professions", button = N"Open Professions",
    lines = {
      N"|cff7fd4ffTo craft|r - the details of a recipe show what its materials cost.",
      N"|cff7fd4ffProfit|r - and what one craft brings: the sale at the auction house minus that cost. Both need the prices of Auctionator or TSM.",
    } },
 } },
 { ver = "6.18.0", entries = {
  { icon = "Interface\\Icons\\Spell_Shadow_SummonInfernal", title = N"New raid loot and a hidden boss", tab = "dungeons", button = N"Open Dungeons",
    lines = {
      N"|cff7fd4ffLoot|r - the new boss loot of Hyjal Summit and The Barrow Deeps is in the boss lists.",
      N"|cff7fd4ffUmbrinoth|r - the hidden ninth boss of The Barrow Deeps, with his loot.",
      N"|cff7fd4ffBiS lists|r - updated for every spec; the T1 lists hold the new raid items.",
    } },
  { icon = "Interface\\Icons\\Trade_Alchemy", title = N"Skill-Up Helper",
    lines = {
      N"|cff7fd4ffStations|r - a recipe that needs a campsite station (Fermenter, Spinning Wheel ...) is planned only when you can put one down; the helper buys the station at the auction house when it can.",
      N"|cff7fd4ffAuctionator|r - \"Send to Auctionator\" also sends the patterns the guide buys at the auction house.",
      N"|cff7fd4ffSteady amounts|r - the numbers no longer grow while you skill, and the shopping lines tick when you hold what they say.",
    } },
  { icon = "Interface\\Icons\\INV_BannerPVP_02", title = N"PvP prices and the loot window",
    lines = {
      N"|cff7fd4ffPvP prices|r - open a PvP vendor once: the Armory then shows the honor and marks of each PvP piece in its tooltip.",
      N"|cff7fd4ffLoot window|r - with \"Resize Blizzard windows\" it can be resized again (Ctrl + right mouse button drag).",
    } },
 } },
 { ver = "6.17.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Map_01", title = N"Your position on the dungeon map is back", tab = "dungeons", button = N"Open Dungeons",
    lines = {
      N"|cff7fd4ffBack|r - inside a dungeon an arrow on its map shows again where you stand and where you look, also with a steep camera.",
      N"|cff7fd4ffHow long?|r - Blizzard blocked the old way on 5 December; the new one reads the game's navigation marker. We will see how long it lasts.",
      N"|cff7fd4ffA bit jerky|r - the arrow does not follow smoothly yet, but it is better than nothing. Stand still and turn the camera once around for the most exact place.",
    } },
 } },
 { ver = "6.16.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black", title = N"Raids: maps and boss abilities", tab = "dungeons", button = N"Open Dungeons",
    lines = {
      N"|cff7fd4ffMaps|r - Hyjal Summit and The Barrow Deeps have a map with the bosses' positions; click a boss for its loot.",
      N"|cff7fd4ffAbilities|r - the boss page of a raid switches between Loot and Abilities: what the boss does in the fight.",
    } },
  { icon = "Interface\\Icons\\Trade_Tailoring", title = N"Recipe materials after the hotfix",
    lines = {
      N"|cff7fd4ffFewer materials|r - 189 recipes use the lowered amounts of WoW Forever's hotfix; Profit, Skill-Up Helper and Crafting List count with them.",
      N"|cff7fd4ffGear Planner|r - no more suggestions from raids that are not in WoW Forever (Molten Core, Zul'Gurub, Ahn'Qiraj).",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Gear_01", title = N"Windows and tooltips like the game's",
    lines = {
      N"|cff7fd4ffIn front|r - the window you clicked last is in front, and OneForAll follows the mouse from the first pixel when you drag it.",
      N"|cff7fd4ffTooltips|r - tooltips of list rows hang at the mouse and move with it, and the auction house tab looks like the game's own pages.",
    } },
 } },
 { ver = "6.15.0", entries = {
  { icon = "Interface\\Icons\\INV_Misc_Note_01", title = N"First and surname",
    lines = {
      N"|cff7fd4ffEverywhere|r - your characters show with first and surname in every list of OneForAll, also without a guild.",
    } },
  { icon = "Interface\\Icons\\INV_Misc_Bag_08", title = N"Gear Sets: where your items are", tab = "armory", gearsets = true, button = N"Open Gear Sets",
    lines = {
      N"|cff7fd4ffWhere it is|r - a small field beside each slot shows whether the item is worn, in your bags or in your bank (red rim).",
    } },
 } },
}

local frame

-- the screenshot of an entry, in its own window over the popup (a click anywhere on it closes it)
local shotFrame
local function showShot(shot)
  if not shotFrame then
    local f = CreateFrame("Button", "OneForAllNewsShot", UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG"); f:SetFrameLevel(50); f:SetPoint("CENTER", 0, 160)
    UI.FramedPanel(f)
    for _, t in ipairs(UI.OrnateFrame(f, f, 18, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
    f.pic = f:CreateTexture(nil, "ARTWORK"); f.pic:SetPoint("TOPLEFT", 16, -32)
    local close = UI.CloseButton(f, function() f:Hide() end); close:SetPoint("TOPRIGHT", -6, -6); close:SetFrameLevel(f:GetFrameLevel() + 5)
    f:SetScript("OnClick", function(self) self:Hide() end)
    -- movable like the popup (user 09.11.); a drag does not count as the closing click
    f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllNewsShot") end -- Esc closes it
    shotFrame = f
  end
  local f = shotFrame
  FLT.SetTex(f.pic, UI.ASSET_ROOT .. shot[1]); f.pic:SetTexCoord(0, shot[4], 0, shot[5]); f.pic:SetSize(shot[2], shot[3])
  f:SetSize(shot[2] + 32, shot[3] + 48)
  f:Show()
end

local function addonVersion()
  local v
  if C_AddOns and C_AddOns.GetAddOnMetadata then v = C_AddOns.GetAddOnMetadata("OneForAll", "Version")
  elseif GetAddOnMetadata then v = GetAddOnMetadata("OneForAll", "Version") end
  return v or NEWS_ID
end

-- one version's cards, on their own frame over the popup (so the drop-down can swap them); returns the frame and the popup's height
local function build(pop, entries)
  local f = CreateFrame("Frame", nil, pop); f:SetAllPoints(); f:Hide()
  local class = UnitClass and select(2, UnitClass("player"))
  local y = -82
  for _, entry in ipairs(entries) do
    do
      -- 6.2.6 (user 12.11.: "groesser und auffaelliger"): every entry on its own card with a gold edge
      -- the card's textures belong to f (BORDER layer), cf is only their anchor: textures of a child frame are drawn
      -- over all of f's icons and texts (6.2.6 release check, user screenshot 12.11. 23:39)
      local cf = CreateFrame("Frame", nil, f); cf:SetPoint("TOPLEFT", 10, y + 10); cf:SetPoint("TOPRIGHT", -10, y + 10)
      UI.Card(f, cf, 6, {0.80, 0.60, 0.22, 0.85}, {0.10, 0.085, 0.055, 0.92}, "BORDER", 2)
      local ic = f:CreateTexture(nil, "ARTWORK"); ic:SetSize(46, 46); ic:SetPoint("TOPLEFT", 22, y)
      FLT.SetTex(ic, entry.icon); ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      if ic.AddMaskTexture and f.CreateMaskTexture then
        local m = f:CreateMaskTexture(); FLT.SetTex(m, UI.ASSET_ROOT .. "talent_icon_mask2", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE"); m:SetAllPoints(ic); ic:AddMaskTexture(m)
      end
      local icf = f:CreateTexture(nil, "OVERLAY"); FLT.SetTex(icf, UI.ASSET_ROOT .. "talent_frame"); icf:SetPoint("TOPLEFT", ic, -3, 3); icf:SetPoint("BOTTOMRIGHT", ic, 3, -3); icf:SetVertexColor(FLT.SkinC(0.98, 0.76, 0.30, 1))
      local h = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); h:SetPoint("TOPLEFT", 82, y - 2)
      h:SetText(L[entry.title] .. (entry.note and ("  |cff9d9d9d" .. L[entry.note] .. "|r") or "")); h:SetTextColor(FLT.TextC(1, 0.82, 0.20))
      -- the button only for characters that have that tab (Hunter Pets: hunters)
      if entry.tab and (not entry.buttonClass or entry.buttonClass == class) then
        local b = UI.GoldButton(f, L[entry.button], 180, 30, nil, 14); b:SetPoint("TOPRIGHT", -22, y)
        b:SetScript("OnClick", function()
          pop:Hide(); if shotFrame then shotFrame:Hide() end
          if FLT.OpenPanel then FLT:OpenPanel(entry.tab) end
          if entry.qol and UI.QoLSelect then UI.QoLSelect(entry.qol) end
          if entry.sub and FLT.ShowProfessionSub then FLT.ShowProfessionSub(entry.sub) end
          if entry.attune and FLT.ShowAttunements then FLT.ShowAttunements() end
          if entry.gearsets and UI.ArmoryGearSets then UI.ArmoryGearSets() end
        end)
        if entry.hint then -- a small note under the button (user 12.11. 23:43)
          local hn = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); hn:SetPoint("TOP", b, "BOTTOM", 0, -5)
          hn:SetWidth(210); hn:SetJustifyH("CENTER"); hn:SetText(L[entry.hint])
        end
      end
      if entry.shot then -- "Show me" (user 09.11.): the screenshot in its own window
        local b = UI.GoldButton(f, L["Show me"], 180, 30, nil, 14); b:SetPoint("TOPRIGHT", -22, y - 36)
        b:SetScript("OnClick", function() showShot(entry.shot) end)
      end
      local ly = y - 28
      for _, line in ipairs(entry.lines) do
        local dot = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); dot:SetPoint("TOPLEFT", 84, ly); dot:SetText(FLT.SkinHex("d9a63a") .. "•|r")
        local t = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlight"); t:SetPoint("TOPLEFT", 98, ly)
        -- the lines stay left of the buttons column (user 22.10.); full width only for entries without a button
        t:SetWidth(entry.tab and 360 or 550); t:SetJustifyH("LEFT"); t:SetText(L[line]); t:SetTextColor(FLT.TextC(0.90, 0.88, 0.82))
        ly = ly - math.max(18, (t:GetStringHeight() or 14) + 6)
      end
      if entry.images then
        local x, hmax = 98, 0
        for _, im in ipairs(entry.images) do
          local pic = f:CreateTexture(nil, "ARTWORK"); pic:SetSize(im[2], im[3]); pic:SetPoint("TOPLEFT", x, ly - 4)
          FLT.SetTex(pic, UI.ASSET_ROOT .. im[1]); pic:SetTexCoord(0, im[4], 0, im[5])
          local pf = CreateFrame("Frame", nil, f); pf:SetAllPoints(pic)
          UI.OrnateFrame(pf, pf, 10, 2, "OVERLAY", 1)
          x = x + im[2] + 10; hmax = math.max(hmax, im[3])
        end
        ly = ly - hmax - 12
      end
      ly = math.min(ly, y - 74) -- the card holds the icon and the buttons too
      cf:SetHeight(y + 10 - ly + 4)
      y = ly - 24
    end
  end
  return f, -y + 44
end

local function create()
  local f = CreateFrame("Frame", "OneForAllWhatsNew", UIParent)
  f:SetSize(680, 200); f:SetPoint("CENTER", 0, 60); f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllWhatsNew") end -- Esc closes it

  UI.FramedPanel(f)
  for _, t in ipairs(UI.OrnateFrame(f, f, 18, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
  local band = makeTexture(f, "BORDER", 0.075, 0.062, 0.040, 0.90); band:SetPoint("TOPLEFT", 3, -3); band:SetPoint("TOPRIGHT", -3, -3); band:SetHeight(58)
  local dv = f:CreateTexture(nil, "ARTWORK"); FLT.SetTex(dv, UI.ASSET_ROOT .. "divider_ornate"); dv:SetHeight(14); dv:SetPoint("TOPLEFT", 6, -54); dv:SetPoint("TOPRIGHT", -6, -54)

  local logo = f:CreateTexture(nil, "OVERLAY"); logo:SetSize(42, 42); logo:SetPoint("TOPLEFT", 12, -8)
  FLT.SetTex(logo, "Interface\\AddOns\\OneForAll\\Assets\\minimap_icon")
  local title = UI.SmallCaps(f, L["OneForAll - Noteworthy changes"], 23, 18, {1, 0.82, 0.20}, "GameFontNormalLarge"); title:SetPoint("TOPLEFT", 64, -9)
  local ver = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); ver:SetPoint("TOPLEFT", 64, -36)
  ver:SetText(L["Version"] .. " " .. addonVersion())

  local close = UI.CloseButton(f); close:SetPoint("TOPRIGHT", -12, -12)

  -- the versions with news (drop-down, the newest in green); a version's cards are built when it is first shown
  local pages, shown = {}, nil
  local pick = UI.GoldButton(f, "", 130, 24, nil, 12); pick:SetPoint("TOPRIGHT", -52, -15)
  local function show(i)
    local block = NEWS[i] or NEWS[1]
    if not pages[i] then local page, h = build(f, block.entries); pages[i] = { page, h } end
    for _, pg in pairs(pages) do pg[1]:Hide() end
    pages[i][1]:Show(); f:SetHeight(pages[i][2]); shown = i
    pick:SetLabel((i == 1 and "|cff40d060" or "") .. block.ver .. (i == 1 and "|r" or "") .. "  |cff9d9d9dv|r")
    if shotFrame then shotFrame:Hide() end
  end
  f.ShowVersion = show
  pick:SetScript("OnClick", function(btn)
    local opts = {}
    for i, block in ipairs(NEWS) do opts[i] = { key = i, label = i == 1 and ("|cff40d060" .. block.ver .. "|r") or block.ver } end
    UI.OpenDropDown(btn, opts, shown, show)
  end)
  f:HookScript("OnHide", function() if UI.CloseDropDown then UI.CloseDropDown() end end)

  local foot = FLT.NewFS(f, nil, "OVERLAY", "GameFontDisableSmall"); foot:SetPoint("BOTTOMLEFT", 16, 16)
  foot:SetText(L["Type /ofa news to show this again."])
  local ok = UI.GoldButton(f, L["Got it"], 130, 30, nil, 14); ok:SetPoint("BOTTOMRIGHT", -16, 14)
  ok:SetScript("OnClick", function() f:Hide() end)
  f:HookScript("OnHide", function() if shotFrame then shotFrame:Hide() end end)

  show(1)
  f:Hide()
  return f
end

function FLT.ShowNews()
  if not frame then frame = create() end
  frame.ShowVersion(1); frame:Show() -- (always the newest first)
  if type(OneForAllDB) == "table" then OneForAllDB.newsSeen = NEWS_ID end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if not NEWS_AUTO then return end -- 6.0.0: no news popup, a clean start; only the welcome setup (user 27.10.)
  if type(OneForAllDB) ~= "table" then return end
  -- switched off by the player (Settings > Window > "Show after updates", 6.12.0-beta1): remember this version as seen, so
  -- switching it on again later does not bring up old news
  if OneForAllDB.newsPopup == false then OneForAllDB.newsSeen = NEWS_ID; return end
  if FLT.WelcomeDue and FLT.WelcomeDue() then return end -- the welcome setup first; the news come with the next login
  local seen = OneForAllDB.newsSeen
  if type(seen) == "string" and (seen == NEWS_ID or seen:sub(1, #NEWS_ID + 1) == NEWS_ID .. ".") then return end
  if C_Timer and C_Timer.After then C_Timer.After(6, FLT.ShowNews) else FLT.ShowNews() end
end)
