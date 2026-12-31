# OneForAll API (version 1)

Other addons can add pages to the OneForAll window (their own, or a settings page drawn in OneForAll's look), put an element on
its info bar, read some of its data and options, and hear about a few things that happen in it.
Everything goes through the global table `OneForAll_API`. It is the only part of OneForAll other addons may rely on;
all other tables and functions of OneForAll are private and can change with any version.

Version 1 is only ever extended. Check `OneForAll_API.version` before you use something newer.

## Setup

In your `.toc`:

    ## OptionalDeps: OneForAll

OneForAll then loads before your addon and `OneForAll_API` exists while your files load.
Always check that it is there - your addon should still work when OneForAll is switched off.

    local api = OneForAll_API
    if not (api and api.version >= 1) then return end

## A page in the "3rd party plugins" tab

    local ok, err = api.RegisterPanel({
      addon  = "MyAddon",          -- the name of your addon (shown to the player)
      key    = "myaddon_main",     -- unique, 1 - 40 letters, digits or _
      label  = "My Addon",         -- the name on the page's card in the list, 1 - 40 characters
      desc   = "What this page is for.",   -- optional: one line for the card's tooltip, up to 120 characters
      icon   = "Interface\\Icons\\INV_Misc_Book_09",   -- optional: a texture path or file ID
      create = function(panel)     -- builds your page; called once, the first time the player opens it
        local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -16)
        title:SetText("Hello from My Addon")
      end,
    })

- Returns `true`, or `false` and a text that says what is wrong.
- `panel` is an empty frame that fills the page area right of the list. Put your own frames into it; use its
  `OnShow` / `OnHide` scripts if you want to refresh when the player opens your page. Do not anchor anything to
  other OneForAll frames and do not change `panel`'s own points or parent.
