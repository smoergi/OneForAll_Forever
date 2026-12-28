local _, FLT = ...
-- Quality of Life, LootFeed: Loot feed.
-- (6.23.0: QoL.lua in parts; shared locals go through QoL.P, see QoL.lua)
local QoL = FLT.QoL
if not QoL then return end
local P = QoL.P
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local db, money = P.db, P.money

-- ---------------------------------------------------------------------------
-- Loot feed: looted items and money float up next to the character
-- ---------------------------------------------------------------------------
local FEED_W, FEED_H, FEED_LIFE, FEED_GAP = 260, 200, 4.5, 22
local feed, feedPool, feedActive = nil, {}, {}
local QUALITY_RGB = { [0]={0.62,0.62,0.62}, [1]={1,1,1}, [2]={0.12,1,0}, [3]={0,0.44,0.87}, [4]={0.64,0.21,0.93}, [5]={1,0.5,0} }
QoL.QUALITY_OPTIONS = {
  { key = 0, label = N"Poor (grey)" }, { key = 1, label = N"Common (white)" }, { key = 2, label = N"Uncommon (green)" },
  { key = 3, label = N"Rare (blue)" }, { key = 4, label = N"Epic (purple)" },
}

local function feedPos()
  local d = db(); local p = d and d.lootFeedPos
  if p then return p[1], p[2] end
  -- default: well to the right of the character, a little above the middle
  local w = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 1920
  return math.floor(w * 0.19 + 0.5), 20
end
-- size (6.9.0-beta20, Discord Czar 05.12.: "a bit hard to read at higher resolution"): QoL "lootFeedScale" in percent; the saved place
-- is in screen units, so the feed stays where it is when the size changes
function QoL._feedPlace() -- (a field: the file is at 200 locals)
  if not feed then return end
  local s = math.max(0.5, math.min(2.5, (tonumber(QoL.Get("lootFeedScale")) or 100) / 100))
  local x, y = feedPos()
  feed:SetScale(s); feed:ClearAllPoints(); feed:SetPoint("CENTER", UIParent, "CENTER", x / s, y / s)
