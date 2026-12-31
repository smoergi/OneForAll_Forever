local ADDON, FLT = ...
local function N(s) return s end -- marks an English text translated where it is shown (tools/locale/extract.py)
local L = FLT.L or setmetatable({}, { __index = function(_, k) return k end }) -- (tests without Locales)

local ASSET_ROOT = FLT.ASSET_ROOT or ("Interface\\AddOns\\" .. ADDON .. "\\Assets\\")


-- Class list (id, name, tree names) comes from TalentData.lua.
local CLASSES = {}
for _,id in ipairs({1,2,3,4,5,7,8,9,11}) do
  local d=FLT.TALENT_DATA[id]
  CLASSES[#CLASSES+1]={ id=id, token=d.token, name=d.name, trees=d.trees }
end

-- Fallback store until SavedVariables are available; after ADDON_LOADED the
-- plans live in OneForAllDB.talentPlans and survive /reload and logout.
local plannerState = {}

-- Talent icon layout. Keep enough breathing room for the native Quickslot frame
-- while still fitting four columns and seven rows in each OneForAll tree panel.
local TALENT_BUTTON_SIZE = 40 -- 40 -> 36 with the taller trees (user 27.10.); ht9: 40 again, the trees fill the page
local TALENT_ICON_INSET = 3
local GRID_X_STEP = 66 -- more room between the talents, like the talent sites (user 27.10.)
local TREE_W, TREE_STEP = 268, 274 -- ht6: 282 / 288 -> the side list is as wide as in the other tabs
local GRID_X0 = math.floor((TREE_W - (3 * GRID_X_STEP + TALENT_BUTTON_SIZE)) / 2) -- centers the 4-column grid in the tree panel
local GRID_Y0 = 52 -- ht9 (user 30.10.: empty space under the trees): taller trees, more room per row
local GRID_Y_STEP = 64

-- The game's own talent tree pictures (Interface\TalentFrame, also in the Forever client; not shipped with the
-- addon, user 27.10.): four pieces 256+64 x 256+128, the picture is 300 x 331 of it. Shown "cover" style in
-- the tree panel: full height, cut at the sides.
local TREE_ART = {
  WARRIOR = { "WarriorArms", "WarriorFury", "WarriorProtection" }, PALADIN = { "PaladinHoly", "PaladinProtection", "PaladinCombat" },
  HUNTER = { "HunterBeastMastery", "HunterMarksmanship", "HunterSurvival" }, ROGUE = { "RogueAssassination", "RogueCombat", "RogueSubtlety" },
  PRIEST = { "PriestDiscipline", "PriestHoly", "PriestShadow" }, SHAMAN = { "ShamanElementalCombat", "ShamanEnhancement", "ShamanRestoration" },
  MAGE = { "MageArcane", "MageFire", "MageFrost" }, WARLOCK = { "WarlockCurses", "WarlockSummoning", "WarlockDestruction" },
  DRUID = { "DruidBalance", "DruidFeralCombat", "DruidRestoration" },
}
local ART_W, ART_H = 300, 331
local ART_PIECES = { { "TopLeft", 0, 0, 256, 256 }, { "TopRight", 256, 0, 64, 256 }, { "BottomLeft", 0, 256, 256, 128 }, { "BottomRight", 256, 256, 64, 128 } }
-- the pieces of one tree picture on a panel (inner size w x h, inset px): textures made once, texture set per class
local function treeArt(p, w, h, inset)
  local s = h / ART_H
  local cx0 = (ART_W - w / s) / 2 -- art pixels cut at each side
  local cx1 = ART_W - cx0
  p.art = {}
  for i, pc in ipairs(ART_PIECES) do
    local x0, y0, pw, ph = pc[2], pc[3], pc[4], pc[5]
    local ax0, ax1 = math.max(x0, cx0), math.min(x0 + pw, cx1)
    local ay0, ay1 = y0, math.min(y0 + ph, ART_H)
    if ax1 > ax0 and ay1 > ay0 then
      local t = p:CreateTexture(nil, "BACKGROUND", nil, 6)
      t:SetPoint("TOPLEFT", inset + (ax0 - cx0) * s, -(inset + ay0 * s))
      t:SetSize((ax1 - ax0) * s, (ay1 - ay0) * s)
      t:SetTexCoord((ax0 - x0) / pw, (ax1 - x0) / pw, (ay0 - y0) / ph, (ay1 - y0) / ph)
      t.piece = pc[1]
      p.art[#p.art + 1] = t
    end
  end
  -- a dark veil so icons and lines stay readable
  local veil = p:CreateTexture(nil, "BACKGROUND", nil, 7); veil:SetPoint("TOPLEFT", inset, -inset); veil:SetPoint("BOTTOMRIGHT", -inset, inset)
  veil:SetColorTexture(0, 0, 0, 0.35); p.art.veil = veil
end
local function setTreeArt(p, name)
  if not p.art then return end
  local ok = name ~= nil
  for _, t in ipairs(p.art) do
    if ok and t:SetTexture("Interface\\TalentFrame\\" .. name .. "-" .. t.piece) == false then ok = false end
  end
  for _, t in ipairs(p.art) do t:SetShown(ok) end
  p.art.veil:SetShown(ok)
end

local function tex(parent, layer, r,g,b,a)
  local t=parent:CreateTexture(nil,layer or "BACKGROUND")
  t:SetColorTexture(FLT.SkinC(r,g,b,a))
  return t
end

local function button(parent,text,w,h)
  local b=CreateFrame("Button",nil,parent)
  b:SetSize(w,h)
  local bg=tex(b,"BACKGROUND",0.075,0.065,0.05,0.98); bg:SetAllPoints(); b.bg=bg
  local hi=tex(b,"HIGHLIGHT",0.78,0.55,0.18,0.18); hi:SetAllPoints(); b:SetHighlightTexture(hi)
  for _,p in ipairs({{"TOPLEFT","TOPRIGHT",nil,1},{"BOTTOMLEFT","BOTTOMRIGHT",nil,1},{"TOPLEFT","BOTTOMLEFT",1,nil},{"TOPRIGHT","BOTTOMRIGHT",1,nil}}) do
    local e=tex(b,"ARTWORK",0.72,0.50,0.16,0.70)
    e:SetPoint(p[1],b,p[1],0,0); e:SetPoint(p[2],b,p[2],0,0)
    if p[3] then e:SetWidth(p[3]) end; if p[4] then e:SetHeight(p[4]) end
  end
  local fs=FLT.NewFS(b, nil,"OVERLAY","GameFontNormalSmall")
  fs:SetPoint("CENTER"); fs:SetText(text); fs:SetTextColor(FLT.TextC(0.96,0.78,0.34)); b:SetFontString(fs); b.label=fs
  return b
end

local function setButtonSelected(b, selected)
  if not b then return end
  if selected then
    b.bg:SetColorTexture(FLT.SkinC(0.20,0.13,0.035,0.98))
    b.label:SetTextColor(FLT.TextC(1.0,0.84,0.24))
  else
    b.bg:SetColorTexture(FLT.SkinC(0.075,0.065,0.05,0.98))
    b.label:SetTextColor(FLT.TextC(0.86,0.76,0.56))
  end
end

local function spellName(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local ok,v=pcall(C_Spell.GetSpellName,spellID); if ok then return v end
  end
  if GetSpellInfo then return GetSpellInfo(spellID) end
end
local function spellIcon(spellID)
  if not spellID then return nil end
  if C_Spell and C_Spell.GetSpellTexture then
    local ok,v=pcall(C_Spell.GetSpellTexture,spellID); if ok then return v end
  end
  if GetSpellTexture then return GetSpellTexture(spellID) end
end

local function classByID(id)
  for _,c in ipairs(CLASSES) do if c.id==id then return c end end
end
-- shown names: the client's class names, the tree names translated (6.2.0)
local function className(c) return c and ((type(LOCALIZED_CLASS_NAMES_MALE)=="table" and LOCALIZED_CLASS_NAMES_MALE[c.token]) or c.name) or "" end
local function treeName(c,i) local t=c and c.trees[i]; return t and L[t] or string.format(L["Tree %d"],i) end
local function _trees() return N"Feral Combat" end -- the other tree names are marked in UI/GearPlanner.lua

local function getSpecID(classID)
  if not GetSpecializationInfoForClassID then return nil end
  local ok,specID=pcall(GetSpecializationInfoForClassID,classID,1)
  if ok then return specID end
end

local function apiReady()
  return C_ClassTalents and C_ClassTalents.InitializeViewLoadout and C_ClassTalents.ViewLoadout
    and C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo
    and Constants and Constants.TraitConsts and Constants.TraitConsts.VIEW_TRAIT_CONFIG_ID
end

local function stateFor(classID)
  local store=(OneForAllDB and OneForAllDB.talentPlans) or plannerState
  store[classID]=store[classID] or { ranks={}, entries={} }
  return store[classID]
end

-- The saved presets per class (OneForAllDB.talentPresets[classID] = list; two until 6.23.0, since 6.24.0 as many as wanted, each
-- with a name of its own). p.id stays the same for good (UI/TalentGuide.lua remembers it), list.last = the highest id ever given.
-- The planner edits a working copy (stateFor); "Save preset" stores it in the open preset, choosing a preset loads it.
local MAX_PRESETS = 20
local presetFallback = {}
local function presetsFor(classID)
  local store = presetFallback
  if type(OneForAllDB)=="table" then
    OneForAllDB.talentPresets = OneForAllDB.talentPresets or {}
    store = OneForAllDB.talentPresets
  end
  if not store[classID] then
    -- first use: the existing plan becomes preset 1
    local st=stateFor(classID)
    local p1={ranks={},entries={},order={}}
    for k,v in pairs(st.ranks) do p1.ranks[k]=v end
    for k,v in pairs(st.entries) do p1.entries[k]=v end
    for i,v in ipairs(st.order or {}) do p1.order[i]=v end
    store[classID]={ p1, {ranks={},entries={}} }
  end
  local list=store[classID]
  for i,p in ipairs(list) do
    if not p.id then p.id=math.max(list.last or 0,i-1)+1 end
    list.last=math.max(list.last or 0,p.id)
  end
  return list
end
local function presetName(p) return p.name or string.format(L["Preset %d"],p.id) end
-- the point order (6.5.0, Discord gold.k 16 votes + 3 more posts: "which points and which order ... Level 10, Level 11"): every
-- left click adds the talent to st.order, a right click takes its last point out again; kept with the preset
local function copyInto(dst, src)
  wipe(dst.ranks); wipe(dst.entries)
  for k,v in pairs(src.ranks or {}) do dst.ranks[k]=v end
  for k,v in pairs(src.entries or {}) do dst.entries[k]=v end
  dst.order=dst.order or {}; wipe(dst.order)
  for i,v in ipairs(src.order or {}) do dst.order[i]=v end
end
-- the order as it stands: each talent at most as often as its rank, in click order; points without one (older plans,
-- imports of links without an order) are not in it
local function pointOrder(st)
  local out,seen={},{}
  for _,nodeID in ipairs(st.order or {}) do
    local n=(seen[nodeID] or 0)+1
    if n<=(st.ranks[nodeID] or 0) then seen[nodeID]=n; out[#out+1]={nodeID=nodeID,rank=n} end
  end
  return out
end
local gone={} -- talents of saved plans the game no longer has: the shown plan drops them, which is no change by the player
local function samePlan(a, b)
  for k,v in pairs(a.ranks) do if not gone[k] and (b.ranks[k] or 0)~=v then return false end end
  for k,v in pairs(b.ranks) do if not gone[k] and (a.ranks[k] or 0)~=v then return false end end
  -- the same talents in another order are a change too (6.24.0: a link can bring only its order)
  local function order(st) local out={} for _,e in ipairs(pointOrder(st)) do if not gone[e.nodeID] then out[#out+1]=e end end return out end
  local oa,ob=order(a),order(b)
  if #oa~=#ob then return false end
  for i,e in ipairs(oa) do if e.nodeID~=ob[i].nodeID then return false end end
  return true
end

local function buildEntries(st)
  local entries={}
  for nodeID,rank in pairs(st.ranks) do
    if rank and rank>0 then
      entries[#entries+1]={nodeID=nodeID,ranksPurchased=rank,selectionEntryID=st.entries[nodeID]}
    end
  end
  return entries
end

local function spent(st)
  local n=0
  for _,rank in pairs(st.ranks) do n=n+(rank or 0) end
  return n
end

local function applyPreview(specID, st)
  if not apiReady() then return nil,L["Talent preview APIs are not available on this client."] end
  local ok,err=pcall(C_ClassTalents.InitializeViewLoadout,specID,60)
  if not ok then return nil,tostring(err) end
  local entries=buildEntries(st)
  local ok2,res=pcall(C_ClassTalents.ViewLoadout,entries)
  if not ok2 or res==false then return nil,not ok2 and tostring(res) or L["The preview loadout was rejected."] end
  return Constants.TraitConsts.VIEW_TRAIT_CONFIG_ID
end

local function entryDetails(configID, nodeInfo, preferredEntry)
  if not nodeInfo then return nil end
  local entryID=preferredEntry
  if not entryID and nodeInfo.activeEntry then
    if type(nodeInfo.activeEntry)=="table" then entryID=nodeInfo.activeEntry.entryID else entryID=nodeInfo.activeEntry end
  end
  if not entryID and nodeInfo.entryIDs then entryID=nodeInfo.entryIDs[1] end
  if not entryID then return nil end
  local ei=C_Traits.GetEntryInfo and C_Traits.GetEntryInfo(configID,entryID)
  local di=ei and ei.definitionID and C_Traits.GetDefinitionInfo and C_Traits.GetDefinitionInfo(ei.definitionID)
  local sid=di and (di.spellID or di.overriddenSpellID)
  local name=(di and di.overrideName) or spellName(sid) or (L["Talent"].." "..tostring(entryID))
  local icon=(di and di.overrideIcon) or spellIcon(sid) or "Interface\\Icons\\INV_Misc_QuestionMark"
  return entryID,di,sid,name,icon
end

-- for the marks in the game's talent window (UI/TalentGuide.lua)
FLT.TalentPresets={ List=presetsFor, Name=presetName, Order=pointOrder, Details=entryDetails }

local function collectNodes(configID)
  local ci=C_Traits.GetConfigInfo(configID)
  if not ci or not ci.treeIDs then return {},{} end
  local treeGroups={}
  local all={}
  for _,treeID in ipairs(ci.treeIDs) do
    local group={treeID=treeID,nodes={}}
    for _,nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
      local ni=C_Traits.GetNodeInfo(configID,nodeID)
      if ni and ni.isVisible~=false and ni.posX and ni.posY then
        local rec={id=nodeID,info=ni,treeID=treeID,subTreeID=ni.subTreeID,x=ni.posX,y=ni.posY}
        group.nodes[#group.nodes+1]=rec; all[#all+1]=rec
      end
    end
    if #group.nodes>0 then treeGroups[#treeGroups+1]=group end
  end
  return treeGroups,all
end

-- Places the client's talent nodes using TalentData.lua. Nodes are matched by
-- spell ID (TalentSpellIDs.lua), falling back to the talent name; each reference talent is used once (some client builds expose
-- duplicate nodes). Returns nil if too few talents match (then the fallback
-- layout in TalentLayoutFallback.lua is used), otherwise the placed nodes and
-- the number of client nodes that had no reference entry.
local function referenceLayout(configID, all, classID, st)
  local data=FLT.TALENT_DATA and FLT.TALENT_DATA[classID]
  if not data then return nil end
  local byName={}
  for _,t in ipairs(data.talents) do byName[string.lower(t[5])]=t end
  local aliases=FLT.TALENT_NAME_ALIASES or {}
  local bySpell=(FLT.TALENT_SPELL_IDS and FLT.TALENT_SPELL_IDS[classID]) or {}
  local placed,seen,unmatched,rest={},{},0,{}
  for _,n in ipairs(all) do
    local _,_,sid,name=entryDetails(configID,n.info,st.entries[n.id])
    -- Spell ID first (language independent), talent name as fallback.
    -- A spell ID whose talent was renamed or removed by a patch falls back to the name.
    local key=sid and bySpell[sid] and string.lower(bySpell[sid])
    if not (key and byName[key]) then
      key=string.lower(name or "")
      key=aliases[key] or key
    end
    local ref=byName[key]
    if ref and not seen[key] then
      seen[key]=true
      placed[#placed+1]={node=n,tree=ref[1],row=ref[2],col=ref[3],maxRanks=ref[4],key=key,req=ref[6] and string.lower(ref[6]) or nil}
    elseif not ref then
      rest[#rest+1]={node=n,key=key}
    end
  end
  if #placed < #data.talents*0.6 then return nil end
  -- 6.1.1 (user 04.11.: the launch client's trees differ from the reference): the grid comes from the client's own
  -- node positions (a cell is 600 units). The matched talents give each tree's origin; every client talent - also
  -- one the reference does not know - goes to the cell its position says. Talents outside the three grids are left out.
  local STEP=600
  local votes={{},{},{}}
  for _,p in ipairs(placed) do
    local ox,oy=p.node.x-(p.col-1)*STEP,p.node.y-(p.row-1)*STEP
    local k=ox..","..oy
    votes[p.tree][k]=(votes[p.tree][k] or 0)+1
  end
  local origin={}
  for t=1,3 do
    local best,bn
    for k,c in pairs(votes[t]) do if not bn or c>bn then best,bn=k,c end end
    if best then local x,y=best:match("^(.-),(.-)$"); origin[t]={tonumber(x),tonumber(y)} end
  end
  local function cell(n)
    for t=1,3 do
      local o=origin[t]
      if o then
        local cx,cy=(n.x-o[1])/STEP,(n.y-o[2])/STEP
        if cx>=0 and cx<=3 and cy>=0 and cy<=10 and cx==math.floor(cx) and cy==math.floor(cy) then return t,math.floor(cy)+1,math.floor(cx)+1 end
      end
    end
  end
  local out={}
  for _,p in ipairs(placed) do
    local t,row,col=cell(p.node)
    if t then p.tree,p.row,p.col=t,row,col end
    out[#out+1]=p
  end
  for _,r in ipairs(rest) do
    local t,row,col=cell(r.node)
    if t then out[#out+1]={node=r.node,tree=t,row=row,col=col,maxRanks=r.node.info and r.node.info.maxRanks,key=r.key,clientOnly=true}
    else unmatched=unmatched+1 end
  end
  return out,unmatched
end

FLT.TalentReferenceLayout=referenceLayout -- tests (tools/tests/t_talentlayout.lua)

-- Points spent per talent tree of the active talents { tree1, tree2, tree3 } (Gear Planner Value picks the
-- tree with the most points). Forever: the trait tree of the active config, nodes placed into trees with
-- TalentData.lua like the planner does; older clients: GetTalentTabInfo. nil when nothing can be read.
-- 6.20.0-beta4: inspectUnit = a player the game was just asked about (NotifyInspect -> INSPECT_READY): his trees from the
-- inspect config (Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) resp. GetTalentTabInfo(i, true); nil when he has no points or
-- nothing came. Call it in a pcall - what the game gives for another player is not ours to trust.
function FLT.TalentPointsPerTree(inspectUnit)
  local _, _, classID = UnitClass(inspectUnit or "player")
  if inspectUnit then
    local pts
    local configID = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    if classID and configID and C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
      local ok, _, all = pcall(collectNodes, configID)
      local okP, placed = pcall(referenceLayout, configID, ok and all or {}, classID, { entries = {} })
      if ok and okP and placed then
        pts = { 0, 0, 0 }
        for _, p in ipairs(placed) do
          local ni = p.node.info
          pts[p.tree] = (pts[p.tree] or 0) + (tonumber(ni.currentRank or ni.ranksPurchased) or 0)
        end
      end
    end
    if not (pts and pts[1] + pts[2] + pts[3] > 0) and GetTalentTabInfo then
      pts = {}
      for i = 1, 3 do
        local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i, true)
        if not ok then return nil end
        pts[i] = (type(a) == "string" and tonumber(c)) or tonumber(e) or 0
      end
    end
    if pts and pts[1] + pts[2] + pts[3] > 0 then return pts end
    return nil
  end
  if classID and C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo then
    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if ok and configID then
      local _, all = collectNodes(configID)
      local placed = referenceLayout(configID, all, classID, { entries = {} })
      if placed then
        local pts = { 0, 0, 0 }
        for _, p in ipairs(placed) do
          local ni = p.node.info
          local rank = ni.currentRank or ni.ranksPurchased or 0
          pts[p.tree] = (pts[p.tree] or 0) + rank
          -- 6.23.0-beta5 (Discord shemshari 30.11.2026, rule by the user 28.12.2026): Thick Hide or Primal Bite = a bear
          if rank > 0 and classID == 11 and (p.key == "thick hide" or p.key == "primal bite") then pts.bear = true end
        end
        return pts
      end
    end
  end
  if GetTalentTabInfo then
    local pts = {}
    for i = 1, 3 do
      local ok, a, b, c, d, e = pcall(GetTalentTabInfo, i)
      if not ok then return nil end
      -- Classic Era: name, icon, pointsSpent, file; later clients: id, name, description, icon, pointsSpent
      pts[i] = (type(a) == "string" and tonumber(c)) or tonumber(e) or 0
    end
    return pts
  end
end

-- /ofa talentdump: records node ID, entry ID and spell ID of every talent of
-- all classes (via the same preview API the planner uses) into
-- OneForAllDB.talentDump. Used to make TalentData.lua independent of the
-- client language. Run it once on an English client and send the
-- SavedVariables file (WTF\Account\<name>\SavedVariables\OneForAll.lua).
function FLT:DumpTalents()
  if not apiReady() then return nil,"Talent preview APIs are not available on this client." end
  if type(OneForAllDB)~="table" then return nil,"Saved variables are not loaded yet." end
  local dump={ build=(GetBuildInfo and select(2,GetBuildInfo())) or "?", locale=GetLocale and GetLocale() or "?", time=time and time() or 0, classes={} }
  local classes,talents=0,0
  for classID,data in pairs(FLT.TALENT_DATA or {}) do
    local specID=getSpecID(classID)
    local configID=specID and applyPreview(specID,{ranks={},entries={}})
    if configID then
      local groups=collectNodes(configID)
      local rows={}
      for ti,group in ipairs(groups) do
        for _,n in ipairs(group.nodes) do
          local entryID,di,sid,name=entryDetails(configID,n.info)
          local entryIDs=n.info.entryIDs and table.concat(n.info.entryIDs,",") or ""
          rows[#rows+1]=string.format("%d;%d;%s;%s;%s;%s;%s;%s;%s", ti, n.id, tostring(entryID or ""), entryIDs,
            tostring(sid or ""), tostring(di and di.definitionID or ""), tostring(n.info.maxRanks or ""),
            string.format("%.0f,%.0f", n.x or 0, n.y or 0), name or "")
          talents=talents+1
        end
      end
      dump.classes[data.token or tostring(classID)]={ classID=classID, specID=specID, rows=rows }
      classes=classes+1
    end
  end
  OneForAllDB.talentDump=dump
  -- The planner re-applies its own preview the next time it is shown.
  return classes,talents
end

-- Build codes (5.7.3, user 27.10.): import links of talentsforever.com and wowforevertalents.com and our own
-- string, export our own string. All three use one digit per talent (its rank) in the order of TalentData.lua
-- (tree, row, column), trees joined by "-", trailing zeros dropped:
--   talentsforever:    talentsforever.com/<class>/<level>/<t1>-<t2>-<t3>[-<order>]-<version>
--   wowforevertalents: wowforevertalents.com/<class>/?t=<version letter><t1>-<t2>-<t3>
--   ours:              OFA1:<CLASS>:<x/y/z>:<t1>-<t2>-<t3>[-<order>-1]  (x/y/z is only for reading, not used; the order since 6.24.0,
--                      written like talentsforever's - older versions read the three trees and leave it out)
-- <order> (talentsforever only, when the points were placed one by one) is the point order: one symbol per run of points
-- in a talent - its place among all talents of the class, tree after tree, in ORDER_SYMBOLS - and a digit 1-4 behind it
-- when the run stops before the talent's rank in the build. Three Legacy parts can stand between the trees and the order.
local TC = {}
FLT.TalentCode = TC
local ORDER_SYMBOLS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz056789" -- 1-4 are the run lengths
local treeCache = {}
-- the talents of a class per tree, in code order: { [tree] = { {key=, max=}, ... } }
function TC.Trees(classID)
  if treeCache[classID] then return treeCache[classID] end
  local data = FLT.TALENT_DATA and FLT.TALENT_DATA[classID]
  if not data then return nil end
  local trees = { {}, {}, {} }
  for _, t in ipairs(data.talents) do
    local list = trees[t[1]]
    if list then list[#list + 1] = { key = string.lower(t[5]), max = t[4], row = t[2], col = t[3] } end
  end
  for i = 1, 3 do table.sort(trees[i], function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end) end
  treeCache[classID] = trees
  return trees
end
local function classByToken(token)
  token = token and string.upper(token)
  for id, d in pairs(FLT.TALENT_DATA or {}) do if d.token == token then return id end end
end
-- text -> classID, { tree digit strings }, order code (or nil) - or nil, error text
function TC.Parse(text)
  text = type(text) == "string" and text:gsub("%s", "") or ""
  local token, codes, hasOrder
  local own = text:match("^OFA1:(.+)$")
  if own then
    local parts = {}
    for p in (own .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = p end
    token, codes, hasOrder = parts[1], parts[#parts], true
  elseif text:lower():find("wowforevertalents") then
    token = text:match("wowforevertalents%.com/(%a+)")
    codes = text:match("[?&]t=([%w%-]+)")
    codes = codes and codes:gsub("^%a+", "") -- the version letter in front
  elseif text:lower():find("talentsforever") then
    local cls, rest = text:match("talentsforever%.com/(%a+)/%d+/([%w%-]+)")
    token, codes, hasOrder = cls, rest, true
  else
    return nil, L["Paste a build link of talentsforever.com or wowforevertalents.com, or an OneForAll build string."]
  end
  local classID = classByToken(token)
  if not classID then return nil, L["Unknown class in the build."] end
  if not codes then return nil, L["No talents found in the build."] end
  local parts = {}
  for p in (codes .. "-"):gmatch("([^%-]*)%-") do parts[#parts + 1] = p end
  local trees = { parts[1] or "", parts[2] or "", parts[3] or "" }
  local data, total = TC.Trees(classID), 0
  for i = 1, 3 do
    if not trees[i]:match("^%d*$") then return nil, L["The build has an unknown format."] end
    if #trees[i] > #data[i] then return nil, L["The build does not fit the current talent trees (made for another game version?)."] end
    for k = 1, #trees[i] do
      local r = tonumber(trees[i]:sub(k, k))
      if r > data[i][k].max then return nil, L["The build does not fit the current talent trees (made for another game version?)."] end
      total = total + r
    end
  end
  if total > 51 then return nil, L["The build has more than 51 points."] end
  -- trees, order, version = 5 parts; with the three Legacy parts 8
  local order = hasOrder and ((#parts == 5 and parts[4]) or (#parts == 8 and parts[7])) or nil
  if order == "" then order = nil end
  return classID, trees, order
end
-- the order code of a link -> { talent key, ... }, one entry per point; nil when it does not fit the build
function TC.Order(classID, trees, code)
  if not code then return nil end
  local flat, total = {}, 0
  for i, list in ipairs(TC.Trees(classID)) do
    for k, t in ipairs(list) do
      local r = tonumber(trees[i]:sub(k, k)) or 0
      flat[#flat + 1] = { key = t.key, left = r }; total = total + r
    end
  end
  local out, pos = {}, 1
  while pos <= #code do
    local t = flat[ORDER_SYMBOLS:find(code:sub(pos, pos), 1, true) or 0]
    if not t then return nil end
    local run = code:match("^[1-4]", pos + 1)
    pos = pos + (run and 2 or 1)
    run = tonumber(run) or t.left
    if run < 1 or run > t.left then return nil end
    t.left = t.left - run
    for _ = 1, run do out[#out + 1] = t.key end
  end
  return #out == total and out or nil
end
-- the points as { talent key, ... } in their order -> the order code (the other way round: TC.Order); nil when it is not complete
function TC.OrderCode(classID, ranks, keys)
  local symbol, left, n, total = {}, {}, 0, 0
  for _, list in ipairs(TC.Trees(classID)) do
    for _, t in ipairs(list) do
      n = n + 1; symbol[t.key] = ORDER_SYMBOLS:sub(n, n); left[t.key] = ranks[t.key] or 0; total = total + left[t.key]
    end
  end
  if total == 0 or #keys ~= total then return nil end
  local out, i = {}, 1
  while i <= #keys do
    local key, run = keys[i], 1
    while keys[i + run] == key do run = run + 1 end
    if (left[key] or 0) < run then return nil end
    left[key] = left[key] - run; i = i + run
    out[#out + 1] = symbol[key] .. (left[key] > 0 and run or "")
  end
  return table.concat(out)
end
-- classID, { [talent key] = rank }, the points in their order (or nil) -> our string
function TC.Encode(classID, ranks, keys)
  local data = TC.Trees(classID)
  if not data then return nil end
  local out, sums = {}, {}
  for i = 1, 3 do
    local d, n = {}, 0
    for k, t in ipairs(data[i]) do local r = ranks[t.key] or 0; d[k] = tostring(r); n = n + r end
    out[i] = (table.concat(d):gsub("0+$", "")); sums[i] = n
  end
  local order = keys and TC.OrderCode(classID, ranks, keys)
  return string.format("OFA1:%s:%d/%d/%d:%s", FLT.TALENT_DATA[classID].token, sums[1], sums[2], sums[3], table.concat(out, "-")) .. (order and "-" .. order .. "-1" or "")
end
-- the tree digit strings -> { [talent key] = rank }
function TC.Ranks(classID, trees)
  local data, out = TC.Trees(classID), {}
  for i = 1, 3 do
    for k = 1, #trees[i] do local r = tonumber(trees[i]:sub(k, k)); if r > 0 then out[data[i][k].key] = r end end
  end
  return out
end

-- the import / export window (built on first use)
local codeFrame
local function codeWindow()
  if codeFrame then return codeFrame end
  local UI = FLT.UI
  local f = CreateFrame("Frame", "OneForAllTalentCode", UIParent)
  f:SetSize(520, 160); f:SetPoint("CENTER", 0, 80); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
  f:SetMovable(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
  UI.FramedPanel(f)
  for _, t in ipairs(UI.OrnateFrame(f, f, 16, 3, "OVERLAY", 4)) do t:SetVertexColor(FLT.SkinC(1, 1, 1, 1)) end
  UI.CloseButton(f):SetPoint("TOPRIGHT", -12, -12)
  f.title = FLT.NewFS(f, nil, "OVERLAY", "GameFontNormalLarge"); f.title:SetPoint("TOPLEFT", 18, -16); f.title:SetTextColor(FLT.TextC(1, 0.82, 0.2))
  f.hint = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.hint:SetPoint("TOPLEFT", 18, -40); f.hint:SetWidth(480); f.hint:SetJustifyH("LEFT")
  f.hint:SetTextColor(0.80, 0.77, 0.70)
  f.eb = FLT.SkinBlizz(CreateFrame("EditBox", nil, f, "InputBoxTemplate")); f.eb:SetSize(470, 22); f.eb:SetPoint("TOPLEFT", 24, -72)
  f.eb:SetAutoFocus(false); f.eb:SetMaxLetters(400); f.eb:SetFontObject("GameFontHighlightSmall")
  f.eb:SetScript("OnEscapePressed", function() f:Hide() end)
  f.eb:SetScript("OnTextChanged", function(b, user)
    if user and f.readOnly then b:SetText(f.value or ""); b:HighlightText() elseif user then f.copyLink = false end
  end)
  f.eb:SetScript("OnEditFocusGained", function(b) if f.readOnly then b:HighlightText() end end)
  f.eb:SetScript("OnEnterPressed", function() if not f.readOnly and f.go:IsShown() then f.go:Click() end end)
  f.msg = FLT.NewFS(f, nil, "OVERLAY", "GameFontHighlightSmall"); f.msg:SetPoint("TOPLEFT", 24, -102); f.msg:SetWidth(470); f.msg:SetJustifyH("LEFT")
  f.go = UI.GoldButton(f, L["Import"], 120, 24, nil, 12); f.go:SetPoint("BOTTOMRIGHT", -18, 16)
  -- the two planner sites (user 01.11.): left of Import; a click puts the link into the field, selected, so Ctrl+C
  -- copies it (addons cannot write to the clipboard themselves)
  f.sites = CreateFrame("Frame", nil, f); f.sites:SetSize(340, 24); f.sites:SetPoint("BOTTOMLEFT", 18, 16)
  local prev
  for _, site in ipairs({ { "talentsforever.com", "https://talentsforever.com/" }, { "wowforevertalents.com", "https://wowforevertalents.com/" } }) do
    local b = UI.GoldButton(f.sites, site[1], 165, 24, nil, 11)
    if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("LEFT") end
    prev = b
    b:SetScript("OnClick", function()
      f.eb:SetText(site[2]); f.eb:SetFocus(); f.eb:HighlightText(); f.copyLink = true
      f.msg:SetText("|cff66ff66" .. L["Selected: Ctrl+C copies the link."] .. "|r")
    end)
  end
  -- after Ctrl+C on such a link: empty the field for the build link and say so (user 01.11.); a moment later, so the
  -- edit box copies first
  f.eb:HookScript("OnKeyDown", function(b, key)
    if f.copyLink and key == "C" and IsControlKeyDown and IsControlKeyDown() then
      f.copyLink = false
      C_Timer.After(0.05, function() b:SetText(""); f.msg:SetText("|cff66ff66" .. L["Link copied."] .. "|r " .. L["Paste your build link here when it is done."]) end)
    end
  end)
  if UISpecialFrames then table.insert(UISpecialFrames, "OneForAllTalentCode") end
  f:Hide()
  codeFrame = f
  return f
end
function TC.ShowExport(text)
  local f = codeWindow()
  f.readOnly, f.value = true, text
  f.title:SetText(L["Export build"])
  f.hint:SetText(L["Ctrl+C copies the build. Paste it into Import (Talent Trees) to load it again, or share it."])
  f.eb:SetText(text); f.msg:SetText(""); f.go:Hide(); f.sites:Hide(); f.copyLink = false
  f:Show(); f:Raise(); f.eb:SetFocus(); f.eb:HighlightText()
end
function TC.ShowImport(onImport)
  local f = codeWindow()
  f.readOnly, f.value = false, nil
  f.title:SetText(L["Import build"])
  f.hint:SetText(L["Paste a build link of talentsforever.com or wowforevertalents.com, or an OneForAll build string (Ctrl+V)."])
  f.eb:SetText(""); f.msg:SetText(""); f.go:Show(); f.sites:Show(); f.copyLink = false
  f.go:SetScript("OnClick", function()
    local err = onImport(f.eb:GetText())
    if err then f.msg:SetText("|cffff6040" .. err .. "|r") else f:Hide() end
  end)
  f:Show(); f:Raise(); f.eb:SetFocus()
end

function FLT:CreateTalentPlannerPanel(parent)
  local panel=CreateFrame("Frame",nil,parent)
  local UI=FLT.UI
  UI.PlacePanel(panel,parent)
  panel:Hide()

  -- Title band (mirrored banner art, so the mage is visible on the right).
  UI.TitleBand(panel,{ emblem=ASSET_ROOT.."emblem_talents", art=ASSET_ROOT.."talents_banner",
    title=L["Talent Trees"], subtitle=L["Plan talents for every class. See your next spells to learn."], fadeRight=60 })

  local selectedClass=select(3,UnitClass("player"))
  selectedClass=tonumber(selectedClass)
  if not classByID(selectedClass) then selectedClass=8 end
  local classButtons={}
  local nodeButtons={}
  local treePanels={}
  local statusText
  local summary={}
  local currentConfig,currentSpec
  local currentMeta,currentPrereqs={},{}
  local stateIsValid,legalOrder -- forward (Import uses them)
  local treeOffset={0,0,0}

  local function gridLeft(treeIndex,col)
    return GRID_X0+(col-1)*GRID_X_STEP+(treeOffset[treeIndex] or 0)
  end

  -- Class selector lives in a narrow left rail. This frees a full horizontal
  -- row and gives the talent trees more vertical room.
  -- ht8 (user 30.10.): the same side list as every tab: emblem and name, the classes, then the preset actions
  local rail,cy=UI.SideNav(panel,-74,"emblem_talents",L["Talent Trees"])
  -- the addon's search opens a class's trees (UI/Search.lua, 6.13.0-beta13)
  FLT.UI.TalentsClass=function(id) local b=classButtons[id]; local f=b and b:GetScript("OnClick"); if f then f(b,"LeftButton") end end
  for _,c in ipairs(CLASSES) do
    local b; b,cy=UI.NavEntry(rail,cy,className(c),"Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"); classButtons[c.id]=b
    -- class crest from the character-creation atlas (slightly cropped)
    local tc=type(CLASS_ICON_TCOORDS)=="table" and CLASS_ICON_TCOORDS[c.token]
    if tc and b.icon then
      local dx,dy=(tc[2]-tc[1])*0.06,(tc[4]-tc[3])*0.06
      b.icon:SetTexCoord(tc[1]+dx,tc[2]-dx,tc[3]+dy,tc[4]-dy)
    elseif b.icon then b.icon:Hide(); b._label:SetPoint("LEFT",10,0) end
    local classID=c.id
    b:SetScript("OnClick",function() selectedClass=classID; panel:RefreshTalentPlanner() end)
  end

  local header=CreateFrame("Frame",nil,panel)
  header:SetPoint("TOPLEFT",182,-74); header:SetSize(816,22) -- slimmer bars, more height for the trees (user 27.10.)
  -- ht7 (user 30.10.: the boxes above and below the trees were too heavy): plain text, no box
  local headerStatOrder={"level","available","spent","remaining"}
  local function stat(label)
    local f=FLT.NewFS(header, nil,"OVERLAY","GameFontHighlightSmall")
    f:SetJustifyH("CENTER")
    f:SetText(label)
    return f
  end
  summary.level=stat(string.format(L["Level: %d"],9)); summary.available=stat(string.format(L["Available: %d"],51)); summary.spent=stat(string.format(L["Spent: %d"],0)); summary.remaining=stat(string.format(L["Remaining: %d"],51))

  local function layoutHeaderStats()
    local w=header:GetWidth() or 0
    if w<=0 then return end
    local margin=72
    local span=math.max(0,w-(margin*2))
    for i,key in ipairs(headerStatOrder) do
      local f=summary[key]
      if f then
        local x=margin+((i-1)*(span/3))-(w/2)
        f:ClearAllPoints()
        f:SetPoint("CENTER",header,"CENTER",x,0)
      end
    end
  end

  -- Presets: a drop-down with all of them and "New preset" / "Rename" / "Delete" (6.24.0, user 29.12.2026: two fixed ones were not
  -- enough), Save preset and Reset preset below it as list entries (both with a confirmation)
  local activePreset={} -- classID -> index (starts at 1 every session)
  local function presetIndex() return activePreset[selectedClass] or 1 end
  local function openPreset() return presetsFor(selectedClass)[presetIndex()] end
  cy=UI.NavSeparator(rail,cy)
  local presetButton=UI.GoldButton(rail,"",UI.NAV.entryW,24,nil,12); presetButton:SetPoint("TOPLEFT",UI.NAV.entryX,cy-1)
  presetButton._label:SetWidth(UI.NAV.entryW-34); if presetButton._label.SetWordWrap then presetButton._label:SetWordWrap(false) end
  do
    local ar=presetButton:CreateTexture(nil,"OVERLAY"); ar:SetSize(14,14); ar:SetPoint("RIGHT",-6,0); FLT.SetTex(ar,ASSET_ROOT.."chevron"); ar:SetTexCoord(0,0.5,0,1)
    UI.NewMark(presetButton,string.format(L["New in OneForAll %s."],"6.24.0")):SetPoint("RIGHT",presetButton,"TOPRIGHT",2,-1)
  end
  local function choosePreset(i)
    activePreset[selectedClass]=i
    copyInto(stateFor(selectedClass),presetsFor(selectedClass)[i])
    panel:RefreshTalentPlanner()
  end
  -- before the shown talents are replaced: ask when they are not saved (user 29.12.2026); an answer that comes after another preset
  -- was opened does nothing
  local function leavePreset(classID,go)
    local function open() return presetsFor(classID)[activePreset[classID] or 1] end
    local p=open()
    if samePlan(stateFor(classID),p) then return go() end
    UI.Confirm(string.format(L["%s%s|r has unsaved changes. They are lost when you open another preset."],FLT.SkinHex("ffd200"),presetName(p)),function() if open()==p then go() end end,L["Discard"],nil,
      L["Save"],function() if open()~=p then return end; copyInto(p,stateFor(classID)); if FLT.TalentGuide then FLT.TalentGuide.Refresh() end; go() end)
  end
  local function presetsChanged() if FLT.TalentGuide then FLT.TalentGuide.Refresh() end end
  -- a name as it is saved: no colour codes, nil when empty or the default; a taken one gets a number
  local function cleanName(list,text,own)
    local name=tostring(text or ""):gsub("|",""):match("^%s*(.-)%s*$")
    local default=string.format(L["Preset %d"],own.id)
    if name=="" then name=default end
    local try,n=name,1
    local function taken(t) for _,p in ipairs(list) do if p~=own and presetName(p)==t then return true end end end
    while taken(try) do n=n+1; try=name.." "..n end
    return try~=default and try or nil
  end
  local function newPreset()
    local classID,list=selectedClass,presetsFor(selectedClass)
    local id=(list.last or #list)+1
    local function add(text,copy)
      if #list>=MAX_PRESETS then return end
      local id=(list.last or #list)+1
      local p={ranks={},entries={},id=id}
      p.name=cleanName(list,text,p)
      if copy then copyInto(p,stateFor(classID)) end
      list[#list+1]=p; list.last=id
      selectedClass=classID; choosePreset(#list)
    end
    UI.AskText(L["New preset"],string.format(L["Start with the talents shown for %s, or with an empty tree?"],className(classByID(classID))),{
      input=string.format(L["Preset %d"],id), okLabel=L["Shown talents"], altLabel=L["Empty"],
      onOK=function(text) add(text,true) end, onAlt=function(text) leavePreset(classID,function() add(text,false) end) end })
  end
  local function renamePreset()
    local list,p=presetsFor(selectedClass),openPreset()
    UI.AskText(L["Rename preset"],string.format(L["New name for the preset \"%s\"."],presetName(p)),{ input=presetName(p), okLabel=L["Rename"],
      onOK=function(text) p.name=cleanName(list,text,p); panel:RefreshTalentPlanner(); presetsChanged() end })
  end
  local function deletePreset()
    local classID,list,p=selectedClass,presetsFor(selectedClass),openPreset()
    UI.Confirm(string.format(L["Delete the preset %s%s|r for %s?"],FLT.SkinHex("ffd200"),presetName(p),className(classByID(classID))),function()
      for i,q in ipairs(list) do
        if q==p and #list>1 then
          local open=activePreset[classID] or 1
          table.remove(list,i)
          if i==open then selectedClass=classID; choosePreset(math.max(1,i-1))
          else if i<open then activePreset[classID]=open-1 end; panel:RefreshTalentPlanner() end -- (another one was opened meanwhile)
          presetsChanged(); return
        end
      end
    end,L["Delete"])
  end
  presetButton:SetScript("OnClick",function(self)
    local list=presetsFor(selectedClass); local opts={}
    for i,p in ipairs(list) do opts[i]={key=i,label=presetName(p)} end
    opts[#opts+1]={header=true,label=L["Presets"]}
    if #list<MAX_PRESETS then opts[#opts+1]={key="new",label=L["New preset"]} end
    opts[#opts+1]={key="rename",label=L["Rename preset"]}
    if #list>1 then opts[#opts+1]={key="delete",label=L["Delete preset"]} end
    UI.OpenDropDown(self,opts,presetIndex(),function(k)
      if k=="new" then newPreset() elseif k=="rename" then renamePreset() elseif k=="delete" then deletePreset() elseif k then
        local classID,p=selectedClass,list[k]
        leavePreset(classID,function()
          selectedClass=classID
          for i,q in ipairs(list) do if q==p then choosePreset(i) end end
        end)
      end
    end)
  end)
  presetButton:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:AddLine(presetName(openPreset()),1,0.82,0)
    GameTooltip:AddLine(L["Your presets for this class: choose, create, rename or delete one."],1,1,1,true)
    GameTooltip:AddLine(L["The game's talent window (N) can mark the next talent of a preset: switch on \"Next talent in the talent window\" in Quality of Life."],0.7,0.7,0.7,true); GameTooltip:Show()
  end)
  presetButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
  cy=cy-UI.NAV.step
  local unsaved=FLT.NewFS(rail, nil,"OVERLAY","GameFontDisableSmall"); unsaved:SetWidth(200); unsaved:SetJustifyH("LEFT")
  local save; save,cy=UI.NavEntry(rail,cy,L["Save preset"],"Interface\\Icons\\INV_Scroll_03") save._noSearch=true
  save:SetScript("OnClick",function()
    local classID,p=selectedClass,openPreset()
    local now={ranks={},entries={}}; copyInto(now,stateFor(classID)) -- what is shown at the click, not at the answer
    UI.Confirm(string.format(L["Save the current talents as %s%s|r for %s?\nThe saved preset is replaced."],FLT.SkinHex("ffd200"),presetName(p),className(classByID(classID))),function()
      copyInto(p,now); panel:RefreshTalentPlanner(); presetsChanged()
    end,L["Save"])
  end)
  local reset; reset,cy=UI.NavEntry(rail,cy,L["Reset preset"],"Interface\\Icons\\INV_Misc_PocketWatch_01") reset._noSearch=true
  reset:SetScript("OnClick",function()
    local classID,p=selectedClass,openPreset()
    UI.Confirm(string.format(L["Reset %s%s|r for %s?\nAll talent points of this preset are removed."],FLT.SkinHex("ffd200"),presetName(p),className(classByID(classID))),function()
      local none={ranks={},entries={}}; copyInto(p,none)
      if presetsFor(classID)[activePreset[classID] or 1]==p then copyInto(stateFor(classID),none) end
      panel:RefreshTalentPlanner(); presetsChanged()
    end,L["Reset"])
  end)
  -- Import / Export (5.7.3, user 27.10.)
  local imp; imp,cy=UI.NavEntry(rail,cy,L["Import build"],"Interface\\Icons\\INV_Letter_15") imp._noSearch=true
  local exp; exp,cy=UI.NavEntry(rail,cy,L["Export build"],"Interface\\Icons\\INV_Letter_09") exp._noSearch=true
  for _,b in ipairs({imp,exp}) do
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
  end
  imp:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:AddLine(L["Import build"],1,0.82,0)
    GameTooltip:AddLine(L["Load a build from a talentsforever.com or wowforevertalents.com link, or an OneForAll build string."],1,1,1,true); GameTooltip:Show()
  end)
  exp:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:AddLine(L["Export build"],1,0.82,0)
    GameTooltip:AddLine(L["The talents shown here as a short text to copy and share. Import reads it again."],1,1,1,true); GameTooltip:Show()
  end)
  exp:SetScript("OnClick",function()
    local st=stateFor(selectedClass); local ranks={}
    for nodeID,m in pairs(currentMeta) do local r=st.ranks[nodeID] or 0; if r>0 and m.key then ranks[m.key]=r end end
    local keys={}
    for i,e in ipairs(pointOrder(st)) do keys[i]=currentMeta[e.nodeID] and currentMeta[e.nodeID].key or "?" end
    local text=TC.Encode(selectedClass,ranks,keys)
    if text then TC.ShowExport(text) end
  end)
  imp:SetScript("OnClick",function()
    TC.ShowImport(function(text)
      local classID,trees,code=TC.Parse(text)
      if not classID then return trees end
      selectedClass=classID
      panel:RefreshTalentPlanner() -- the trees of that class, so its talents have node IDs
      local byKey={}
      for nodeID,m in pairs(currentMeta) do if m.key then byKey[m.key]=m end end
      local st=stateFor(classID)
      local want=TC.Ranks(classID,trees)
      local new={ranks={},entries={}}
      for key,r in pairs(want) do
        local m=byKey[key]
        if not m then return L["A talent of this build was not found in the game's talent trees."] end
        new.ranks[m.id]=r; new.entries[m.id]=m.entryID
      end
      if not stateIsValid(new) then return L["The build skips required points or talents (made for another game version?)."] end
      -- the point order of the link, placed point by point like clicks; an order the trees do not allow is left out, the
      -- build itself is still imported
      local keys=TC.Order(classID,trees,code)
      if keys then
        for i,key in ipairs(keys) do keys[i]=byKey[key].id end
        new.order=legalOrder(keys)
      end
      copyInto(st,new)
      panel:RefreshTalentPlanner()
      local class=classByID(classID)
      statusText:SetText(string.format(L["Build imported for %s - Save Preset keeps it."],className(class)))
    end)
  end)
  local fillOrder -- the point order strip under the trees (below, with the footer)
  local function updatePresetButtons()
    local p=openPreset()
    presetButton:SetLabel(presetName(p)); presetButton:SetWidth(UI.NAV.entryW)
    local dirty=not samePlan(stateFor(selectedClass),p)
    unsaved:SetText(dirty and ("|cffff9933"..L["Unsaved changes"].."|r") or "")
  end
  -- first look at a class this session: show its preset 1
  local loaded={}
  local function ensureLoaded()
    if loaded[selectedClass] then return end
    loaded[selectedClass]=true
    activePreset[selectedClass]=1
    copyInto(stateFor(selectedClass),presetsFor(selectedClass)[1])
  end

  local treeTop=-100
  for i=1,3 do
    local p=CreateFrame("Frame",nil,panel); treePanels[i]=p
    p:SetPoint("TOPLEFT",182+(i-1)*TREE_STEP,treeTop); p:SetSize(TREE_W,483)
    UI.FramedPanel(p)
    treeArt(p,TREE_W-6,477,3)
    local title=FLT.NewFS(p, nil,"OVERLAY","GameFontNormalLarge"); title:SetPoint("TOP",0,-9); title:SetText(string.format(L["Tree %d"],i)); title:SetTextColor(FLT.TextC(1,0.82,0.20)); p.title=title
    local pts=FLT.NewFS(p, nil,"OVERLAY","GameFontNormalSmall"); pts:SetPoint("TOP",0,-31); pts:SetText(string.format(L["%d points"],0)); pts:SetTextColor(FLT.TextC(0.72,0.72,0.72)); p.points=pts
  end

  local footer=CreateFrame("Frame",nil,panel)
  footer:SetPoint("TOPLEFT",182,-587); footer:SetSize(816,24) -- stays under the trees in a taller window (user 22.10.)
  -- ht7: no box; the preset controls live here now (they were a pile in the class list, user 30.10.): "Preset 1 2" and
  -- small Save / Reset / Import / Export on the left, the click hint on the right; the points per tree stand in the trees
  statusText=FLT.NewFS(footer, nil,"OVERLAY","GameFontHighlightSmall")
  statusText:SetPoint("CENTER",-25,0); statusText:SetWidth(560); statusText:SetJustifyH("CENTER"); statusText:SetAlpha(0)
  local clickHint=FLT.NewFS(footer, nil,"OVERLAY","GameFontDisableSmall")
  clickHint:SetPoint("RIGHT",-6,0); clickHint:SetJustifyH("RIGHT"); clickHint:SetText(L["Left click + / right click -"])
  -- ht8: the preset actions moved back into the side list; "Unsaved changes" stays here, under the trees
  unsaved:SetParent(footer); unsaved:ClearAllPoints(); unsaved:SetPoint("LEFT", footer, "LEFT", 6, 0)
  -- the point order as a row of small talent icons under the trees, level 10 first (6.5.0-beta3, user 29.11.: "die order sollte
  -- einfach unter den talenttrees als kleine symbole angezeigt werden" - the list window of beta1 did not work in practice).
  -- 51 points (level 10-60) x 14 = 714 px, right-aligned so "Unsaved changes" keeps the left end; tooltip = level, talent, rank
  local ORD_STEP, ORD_MAX = 14, 51
  local ordIcons, ordMore = {}, nil
  local ordEmpty=FLT.NewFS(footer, nil,"OVERLAY","GameFontDisableSmall"); ordEmpty:SetPoint("LEFT",footer,"LEFT",130,0); ordEmpty:SetPoint("RIGHT",clickHint,"LEFT",-12,0)
  ordEmpty:SetJustifyH("LEFT"); ordEmpty:SetText(L["Click the talents in the order you want to spend the points - their icons line up here."])
  local function ordTip(self)
    GameTooltip:SetOwner(self,"ANCHOR_TOP")
    if self.level then
      GameTooltip:AddLine(string.format(L["Level %d"],self.level),1,0.82,0)
      GameTooltip:AddLine(string.format("%s  %d/%d",self.tname or "?",self.rank or 1,self.maxRank or 1),1,1,1)
      GameTooltip:AddLine(L["Which talent to take at which level, in the order you clicked the talents. Saved with the preset."],0.7,0.7,0.7,true)
    else
      GameTooltip:AddLine(L["Point order"],1,0.82,0)
      GameTooltip:AddLine(string.format(L["%d points without an order (planned before or imported) - remove and add them again to place them."],self.missing or 0),1,1,1,true)
    end
    GameTooltip:Show()
  end
  local function ordIcon(i)
    local b=ordIcons[i]
    if b then return b end
    b=CreateFrame("Frame",nil,footer); b:SetSize(ORD_STEP-1,ORD_STEP-1); b:EnableMouse(true)
    b:SetPoint("RIGHT",footer,"RIGHT",-(ORD_MAX-i)*ORD_STEP-2,0)
    local bg=b:CreateTexture(nil,"BACKGROUND"); bg:SetPoint("TOPLEFT",-1,1); bg:SetPoint("BOTTOMRIGHT",1,-1); bg:SetColorTexture(0,0,0,0.85)
    b.icon=b:CreateTexture(nil,"ARTWORK"); b.icon:SetAllPoints(); b.icon:SetTexCoord(0.08,0.92,0.08,0.92)
    b:SetScript("OnEnter",ordTip); b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    ordIcons[i]=b
    return b
  end
  fillOrder=function()
    local st=stateFor(selectedClass); local list=pointOrder(st)
    local n=math.min(#list,ORD_MAX)
    for i=1,n do
      local e=list[i]; local m=currentMeta[e.nodeID]; local b=ordIcon(i)
      b.level, b.tname, b.rank, b.maxRank = 9+i, m and m.name, e.rank, m and m.maxRanks or 1
      FLT.SetTex(b.icon, m and m.icon or "Interface\\Icons\\INV_Misc_QuestionMark"); b:Show()
    end
    for i=n+1,#ordIcons do ordIcons[i]:Hide() end
    local missing=spent(st)-#list
    if missing>0 and n<ORD_MAX then
      if not ordMore then
        ordMore=CreateFrame("Frame",nil,footer); ordMore:SetSize(26,14); ordMore:EnableMouse(true)
        ordMore.text=FLT.NewFS(ordMore,nil,"OVERLAY","GameFontDisableSmall"); ordMore.text:SetPoint("LEFT")
        ordMore:SetScript("OnEnter",ordTip); ordMore:SetScript("OnLeave",function() GameTooltip:Hide() end)
      end
      ordMore.missing=missing; ordMore.text:SetText("+"..missing)
      ordMore:ClearAllPoints(); ordMore:SetPoint("LEFT",footer,"RIGHT",-(ORD_MAX-n)*ORD_STEP+2,0); ordMore:Show()
    elseif ordMore then ordMore:Hide() end
    ordEmpty:SetShown(n==0 and missing<=0); clickHint:SetShown(n==0)
  end

  local function ensureNodeButton(index)
    if nodeButtons[index] then return nodeButtons[index] end
    local b=CreateFrame("Button",nil,panel); nodeButtons[index]=b; b:SetSize(TALENT_BUTTON_SIZE,TALENT_BUTTON_SIZE); b:RegisterForClicks("LeftButtonUp","RightButtonUp")

    -- Talent button: soft glow (learned), icon with slightly rounded corners,
    -- a thin metal frame tinted by state, rank in a small dark badge.
    local glow=b:CreateTexture(nil,"BACKGROUND")
    FLT.SetTex(glow, ASSET_ROOT.."talent_glow"); glow:SetPoint("TOPLEFT",-9,9); glow:SetPoint("BOTTOMRIGHT",9,-9)
    glow:SetVertexColor(FLT.SkinC(1,0.78,0.30,0.75)); glow:Hide(); b.glow=glow
    local shadow=b:CreateTexture(nil,"BACKGROUND",nil,1); shadow:SetColorTexture(FLT.SkinC(0,0,0,0.55))
    shadow:SetPoint("TOPLEFT",2,-2); shadow:SetPoint("BOTTOMRIGHT",-2,2); b.shadow=shadow

    local ic=b:CreateTexture(nil,"ARTWORK")
    ic:SetPoint("TOPLEFT",TALENT_ICON_INSET,-TALENT_ICON_INSET)
    ic:SetPoint("BOTTOMRIGHT",-TALENT_ICON_INSET,TALENT_ICON_INSET)
    ic:SetTexCoord(0.07,0.93,0.07,0.93); b.icon=ic
    if b.CreateMaskTexture and ic.AddMaskTexture then
      local mask=b:CreateMaskTexture()
      FLT.SetTex(mask, ASSET_ROOT.."talent_icon_mask2","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
      mask:SetAllPoints(ic)
      ic:AddMaskTexture(mask)
      b.iconMask=mask
    end

    local slot=b:CreateTexture(nil,"OVERLAY")
    FLT.SetTex(slot, ASSET_ROOT.."talent_frame"); slot:SetAllPoints()
    slot:SetVertexColor(FLT.SkinC(0.66,0.48,0.16,0.98)); b.slot=slot

    local hi=b:CreateTexture(nil,"HIGHLIGHT")
    FLT.SetTex(hi, ASSET_ROOT.."talent_frame"); hi:SetAllPoints(); hi:SetVertexColor(FLT.SkinC(1,0.86,0.40,0.85)); hi:SetBlendMode("ADD")
    b:SetHighlightTexture(hi)

    -- Rank badge on its own child frame: the button's HIGHLIGHT layer (gold frame
    -- on mouseover) is drawn above all of the button's own layers and would
    -- otherwise cover the "2/3". The child frame takes no mouse input.
    local top=CreateFrame("Frame",nil,b); top:SetAllPoints(); top:SetFrameLevel(b:GetFrameLevel()+2); b.rankHolder=top
    local badge=top:CreateTexture(nil,"OVERLAY",nil,2); FLT.SetTex(badge, ASSET_ROOT.."rr_fill"); badge:SetVertexColor(FLT.SkinC(0.04,0.035,0.03,0.92))
    badge:SetSize(24,13); badge:SetPoint("BOTTOMRIGHT",3,-3); b.badge=badge
    local rank=FLT.NewFS(top, nil,"OVERLAY","NumberFontNormalSmall"); rank:SetDrawLayer("OVERLAY",3); rank:SetPoint("CENTER",badge,"CENTER",0,0); rank:SetShadowOffset(1,-1); b.rank=rank
    return b
  end

  -- Connection lines are pooled per tree panel: textures are reused on every
  -- refresh instead of creating new ones for each click.
  local linePools={{},{},{}}
  local lineUsed={0,0,0}
  local function clearConnections()
    for i=1,3 do
      for _,t in ipairs(linePools[i]) do t:Hide() end
      lineUsed[i]=0
    end
  end
  local function lineTexture(treeIndex)
    lineUsed[treeIndex]=lineUsed[treeIndex]+1
    local t=linePools[treeIndex][lineUsed[treeIndex]]
    if not t then
      t=treePanels[treeIndex]:CreateTexture(nil,"ARTWORK")
      linePools[treeIndex][lineUsed[treeIndex]]=t
    end
    t:ClearAllPoints(); t:Show()
    return t
  end

  local function addConnectionSegment(treeIndex, x, y, w, h, active)
    local parent=treePanels[treeIndex]
    local shadow=lineTexture(treeIndex)
    shadow:SetColorTexture(FLT.SkinC(0,0,0,0.45))
    shadow:SetPoint("TOPLEFT",parent,"TOPLEFT",x+1,-(y-1)); shadow:SetSize(math.max(2,w),math.max(2,h))

    local t=lineTexture(treeIndex)
    t:SetColorTexture(FLT.SkinC(active and 0.92 or 0.42,active and 0.72 or 0.36,0.24,active and 0.95 or 0.72))
    t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y); t:SetSize(math.max(2,w),math.max(2,h))
  end

  local function pointsAbove(st, treeIndex, row)
    local n=0
    for nodeID,rank in pairs(st.ranks) do
      local m=currentMeta[nodeID]
      if m and m.tree==treeIndex and m.row<row then n=n+(rank or 0) end
    end
    return n
  end

  local function requirementsMet(meta, st)
    if not meta then return false,L["Talent data unavailable"] end
    local required=math.max(0,(meta.row-1)*5)
    local above=pointsAbove(st,meta.tree,meta.row)
    if above<required then
      return false,string.format(L["Requires %d points in earlier rows of this tree"],required)
    end
    for _,parentID in ipairs(currentPrereqs[meta.id] or {}) do
      local pm=currentMeta[parentID]
      local have=st.ranks[parentID] or 0
      local need=(pm and pm.maxRanks) or 1
      if have<need then
        return false,string.format(L["Requires %s %d/%d"],(pm and pm.name) or L["prerequisite talent"],have,need)
      end
    end
    return true
  end

  -- a point order in which every point is allowed when it comes: one that comes too early waits until its row and arrow are open.
  -- nil when some points can never be placed (a part of the plan has no order)
  function legalOrder(order)
    local sim,out,rest={ranks={}},{},{}
    for i,nodeID in ipairs(order) do rest[i]=nodeID end
    while #rest>0 do
      local at
      for i,nodeID in ipairs(rest) do if requirementsMet(currentMeta[nodeID],sim) then at=i; break end end
      if not at then return nil end
      local nodeID=table.remove(rest,at)
      sim.ranks[nodeID]=(sim.ranks[nodeID] or 0)+1; out[#out+1]=nodeID
    end
    return out
  end

  function stateIsValid(st, treeIndex)
    for nodeID,rank in pairs(st.ranks) do
      local m=currentMeta[nodeID]
      if rank and rank>0 and m and (not treeIndex or m.tree==treeIndex) then
        local ok=requirementsMet(m,st)
        if not ok then return false end
      end
    end
    return true
  end

  local function buildPrerequisitesAndConnections(st, useReference)
    wipe(currentPrereqs)
    clearConnections()
    local pairsSeen={}
    local pairsList={}
    local function addPair(parent,child)
      if not parent or not child or parent==child or parent.tree~=child.tree then return end
      local key=parent.id..":"..child.id
      if pairsSeen[key] then return end
      pairsSeen[key]=true
      currentPrereqs[child.id]=currentPrereqs[child.id] or {}
      currentPrereqs[child.id][#currentPrereqs[child.id]+1]=parent.id
      pairsList[#pairsList+1]={parent=parent,child=child}
    end

    if useReference then
      -- Prerequisites come from TalentData.lua (matched by talent name).
      local byKey={}
      for _,m in pairs(currentMeta) do if m.key then byKey[m.key]=m end end
      for _,m in pairs(currentMeta) do
        if m.req then addPair(byKey[m.req],m) end
      end
      -- talents the reference does not know (6.1.1): their arrows from the client's own talent graph
      for _,m in pairs(currentMeta) do
        for _,edge in ipairs((m.node.info and m.node.info.visibleEdges) or {}) do
          local target=edge.targetNode or edge.targetNodeID or edge.targetNodeId or edge.nodeID
          if type(target)=="table" then target=target.nodeID or target.ID or target.id end
          local other=currentMeta[target]
          if other and (m.clientOnly or other.clientOnly) then
            if m.row<other.row then addPair(m,other) elseif other.row<m.row then addPair(other,m) end
          end
        end
      end
    else
      -- Fallback: use the live client talent graph.
      for _,m in pairs(currentMeta) do
        for _,edge in ipairs((m.node.info and m.node.info.visibleEdges) or {}) do
          local target=edge.targetNode or edge.targetNodeID or edge.targetNodeId or edge.nodeID
          if type(target)=="table" then target=target.nodeID or target.ID or target.id end
          local other=currentMeta[target]
          if other then
            if m.row<other.row then addPair(m,other) elseif other.row<m.row then addPair(other,m) end
          end
        end
      end
    end

    for _,pair in ipairs(pairsList) do
      local a,b=pair.parent,pair.child
      local active=(st.ranks[a.id] or 0)>=(a.maxRanks or 1)
      local x1=gridLeft(a.tree,a.col)+(TALENT_BUTTON_SIZE/2)
      local x2=gridLeft(b.tree,b.col)+(TALENT_BUTTON_SIZE/2)
      if a.row==b.row then
        -- Same row (e.g. Paladin Divine Precision <- Holy Shock): horizontal
        -- line between the two buttons at mid height.
        local ymid=GRID_Y0+(a.row-1)*GRID_Y_STEP+(TALENT_BUTTON_SIZE/2)-1
        local left=math.min(x1,x2)+(TALENT_BUTTON_SIZE/2)
        local right=math.max(x1,x2)-(TALENT_BUTTON_SIZE/2)
        if right>left then addConnectionSegment(a.tree,left,ymid,right-left,3,active) end
      else
        local y1=GRID_Y0+(a.row-1)*GRID_Y_STEP+TALENT_BUTTON_SIZE
        local y2=GRID_Y0+(b.row-1)*GRID_Y_STEP
        if y2>y1 then addConnectionSegment(a.tree,x1-1,y1,3,y2-y1,active) end
        if x1~=x2 then
          local minx=math.min(x1,x2); addConnectionSegment(a.tree,minx,y2-1,math.abs(x2-x1),3,active)
        end
      end
    end
  end

  local function refreshPreview()
    for _,b in ipairs(nodeButtons) do b:Hide(); b.node=nil end
    clearConnections()
    wipe(currentMeta); wipe(currentPrereqs)
    local class=classByID(selectedClass); if not class then return end
    for cid,b in pairs(classButtons) do b:SetActive(cid==selectedClass) end
    local st=stateFor(selectedClass)
    local s=spent(st)
    summary.level:SetText(string.format(L["Level: %d"],math.min(60,9+s)))
    summary.spent:SetText(string.format(L["Spent: %d"],s)); summary.remaining:SetText(string.format(L["Remaining: %d"],math.max(0,51-s)))
    for i=1,3 do
      treePanels[i].title:SetText(treeName(class,i)); treePanels[i].points:SetText(string.format(L["%d points"],0))
      setTreeArt(treePanels[i],TREE_ART[class.token] and TREE_ART[class.token][i])
    end

    currentSpec=getSpecID(selectedClass)
    if not currentSpec then statusText:SetText(string.format(L["No Forever talent specialization data was found for %s."],className(class))); return end
    local configID,err=applyPreview(currentSpec,st)
    if not configID then configID,err=applyPreview(currentSpec,{ranks={},entries={}}) end
    currentConfig=configID
    if not configID then statusText:SetText(string.format(L["Talent planner unavailable: %s"],tostring(err or L["unknown client API error"]))); return end

    local groups,all=collectNodes(configID)
    local currentNodes={}
    for _,n in ipairs(all) do currentNodes[n.id]=n; gone[n.id]=nil end
    -- Saved plans may reference nodes that no longer exist after a client
    -- update; drop them so point totals stay correct.
    if #all>0 then
      for nodeID in pairs(st.ranks) do
        if not currentNodes[nodeID] then gone[nodeID]=true; st.ranks[nodeID]=nil; st.entries[nodeID]=nil end
      end
    end
    local placed,unmatched=referenceLayout(configID,all,selectedClass,st)
    local useReference=placed~=nil
    if not placed then
      placed=FLT.TalentFallbackLayout(groups,all,class,configID)
      unmatched=nil
    end

    -- Trees that only use three of the four columns are centered.
    local maxCol={0,0,0}
    for _,p in ipairs(placed) do maxCol[p.tree]=math.max(maxCol[p.tree],p.col) end
    for i=1,3 do treeOffset[i]=(maxCol[i]>0 and maxCol[i]<=3) and math.floor(GRID_X_STEP/2) or 0 end

    local perTree={0,0,0}
    for slot,p in ipairs(placed) do
      local n=p.node
      local b=ensureNodeButton(slot); b.node=n
      local ni=n.info
      local entryID,_,sid,name,icon=entryDetails(configID,ni,st.entries[n.id])
      st.entries[n.id]=entryID or st.entries[n.id]
      -- the reference ranks win (6.2.7, Discord 13.11.: the client's "Improved Serpent Sting" node says 5 ranks, the talent in
      -- the game - Improved Stings - has 3); the client's only for talents our data does not know
      b.name=name; b.entryID=entryID; b.spellID=sid; b.maxRanks=(not p.clientOnly and p.maxRanks) or ni.maxRanks or p.maxRanks or 1
      currentMeta[n.id]={id=n.id,tree=p.tree,row=p.row,col=p.col,node=n,button=b,maxRanks=b.maxRanks,name=name,icon=icon,entryID=entryID,key=p.key,req=p.req,clientOnly=p.clientOnly}
      perTree[p.tree]=perTree[p.tree]+(st.ranks[n.id] or 0)
      FLT.SetTex(b.icon, icon)
      b:ClearAllPoints(); b:SetParent(treePanels[p.tree]); b:SetPoint("TOPLEFT",gridLeft(p.tree,p.col),-GRID_Y0-(p.row-1)*GRID_Y_STEP); b:Show()
    end

    buildPrerequisitesAndConnections(st,useReference)

    -- Second pass: appearance, interaction and tooltips now use the complete graph.
    -- All 51 points spent: talents without a point turn grey, like on the talent sites (user 27.10.)
    local full=spent(st)>=51
    for nodeID,m in pairs(currentMeta) do
      local b=m.button; local rank=st.ranks[nodeID] or 0
      local unlocked=requirementsMet(m,st) and not full
      b.rank:SetText(string.format("%d/%d",rank,b.maxRanks or 1))
      local er,eg,eb
      if rank>0 then
        b.icon:SetVertexColor(FLT.SkinC(1,1,1,1)); er,eg,eb=0.98,0.76,0.24
      elseif unlocked then
        b.icon:SetVertexColor(FLT.SkinC(0.95,0.95,0.95,1)); er,eg,eb=0.66,0.48,0.16
      else
        b.icon:SetVertexColor(FLT.SkinC(0.40,0.40,0.40,0.82)); er,eg,eb=0.40,0.29,0.10
      end
      if b.icon.SetDesaturated then b.icon:SetDesaturated(full and rank==0) end
      if b.slot then b.slot:SetVertexColor(FLT.SkinC(er,eg,eb,0.98)) end
      if b.glow then b.glow:SetShown(rank>0) end
      if rank>0 and rank>=(b.maxRanks or 1) then b.rank:SetTextColor(FLT.TextC(1,0.82,0.25))
      elseif rank>0 then b.rank:SetTextColor(FLT.TextC(0.45,1,0.45))
      else b.rank:SetTextColor(FLT.TextC(unlocked and 0.92 or 0.6, unlocked and 0.92 or 0.6, unlocked and 0.92 or 0.6)) end

      b:SetScript("OnClick",function(self,mouse)
        local pstate=stateFor(selectedClass); local old=pstate.ranks[nodeID] or 0
        if mouse=="LeftButton" then
          if spent(pstate)>=51 or old>=(self.maxRanks or 1) then return end
          local ok,reason=requirementsMet(m,pstate)
          if not ok then statusText:SetText(reason or L["Requirements not yet met"]); return end
          pstate.ranks[nodeID]=old+1; pstate.entries[nodeID]=self.entryID
          pstate.order=pstate.order or {}; pstate.order[#pstate.order+1]=nodeID
        elseif mouse=="RightButton" then
          if old<=0 then return end
          pstate.ranks[nodeID]=(old-1)>0 and (old-1) or nil
          if not stateIsValid(pstate,m.tree) then
            pstate.ranks[nodeID]=old
            statusText:SetText(L["Remove dependent/lower-row talent points first."])
            return
          end
          for i=#(pstate.order or {}),1,-1 do if pstate.order[i]==nodeID then table.remove(pstate.order,i); break end end
          pstate.order=legalOrder(pstate.order or {}) or pstate.order -- (what came after it may have needed this point)
        end
        panel:RefreshTalentPlanner() -- re-applies the preview loadout
      end)

      b:SetScript("OnEnter",function(self)
        if not currentConfig then return end
        local pstate=stateFor(selectedClass); local r=pstate.ranks[nodeID] or 0
        local ok,reason=requirementsMet(m,pstate)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT"); GameTooltip:ClearLines(); GameTooltip:AddLine(self.name or L["Talent"],1,0.82,0)
        GameTooltip:AddLine(string.format(L["Rank %d/%d"],r,self.maxRanks or 1),0.90,0.90,0.90)
        local showRank=math.max(1,math.min(self.maxRanks or 1,r>0 and r or 1))
        if self.entryID and C_Traits.GetTraitDescription then
          local okd,desc=pcall(C_Traits.GetTraitDescription,self.entryID,showRank)
          if okd and desc and desc~="" then
            GameTooltip:AddLine(desc,0.92,0.92,0.92,true)
          elseif not self.descRetry then
            -- The description is empty until the client has loaded the
            -- talent's spell data. Load it and redraw while still hovered.
            self.descRetry=true
            local btn=self
            local function redraw()
              if GameTooltip:GetOwner()==btn and (not btn.IsMouseOver or btn:IsMouseOver()) then
                local handler=btn:GetScript("OnEnter"); if handler then handler(btn) end
              end
            end
            if btn.spellID and Spell and Spell.CreateFromSpellID then
              local okS,spellObj=pcall(Spell.CreateFromSpellID,Spell,btn.spellID)
              if okS and spellObj and spellObj.ContinueOnSpellLoad then pcall(spellObj.ContinueOnSpellLoad,spellObj,redraw) end
            elseif btn.spellID and C_Spell and C_Spell.RequestLoadSpellData then
              pcall(C_Spell.RequestLoadSpellData,btn.spellID)
            end
            -- Fallback for clients that report the load before the text is ready.
            if C_Timer and C_Timer.After then C_Timer.After(0.15,redraw) end
          end
          if r<(self.maxRanks or 1) then
            local ok2,nextDesc=pcall(C_Traits.GetTraitDescription,self.entryID,r+1)
            if ok2 and nextDesc and nextDesc~="" and nextDesc~=desc then GameTooltip:AddLine(L["Next rank:"],0.65,0.85,1); GameTooltip:AddLine(nextDesc,0.75,0.82,0.92,true) end
          end
        end
        if not ok and r==0 then GameTooltip:AddLine(reason or L["Requirements not yet met"],1,0.30,0.25) end
        GameTooltip:AddLine(" "); GameTooltip:AddLine(L["Left-click: add point"],0.72,0.72,0.72); GameTooltip:AddLine(L["Right-click: remove point"],0.72,0.72,0.72)
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave",function(self) self.descRetry=nil; GameTooltip:Hide() end)
    end

    for i=1,3 do treePanels[i].points:SetText(string.format(L["%d points"],perTree[i] or 0)) end
    s=spent(st)
    summary.level:SetText(string.format(L["Level: %d"],math.min(60,9+s)))
    summary.spent:SetText(string.format(L["Spent: %d"],s)); summary.remaining:SetText(string.format(L["Remaining: %d"],math.max(0,51-s)))
    local line=string.format("%s: %d   |   %s: %d   |   %s: %d",treeName(class,1),perTree[1] or 0,treeName(class,2),perTree[2] or 0,treeName(class,3),perTree[3] or 0)
    if not useReference then
      line=line.."   |cffff8040"..L["(estimated layout: client talents did not match the reference data)"].."|r"
    elseif unmatched and unmatched>0 then
      line=line.."   |cffff8040"..(unmatched==1 and L["(1 client talent not in reference data)"] or string.format(L["(%d client talents not in reference data)"],unmatched)).."|r"
    end
    statusText:SetText(line)
    updatePresetButtons()
  end

  function panel:RefreshTalentPlanner()
    ensureLoaded()
    layoutHeaderStats()
    refreshPreview()
    updatePresetButtons()
    if fillOrder then fillOrder() end
  end
  panel:SetScript("OnShow",panel.RefreshTalentPlanner) -- (6.24.0: the point order was missing until a preset was clicked)
  panel:SetScript("OnSizeChanged",function()
    layoutHeaderStats()
  end)
  return panel
end

FLT.UI.RegisterPanel({ key="talents", label=N"Talent Trees", order=5, tabWidth=132,
  create=function(parent) return FLT:CreateTalentPlannerPanel(parent) end })