- Your page lives in the tab with the jigsaw symbol at the right end of the tab bar. A plugin cannot add a tab of its own.
  Each page gets a small card in the list on the left (icon, label, your addon's name). One addon can register several pages.
- If `create` raises an error, the page shows a short note with your addon's name and the error goes to the normal
  error handler (BugSack and friends) with your own stack.
- The OneForAll window is not a secure frame and can be opened in combat: do not put secure / protected frames on your page.

To open the window on your page (from a slash command, a minimap button ...):

    api.OpenPanel("myaddon_main")   -- false when the key is not registered

## A settings page in OneForAll's look

Instead of `create`, hand in `settings`: a list of rows. OneForAll draws them like its own Quality of Life options (switch, name,
a grey line below, the control on the right) - you only describe them. Your values stay yours: every row has a `get` and a `set`,
and you keep the values in your own SavedVariables.

    api.RegisterPanel({
      addon = "MyAddon", key = "myaddon_settings", label = "My Addon", icon = "Interface\\Icons\\INV_Misc_Gear_01",
      desc = "Settings of My Addon.",      -- also the grey line under the page's title
      settings = {
        { type = "heading", text = "General" },
        { type = "text", text = "A paragraph of plain text, up to 600 characters." },
        { type = "toggle", label = "Enable", desc = "One short grey line.", tooltip = "A longer text for the tooltip.",
          get = function() return MyDB.enabled end, set = function(value) MyDB.enabled = value end },
        { type = "slider", label = "Size", min = 50, max = 150, step = 5, format = "%d %%", indent = true,
          enabled = function() return MyDB.enabled end,
          get = function() return MyDB.size end, set = function(value) MyDB.size = value end },
        { type = "dropdown", label = "Corner", values = { { "tl", "Top left" }, { "br", "Bottom right" } },
          get = function() return MyDB.corner end, set = function(value) MyDB.corner = value end },
        { type = "color", label = "Colour",
          get = function() return MyDB.r, MyDB.g, MyDB.b end, set = function(r, g, b) MyDB.r, MyDB.g, MyDB.b = r, g, b end },
        { type = "button", label = "Reset", text = "Reset", onClick = function() MyAddon:Reset() end },
        { type = "custom", height = 120, create = function(frame) --[[ your own frames, as on a page of your own ]] end },
      },
    })

    api.RefreshPanel("myaddon_settings")   -- the rows read their values again (after you changed one outside the page)

- Row types: `heading` (text), `text` (text), `toggle`, `slider` (min, max, step = 1, format = optional `string.format` pattern),
  `dropdown` (values = up to 40 `{ value, text }`; value = a string, number or boolean), `color` (three numbers 0 - 1), `button`
  (text = the button's text, onClick), `custom` (height 20 - 600, create(frame)).
- Every row except heading / text / custom: `label` (up to 60 characters), optional `desc` (120), `tooltip` (400), `indent = true`
  (a sub-option) and `enabled = function() return true / false end` (a row that is off is pale and takes no clicks).
- After a toggle, drop-down or button every row reads its value again, so rows that depend on another follow. `get` is also called
  whenever the page is shown.
- Up to 200 rows per page; one addon can register several pages. `RegisterPanel` returns `false` and the reason when a row is wrong
  ("settings[4]: get: function() returning the value").
- Your functions run fenced: an error goes to the normal error handler with your own stack and the page keeps working.
- The look of the rows is OneForAll's and can change with any version; do not reach for the frames behind them.

## An element on the info bar

The info bar already shows every LibDataBroker object ("Other addons" in its right-click menu). If your addon has one,
you need nothing else. Without LibDataBroker:

    api.RegisterInfoBarElement({
      addon   = "MyAddon",
      key     = "myaddon_count",                          -- unique, 1 - 40 letters, digits or _
      label   = "My counter",                             -- name in the menu
      icon    = "Interface\\Icons\\INV_Misc_Coin_01",     -- optional
      text    = function() return tostring(MyAddon.count) end,   -- optional when there is an icon
      tooltip = function(tooltip) tooltip:AddLine("My counter") end,   -- optional
      onClick = function(frame, button) MyAddon:Toggle() end,          -- optional; gets every click on the element
      menu    = function()                                             -- optional: your own right-click menu
        return {
          { text = "My Addon", header = true },
          { text = "Show window", checked = MyAddon.shown, onClick = function() MyAddon:Toggle() end },
          { text = "Reset", onClick = function() MyAddon:Reset() end },
        }
      end,
    })

    api.RefreshInfoBarElement("myaddon_count")   -- call it when your text changed

- The player decides whether the element is shown (info bar > right-click > Other addons).
- `text` is only called when you ask for a refresh or the bar is drawn anew - there is no timer. Refreshes are gathered
  (about 0.2 s) and nothing is drawn while the bar is folded up.
- With `menu`, a right-click opens your entries in OneForAll's drop-down (asked for at every opening; up to 30 entries of
  `{ text, checked, header, onClick }`) and is not passed to `onClick`; all other clicks still are.

## OneForAll's options (read only)

    api.GetOption("infoBar")            -- the value of one of OneForAll's Quality of Life options
    api.OnOptionChanged("infoBar", function(value, key) ... end)   -- called when the player changes it; true, or false and why

- Only plain values (switches, sizes, choices): a list or colour of the player is never handed out.
- `nil` means: a switch the player never touched and that is off by default - or a name OneForAll does not know. Treat `nil` as off.
- The names are OneForAll's internal ones ("infoBar", "autoRepair", "sellJunk", "mapLandmarks" ...). There is no list of them, and
  they can be added, renamed or removed with any version.
- Options are the player's: there is no way to set one through the API.

## Events

    api.On("WISHLIST_CHANGED", function(itemID, onList) ... end)   -- true, or false and why

| Event | Arguments | When |
|---|---|---|
| `WISHLIST_CHANGED` | itemID, onList (true / false) | the player put an item on this character's wishlist or took it off |
| `PANEL_OPENED` | tab | a tab of the OneForAll window became visible (the window opened, or the player changed the tab) |
| `PANEL_CLOSED` | tab | that tab is no longer visible |
| `BOOK_ALERT_SHOWN` | name, zone, x, y | the "Library Book nearby" popup was shown |
| `CRAFTING_LIST_CHANGED` | - | recipes or amounts on the player's Crafting List changed (since 6.24.0) |
| `GEAR_SPEC_CHANGED` | - | what `GetGearSpec` returns changed: spec, profile, weights, talents, level (since 6.24.0) |
| `UPGRADES_CHANGED` | - | `IsUpgrade` / `IsInGearSet` may answer differently now: ask again for what you show (since 6.24.0) |

- `tab` is one of `api.GetTabs()` ("armory", "dungeons", "professions", "qol", "talents", "books", "pets", "plugins", "settings",
  "community").
- The three events without arguments are gathered: several changes at once give one message about 0.2 s later.
- Events carry plain values, never frames. There is no way to unregister; register once when your addon loads.

## Actions

    api.OpenTab("dungeons")             -- opens the OneForAll window on one of its own tabs; false for an unknown name
    api.GetTabs()                       -- the tab names, sorted
    api.OpenDungeon("Scholomance")      -- opens that dungeon's page (English name); false when OneForAll does not have it
    api.ToggleWindow()                  -- opens / closes the OneForAll window, like its minimap button
    api.IsWindowShown()

## Data (read only)

The BiS lists and the recipe database OneForAll ships with. Every call returns a fresh table of your own - change it as you
like, OneForAll's data stays untouched. Read the data at run time through these functions; please do not copy it into your
addon's files (the BiS lists come from wowtbc.gg, recipe sources partly from QuestieDB - see THIRD_PARTY_LICENSES.txt).
Nothing personal is available here (no known recipes, characters, gold or wishlists); what the player set up for the character he plays
is in the next section.

    api.GetBisSpecs("DRUID")              -- { "Balance", "Feral DPS", "Feral Tank", "Restoration" }; nil for an unknown class
    api.GetBisList("DRUID", "Balance")    -- { head = { itemID, itemID, ... }, neck = { ... }, ... }; the first ID is the BiS pick
    api.GetBisRank(18350)                 -- { { class = "DRUID", spec = "Balance", slot = "back", rank = 2 }, ... }; {} when nobody

- Class tokens as `UnitClass` returns them second ("WARRIOR", "DRUID" ...); spec names as `GetBisSpecs` gives them.
- Slots: head, neck, shoulder, back, chest, wrist, hands, waist, legs, feet, finger1, finger2, trinket1, trinket2, weapon,
  offhand, ranged.
- An optional last argument names the list: "preraid" (the default) or "t1" (the first raid tier, since OneForAll 6.16.0).

    api.GetProfessions()                  -- { "Alchemy", "Blacksmithing", "Cooking", "Enchanting", ... }
    api.GetRecipes("Alchemy")             -- every recipe of the profession; nil for an unknown profession
    api.GetRecipe(spellID)                -- one recipe; nil when OneForAll does not have it

A recipe:

    {
      profession = "Alchemy", spellID = 1245250, name = "Elixir of Minor Force",
      itemID = 247755,          -- the crafted item (nil for most enchants)
      count = 1,                -- how many one craft makes
      quality = 1, category = "Elixirs",
      learnedAt = 1,            -- skill needed to learn it (nil = unknown); learnedAtEstimated = true when it is our estimate
      yellow = 10, green = 12, grey = 15,
      reagents = { { itemID = 765, count = 1, name = "Silverleaf" }, ... },
      recipeItemID = nil, recipeItemName = nil,   -- the recipe item that teaches it, if there is one
      knownFromStart = true,
    }

- Names are English (the data's own names). `GetRecipes` builds a few hundred small tables: call it once and keep the result.

Where to get a reagent (since OneForAll 6.23.0):

    api.GetReagentSources(765)            -- vendors, mobs, herbs / veins of a profession reagent; nil when OneForAll has nothing for it

    {
      itemID = 765,
      vendors = { { npcID = 1313, name = "Maria Lumere", mapID = 1453, x = 46.6, y = 78.5, side = "Alliance", instance = nil }, ... },
      drops = { { npcID = 94, name = "Defias Cutpurse", mapID = 1429, x = 41.2, y = 80.1, instance = nil }, ... },
      dropCount = 0,            -- how many different mobs drop it; can be far more than drops lists
      object = "Silverleaf",    -- the herb, vein or fishing school it comes from (nil = none)
      spots = { { mapID = 1411, x = 51.8, y = 44.4, instance = nil }, ... },   -- where the object is found, most spots first, up to 3
    }

- `vendors`, `drops` and `spots` are always tables, empty when there is nothing. The numbers above only show the format.
- `mapID` is the game's uiMapID, `x` / `y` are 0 - 100. With `instance` (its English name) the source is inside that dungeon or raid and
  the spot is the entrance.
- `side` is "Alliance" or "Horde"; nil = sells to both.
- `drops` holds up to 2 mobs per zone (lowest level first), not every mob. There are no drop chances. For herbs, ore and gems from veins
  the mobs that drop them too are left out. When several objects hold an item, `object` and `spots` name one: the most
  common, for veins the easiest to mine.
- Skinning, fishing in open water, disenchanting and smelting are never reported, also not when a table comes back: Rugged Leather gives
  only its vendor. So an answer is "places we know", never "the only ways". Most leather, bars, fish and enchanting materials return nil.
  What a player can craft is in `GetRecipes`.
- The data comes from QuestieDB (GPL-3): ask for it at run time, please do not copy it into your addon's files.

Where the recipe item of a recipe comes from (since OneForAll 6.24.0):

    api.GetRecipeSources(5244)            -- by the recipe's spellID; nil when OneForAll does not have the recipe

    {
      recipeItemID = 5083,      -- nil when no item teaches it
      vendors = { { npcID = 66, name = "Tharynn Bouden", zone = "Elwynn Forest", mapID = 1429, x = 41.8, y = 67.2, side = "Alliance" }, ... },
      quests = { { questID = 769, name = "Kodo Hide Bag" }, ... },   -- quests that reward it
      dropCount = 0,            -- how many different mobs drop it
      worldDrop = false,        -- a world drop whose mobs we do not know
      object = false,           -- found in an object in the world
      container = nil,          -- the name of the item it is found in
      fishing = false,
      craftedWith = nil,        -- the profession that makes the recipe item
      reputation = false,       -- needs a reputation
      favor = false,            -- bought with Merchant's Favor
      trainer = false,          -- taught by the profession trainer
    }

- The values above only show the format. `mapID`, `x` and `y` can be nil (a vendor without a fixed place).
- `vendors` and `quests` are always tables, empty when there is nothing. `side` is "Alliance" or "Horde"; nil = sells to both.
- Like the reagent sources: "places we know", never "the only ways". Ask at run time, please do not copy the data.

## The player's own setup (read only, since OneForAll 6.24.0)

For the character that is played. There is no way to change any of it through the API.

    api.GetCraftingList()                 -- the recipes on the Crafting List in its order; {} when it is empty

    { { spellID = 2329, profession = "Alchemy", name = "Elixir of Minor Strength", itemID = 2454, count = 5, crafts = 5,
        reagents = { { itemID = 2449, count = 1, name = "Earthroot" }, ... } }, ... }

- `count` is how many items the player wants, `crafts` how often the recipe has to be made for that; `reagents` are for ONE craft.
- Smelting is there too, with `profession = "Mining"` (`GetRecipe` does not have it). The list is one for the whole account.

    api.GetGearSpec()                     -- the spec and stat weights the Gear Value works with; nil when there are none

    {
      class = "DRUID", level = 42,
      spec = "Feral (Cat)",     -- English name; nil without talents
      source = "spec",          -- "spec" = OneForAll's weights, "custom" = the player's own, "pawn" = a Pawn scale
      profile = nil,            -- the name of the own profile or Pawn scale
      chosen = false,           -- true when the player picked it himself, false = follows the talents
      weights = { agility = 1.6, strength = 2.1, attackPower = 1, ... },   -- a copy, at the player's level; a stat not listed does not count
    }

- Stats: strength, agility, stamina, intellect, spirit, attackPower, rangedAttackPower, feralAttackPower, mainHandDPS, offHandDPS,
  mainHandSpeed, offHandSpeed, rangedDPS, weaponSkill, hit, crit, haste, expertise, spellPenetration, spellPower, healing, manaPer5,
  armor, defense, dodge, parry, block, blockValue, fireDamage, frostDamage, shadowDamage, arcaneDamage, natureDamage, holyDamage, health,
  healthPer5, mana. hit, crit, haste, dodge, parry, block and weaponSkill are per 1 %, expertise and
  defense per point (not per rating). OneForAll also gives slow weapons a small bonus that is no weight and not listed here.
- The weights only compare with each other: a spec's numbers say nothing about another spec's. The numbers above only show the format.
- `nil` also right after the login (`GEAR_SPEC_CHANGED` comes once when it can be asked) and while the Gear Planner plans for another
  character (the event tells when that ends).

    local up, kind = api.IsUpgrade(itemID, itemLink)   -- as the arrow in the bags; give the link too (random stats are only in it)
    local texture, wide = api.GetUpgradeArrow(kind)    -- its picture; wide = two arrows, twice as wide as high
    api.IsInGearSet(itemLink)                          -- true when it is in one of the character's gear sets or picked as riding gear

- `IsUpgrade`: `true` and the kind; `false` = no upgrade, not usable or not at this level, the player switched "Gear Value" off, or
  the Gear Planner plans for another character; `nil` = not known yet (right after the login, or the game has no data for the item or
  the one worn there): ask again after `GET_ITEM_INFO_RECEIVED` and `UPGRADES_CHANGED`.
- `UPGRADES_CHANGED` can also come when no answer changed (after every change of the bags).
- Kinds: "up" (green), "lighter" (yellow: a lighter armour type, an option of the player), "spec" (blue: for another spec with a gear
  set), "both" (green and blue), "lighterBoth" (yellow and blue). New kinds may come: `GetUpgradeArrow` returns nil for one it does not know.

## Other

    api.GetVersion()   -- OneForAll's version, e.g. "6.10.0"
    api.GetLanguage()  -- the language OneForAll shows its texts in: "enUS", "deDE", "frFR", "esES" or "ptBR" (since 6.17.0);
                       -- the player changes it in OneForAll's settings, a change needs a /reload

## What stays private

Everything that is not on this page: OneForAll's tables (also the ones you can reach), its frames and widgets, its saved variables
(`OneForAllDB`, `OneForAllCharDB`) and its functions. Please do not write into them, hook or replace them - they change without
notice, and an addon that does so will break with an update. Keep your settings in your own SavedVariables. If something is
missing here, ask for it in the OneForAll Discord: #api-request under "3rd PARTY".

OneForAll is licensed under GPL-3.0-or-later. Questions: #talk, wishes for the API: #api-request, finished plugins: #integrations - all in
the OneForAll Discord under "3rd PARTY".
