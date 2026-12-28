local _, FLT = ...
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local UI = FLT.UI

-- Community and support (6.23.0-beta13 / beta14, user 28.12.2026: "Es soll eine komplette Seite werden ... anders gestalten als das normale
-- OFA layout ... Pergament ... waermer", then "nicht als popup, sondern als eigene Seite in OFA. so wie settings"): a page of the window
-- without a tab, opened with the heart in the title bar and Plugins > "Find plugins": a letter on parchment with the author's warrior,
-- the supporters by name and the Ko-fi and Discord links to copy. On purpose NOT the design schema: no dark panel, no gold, no window
-- opacity - ink on paper in an old book type, IM FELL English (Fonts/, SIL Open Font License, user 28.12.2026: the game's Morpheus has no
-- small letters, its normal font did not fit the page). Without the file the texts stay in Morpheus (Fancy16Font).
-- The paper (Assets/community_page.tga, tools/art/community_page.py) holds the frame, the flourish, the seal, the link fields, the cup and the bubbles:
-- positions here and there belong together (1004 x 551, the page's size at the normal window height).
local PAPER_H, CUT1, CUT2 = 551, 262, 418 -- a taller window stretches only the paper between the two cuts
local INK, SOFT, RED = { 0.23, 0.12, 0.05 }, { 0.38, 0.23, 0.12 }, { 0.52, 0.09, 0.07 }

local FONT = (UI.ASSET_ROOT:gsub("Assets\\$", "Fonts\\")) .. "IMFeENrm28P.ttf"

local function ink(f, size, col, width, justify)
  local t = f:CreateFontString(nil, "ARTWORK", _G.Fancy16Font and "Fancy16Font" or "GameFontHighlight")
  t:SetFont(FONT, size, "")
  t:SetTextColor(col[1], col[2], col[3]); t:SetShadowOffset(0, 0)
  if width then t:SetWidth(width) end
  t:SetJustifyH(justify or "LEFT")
  return t
end

-- the names row by row from the top, never down to the last row, so everyone sees there is room (user 28.12.2026: "man soll erkennen, dass
-- noch platz ist"; the ruled lines of beta14 went with beta15). { up to, columns, font size, row height }
local FIT = { { 36, 6, 17, 21.5 }, { 72, 7, 12.5, 14.3 } }
local function names(f, width)
  local list = FLT.SUPPORTERS or {}
  local fit = #list <= FIT[1][1] and FIT[1] or FIT[2]
  local cols, rh = fit[2], fit[4]
  local cw = width / cols
  for i, name in ipairs(list) do
    local t = ink(f, fit[3], INK, cw - 6); t:SetWordWrap(false)
    t:SetPoint("BOTTOMLEFT", f, "TOPLEFT", ((i - 1) % cols) * cw + 4, -(math.floor((i - 1) / cols) + 1) * rh + 2); t:SetText(name)
  end
end

local function createCommunityPanel(parent)
  local f = CreateFrame("Frame", nil, parent)
  UI.PlacePanel(f, parent)
  local function paper(from, to)
    local t = f:CreateTexture(nil, "BACKGROUND"); t:SetTexture(UI.ASSET_ROOT .. "community_page"); t:SetTexCoord(0, 1, from / PAPER_H, to / PAPER_H)
    return t
  end
  local top, mid, low = paper(0, CUT1), paper(CUT1, CUT2), paper(CUT2, PAPER_H)
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(CUT1)
  low:SetPoint("BOTTOMLEFT"); low:SetPoint("BOTTOMRIGHT"); low:SetHeight(PAPER_H - CUT2)
  mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT"); mid:SetPoint("BOTTOMRIGHT", low, "TOPRIGHT")

  local title = ink(f, 32, INK, 700, "CENTER"); title:SetPoint("TOP", 0, -38); title:SetWordWrap(false)
  title:SetText(L["Community and support"])

  -- on top: the author's warrior from the welcome setup, the letter beside him, the signature beside the seal
  local pic = f:CreateTexture(nil, "ARTWORK"); pic:SetSize(180, 180); pic:SetPoint("TOPLEFT", 32, -48)
  pic:SetTexture(UI.ASSET_ROOT .. "welcome_warrior")
  local hail = ink(f, 21, RED, 700); hail:SetPoint("TOPLEFT", 228, -100); hail:SetText(L["Hail, adventurer!"])
  local text = ink(f, 17, INK, 726); text:SetPoint("TOPLEFT", hail, "BOTTOMLEFT", 0, -5); text:SetSpacing(2)
  text:SetText(L["OneForAll lives on your ideas, your bug reports and your kind words. Many of its features started as a message from one of you."])
  local thanks = ink(f, 17, INK, 726); thanks:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -5)
  thanks:SetText(L["And to everyone named below: thank you for supporting the project!"])
  local sign = ink(f, 23, INK, 160, "RIGHT"); sign:SetPoint("TOPLEFT", 720, -186); sign:SetText("- Smoergi")

  local head = ink(f, 23, RED, 480, "CENTER"); head:SetPoint("TOP", 0, -214); head:SetText(L["With heartfelt thanks to"])
  local book = CreateFrame("Frame", nil, f); book:SetPoint("TOPLEFT", 50, -242); book:SetPoint("BOTTOMRIGHT", -50, 136)
  names(book, 904)
  local missing = ink(f, 15, SOFT, 904, "CENTER"); missing:SetPoint("BOTTOM", 0, 109)
  missing:SetText(L["Did I forget you? Or would you rather not see your name here? Just write to me on Discord."])

  -- the two links: Ko-fi first (user 07.12.2026: "ko-fi sollte trotzdem ueber discord sein")
  local function link(x0, name, line, url)
    local h = ink(f, 17, INK); h:SetPoint("TOPLEFT", f, "BOTTOMLEFT", x0 + 11, 98); h:SetText(name)
    local t = ink(f, 13.5, SOFT); t:SetPoint("LEFT", h, "RIGHT", 8, -1); t:SetWordWrap(false)
    t:SetWidth(362 - (h:GetStringWidth() or 60)); t:SetText(line)
    local box = CreateFrame("EditBox", nil, f); box:SetSize(356, 20); box:SetPoint("TOPLEFT", f, "BOTTOMLEFT", x0 + 15, 75)
    UI.CopyOnly(box)
    box:SetFontObject(_G.Game13Font and "Game13Font" or "GameFontHighlight"); box:SetTextColor(INK[1], INK[2], INK[3])
    box:SetValue(url)
  end
  link(50, "Ko-fi", L["A coffee keeps the project going. Thank you!"], UI.KOFI_URL)
  link(512, "Discord", L["News, questions, bug reports and ideas."], UI.DISCORD_URL)
  local hint = ink(f, 13.5, SOFT, 860, "CENTER"); hint:SetPoint("BOTTOM", 0, 33)
  hint:SetText(L["Copy a link (Ctrl+C) and open it in your browser."])
  return f
end

UI.RegisterPanel({ key = "community", label = N"Community and support", order = 9, glyph = UI.ASSET_ROOT .. "icon_heart", create = createCommunityPanel })
