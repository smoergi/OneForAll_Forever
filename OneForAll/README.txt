OneForAll
=========

Standalone WoW Forever companion addon: dungeons (bosses, loot, quests),
armory (item sets, reputation rewards), Library Books tracker, Merchant's Favor recipes, camping buffs, hunter pets
and an in-addon talent planner. No other addons are required.

Commands
--------
/oneforall or /ofa       Open/close the addon
/oneforall debug         Show unverified Library Book quest flags
/oneforall bank          Explain bank scanning
/oneforall profdata      Show embedded profession-data status
/oneforall portraits     Show which source each boss portrait came from
/oneforall ranks         List the lower spell ranks found and where they are (bar slot, stance / form bar, Click Casting)
/oneforall craft         Open/close the Crafting List
/oneforall setup         Open the welcome setup again
/oneforall dmap         Open the dungeon map like M does in a dungeon (for testing)
/oneforall where         Print the current map and coordinates (to report wrong map pins)
/oneforall reset         Reset manual Library Book marks
/oneforall tabs reset    Show the default tabs again for this character
/oneforall share test    Preview the quest share popup without a group
/oneforall share         Open the quest share popup (inside a dungeon, in a group)
/oneforall channel      State of the recipe channel with other OneForAll users
/oneforall bug          Show the link for bug reports and ideas
/oneforall rolltest     Show the loot roll window with an example item
/oneforall questtest    Open the quest log at a quest with a gear reward
/oneforall cheapest     Show the cheapest item in your bags
/oneforall buttons      List the minimap buttons the button collector holds
/oneforall trainer      Show what the last class trainer visit read
/oneforall gv           How the Gear Value of the item under the mouse comes about (or /ofa gv [item link])
/oneforall gs           What the Gear Score label in the character window does (for bug reports)
/oneforall errors       Show errors OneForAll caught (for bug reports); "errors clear" empties the list
/oneforall mem          Show how much memory OneForAll uses right now
/oneforall cpu          Which parts of OneForAll use the CPU (with /console scriptProfile 1); "cpu reset" starts again
/oneforall thanks       Show the last buffs seen by "Thanks for buffs"
/oneforall talentdump    Save all talent IDs to the SavedVariables (for the addon author)
/oneforall scale [n]     Set the window size (60-140 or 0.6-1.4); without a value: reset to 100 %

License
-------
Copyright (C) 2026 Smoergi

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. It is distributed WITHOUT ANY WARRANTY; see LICENSE.txt for details.

Third-party data attribution is in THIRD_PARTY_LICENSES.txt.
Dungeon data sources are listed in DUNGEON_DATA_SOURCES.txt.


Code layout
-----------
Data files       Data.lua, ExtraData.lua, ProfessionData.lua, DungeonData.lua
Dungeons         Data/Dungeons/<Name>.lua - one file per dungeon (quests, bosses, loot);
                 Data/DungeonQuestChains.lua - prerequisite chains (optional = true marks
                 lead-ins that do not block); DungeonData.lua - entrance, territory,
                 level sorting. New dungeon: add a file, list it in OneForAll.toc,
                 add its META entry in DungeonData.lua and its art in UI/Dungeons.lua.
Logic            Core.lua (events, bags/bank, slash commands), ProfessionRuntime.lua,
                 Map.lua (world-map pin), Proximity.lua (nearby book alerts), Minimap.lua
UI/Widgets.lua   Shared buttons/textures/banners + panel registry
UI/MainFrame.lua Main window and tab bar
UI/<Tab>.lua     One file per tab: General, Dungeons (+ DungeonHelpers, DungeonPortraits),
                 Books, Professions
Talents          TalentData.lua (layouts of all 9 classes), TalentSpellIDs.lua (spell ID ->
                 talent name; regenerate from /ofa talentdump after a talent patch), TalentPlanner.lua (the tab), TalentLayoutFallback.lua
                 (only used if the client talents cannot be matched to TalentData.lua)
New tab: create a file, call FLT.UI.RegisterPanel{key=, label=, order=, tabWidth=, create=}
and add the file to OneForAll.toc before UI\MainFrame.lua.


Changelog (newest first)
========================

6.24.0 - Riding gear, talent presets and better dungeon runs
============================================================
New files: close the game and start it again after the update, a /reload is not enough.

Armory
- Gear Sets > "Riding gear": pick trinkets, gloves and boots that go on while you are mounted; your own gear comes back when you dismount.
  It pauses in dungeons, raids and battlegrounds (a switch), never switches in combat and is off until you pick something. Gear Value, Gear
  Score and your gear sets keep counting the gear under it.
- Your gear sets show up in Baganator (one group per set with the bag view "Category groups") and in Bagnon (each set as a tab).
- Gear Planner, enchants: symbols show who can make an enchant (you, your characters, your guild), the names are in the tooltip.
- Gear Planner, source filter: crafted gear shows only while "Crafted" is ticked.
- Gear Value: "Health per 5 sec." counts with Pawn's and your own weights; the arrows in the bags follow the switch at once.
- No more suggestions of the Signet Rings of the Bronze Dragonflight, they need Ahn'Qiraj.
- New BiS lists from wowtbc.gg.

Talent Trees
- Up to 20 presets per class in a drop-down: create, rename and delete them. Opening another one asks first when changes are not saved.
- Importing a talentsforever.com link keeps its point order (thanks to Tallyho Chaps), our own export carries it too.
- New option "Next talent in the talent window" (Quality of Life > Spells, off by default): the game's talent window (N) marks the talent
  for your next point, with its points now and its target.

Dungeons & Raids
- Tracker and History: a run is finished when all real boss fights are won. Bosses the game has no fight for (Arugal's Voidwalker, the
  arena champions of Blackrock Depths ...) no longer keep it on "Not finished". Runs from before keep their status.
- More bosses are noticed by their fight, e.g. Arcanic Enigma; Hyjal Summit and Barrow Deeps are found in every client language.
- Blackmaw Hold: Impaan the Imprisoner is on the map.
- Loot rolls: the list no longer lies over every other window.

Professions
- Skill-Up Helper: materials you own no longer lead to a dearer route, and "Recalculate" never picks a dearer one.
- Profit: recipes only the other faction can buy are left out.
- Corrected: sources of Superior Defense, Lesser Intellect and Aisarra Nightmeadow's recipes; smelting iron gives points up to 140.

Quality of Life
- Info bar: new element "Biome" with the biomes of the place you are in (right-click the bar to add it).
- Hide chat: undocked chat windows are no longer lost, Enter brings a hidden chat back. No more error when you whisper in a dungeon.
- Quest marks on nameplates sit at the health bar again with the current Platynator.
- World map: "Map" buttons use the game's own way to open the map, a cause of "blocked from an action" messages in combat.

For addon authors
- API.md: read the Crafting List, the spec and stat weights, the upgrade arrows and gear sets, and where a recipe comes from; three new
  events.

Quest data from QuestieDB of 31 December, new supporters on the page "Community and support".

6.23.0 - Gear sets that switch by themselves, leftover quest items, Community and support
================================================
New files: close the game and start it again after the update, a /reload is not enough.

Armory
- Gear Sets > "Auto switch": picks a gear set for your primary and secondary talents, for dungeons, raids and battlegrounds. "Ask" shows
  a question first, "Automatic" puts the set on right away. When you leave the place, the set you wore before comes back. Never in combat.
- Gear Planner: opens with much less lag. A change in your bags no longer reloads the model and the whole list, and another character
  picked at the top stays picked.
- Gear Planner: the lists of Main Hand and Off Hand value a one-hand weapon for that hand only; "All slots" lists it under each hand it
  improves.
- Druids: with Thick Hide or Primal Bite the active spec is Feral (Bear), else Feral (Cat). A spec picked by hand stays.

Quality of Life
- Protect gear set items (Loot & Vendors, on): asks before you sell, disenchant or destroy an item of a gear set; one that another
  addon sells is offered to be bought back.
- Gear sets (Tooltips, on): item tooltips name your gear sets that hold the item ("Set: Shadow, Heal").
- Leftover quest items: now under Quests. It knows every quest item, not only what mobs drop, and "Show in bags" lights them up in the
  game's bags, Baganator, Bagnon and EllesmereUI Bags. Also as an element of the info bar.
- World map menu: "Tint unexplored areas" under Remove Fog; the fog slider there also works with only a tint.

Community and support
- The heart in the title bar opens a page of its own that thanks the supporters by name, with the Ko-fi and Discord links to copy.
- The plugins tab says where to find plugins while none is installed.

Dungeons and quests
- New in the quest lists: Healthy Dragon Scale and Justice and Retribution (Horde paladins, with its chain) in Scholomance, The Prison's
  Bindings (warlocks) in Dire Maul: East, The Gordok Taste Test in Dire Maul: North.
- The lowest level of four quests in Ruins of Lordaeron and Upper Blackrock Spire corrected.
- Dungeon loot that drops with a random bonus (Archaedic Stone, Cragfists ...) says so in its tooltip.
- World map: the removed quests Hearts of the Lost and Accessories of the Lost are gone.

Professions and trainers
- "Where to get": Wool, Silk and Mageweave Cloth show the mobs that drop them (it said "Alterac Granite"); pearls and clam meat show clams
  and mobs; the spots of gems belong to the vein that is named.
- Lockpicking shows your skill (it said "Not learned yet"), also in the overview and in the character list; Waterlogged Footlockers also in
  Lake Everstill.
- Class trainer: higher ranks of talent spells (Arcane Wrath, Pyroblast, Lacerate ...) are listed once you have the talent.
- Warlock grimoires and hunter pet training update at once when you learn something; only the highest rank you can learn is shown.
- Recipe sources corrected: Dragonbreath Chili, Barbaric Bracers, Schematic: Loot-A-Rang.
- Merchant's Favor: recipe names in the client's language.

Fixes
- Bags full helper: items a running quest asks for are no longer suggested; grey items count at their sell price, never at the auction price.
- Flight times also for the druids' own flights from Moonglade to Rut'theran Village and Thunder Bluff.
- Quest marks on nameplates also for quests that ask for trade goods (Seasoned Wolf Kabobs: Lean Wolf Flank).
- Library Books: the info window names Jennea Cannon / Oran Snakewrithe for the books of set 4 and the reward for 35 books; places, objects
  and notes are translated.
- The bug report window always opens in front of other OneForAll windows.

For addon authors
- OneForAll_API.GetReagentSources(itemID), see API.md.

Data
- Quest data and BiS lists updated.

6.22.0 - Tier 0.5 quests with their costs, quest preparation checked
================================================
Armory
- Dungeon Sets > "T0.5 quests": the whole Tier 0.5 chain of every class in four stages - the pieces to hand in and to get, every quest
  with its state and place, the gold and materials you still need with auction prices (Auctionator or TSM), the total and a shopping list.
- The buttons of the dungeon sets name their tier: Dungeon 1 (T0), Dungeon 2 (T0.5).

Quest preparation
- Checked for every dungeon, race and class. Missing chains and steps added: Blackmaw Reclamation, Ramstein, Thrall Needs to Know, The
  Darkreaver Menace (Alliance), A Wee Bit O' Necromancy, Ancient Equine Spirit, Kharan's Tale and more. Lead-ins that are not required
  are marked optional.
- New optional steps for bosses you can summon: the Mallet of Zul'Farrak (Gahz'rilla), the Tome of Dalaran (Lyn the Ignored) and the 15
  Power Crystals of each colour (Shaper's Terrace). Finished steps get a green tick. They are under Key in the dungeon too.
- Quests that only open after a run are named at the foot of the list. Steps you can take together are listed together, quest
  steps inside a dungeon no longer show up.
- Tabetha's Task (Zul'Farrak) is only listed for mages; other classes get Tiara of the Deep from Tabetha directly.

Info bar
- Class reagent: shows the reagent your spells really need. The tooltip lists all reagents of your spells; when they need more than one,
  right-click > "Choose the class reagents" puts several on the bar, for each character.

Professions
- Skill-Up Helper and skill-up chances: the Legacy perk Working Overtime counts now (your rank is read by itself), so the plan asks for
  fewer crafts and materials.
- Sovik in Orgrimmar sells Schematic: Thorium Widget and Thorium Grenade.

Fixes
- The skill a herb or ore vein needs showed in its tooltip only the first time you pointed at it.
- The small dungeon map jumped to another wing in Dire Maul and Scarlet Monastery.
- Gear sets took "of Magic" and "of Healing" of the same item for one item. If a set holds the wrong one, pick it there once more.
- The bags full helper offered items a running quest still needs (Goretusk Liver).
- "Cheap Upgrade Scan complete" came two or three times after one scan.
- The rested XP of your other characters stopped at 150 % with the Legacy perk Well Rested.
- The professions overview ran out of the window with more than four professions.
- "Short green stats" mixed up enchants with two stats.
- Class, profession and "not in WoW Forever yet" of some dungeon quests were ignored, so they showed as available to everyone.
- Skyborne could not see some quests made for certain races.
- Minimum levels of 14 dungeon quests, and quest givers that stand outside the dungeon.

Data
- Stat weights from Geared Forever 1.6.3: Crit, Haste and mana per 5 seconds count more for the healing specs.
- Quest data and BiS lists updated.

6.21.0 - All bosses in one list, recipe vendors on the map
================================================
Dungeons & Raids
- New row "All bosses" above the first boss: the loot of the whole dungeon in one list, with the boss, the change in % and the drop
  chance. Your wishlist comes first, then your best upgrades. "Only upgrades" hides the rest, a click on a boss opens him.

World map
- New option "Vendors with recipes you lack" (off): a scroll icon where a vendor sells a recipe your professions do not know yet.
- New option "Recipe vendor nearby" (off): a chat line when you come close to a vendor with something you can learn now.
- Shift + right-click a yellow ! hides that quest icon. "Hidden quest icons" (map button or Quality of Life) brings them back.
- Two Library Books nobody can find in Forever no longer have a map icon or an alert.

Quality of Life
- New: "Clean up the wishlist" (on) - an item leaves your wishlist as soon as you get it. What you had before stays.
- New (off): "Pet abilities on beasts" for hunters, "Fishing pole in combat", "Growl reminder" for hunters.
- Gear Score and spec of other players: players you met before show at once, new ones sooner. New option "Read players around you"
  (off) learns them before you point at them.

Fixes
- Gear Value showed wrong upgrades when the Gear Planner had once been set to plan for a gear set and the spec was changed or another
  set equipped afterwards. While you plan for a set, the tooltip names it.
- The dungeon tracker no longer causes an error when it is closed in combat.

Data
- BiS lists, ley lines and convergences updated. Warrior talent Iron Will has 3 ranks.

6.20.0 - Recipes of your other characters, Gear Score of players, real flight times
================================================
Professions
- All recipes: your other characters (same server and faction) - a mark of their own in the list, a box "Your characters who know it"
  with level and skill in the details, and the filter "My alts". Recipe drops in Dungeons & Raids and enchants in the Gear Planner show
  it too. Ideas: lufyris, koopa3833, pinkpawnrr, rocd0g, ragectl.
- Characters that share a first name no longer take over or overwrite each other's known recipes. Forgetting a character in the
  character list removes his recipes too.
- Merchant's Favor: Enchant Boots - Speed, Prefect's Waistguard and the three blacksmith hammers were missing in the lists (their price
  is not known yet: "?"). The Skill-Up Helper no longer plans them, or five other Favor recipes, as a purchase for gold.

Tooltips of players
- New: "Gear Score of players" (Quality of Life > Tooltips > Units, on by default) - the Gear Score and average item level of the player
  under your mouse. The game is asked for the gear when you point at a player, so the line comes a moment later; within inspect
  range, out of combat.
- New: "Spec of players" (same place, on by default) - his talent spec, e.g. "Balance (37/0/13)".

Quality of Life
- Bags full helper: new list "Destroy first" (Tools > Bags full helper) - items on it are suggested before anything else, also without a
  sell price, for example Soul Shards. The arrows only go through items that are worth destroying for the loot. Idea: tolkienphile.
- Flight times: a route shows the real time of your last flight. Before, a time that was much too short was never corrected, and routes
  over several flight masters could make all others too short; the learned correction starts anew once. Landing early with the game's own
  "Request Stop" button no longer counts as the time of the whole route.
- The upgrade arrow and the gear-set mark also show in EllesmereUI Bags (bags, reagent bag and bank). Thanks to pethrax.

Library Books
- The reward window shows the fourth tier - 35 books, requires level 50 - with its three rewards; they are in the Gear Planner too.

Fixes
- Auction house: the OFA tab is there for everyone again. Since 6.19.0 it was hidden whenever the game saw a controller.
- Buff reminder: the card goes away when you cast the group version of a watched buff (Prayer of Fortitude, Gift of the Wild, Arcane
  Brilliance, Greater Blessings) where the game hides your buffs from addons, like in raids. Such a buff cast on another player,
  raid group or class no longer counts as your own.
- Buff reminder: the Well Fed card finds the food in your bags right after logging in.
- Bags full helper: pieces of your OneForAll gear sets are never suggested.
- Quest share popup: its X closes it in combat too.
- Class trainer window: spells no trainer teaches are gone - Teleport: Dalaran and the highest ranks from the Ahn'Qiraj books.
- Gear Planner: Ice Barbed Spear, Bloodseeker and Wand of Biting Cold from level 58, not 51. A quest reward never shows before the
  quests that lead to it can be taken.
- Pattern: Raptor Hide Belt and Raptor Hide Harness are world drops, no vendor sells them. Crystal and Imbued Vials no longer at trade
  goods vendors, Rune Thread no longer at Daniel Bartlett.

Data
- Quest data and BiS lists updated.

6.19.1
- Run Tracker: no more error "attempt to compare local 't' (a secret string value)" inside a dungeon (6.19.0 raised it once for
  every boss whose name the game had not shown yet).

6.19.0 - Gear Score, pets of your zone and recipe profit
================================================
Gear Score
- Your Gear Score (GS) and average item level (ilvl) at the bottom right of the character window, the Gear Planner and the Gear
  Sets (there: of the set shown; in the Gear Planner of the character you picked), and the GS of every character in Armory >
  Characters. It is the number known from the Gear Score addons (the formula of TacoTip / GearScoreLite).
  Quality of Life > Tools > Gear Value: "Gear Score" (on by default).
- New: "Item level" in Quality of Life > Tooltips (off by default) - the tooltip of gear gets the line "Item Level 44".

Hunter Pets
- New page "Current Zone": the beasts of the zone you are in that teach an ability rank you have not learned yet, with a map button.
  Two switches: only beasts you can tame at your level, and also abilities whose alert is off. Lower ranks than your highest are
  listed when Quality of Life "Also lower ranks" is on. Thanks to PinkPawnRR for the idea and the first version.

Professions
- The details of a recipe show "To craft" (what its materials cost) and "Profit" (the sale at the auction house minus that cost) -
  only with the prices of Auctionator or TSM. The same numbers as on the Profit page.
- Profession cooldowns: Dedicated Study (the Legacy perk, 23 hours) is tracked like the transmutes - info bar, alert, Characters and
  the list of tracked cooldowns (it can be switched off there).

Fixes
- Run Tracker: the loot window of a boss stays on the screen; targeting a boss works on non-English clients.
- Bags full: tools like the Keen Skinning Knife are no longer offered to throw away.
- Blackmaw Hold: the repeatable quests (Blackmaw Pouches, Feeding Time!) count as done after you turned them in.
- Buff reminder: in battlegrounds casting Mage Armor no longer brings a "Frost Armor" card later (and the other way round).
- Auction house: with a controller in use the OFA tab is left out - it broke the game's controller menus.
- Gear Planner: "Reset" moved to the bottom left corner.
- Quality of Life: a new option inside a tool also marks "Tools" in the list and the tool's tile with the "!".
- /ofa errors (and the bug report) also lists actions of OneForAll the game blocked, with the function's name.

Data
- Quest data, BiS lists, pet ability teachers and Ley Lines updated; stat weights from Geared Forever 1.6.1.

6.18.0 - New raid loot, Umbrinoth and a smarter Skill-Up Helper
================================================
Raids
- The new boss loot of Hyjal Summit and The Barrow Deeps (about 100 items), and Umbrinoth, the hidden ninth boss of The Barrow Deeps
  (optional; he comes when the raid brings Sonya Darkhallow back after her death), with his loot.
- BiS lists updated for every spec; the T1 lists now hold the new raid loot.

Skill-Up Helper
- Campsite stations: a recipe that needs one (Fermenter, Spinning Wheel, Tanning Rack, Sewing Machine, Iron Oven ...) is planned only
  when you can put the station down - you know its camping recipe, or the helper buys the station at the auction house (once, like a
  tool; the step says to put it down at your campfire). Viridian Dye no longer wants a Fermenter you cannot get.
- "Send to Auctionator" (or the TSM search) puts the patterns the guide buys at the auction house at the top of the shopping list.
- The amounts no longer grow while you skill (the buffer of a kept route is the one of the whole route), bolts that earlier steps
  craft are no longer counted as something to have before you start, and the shopping lines tick when you hold what they say.

Armory and windows
- PvP pieces show their price (honor and marks) in the Armory's tooltip once you have opened a PvP vendor that sells them.
- Resize Blizzard windows: the loot window can be resized again (Ctrl + right mouse button drag); its place stays with Edit Mode.
- Minimap button collector: buttons that fade out next to the minimap ("show on mouseover") no longer vanish from the bar.
- Library Books: the popup is back as a choice - Quality of Life > Popups & Alerts > Nearby Library Book alerts > "As a popup" (off
  by default: the chat line as before), with Open Map, Dismiss and Snooze 30 min.

Fixes and more
- Dungeon position rests while you are in combat - no stutter in fights; it goes on after the fight (thanks to cae2 for the
  measurements).