end
QoL.On("lootFeedScale", QoL._feedPlace)
local function feedFrame()
  if feed then return feed end
  feed = CreateFrame("Frame", "OneForAllLootFeed", UIParent)
  feed:SetSize(FEED_W, FEED_H); feed:SetFrameStrata("FULLSCREEN_DIALOG"); feed:SetClampedToScreen(true)
  QoL._feedPlace()
  feed:SetMovable(true)
  local bg = feed:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.1, 0.1, 0.12, 0.55)
  local edge = feed:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1); edge:SetColorTexture(FLT.SkinC(0.85, 0.66, 0.25, 0.6))
  bg:SetDrawLayer("BACKGROUND", 1); edge:SetDrawLayer("BACKGROUND", 0)
  local label = feed:CreateFontString(nil, "OVERLAY", "GameFontNormal"); label:SetPoint("CENTER")
  label:SetText(L["Loot feed"] .. "\n|cffffffff" .. L["Drag to move, then click Lock in the Quality of Life tab"] .. "|r")
  feed.mover = { bg, edge, label }
  feed:SetScript("OnMouseDown", function(self, b) if b == "LeftButton" and self.unlocked then self:StartMoving() end end)
  feed:SetScript("OnMouseUp", function(self)
    self:StopMovingOrSizing()
    local cx, cy = self:GetCenter(); local ux, uy = UIParent:GetCenter()
    if cx and ux then
      local sc = self:GetScale() or 1
      local d = db(); if d then d.lootFeedPos = { math.floor(cx * sc - ux + 0.5), math.floor(cy * sc - uy + 0.5) } end
    end
  end)
  -- runs only while lines are moving (started in the code that adds a line, stopped when the last one is gone)
  feed.tick = function(self, elapsed)
    local speed = FEED_H / FEED_LIFE
    for i = #feedActive, 1, -1 do
      local e = feedActive[i]
      e.age = e.age + elapsed; e.y = e.y + speed * elapsed
      local a = 1
      if e.age < 0.2 then a = e.age / 0.2 elseif e.age > FEED_LIFE - 1 then a = math.max(0, FEED_LIFE - e.age) end
      e:SetAlpha(a)
      e:ClearAllPoints(); e:SetPoint("BOTTOMLEFT", feed, "BOTTOMLEFT", 4, e.y)
      if e.age >= FEED_LIFE or e.y > FEED_H - 18 then e:Hide(); table.remove(feedActive, i); feedPool[#feedPool + 1] = e end
    end
    if #feedActive == 0 then self:SetScript("OnUpdate", nil) end
  end
  QoL.SetLootFeedUnlocked(false)
  return feed
end

function QoL.SetLootFeedUnlocked(on)
  local f = feed or feedFrame()
  f.unlocked = on and true or false
  for _, r in ipairs(f.mover) do r:SetShown(f.unlocked) end
  f:EnableMouse(f.unlocked)
  f:Show()
end
function QoL.IsLootFeedUnlocked() return feed and feed.unlocked or false end
function QoL.ResetLootFeed()
  local d = db(); if d then d.lootFeedPos = nil end
  QoL._feedPlace()
end

local function feedAdd(icon, text, r, g, b)
  local f = feedFrame()
  local e = table.remove(feedPool)
  if not e then
    e = CreateFrame("Frame", nil, f); e:SetSize(FEED_W - 8, 20)
    e.icon = e:CreateTexture(nil, "ARTWORK"); e.icon:SetSize(18, 18); e.icon:SetPoint("LEFT")
    e.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    e.text = e:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    e.text:SetJustifyH("LEFT"); e.text:SetWidth(FEED_W - 34); e.text:SetWordWrap(false)
    do local font, _, flags = e.text:GetFont(); if font then e.text:SetFont(font, 14, "OUTLINE") end end
  end
  -- icon = false: no icon, the text starts at the left (money: the coins are in the text already; 6.2.6, user 11.11.)
  e.icon:SetShown(icon ~= false)
  e.text:ClearAllPoints()
  if icon == false then e.text:SetPoint("LEFT", e, "LEFT", 0, 0)
  else e.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark"); e.text:SetPoint("LEFT", e.icon, "RIGHT", 6, 0) end
  e.text:SetText(text); e.text:SetTextColor(r or 1, g or 1, b or 1)
  -- keep a gap to the entry above
  local newest = feedActive[#feedActive]
  if newest and newest.y < FEED_GAP then
    local push = FEED_GAP - newest.y
    for _, o in ipairs(feedActive) do o.y = o.y + push end
  end
  e.age, e.y = 0, 0
  e:SetAlpha(0); e:Show()
  feedActive[#feedActive + 1] = e
  if not f:GetScript("OnUpdate") then f:SetScript("OnUpdate", f.tick) end
end

-- "You receive loot: %s." -> Lua pattern (localised from the game strings)
local function toPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  -- the placeholders first - also positional ones like the German "%1$s" / "%2$d" (6.4.1, Discord: "QoL.lua:2790: invalid capture
  -- index" on deDE: "$" was escaped first, so "%1" stayed and read as a back-reference) - then the rest is escaped
  local p = fmt:gsub("%%%d*%$?([sd])", function(c) return c == "s" and "\001" or "\002" end)
  p = p:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("\001", "(.+)")
  p = p:gsub("\002", "(%%d+)")
  return "^" .. p .. "$"
end
FLT.FormatToPattern = toPattern -- also for the dungeon tracker and the quest share (a field: QoL.lua is near the locals limit)
local lootPatterns
local function selfLoot(text)
  if not lootPatterns then
    lootPatterns = {}
    for _, k in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
                         "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF" }) do
      local p = toPattern(_G[k]); if p then lootPatterns[#lootPatterns + 1] = p end
    end
    if #lootPatterns == 0 then lootPatterns = { "^You receive loot: (.+)x(%d+)%.$", "^You receive item: (.+)x(%d+)%.$", "^You receive loot: (.+)%.$", "^You receive item: (.+)%.$" } end
  end
  for _, p in ipairs(lootPatterns) do
    local link, count = text:match(p)
    if link then return link, tonumber(count) or 1 end
  end
end

local function itemQualityIcon(link)
  local q, icon
  if C_Item and C_Item.GetItemInfo then pcall(function() local _, _, qq, _, _, _, _, _, _, ii = C_Item.GetItemInfo(link); q, icon = qq, ii end) end
  if (not q or not icon) and GetItemInfo then pcall(function() local _, _, qq, _, _, _, _, _, _, ii = GetItemInfo(link); q, icon = q or qq, icon or ii end) end
  if not icon then
    local id = tonumber(link:match("item:(%d+)"))
    if id and GetItemIcon then pcall(function() icon = GetItemIcon(id) end) end
  end
  if not q then
    local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
    local map = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5 }
    q = hex and map[hex:lower()] or 1
  end
  return q, icon
end

local function lootMessage(text)
  if not QoL.Get("lootFeed") or type(text) ~= "string" then return end
  local link, count = selfLoot(text)
  if not link then return end
  local q, icon = itemQualityIcon(link)
  if (q or 1) < (tonumber(QoL.Get("lootFeedQuality")) or 1) then return end
  local name = link:match("%[(.-)%]") or link
  local c = QUALITY_RGB[q or 1] or QUALITY_RGB[1]
  feedAdd(icon, (count > 1 and ("+" .. count .. " ") or "+") .. name, c[1], c[2], c[3])
end

-- Skill-ups (6.2.17-beta29, user 25.11.: "in den loot feed waffen skill ups aufnehmen? und skill ups von berufen? ... schalter in
-- qol standard an"): CHAT_MSG_SKILL "Your skill in %s has increased to %d." - a profession (FLT.ProfKey knows its name in the
-- client's language) or the rest (weapons, defense, lockpicking). (A field, not a local: the file is near Lua's 200-locals limit.)
function QoL.SkillMessage(text)
  if not QoL.Get("lootFeed") or type(text) ~= "string" then return end
  QoL._skillPat = QoL._skillPat or toPattern(SKILL_RANK_UP) or "^Your skill in (.+) has increased to (%d+)%.$"
  local name, rank = text:match(QoL._skillPat)
  if not name then return end
  if not tonumber(rank) then name, rank = rank, name end -- a language with the number first
  local prof = FLT.ProfKey and FLT.ProfKey(name)
  if prof and not QoL.Get("lootFeedSkillProf") then return end
  if not prof and not QoL.Get("lootFeedSkillWeapon") then return end
  local icon
  if prof and FLT.PROF_SPELLS and FLT.PROF_SPELLS[prof] then
    local id = FLT.PROF_SPELLS[prof]
    pcall(function() icon = (C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)) or (GetSpellTexture and GetSpellTexture(id)) end)
  end
  icon = icon or (prof and "Interface\\Icons\\Trade_BlackSmithing") or (name == DEFENSE and "Interface\\Icons\\Ability_Defend") or "Interface\\Icons\\INV_Sword_04"
  feedAdd(icon, name .. " " .. rank, 0.45, 0.72, 1) -- the blue of the game's skill lines
end

-- Money: PLAYER_MONEY gives the amount, CHAT_MSG_MONEY tells that it was loot.
-- The two events can come in either order, so whichever comes second shows it.
P.lastMoney = nil
local moneyMsgAt, pendingGain, pendingAt = -10, 0, -10
local function showMoney(amount)
  if amount > 0 and QoL.Get("lootFeed") and QoL.Get("lootFeedMoney") then
    feedAdd(false, "+" .. money(amount), 1, 0.85, 0.3)
  end
end
local function moneyChanged()
  local now = GetMoney and GetMoney() or 0
  local before = P.lastMoney
  P.lastMoney = now
  if not before or now <= before then return end
  local t = GetTime and GetTime() or 0
  if t - moneyMsgAt < 1.5 then moneyMsgAt = -10; showMoney(now - before)
  else pendingGain, pendingAt = now - before, t end
end
local function moneyMessage()
  local t = GetTime and GetTime() or 0
  if t - pendingAt < 1.5 and pendingGain > 0 then showMoney(pendingGain); pendingGain, pendingAt = 0, -10
  else moneyMsgAt = t end
end

function QoL.TestLootFeed()
  feedAdd("Interface\\Icons\\INV_Misc_Pelt_Wolf_01", "+3 Light Leather", 1, 1, 1)
  feedAdd("Interface\\Icons\\INV_Sword_04", "+Trogg Scepter", 0, 0.44, 0.87)
  feedAdd(false, "+" .. money(31240), 1, 0.85, 0.3)
  feedAdd("Interface\\Icons\\INV_Sword_39", "+Thunderfury, Blessed Blade of the Windseeker", 1, 0.5, 0)
end

-- used by the other parts
P.QUALITY_RGB, P.lootMessage, P.moneyChanged, P.moneyMessage = QUALITY_RGB, lootMessage, moneyChanged, moneyMessage
