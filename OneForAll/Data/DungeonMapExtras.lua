local _, FLT = ...

-- Hand-made additions to Data/DungeonMaps.lua (that file is generated; these stay when it is built again).
-- Read off another addon's map pictures in the user's screenshots (user 20.11.2026 23:45: "vielleicht kannst du mit den bildern
-- was anfangen und den eingang oder einen boss noch eintragen"): only the positions (game facts anyone can see in the game),
-- converted to our canvas yards by fitting its map onto ours with the bosses both show (Alcaz Prison about 2 yards, Sunken
-- Temple about 8, The Drowned City and Krol'dok about 60 - that map is drawn by hand). A position seen in the game wins.
-- roomMask = { file, u1, v1, u2, v2 } a soft mask (Assets\Maps\<file>) over the ROOM pictures too, so only what lies inside it shows
-- on black (6.6.0-beta8).
-- bosses = { [our boss name] = { u, v } } moves a boss pin of Data/DungeonMaps.lua (6.6.0-beta7: seen in the game by the user).
-- entrance = { u, v }; marks = { { text, u, v, title, tip } } - a plain number on the map (no symbol), title / tip are English
-- texts translated where shown.
local function N(t) return t end -- (marks an English text for tools/locale/extract.py)
local EXTRA = {
  ["Alcaz Prison"] = { entrance = { 14218.6, 25863.7 } },
  ["The Drowned City"] = { entrance = { 14886.1, 30352 } },
  ["Krol'dok Stronghold"] = { entrance = { 20696, 24736.5 } },
  -- the user's screenshot 30.11.2026 15:44 ("bei black fathom deeps ist ein boss falsch ... mit einem X markiert"): west of Baron Aquanis
  ["Blackfathom Deeps"] = { bosses = { ["Lorgus Jett"] = { 17055, 17830 } } },
  -- the user's screenshot 30.11.2026 21:47 ("ich steh am dungeon eingang"): our own position arrow there, west of the Unstable Sentinel
  ["City of Dalaran"] = { entrance = { 16696, 16740 } },
  -- user 30.11.2026 15:57 "razorfen kraul hat immer noch eine andere karte als alle anderen ... braune flaeche und die ist auch noch schief"
  -- (its room pictures are filled to the edge with flat ground and turned 137 degrees): a mask of the bramble area, made from the room
  -- pictures themselves (flat ground = little texture; tools/dungeon-maps/roommask.py), like Razorfen Downs
  ["Razorfen Kraul"] = { roomMask = { "47_mask.tga", 14913.9, 14709.1, 15809.3, 15250.5 } },
  -- the six Atal'ai statues around Atal'alarion's pit, in the order they must be used (1 south, 2 north, 3 south-west,
  -- 4 south-east, 5 north-west, 6 north-east)
  ["The Temple of Atal'Hakkar"] = { marks = {
    { "1", 16971.1, 17586.8 }, { "2", 16961.7, 17459.9 }, { "3", 16915.7, 17560 },
    { "4", 17022, 17552.1 }, { "5", 16911.2, 17498.8 }, { "6", 17017.4, 17491 },
    title = N"Atal'ai statue %s", tip = N"Use the six statues in this order (1 to 6) to summon Atal'alarion." } },
}
for name, e in pairs(EXTRA) do
  local m = FLT.DUNGEON_MAPS and FLT.DUNGEON_MAPS[name]
  if m then
    if e.entrance and not m.entrance then m.entrance = e.entrance end
    if e.marks then m.marks = e.marks end
    if e.roomMask then m.roomMask = e.roomMask end
    for _, b in ipairs(e.bosses and m.bosses or {}) do
      local at = e.bosses[b[1]]
      if at then b[2], b[3] = at[1], at[2] end
    end
  end
end

-- Set floors (6.6.0-beta16, user 30.11.2026: "ebenen funktionieren in dalaran nicht ... mit dem anderen addon wo wir die maps herhaben
-- gegenpruefen"): Forever Simple World Map 0.81.4 by Tarolg (its Floors.lua; 0.81.4 approved for all maps, CLAUDE.md) - per map ID,
-- top floor first: heights in yards (from inclusive), ground = how bright the outdoor ground stays, under = the floor shown faintly beneath
FLT.DUNGEON_FLOORS = {
  [2959] = { -- City of Dalaran
    { name = "Towers", from = 200, ground = 0.45, under = "Streets" },
    { name = "Streets", from = 80, to = 200 },
    { name = "Underbelly", to = 80, ground = 0.3 },
  },
}