- Quest chains show the quest giver of your side for every step (Tabetha's Task), and Torwa Pathfinder has all its givers.
- Final Passage: the step done in the Scarlet Monastery Library (Test of Lore) is marked as the dungeon quest.
- Shaman trainer list: Reincarnation no longer shows as "available" when you know it.
- Tarnished Undermine Reals are counted again (in WoW Forever they are a currency). Thanks to puppertini for finding it.
- Map Landmarks: the airship docks in Valanaar (Zephras Isle) show on the map and get their timer window, which also says when a
  route's times are only rough.
- Class quests: Eye of Divinity and Rhok'delar are gone (both start with a Molten Core drop).
- Fixed a Lua error of the gear set mark on bag items.
- Skyborne: three ley line / convergence spots that are not there are gone (Stonetalon, Stranglethorn).
- Data: QuestieDB d878530 (more quest names in German, French, Spanish and Portuguese), 6 new recipes and 2 changed ones, client data
  1.60.1.71542.

6.17.0 - Your position on the dungeon map is back
================================================
Dungeon position
- Your position on the dungeon map is back (Quality of Life > World Map, on by default; on the map's cog "Show own position"): inside
  a dungeon an arrow on its map shows where you stand and where you look, and your floor stays bright. Since Blizzard's update of
  5 December the game no longer tells addons distances inside dungeons; OneForAll now works the position out from WHERE the game's
  navigation marker of several flight masters appears on your screen - written new, with our own measurements.
- Works zoomed out and with a steep camera too: markers at the screen's edge count through our own rule of where the game puts them.
  Stand still a moment and turn the camera once around for the most exact place. The arrow walks along while you move (a few yards
  behind, not fully smooth yet), stays bright while you stand and is pulled into the nearest room. When no position comes for a while
  the map says so.
- Little work for the game: it only calculates again after the camera or you moved, with 32 well-chosen flight masters per dungeon.
- /ofa dpos shows what it sees (for bug reports); /ofa dpos log, probe and calib are test tools.

Small dungeon map
- No frame any more, only the map: the title bar (drag it to move the window, with the close button), the map's buttons and the size
  grip show while the mouse is over it, and stay while you move over a boss or a button. Resizing at the corner lets go of the mouse.
- "Background opacity" in its settings (cog) makes only the black area around the map see-through - 50 % by default.
- The position arrow is bigger and glides to each new place.

World map
- The world map button menu has "See-through map while moving" with its opacity slider too.
- See-through map while moving keeps working when you start moving with the map already open.
- With a controller (Gamepad UI) OneForAll's quest icons show their tooltip under the map's crosshair too.

Fixes and more
- Buff reminder: no cards while you are on a flight path; the Soulstone Resurrection card uses the best Soulstone in your bags on you
  (your target stays).
- Quest preparation: fixed a Lua error when a step has several quest givers of your side (e.g. Zul'Farrak). Thanks to Doadin for the
  report and the fix.
- Info bar: the XP tooltip shows the right number of finished quests again.
- Plugin API: api.GetLanguage() tells plugins the language OneForAll shows its texts in.
- Data: QuestieDB (quest icons, rewards, reagent sources, pet spawns, names), BiS lists of wowtbc.gg and the client data of build
  1.60.1.71427 (item set bonuses, two enchants) updated.

6.16.1 - More recipe materials after the hotfix
===============================================
- Alchemy: 25 more recipes follow WoW Forever's lowered materials - the four classic flasks (Supreme Power, Distilled Wisdom, Titans,
  Chromatic Resistance: 20 + 6 instead of 30 + 10), Major and Superior Mana Potion, Greater Arcane Elixir, Elixir of Shadow Power,
  Greater Mageblood, Greater Cleric's, Mighty Rage Potion, Distilled Firewater and more; Elixir of Sages, Elixir of the Owl and Major
  Mender's, Spellblasting and Frenzy Potion use a Crystal Vial instead of an Imbued Vial. Profit, Skill-Up Helper and Crafting List
  count with them.

6.16.0 - Raid maps and boss abilities, recipe materials after the hotfix, windows like the game's
=============================================================================================
Raids
- Dungeons & Raids: Hyjal Summit and The Barrow Deeps have a map (Map button), drawn from the game's own minimap, with the bosses'
  positions (approximate, from public raid logs); click a boss for its loot. Hyjal Summit's map shows the valley with the bosses.
- The boss page of a raid has a Loot | Abilities switch: Abilities lists what the boss does in the fight (icon, name, the game's
  description and tooltip) for Hyjal Summit, The Barrow Deeps and Onyxia's Lair. Ability data: ForeverDungeons by rakfunk_.
- Raids: the head says just "Open" (the date ran out of it).

Professions
- The materials of 189 recipes follow WoW Forever's hotfix of 9 December (fewer bars, bolts, pearls, dyes, shards and elementals -
  Tailoring 101, Leatherworking 35, Blacksmithing 32, Enchanting 17, Engineering 3, Alchemy 1). Profit, Skill-Up Helper and Crafting
  List count with the new amounts.

Gear
- Gear Planner / Armory: no more suggestions from raids that are not in WoW Forever (Molten Core, Zul'Gurub, Ahn'Qiraj ...): their Bind
  on Equip trash drops are gone from the world drop list, and items made with recipes that are not in Forever no longer come back as
  "World drop".
- Armory > Gear Planner > BiS List: the T1 lists (the first raid tier) of wowtbc.gg next to Pre Raid - pick the list in the drop-down
  above the items; the enchants of each list come along. The item tooltips' BiS lines can show T1 too (Quality of Life, "BiS list").
- Gear Value: stat weights from Geared Forever 1.5.
- Fixed a Lua error in item tooltips right after login with gear sets that have a spec ("attempt to get length of upvalue 'pairList'").

Windows and tooltips
- The OneForAll window behaves like the game's own windows: the one you clicked last (character, bags, spellbook ... or OneForAll) is in
  front, and it follows the mouse from the first pixel when you drag it.
- Inside a dungeon or raid the window jumps to its bosses & loot only the first time you open it; after that it opens on the page you
  left (again once after the next loading screen).
- Tooltips of list rows hang above right of the mouse and move with it, like the boss loot: raid boss abilities, Armory and Gear Planner
  lists, Characters, Crafting List, Skill-Up Helper, Profit, gathering guide, Merchant's Favor, recipes, books, run history and quest
  rewards.
- Auction house OFA tab: looks like the game's own Browse page - framed side list and item list, grey filter buttons with an arrow, the
  game's input fields, column tabs with a sort arrow and thin scroll bars, your gold down left; the buy page the same way.

Gamepad UI
- With a controller connected OneForAll no longer hooks the world map's opening and closing - a small watcher of its own notices the
  map instead. Before, opening the quest log or closing the map with the controller could block the controller's own actions (B,
  interact) until /reload. Without a controller nothing changes.
- A click on a book or dungeon entrance on the world map opens OneForAll over the open map instead of closing it.
- Zone transitions, boats, zeppelins and the tram on the world map switch the map through the game's own map code.
- Class colours: OneForAll no longer writes its notes onto the game's health bars (this could block the controller too).

Other fixes
- Quest icons: profession quests (The Art of the Armorsmith, The Origins of Smithing, The Way of the Weaponsmith, Wild Leather Vest) no
  longer show on the map for characters without that profession.
- Dungeon quests: "Chain starts at" stands above the quest's own giver, so the place where a chain begins comes first.
- World map: the game's map pin is not set in combat (OneForAll's own marker then) - setting it could be blocked by the game.

Data
- Quest data (QuestieDB) and the BiS lists updated.

6.15.0 - First and surname, where your gear set items are
=========================================================
- Names: your characters are named with first and surname (for example "Smoergi Temp") in every list of OneForAll - gold and
  profession cooldowns on the info bar (and their "is ready" message), Armory > Characters, the head and the character picker of
  the Gear Planner, the Gear Sets head, the Crafting List, the dungeon tracker's loot tooltip and the OFA tab in the auction
  house - also without a guild: each character learns its surname from the game when you log in with it once.
- Armory > Gear Sets: a small field beside each slot shows where the set's item is - worn, in your bags or in your bank. The bank
  has a red rim (take it out before you put the set on), an item that is nowhere a red cross.
- Gear Sets: an item of a set that you wear takes its enchant and random suffix ("of the Gorilla") from the worn one, so both are
  valued the same.
- Armory sets: items you wear count as owned again.
- Loot rolls: your own roll no longer shows up twice (once with your first name, once with first and surname).
- Dungeon tracker: in Blackrock Spire a room of the other wing (the bridge to Drakkisath) no longer ends the run and starts a new one.
- Raids: more loot for Hyjal Summit and the Barrow Deeps.
- Quest icons: Divine Grace no longer shows at priest trainers for races that cannot take it.
- Trainer window, rogue poisons: the Alliance chain starts with Mathias and the Defias and Klaven's Tower.
- Quest data updated.

6.14.0 - Raids, gear sets quick add, quest preparation route
============================================================
New
- Raids: Barrow Deeps, Hyjal Summit and Onyxia's Lair with the loot of every boss and its trash, the bosses' NPC IDs and types,
  and a portrait for every boss right away (Time-Lost Battalion, a group fight, shows an hourglass). Tier tokens (Corrupted ...
  of the Warden / Sentinel / Harbinger) have a button that opens Armory > Raid Sets > Forever T1 for their classes.
- Gear Sets: Shift + right-click a piece of gear in your bags (also Baganator / Bagnon) - a question adds it to the gear set
  you wear and equips it; other sets it is an upgrade for are offered with ticks. Bind on Equip items say that they bind.
  Switch: Quality of Life > Gear Value "Shift + right-click adds to the gear set" (on by default); a quick tip on the Gear Sets page.
- Quest preparation: the route follows the distance from you, a chain step you work on sits where its objective is done (mobs,
  objects, places - new data from QuestieDB) and shows its progress like the quest log, 13 more breadcrumb quests (only for the
  races and classes that can take them, the nearest giver of your faction), and the list ends at the dungeon's door.
- /ofa ranks lists the lower spell ranks "Check low spell ranks" finds and where each one is (bar slot, stance / form bar,
  Click Casting).
Changed
- Dungeon tracker quest list: quests you still have to do come first; quests ready to turn in are short and at the bottom.
- Boss loot: the item tooltip hangs at the mouse, the rows are smaller, a boss's recipes stand only in its Recipes section (its own
  first, the section opens by itself); dungeon lists scroll a smaller step per wheel turn.
- Gear Sets keep the hands right: shields, held-in-off-hand items and off-hand weapons only in the off hand, main-hand and
  two-hand weapons only in the main hand (also no two-hander together with a shield); sets that had it wrong are put right.
- Library Books: a nearby book writes one chat line instead of the popup.
- World map: OneForAll's turn-in "?" lies under the game's own quest marks.
- Armory: no "Source not known yet" note on the WoW Forever sets any more.
- Data: QuestieDB of 10.12.2026, talents of 08.12.2026.
Fixed
- Blackmaw Hold, "Get to the Roots of It" (Horde): its lead-in is the Horde's Beneath Nordrassil from Jediga in Azshara.
- Minimap button collector: add-on buttons whose names start with "Minimap" are collected too.
- Library Books: a counter text too long for the side list (German) puts the count on its own line.
- Hunter pets: the bats' Sonic Blast (ranks 1-5) with the beasts that teach it.
- Razorfen Kraul dungeon map: Roogug at his place in WoW Forever.

6.13.0 - Search over the whole addon, dungeon tiles, tracker portraits, the game's map pin
=========================================================================================
New
- Search: a magnifier in the window's head opens a search field that slides open with the cursor in it. It finds the tabs
  and the pages of their side lists (Gear Planner, Gear Sets, History, Attunements, Camping Buffs, Merchant's Favor ...),
  dungeons and raids, bosses and their loot, dungeon quests and keys, Library Books, the recipes of all professions and the
  materials they use, Hunter Pets (families, abilities, tameable beasts, rare tames), every talent, the Skill-Up Helper and
  Profit, the profession trainers, the trainer window with your class quests, flight masters, zeppelins, ships, airships
  and the Deeprun Tram, the Quality of Life options, the sections of the Settings tab and every piece of gear of the game -
  the five best hits, best first. A click (or Enter) jumps there; trainers and transports show on the map. A last line
  searches the Quality of Life settings for the text. Escape or a second click on the magnifier closes it.
- Dungeons & Raids: a button right of the search box switches the list to tiles and back (also for the raids): three tiles in
  a row inside the level bands, each with the dungeon's picture dimmed behind its name, level, zone, quests, key and the
  Prepare / Map buttons. The key is a key symbol with a tick or cross and a tooltip naming it.
- Dungeon tracker: a second layout "Portraits only", the default now (also once after the update): every boss as a square
  portrait, six in a row ("Bosses per row" 4 - 6). Gold edge = the next boss, blue = a rare, silver = optional, grey with a
  green check = killed; upgrade, wishlist, quest and Real marks sit in the corners. Clicks and the tooltip work as in the
  list. A button next to the "+" in the tracker's head switches between list and portraits (also Quality of Life > Dungeon
  tracker > Layout); the settings grey out what does not belong to the layout in use.
- Map buttons set the game's own map pin and track it (with the game's sound): it can be shared with a Shift-click, removed
  with a Ctrl-click and shows on the minimap. It replaces a pin you set yourself; where the game allows no pin (inside
  dungeons) OneForAll's marker is used. An icon of ours right on the pin turns faint and lets clicks through.
- Buff reminder: a watched buff that an item in your bags gives (its "Use:" text names the buff - "Well Fed" and any buff food,
  elixirs, scrolls) can be clicked: the card uses that item (the highest one you can use, then the one you carry most of; not
  in combat). New column "Spec" in Watched buffs: tick one or more specs and the buff only reminds you while one of them is
  chosen in the Gear Planner.
Changed
- Dungeon tracker modules: the quest list and the loot rolls have an X in their head that switches them off (the "+" brings
  them back). The quest list names the dungeon in its head, its Share is a small symbol (grey outside a group), it starts
  switched off (also once after the update) and hangs on the tracker's right side again for everybody, once. The folded loot
  rolls are lower. The loot window of a boss is only as wide as its items and lists no recipes.
- Dire Maul: North: the Gordok Tribute shows a chest, its blue items stand above the green ones.
- Data: QuestieDB of 09.12.2026, the BiS lists of 09.12.2026, stat weights from Geared Forever 1.4, client data of build
  1.60.1.71346 (trainer spells, item sets, profession fees ...).
Fixed
- Quality of Life > Dungeon tracker > Settings no longer leaves an empty tracker window on screen inside a dungeon when the
  tracker is switched off or closed.

6.12.0 - Quest preparation, quests in the dungeon tracker, tracker modules, dungeon data reworked
=================================================================================================
New
- Quest preparation: a list of steps to fetch every quest of a dungeon before you enter it - where to accept each quest, the
  chain steps before it and optional lead-ins. Open it with the Prepare symbol in the dungeon list (new column "Prepare") or
  in a dungeon's Quests tab. It shows what you can do now, place by place: your zone first with the nearest step on top, then
  the other zones of your continent, then the other continent. Every step has a Map button and a Target button (targets the
  quest giver and gives it the yellow star, not in combat); a click on a step opens its quest in OneForAll. Chain steps you
  are working on stand under "In your quest log (chain)" with a button that opens them in the quest log; steps you take
  inside the dungeon stand last under the dungeon's name. A step that leads to several quests is listed once. Quests can be
  taken off the list (x) and the list rebuilt. The top line shows how many of the quests are in your log; the window closes
  when you enter a dungeon.
- Dungeon tracker: a quest list with the quests of the dungeon you are in - your objectives, what is ready to turn in, what
  you did not take, what is done - in the order of the bosses, with "Share" for your group. Quests you can still pick up
  inside the dungeon carry the dungeon mark. A click opens the quest in OneForAll.
- Dungeon tracker modules: the quest list and the loot rolls can be dragged off the tracker, dropped anywhere, or docked to
  the left, right, top or bottom of the tracker or of each other (a gold line shows where it snaps). Both have a height grip
  at their bottom (right-click: automatic height). The new "+" in the tracker's head shows / hides them. When the loot rolls
  fold by themselves their head stays (module on); a click on the head folds / unfolds it.
- Zul'Farrak has a key entry "Mallet of Zul'Farrak" (Attunements and the dungeon's key button).
- Settings > Window: "Show after updates" next to the Noteworthy changes button (on by default). Off: the window no longer
  opens by itself after an update; the button and /ofa news still show it.
- /ofa tracker roll and a "Test roll" button on the test tracker: a made-up loot roll to try the loot rolls module.
Changed
- Dungeons: boss lists, loot (with recipes, quest items and trash loot) and the dungeon quests of all dungeons were reworked;
  quests that lacked a giver, a turn-in place or an objective have them now. Sunken Temple: the six trolls are single bosses
  with their points on the dungeon map.
- Dungeon list: the Territory column is gone. Dungeon tracker: the map and quest buttons in its head, the fold handles on its
  side and bottom line and the setting "Hide loot-roll button" are gone.
- Professions: about 320 recipes that had no source have one now (dungeon bosses, vendors, mobs, quest rewards, world objects,
  trainers); reputation recipes name the reputation they need.
- Skill-Up Helper: a step no longer runs across the skill where the next rank has to be trained - it ends 5 points past the
  rank's learn level, then the trainer step follows. The Discolored Healing Potions are only planned with "Patterns from
  vendors" on, and the plan names the quests their teacher wants first (with the items they need).
- "Move Blizzard windows" no longer moves the loot window (the game's Edit Mode places it).
- Data: QuestieDB of 8 December 2026, the BiS lists of wowtbc.gg and the pet ability teachers of Petopia of 8 December 2026.
Fixed
- Dungeon tracker: marking a boss or rare works again with TrinketMenu installed.
- Chat font size: switching it off puts the chat windows' old size back.
- Blackrock Depths: the two KILL ON SIGHT quests start at the posters in Kargath; "Operation: Death to Angerforge" lists both
  as steps.
- Library: a book put into the bank while the bank is open counts at once. The book popup's check no longer runs when it is
  switched off.
- Skill-Up guide: redrawn at most once a second while you craft. Cheap Upgrade Scan: an older scan's timer can no longer stop
  a newer scan.
- Scroll bars of the tracker's quest list and the quest preparation only show when there is something to scroll.
- Buff reminder: a new character starts with an empty list (it took over an old account-wide list, e.g. another class's
  buffs). The "Watched buffs" window opens in front of OneForAll's window at the first click.

6.11.0 - Gear Sets, Gear Planner search over all gear, BiS enchants, Tarnished Undermine Reals
==============================================================================================
New
- Armory > Gear Sets: your own gear sets. Each set has a name, an icon and one spec; point at a slot of the character to pick
  one of your items for it (a slot left empty stays empty). "Equip" puts the set on (it repeats by itself until rings and
  trinkets are on), "Fill with equipped" takes what you wear, "Save" pulses while there are unsaved changes. A red rim marks
  a slot you own a better item for. The game's equipment manager is not used.
- Gear sets in tooltips and bags: the spec you play is compared with what you wear (green arrow), every other spec with its
  gear set (blue arrow, the line names the set). An item that is an upgrade for both shows both arrows. A yellow shield at
  the bottom left marks bag items that belong to a set (also in Baganator). An empty slot always counts as an upgrade.
- Switch sets on the info bar (new element "Gear Sets", the list names each set's spec) or with the new chat command
  "/ofa set <name>" for macros ("/ofa set" alone lists your sets). Equipping a set also picks its spec for the Gear Value
  (Quality of Life > Tools > Gear Value, on by default).
- Gear Planner: the search finds every piece of gear in the game, not only items OneForAll has a source for; it looks in the
  selected slot first. Items without a source are marked "no source in OneForAll".
- Gear Planner > BiS List: under each slot's items the enchant wowtbc.gg names for it (enchants, arcanums, armor kits,
  scopes) with its effect, where it comes from, the button to its recipe and a wishlist star.
- Gear Planner: a new head with your character's face (click it to plan for another character), name, level and spec; a row
  with your attributes under the character; the list buttons are tabs now. The "Compare with a gear set" entry of the spec
  menu compares with one of your sets. Thanks to ScaryLarryGames for the patch.
- Quality of Life > Tooltips > BiS lists: "Only my class" and "Only my spec" (both off).
- Tarnished Undermine Reals: Armory > Reputation lists what Pix Xizzix in Booty Bay sells for them (his gear also shows in
  the Gear Planner with "42 / 75 Reals"); the dungeon tracker and Dungeons & Raids > Bosses show which boss still gives a
  Real today; new info bar element with your Reals.
- Noteworthy changes: a drop-down at the top right of the window lists the versions that had news (the newest in green, up
  to ten), to read older news again.
- A winter banner at the top of the window from 1 December to 6 January (Settings > Banner > "Seasonal banner", on by default).
- Title bar: the Discord button is a heart now and opens "Community and support" with the Ko-fi and the Discord link.
Changed
- Stratholme is two dungeons now, "Stratholme: Living" and "Stratholme: Undead", each with its own map, bosses, quests and
  tracker runs.
- Dungeons & Raids > Quests: the eye also hides quests that need a profession you do not have or another class. The
  Blacksmithing quests of Stratholme and Lower Blackrock Spire and Quel'Serrar (warriors and paladins) carry that requirement.
- Professions: the views of a profession and of Merchant's Favor are tabs.
- Quality of Life: the Gear Value options are a tool under Tools now.
- Data: QuestieDB of 7 December 2026, the BiS lists of wowtbc.gg of 7 December 2026.
Fixed
- Buff reminder: Frost Armor, Ice Armor and Mage Armor count as one buff.
- Grey items are valued at their sell price (bag full helper, loot feed).
- The druid flight masters of Moonglade are no longer shown as "not learned".
- Herbalism is recognised in the Spanish, French and Portuguese clients.
- Dungeons & Raids > Bosses: "Rare" / "Optional" stays on a boss's line after a click.
- Info bar > Profession cooldowns: a Salt Shaker in the bank no longer shows "Ready" while it is on cooldown.
- Gear Planner: a caught error after a search is gone.

6.10.0 - Plugins and API for other addons, Data Broker on the info bar, buff reminder, Skill-Up guide
=====================================================================================================
New
- New tab "3rd party plugins" (the jigsaw symbol at the end of the tab bar): other addons can add their own pages to
  OneForAll there; every page is a small card in the list on the left. It can be hidden under Settings > Shown tabs.
- API for addon authors (OneForAll_API, described in API.md in the addon folder): add a page to the plugins tab - your own,
  or a settings page OneForAll draws from rows you describe (switch, slider, drop-down, colour, button) -, put an element on
  the info bar (with its own right-click menu), read OneForAll's BiS lists, recipe database and options (copies, read only;
  nothing personal), hear when the wishlist or the shown tab changes, and open OneForAll's tabs or a dungeon's page.
- Info bar: the elements other addons offer through LibDataBroker (the ones Titan Panel, Bazooka or ChocolateBar show) can
  be put on the bar. The right-click menu has a new list "Other addons"; a chosen one shows its icon, text and its own
  tooltip, and every click on it goes to that addon. Nothing changes unless you tick one.
- Buff reminder: buffs that replace each other count as one - Arcane Intellect / Arcane Brilliance, Power Word: Fortitude /
  Prayer of Fortitude, Divine Spirit / Prayer of Spirit, Shadow Protection / its Prayer, Mark / Gift of the Wild, the
  Blessings and Greater Blessings, Demon Skin / Demon Armor, Frost Armor / Ice Armor. With one of them on you the other is
  not reported as run out; if you watch both, one card is shown (the group buff while you are in a group).
- Buff reminder: "Watched buffs" opens a small list. For every buff you choose where it reminds you - World, Dungeon, Raid,
  PvP (all on unless you change it) - and remove it with the X.
- Skill-Up guide: while you craft several items in a row, the current step shows the crafts and the time left
  ("100%  35 left - 4:39"), and "Craft all" stops as soon as the step's skill is reached.
- Profession cooldowns (alert, info bar, Characters): the leatherworkers' Salt Shaker (about 3 days) is tracked like a
  transmute while the character has the item.
- Dungeons & Raids > Quests: quests that start inside the dungeon carry the dungeon entrance icon.
- Skill-Up Helper for Mining: "What you can gather" also shows the Rich Thorium Vein (skill 275).
Changed
- Settings moved: the gear is now a button at the top right of the window, left of Discord. A second click goes back to
  the tab you came from.
