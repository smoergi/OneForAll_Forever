local _, FLT = ...

-- ---------------------------------------------------------------------------
-- The world map opening / closing (6.16.0-beta1, Discord oftiel 11./12.12.2026, "Conflict when using Gamepad Interface"): with the
-- game's Gamepad UI, addon code that runs INSIDE the map's own Show / Hide (WorldMapFrame:HookScript) taints the panel manager - the
-- pad then blocks its own actions (B, interact; SetPreferredGamepadInteractTarget) until /reload, even when the quest log was only
-- opened from the controller's radial menu. Every module asks here instead of hooking the map itself:
--   FLT.OnMapShown(fn) / FLT.OnMapHidden(fn) - fn(WorldMapFrame)
-- With a controller in use (decided once at login) a small frame of ours looks every 0.1 s whether the map is shown; without one the
-- hooks stay as they were (user 12.12.2026: "dann nur wenn gamepad aktiv ist" - nothing changes for mouse players). hooksecurefunc
-- on OnMapChanged / OnCanvasScaleChanged is fine and stays in the modules.
-- ---------------------------------------------------------------------------
-- a controller in use (GamePadEnable alone is 1 also without one, user 06.11.)
local function padActive()
  if not GetCVar or GetCVar("GamePadEnable") ~= "1" then return false end
  local ok, ids = pcall(function() return C_GamePad and C_GamePad.GetAllDeviceIDs and C_GamePad.GetAllDeviceIDs() end)
  return ok and type(ids) == "table" and #ids > 0
end
FLT.PadActive = padActive
local mapOn, mapOff, mapWatch, mapWait = {}, {}, nil, nil
local function mapFire(list)
  for i = 1, #list do
    local ok, err = pcall(list[i], WorldMapFrame)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end
local function mapWatchStart()
  if mapWatch or not (WorldMapFrame and WorldMapFrame.HookScript) then return end
  if IsLoggedIn and not IsLoggedIn() then -- (the controller is known at login)
    if not mapWait then
      mapWait = CreateFrame("Frame"); mapWait:RegisterEvent("PLAYER_LOGIN")
      mapWait:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); mapWatchStart() end)
    end
    return
  end
  if padActive() then
    mapWatch = "poll"
    local shown, t = WorldMapFrame:IsShown() and true or false, 0
    local w = CreateFrame("Frame")
    w:SetScript("OnUpdate", function(_, el)
      t = t + el
      if t < 0.1 then return end
      t = 0
      local now = WorldMapFrame:IsShown() and true or false
      if now ~= shown then shown = now; mapFire(now and mapOn or mapOff) end
    end)
  else
    mapWatch = "hook"
    WorldMapFrame:HookScript("OnShow", function() mapFire(mapOn) end)
    WorldMapFrame:HookScript("OnHide", function() mapFire(mapOff) end)
  end
end
function FLT.OnMapShown(fn) mapOn[#mapOn + 1] = fn; mapWatchStart() end
function FLT.OnMapHidden(fn) mapOff[#mapOff + 1] = fn; mapWatchStart() end
function FLT.MapWatchMode() return mapWatch end -- "hook" / "poll" / nil (tests)
-- the map switched to another zone from our code: C_Map.OpenWorldMap lets the game do it in its own code (no taint; a plain
-- SetMapID from addon code tainted the map with the Gamepad UI) - not in combat (the callers check)
-- (measured by the user 31.12.2026: issecurevariable(WorldMapFrame, "mapID") is true after it, false after C_Timer.After(0, <Blizzard function>))
function FLT.SwitchMap(mapID)
  if C_Map and C_Map.OpenWorldMap and pcall(C_Map.OpenWorldMap, mapID) then return true end
  if WorldMapFrame and WorldMapFrame.SetMapID then return (pcall(WorldMapFrame.SetMapID, WorldMapFrame, mapID)) end
end
-- the player's own "World map" buttons and key: opened through the game's code too; closing, combat and older clients as before
function FLT.ToggleMap()
  local M = WorldMapFrame
  if M and not M:IsShown() and not (InCombatLockdown and InCombatLockdown()) and C_Map and C_Map.OpenWorldMap and pcall(C_Map.OpenWorldMap) then return end
  if ToggleWorldMap then ToggleWorldMap() elseif M then M:Show() end
end