- "Your position on the dungeon map" is taken out of OneForAll: since Blizzard's game update of 5 December 2026 addons can
  no longer find your position inside dungeons. The arrow, the bright floor you are on (also City of Dalaran's floors) and
  "Show own position" in the dungeon map's cog menu are gone; the switch in Quality of Life is greyed out with a note. The
  dungeon map itself, its bosses, the path and the smaller dungeon map work as before.
Fixed
- Skill-Up guide: in WoW Forever a higher trainer sends you away until your skill is high enough for the rank he teaches
  (Journeyman trainers from 50, Expert from 125, Artisan from 200). The guide no longer plans a recipe before one of its
  trainers teaches you and only names trainers who open their window at that skill; a recipe whose learn level WoW Forever
  lowered (Hillman's Shoulders, now 105) is named with the lower trainers who teach it. "Recalculate" plans a kept route anew.
- "Time left while crafting": the text over the cast bar ("22 left - 0:36") did not appear in the WoW Forever client.
- Profit: an error when you hovered a recipe that needs a specialization (Stormshroud Gloves ...); its tooltip names the
  specialization now.
- Noteworthy changes: plugins and API, other addons on the info bar, the buff reminder, the dungeon position (shown once).
- "New" marks: the ones of 6.9.0 are gone.

6.9.0 - Boat and zeppelin times, flight masters learned, cooldown choice, many fixes
====================================================================================
New
- Boat and zeppelin times: stand at a ship dock, zeppelin tower or airship dock and a small window shows when the
  vessel arrives and leaves, counting down (Popups > "Boat and zeppelin timer", on). The world map tooltip of docks, towers
  and the Deeprun Tram shows the same times, and a click on a dock switches the map to where it goes. The times are worked
  out from the server clock and each vessel's fixed loop (estimates; loop data: Azeroth Tripview by Cloverdev, GPL-3.0).
- Map Landmarks: flight masters your character has not learned yet are red on the world map and say so in their tooltip
  (learned whenever you open a flight map). "Flight masters on the continent map" (on) shows them zoomed out too, and
  "Flight master reminder" (on) tells you once per zone when you enter a zone whose flight master you lack - not while
  riding a flight path.
- Profession cooldowns: choose which ones are tracked (click the info bar element or "Choose..." at Popups > "Profession
  cooldown alert") - untracked ones are left out of the alert, the info bar and Characters. "Profession cooldown alert"
  (on): a chat line and a message on screen when a cooldown of one of your characters is ready.
- Recipes of a specialization (Elemental / Dragonscale / Tribal Leatherworking, Gnomish / Goblin Engineering, Armorsmith /
  Weaponsmith and the weapon masters) carry its name in the recipe list and in Profit - gold when you have it, red when not.
- Tooltips > "Skill needed on herbs and ore" (on): the tooltip of a herb or ore vein in the world shows the skill it
  needs and yours. (Not on the minimap - the game does not let addons read that tooltip.)
- Tooltips > "Disenchant materials" (off): which dust, essences and shards an item can give, with chance and amount.
- Popups > "Time left while crafting" (on): "12 left - 0:36" above the cast bar while crafting several.
- Info bar: new element "XP per hour" with the time to the next level.
- Loot feed > "Size": a slider from 60 % to 200 %.
- Quests > "Only while holding Shift" (off): quests are accepted and turned in on their own only while Shift is held.
- World Map > "See-through map while moving" (off) with a slider.
- Cheap Upgrades: the price line also shows what a vendor gives back and the net cost.
- Gear Planner (and the auction house OFA tab's filter): new source "Reputation rewards".
- Dire Maul North: the Gordok Tribute is back as an optional entry with its loot.
- Gear Value: stat weights from Geared Forever 1.3.1 (was 1.2). Hunters: "Improves your chance to hit with ranged
  weapons" now counts as hit (English, German, French and Spanish clients).

Fixed
- Crafting List: the "-", "+" and remove buttons of a planned recipe are back (missing since 6.8.0).
- An error at the start of a fight ("attempt to compare local 'start' (a secret number value)", info bar cooldowns).
- Professions: no more stutter with every craft while the profession window is open.
- Gamepad UI: "Hide chat" makes the chat invisible instead of hiding it - hiding it blocked the pad's buttons until /reload.
- With SexyMap the OneForAll minimap button stays where you dragged it after a reload.
- Clicking a zone transition on the world map in combat no longer causes a "protected function" error.
- Auction house: the OFA tab could become thousands of pixels wide next to TSM.
- Characters: characters sharing a first name could show another one's surname.
- Warlock grimoires: demons with higher spell ranks were not recognised.
- Gear Planner: polearms are no longer suggested below level 20. Class colors: an enemy player's target frame on a
  battleground no longer keeps the color of the target before. Shift now shows the item comparison in OneForAll tooltips
  with "Disable automatic compare tooltip" on.

Data
- QuestieDB, BiS lists (wowtbc.gg), recipes (reagents of four recipes) and talent data brought up to date.

6.8.1 - Tools tiles, Minimap entry, auction house tab and minimap bar improvements, cooldown fixes
=================================================================================================
New
- Quality of Life > Tools at the bottom of the list: Info bar, Restock at merchants, Bags full helper, Loot feed, Dungeon tracker,
  Check low spell ranks and Buff reminder as tiles - each with its icon, a line about it and its switch in the corner (the mouse
  shows the full name). Click a tile for that tool's options alone; the arrow at the top left goes back. The search still finds
  every option. The Dungeon tracker has a "Settings" button for its settings window, also when it is not on screen.
- Quality of Life: "Minimap" has its own entry in the list, under World Map (logo, button bar, square minimap).
- Minimap button bar: Shift + Alt + drag sorts the buttons (the order is kept). Dropped outside the bar, a button goes back to the
  minimap and stays there; Quality of Life > Minimap > "Kept on the minimap" puts it back into the bar.
- Auction house > OFA tab: the slot list takes several slots at once ("All slots" clears them).
- Auction house > OFA tab: an X on a character (mouse on it) takes him off the list - until he logs in again or for good. The grey
  line "Deleted characters (n)" under the list brings one back. The Gear Planner's character choice follows the same list.
- Characters: a small Zzz on a character who logged out resting (inn or city); the profession cooldown mark lists all cooldowns of
  that character in its tooltip.
- Profession cooldowns: the shared transmute cooldown shows the transmute's name ("Transmute: Arcanite") - the last one crafted, or
  the only one of them the character knows.

Fixed
- Profession cooldowns (info bar, Profit page) and the hearthstone: a cooldown that began before the computer was started showed
  about 49 days too much (e.g. "Transmute 51d 3h" instead of 1 day 10 hours).
- Auction house > OFA tab: the list no longer flickers during a scan - it stays empty and comes back when the scan is done.
- Characters: a character who logged out in an inn right after walking in showed "out in the world".
- Thanks for buffs: an own text (/emote ...) caused "ADDON_ACTION_BLOCKED ... SendChatMessage" - the game lets addons write in the
  chat only on a key press. /thank is sent instead; other emotes (/hello, /bow ...) work as before.

6.8.0 - Attunements, warlock grimoires, cooldowns on the Profit page
====================================================================
New
- Dungeons & Raids > Attunements: every key and attunement (Onyxia's Drakefire Amulet, Dalaran Sewer Key, Skeleton Key, Scarlet
  Key, Shadowforge Key, Crescent Key ...) in the side list with your progress, and its steps as a flow chart - done green, in your
  quest log blue, your next step gold, numbered, boss steps with the boss's portrait, the dungeon's picture behind the name. The
  card on the right shows the picked step: where it starts, where to turn it in, the objective, with Map buttons. Guild members
  with OneForAll share their progress: a number on the step where they stand, and who already has the key.
  A dungeon's Key page has a "Go to Attunements" button that opens that key's chart.
- Trainer window: warlocks get a "Grimoires" view - every demon grimoire by level with ability, rank, demon, price and who sells
  it for your faction, and the demon trainers with a Map button. What your demons know is read when you summon them.
- Professions > Profit: recipes on cooldown for this character (transmutes, Mooncloth ...) show the time left. Iron to Gold and
  Mithril to Truesilver have their own one-hour cooldown; only Arcanite, the elemental transmutes and Refined Scale of Onyxia
  share one (also in the Profession cooldowns of the info bar).
- Quality of Life: "Tooltip at the mouse" has two new switches, "Not in combat" and "Don't fade"; "Quest marks on nameplates"
  has "Only my own objectives" (in a group, leave out what party members still need). All off.

Improved and fixed
- Restock at merchants is much faster (1500 arrows in about two seconds), buys exactly the amount still missing and no longer
  stops after the first part of a bundle.
- Skill-Up Helper: below skill 200 it no longer sends you to the trainers who teach Artisan; recipes that need a Sewing Machine
  or an Iron Oven and patterns sold for Carved Centaur Totems are no longer planned; Stringy Wolf Meat and a few other items are
  no longer listed as vendor items; materials of characters on the other rule set's world no longer count.
- Crafting List: for recipes that make several items (ammunition) the amount and + / - count crafts.
- Dungeon quests: four quests showed too high a required level; a lead-in quest whose follow-up is already in your log shows as
  no longer available.
- Characters: the gold of the character you play is the amount in your bags right now; gold is saved also with the info bar off.
- Minimap button collector: no more "stack overflow" error with thousands of map pins; LibDBIcon buttons are found even when they
  no longer sit on the minimap.
- The Data Broker launcher (Titan Panel, Bazooka, ChocolateBar ...) is there whenever such a bar is installed, not only with
  Leatrix Plus.
- Window opacity is applied again each time the window opens.
- Data: QuestieDB of 03.12.2026 (quest icons, quest items, rewards, reagent sources, pet spawns, names), the newest BiS lists and
  hunter pet teachers; Inlaid Mithril Cylinder learnable at Blacksmithing 200; the book "Magma or Lava?" in Blackrock Mountain;
  the flight master Bluebell in Mount Hyjal.

6.7.1 - OFA tab without Auctionator / TSM
=========================================
- The OFA tab did not show in the auction house for players without Auctionator or TradeSkillMaster ("Cannot anchor to
  itself").
- That tab now keeps the same gap as the game's tabs (it ran into "Auctions").

6.7.0 - Characters overview, plan for your other characters, OFA tab in the auction house, BiS in tooltips
==========================================================================================================
- Armory > Characters (new): every character of your account, grouped by realm with the realm's gold. Each card shows level,
  an XP bar (purple experience, blue rested XP; rested XP of characters not logged in is estimated), gold, when you last played
  and a mark when a profession cooldown is ready. A click shows the details: gold, experience, where, professions with their
  cooldowns, the equipped gear, reputation by group, bags and bank (as of the last bank visit). A character is recorded when you
  log in with it; "Forget" takes one off the list.
- Gear Planner: plan for your other characters - portraits of your characters on this server and faction under the character.
  A click plans for that one: his gear, class, level, spec and weights, professions, Suggested, Cheap Upgrades, BiS List and the
  Gear Value. Wishlists are kept per character. While you plan for another character, bags, the loot roll window and the
  tracker show no upgrade arrows.
- Auction house: a new "OFA" tab (in the same row as Auctionator's and TSM's tabs): your characters on the left, Cheap
  Upgrades, Suggested items and the wishlist, slot, level range, the Gear Planner's filter, highest price and a refresh arrow;
  "Buy" (or a double-click) shows the item's listings inside the tab - click one, accept, bought. The Cheap Upgrade Scan button
  moved into this tab (with running dots while it waits for the server). Nothing of it runs once the auction house is closed.
- Quality of Life: the option "Cheap Upgrade Scan button" is now "OFA tab in the auction house". New option "BiS lists"
  (Tooltips, on): an item's tooltip shows for which classes and specs it is BiS in the pre-raid lists (BiS, 2nd ... 5th BiS in
  item quality colours, your class first, a class with all its specs in one line); the list is picked next to it.
- BiS List: a slot button ("All slots" / "Hands" ...) shows one slot at a time; a click on a slot of the character picks it too.
- Armory sets: Dungeon Set 2 (Tier 0.5) in its WoW Forever versions, one set per spec, with Forever's pieces, set bonuses and the
  quest of each piece. Krol'dok Battlegear and Defias Enforcer's Garb (Alcaz Prison) complete with names, set bonuses and
  sources; Violet Sorcerer's Vestments obtainable (its three trash drops are in the City of Dalaran loot too). PvP sets and the
  Rank 14 weapons are obtainable in WoW Forever (the Gear Planner does not suggest them).
- Fixed: Gear Planner lists could stay on "Loading..." when another list was being worked out at the same time; drop-down
  buttons in the options widen for long choices.
- Data: Petopia - Tainted Hyjal Bear teaches Swipe rank 4.

6.6.0 - Dungeon map: quest givers, rares, City of Dalaran floors, paths (beta); Skill-Up Helper fixes
====================================================================================================
Dungeon map
- Quest givers inside a dungeon ("!" a quest to take, "?" one to hand in, grey when done) and quest objects (Spectral Chalice,
  Franclorn's monument ...) with their quests in the tooltip, and rare mobs that are not on the boss list. Only quests you can do
  (your side, class, race) count.
- City of Dalaran: the map switches between its floors with your height - Towers, Streets and the Underbelly (sewers) - and shows
  only the rooms of your floor (floors from Forever Simple World Map by Tarolg). The entrance is on the map now.
- Razorfen Kraul: only the bramble area on black like the other maps - no more tilted brown ground around it.
- Blackfathom Deeps: Lorgus Jett's pin moved to where he really is (west of Baron Aquanis).
- Paths (beta, off by default): the usual way through the dungeon - a gold line for the main way past the bosses, thinner lines
  for side ways. Classic dungeons exact; the new WoW Forever dungeons approximate (not yet Blackmaw Hold, Maraudon, Stratholme,
  Dire Maul North). Switch: the map's cog menu "Show path (beta)" or Quality of Life > Dungeons. Paths from Forever Dungeon Routes
  by Checkov23 (MIT).
Dungeons
- Dungeon quests: "Not in WoW Forever yet" for Attunement to the Core, A Binding Contract (Blackrock Depths) and Blackhand's
  Command (Upper Blackrock Spire); The Spectral Chalice needs Mining 230, The Demon Forge Blacksmithing 270 - shown as unavailable
  with the reason and not counted. Rocknot's Ale (repeatable) is no longer listed.
- Blackmaw Hold: the rare Mopes with his two drops; Sabella No-Eyes is a rare. Sunken Temple: the Avatar of Hakkar is optional.
  Scholomance: The Darkreaver Menace for Alliance shamans. Five boss drops added; three new Forever quests got their minimum level.
- Run tracker: bosses skipped because one further on was killed first now fill the visible rows, so the set number of bosses shows.
- Loot rolls list: after the result the item's rolls stay unfolded for 10 seconds before they fold.
Skill-Up Helper
- Blacksmithing, Leatherworking and Tailoring use the WoW Forever learn levels again - about 200 recipes were planned 25 points too
  late (the Classic trainer levels had been put on top since 6.4.1), e.g. Bolt of Runecloth at 205 instead of 250.
- No more recipes that are already grey (Bolt of Runecloth, Solid Weightstone, Cured Heavy Hide ...): the recipe colours always stay
  as the game has them.
- Leather (Light, Medium, Heavy, Thick, Rugged) is bought, no longer made from the leather below it (also in the Crafting List) -
  a cheap scrap price had turned Thick Leather into tens of thousands of Ruined Leather Scraps on the shopping list.
Other
- Loot roll windows: Need / Greed / Pass react again (since 6.5.0 the whole roll window had become a handle for moving it). With
  "Move Blizzard windows" the roll windows are moved by their item picture.
- Bagnon: the green upgrade arrow (yellow for a lighter armor type) shows on its bag items too.
- Info bar: the Professions tab's tooltip lists your professions in green with skill and current cap (e.g. Herbalism 158 / 225).
- Trainer window: Lightwell is no longer listed for priests (removed in WoW Forever).
- Library Books: "Ataeric: On Arcane Curiosities" is no longer marked as unavailable.
- Data: QuestieDB, talents and client data of 30.11.

6.5.0 - Pawn and your own weights, Restock at merchants
======================================================
New options are off until you switch them on (Quality of Life), except "Value by auction price".
Gear Value and Pawn
- Own weights: as many profiles as you like, each with a name ("Profiles" in the editor: switch, "+ New profile", delete - also
  the last one; with none the spec list offers "Add custom weights..."). Your old custom weights are profile 1.
- Import from Pawn / Export to Pawn: a Pawn scale ( Pawn: v1: "Name": Agility=2.5, ... ) becomes a profile with its name, and back.
- With Pawn installed: its scales are read live and listed as "Pawn: <name>" in the spec menus (Gear Planner, info bar) and in
  "Show other specs"; a change in Pawn counts at once. The "Pawn" switch at the bottom right of the Gear Planner lets your specs
  take Pawn's scale of the same name ("Hunter: Beast Mastery" for Beast Mastery). Without Pawn the switch is not shown.
- Tooltip line like Pawn: "<spec or profile in class colour>: <green arrow> +35%" (red and -12% for a downgrade); "(overall ...)"
  stays when switched on; the set bonus line is indented and names its reason.
- Quality of Life > Tooltips > "Show other specs": more specs or profiles as extra lines under your active spec's line.
Quality of Life
- Restock at merchants (Loot & Vendors > Merchants): a list per character with the amount to keep (Ankhs, arrows, food ...); at
  every merchant that sells it for gold OneForAll buys exactly what is missing, after selling your junk. Shift skips it.
- Full bags helper: "Value by auction price" (on) - an item that sells well at the auction house is no longer suggested first.
- Leftover quest items (Loot & Vendors > Full bags): "Scan bags" lists quest items of finished quests; the X deletes them (asked
  first), their tooltip says "Quest done - you can delete this".
- World Map > Exploration: "Tint unexplored areas" gives the unexplored parts a colour cast (Blue like Leatrix Maps), also without
  Remove Fog.
- Minimap button collector: "Bar closes after" 5, 10 or 15 seconds without the mouse on it.
- The game's loot roll windows (Need / Greed) can be moved and keep their place ("Move Blizzard windows").
- A Click Casting button in the spellbook's title bar opens the game's Click Casting window next to the spellbook.
- Info bar: Profession cooldowns - Transmutes, Mooncloth, Salt Shaker ... of all your characters.
More
- Talent planner: the point order (the order you click the talents) as a row of icons under the trees, saved with the preset.
- Dungeons & Raids: rare and optional bosses get a silver ring and "Rare" / "Optional" next to their level.
- Skill-Up Helper: right-click a step or its small X to leave that recipe out; "Left out: N" brings them back. Learn levels that
  were only estimates follow the trainers' own requirement (about 200 recipes were 25 points too low).
- Crafting List: materials vendors have only a few of (Bruiseweed, Briarthorn ...) go to the auction house shopping list.
- Many more quest, NPC and item names translated (German, French, Spanish, Portuguese): about 2500 names per language were missed.
Fixes
- Item counts in the bags were always 0 on this client: fixes the buff reminder's "none in bags", the Gear Value's two-of-a-kind
  check and the Favor calculator's own materials. Merchant prices are read again for the Skill-Up Helper; the Crafting List /
  Skill-Up Helper "Buy" buttons buy whole packs.
- Check low spell ranks: no more false popup at login; "Update all" counts right.
- Dungeon tracker: a boss seen alive again after an unnoticed reset starts a new run; boss loot keeps its quality colour.
- Your position in dungeons: works in the Hall of Thanes.
- Error "QoL.lua: invalid capture index" on German and other clients with the loot feed.
- Disenchant value no longer flickers; Skyborne Ley Lines keep their own switch per race; Gear Planner suggestions only from your
  faction; Dungeon Sets 1 and 2 belong to one class each; librams, idols and totems in the planner's ranged slot.
- Razorfen Kraul dungeon map without the blurred outdoor ground; Garion Wendell's map spot; Tabetha's Task is a Horde mage quest.
- Data: QuestieDB, BiS lists and hunter pet teachers of 29.11.

6.4.0 - Your position in dungeons, TradeSkillMaster prices
==========================================================
Dungeon map
- Your position inside dungeons: press M in a dungeon and a small dungeon map opens with an arrow that shows where you are and
  where you look (on by default). The floor you are on stays bright, the floors above and below are dimmed (room heights from
  Forever Simple World Map by Tarolg, with his agreement). (Taken out again in 6.10.0 after Blizzard's game update of
  5 December 2026.)
- New Quality of Life option "Smaller dungeon map" (World Map > Dungeons, on by default): M in a dungeon opens only the map
  in its own small window - drag it by its title, size it at the corner (both kept); it stays open while you play until you close
  it or leave the dungeon. A boss click opens its loot in OneForAll.
- A cog left of "World map" on the dungeon map opens "Show own position" and "Smaller dungeon map" (the same settings as in
  Quality of Life). Boss pictures, the entrance and your arrow shrink with a small map.
Auction prices
- Prices now also come from TradeSkillMaster (with its desktop app): everything that used Auctionator's prices works with TSM
  alone too - Skill-Up Helper, Profit, Crafting List, Disenchant value, the dungeon tracker's loot value, Cheap Upgrades and the
  Favor calculator. TSM's price is the cheapest buyout of its last snapshot (its market value when there is none).
- New Quality of Life option "Auction prices from" (Loot & Vendors): Auto (default) = the fresher price - Auctionator's when you
  scanned with it within the last hour, else TSM's; or TSM / Auctionator first. Open windows follow a switch at once.
- Shopping lists: with TSM the button is "Copy for TSM" and shows the list as one search with the amounts
  ("Name/exact/x20;...") to paste into TSM's Browse tab.
Gear Value
- With a two-hander worn, a one-hand weapon (or shield / held item) is compared together with the best item for the other hand
  from your bags or bank (as seen at your last bank visit) against the two-hander; the tooltip names the partner. The bag arrows
  and the dungeon tracker use the same comparison.
- The grey note after OFA's Upgrade / Downgrade sits on its own line, so the tooltip does not get so wide.
Fixes
- Loot rolls and the run history: player names are in their class colour again (WoW Forever names carry a surname).
- Minimap button bar: buttons that fade themselves out no longer stay blank in the bar. Thanks to fleonard.
- Noteworthy changes: your position in dungeons and TradeSkillMaster prices (shown once).
- Data: QuestieDB updated (quest pins, rewards, reagent sources), BiS lists from wowtbc.gg updated.
- "New" marks: the ones of 6.3.0 are gone (from now on they stay for one release).

6.3.0 - Gathering professions, Trainers, Merchant's Favor calculator
====================================================================
From now on every release is a new minor version (6.3.0, 6.4.0 ...), hotfixes count up the last number (6.3.1).
Professions
- Herbalism, Mining, Skinning and Fishing are in the list on the left (Lockpicking too, for rogues), each with a Skill-Up
  Helper: what you can gather from which skill (coloured for your skill), where to level each skill range with zone buttons
  that open the world map, the beasts for Skinning, the lockboxes for Lockpicking, the bars to smelt along for Mining, and for
  Fishing how many fish to keep and what to cook to level Cooking at the same time, with map buttons to the NPCs.
- New "Trainers" button on every profession: the four ranks (skill, level, cost, or the book / quest and where to get it) and
  all trainers of your faction, grouped by the highest rank they teach - WoW Forever's own trainers included. Junior trainers
  only teach up to 75; trainers OneForAll does not know yet are remembered once you talk to them.
- Merchant's Favor: "Overview" and the new "Calculator" - enter how much Favor you want and it finds the cheapest way from your
  auction house scan: which Waylaid Crates to buy, which bundle to fill each with, and a shopping list with amounts and prices.
  "All crates compared" lists every crate with its cost per Favor. Crates and materials in your bags and bank are used first;
  the one-time quest "Shipping Label" is counted, the Legacy "Performance Bonus" can be switched on, and "Auctionator shopping
  list" sends the list to Auctionator. The "Cheap Upgrade Scan" at the auction house also keeps the crates and their materials;
  without it the Calculator uses Auctionator's prices.
- The Merchant's Favor recipe list of each profession has a search, a slot filter and "Hide known"; recipes are grouped by slot
  (enchants by what they enchant, gear by slot with its armor type) or by kind (Elixirs, Potions, Gadgets ...).
- Crafting List: switches "Without bank" and "Without other characters".
- Profit: Mooncloth (and other recipes with days between crafts) counts at its auction house price as a material.
- 22 recipe learn levels corrected to WoW Forever's values; new Leatherworking recipe Centaur Hoofwarmers. Skill-Up Helper:
  Caryssia Moonhunter no longer shows as the Expert Leatherworking trainer.
Armory
- Reputation: the battleground factions of your side (Arathi Basin, Alterac Valley, Warsong Gulch) with their rewards and
  quartermasters; their gear also shows up as a source in the Gear Planner. PvP Sets has a "Reputation" button for them.
Dungeons
- Dungeon tracker: the star of a boss with an item on your wishlist is gold and changes at once; in the boss's loot (right-click
  its row) wishlist items carry a gold star and right-click on gear adds it to the wishlist or removes it.
- New quests: Abandoned Hope (Blackrock Depths), Bad News for Folkar and Thrall Needs to Know (Alcaz Prison), the second
  Remember That I Love You (Ruins of Lordaeron); Blackmaw Reclamation offers all four rings; Verek's Loyal Wraps added.
Quality of Life
- Flight times: a new window while flying - destination, time left, the next stop on longer routes and a "Request stop" button
  that lands at the next flight master.
- /rl reloads the interface (like /reload), unless another addon uses /rl already.
- Info bar: the gold tooltip lists only the characters of the realm you are on, with surnames; no gap after Experience.
- Check low spell ranks: no false popup any more for spells that already have their highest rank.
Hunter Pets
- More beasts that teach ability ranks (Savage Rend 4 and 5, Bite 8, Web 4, Sonic Blast 3-5, Swipe 3-4 and more).
Talents
- Balance hotfix of 25.11. (Improved Starfire 2 ranks, Starlight Wrath, Moon and Stars, Dreamstate); 15 new or renamed talents
  are recognized on non-English game clients.
Fixes
- Fewer Lua errors with texts the game protects ("secret" values): every place that reads names, tooltip lines, chat lines or
  enemy IDs checks them first (Profiler, short green stats, tooltips, loot rolls, quest share, guild games and more).
- Russian client: no boxes instead of dots.
- Quest data updated from QuestieDB; BiS lists updated from wowtbc.gg.

6.2.17 - New dungeon tracker, loot rolls and dungeon quests
===========================================================
Dungeon tracker
- A compact list: one row per boss with its portrait (rare and optional bosses round, at the end); the next boss has a gold
  bar, killed bosses fold into "3 / 8 defeated" (unfolded in the order they died, with their kill times), the rest into
  "N more" - click to unfold. A rare moves up as soon as you see it alive; a skipped boss waits in "N more" and the boss after
  your last kill is next. A green triangle = an upgrade in its loot, "!" = a quest in your log needs it.
- Left-click a boss: target it and pick a raid mark in a dropdown under its row (a rare only gets a skull; works in combat);
  right-click: its loot (upgrades framed green with the green arrow); Shift-click: open it in OneForAll. Both close after
  5 seconds unless the mouse is on them. A killed boss's tooltip shows what it dropped in this run and who got it.
- The run's clock starts with the first kill (best and average times too). Time, Mob XP and Gold sit in the foot, the gold
  with coin icons; "Add loot value to gold" (vendor or Auctionator prices) adds what you looted.
- Loot rolls: a handle on the tracker's bottom edge opens the list of everything the group rolled on in this run - item,
  winner with roll and choice, every player's roll on a click, names in class colours. Kept with the run (History shows it).
  It can open by itself for a new roll, hide itself after a few seconds, leave out green items, and its handle can be hidden.
- Settings in their own window (cog): hide time / XP / gold / bosses, dungeon picture, lock, visible bosses (3 - 20),
  opacity, gold and loot roll options and "New run". New defaults: 5 visible bosses, 85 % opacity, loot value with auction
  prices on, the current loot roll always shown, auto-hide after 10 seconds, green items hidden.
- Resizing at the corner shows the size in %; the instances-per-hour counter is gone.
- Fixes: in a group, bosses the game names only in the XP line (e.g. Arugal's Voidwalker) count as killed, so the run
  finishes; a reset the tracker did not hear of starts a new run; a finished run no longer goes on with another group;
  Horde-only bosses (the Lost Dwarves, the Lordaeron Captain) no longer block Alliance runs; Sergeant Bly is optional; the
  new Forever dungeons are recognised in every client language; upgrade marks skip gear your class cannot use.

Dungeons & Raids
- Dungeon quests in a new look: neutral rows with a coloured bar and a status label (Completed, Ready to turn in, In log,
  Chain, Available, Unavailable with its reason, No longer available) and a colour legend; the details on the dark panel
  with gold headings, the whole quest chain, reward cards with a stripe in the item's quality colour and boxes for XP
  (gold), money and reputation (teal). "Chain starts at" shows where a chain begins.
- XP, money and reputation rewards filled in for 243 dungeon quests; 24 dungeon quests added and 26 doubles removed;
  115 missing boss drops added to 62 bosses (e.g. Zul'Farrak, Uldaman, the new Forever Blueprints).
- The "Dungeons" button, the arrows and Map / Bosses & Loot / Quests sit inside the dungeon's banner.

Quality of Life and more
- The loot feed shows your skill-ups (weapons, Defense, professions) - two new switches, on by default.
- Thanks for buffs moved to Social > Thanks, with your own emote or text instead of /thank.
- The nearby alert popup can be dragged; the Bags full helper has a "Never opens for" list.
- Fixes: quest marks on nameplates no longer cause errors with other nameplate addons or Blizzard's auras; Skill-Up Helper
  trainers (Artisan Leatherworking for both factions, Artisan Engineering) and the plain Blacksmith Hammer; Gear Planner
  no longer suggests Onyxia and AQ war rewards too early; four Library Books marked unavailable.
- New: /ofa cpu shows which parts of OneForAll use the most CPU (with the game's script profiling on).
- Data: quest data (QuestieDB), BiS lists, recipes and talents updated.

6.2.16 - Hotfix: boss lists for a clean dungeon tracker
=======================================================
- Boss lists checked, so the dungeon tracker finishes runs cleanly: quest and event enemies are no
  longer listed as bosses (Veng and Maraudos in Maraudon, Verek, Mizzle the Crafty, the Scourge Invasion bosses, Stratholme
  Courier, Spawn of Hakkar, Zarla Ober, Zin'aka).
- New "Optional" bosses (own row in the tracker, not needed to finish a run): summoned and quest bosses such as Theldren, Mor
  Grayhoof, Lord Valthalak, Jarien and Sothos, Ribbly Screwspigot, Sabella No-Eyes, Baron Aquanis, Princess Moira, the Fel
  Steed, Postmaster Malown and the Stratholme smiths.
- Rare instead of needed: Isalien, Blind Hunter, Earthcaller Halmgar, Kormok, Death Knight Darkreaver; Pyromancer Loregrain is
  a normal boss now.
- The Drowned City: the bosses use their real NPC IDs; Var'Taka is listed once.
- Boss levels for the optional bosses, Ruuzlu, the Lordaeron Captain and the Mana Wraith.
- Boss portraits: a boss without a known model (e.g. Sabella No-Eyes) asks the game for it.

6.2.15 - Dungeon tracker finds more kills and the right wing
============================================================
- Dungeon tracker: boss fights are recognised by their number (the same in every client language), with every boss of a
  fight (Chief Ukorz with Ruuzlu, the Seven, the Lost Dwarves, Rend with Gyth); a boss counts as killed when you see its corpse
  or loot something only it drops; boss names are learnt in your client's language. A rare boss seen alive glows.
- Dungeon tracker: Upper Blackrock Spire, the Dire Maul wings and the Scarlet Monastery wings share one instance with their
  other wings - the tracker now finds the right wing by the creatures you see and kill there (and Blackrock Spire's room
  names), also after a reset or in other client languages. Before, a UBRS run showed as LBRS.
- Dungeon tracker: a boss of the other wing killed in the same instance (LBRS first, then UBRS) ends the run and starts one
  for that wing, counted from the first mob you killed there. In these dungeons a click on the dungeon's name chooses the
  wing by hand (a new run when bosses are already dead); a boss kill still switches it.
- Zul'Farrak: the Sandfury Executioner is no longer listed as a boss.
- Boss portraits for 18 classic bosses that showed a question mark (Ruuzlu, Onyxia, the Seven, Stratholme / Scholomance /
  Dire Maul event bosses and more); a boss without a model in our data asks the game's own Encounter Journal (Umbra, War
  Handler Ashka, Overlord Mugg).

6.2.14 - Dungeon tracker, History, OneForAll in colour and many fixes
=====================================================================
- New: Dungeon tracker (on by default; Quality of Life > Interface > Dungeons & Raids, with a "Test" button): a small window
  in dungeons and raids with the run's time (best time, difference when finished), the mobs' XP, the gold, the instances of
  this hour (one per instance copy) and a portrait per boss - red X when dead, green arrow for an upgrade in its loot, star
  for your wishlist, "!" when a quest needs it; rare bosses in their own row (not needed to finish a run). Left-click a boss:
  OneForAll on that boss, right-click: its loot under the tracker. Quest and map buttons, the dungeon's picture behind it,
  the cog for its settings (hide time / XP / gold / bosses, bosses per row 4-6, lock, opacity), drag to move, corner to
  resize, X or /ofa tracker hides it until you leave the dungeon, /ofa tracker test. A reset dungeon starts a new run by itself.
- New: Dungeons & Raids > History - every run of this character with time, deaths, mobs, XP, gold, the bosses with their
  kill time and your loot, best and average time per dungeon.
- New: the dungeon map crosses off the bosses killed in your current run.
- New: Settings > Window - your own background colour and text colour ("Default" brings the normal look back).
- New: Crafting List breaks bars down into ore (smelting recipes); Hunter Pets: 167 more beasts that teach an ability rank.
- Armory: Bind on Equip world drops in the suggestions ("World drop"); PvP pieces marked in the BiS List; no more "Not in
  Forever yet" sets; hunters get no thrown weapons; class quest rewards from dungeons only for that class.
- Gear Planner: no more lag in full cities and no freezes with big lists (Cheap Upgrades, "All slots") - it loads missing
  items first ("Loading items") and works in small steps.
- Gear Value: grey "About the same value" line; no error with "Gear Value shows: Both".
- Cheap Upgrade Scan: clear steps (Waiting for server / Reading % / Loading items) and up to 60 seconds wait for the server.
- BiS List: newest lists from wowtbc.gg, new Survival Melee for hunters.
- Fixes: short green stats only in the game's own tooltips (Dugi Guides error); no Duskwood Missions at Field Captain
  Palandar; Forever totem chains and Skyborne class quests; dungeon quests that can no longer be taken show "No longer
  available"; The Drowned City (Horde) dungeon quest; no buff reminder for another class's buff; main tabs and profession
  tabs fit longer languages; spell rank update with the Gamepad UI; gold "This session"; Shining Silver Breastplate at 130;
  two recipe fixes; new ley lines in Winterspring and Mount Hyjal.
- Quest data: QuestieDB e3c3bc4.

6.2.13 - BiS List, Cheap Upgrades, new stat weights and many fixes
==================================================================
Armory
- New tab "BiS List" in the Gear Planner: the WoW Forever "Pre Raid" BiS lists of wowtbc.gg for every class and spec - pick a
  class and a spec (yours at first), the items per slot with their sources, the BiS pick marked. More lists will follow.
- New tab "Cheap Upgrades": Bind on Equip gear from the auction house that improves your gear, up to a highest price you set
  (silver or gold), best gain first; per slot or "All slots", with the level, armor and weapon filters. Gear that needs a
  profession skill only shows when you have it. The search box moved one row down; the warning sign next to the tabs is gone.
- New button "Cheap Upgrade Scan" on the Buy page of the auction house: scans the whole auction house (once every 15 minutes)
  and keeps the cheapest price of every Bind on Equip piece of gear - items with a random bonus ("of the Eagle") each with
  their own price and stats. A chat line when it is done; Cheap Upgrades show how old the last scan is. Without a scan the
  prices come from Auctionator. Switch: Quality of Life > Loot & Vendors.
- Gear Value: new stat weights from Geared Forever by fistedwaffles05 (built for WoW Forever, GPL-3) for every class, spec and
  level; Haste, Expertise and Spell Penetration count now (also in the own weights editor). A worn item without value is no
  longer "slot empty".
- Quality of Life: "Gear Value shows" - Whole gear (as before), Item against item, or Both ("65% (overall 6%)").

Quality of Life
- New entry "Miscellaneous" with "Skip the talk at service NPCs" (vendor, bank, trainer, flight master, auctioneer, stable
  master, guild bank, tabard vendor, battlemaster - "All" at the top; all off at first; also found by searching "gossip"),
  flight times, camera zoom, hiding error messages, thanking for buffs and all chat options (the "Chat" entry is gone).
- Move Blizzard windows: a window whose saved place is off the screen is put back onto it; the full screen world map stays in
  the middle.
- Quicker loot: no longer loops with full bags (the game froze or disconnected while the loot window stayed open), and works
  with the auto loot key set to "None". The Bags full helper no longer moves on every check, and loot worth exactly as much
  as the cheapest item in your bags is no longer offered for a swap (thanks to emzime for finding the loop).
- Buff reminder: the buff list is per character now. Sell junk also sells from the reagent bag.
- With Leatrix Plus the OneForAll button follows the logo color. Only this version's new options keep a yellow "!".

Dungeons & quests
- Dungeon maps for The Drowned City, Blackmaw Hold, Alcaz Prison, Shaper's Terrace and Krol'dok Stronghold (from Forever
  Simple World Map by Tarolg, with his agreement), the entrances of Alcaz Prison, The Drowned City and Krol'dok Stronghold,
  and the Sunken Temple statues numbered 1-6 in the order they must be used. Krol'dok Stronghold's entrance moved to the
  real spot (Riverglades 37.5, 39.0).
- Quest data from the newest QuestieDB: about 130 new quests on the world map, corrected quest givers and quest item drops;
  quests the game no longer offers are left out; Image of Archmage Modera for both factions.
- Sunken Temple: the Alliance quest chain for Alliance characters; Scarlet Monastery Library: "In the Name of the Light";
  Friend of the Library shows the giver of your faction. "Share all Quests" shares one quest per click.
- Map Landmarks: 7 more ley lines from players' reports.

Professions & books
- Skill-Up Helper / Profit: no reagents from vendors with a limited stock (WoW Forever's vendor data), a vendor only when it
  is not dearer than the auction house, the 1 hour transmutes count as cooldowns; the price note no longer lies under the
  column heads.
- A profession you dropped or changed is forgotten again.
- Library Books: books marked by hand count in the set totals; two Eastern Plaguelands locations corrected.

6.2.12 - Guild Games, Skill-Up buy or craft, hunter pet ranks from the game and many fixes
==========================================================================================
Special thanks to Deaders for testing this version, and to Gälda, Ritter Roulade and Deaders for testing the Guild Games.
- New: Guild Games - Death Roll, High / Low and Tic Tac Toe with your guild members in their own window, open tables to join,
  optional gold stakes (only written down - you trade the gold yourselves) and your own history. Switch it on in Quality of
  Life > Guild > "Play with Guildies" (off by default); the "Start" button below it, the info bar element "Guild Games",
  /ofa play or a key binding open the window. Players who go offline leave the table; a new dealer takes over.
- Skill-Up guide: new section "Buy ready-made or craft" - bolts, leather, bars and other intermediates bought finished
  instead of crafted, with the cost difference; a click switches. "Send to Auctionator" also takes the materials under
  "Farm or find". The "Open guide" button is green.
- Skill-Up Helper and Profit: new switch "Don't use own materials" (off by default) - nothing from your bags, bank or other
  characters is used, every material is bought or farmed. Profit says why when nothing is found.
- Hunter Pets: every rank is read straight from the game (also at login) and recognised from the "You have learned"
  message, without the Beast Training window; ranks are no longer lost when Beast Training is opened with another pet;
  right-click a rank to mark it yourself.
- Quality of Life > World Map: "Low level quests (grey)" (off by default) and "Hide walking routes" of quest givers.
- Quality of Life > Loot & Vendors: choose the "Junk list key" (Alt + right-click stays the default).
- Resize Blizzard windows: hold Ctrl and the right mouse button (a plain right-click no longer starts resizing).
- Info bar: "Remove a character from the gold list" for deleted characters; the gold of your characters is saved as soon
  as it changes.
- Gear Planner: no suggestions from raids that are not open in WoW Forever (Ahn'Qiraj, Naxxramas, Blackwing Lair, Molten
  Core, Zul'Gurub) or crafts that need them; Onyxia's Lair, Hyjal Summit and Barrow Deeps from 9 December 2026. Quest chains
  (e.g. the Heroism set) only show the steps of your faction and class.
- Dungeons: every dungeon quest checked against the quest database (quests that do not belong removed, names and levels
  corrected); Dalaran's open-city quests removed; Stratholme's Dead Man's Plea chain fits your faction and class;
  Krol'dok Stronghold: Eye of Mugg chain, quest givers, notes and a Key page for the Krol'dok Compound Key.
- Drop chances: about 250 more, measured in WoW Forever; 77 wrong boss loot entries removed.
- Map Landmarks: ley lines / Elemental Convergences only at confirmed spots again (far fewer pins).
- Map: zone transition signs can be clicked again with the mouse while a controller is plugged in.
- Disenchant value: right under Auctionator's Auction line without moving other tooltip lines (ItemTree), and shown on
  every item tooltip again.
- Fixes: the first open of the window and M in a dungeon no longer stop half way in combat; unlearned professions no longer
  stay learned and the professions overview updates right away; quest marks no longer error with BlizzThreatPlates;
  the Guild Games "Start" button is greyed out while switched off; quest data updated.

6.2.11 - Quest mark position by dragging, black logo, more Forever quest data and many fixes
============================================================================================
- Quest marks on nameplates: the position drop-down is replaced by a sample nameplate in Quality of Life > Quests -
  drag the sword / bag anywhere around it, also below the plate; "Reset" puts it back. The progress text sits on the
  outer side. Works with the game's nameplates and with nameplate addons like Platynator and Plater (the mark sits at
  their health bar, at a normal size). No more "Can't measure restricted regions" errors.
- Quest marks on nameplates: also on the mobs of the new WoW Forever quests (about 770 more mobs).
- Quality of Life > Interface > Minimap: new logo color "Black" and a "Logo size" slider (60 - 150 %) for the OneForAll
  minimap button and the collector button.
- Gear Planner: about 330 more quest rewards of the new WoW Forever quests. Two different quests with the same name show
  their quest giver, e.g. "Khan Jehn (Orgrul)" and "Khan Jehn (Nerlokh)" (Discord).
- Gear Planner: suggestions no longer go missing after a /reload or while your worn gear is still loading - before, items
  the game had not loaded yet were judged "no upgrade" until gear or spec changed (dungeon items gone) (Discord).
- Hunter pets: every ability rank counts on its own - knowing Claw 4 no longer marks Claw 1-3 as learned, and an ability
  counts only once Beast Training lists it, not when you tame the beast. The Pet Trainer list shows a missing lower rank.
  New option "Also lower ranks" in Popups & Alerts: the pet ability alert also for a lower rank (off by default) (Discord).
- Hunter pets: the "pet ability nearby" alert can be closed in combat again and no longer covers group invites (Discord).
- Check low spell ranks: also spells bound in the game's Click Casting, shown with "(Click Casting)" (Discord).
- Quest XP on the experience bar: works with Bartender4 and uses the bar that is shown (Discord).
- Minimap button collector: buttons like WIM's that put themselves back on the minimap stay in the bar (Discord).
- Scarlet Monastery: reopening the window inside a wing keeps the wing you looked at (Discord).
- Dungeons & Raids: German, French, Spanish and Portuguese clients show the wing again (Scarlet Monastery, Dire Maul,
  Blackrock Spire); a boss's note line sits right of the portrait (Discord).
- Removed what is not in WoW Forever: The Heart of the Void, Goblin Lockpicks, Alonso's Dragonslayer quests, Hammer of
  the Righteous at the class trainer (Discord).
- Hide error messages stays on even when the game or another addon turns the messages back on (Discord).
- Quest sharing: no blocked action in combat (Discord).
- Map Landmarks: Skyborne Ley Lines and Elemental Convergences from SLLCM 1.3.0 plus players' reports.
- Quest data from the newest QuestieDB.

6.2.10 - New dungeon pictures, armor / weapon type filter, Armory performance and many fixes
===========================================================================================
- Turn in quests automatically: safer with reward choices - it waits a moment, checks the number of choices again and
  in the quest log, and leaves the quest to you on any doubt (Discord).
- Dungeons & Raids: new dungeon pictures from the game's own loading screens - in the list (full row height, soft edges),
  in the header and as the colour of the detail background. Scarlet Monastery wings, Upper Blackrock Spire and Dire Maul
  East / North have their own pictures; the raids too (Barrow Deeps with a new picture, Hyjal Summit with the game's
  loading screen). The addon got about 20 MB smaller (the old pictures are gone).
- Dungeons & Raids: boss loot and quest rewards show the green arrow on items that are an upgrade for you (like the
  bags and the quest window).
- Gear Planner filter menu: "Armor type" and "Weapon type" are always there and open their own list to the right.
  Weapon type has One-Hand, Two-Hand and Ranged (a click switches all of them, the mouse on them shows each type) and
  Shields (Discord).
- Info bar: the clock shows 12 or 24 hours like the game's clock ("24-hour mode" at the minimap clock).
- Map Landmarks: the flight masters of the Riverglades are on the map (Discord).
- Dungeons & Raids: Blackfathom Deeps lists the warlock quest "The Orb of Soran'ruk" too; "A Dynamite Plan" asks for
  Rough Dynamite, not Coarse Dynamite (Discord).
- Skill-Up Helper (Alchemy): the Discolored Healing Potions - Lesser at 85, Major at 270; the Minor and Major ones are
  taught by the Odd Child / Apothecary Renferrel too (Discord).
- Quest loot sparkles: switching it off sets the game's loot glow back to off, so quest givers stop glowing (after a
  restart); the option tells that NPCs glow too while it is on (Discord).
- Move Blizzard windows: the Cooldown Settings window can be moved (Discord).
- With a controller connected: clicking a zone transition sign on the world map no longer switches the map, and "Open in
  quest log" only selects the quest (you open the log yourself) - both broke the pad controls until /reload (Discord).
- Class trainer window (druid): the Bear Form quest is no longer listed again once Dire Bear Form is learned (Discord).
- Dungeons & Raids: inside Scarlet Monastery the tab opens the wing you are in, not always the Graveyard (English
  clients; the wing is told by the place name on the minimap; Discord).
- Tooltips of players, enemies and NPCs in the world fade out at once again when the mouse leaves them - our extra
  lines (target, NPC quests) kept them up for 2 seconds and more (Discord).
- Bags full helper: drag it anywhere (the place is kept), Esc closes it, and a Soul Shard from Drain Soul no longer
  opens it (Discord).
- Info bar: with the combined bag, Gold and Free bag slots open the bags through the game's backpack button - with a
  controller the pad controls no longer break until /reload (Discord).
- Dungeon quests: "Rumi of Gnomeregan: The Collected Works" (a Library Book) is no longer listed under Gnomeregan (Discord).
- Dungeon quests: Razorfen Downs lists "An Unholy Alliance" once (the Small Scroll step belongs to Razorfen Kraul and is
  shown in the quest chain).
- Move Blizzard windows: inspecting a player from the right-click menu no longer breaks right-clicking names and chat
  links until /reload (since 6.2.9; Discord). Windows that load later are set up a moment after loading, and only the
  world map passes the mouse hover on to other addons' text under its title bar.
- Crafting List: adding recipes while the list already has some asks whether to clear it first ("Clear list" / "Keep
  and add" / Cancel). Profit asks every time; the "+ List" button of a recipe asks once until the list is empty again.
- Crafting List: materials a vendor sells have a map button to the nearest vendor of your faction who sells them, and a
  "Send to Auctionator" button puts the missing materials into Auctionator as a shopping list (vendor items left out).
- Guild members on the world map: dots on top of each other share one tooltip with every name, level and class.
- Gear Planner: an item's upgrade judgement is kept until your gear, talents or level change, and items the server never
  answers stop being asked for - fewer spikes with many armor types and "All slots" (Discord).
- Gear Planner: "All slots" with a wide level range (or "All") no longer lags without end. Items the game does not have
  yet are loaded in small batches, items the server does not know are left out, and the Armory redraws less often while
  items arrive (Discord).

6.2.9 - Trainer window, map and Skill-Up fixes
==============================================
- Class trainer window: rank 1 of many spells (Swipe, Faerie Fire, Rake, Shred, Thorns ...) was listed at the level and
  with the fee of the highest rank, and lower ranks seemed to be missing (since 6.2.8; Discord). Every rank keeps its own
  level and fee again; the fees saved by 6.2.8 are dropped once and read again at the next trainer visit.
- Move Blizzard windows: other addons' text at the top of the map (Leatrix Plus' Wowhead link) can be hovered and copied
  again; dragging the map by its title bar still works (Discord).
- Skill-Up guide: Forever's own recipes are only planned when it is known who teaches them, or a trainer offered them
  to you. The Discolored Healing Potions point to the Odd Child (Westfall) / Apothecary Renferrel (Silverpine Forest)
  instead of your alchemy trainer, who does not teach them (Discord).

6.2.8 - Dungeon quest chains and rewards, Brazilian Portuguese
==============================================================
- Dungeon quests: every dungeon quest checked against QuestieDB and Wowhead Forever. 48 missing quest chains and
  pre-quests (The Drowned City, Alcaz Prison, Krol'dok Stronghold, Blackmaw Hold, Ruins of Lordaeron ...), 33 missing
  quests (among them all new WoW Forever ones of the old dungeons) and the rewards of all dungeon quests (about 80 quests
  corrected: rewards of another quest, new Forever choices, missing rewards). Items given on top of the chosen reward
  show under "You will also receive:". The chain steps show quest giver, turn-in (with map buttons), level and objective.
- Dungeon quests: "Unavailable" only when you cannot take a quest (level, faction, race, class); a chain not started yet
  shows "Available | Chain", a started one "Chain started" and the step you are at. The Drowned City lists its quests like
  in the game (pre-quests only as chain steps).
- Boss loot: the new WoW Forever drops of all dungeons (53 items, e.g. Herod's Band of Crimson Light), new bosses Ruuzlu
  (Zul'Farrak), Malor the Zealous, Crimson Hammersmith, Black Guard Swordsmith and Ezra Grimm (Stratholme), trash drops of
  Ruins of Lordaeron.
- Armory > Quests (Cozy Sleeping Bag and the other chains): steps show Done / In log / Ready to turn in like the dungeon
  quests; click a step for its start, turn-in (map buttons), level and objective; the map button points to the turn-in
  once the quest is in your log.
- Shaman class quests: the Air Totem row has the whole Call of Air chain with the "Chain" button.
- Gear Planner: dungeon quest rewards count from the level you can take the quest at (Wingblade was missing from 1 - 20);
  Greatstaff of the Necrokhans, the City of Dalaran and Library Books rewards are in it.
- Skill-Up guide: "Buy" in the vendor section while a merchant who sells it is open.
- Profit: Reset button; Frilled Lichen, Pristine Leather and Torbernite no longer count as vendor items (only a black
  market NPC lists them), so Cerulean Dye no longer shows a huge profit.
- Trainers: no more freeze when buying at a trainer; the trainer is read once per visit.
- Nameplate quest marks: on plates with the level above the bar the mark sits right of the bar.
- New language: Brazilian Portuguese (translation by ValadaresX), with quest and NPC names in a Brazilian client.

6.2.7 - New Forever dungeons filled in, Buy at the merchant, Tooltip at the mouse
==================================================================================
- New Forever dungeons: boss loot for Blackmaw Hold, Shaper's Terrace, Krol'dok Stronghold and Alcaz Prison (about 70 items
  with the boss that drops them), boss names as in the game, boss levels, portraits (an icon where the game cannot draw the
  model) and creature types, drop chances for Krol'dok Stronghold and Alcaz Prison, new bosses and rares (Zarla Ober, Umbra,
  "Pyromancer" Braxton, Kroog, Gortek the Apprentice, Tunnelweb Matriarch, Ravasaur Hunters), their trash drops (56 blue
  items), 17 more dungeon quests and map buttons for all their entrances. No more "Partial data" warning on them.
- Dungeons: a boss level and type learned by targeting the boss show at once and win over the stored ones; arrow buttons
  next to "Dungeons" switch to the previous / next dungeon of the list.
- Dungeon quests: "Starts at" and "Turn in" have a Map button wherever the place is known; an NPC or a drop inside the
  dungeon points to its entrance. Also for the key / attunement steps.
- Crafting List: with a merchant open who sells a missing material, a "Buy" button buys exactly what is missing. Next to a
  material not (all) in your bags it says where it is - "(12 in bank)", "(5 on <character>)".
- Skill-Up Helper and Profit: the bank and your other characters count; new switch "Without other characters' materials"
  (off by default). Skill-Up Helper: tidier header, item names that were not loaded yet are filled in, the "Materials"
  rows sit at the left edge. "Send to Auctionator" waits for item names instead of dropping them.
- Bank: read on every change while it is open and once more when you close it.
- Tailoring: the coloured bags need one bolt more in WoW Forever (Green Silk Pack 5 Bolts of Silk Cloth ...); when the
  profession window shows other materials than OneForAll's data, the window's amounts are used everywhere.
- New Quality of Life option "Tooltip at the mouse" (off by default): six positions around the mouse, separate switches to
  keep the usual place in dungeons and raids and on battlegrounds.
- Nearby Library Book alerts: new switch "Not while flying" (off by default). Library Books info window: the librarians on
  their own rows with crest, place and a Map button.
- Quests on NPCs (tooltip): dungeon and raid quests show "D" / "R" and the dungeon's name.
- Talent planner: ranks come from the talent data, not from the client (Marksmanship "Improved Stings" has 3 ranks).

6.2.6 - Skill-Up Helper, Profit, new stat weights
=================================================
- New: Skill-Up Helper (Professions > every crafting profession, also Cooking and First Aid): the cheapest way from your
  skill to a target - auction house prices from Auctionator (if installed), vendor prices and trainer fees; materials you
  have (bags, bank, other characters) count as free. A big progress bar, the costs as tiles, when Auctionator last scanned,
  the steps with ranks to train, tools (runed rods, Blacksmith Hammer, Arclight Spanner ...) and intermediates to make
  first; patterns from vendors and the auction house are planned by default. The plan keeps its recipes after buying,
  relogging or a reload; "Recalculate" works it out again.
- Skill-Up guide window: walks you through it step by step (auction house, vendors, trainer, materials, crafts) and sends
  the shopping list to Auctionator. "Craft" / "Craft all" in the current step, a small progress bar and your chance of a
  skill point per craft, right-click marks a step done, finished shopping sections get a green check, materials say where
  they are when not in your bags and shrink while you craft, "Learn at the trainer" names the recipe and the nearest
  trainer who really teaches it, pattern steps name the pattern. Alt-right-click on the minimap button opens the last guide.
- New: Profit (Professions > a profession > "Profit"): recipes that sell for more than their materials cost (Auctionator
  prices, after the 5% cut), only known recipes by default; filters for learn level and least profit; select recipes with
  a craft count and see the gold to invest and the profit; send the materials to Auctionator (what is in your bags is left
  out, cheaper raw materials when making a material yourself costs less) or put them on the Crafting List; right-click
  opens the recipe.
- Gear Planner / item Value: new stat weights based on SimGear Forever by Frostmil (simulated per spec and level), with
  OneForAll's own changes for leveling: Intellect and Spirit for casters and healers, Stamina, mana and health per 5 sec.,
  healers' crit, Protection Paladin block value, Bear Stamina, smooth values from 50 to 60, no wand DPS for classes without
  one. Weapon speed counts per spec (Cat and Bear: weapon DPS only, their speed is fixed by the form). Your own custom
  weights stay as they are.
- New Quality of Life option "Disenchant value" (Tooltips, off by default): what green, blue and purple weapons and armor
  are worth disenchanted, at Auctionator prices (only with Auctionator).
- Key bindings in their own "OneForAll" section (Options > Keybindings): the window, each main tab, the Skill-Up Helper,
  the last Skill-Up guide, Profit and the Crafting List; pressing the key again closes the window.
- Hide chat also hides the "Social" friends button next to the chat.
- Professions: the Crafting List button moved into All recipes / Favorites; trainer fees are read and remembered; recipe
  vendors and mobs have their map button again (many had no position); clicking a crafted item in the Gear Planner or the
  dungeon loot opens its recipe even with a recipe filter set.
- Crafting List / Skill-Up Helper: the reagent bag counts as bags (it was read as bank and counted twice), the bank is no
  longer counted twice, characters with the same first name no longer take over each other's bank; Darkmoon Faire items
  no longer count as vendor materials.
- Dungeons: quests only some races can take show as unavailable for the others (Compendium of the Fallen); The Eye of
  Bhossca and The Horn of Xelthos track the right quest step; an unavailable quest says why (faction, class, level or which
  chain step comes first); coordinates only next to a Map button; Gnomeregan teleporter note fixed.
- Library Books: the third reward tier is at 25 books (level 35); a book marked by hand counts as turned in.
- Move Blizzard windows: the loot window stays at the mouse with "Open loot window at mouse".
- Square minimap: the round ring no longer comes back (thanks to ProEvilz).
- Loot feed: money lines without the coin icon in front.
- Quest XP on the experience bar: the mark stays inside the bar and has the fill's height and pointed end.
- Noteworthy changes for 6.2.6 (shown once, bigger window): Skill-Up Helper, Profit, new stat weights.
- Data update: QuestieDB (Forever NPC / quest fixes, quest icons, reagent sources, hunter pet spawns, names).

6.2.5 - Special Quests, movable info bar, Gear Planner values
=============================================================
- Armory: new list "Special Quests" - quest chains with an unusual reward, for now the Cozy Sleeping Bag (both
  factions, the first steps on your faction's side of the map) and Wolfsbane for Horde paladins: rewards, every step
  with its quest giver and a map button, and a check for the quests you have done. More to come.
- Gear Planner / item tooltips: the Upgrade / Downgrade % is now of your whole gear's Value, not of the replaced item
  (a weak worn item made every small gain look huge, e.g. "+68%" for a slightly better dagger). With one decimal.
- One-handers for dual wield: the item goes to the hand where it gains the most Value (before: the most % of that
  slot, so a strong main hand was often compared with the weak off hand).
- Protection warriors and paladins no longer get two-handers suggested while wearing a one-hander and a shield.
- Assassination rogues level on Gear Judge's dagger curve (it was the general rogue curve).
- Custom weights: weapon DPS and speed per hand (main hand, off hand, ranged / wand), health, health per 5 sec. and
  mana are in the editor now - before, hidden values from the copied spec counted and the shown "Weapon DPS" did
  nothing on melee weapons. Only what the editor shows counts; a negative weapon speed = faster weapons are better.
  Older custom weights keep their melee DPS.
- /ofa gv: shows how the Gear Value of the item under the mouse comes about (weights, worn Value per slot, the
  replaced item, change, whole gear, result). Also /ofa gv with a shift-clicked item link.
- Info bar: Shift-drag moves it along the screen edge; drop it in the lower half of the screen and it sits at the bottom
  (upside down, it slides in from below). Right-click menu: "At the bottom of the screen" and "Back to the middle";
  Quality of Life > Interface > Info bar: "Bar position" Reset puts it back at the top middle.
- Info bar gold: alts no longer show 0 gold (the money read at logout was 0).
- Characters with the same first name (WoW Forever surnames) are no longer mixed up: the gold list of the info bar,
  "Twinks:" in recipe tooltips and the alt stock of the Crafting List keep them apart (with the class after the name).
  Each character shows up again after its next login.
- Guild members on the map: guild members who share their position with the addon OpenMap show too (OpenMap
  compatibility, thanks to CaptainBritish).
- Class trainer list: many spells were missing because the game has their learn level in another field - Dash (druid),
  Redemption and Turn Undead (paladin), the Shaman weapon imbues, Water Breathing / Walking, Far Sight, Astral Recall,
  Unending Breath, Eye of Kilrogg, Sense Demons, Detect Invisibility, Shadow Ward (warlock), Scare Beast, Eagle Eye,
  Beast Lore, Aspect of the Beast, Call / Dismiss / Feed Pet (hunter) and more.
- Druids can use polearms in WoW Forever (from level 20), rogues one-handed axes: the Armory offers them now.
- Hunter Pets: Furious Howl ranks show the right attack power (13 / 31-38 / 68 / 84).
- Auto turn-in / accept leaves repeatable quests alone (Mangletooth's Blood Shard quests were turned in again and again).
- Minimap button collector: TomTom's waypoint pins stay on the minimap.
- With Leatrix Plus the OneForAll minimap button is a LibDBIcon button, so Leatrix's button bag can take it.
- Short green stats: also "Block Value" (capital letters), threat (+1% Threat) and feral attack power lines.
- Data: game client 1.60.1.70888 (new enchants, trainer spells), QuestieDB update (quest givers and turn-ins, the new
  Riverglades profession trainers), talents of 10 Nov.

6.2.4 - All dungeon quests, Dalaran Sewer Key, Map buttons
===========================================================
- Dungeons & Raids: 70 missing dungeon quests added with their prerequisite chains - City of Dalaran now has its 4
  quests per faction with the quest chain before them, the new Forever dungeons (Krol'dok Stronghold, Blackmaw Hold,
  The Drowned City, Alcaz Prison, Shaper's Terrace) got their quests, plus the Dire Maul books and librams, Sunken
  Temple class quests and more.
- City of Dalaran: new key page "Dalaran Sewer Key" - it comes with Heart of Disruption from the Image of Archmage
  Modera; the Alliance lead-in and the Horde quests in Tarren Mill, with the Grimy Key as a loot line with its own
  Map button.
- Every quest and chain step whose start has coordinates has a Map button (also in Riverglades, Silithus, Mount Hyjal,
  Zephras Isle, Deadwind Pass, Shen'dralas); missing quest givers and coordinates filled in from QuestieDB.
- Quest list: quests for other classes are hidden; the new eye button shows them all. Class quests show the class
  name in your language.
- Key / attunement pages: the steps look like the dungeon quest list (done = green row, in log = green text), the
  step page shows the status with the quest log scroll, the key box only on the key itself.
- Razorfen Kraul: "An Unholy Alliance" is the Small Scroll step; the follow-up (Ambassador Malcin) is only in Razorfen
  Downs - it showed "In log" in Razorfen Kraul after both were done.
- Quest list header: the share and eye buttons sit side by side and on one line with the faction buttons.

6.2.3 - Gear Planner "All slots", dungeon quests on the map, symbols
======================================================================
- Gear Planner, Suggested: new button "All slots" - the 3 best upgrades of every slot at once, grouped under small
  slot headings (also in the Wishlist's "All slots"). A click on a slot shows that slot again.
- Gear Planner filter: new section "Armor type" with the armor your class can wear. By default the types you can wear
  now; mail / plate can be picked before level 40 and are on by default from level 40.
- World map quest marks: dungeon and raid quests show "[D35]" / "[R60]" and the dungeon's short name in the tooltip,
  and the "!" / "?" gets a small dungeon (or raid) swirl. Shift-click opens the quest in Dungeons & Raids.
- World map: our quest "!" / "?" no longer catch clicks - they go to the map below (zoom into a zone, Blizzard's quest
  icons); the tooltip still shows on mouseover. They are always drawn above book and dungeon entrance icons.
- Symbols instead of coloured dots, easier to tell apart with colour weakness: Professions (check = you, guild flag =
  guild, also in the boss loot's recipe drops), Library Books (check, bag, bank, pencil, "!", ring) and the guild
  flag on a dungeon entrance while a guild member is inside (was a green dot).
- "Craft" (recipe view, Crafting List) selects the chosen recipe in the profession window, also in WoW Forever's new
  profession window (Enchanting); before, it opened on the first recipe.
- Quest XP on the experience bar also works while a reputation is tracked (Discord report by sparklebeard).
- Hunter Pets: learned ability ranks are recognised on client languages without a OneForAll translation, e.g. Russian
  (Discord report by andrei_al).
- Gear Value: a one-hand weapon is compared with each hand as that hand values it; the off hand uses its own weapon
  speed weight (Discord report by Jax).
- Data update: QuestieDB (Forever NPC and quest fixes), Sharpie's Gear Judge 3.3.2 weights.

6.2.2 - Info bar, guild members on the map
==========================================
- New Quality of Life option "Info bar" (Interface, off): a band at the top middle of the screen, empty at first -
  right-click it to add what you want: gold (with your other characters), free bag slots, durability, experience,
  location with coordinates, clock, FPS and latency, new trainer spells, Library Books, hearthstone (use it with a
  click), class reagent (hunters: all arrows / bullets, with the icon of your ammo), guild and friends online, mail,
  the Value spec, OneForAll tabs and the game's windows (Character, Spellbook, Talents, Map / Quests, Looking for
  Group, Calendar, Legacy, Shop, Guild, Friends). Drag elements to change the order; pin it or let it fold up to a
  small tab; size, "Stay open" time, background colour, opacity and a "Default" button.
- New: guild members who also use OneForAll show on the world map (zone and continent, class colour; tooltip with
  name, level, class, zone). Inside a dungeon they show as a green dot on its entrance with "Guild members inside:".
  Members in your group get no dot. One switch for both ways in the new Quality of Life category "Guild": switched
  off, your position is not sent and you see nobody.
- Noteworthy changes popup for 6.2.2 (shown once), with a picture of the info bar.
- Class trainer window (hunters): new mode "Pet training" - the ranks the pet trainers teach by level with training
  points and costs, and the pet trainers of your faction with a Map button.
- Trainer list: mage Comprehend Scroll; rogue poisons with their levels; learned trap ranks no longer show as missing;
  Teleports / Portals of the other faction are no longer listed; spells of the other side are marked when you look at
  another class; the shaman's Totemic Projection has its new name.
- Tooltips: the quests you can take or turn in at an NPC (Quality of Life > Tooltips > "Quests on NPCs", on; off
  while Questie is loaded).
- Gear Value / Gear Planner: item set bonuses count (a second tooltip line shows the change with the set bonus);
  items with a random suffix get their arrow in Baganator and the loot roll window; dungeon quest rewards show the
  dungeon swirl (a click opens the quest) and are suggested for both factions; stat weights from Sharpie's Gear
  Judge 3.3.0.
- Professions: the search also finds recipes by their materials ("coarse thread").
- Buff reminder: a click always buffs you, also with a friendly target; a buff that missed you brings its card back;
  Find Herbs / Minerals / Treasure are suggested; warlock Spellstones and Firestones can be added.
- Dungeons: level ranges as the game's Looking For Group list shows them; quests of dungeons in the other faction's
  territory are shown right and a quest in your log always counts; new quest colours (teal = chain started, green =
  in your log); The Drowned City loot; Blackmaw Hold lists the Moontouched Wanderer; odd boss notes removed; Trouble
  in the Deeps no longer listed for Blackfathom Deeps.
- Check low spell ranks: action bars 6, 7 and 8 are checked too.
- Quest XP on the experience bar: new switch "Only tracked quests" (off).
- Nearby Library Book alerts: "Snooze 30 min" button.
- Bag bar: a quiver / ammo pouch shows all your arrows / bullets instead of the game's "*" (Quality of Life >
  Interface > "All ammo on the quiver", on for hunters).
- Quality of Life and Settings are locked in combat and free again after the fight (avoids errors from Blizzard
  windows locked in combat).
- Move windows: a window opens right at its saved place; windows are kept on the screen only while you drag them, and
  a window another addon hides (TSM's crafting and vendor view) is left alone; the Legacy window can be moved.
- Quest data updated (QuestieDB).

6.2.1 - New dungeons, leaner sparkles
=====================================
- New dungeons: Alcaz Prison, Blackmaw Hold, Krol'dok Stronghold and Shaper's Terrace show their bosses; The Drowned
  City gets its Primeval Elemental. First loot of the new dungeons (City of Dalaran checked against Wowhead Forever,
  with Forever drop chances and two blueprints). They no longer say "Not open on the beta yet".
- Blackfathom Deeps: the dungeon map shows the right picture in every room (Forever Simple World Map by Tarolg, with
  his agreement).
- Quest loot sparkles: only switch on the game's loot glow - your outline settings (Self Highlight around your character)
  stay as they are. Players who had it on get their old outline settings back once.
- Sparkle on herbs & ore: "Enable Interact Key" and the interact icons on objects are switched on only when you switch the
  option on - no longer forced again after loading screens or setting changes. Icons on NPCs and above nodes stay your
  choice. Fewer game settings written (none at logout), and the node's nameplate closes when combat starts.
- Buff reminder: a watched buff that ran out while you were logged out shows its card right after the login (only buffs
  this character had before).
- Gear Planner / item Value: stat weights updated to Sharpie's Gear Judge 3.2.13 (Forever) - new level 60 weights and
  leveling curves for every class. The top of the background picture fades into the dark, so name, level and spec are
  readable on every picture.
- Professions: recipes checked against the WoW Forever recipe data of wowtbc.gg - 7 new Enchanting recipes, Goblin
  Mining Helmet, corrected skill colours, reagents, recipe items and many missing learn levels. "All recipes" and
  "Crate rewards" no longer say "(beta)". New recipe filter "Not learned": the recipes this character does not know yet.
- Dungeon quests: the "Notes" are translated (German, French, Spanish).
- Dungeon loot: items the server does not send yet say so after a second.
- Quest data updated (QuestieDB: Silverpine and Priest quest fixes).

6.2.0 - OneForAll speaks German, French and Spanish
====================================================
- Languages: Settings > General > Language - English (default), Deutsch, Français, Español, in every game client
  (a Mexican Spanish client uses Español). In a game client of the same language the names of quests, NPCs, bosses,
  objects, items, zones and dungeons come in that language too (from the game and from QuestieDB).
- Professions: a filter (funnel) next to the recipe search - all recipes, my recipes, guild, mine or guild.
- Dungeon quests: quests in your log with every objective done show "Ready to turn in" (the row green up to the
  middle); in a quest chain the quest of the page turns green when done; long titles stay on one line.
- Dungeon loot: the wishlist star sits at the right edge, the drop chance left of it.
- Quest XP on the experience bar: the tooltip lists every finished quest with its XP.
- Buff reminder: no cards while you are dead or a ghost; watched buffs keep their spell / item ID, so they still work
  after switching the game client to another language.
- Minimap: "Move the minimap" is gone - it fought with the game's Edit Mode (the minimap jumped back and could lock).
  Move it with Game Menu > Edit Mode; if you had moved it with OneForAll, it is back at the top right once.
- Bug button and settings footer: our Discord only (CurseForge comments are closed).
- Data: quests from the newest QuestieDB (07.11.); class quest chains start with their lead-in quests again; 8 dungeon
  quests no longer show for both factions (Excavation Site, Hall of Thanes, Dalaran); Arcane mages level with arcane
  spell damage weighted in the Gear Planner.
- Quest loot sparkles: the option says that the outline around players and targets goes off while it is on.
- Layout: buttons, side lists and table heads make room for longer texts.
- The "New" marks of the 6.1 versions are gone.

6.1.9 - Class trainer fix, all tameable beasts, minimap position, quest icons
============================================================================
- Class trainer (book button in the spellbook): lower ranks of spells you know
  (e.g. Battle Shout rank 1 after learning rank 2) no longer show as not learned -
  the current client no longer names ranks in the spellbook. Mage: Clearcasting
  (the Arcane Concentration effect) is no longer listed as a trainer spell.
- Hunter Pets, Where to tame: every tameable beast of each family, about 300 more,
  including Zephras Isle (Ursera, Vuldren, Galestrider, Shriekling, Prideclaw,
  Windsong Crawler and the rare ones). The map button shows the area where a beast
  spawns. "8 Elite" / "10 Rare". Source: wow-petopia.com/forever and QuestieDB.
- Move the minimap: the minimap no longer jumps back to its default place now and
  then (the game re-placed it).
- World map quest icons: "Quest givers (!)" and "Turn-ins (?)" can be switched on
  and off on their own (both on), also in the map button's list - for when the
  game's own ? already shows.
- Dungeon quests: a completed quest has a light green row and a bright green name
  (no check mark), a quest in your log the darker green; the selected quest gets a
  gold frame.
- Quest data from the QuestieDB update of 07.11. (quest icons, rewards, class
  quests, quest items on nameplates, trainer and vendor spots); trainer data of
  client build 1.60.1.70862 (Divine Grace, Confounding Flash, Contingency Plan and
  Dark Sacrifice learned from a quest; enchant learn levels).

6.1.8 - Herb & ore sparkle fix, recipe fixes, more movable windows
=================================================================
- Professions, recipe sources: vendors and mobs with an apostrophe in their name
  (Hula'mahi, Rin'wosho the Trader, the Mosh'Ogg ogres ...) showed a line of raw
  data instead of their name, zone and faction (GitHub #45, thanks Checkov23).
- Professions, "Sold by": vendors of both factions (e.g. Kzixx in Duskwood) were
  hidden for everyone since 6.1.4.
- Sparkle on herbs & ore works again for players without a controller: since
  6.1.6 it left the game's "Enable Interact Key" off, and without it the game
  finds no herbs or ore. It is switched on again while the sparkle is on and
  given back when you switch the sparkle off.
- Move / Resize Blizzard windows: also the Social (friends) window, the Calendar
  and the Shop.
- Professions: about 390 recipes that showed "?" as learn level now have one
  (from public recipe lists); the level read at the trainer still replaces it.
- Professions: the favorite star scrolls with the recipe instead of staying on
  top of the boxes, and the "learn levels unknown" note is no longer cut off.

6.1.7 - Hotfix
==============
- World map: with Remove Fog our icons (quest "!" and "?", flight masters, zone
  transitions ...) no longer vanish under the uncovered parts of the map - they
  lay below the map's own layer since 6.1.6.

6.1.6 - More reagent sources, more quest icons, bug fixes
==========================================================
Professions
- Reagent sources also for the reagents that had none: smelted bars ("Smelted
  with Mining from"), leather and scales ("Skinned from"), fish ("Fished in" with
  the best zones), enchanting materials ("Disenchanting items of item level
  ..."), raid materials and containers like clams (data from the WoW Forever
  item pages of Wowhead). Mobs, vendors and objects inside a dungeon or raid show
  too, their map button points to its entrance.
- Profession trainer: no more "Missing on/off parameter in
  SetTrainerServiceTypeFilter" error when you open it, and the learn levels of
  recipes are read again.
- Nearest trainers: the new junior gathering trainers of WoW Forever (e.g.
  Fanorran Stilloak in Teldrassil) and other trainers that were missing.
World map and quests
- Quest data read through QuestieDB itself, with every one of its corrections:
  about 370 more WoW Forever quests show their "!" at the right giver,
  repeatable quests no longer do, Children's Week quests only belong to the
  event, quest givers of one faction no longer show an icon in the other
  faction's lands; Map Landmarks, Gear Planner quest rewards, class quests and
  vendor reagents updated too.
- Library Book quests show their "!" at the librarian only while you carry the
  book (Friend of the Library: any book) - the new quest data listed them for
  everyone.
- Class quests the quest data had for every class (e.g. the priest quest Divine
  Grace for a paladin, GitHub #41) show only for their class - each one checked
  against Wowhead.
- Quest icons let clicks through, so the game's own "?" of a finished quest
  below ours opens the quest again (GitHub #38).
- Ruins of Lordaeron: The Wrath of Rath'mael now needs Rear Guard Patrol and The
  New Plague needs A Recipe For Death first, as on the live servers.
- Dungeon quests: a quest log button next to "In log" in the quest details and on
  each step of a quest chain that is in your log; the selected quest in the list
  keeps its colour (green = in your log, white = not taken) - the yellow looked
  like a higher-level quest.
Bug fixes
- Message history (arrow up in the chat box): commands like /focus or /target
  are no longer brought back - a recalled command counted as addon code and the
  game blocked it ("OneForAll tried to call the protected function FocusUnit()").
- World map: opening it in combat no longer gives "OneForAll tried to call the
  protected function Button:SetPassThroughButtons()".
- Sparkle on herbs & ore no longer switches the game's "Enable Interact Key" on -
  it stays as you set it. With a controller connected the sparkle changes no game
  settings (it caused "SetPreferredGamepadInteractTarget() blocked" errors), and
  "Move / Resize Blizzard windows" leave the bags alone (the controller's cursor
  jumped between the bag slots).
- Bags full helper: no more blinking when you right-click an open corpse again,
  it stays in the loot mode when the loot opens again, keeps the item you browsed
  to while it is still in your bags and no longer reaches off the screen.
- Gear Planner Value: "spell hit" and "spell crit" on an item count like hit and
  crit (WoW Forever has one of each) - they counted far too little for melee,
  e.g. for an Enhancement Shaman.
- No more login note asking you to /leave the old OFAShare channels - the game
  keeps them and /leave does nothing; they are harmless.

6.1.5 - Reagent sources, flight times, recipe learn levels, gear value fixes
============================================================================
Professions
- Click a reagent in the recipe details to see where to get it: made with a
  profession, the nearest vendors of your side, gathered from herbs, ore veins
  or fishing schools, or the nearest mobs that drop it ("Show all" for more),
  each with a map button that outlines the area where it spawns (data from
  QuestieDB).
- Recipe learn levels are read when you visit a profession trainer (also for
  recipes you know) and shown from then on; "?" where it is not known yet, with
  a quiet note how many are still unknown.
- Crafting List: "Craft" makes all of them (not more than your materials allow),
  every craft takes one off the list, no more "Cannot anchor protected frames"
  error, and the button text fits.
Flights (Quality of Life > World Map, both on)
- "Open flight map at once" at a flight master (not when it has quests for you,
  Shift talks normally).
- "Flight times": the time in the flight map tooltip and a small movable window
  with the time left while you fly. The times come from the flight paths in the
  game data and get more exact with every flight; works in every client language.
Gear Value
- Random bonus items ("... of the Bear") are valued with their bonus stats in
  your bags too - they always showed as a downgrade.
- With a two-hander in your hands shields, held items and off-hand weapons no
  longer show as an upgrade for an empty slot.
- Spell power no longer counts twice for healers.
Buff reminder
- Shaman weapon imbues (Flametongue, Frostbrand, Rockbiter, Windfury Weapon) work,
  in every client language; the card comes as soon as the imbue is gone.
- Buffs that are no spell of yours (Well Fed, flasks) show their real icon.
Other
- Accept quests automatically: grey quests are left for you to take by hand.
- Hunter Pets: no more "secret string" errors in dungeons.
- Yellow "!" marks on the new options and features of 6.1.4 and 6.1.5.

6.1.4 - Buff reminder snooze and glow, recipe channel off, quest and vendor fixes
==================================================================================
Buff reminder
- Snooze: right-click a card (or "Zz" on it with the new option "Snooze
  button") and that buff stays quiet until you cast it again - e.g. Battle Shout
  while you fish.
- New option "Flash cards" (on): the game's proc glow around the icon, so you
  notice the card.
- The buffs you have right now are offered first when you add a buff.
- Combat: the card comes when a buff runs low also while the game hides your
  buffs (OneForAll goes by the time the buff had, or by its duration when you
  cast it right before the fight, e.g. a Seal); a buff you cast again removes
  its card at once; no false "run out" for buffs whose time is not known (thanks
  to MartinDoyleUK, PR #36).
Recipes
- Recipes of other OneForAll users: the game disables chat channels once many
  players are in them (OFAShare2, then OFAShare3), so this search is gone - no
  channel, no "Search" button, no "Share recipes" switch. Recipes of your guild
  members are shared as before. If OFAShare channels are still in your channel
  list, OneForAll shows the /leave commands at login.
- "Sold by" shows only vendors of your faction (and neutral ones).
Other
- Turn in quests automatically: quests that take battleground marks (Warsong
  Gulch, Arathi Basin, Alterac Valley) are not turned in by themselves.
- Bags full helper: items can be destroyed in combat too.
- Dungeon maps: a "World map" button switches to the game's world map (handy when
  M opens the dungeon map). /ofa dmap opens the dungeon map for testing.
- Quality of Life: the sub-options of Buff reminder and Map Landmarks sit two in
  a row.
- Move Blizzard windows: no more "AddOn tried to call a protected function" when
  the spellbook is first opened in combat; it becomes movable after the fight.

6.1.3 - Too many channels, buff reminder in combat, quest icon fixes
===================================================================
- 6.1.2 could join up to ten OneForAll channels (OFAShare3 to OFAShare12) when
  the game refused the recipe channel, e.g. for low characters, and then showed
  "You can only be in 20 channels at a time". Now OneForAll uses only OFAShare3.
  The game does not let addons leave channels, so OneForAll tells you the
  /leave commands for the extra ones. When the game refuses the channel, the
  recipe search says so and nothing else is joined.
- Buff reminder: a buff no longer counts as run out in combat just because the
  game hides it or stops listing it (e.g. after another buff or debuff came up);
  it reads your buffs one by one and goes by the time the buff had left.
- Quest icons: the WoW Forever class quests Glyphic Parchment (Orc mage),
  Tainted Tablet (Troll warlock) and Hallowed Memorandum (Gnome priest) showed
  for every class of that race; "The New Horde" no longer shows at Eitrigg in
  Orgrimmar (he does not give it there).
- The main window shows the OneForAll version at the bottom right.
- Talent data of 04.11. (talentsforever), checked against the live client.

6.1.2 - Recipe search works on the live servers
================================================
- The live servers disabled the hidden recipe channel and refused all messages
  there, so the recipe search found nobody and said "Many searches right now".
  OneForAll now uses a new channel, joins it as a normal (hidden) channel and
  moves on to the next one when the game refuses or disables it. Then it says
  so instead of "Many searches". Version checks use the same channel.
- /ofa channel shows the last message the game refused.

6.1.1 - Launch talents, quest icons on the continent map
==========================================================
- Talent Trees: every talent is placed where your game client has it, and talents
  the planner's data does not know are shown too. (The launch client still had
  the old Rogue, Shaman and Warrior trees, so some talents were missing.)
- Trainer data of the launch build: Righteous Fury from level 10, Death Mark
  (Rogue), Lacerate ranks for Druids, Holy Shield and Explosive Trap ranks;
  removed spells are gone (Blessing of Light, Salvation, Lava Burst, Binding
  Heal, Frost Blast, Revoke).
- World Map > Quest icons "Also on the continent map" (on): the ! and ? of every
  zone also when you zoom out to the continent (Quality of Life and the map
  button).
- Quest icons no longer show quests more than 10 levels above you (level 60
  book, Legacy and event quests showed for low characters).
- The route of a walking quest giver shows the giver's tooltip and is slightly
  highlighted when you move the mouse over it.

6.1.0 - Recipe search, launch talents, wishlist tools
======================================================
Ready for the WoW Forever launch: a recipe search that stays fast with many
players, the talent trees of the launch patch and handy wishlist tools.
Recipes of other OneForAll users
- New "Search" button in Professions > All recipes: asks the other OneForAll
  users who know the recipe (a new hidden channel). Only a few of them answer,
  so the channel stays quiet and fast however many players use OneForAll.
  Players in your zone are found first. Shows "Searching", the players with
  level, class and zone, and "Search again" (after 30 seconds, with a countdown).
- Players found before show up at once while they are online (blue check in the
  list). Recipe lists are no longer sent to the channel; the online status is
  sent less often when many players are online. Guild sharing stays as it was,
  and a guild list now replaces the stored one only when it arrived complete.
- "Share recipes with other OneForAll users" moved from Settings to Quality of
  Life > Social. /ofa channel shows more numbers.
- Note: 6.0 and 6.1 users no longer see each other's recipes - please update.
Talents
- Talent trees of the launch patch (talentsforever.com, 03.11.): Rogue, Warrior,
  Shaman (e.g. Call of Thunder instead of Lava Burst), Paladin, Druid, Mage,
  Priest and Hunter. Trainer and quest data refreshed. Old Paladin and Warrior
  build links no longer fit and are refused.
Gear Planner
- Item tooltips show "OFA (star) Wishlist" for items on your wishlist.
- Wishlist: "Clear wishlist" with "Clear all" and "Clear smart" (only items that
  are no upgrade any more), both ask first; "All slots" shows the whole wishlist.
Quality of Life
- Buff reminder: weapon items are suggested from 2 letters on, also when none is
  in your bags (sharpening stones, weightstones, oils; poisons for rogues); a
  note that any buff name can be added; "sec" next to the seconds. Blessing of
  Light and Salvation removed from the Paladin presets.
- Sell junk checks each item again right before it is sold.
- Option tooltips open below the option and only over its name and text;
  drop-down menus grow with their longest entry.
Other
- The main window banner fades out softly on the left, without a line under it.
- Fixes: special bags in the bag helper, hunter options in the welcome setup,
  item quality in the Crafting List, wand check in the enchant score.

6.0.3 - Buff reminder update and quest fixes
==============================================
A bigger buff reminder, quest marks for loot quests and many small fixes.
Buff reminder
- Size slider and a Test button (shows the reminder for 10 seconds to place it).
- "Show icon only": the icon with the time left and a bar as wide as the icon.
- No frame around the cards any more.
- Works in combat too (the icon can only be clicked out of combat); a buff you
  cast again in combat removes its card at once.
- Weapon oils, sharpening stones and poisons: type the item's name and pick
  "(main hand)" or "(off hand)"; time left and charges, a click uses the item.
- Suggestions for items in your bags; flasks: use the buff's name.
Quests
- Quest marks on nameplates also show mobs that drop quest items (bag mark).
- New option (on): a gold coin on the quest reward with the best sell price.
- Gear Planner and class quests use quest data with all QuestieDB corrections
  for WoW Forever (right faction for some druid quests, fixed pre-quests).
World map
- Icons that sit on a dungeon entrance (like a Library Book) move next to it.
- Flight masters use the game's own icon.
- The OneForAll map marker (e.g. from Library Books) can be removed by a click.
Quality of Life
- Preview pictures for 14 more options; tooltips in one fixed column.
- Move Blizzard windows: also the AddOns, Options, Customer Support and Game
  Menu windows.

6.0.2 - Quests on the world map
=================================
Quest icons, level ranges and zone transitions on the world map, quick quest
sharing in dungeons and a smarter Gear Planner.
World map
- Quest icons (on by default, Quality of Life > World Map > Quests): a yellow !
  at quest givers with quests for your level, a ? where you turn in finished
  quests. The tooltip lists the quests with their level and the levels in which
  they still give experience, e.g. "[8] Practical Prey (5-13)". Walking quest
  givers show their route. Hidden while Questie is loaded.
- The zone's level range at the top right of the map and behind the zone name
  when you hover a zone on the continent map (on by default).
- Map Landmarks: zone transitions - a signpost where a road leads into the next
  zone; the tooltip names it, a click shows it (places from Carbonite, GPL).
  Calmer icon sizes; dungeon and raid entrances always on top.
- A OneForAll button at the top left of the map (below other addons' buttons
  like RareScanner) with all World Map switches in a small list.
- Remove Fog: a slider for how visible the unexplored parts are (0-100 %).
Dungeons & quests
- Dungeons & Raids > Quests: "Share all Quests" shares, one after the other,
  the quests of that dungeon a group member is missing and can take - also
  outside the dungeon.
- Quality of Life > Quests: "Quest marks on nameplates" (off by default) - a
  sword on mobs you must kill, a bag on mobs that drop a quest item, with your
  progress (3/10); position left, top left, top, top right or right (default).
  Works in every game language; not inside dungeons yet.
Gear Planner
- Source filter right of "All", several sources at once, new source "Crafted";
  crafted Bind on Pickup items only for your own professions.
- Crafted items show their profession; a click opens the recipe.
- Quest rewards count from the level you can take the quest at; items without
  a required level are listed again; the list title shows the sources on mouseover.
Talent Trees
- Import: buttons for talentsforever.com and wowforevertalents.com put the link
  into the field, selected, so Ctrl+C copies it; the field empties afterwards.
More
- Tooltips: new option to hide the blue "You haven't collected this appearance"
  line (off by default).
- Quality of Life: the option rows are a little closer together.
- Welcome setup: resize Blizzard windows, short green stats and quest marks
  can be switched on there too.
- Noteworthy changes updated (/ofa news or Settings > Window).
- Resize Blizzard windows: the "%" display no longer stays on screen.

6.0.1 - A new look, profiles and buff reminders
================================================
A new look for the whole window and a set of new helpers.

New look
- A banner with the logo across the top, the tabs below it in a browser style;
  the Settings tab is a gear at the right end.
- Every tab has the same list on the left with its emblem on top; no more boxes
  around the parts of a page, fine lines between them instead. Switches instead
  of checkboxes, thin scroll bars, thinner lines; popups get the window's frame.
- Quality of Life, Dungeons & Raids and Hunter Pets have a head with a search.
  Dungeons: names, zones and bosses. Hunter Pets: one search over families,
  abilities and rare tames.
- Talent Trees: larger trees, the preset actions (save, reset, import, export)
  in the list on the left.
- Map buttons in lists are a small map symbol now; the dungeon / raid page keeps
  a real "Map" button.
- Quality of Life: Chat has its own entry in the list.
- Welcome setup: gold arrows on Back / Next. Lists you can remove entries from
  (watched buffs, kept low ranks) show a red cross.
- Logo color: new "Bronze", picked by clicking the logos. The card logo of the
  minimap button collector no longer has dark corners.

Profiles (Settings > Profiles)
- A profile holds the Settings and Quality of Life options and the shown tabs
  with their order; every character picks its own (new characters: Default).
  New, Copy, Rename, Delete, Export / Import as text, or Send to a player who
  has "Receive" switched on (off by default; they are asked first).
- After the update every character starts on "Default". The shown tabs were
  saved per character before and are part of the profile now.

Quality of Life
- Buff reminder (off by default): add your own buffs with a time in seconds;
  a small card shows when one runs low or out - click its icon to cast it
  again. Up to 4 cards, off in combat, "Sleep in cities" keeps it quiet in the
  capitals. Name suggestions while typing.
- Chat > Message history (on by default): arrow up / down in the chat box
  brings back your last 5 messages.
- Short green stats (off by default): long "Equip:" lines become "+1% Hit",
  "+9 Spell Healing" and so on.
- Hide error messages (off by default): no red "Out of range" messages; full
  bags, a full quest log and not enough money are still shown.
- Resize Blizzard windows (off by default): right mouse button + drag; also the
  Looking For Group window can now be moved and resized.
- Arrow color by armor type (off by default): a yellow arrow for upgrades in a
  lighter armor type than your class's best.
- Map Landmarks: Skyborne ley lines and elemental convergences on the world
  map (on for Skyborne, locations from "Skyborne Leyline & Convergence Marker"
  by tr0tsky, MIT).
- "Compare items only with Shift" is now "Disable automatic compare tooltip".

Professions & Armory
- Skill-up chance in % on yellow and green recipes; known recipes show how many
  you can make with the reagents in your bags, e.g. "Copper Rod (2)".
- Gear Planner: the picture of your race behind your character; your own gear
  no longer shows a comparison with itself.
- Dungeon / raid page: a real "Map" button next to Bosses & Loot.

Fixes
- The window could not be closed in combat after a recipe with a Craft button
  was shown.

6.0.0 - Ready for the launch of WoW Forever
==========================================
A fresh start: a welcome setup for everyone, a new logo, one look and many new
helpers. The yellow "!" marks are gone; new things start clean from here.

Welcome & look
- A welcome setup, shown once to everyone: a few pages to switch on Quality of
  Life helpers right away (or skip it). "Recommended settings" switches on what
  OneForAll suggests. /ofa setup or Settings > Window opens it again.
- New logo: the minimap button is a round gold "1", the minimap button
  collector a gold card. Quality of Life > Minimap > "Logo color" picks
  turquoise (default), red, blue, green or violet.
- One look for everyone: the skins are gone, OneForAll always uses the gold
  modern style (an old skin choice is simply ignored).
- New Discord button in the title bar (and in the bug report window). The
  window height grip sits on the bottom edge of the window.

Talent Trees
- Import builds from talentsforever.com and wowforevertalents.com links, or
  from an OneForAll build string; Export shows your build as a short text.
- The game's own tree pictures behind the talents, more room between the
  talents, and talents without a point turn grey when all 51 are spent.

Trainer window (spellbook tab)
- Opens from a tab in the spellbook, like the spellbook's own tabs.
- Weapon skills: what a class can learn and the weapon masters of your faction.
- Class quests: the important quests of your class (pets, totems, forms,
  stances, class items) with your progress, a Chain button and Map pins, for
  the quest givers of your home city.

Professions
- Crafting List: plan what to craft with "+ List"; its own window shows the
  materials against your bags, bank and your other characters, breaks down
  what you can craft yourself and lists what you still need. "Craft" buttons,
  tooltips ("Crafting List: N more needed"), /ofa craft.
- Recipes in framed boxes, a "Craft" button for recipes you can craft.
- Nearest trainers knows the trainers on Zephras Isle.

Gear Planner
- Your own stat weights ("Edit custom weights..." in the spec list).
- A source filter: Bind on Equip, quest rewards, dungeon or raid drops.

Quality of Life
- Own junk list: Alt+right-click an item in your bags; "Sell junk" sells it,
  and it gets a junk coin in the game's bags and in Baganator (also when
  another addon such as RestedXP is Baganator's junk source).
- Hide chat: a button at the chat (on), a key (Key Bindings > OneForAll) and
  "Hide chat after" a quiet time (Never by default).
- Sparkle on herbs & ore (off by default; adapted from Lueur by Armytille, MIT).
- Minimap: square minimap, move the minimap (Shift-drag), hide the OneForAll
  button; the collector also takes MapUtils / D4Lib buttons.
- Move Blizzard windows also moves the newer windows of WoW Forever (world map,
  professions, spellbook, Combined Backpack ...), by their title bar.
- The tooltip of an option shows next to its name.

World Map
- Map Landmarks: Library Books on the map, the Deeprun Tram, the new boats of
  WoW Forever and the airships from Valanaar, with new icons.

Dungeons & Raids
- Plain list headers for quests and keys / attunements, like the boss list.

Fixes
- No more "blocked action" errors in combat from the profession window or the
  craft buttons; many smaller fixes.

5.7.2 - Item compare fixes
------------------------------------------------------------
- Upgrade / downgrade arrows compare the items' own stats only: an enchant on
  the worn item no longer counts.
- Items for other classes only ("Classes: Warlock") no longer get an arrow.

5.7.1 - Remove Fog, AddOns list
------------------------------------------------------------
- Quality of Life > World Map: new option "Remove Fog" (on by default) shows
  the parts of a zone you have not explored yet.
- OneForAll is in the game's AddOns list at the minimap too (handy with ElvUI
  or a hidden minimap button).

5.7.0 - New Quality of Life layout, enchants in the gear planner, set buttons
------------------------------------------------------------
- Quality of Life: groups on the left like Armory and Professions, one group
  at a time with a short description under every option, and a search over
  all settings. "Popups & Alerts" moved here from Settings (with Durability
  warning), "Dungeon map on M" moved to World Map, Quest XP to Quests.
- New option "Brighter colors" (Unit Frames, on): class-colored health bars
  use a plain bright bar instead of the game's dark art.
- Spellbook (P): a book button opens the trainer window (next spells and
  ranks for your class) next to it; it closes with the spellbook. Switch in
  Quality of Life > Spells (on).
- Gear Planner: a small field next to every item that can be enchanted or
  improved (enchants, armor kits, spurs, shield spikes, counterweights,
  scopes, arcanums, shoulder enchants) shows what is on it; a click lists what
  fits, best for your spec first, with where to get it, who knows the recipe,
  a button to the recipe in Professions and the wishlist star.
- Armory: Raid, Dungeon, PvP and Crafted Sets have buttons for their main sets
  and an "Other Sets" list for the rest; sets sorted with the highest level
  first.
- Professions: the Merchant's Favor button shows your Favor (the second box
  is gone); jumping to a recipe scrolls to it also the first time.
- Settings: "Window" moved to the right column.
- Quest sharing no longer posts an emote (option removed).
- New installs also start with Farther camera zoom and Move Blizzard windows.
- New "Noteworthy changes" popup; the "!" marks of 5.6 are gone, new ones
  show what is new in 5.7.

5.6.7 - Gear value fix, wishlist stars in the Armory, new client data
------------------------------------------------------------
- Gear Value: worn items with a random bonus ("of the Eagle" and the like)
  now count with their bonus stats, so items are no longer shown as huge
  upgrades over them. "(replaces ...)" is shown for upgrades only.
- Armory: item sets and reputation rewards have the wishlist star too (far
  right, like everywhere else).
- Armory, Professions and Talent Trees: the left side panel keeps its size in
  a taller window, and the talent points bar stays right under the trees.
- Trainer window: spell list from the new client build (new spells like
  Frost Blast and Arcane Wrath, new ranks, changed levels).
- Talent planner: Mage talents updated to the hotfix of October 20; spell IDs
  of the new talents, so non-English clients match them too.
- Hall of Thanes: boss levels (16).

5.6.6 - Upgrade arrows on quest rewards
------------------------------------------------------------
- Quest rewards: a green arrow on reward and choice items that are an
  upgrade, at the quest giver and in the quest log.
- /ofa questtest opens the quest log at one of your quests with a gear
  reward to check it.

5.6.5 - Upgrade marks and spec choice
------------------------------------------------------------
- Loot roll window: a gold star on wishlist items, a green arrow on upgrades.
- Bags (the game's bags and Baganator): a green arrow on items that are an
  upgrade you can wear now.
- Gear Planner: pick the spec the upgrades are calculated for (default: your
  active spec); druids can also pick Feral (Bear).
- /ofa rolltest shows the loot roll window with an example item.

5.6.4 - Gear Value fixes
------------------------------------------------------------
- Gear Value: spell damage of one school (shadow, fire, frost ...) now
  counts for the specs that use it; staffs and daggers of casters no longer
  count their weapon damage like a wand.
- Rings, trinkets and dual-wield weapons: the tooltip names the worn item
  the upgrade replaces (the weaker of the two).
- Gear Planner: legendary and other quest items in their quality color,
  shorter "lvl 13", the map icon without a frame, "Reset" in the corner.
- Armory > Reputation: click a standing band to fold its rewards.
- Recipes of other OneForAll users: a zone in another client language is no
  longer shown for players inside a dungeon.

5.6.3 - Gear Planner
------------------------------------------------------------
- Armory: new Gear Planner as the first page (the Overview is gone). Your
  character on the left (mouse wheel zooms, drag turns it, right-click an
  item to try it on); click a slot to see upgrades for it from dungeon loot,
  quest rewards of all quests, set pieces, reputation gear and crafted
  items - only what your class and faction can use, in a level range you
  choose ("My lvl" / "All").
- Every item shows how much better it is than what you wear, in %, for
  your talent spec (stat weights from Sharpie's Gear Judge). Item tooltips
  show it too: "OFA" with a green arrow "Upgrade: 30%" or a red arrow
  "Downgrade: 12%" (Quality of Life > Tooltips > Gear Value).
- Wishlist: the star on items in the Gear Planner and in Dungeons & Raids
  (loot and quest rewards). Search over all items.
- Quest rewards are marked with a yellow "!"; the map button shows the quest
  giver, "Chain" opens the whole quest chain (green = done, yellow = in your
  quest log). The dungeon swirl opens the boss that drops an item.
- Recipes of other OneForAll users: players show up right after login and
  stay after a /reload, new players are asked for their recipes directly,
  the channel join and throttled messages are retried, and dropped
  professions disappear. The hidden channel moves to the end of your channel
  list, so /1 is General again. /ofa channel shows the state.
- Fixed: opening another player's profession from a chat link no longer
  marks those recipes as known by you.
- Dungeon maps: the entrance is shown as the dungeon (or raid) swirl.
- Map Landmarks: icons stay above other addons' map icons.
- "Thank players who buff you" thanks after 1 second instead of 3.

5.6.2 - Map Landmarks, talents of the October 15 patch
------------------------------------------------------------
- Fixed: OneForAll wiped the data of "Forever Companion: Discovery Journal"
  when both were installed (same saved variable names from OneForAll's old
  name). OneForAll now saves under its own names; your settings are moved
  over automatically.
- New Quality of Life option "Map Landmarks" (on): icons on the world map for
  dungeon and raid entrances, flight masters, zeppelins and ships with their
  destinations. Click an entrance to open that dungeon in OneForAll,
  Shift-click for a map pin. Each part can be switched off.
- Talent planner updated to the October 15 beta patch (Priest, Shaman, Mage,
  Warlock, Warrior, Druid). Renamed talents are still found.
- "Thank players who buff you" works again: the player who buffed you is
  found even if he is not your target. Only buffs longer than 2 minutes,
  3 seconds later, not in combat and not after a loading screen.
- New install: the most useful Quality of Life helpers start switched on.
  Existing settings are not changed.
- Boss levels and boss/entrance positions on the maps of Ruins of Lordaeron,
  Excavation Site (now level 26-31), City of Dalaran and Hall of Thanes.
- Bug report window: GitHub or CurseForge, with your version, class, level and
  the last errors ready to copy.
- Less work in the background (animations only while something moves, bag
  changes redraw only the open tab), unused graphics removed.
- The minimap button collector is 10 % smaller.
- Noteworthy changes now cover all 5.6 versions and only appear when you come
  from a version before 5.6. The yellow "!" for new options sits left of the
  checkbox and stays for all 5.6 versions.

5.6.1 - Modern skins and low spell ranks
------------------------------------------------------------
- Two new skins: Gold Modern and Dark Silver Modern, with plain frames,
  dividers, buttons and boss rings with rounded corners. The brush button in
  the title bar opens a list of all four skins (also in Settings > Skin).
  This version switches everyone once to Gold Modern - pick another skin any
  time.
- Modern skins: Window opacity in Settings > Window (70-100 %, starts at
  95 %). Only the backgrounds fade, text and pictures stay solid.
- Dark Silver is a little brighter.
- New Quality of Life option "Check low spell ranks" (on): finds spells on
  your action bars that use a lower rank than one you already know and puts
  the highest rank there with one click. After a trainer visit it waits
  until you close the trainer. "Keep" leaves a rank you use on purpose alone.
- Class trainer window: shows everything your class can still learn up to
  level 60. The level bars no longer show an arrow.
- All popups share one look with the addon's own close button; the library
  books popup can be moved.
- A small click sound when you switch tabs.

5.6.0 - Armory and dungeon maps
------------------------------------------------------------
- New Armory tab (replaces General): raid, dungeon, PvP, crafted and world
  sets with class filter, owned pieces (bags, bank, equipped), set bonuses,
  required level and where each piece drops ("Show" opens the boss in
  Dungeons & Raids). Sets that are not in WoW Forever yet are marked. PvP
  includes the rank 14 weapons.
- Reputation rewards of every faction grouped by standing, with your standing
  and the vendor on the map.
- Dungeon maps for all dungeons and raids: boss portraits (click for the
  loot), entrance, zoom and drag. Inside a dungeon the world map key (M) opens
  its map (Settings > Dungeons | Raids). Map layout from Forever Simple World
  Map by Tarolg.
- New tab order (Armory, Dungeons & Raids, Professions, Quality of Life,
  Talent Trees, Library Books, Hunter Pets); the window opens on the tab you
  used last.
- New banners for Armory and Talent Trees.

5.5.1 - combat errors fixed
------------------------------------------------------------
- Fixed Lua errors in combat when nameplates are shown ("secret" values in
  boss portraits and class colours). Class colours no longer touch nameplate
  health bars.
- Event handlers are protected: if something goes wrong, the error is caught
  instead of popping up again and again. /ofa errors lists the caught errors
  (with version and client language) for bug reports.

5.5.0 - raids, trainer spells, minimap buttons
------------------------------------------------------------
- Dungeons & Raids (tab renamed): new Raids view with Barrow Deeps, Hyjal
  Summit and Onyxia's Lair, grouped by size (10 / 20 / 40 players), with
  bosses, known loot, quests and the Onyxia attunement for both factions.
- Key / Attunement tab: switch between Alliance and Horde steps.
- Talent Trees: trainer button (top left) opens the class trainer window:
  spells and ranks you do not know yet for your level and the next levels,
  costs from your trainer visits, quest-taught spells marked, every other
  class selectable.
- Professions overview: Nearest trainers for every profession with a Map
  button; smaller tiles.
- Quality of Life: Collect minimap buttons (bar behind a movable OneForAll
  button, opening to any side, preview picture); the bags full helper's
  "never suggest" list can be edited; new options marked with a yellow "!".
- Thank players who buff you: tooltip explains that friendly nameplates help.
- The minimap button sits on the edge of the minimap again.
- Settings tab scrolls on small windows; scroll bars of Quality of Life and
  Settings sit inside the window; the window is placed on whole pixels.
- Noteworthy changes popup for 5.5.0. New commands: /ofa buttons, /ofa trainer.

5.4.4 - dungeon data from own sources
------------------------------------------------------------
- The first 14 dungeons (Hall of Thanes to Scarlet Monastery: Library) were
  rebuilt from the same sources as all other dungeons: boss and trash loot,
  quest rewards, XP and reputation, quest chains, map pins and entrances.
  Some loot tables are larger now; a few quest values (e.g. XP) follow the
  current Forever beta data.
- Follow-up rewards are shown again (e.g. Hidden Enemies, The Glowing Shard),
  quest items and bags are back in the boss loot.
- DUNGEON_DATA_SOURCES.txt rewritten.

5.4.3 - bug report button
------------------------------------------------------------
- New bug report button in the title bar (next to the skin switch) and
  /ofa bug: shows the link to the issue page on GitHub to copy, together with
  your addon version, class and level.
- Quality of Life tab has its own banner.
- Shorter tooltip for "Compare items only with Shift".

5.4.2 - tooltips, talents and dungeon texts
------------------------------------------------------------
- Quality of Life: new option "Compare items only with Shift" (Tooltips).
  It switches the game setting alwaysCompareItems (on = 0, off = 1).
- Boss loot: the item tooltip opens next to the item name instead of next
  to the drop chance and no longer jumps to the edge of the screen.
- Talents: the rank number (e.g. 2/3) stays readable on mouseover.
- Recipe sharing: when turned off, you do not see other users' recipes
  either; the setting text and the legend say so.
- Dungeons: the first 14 dungeons (Hall of Thanes to Scarlet Monastery:
  Library) got new descriptions, quest notes and boss notes. Quest givers,
  turn-ins and objectives come from the same data as all other dungeons.
  Quest start map pins of these dungeons updated.
- Boss portraits: simpler lookup. A portrait comes from the dungeon data or
  is learned when you target the boss once.
- OneForAll is now licensed under the GPL-3.0 (see LICENSE.txt).

5.4.1 - quest and boss details
------------------------------------------------------------
- Quest details redesigned: chips for level, faction, class and status;
  label rows (starts at with map button, turn in, dungeon, status); framed
  boxes for objective, quest chain, notes and rewards. Same layout in the
  Key tab.
- Boss header shows "Level | creature type | rank" (Elite, Rare, Summoned)
  instead of the loot count. Missing types are learned when you target the
  boss.
- Quality of Life: the right column is flush with the title band.

5.4.0 - all dungeons
------------------------------------------------------------
- Dungeons: all Classic dungeons up to Stratholme now have quests, quest
  chains, quest start map pins, boss loot and trash loot: Scarlet Monastery
  Armory and Cathedral, Razorfen Downs, Uldaman, Zul'Farrak, Maraudon, the
  Sunken Temple, Blackrock Depths, Lower and Upper Blackrock Spire, Dire Maul
  East / West / North, Scholomance and Stratholme.
- New Forever dungeons: The Drowned City (bosses and three Horde quests),
  Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold and Shaper's Terrace
  (location and story; bosses, quests and loot follow once they are known).
- Pictures for all new dungeons; boss portraits work without seeing the
  boss first.
- Boss loot shows the Classic drop chance (Forever can differ).
- Dungeon keys: "Key" column in the dungeon list (green check / red cross)
  and a "Key" tab with every step, its status and a map button (Scarlet
  Monastery, Scholomance, Upper Blackrock Spire, Dire Maul; shortcut keys
  for Blackrock Depths, Stratholme, Gnomeregan and Maraudon).
- Item tooltips: items the beta server does not send yet show name, quality
  and slot instead of "Retrieving item information".
- Boss list without the picture behind the "Bosses" heading.
- Settings: tabs can be moved left / right (per character, "Reset order");
  Dungeon list section rearranged; new option "Highest levels first".
- Quality of Life: preview pictures for Quest loot sparkles, Bags full
  helper and Quest XP on the experience bar (spyglass button).
- Less memory: tabs are built when first opened, dungeon data is no longer
  kept twice, the nearby Library Book check and the quest XP bar create far
  less garbage. New command /ofa mem.
- Map: Hillsbrad Foothills, Un'Goro Crater and Moonglade added.

5.3.0 - bags full helper
------------------------------------------------------------
- New Quality of Life option: Bags full helper - when loot does not fit, it
  shows what you would destroy and what you get, side by side; one click
  destroys the cheapest item and loots (also for quest objects and herbs
  without a loot window). Browse the cheapest items, "never suggest" button,
  /ofa cheapest. Quest items, library books, recipes, set pieces, profession
  tools and items without value are never suggested; items better than grey
  need a second click; loot worth less than everything in your bags shows
  "Not worth picking up".
- New Quality of Life option: Quest loot sparkles.
- Social: own switches for group invites, keyword invites and duels; while
  off, OneForAll does nothing with them.
- Quality of Life tab in three columns (shorter page); the right column is
  no longer cut off.

5.2.0 - Quality of Life
------------------------------------------------------------
- New Quality of Life tab; every helper is off until you switch it on and
  Shift pauses the automations:
  - Loot & vendors: auto loot (game setting), quicker loot, auto repair,
    sell junk.
  - Loot feed: looted items and money float up next to your character
    (minimum quality, money on/off, movable, test button).
  - Quests: accept and turn in automatically (reward choices stay manual).
  - Social: group invites and keyword invites (no one / friends / guild /
    friends & guild / everyone), duel filter, thanks for buffs
    (/ofa thanks shows the last buffs).
  - Tooltips: boss drops, who knows a recipe (you, your other characters,
    guild), the target of players.
  - Interface: farther camera zoom, free bag slots on the backpack, quest XP
    on the experience bar, durability warning, movable Blizzard windows, chat
    font size, copy chat button.
  - Unit frames: class colours for players, raid frame class colours and
    power bars (game settings).
- Professions: favourite recipes (star) and a Favorites list.
- Hunter Pets: no ability popup when your active pet already has the ability.
- Scroll bars hide when there is nothing to scroll.
- Money is shown as gold / silver / copper.

5.1.3 - Dark Silver
------------------------------------------------------------
- The Silver skin is now called Dark Silver.

5.1.2 - silver polish
------------------------------------------------------------
- Silver skin is a bit darker; scroll bars, check boxes, the search box,
  the window title and the resize grip are silver too.
- Sun / moon button next to the close button switches the skin.
- Library Books keep their coloured status markers in the Silver skin.
- Quest rewards without a slot line are centred; shorter profession cards
  ("13 known").

5.1.1 - skin switch fix
------------------------------------------------------------
- Switching the skin no longer causes a "protected function" error; the
  Reload button now reloads the interface.
- General: module cards without the Open button (click the card).

5.1.0 - silver skin
------------------------------------------------------------
- New Silver skin (Settings > Skin): grey frames, buttons and highlights,
  slightly dimmed pictures. Switching reloads the interface.
- Hunter Pets: "Where to tame" shows the 4 beasts closest to your level;
  "Show all" lists every known beast of the family.
- Hunter Pets: no pet ability popups during the taming quest (Taming Rod in
  your bags) or before level 10.
- Dungeons: "-" instead of "0 / 0" when no quest applies to you.
- Mage Scrolls removed completely.

5.0.0 - new look
------------------------------------------------------------
- New design for every tab: ornate gold window frame, title bands with
  emblems and banner art, new buttons and tabs, framed panels, rounded rows
  with gold hover and selection, ornate dividers, small-caps headers.
- New panorama artwork for all 14 dungeons (thumbnails, detail header and
  boss backdrops) and new boss portrait frames.
- Dungeons: sortable list, level bracket bands, faction crests, boss level
  always shown ("?" until a Forever-only boss has been targeted once),
  recipe drops start collapsed.
- Library Books: set bands with per-set counter, gem status markers,
  rewards popup with correct item colours.
- Professions: faster recipe list, search with clear button, gem markers,
  rounded guild / player boxes, Merchant's Favor amount in the navigation.
- Talent Trees: two presets per class with Save and Reset (with
  confirmation), class crests, new talent buttons.
- Hunter Pets: new family page (portrait, diet, role, special trait,
  modifiers, abilities, where to tame) and new ability page.
- General and Settings redesigned; "Only dungeons for my level" and
  "Nearby book alerts" are in the Settings.
- The window stays above other addons' frames; popups show above it.
- Mage Scrolls tab removed for now.

4.19.0 - new dungeons and recipe drops
------------------------------------------------------------
- New dungeons: Razorfen Kraul and Scarlet Monastery: Library (bosses, loot,
  quests, quest chains and map buttons).
- Dungeon loot: bosses list the recipes they can drop, with the yellow / green
  / blue checks; click a recipe to open it in Professions (can be turned off
  in the Settings).
- All recipes: about 600 more recipes now show where they drop or who sells
  them.
- New version notice: a short yellow note in the chat when another OneForAll
  user has a newer version (can be turned off in the Settings).
- The two welcome lines at login are gone.

4.18.6 - zone language
------------------------------------------------------------
- All recipes: the zone of other OneForAll users is shown in your own client
  language (players need 4.18.6 or newer).

4.18.5 - required level
------------------------------------------------------------
- All recipes: the character level needed to use the crafted item is shown
  ("L51" in the list, "Requires level 51" in the details; red if too low).

4.18.4 - rarity bar
------------------------------------------------------------
- All recipes: a coloured bar on each row shows the rarity of the crafted item.

4.18.3 - player line
------------------------------------------------------------
- All recipes: players are shown as "Name, lvl 23 Priest - Zone".

4.18.2 - level and class
------------------------------------------------------------
- All recipes: level and class are shown next to guild members and other
  OneForAll users who know a recipe (other users need 4.18.2 or newer).

4.18.1 - fix known recipes
------------------------------------------------------------
- All recipes: recipes you have not learned yet were sometimes marked as known
  (yellow check). Only learned recipes count now; wrong entries are removed
  automatically. /ofa profscan shows more details.
- All recipes: the list no longer jumps back to the top while you scroll
  (e.g. after a skill-up).

4.18.0 - professions & more
------------------------------------------------------------
- Professions: "All recipes" for every profession (where to learn, skill
  levels, reagents, sources with map buttons), who knows a recipe (guild /
  other OneForAll users online, with zone and Whisper), new Overview and
  Merchant's Favor pages, camping object icons.
- Hunter Pets tab available for every class.
- Shift-click links items and recipes in chat.
- Redesigned Settings page with banner; "Noteworthy changes" popup.
- Many fixes and layout improvements (see the beta entries below).

4.18.0-beta27 - settings banner
------------------------------------------------------------
- Settings: new banner artwork, slightly more compact layout.

4.18.0-beta26 - settings layout
------------------------------------------------------------
- Settings page redesigned: tidy sections with icons and a short description
  under every option; new "Noteworthy changes" button.

4.18.0-beta25 - own character without guild
------------------------------------------------------------
- All recipes: your current character is no longer listed under other
  OneForAll users when it is not in a guild.

4.18.0-beta24 - Hunter Pets for everyone
------------------------------------------------------------
- The Hunter Pets tab is shown for every class (can still be hidden in the
  settings); the pet ability alert stays hunter-only.
- Noteworthy changes: "Open Hunter Pets" for every class.

4.18.0-beta23 - popup text
------------------------------------------------------------
- Noteworthy changes: shorter text.

4.18.0-beta22 - popup for all classes
------------------------------------------------------------
- Noteworthy changes: the Hunter Pets part is shown to every class (marked
  "Hunters only"); the Open button only for hunters.

4.18.0-beta21 - noteworthy changes popup
------------------------------------------------------------
- New "Noteworthy changes" popup after logging in with a new version (once per
  account); /ofa news shows it again.

4.18.0-beta20 - Merchant's Favor page
------------------------------------------------------------
- Professions: Merchant's Favor has its own page in the left menu (your
  Favor, Favor recipes per profession, how to earn Favor). Inside a profession
  the Merchant's Favor tab shows its recipes directly.

4.18.0-beta19 - characters with the same first name
------------------------------------------------------------
- All recipes: characters are told apart by their full name (first name and
  surname from the guild roster), so your own characters that share a first
  name show up with their own recipes (green check).

4.18.0-beta18 - alts fix
------------------------------------------------------------
- All recipes: recipes of your other characters in the guild show the green
  check again (guild names with a surname are matched correctly).

4.18.0-beta17 - not learned professions
------------------------------------------------------------
- All recipes: professions your character has not learned say so; the
  "open your profession window" hint only shows for learned professions.

4.18.0-beta16 - header tweak
------------------------------------------------------------
- All recipes: the "open your profession window" hint sits under the legend.

4.18.0-beta15 - all professions
------------------------------------------------------------
- All recipes now for every profession: Alchemy, Blacksmithing, Enchanting
  (incl. enchants), Engineering, Leatherworking, Tailoring, Cooking and
  First Aid (new in the menu).
- Profession icon next to the recipe list title.
- Overview: "Others" heading; left menu icons no longer overlap the text.

4.18.0-beta14 - professions overview
------------------------------------------------------------
- Professions: new Overview start page with your professions (skill and known
  recipes) and tiles for all professions, Camping Buffs and Merchant's Favor.
- Profession icons in the left menu; Camping Buffs moved to the bottom.
- Camping Buffs: item icons for every camping object (shift-click links it).

4.18.0-beta13 - blue check online only
------------------------------------------------------------
- All recipes: the blue check only shows while another OneForAll user who
  knows the recipe is online; the legend says so.

4.18.0-beta12 - online players
------------------------------------------------------------
- All recipes: other OneForAll users are only listed while they are online.
  "Show offline" only applies to guild members.

4.18.0-beta11 - legend
------------------------------------------------------------
- All recipes: small legend for the check colours; the lists of guild members
  and other players who know a recipe are highlighted.

4.18.0-beta10 - layout tweaks
------------------------------------------------------------
- All recipes: sorted by level from top to bottom; more space above the list
  of players who know a recipe.
- Professions: shorter header; the Merchant's Favor amount is shown in the
  Merchant's Favor tab.
- Settings: dungeon level brackets listed one per row.

4.18.0-beta9 - recipe checks, Favor tabs
------------------------------------------------------------
- All recipes: the yellow / green / blue checks are shown side by side.
- "Show offline" moved next to the list of players who know a recipe.
- Your own character is recognised more reliably (no longer listed).
- Professions: "Merchant's Favor" now holds two tabs, Recipes and Guide.

4.18.0-beta8 - show offline
------------------------------------------------------------
- All recipes: your own character is no longer listed under guild members.
- New "Show offline" option (off by default) to also list guild members and
  players who are offline.

4.18.0-beta7 - who knows a recipe
------------------------------------------------------------
- All recipes: checks show who knows a recipe - yellow = you, green = a guild
  member, blue = another OneForAll user. Recipes are shared over the guild
  channel and a hidden chat channel (can be turned off in the settings). Your
  own characters in the same guild count too. The recipe details list who
  knows it, with their current zone (and whether they are in a raid or
  dungeon) and a Whisper button.
- Removed the "Learnable now" filter.

4.18.0-beta5 - fixes
------------------------------------------------------------
- Fixed a Lua error when shift-clicking items into the chat.
- Item info (names, links, reagent counts) now also works with the newer item
  API of the client.
- All recipes only shows faction-specific recipes (e.g. Faction Banner) for
  your own faction.

4.18.0-beta4 - recipe detection, chat link fix
------------------------------------------------------------
- All recipes: known recipes and skill are now read from the new profession
  window and profession book. /ofa profscan shows what was found.
- Shift-click links now always use the game's own item link, so the message
  is actually sent.

4.18.0-beta3 - Tailoring, chat links
------------------------------------------------------------
- All recipes now also for Tailoring.
- Shift-click links items in chat: dungeon loot, quest rewards, book rewards,
  recipes and reagents.

4.18.0-beta2 - professions menu
------------------------------------------------------------
- Professions: left menu only has Camping Buffs and the professions. Inside a
  profession: "All recipes", "Merchant's Favor" and "Favor guide".
- The selected menu entry and sub-page are clearly highlighted.
- All recipes: reagent names shown; "Learned from" says Vendor (with faction),
  World drop / Drop, Quest reward or Merchant's Favor.

4.18.0-beta1 - all recipes (Alchemy)
------------------------------------------------------------
- Professions: new "All recipes (beta)" section, starting with Alchemy. Every
  recipe from the WoW Forever client data (not only Merchant's Favor): skill
  colors for your current skill, reagents with how many you have, where the
  recipe comes from (trainer, vendor, drop, quest, Favor) with Map buttons.
  Filters All / Missing / Learnable now and a search box. Known recipes are
  read when you open your profession window.

4.17.7 - fix
------------------------------------------------------------
- Fixed a Lua error when a pet ability alert appeared.

4.17.6 - target button
------------------------------------------------------------
- Pet ability alert: "Mark" (raid marking is protected on this client and caused
  an error) is replaced by "Target", which targets the beast. Not available
  while in combat.

4.17.5 - pet alert buttons
------------------------------------------------------------
- Pet ability alert: "Mark" puts a skull on the beast, "Snooze 15 min" pauses
  pet alerts, "Ignore <ability>" excludes the ability. No map/dismiss buttons
  (close with the X).
- Alerts stay open for 20 seconds before closing automatically.

4.17.4 - portrait frames
------------------------------------------------------------
- Boss portraits get a gold frame that runs into a point at the bottom right
  (like the player frame); the large portrait shows the boss level in a badge.
- Hunter Pets: round gold ring for families, action-bar style rounded icon frame for abilities.

4.17.3 - pet alert exceptions
------------------------------------------------------------
- Pet ability alerts: abilities can be excluded. Untick "Alert for this ability"
  in Hunter Pets > Abilities, or click "Ignore <ability>" on the alert itself.
  Cower is excluded by default. Excluded abilities show "(no alert)" in the list.

4.17.2 - round pet portraits
------------------------------------------------------------
- Hunter Pets: the large family and ability portraits are round, like the boss
  portraits.

4.17.1 - layout polish
------------------------------------------------------------
- Boss list: the level line lines up exactly under the boss name.
- Hunter Pets: families and abilities show a large portrait/icon with the name
  next to it.

4.17.0 - dungeon quality of life
------------------------------------------------------------
- Opening the window inside a dungeon jumps straight to that dungeon's bosses
  and loot.
- Boss level shown below the boss name and in the boss header. Levels of
  Forever-only bosses are learned when you target or mouse over them.
- Boss portraits that the game resolved once are saved, so they no longer
  disappear in later sessions.

4.16.4 - abilities list
------------------------------------------------------------
- Hunter Pets > Abilities only lists abilities learned from tameable beasts.
  Pet Trainer skills (Growl, resistances, Great Stamina, ...) are shown on
  each family instead.

4.16.3 - logo centered
------------------------------------------------------------
- Minimap logo: the "1" is now exactly centered.

4.16.2 - bolder logo
------------------------------------------------------------
- Minimap logo: thicker "1" that stays readable at minimap size.

4.16.1 - new logo, settings groups
------------------------------------------------------------
- New minimap button logo (golden "1"); also used as the icon in the addon list.
- Settings: popups and alerts have their own "Popups & alerts" group.

4.16.0 - pet ability alerts
------------------------------------------------------------
- Hunter: alert when a beast nearby (nameplate, target or mouseover) teaches a
  higher ability rank than you know, for an ability your active or stabled pet's
  family can learn. Same popup style as the library book alerts, with a Map
  button. Toggle: Settings > General > "Pet ability alerts (Hunter)".

4.15.0 - your pets
------------------------------------------------------------
- Hunter Pets: the family of your active pet is marked green ("Your pet") and
  selected when you open the tab; the detail view shows its name and level.
- Stabled pets are marked blue ("In stable"). The list is updated whenever you
  open the stable master window.

4.14.2 - pet ability scan fix
------------------------------------------------------------
- Hunter Pets: known ranks are read from the pet spellbook with the client's
  modern spellbook API, so your pet's abilities are marked green. Also scanned
  when you open the tab. /ofa petscan prints what was found.

4.14.1 - quest share fix
------------------------------------------------------------
- Fixed: the quest share window kept reopening in dungeons and ignored the
  "open automatically" setting. It now opens automatically at most once per
  dungeon visit (and again only when a new member joins), never when the option
  is off, and stays closed after you close it. /ofa share still opens it.
- Group members only send their quest status when it actually changes.

4.14.0 - known pet abilities
------------------------------------------------------------
- Hunter Pets: OneForAll reads your known pet ability ranks from the Beast
  Training window (open it once) and from your pet's spellbook. Learned ranks
  are green; knowing a higher rank also marks all lower ranks. The ability list
  shows e.g. "3/8 learned".
- Abilities: each rank is a row you can click to fold out the beasts that teach
  it, instead of one long list.

4.13.2 - fix
------------------------------------------------------------
- Fixed a Lua error when scaling the window with the corner grip.

4.13.1 - clickable section headers
------------------------------------------------------------
- Dungeons (level brackets) and Library Books (sets): click anywhere on the
  header bar to collapse or expand it, not only on the +/- button.

4.13.0 - adjustable window height
------------------------------------------------------------
- New grip in the middle of the bottom edge: drag it to make the window taller
  (lists and detail panes show more rows). The corner grip still scales the
  whole window. The height is saved; /ofa scale resets size, height and position.

4.12.7 - compact quest details
------------------------------------------------------------
- Quest details hide the "Prerequisite" and "Turn in" lines when there is no
  information (the quest chain already shows required steps).

4.12.6 - reward layout
------------------------------------------------------------
- Follow-up rewards and the XP/reputation line under quest rewards are
  left-aligned like the other rewards (they were centered).

4.12.5 - steady tooltip position
------------------------------------------------------------
- Item tooltips open right after the item name (or left of the row if there is
  no room), no matter where the mouse enters the row.

4.12.4 - comparison tooltips
------------------------------------------------------------
- The game's "Equipped" comparison tooltips stay on the same side as the loot
  tooltip (right of the mouse, or left if there is no room), so they no longer
  cover the loot list.

4.12.3 - tooltip position
------------------------------------------------------------
- Item tooltips (boss loot, trash, quest rewards) open next to the mouse instead
  of at the far right edge of the row.

4.12.2 - pet ability fixes
------------------------------------------------------------
- Hunter Pets: Forever-only abilities without a known teaching beast show one
  note instead of repeating it for every rank.
- Fixed missing closing bracket on dungeon beasts, e.g. "Scarlet Monastery (Dungeon)".

4.12.1 - quest chain progress
------------------------------------------------------------
- Dungeon quest list: a quest counts as "In log" while you are on an earlier
  step of its chain and shows the step, e.g. "Chain 1/3".
- Quest chain: the last row is labelled "Dungeon quest" instead of "Current".

4.12.0 - Forever loot, Dalaran quests and Forever pets
------------------------------------------------------------
- Dungeon loot updated from wowtbc.gg (Forever loot tables): The Stockade bosses
  now have their real Forever drops instead of "world drops only"; more drops for
  Excavation Site, Blackfathom Deeps, Shadowfang Keep and Gnomeregan; trash loot
  lists for Stockade, BFD, SFK, Deadmines, Gnomeregan and SM Graveyard; event
  bosses Sever (SFK) and Scorn (SM Graveyard).
- City of Dalaran: 5 quests (A Green Sample, Power Overwhelming, The Grave Knight,
  Source of Power, Opportunistic Education); "Mana Elemental" is Arcanic Enigma.
- New quests: Baron Aquanis (BFD, Horde), In Nightmares (WC, both factions),
  The Test of Righteousness (Paladin, DM/SFK/BFD).
- Class-only dungeon quests (e.g. The Orb of Soran'ruk) are only counted for
  that class.
- Hunter Pets: data switched to WoW Forever (wow-petopia.com/forever). New family
  abilities (e.g. Dismember, Savage Rend, Web, Swipe, Pinch), Demoralizing
  Screech replaces Screech, new trainer passives Faster/Slower Attack, Owls are
  now Birds of Prey, Core Hounds and Foxes added. Every rank shows its effect.
- Dungeons: quests in shared-name chains (e.g. Hidden Enemies) are matched by
  quest ID, so the wrong chain step no longer shows as "In log"; the quest chain
  marks the step you currently have.

4.11.0 - level-30 beta update
------------------------------------------------------------
- Excavation Site: 14 quests (Alliance and Horde, incl. chains and rewards) and
  the first recorded boss drops. Some quest givers are not on Wowhead yet.
- Library Books: the rewards window shows all three reward tiers with the real
  items and tooltips (10 books: necklace, 20: ring, new third tier: bow / shield /
  off-hand). Values updated to the current beta (weaker necklaces, ilvl 35 rings).
- Professions: Merchant's Favor overview redesigned - steps, trade hub and the
  crate reward table fit on one page without the small scroll box.

4.10.5 - talent update (beta build 70170)
------------------------------------------------------------
- Talent trees updated to beta build 1.60.1.70170:
  Druid Feral: new Shifting Power and Improved Shifting Power, King of the Jungle
  removed, Shredding Attacks and Predatory Instincts moved.
  Mage: Hot Streak renamed to Heating Up. Warlock: Soul Harvesting renamed to Soul Harvest.

4.10.4 - Hunter Pets banner
------------------------------------------------------------
- The Hunter Pets tab has its own banner.

4.10.3 - map pin
------------------------------------------------------------
- Map pin is now the plain gold variant and a bit smaller.

4.10.2 - title and map pin
------------------------------------------------------------
- Window title shows "made by Smoergi".
- New, simpler map pin (dark with gold rim) that matches the addon style.

4.10.1 - quest share test
------------------------------------------------------------
- /ofa share test opens the quest share popup with two made-up group members,
  outside a group too. Share only shows a local preview of the emote and fakes
  the replies; nothing is shared or posted.

4.10.0 - Settings tab
------------------------------------------------------------
- New Settings tab (gear icon, far left; the window still opens on General):
  shown tabs, dungeon level brackets to show/hide, welcome message, nearby book
  alerts, quest share popup and emote, window reset.
- Welcome message now also invites feedback on CurseForge; can be turned off.
- Tab checkboxes moved from the General tab to Settings.

4.9.0 - Hunter Pets tab
------------------------------------------------------------
- New tab "Hunter Pets" (shown by default on hunters):
  Families - diet, stat modifiers, learnable abilities and where to tame them;
  Abilities - every rank with pet level, training points and beasts that teach
  it (Map button); Rare Tames - notable rare/unique-looking pets.
- Data: Classic pet rules (no Forever pet changes known so far), compiled from
  wow-petopia.com/classic and Wowhead Classic, spawn points from QuestieDB.

4.8.0 - choose your tabs
------------------------------------------------------------
- Every module has a "Show tab" checkbox (now in the Settings tab). The choice is saved per
  character; hidden tabs disappear from the tab bar.
- Mage Scrolls is shown by default only on mages. /ofa tabs reset restores the
  defaults.

4.7.0 - quest sharing in dungeons
------------------------------------------------------------
- Inside a dungeon, a popup lists your shareable quests of that dungeon that a
  group member does not have yet and can take (level/faction checked). One click
  shares the quest and posts an emote, e.g.
  "Kaelin shares the quest "Crime and Punishment" with Anna (OneForAll addon)".
- The game's replies (accepted, already completed, not eligible, too far ...)
  are shown in the popup; players who completed a quest are not offered again.
- Group members with OneForAll exchange which dungeon quests they completed.
- /ofa share opens the popup manually; /ofa share off|on and
  /ofa share emote off|on change the settings (also as checkboxes in the popup).

4.6.3 - boss list width
------------------------------------------------------------
- Boss list now has the same width as the quest list, so switching between
  Bosses & Loot and Quests keeps the layout steady.

4.6.2 - dungeon art and boss list
------------------------------------------------------------
- Simpler thumbnails for Excavation Site, City of Dalaran, Gnomeregan and
  SM: Graveyard (closer to the style of the original dungeon images).
- Wider boss list in the dungeon view.

4.6.1 - talent tooltips
------------------------------------------------------------
- Talent tooltips show the description on the first hover: if the client has
  not loaded the talent's spell data yet, it is loaded and the tooltip redrawn.

4.6.0 - language-independent talent planner
------------------------------------------------------------
- Talent planner matches client talents by spell ID (new TalentSpellIDs.lua,
  read from build 70124 with /ofa talentdump) and only falls back to names.
  It now uses the fixed layouts on German, French, Spanish and other clients too.
- All 466 reference talents of the 9 classes were confirmed against the client.

4.5.1 - talent dump
------------------------------------------------------------
- New command /ofa talentdump: saves node, entry and spell IDs of all talents of
  all classes (preparation for a language-independent talent planner).

4.5.0 - scalable window
------------------------------------------------------------
- The main window can be resized with the grip in the bottom-right corner
  (60-140 %). Size and position are remembered; /ofa scale resets them,
  /ofa scale 80 sets a size directly.
- Four Forever enchanting recipes now require skill 300 (Classic cap).

4.4.1 - dungeon list polish
------------------------------------------------------------
- Zone column and dungeon header show only the zone; coordinates are left to
  the Map button.
- Boss loot tooltips refresh automatically once the client has loaded the item
  (no more stuck "Retrieving item information").
- Stockade bosses without own loot say so; Kam's Walking Stick added.
- City of Dalaran bosses use fixed model IDs for their portraits.

4.4.0 - dungeons up to level 38
------------------------------------------------------------
- New dungeons: The Stockade, Gnomeregan, Scarlet Monastery: Graveyard (Forever
  quests and boss loot from Wowhead Forever), Excavation Site: Wetlands and City of
  Dalaran (boss lists only - loot and quests are not published yet).
- Dungeon list is grouped into collapsible level brackets like Library Books,
  with an "Only dungeons for my level" filter and level colors for your character.
- Level ranges now use the WoW Forever recommended ranges for all dungeons.
- Quest chains: optional lead-in quests are shown as "Optional" and no longer
  block a quest. Fixed Researching the Corruption, Returning the Lost Satchel,
  Allegiance to the Old Gods and Destruction in Deadmines (which blocked itself).
- Gnomeregan Horde quests count for Horde characters.
- Dungeon data split into one file per dungeon.

4.3.1 - talent data, per-character books, map pin check
------------------------------------------------------------
- Talent planner: all 9 classes now use fixed layouts from talentsforever.com
  (build 1.60.1.70009) for tree, row, column and prerequisites instead of guessing
  them from client coordinates. The client still provides icons, tooltips and IDs.
  If client talents are missing from the data, the footer says so; if nothing
  matches (e.g. a localized client), the old estimated layout is used.
- Talent planner: same-row prerequisites are drawn correctly; trees that use only
  three columns are centered; connection lines are reused instead of recreated.
- Library Books: turn-ins, manual marks and the bank scan are now stored per
  character. Existing turn-ins/marks move to the first character that logs in;
  the bank status of each character is rebuilt on its next bank visit.
- Minimap button uses the standard LibDBIcon size, matching other buttons.
- Talent trees: equal horizontal and vertical spacing; class list moved down.
- Removed the caption text from all banners and the profession-data status line.
- Map pins: all dungeon quest starts re-checked against Wowhead (Wilder
  Thistlenettle and Shoni used retail coordinates, "The Glowing Shard" pointed to
  Thunder Bluff, several small corrections); added Destruction in Deadmines.
  Ruins of Lordaeron entrance now uses the Undercity map.
- New command /ofa where.

4.2.0 - UI split into modules
-----------------------------
- The 2,400-line UI.lua is split into one file per tab under UI/ plus shared
  widgets and the main window. No visible changes in game.
- Tabs register themselves; the tab bar is built from that registry.

4.1.2 - code cleanup / bug fixes
--------------------------------
- Fixed: Redridge Mountains was shown as "Contested" (territory table held a map ID).
- Fixed: the golden world-map pin stayed visible when browsing to another zone.
  It is now only shown on the map it was placed on.
- Fixed: the "Quests x / y" column in the dungeon list was only calculated once
  per session. It now updates whenever the list is shown; quest states in the
  dungeon detail view also refresh when the window is reopened.
- Fixed: Blackfathom Deeps "Map" button on non-English clients (added explicit
  map IDs for Ashenvale and other starting zones/cities instead of relying on
  English zone-name matching).
- Performance: UI rows are now created once and reused. Previously every click
  in Dungeons, Professions and Camping Buffs created a new set of frames that
  WoW can never free, so memory kept growing the longer the window was used.
- Performance: the window no longer refreshes itself on bag updates while closed.
- Talent planner: plans are now saved per class (SavedVariables) and survive
  /reload and logout. Removed a duplicate preview call per click.
- Removed dead code: merchant recipe scanning (all 310 recipes ship with
  embedded IDs), unused helper functions and variables.

3.2.0 - Talent Trees data note
------------------------------
Tree structure, row gating and prerequisite behavior are cross-checked against talentsforever.com, whose published JSON is sourced from the WoW Forever beta client. Live client APIs remain the primary runtime source for talent icons and tooltips.

3.1.3
-----
- Reworked Talent Tree buttons to use a Blizzard-style Quickslot frame with rounded/dark corners, inset icons and a subtle shadow/depth effect.
- Increased talent icon breathing room while preserving the four-column planner layout.
- Updated prerequisite connection placement for the new button geometry.
- Fixed the Hunter tree splitter to prefer client-provided tree/subtree membership instead of incorrectly treating local talent X coordinates as three specialization columns.
- Added safer fallback grouping when a class exposes more than three client tree groups.

3.1.2
-----
- Talent rows now unlock in 5-point steps and unavailable talents are visibly greyed out.
- Planner level now follows spent talent points: first point = level 10, up to level 60 at 51 points.
- Added visible prerequisite connection lines using the live client talent graph; linked talents require their prerequisite at full rank.
- Prevented point removal when it would invalidate a lower-row or dependent talent.
- Centered the per-tree point summary in the footer, moved the Left + / Right - hint to the right edge, and removed the redundant Total value.

3.1.1
-----
- Enlarged and rebuilt the golden world-map marker and removed the old glow layer that could render as a dark edge.
- Reworked Talent Trees into a compact four-column grid per specialization to reduce excess spacing.
- Added collision handling for malformed/duplicate client talent coordinates, including Hunter/Priest fallbacks.
- Fixed planner interaction so left-click adds ranks and right-click removes ranks without depending on the client accepting a synthetic preview loadout.
- Replaced the stretched Quickslot overlay with clean 1px borders and cropped talent textures to remove the inner dark rectangle effect.
- Kept the planner-only safety model: no real character talents are changed.

2.9.0 - visual preview
----------------------
- Bundled lightweight dungeon artwork thumbnails for the starter-dungeon list and detail headers.
- Decorative beta-content art strip on the General page.
- Profession icons in Camping Buffs headers.
All bundled artwork is stored locally in OneForAll/Assets; no external addon is required.

2.8.4 - dungeon quality pass
----------------------------
- Rebuilt the embedded dungeon boss/loot and quest/reward data.
- Boss loot and quest rewards now use explicit item IDs wherever provided by that data set.
- Dungeon overview now mirrors Library Books: Dungeon, Level, Territory, Zone / Coordinates, Quests, Actions.
- Quest list owns its own scroll position; selecting a quest no longer jumps the list to the top.
- Quest details now include objective, turn-in, notes, item rewards and follow-up reward items when present.

2.7.0
-----
Completed the starter-dungeon boss loot tables used by the Dungeon browser.

Highlights:
- Ragefire Chasm: completed Taragaman and Jergosh loot sets.
- The Deadmines: completed the main boss loot sets, split Sneed and Sneed's Shredder, and added Miner Johnson.
- Wailing Caverns: completed the listed boss and rare loot sets.
- Shadowfang Keep: completed the main boss loot sets and added Deathsworn Captain.
- Blackfathom Deeps: completed the listed boss loot sets and added Lorgus Jett.
- Boss detail pane now shows the number of known loot items for the selected boss.

Dungeon data is beta information and can change during WoW Forever testing.

Version 2.7.0 data/UI follow-up
-------------------------------
- Re-audited starter-dungeon boss loot against current Forever beta/community records.
- Corrected Wailing Caverns and Blackfathom Deeps loot counts where older rows were incomplete or over-inclusive.
- Dungeon quest rewards now use the actual item-quality color reported by the client instead of a hard-coded green label.
- Mage Comprehension scroll hover text now uses the native item tooltip where possible and appends requirements and deciphering guidance.
- Added a Camping Buffs page under Professions with profession-related camping objects, skill requirements, effects and reagents.
- The General page always shows the current addon version from the TOC metadata.


2.7.0 highlights:
- Dungeon overview now uses a compact Library Books-style table with Map buttons.
- Dungeon quests can be filtered by Alliance or Horde and use a boss-style master/detail layout.
- Expanded current-known boss loot and quest rewards.
- Mage scroll tooltips explain Comprehension and deciphering.
- Camping Buffs include gathering and secondary professions such as Fishing and First Aid.

2.5.1
-----
Added a Dungeons tab focused on the early Forever beta dungeon bracket.
Included: The Hall of Thanes, Ragefire Chasm, Ruins of Lordaeron, The Deadmines,
Wailing Caverns, Shadowfang Keep and Blackfathom Deeps.

Each dungeon has:
- level range and faction/area context
- boss list
- current-known / beta loot list
- quest list with required level, faction/class restrictions, pickup location,
  prerequisites and notable rewards where verified
- automatic highlight when a listed quest is currently in your quest log

Dungeon and loot data is beta information and may change during WoW Forever testing.

2.4.0
-----
- Library Books tracker with bag/bank state, confirmed turn-ins, map markers and nearby alerts.
- Mage Comprehension scroll overview.
- Merchant's Favor overview and profession recipe browser with embedded WoW Forever
  recipe IDs, craft spell IDs, crafted item IDs, reagent IDs and enchant metadata.
