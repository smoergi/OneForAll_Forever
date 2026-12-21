local _, FLT = ...

-- Player position inside a dungeon - by BEARINGS (6.17.0-beta2, user 14.12.2026: "so und nun bauen wir wieder die dungeon positionen").
--
-- Since the client build 1.60.1.71309 (05.12.2026) the game no longer tells addons the DISTANCE to the navigation target inside
-- instances (C_Navigation.GetDistance needs player position access) - the old locator (6.4.0 - 6.9.0) measured distances and broke.
-- What the game still tells is WHERE the navigation marker of the tracked target sits on the screen (C_Navigation.GetFrame,
-- HasValidScreenPosition, WasClampedToScreen). Flight masters of any continent can be tracked inside an instance and lie in the
-- instance's own coordinates (Data/DungeonAnchors.lua). We track several in turn, note where each marker appears on the screen, and
-- solve one camera that sees all of them there: its place (x, y, z), its turn (yaw) and its tilt (pitch); Levenberg-Marquardt on the
-- screen positions. The player stands in front of the camera by the camera distance. The camera has to stay still while a round is
-- read: moving, turning with the mouse or a marker that moved between two readings starts afresh.
-- With the usual zoomed-out camera every flight master lies at the horizon above the screen, so its marker is CLAMPED to the edge
-- (6.17.0-beta3 recordings). Only markers ON the screen are used (a plain pinhole projection, DL.Project). 6.17.0-beta11: the edge rule
-- of beta5-10 is gone (it came from another addon). Recording 4 (15.12.2026): what counts is the camera's tilt, not its zoom - up to
-- about 20 degrees down enough flight masters stay on the screen, from about 27 degrees all sit above the top edge (they lie on the
-- horizon). Then DL.Steep() is true and the map asks to tilt the camera a little flatter (6.17.0-beta14). All of this file is
-- OneForAll's own.
-- Runs only while a dungeon map of the dungeon you are in is shown and the option is on (QoL "dungeonPos"); the player's own tracked
-- target and the game's marker are given back when it stops. OnUpdate only while running.

local DL = {}
FLT.DungeonLocator = DL
DL.C = 32 * 1600 / 3

local SETTLE = 0.035    -- s after a switch before the marker is read, and at least SETTLE_FRAMES frames (6.17.0-beta23, measured
local SETTLE_FRAMES = 2 -- 15.12.2026 in Ragefire Chasm, 201 switches: the marker sits at its new place from the 2nd frame on, at
                        -- 0.01 s; was 0.09 s guessed. The time limit keeps the switches at about 25 per second (other addons may
                        -- listen to the super-tracking changes)
local KEEP_STILL = 8    -- s readings stay usable while nothing moved
local MIN_READ = 4      -- markers ON the screen since the camera stood still before a solve (2 values each, 5 unknowns)
local MAX_RMS = 8       -- worst mean miss of the solved camera, in the marker frame's units (about screen pixels)
local MAX_SIGMA = 20    -- yards: a solve whose place is less sure is not shown (6.17.0-beta15: 14 -> 20; recording 4 with 24 flight
                        -- masters: only 4 in front, 32 yd unsure - now 48 of them and a looser limit; views from several sides narrow it)
local MOVED = 4         -- a marker that moved more than this between two readings of the same flight master: the camera moved
local SOLVE_EVERY = 0.4 -- s between two solves
-- 6.17.0-beta6 (user 14.12.2026 "okay so machen wir es": the arrow walks along, a steadier arrow, rooms and floors): while walking only
-- the readings of the last MOVE_WINDOW count (about 5 yards behind at running speed) and the miss may be larger
local MOVE_WINDOW = 0.7
local MAX_RMS_MOVING = 12
local SOLVE_EVERY_MOVING = 0.25
-- 6.17.0-beta18 (user 15.12.2026 "klar"): markers at the screen's edge count too, through OUR OWN edge rule (Data/DungeonEdge.lua, fitted
-- by tools/dungeon-maps/edge_rule.py only from our measurement in Orgrimmar; DESIGN.md "Dungeon position: our own edge rule").
-- EDGE_MIN edge readings (with fewer than MIN_READ on the screen) are enough for a solve; such solves run every SOLVE_EVERY_EDGE s
-- (the rule costs more) and lean on the map's room height (EDGE_HEIGHT yards). EDGE_W: radians of the edge angle -> marker frame
-- units (the rule hits about 0.5 deg, the screen about 2 units)
local EDGE_MIN = 10
local SOLVE_EVERY_EDGE = 1.0
local EDGE_HEIGHT = 10
local EDGE_W = 230
local EDGE_INSET = 12.5 -- the game keeps a marker this far inside the edge (marker frame units)

local running, mapId, onFix
local anchors      -- anchors[i] = { id, x, y, z, r = last reading { x, y, t, clamped } }
local current, switchedAt, solvedAt
local switchedFrames = 0
local still = 0    -- GetTime() since when nothing moved (readings older than this are not used)
local moveEpoch = 0 -- counts the times the camera / player really moved (6.17.0-beta19: no repeated edge solves while nothing moves)
local moving = false
local fix          -- { x, y, z, t, rms, sigma } of the PLAYER (world yards)
local avg = {}     -- the fixes since the player stood still, averaged (a steadier arrow): sums weighted by 1 / sigma^2
-- 6.17.0-beta8 (user 14.12.2026, standing on a boss: "unterschiedliche blickrichtungen beeinflussen die messung extrem"): the camera
-- itself is found well, but the player in front of it is not - in caves the camera is pushed closer than GetCameraZoom says. So every
-- camera since the player stood still is kept as a RAY (place + view); once they look from different sides (23 deg and more) the
-- player is where they cross, whatever the real camera distance was
local rays = {}
local RAYS_MAX = 40
local cam          -- last solved camera { x, y, z, yaw, pitch }
local saved, markerAlpha
local paused = false -- resting in combat (6.18.0-beta6, see the driver)
local stats = { reads = 0, on = 0, clamped = 0, invalid = 0, solves = 0, rejected = 0, why = "-" }

local driver = CreateFrame("Frame")
driver:Hide()

local function pinType()
  return (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode) or 2
end

function DL.Available()
  return type(C_SuperTrack) == "table" and type(C_SuperTrack.SetSuperTrackedMapPin) == "function"
    and type(C_Navigation) == "table" and type(C_Navigation.GetFrame) == "function" and FLT.DUNGEON_ANCHORS ~= nil
    and WorldFrame ~= nil
end

function DL.On()
  local Q = FLT.QoL
  return Q and Q.Get and Q.Get("dungeonPos") and true or false
end

-- the instance map ID we are in (nil outside instances)
function DL.InstanceMap()
  if not (IsInInstance and IsInInstance()) then return nil end
  local id = GetInstanceInfo and select(8, GetInstanceInfo())
  return tonumber(id)
end

local function remember()
  local s = {}
  local ST = C_SuperTrack
  if ST.GetSuperTrackedMapPin then s.kind, s.id = ST.GetSuperTrackedMapPin() end
  if ST.GetSuperTrackedQuestID then s.quest = ST.GetSuperTrackedQuestID() end
  if ST.IsSuperTrackingUserWaypoint then s.waypoint = ST.IsSuperTrackingUserWaypoint() end
  return s
end

local function restore(s)
  local ST = C_SuperTrack
  if ST.ClearSuperTrackedMapPin then pcall(ST.ClearSuperTrackedMapPin) end
  if not s then return end
  if s.kind and s.id then pcall(ST.SetSuperTrackedMapPin, s.kind, s.id) end
  if s.quest and s.quest ~= 0 and ST.SetSuperTrackedQuestID then pcall(ST.SetSuperTrackedQuestID, s.quest) end
  if s.waypoint and ST.SetSuperTrackedUserWaypoint then pcall(ST.SetSuperTrackedUserWaypoint, true) end
end

-- the game's marker would jump between the flight masters: hidden while we run (only the visible marker, not the
-- navigation frame we read)
local function hideMarker(hide)
  local m = SuperTrackedFrame
  if not (m and m.SetAlpha) then return end
  if hide then
    if markerAlpha == nil then markerAlpha = m:GetAlpha() or 1 end
    m:SetAlpha(0)
  elseif markerAlpha ~= nil then
    m:SetAlpha(markerAlpha); markerAlpha = nil
  end
end

local function wrap(a)
  while a > math.pi do a = a - 2 * math.pi end
  while a < -math.pi do a = a + 2 * math.pi end
  return a
end
local atan2 = math.atan2 or math.atan -- (math.atan(y, x) in the tests' Lua 5.4)

-- 6.17.0-beta3 (user 14.12.2026: in Ragefire Chasm all 346 readings were "clamped"): /ofa dpos log records the raw values of every
-- reading into OneForAllDB.dposLog (max 4000 lines, kept after /reload) - valid, clamped, the target state, the frame's and the
-- WorldFrame's centre, size and scale - so the real behaviour of the marker can be worked out offline
DL.logging = false
local function logRaw(a, now, since)
  local db = OneForAllDB
  if not db then return end
  local log = db.dposLog
  if not log then log = {}; db.dposLog = log end
  if #log >= 4000 then DL.logging = false; return end
  local N = C_Navigation
  local nav = N.GetFrame and N.GetFrame()
  local x, y, w, h, s
  if nav and nav.GetCenter then x, y = nav:GetCenter(); w, h = nav:GetSize(); s = nav:GetEffectiveScale() end
  local wx, wy = WorldFrame:GetCenter()
  local ww, wh, ws = WorldFrame:GetWidth(), WorldFrame:GetHeight(), WorldFrame:GetEffectiveScale()
  local function n(v) if v == nil then return "nil" end if issecretvalue and issecretvalue(v) then return "secret" end return tostring(v) end
  log[#log + 1] = table.concat({ ("%.2f"):format(now), tostring(a.id), n(N.HasValidScreenPosition and N.HasValidScreenPosition()),
    n(N.WasClampedToScreen and N.WasClampedToScreen()), n(N.GetTargetState and N.GetTargetState()), n(x), n(y), n(w), n(h), n(s),
    n(wx), n(wy), n(ww), n(wh), n(ws), n(GetCameraZoom and GetCameraZoom()), n(IsMouselooking and IsMouselooking()),
    tostring(moving), n(GetCVar and GetCVar("cameraFov")), since and ("%.3f"):format(since) or "-" }, " ")
end
function DL.Log(on)
  if on then
    if not OneForAllDB then return false end
    OneForAllDB.dposLog = { "t node valid clamped state x y w h scale wx wy ww wh wscale zoom mouselook moving fov since" }
  end
  DL.logging = on and true or false
  return DL.logging
end

-- the screen as the marker frame sees it: width, height and the edge inset m of a clamped marker (all in the marker frame's units,
-- origin bottom left) and the projection constants of the field of view; cached until the size, scale or field of view changes
local view = {}
-- the screen as the marker frame sees it (width, height in its units, origin bottom left) and the focal length f: the horizontal half
-- view's tangent K = 0.91 x tan(cameraFov / 2) on a 16:9 screen, measured from our own recording 3 (6.17.0-beta4: markers on the screen
-- in Ragefire Chasm, fitted below 1 px); cached until the size, scale or field of view changes
local function screenView(nav)
  local s, ws = nav:GetEffectiveScale() or 1, WorldFrame:GetEffectiveScale() or 1
  local ww, wh = WorldFrame:GetWidth() or 0, WorldFrame:GetHeight() or 0
  local fov = tonumber(GetCVar and GetCVar("cameraFov")) or 90
  if view.s == s and view.ws == ws and view.ww == ww and view.wh == wh and view.fov == fov then return view end
  view.s, view.ws, view.ww, view.wh, view.fov = s, ws, ww, wh, fov
  view.w, view.h = ww * ws / s, wh * ws / s
  view.f = DL.Focal(view.w, view.h, fov)
  view.edge = (nav:GetWidth() or 16) * 0.5 + 2 -- a marker this near to the edge counts as clamped
  return view
end
function DL.Focal(w, h, fov)
  local k = 0.91 * math.tan(math.rad(math.max(30, math.min(150, fov or 90))) / 2) * (w / h) / (16 / 9)
  return (w / 2) / k
end

-- where the marker of the tracked target is: x, y in the marker frame's units from the screen's bottom left, clamped, and the view;
-- nil when the game gives no position
local function readScreen()
  local N = C_Navigation
  if N.HasValidScreenPosition and not N.HasValidScreenPosition() then return nil end
  local nav = N.GetFrame()
  if not (nav and nav.GetCenter) then return nil end
  local x, y = nav:GetCenter()
  local wx, wy = WorldFrame:GetCenter()
  if issecretvalue and (issecretvalue(x) or issecretvalue(y) or issecretvalue(wx)) then return nil end
  if type(x) ~= "number" or type(y) ~= "number" or type(wx) ~= "number" or type(wy) ~= "number" then return nil end
  local v = screenView(nav)
  if v.w < 1 or v.h < 1 then return nil end
  local k = v.ws / v.s -- WorldFrame units -> marker frame units
  x, y = x - (wx - v.ww / 2) * k, y - (wy - v.wh / 2) * k
  if x ~= x or y ~= y then return nil end
  local e = v.edge
  local clamped = (N.WasClampedToScreen and N.WasClampedToScreen()) or x < e or y < e or x > v.w - e or y > v.h - e
  return x, y, clamped and true or false, v
end
DL.ReadScreen = readScreen

-- the camera model: where point (ax, ay, az) shows for camera q = { x, y, z, yaw, pitch } (yaw 0 = north, turning left; pitch > 0 =
-- looking down) on screen v, or nil behind the camera
function DL.Project(v, q, ax, ay, az)
  local cy, sy, cp, sp = math.cos(q[4]), math.sin(q[4]), math.cos(q[5]), math.sin(q[5])
  local dx, dy, dz = ax - q[1], ay - q[2], az - q[3]
  local fwd = (dx * cy + dy * sy) * cp - dz * sp
  if fwd <= 1 then return nil end
  local side = dx * sy - dy * cy
  local rise = (dx * cy + dy * sy) * sp + dz * cp
  return v.w / 2 + side * v.f / fwd, v.h / 2 + rise * v.f / fwd
end

-- OUR OWN edge rule (6.17.0-beta18): the angle, around the screen's middle in the square normalised by the half width / height, at which
-- the game puts the marker of a target beside or behind the camera. bc = the target's azimuth in the camera (atan2(right, forward)),
-- ec = its elevation in the camera (asin(up)), tilt = the camera's tilt. The terms are built in the order of tools/dungeon-maps/
-- edge_rule.py feats(): k = 0 .. nf (cos only for 0, then cos and sin of k x bc) x ec^0..2 x tilt^0..2 (tilt only up to nfTilt)
function DL.EdgeAngle(bc, ec, tilt)
  local E = FLT.DUNGEON_EDGE
  if tilt < E.tiltMin then tilt = E.tiltMin elseif tilt > E.tiltMax then tilt = E.tiltMax end
  local e1, t1 = ec * 5, (tilt - 0.45) * 3
  local e2, t2 = e1 * e1, t1 * t1
  local cx, cy = E.cx, E.cy
  local c1, s1 = math.cos(bc), math.sin(bc)
  local ck, sk = 1, 0
  local sx, sy, i = 0, 0, 0
  local nfT = E.nfTilt
  for k = 0, E.nf do
    local base = ck
    for b = 1, k == 0 and 1 or 2 do
      if b == 2 then base = sk end
      local b1, b2 = base * e1, base * e2
      if k <= nfT then -- 9 terms: ec^0..2 x tilt^0..2
        local x0, x1, x2 = base, base * t1, base * t2
        local y0, y1, y2 = b1, b1 * t1, b1 * t2
        local z0, z1, z2 = b2, b2 * t1, b2 * t2
        sx = sx + cx[i + 1] * x0 + cx[i + 2] * x1 + cx[i + 3] * x2 + cx[i + 4] * y0 + cx[i + 5] * y1 + cx[i + 6] * y2
          + cx[i + 7] * z0 + cx[i + 8] * z1 + cx[i + 9] * z2
        sy = sy + cy[i + 1] * x0 + cy[i + 2] * x1 + cy[i + 3] * x2 + cy[i + 4] * y0 + cy[i + 5] * y1 + cy[i + 6] * y2
          + cy[i + 7] * z0 + cy[i + 8] * z1 + cy[i + 9] * z2
        i = i + 9
      else -- 3 terms: ec^0..2
        sx = sx + cx[i + 1] * base + cx[i + 2] * b1 + cx[i + 3] * b2
        sy = sy + cy[i + 1] * base + cy[i + 2] * b1 + cy[i + 3] * b2
        i = i + 3
      end
    end
    ck, sk = ck * c1 - sk * s1, sk * c1 + ck * s1
  end
  return atan2(sy, sx)
end
-- how exact our rule is at azimuth bc (degrees of the normalised angle; measured on left-out poses, Data/DungeonEdge.lua sig)
local function edgeSig(bc)
  local E = FLT.DUNGEON_EDGE
  local a = math.deg(math.abs(bc))
  if a < E.front then return E.frontSig or 0.15 end
  for _, b in ipairs(E.sig or {}) do if a < b[1] then return b[2] end end
  return 0.5
end
-- where the marker of point (ax, ay, az) sits for camera q on screen v when it is NOT on the screen: its edge angle (normalised square,
-- see DL.EdgeAngle) - ahead the line from the middle through the projected point, beside / behind our edge rule; nil while on the
-- screen. Second value: how exact that is (degrees; 6.17.0-beta22 weights each reading by it)
function DL.EdgeOf(v, q, ax, ay, az)
  local cy, sy, cp, sp = math.cos(q[4]), math.sin(q[4]), math.cos(q[5]), math.sin(q[5])
  local dx, dy, dz = ax - q[1], ay - q[2], az - q[3]
  local h = dx * cy + dy * sy
  local fwd, side, rise = h * cp - dz * sp, dx * sy - dy * cy, h * sp + dz * cp
  local hw, hh = v.w / 2 - EDGE_INSET, v.h / 2 - EDGE_INSET
  local bc = atan2(side, fwd)
  if math.abs(bc) < math.rad(FLT.DUNGEON_EDGE.front) then
    local px, py = side * v.f / fwd, rise * v.f / fwd
    if math.abs(px) < hw and math.abs(py) < hh then return nil end
    return atan2(py / hh, px / hw), edgeSig(bc)
  end
  local n = math.sqrt(fwd * fwd + side * side + rise * rise)
  return DL.EdgeAngle(bc, math.asin(math.max(-1, math.min(1, rise / n))), q[5]), edgeSig(bc)
end
-- the screen point (marker frame units) of an edge angle a (normalised square) on screen v
function DL.EdgePoint(v, a)
  local hw, hh = v.w / 2 - EDGE_INSET, v.h / 2 - EDGE_INSET
  local c, s = math.cos(a), math.sin(a)
  local m = math.max(math.abs(c), math.abs(s))
  return v.w / 2 + hw * c / m, v.h / 2 + hh * s / m
end

-- Levenberg-Marquardt (OneForAll's own): obs = { { ax, ay, az, x, y, edge }, ... } on screen v; q0 = start camera. A reading on the
-- screen counts by its place, one at the edge (edge = its edge angle) by its angle through our edge rule. edgeZ (set by solve while
-- edge readings carry the solve): the camera's height the map's rooms suggest. Returns q, rms (marker frame units), sigma (yards, the
-- place's uncertainty from the fit), or nil.
local edgeZ
local function residuals(obs, q, v, out)
  local n = 0
  for _, o in ipairs(obs) do
    if o[6] then
      local a, sg = DL.EdgeOf(v, q, o[1], o[2], o[3])
      local d = a and (a - o[6]) or math.pi
      d = (d + math.pi) % (2 * math.pi) - math.pi
      -- 6.17.0-beta22: weighted by how exact the rule is there (one "sigma" = 2 units, like a marker on the screen)
      out[n + 1], out[n + 2] = d * (sg and 2 / math.rad(sg) or EDGE_W), 0
    else
      local px, py = DL.Project(v, q, o[1], o[2], o[3])
      if not px then px, py = o[4] + 500, o[5] + 500 end -- behind the camera: far off
      out[n + 1], out[n + 2] = px - o[4], py - o[5]
    end
    n = n + 2
  end
  if edgeZ then
    -- the player's height (2 yards under the camera's pivot) inside the room's height band lo .. hi: nothing; outside: pulled back
    local pz = q[3] - math.sin(q[5]) * edgeZ.d - 2
    local o = pz < edgeZ.lo and pz - edgeZ.lo or pz > edgeZ.hi and pz - edgeZ.hi or 0
    out[n + 1], out[n + 2] = o * 2 / EDGE_HEIGHT, 0; n = n + 2
  end
  return n
end
local function sumsq(r, n) local s = 0 for i = 1, n do s = s + r[i] * r[i] end return s end
-- solves A d = b for a small dense system (Gauss-Jordan with pivots); returns d and A's inverse diagonal or nil
local function solveLin(A, b, m)
  local M = {}
  for i = 1, m do
    M[i] = {}
    for j = 1, m do M[i][j] = A[i][j] end
    for j = 1, m do M[i][m + j] = (i == j) and 1 or 0 end
    M[i][2 * m + 1] = b[i]
  end
  for c = 1, m do
    local p, best = c, math.abs(M[c][c])
    for r = c + 1, m do if math.abs(M[r][c]) > best then p, best = r, math.abs(M[r][c]) end end
    if best < 1e-15 then return nil end
    M[c], M[p] = M[p], M[c]
    local piv = M[c][c]
    for j = c, 2 * m + 1 do M[c][j] = M[c][j] / piv end
    for r = 1, m do
      if r ~= c then
        local f = M[r][c]
        if f ~= 0 then for j = c, 2 * m + 1 do M[r][j] = M[r][j] - f * M[c][j] end end
      end
    end
  end
  local d, inv = {}, {}
  for i = 1, m do d[i] = M[i][2 * m + 1]; inv[i] = M[i][m + i] end
  return d, inv
end
local H = { 0.5, 0.5, 0.5, 1e-4, 1e-4 } -- finite difference steps: yards, radians
function DL.Solve(obs, q0, v, iters)
  local m = 5
  local q = { q0[1], q0[2], q0[3], q0[4], q0[5] }
  local r, rt = {}, {}
  local n = residuals(obs, q, v, r)
  if n < m + 1 then return nil end
  local err = sumsq(r, n)
  local lambda = 1e-3
  local J = {}
  local A, b = {}, {}
  for _ = 1, iters or 60 do
    for j = 1, m do
      local qq = { q[1], q[2], q[3], q[4], q[5] }
      qq[j] = qq[j] + H[j]
      residuals(obs, qq, v, rt)
      local col = J[j] or {}
      for i = 1, n do col[i] = (rt[i] - r[i]) / H[j] end
      J[j] = col
    end
    for a = 1, m do
      A[a] = A[a] or {}
      for c = 1, m do
        local s = 0
        for i = 1, n do s = s + J[a][i] * J[c][i] end
        A[a][c] = s
      end
      local s = 0
      for i = 1, n do s = s + J[a][i] * r[i] end
      b[a] = s
    end
    local done = false
    while true do
      local Ad = {}
      for a = 1, m do Ad[a] = {} for c = 1, m do Ad[a][c] = A[a][c] end Ad[a][a] = A[a][a] * (1 + lambda) + 1e-9 end
      local d = solveLin(Ad, b, m)
      if not d then return nil end
      local nq = { q[1] - d[1], q[2] - d[2], q[3] - d[3], wrap(q[4] - d[4]), q[5] - d[5] }
      local nerr = nq[5] > -1.5 and nq[5] < 1.5 and sumsq(rt, residuals(obs, nq, v, rt))
      if nerr and nerr < err then
        q, r, rt = nq, rt, r
        lambda = math.max(lambda / 4, 1e-9)
        done = math.abs(d[1]) + math.abs(d[2]) + math.abs(d[3]) < 0.01 and math.abs(d[4]) + math.abs(d[5]) < 1e-5
          or err - nerr < err * 1e-7
        err = nerr
        break
      end
      lambda = lambda * 4
      if lambda > 1e8 then done = true; break end
    end
    if done then break end
  end
  local _, inv = solveLin(A, { 0, 0, 0, 0, 0 }, m)
  local dof = math.max(1, n - m)
  local s2 = math.max(err / dof, 2 ^ 2) -- at least the screen's own precision (about 2 units)
  local sigma = inv and math.sqrt(math.max(0, inv[1] + inv[2]) * s2) or 999
  return q, math.sqrt(err / (n / 2)), sigma
end

-- how far the camera stands behind the player (yards); the game's camera distance when it gives one
local function camDistance()
  local z = GetCameraZoom and GetCameraZoom()
  if type(z) ~= "number" or (issecretvalue and issecretvalue(z)) then return 8 end
  return math.max(0, math.min(z, 50))
end

local obs, try, cbuf, gobs = {}, {}, {}, {}
local edgeAt = { lo = 0, hi = 0, d = 0 }
-- 6.17.0-beta22 (user 15.12.2026): the height band of the room under the last place (the map's tiles: u, v and their minZ / maxZ);
-- before the first place the middle of all rooms (DL.center). Picks among stacked rooms the one nearest to the place's height.
local room = { lo = nil, hi = nil }
local function roomAt(x, y, z)
  local md = FLT.DUNGEON_MAP_DATA and FLT.DUNGEON_MAP_DATA[mapId]
  local best, bestD
  for _, t in ipairs(md and md.tiles or {}) do
    local lo, hi = t[8], t[9]
    if lo and hi then
      local du, dv = (DL.C - y) - t[2], (DL.C - x) - t[3]
      if du * du + dv * dv < 20 * 20 then
        local dz = z < lo and lo - z or z > hi and z - hi or 0
        if not bestD or dz < bestD then best, bestD = t, dz end
      end
    end
  end
  if best then room.lo, room.hi = best[8], best[9] end
end
-- 6.17.0-beta19 (user 15.12.2026: the profiler showed 5-10 ms spikes every second): the start search only scores up to 16 readings
local function cost(q, v) return sumsq(cbuf, residuals(gobs, q, v, cbuf)) end
local lastEdge = { epoch = -1, n = 0 }
local function solve(now, v)
  wipe(obs)
  local nOn, nEdge = 0, 0
  local hw, hh = v.w / 2 - EDGE_INSET, v.h / 2 - EDGE_INSET
  for _, a in ipairs(anchors) do
    local r = a.r
    if r and r.t >= still then
      if not r.clamped then
        obs[#obs + 1] = { a.x, a.y, a.z, r.x, r.y }; nOn = nOn + 1
      elseif FLT.DUNGEON_EDGE and not moving then -- at the edge: its angle in the normalised square (DL.EdgeAngle); not while walking
        obs[#obs + 1] = { a.x, a.y, a.z, r.x, r.y, atan2((r.y - v.h / 2) / hh, (r.x - v.w / 2) / hw) }; nEdge = nEdge + 1
      end
    end
  end
  edgeZ = nil
  if nOn < MIN_READ and nEdge < EDGE_MIN then stats.why = ("%d markers on the screen, %d at the edge"):format(nOn, nEdge); return end
  if nOn >= MIN_READ and nEdge > 0 then
    -- enough markers on the screen: they alone (exact and cheap), as before 6.17.0-beta18
    local k = 0
    for i = 1, #obs do if not obs[i][6] then k = k + 1; obs[k] = obs[i] end end
    for i = #obs, k + 1, -1 do obs[i] = nil end
    nEdge = 0
  end
  if nEdge > 0 then
    -- only edge readings (a steep camera): slower (the rule costs more). 6.17.0-beta19 (user 15.12.2026, the profiler: 5-10 ms spikes every second):
    -- nothing new since the last such solve (the camera did not move, no further marker read) - the same readings give the same
    -- answer, so no solve at all
    if now - (DL.edgeSolvedAt or 0) < SOLVE_EVERY_EDGE then return end
    if lastEdge.epoch == moveEpoch and nOn + nEdge <= lastEdge.n + 2 then
      if fix and lastEdge.ok then fix.t = now end -- nothing moved: the last place still holds
      stats.why = "steady"; return
    end
    lastEdge.epoch, lastEdge.n, lastEdge.ok = moveEpoch, nOn + nEdge, false
    DL.edgeSolvedAt = now
    -- the height leans on the room under the last place, else on the map's rooms in the middle
    if room.lo then edgeAt.lo, edgeAt.hi = room.lo - 1, room.hi + 1 else edgeAt.lo, edgeAt.hi = DL.center[3] - 5, DL.center[3] + 5 end
    edgeAt.d = camDistance()
    edgeZ = edgeAt
  end
  local maxRms = moving and MAX_RMS_MOVING or MAX_RMS
  stats.solves = stats.solves + 1
  local best
  local function refine(q0, iters)
    local q, rms, sigma = DL.Solve(obs, q0, v, iters)
    if q and (not best or rms < best[2]) then best = { q, rms, sigma } end
  end
  if cam then refine({ cam.x, cam.y, cam.z, cam.yaw, cam.pitch }, moving and 25 or nil) end
  -- no camera yet, or it turned / moved so far that the last one does not fit: the turn and tilt that fit best from the map's
  -- middle (36 x 4 tries of the cost alone), then the best three refined
  if not best or best[2] > maxRms then
    wipe(gobs)
    local step = math.max(1, math.floor(#obs / 16 + 0.99))
    for i = 1, #obs, step do gobs[#gobs + 1] = obs[i] end
    local c = DL.center
    local x0, y0, z0 = c[1], c[2], c[3] + 8
    wipe(try)
    for i = 0, 35 do
      for _, p in ipairs({ 0.05, 0.3, 0.55, 0.8 }) do
        local q = { x0, y0, z0, i * math.pi / 18, p }
        try[#try + 1] = { cost(q, v), q }
      end
    end
    table.sort(try, function(a, b) return a[1] < b[1] end)
    for i = 1, 3 do
      if best and best[2] <= maxRms then break end
      refine(try[i][2])
    end
  end
  if not best then stats.why = "no solution"; stats.rejected = stats.rejected + 1; return end
  local q, rms, sigma = best[1], best[2], best[3]
  stats.rms, stats.sigma = rms, sigma
  if rms > maxRms then stats.why = ("miss %.1f"):format(rms); stats.rejected = stats.rejected + 1; return end
  if sigma > MAX_SIGMA then stats.why = ("unsure %.0f yd"):format(sigma); stats.rejected = stats.rejected + 1; return end
  cam = { x = q[1], y = q[2], z = q[3], yaw = q[4], pitch = q[5] }
  -- the player: the camera distance ahead of the camera along its view
  local D = camDistance()
  local cp = math.cos(q[5])
  local x, y, z = q[1] + D * cp * math.cos(q[4]), q[2] + D * cp * math.sin(q[4]), q[3] - D * math.sin(q[5]) - 2
  -- standing: where the cameras' views cross, else the mean of all fixes since the player stood still (weighted by how sure each
  -- was); walking: each fix as it comes
  if moving then
    wipe(avg); wipe(rays)
  else
    local wt = 1 / math.max(sigma, 0.5) ^ 2
    if not avg.w then avg.w, avg.x, avg.y, avg.z = 0, 0, 0, 0 end
    avg.w, avg.x, avg.y, avg.z = avg.w + wt, avg.x + x * wt, avg.y + y * wt, avg.z + z * wt
    x, y, z, sigma = avg.x / avg.w, avg.y / avg.w, avg.z / avg.w, math.sqrt(1 / avg.w)
    if #rays >= RAYS_MAX then table.remove(rays, 1) end
    rays[#rays + 1] = { q[1], q[2], q[3], q[4], q[5], wt }
    local rx, ry, rz, rs = DL.Cross(rays)
    if rx then x, y, z, sigma = rx, ry, rz, rs end
  end
  fix = fix or {}
  fix.x, fix.y, fix.z, fix.t, fix.rms, fix.sigma = x, y, z, now, rms, sigma
  roomAt(x, y, z)
  lastEdge.ok = true
  stats.why = "ok"
  if onFix then pcall(onFix, DL.C - y, DL.C - x, z, sigma) end
end

-- which marker next: one seen ON the screen lately (oldest reading first), every PROBE_EVERY-th one not read for the longest time
-- (a turned camera finds the ones now in front)
local PROBE_EVERY = 4
local nSwitch = 0
local function nextIndex()
  nSwitch = nSwitch + 1
  -- too few seen on the screen since the camera stood still: look for more first (6.17.0-beta15, 48 flight masters per map)
  local seen = 0
  for _, a in ipairs(anchors) do local r = a.r; if r and not r.clamped and r.t >= still then seen = seen + 1 end end
  local probe = (not moving and seen < MIN_READ + 2) or nSwitch % PROBE_EVERY == 0
  local pick, pickT
  for i, a in ipairs(anchors) do
    if i ~= current then
      local r = a.r
      local t = r and r.t or -1
      if (probe or not r or not r.clamped) and (not pickT or t < pickT) then pick, pickT = i, t end
    end
  end
  return pick or (current % #anchors) + 1
end

local function switchTo(i, now)
  current, switchedAt, switchedFrames = i, now, 0
  pcall(C_SuperTrack.SetSuperTrackedMapPin, pinType(), anchors[i].id)
end



local clampRun = 0
-- the camera looks down so steeply that every marker is at the edge AND no place came for a while (6.17.0-beta18: edge readings give
-- one too, so the note only shows when they do not)
-- seconds since the place was last confirmed: a new solve, or (6.17.0-beta24) nothing moved since the last one - nil without a place
function DL.FixAge() if running and fix then return GetTime() - fix.t end end
function DL.Paused() return running and paused end -- resting in combat (beta6)
function DL._stats() return stats end -- tests
function DL.Steep() return running and clampRun > #(anchors or {}) and (not fix or GetTime() - fix.t > 5) end

local function step(now)
  if IsMouselooking and IsMouselooking() then still = now; moveEpoch = moveEpoch + 1 end -- turning the camera with the mouse
  if moving and still < now - MOVE_WINDOW then still = now - MOVE_WINDOW end -- walking: only the last readings
  -- 6.17.0-beta22 (test): while /ofa dpos log runs, every frame after a switch is logged too (last column: seconds since the
  -- switch) - shows how soon the game really moves the marker, so SETTLE can be measured instead of guessed
  switchedFrames = switchedFrames + 1
  if now - switchedAt < SETTLE or switchedFrames < SETTLE_FRAMES then
    if DL.logging then pcall(logRaw, anchors[current], now, now - switchedAt) end
    return
  end
  local a = anchors[current]
  if DL.logging then pcall(logRaw, a, now, now - switchedAt) end
  local x, y, clamped, v = readScreen()
  stats.reads = stats.reads + 1
  local what = not x and "invalid" or clamped and "clamped" or "on"
  stats[what] = (stats[what] or 0) + 1
  -- every flight master read in a row was at the edge: the camera looks down too steeply (none can be on the screen)
  if x then clampRun = clamped and clampRun + 1 or 0 end
  if x then
    local r = a.r
    -- the same flight master somewhere else on the screen than its last reading: the camera moved since then
    if not moving and r and r.t >= still and (math.abs(r.x - x) > MOVED or math.abs(r.y - y) > MOVED) then still = now; moveEpoch = moveEpoch + 1 end
    if not r then r = {}; a.r = r end
    r.x, r.y, r.t, r.clamped = x, y, now, clamped
    if now - solvedAt >= (moving and SOLVE_EVERY_MOVING or SOLVE_EVERY) then solvedAt = now; solve(now, v) end
  end
  if now - still > KEEP_STILL then still = now - KEEP_STILL end
  switchTo(nextIndex(), now)
end

-- an error does not stop it for good: it waits a second and goes on
local blockedUntil = 0
-- in combat it rests (6.18.0-beta6, Discord cae2 16.12.2026 [d:1582777743882584104]: "Severe stuttering with Show own position" -
-- 36 frames over 100 ms in 4 minutes of Zul'Farrak, none without it): no switching of the game's navigation target and no solving
-- while you fight; your own tracking is given back meanwhile, the last place stays on the map, and it goes on after the fight
driver:SetScript("OnUpdate", function()
  local now = GetTime()
  if now < blockedUntil then return end
  if UnitAffectingCombat and UnitAffectingCombat("player") then
    if not paused then paused = true; restore(saved); saved = nil; hideMarker(false) end
    return
  end
  if paused then
    paused = false; saved = remember(); hideMarker(true)
    wipe(avg); wipe(rays); still = now; moveEpoch = moveEpoch + 1
    switchTo(current, now)
    return
  end
  local ok, err = pcall(step, now)
  if not ok then DL.lastError = tostring(err); blockedUntil = now + 1 end
end)

local motion = CreateFrame("Frame")
motion:RegisterEvent("PLAYER_STARTED_MOVING")
motion:RegisterEvent("PLAYER_STOPPED_MOVING")
motion:RegisterEvent("PLAYER_LEAVING_WORLD")
motion:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LEAVING_WORLD" then DL.Stop(); return end
  moving = event == "PLAYER_STARTED_MOVING"
  wipe(avg); wipe(rays)
  still = GetTime(); moveEpoch = moveEpoch + 1
end)

-- start for the instance map id with cb(u, v, z, sigma) on every new position; false when it cannot run
function DL.Start(id, cb, centerU, centerV)
  if not DL.Available() or not DL.On() then return false end
  if DL.InstanceMap() ~= id then return false end
  local ids = FLT.DUNGEON_ANCHORS.maps[id]
  if not ids or #ids < MIN_READ then return false end
  if running and mapId == id then onFix = cb; return true end
  if running then DL.Stop() end
  anchors = {}
  for _, nid in ipairs(ids) do
    local n = FLT.DUNGEON_ANCHORS.nodes[nid]
    if n then anchors[#anchors + 1] = { id = nid, x = n[1], y = n[2], z = n[3] } end
  end
  if #anchors < MIN_READ then return false end
  -- start height = the middle of the map's room heights (fields 8 / 9 of its tiles), else 0
  local zs, zn = 0, 0
  local md = FLT.DUNGEON_MAP_DATA and FLT.DUNGEON_MAP_DATA[id]
  for _, t in ipairs(md and md.tiles or {}) do
    if t[8] and t[9] then zs, zn = zs + (t[8] + t[9]) / 2, zn + 1 end
  end
  DL.center = { DL.C - (centerV or DL.C), DL.C - (centerU or DL.C), zn > 0 and zs / zn or 0 }
  saved = remember()
  hideMarker(true)
  running, mapId, onFix, fix, cam = true, id, cb, nil, nil
  clampRun = 0
  wipe(avg); wipe(rays)
  local now = GetTime()
  still, solvedAt, current = now, 0, 1
  lastEdge.epoch, DL.edgeSolvedAt = -1, nil
  room.lo, room.hi = nil, nil
  DL.startedAt = now
  switchTo(1, now)
  driver:Show()
  return true
end

-- 6.17.0-beta17 (test, user 15.12.2026 "ich moechte die randregel umsetzen"): OUR OWN measurement of where the game puts a marker at the
-- screen's edge, made OUTSIDE instances where the game still tells the player's place and facing. /ofa dpos calib cycles the game's
-- marker through the flight masters around the player and through user waypoints placed on the ground close to him (those stay on the
-- screen even with a steep camera, so the camera's tilt can be worked out); every reading goes into OneForAllDB.dposCalib with the
-- target's world place, the player's place, facing and zoom. The edge table is then fitted offline from these readings only.
local calib = { on = false }
local calibFrame = CreateFrame("Frame")
calibFrame:Hide()
local function calibWorld()
  local y, x, z, inst = UnitPosition("player") -- world yards: the game returns north first
  if type(x) ~= "number" or (issecretvalue and issecretvalue(x)) then return nil end
  return y, x, z, inst
end
-- a user waypoint dn yards north and dw yards west of the player, placed through the player's map (its world corners); the logged place
-- is the player's world place plus the offset (the map only scales it)
local function calibWaypoint(dn, dw)
  local mapID = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local p = mapID and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(mapID, "player")
  if not (p and C_Map.GetWorldPosFromMapPos and UiMapPoint and C_Map.SetUserWaypoint) then return false end
  local _, a = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(0, 0))
  local _, b = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(1, 1))
  if not (a and b) then return false end
  local ax, ay = a:GetXY(); local bx, by = b:GetXY()
  if bx == ax or by == ay then return false end
  local px, py = p:GetXY()
  -- map y runs from the north edge (world north ax) to the south edge (bx), map x from the west edge (world west ay) to the east (by)
  local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, px + dw / (by - ay), py + dn / (bx - ax)))
  if not ok then return false end
  pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
  return true
end
local function calibStep()
  local now = GetTime()
  if now - calib.at < SETTLE then return end
  local t = calib.targets[calib.i]
  if t.ready then
    local log = OneForAllDB and OneForAllDB.dposCalib
    if not log or #log >= 6000 then DL.Calib(false); return end
    local N = C_Navigation
    local nav = N.GetFrame and N.GetFrame()
    local x, y = nil, nil
    if nav and nav.GetCenter then x, y = nav:GetCenter() end
    local wx, wy = WorldFrame:GetCenter()
    local s, ws = nav and nav:GetEffectiveScale() or 1, WorldFrame:GetEffectiveScale() or 1
    local pn, pw, pz, inst = calibWorld()
    local function n(v) if v == nil then return "nil" end if issecretvalue and issecretvalue(v) then return "secret" end
      if type(v) == "number" then return ("%.3f"):format(v) end return tostring(v) end
    log[#log + 1] = table.concat({ ("%.2f"):format(now), t.name, n(t.x), n(t.y), n(t.z),
      n(N.HasValidScreenPosition and N.HasValidScreenPosition()), n(N.WasClampedToScreen and N.WasClampedToScreen()), n(x), n(y), n(s),
      n(wx), n(wy), n(WorldFrame:GetWidth()), n(WorldFrame:GetHeight()), n(ws), n(pn), n(pw), n(pz), n(inst),
      n(GetPlayerFacing and GetPlayerFacing()), n(GetCameraZoom and GetCameraZoom()), n(IsMouselooking and IsMouselooking()),
      n(GetCVar and GetCVar("cameraFov")) }, " ")
  end
  calib.i = calib.i % #calib.targets + 1
  t = calib.targets[calib.i]
  t.ready = true
  if t.wp then
    local pn, pw, pz = calibWorld()
    if pn and calibWaypoint(t.dn, t.dw) then t.x, t.y, t.z = pn + t.dn, pw + t.dw, pz else t.ready = false end
  else
    pcall(C_SuperTrack.SetSuperTrackedMapPin, pinType(), t.id)
  end
  calib.at = now
end
calibFrame:SetScript("OnUpdate", function()
  local ok, err = pcall(calibStep)
  if not ok then DL.lastError = tostring(err); DL.Calib(false) end
end)
function DL.Calib(on)
  if not on then
    if calib.on then
      calibFrame:Hide(); calib.on = false
      pcall(C_Map.ClearUserWaypoint)
      if calib.userWp then pcall(C_Map.SetUserWaypoint, calib.userWp) end
      restore(calib.saved); calib.saved = nil
    end
    return false, #((OneForAllDB and OneForAllDB.dposCalib) or {})
  end
  if running or DL.InstanceMap() or not (OneForAllDB and DL.Available()) then return false, "not outside" end
  local pn, pw, pz, inst = calibWorld()
  if not pn then return false, "no position" end
  -- the flight masters of a dungeon on the same continent (Ragefire Chasm in Kalimdor, the Stockade in the Eastern Kingdoms)
  local ids = FLT.DUNGEON_ANCHORS.maps[inst == 1 and 389 or 34] or {}
  calib.targets = {}
  for _, nid in ipairs(ids) do
    local nd = FLT.DUNGEON_ANCHORS.nodes[nid]
    if nd then calib.targets[#calib.targets + 1] = { name = tostring(nid), id = nid, x = nd[1], y = nd[2], z = nd[3] } end
  end
  for k, d in ipairs({ { 12, 0 }, { 0, 12 }, { -12, 0 }, { 0, -12 }, { 25, 18 }, { -18, 25 }, { -25, -18 }, { 18, -25 } }) do
    -- waypoints between the flight masters, so the tilt is known all the time
    table.insert(calib.targets, math.min(#calib.targets + 1, k * 6), { name = "wp" .. k, wp = true, dn = d[1], dw = d[2] })
  end
  calib.userWp = C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
  calib.saved = remember()
  OneForAllDB.dposCalib = { "t target tx ty tz valid clamped x y scale wx wy ww wh wscale pn pw pz inst facing zoom mouselook fov" }
  calib.on, calib.i, calib.at = true, 1, GetTime()
  calibFrame:Show()
  return true, #calib.targets
end
function DL.Calibrating() return calib.on end

function DL.Stop()
  if not running then return end
  running, onFix = false, nil
  driver:Hide()
  if not paused then restore(saved) end -- (paused in combat: the player's tracking was given back already)
  saved, paused = nil, false
  hideMarker(false)
end

-- the game's facing (radians, 0 = north, turning left) when it gives one here, else nil (hidden inside instances)
function DL.Facing()
  local f = GetPlayerFacing and GetPlayerFacing()
  if issecretvalue and issecretvalue(f) then return nil end
  return type(f) == "number" and f or nil
end

-- the camera's view direction of the last solve within 2 s, else nil
function DL.View()
  if running and cam and fix and GetTime() - fix.t <= 2 then return cam.yaw end
end

-- /ofa dpos (test): what the locator sees - English only, for the test reports
function DL.Status()
  local out = {}
  out[#out + 1] = ("available %s, option %s, instance map %s, running %s"):format(tostring(DL.Available()), tostring(DL.On()),
    tostring(DL.InstanceMap()), tostring(running))
  if running then
    local now = GetTime()
    local n = 0
    for i, a in ipairs(anchors) do
      local r = a.r
      if r and r.t >= still then n = n + 1 end
      out[#out + 1] = ("%s%d: node %d  %s  age %s"):format(i == current and ">" or " ", i, a.id,
        r and ("%s %.0f %.0f"):format(r.clamped and "edge" or "screen", r.x, r.y) or "-", r and ("%.1fs"):format(now - r.t) or "-")
    end
    out[#out + 1] = ("reads %d (on %d, edge %d, invalid %d), usable now %d, still for %.1fs, moving %s"):format(stats.reads,
      stats.on or 0, stats.clamped or 0, stats.invalid or 0, n, now - still, tostring(moving))
    out[#out + 1] = ("solves %d, rejected %d, last: %s, miss %s, unsure %s yd"):format(stats.solves, stats.rejected, stats.why,
      stats.rms and ("%.1f"):format(stats.rms) or "-", stats.sigma and ("%.1f"):format(stats.sigma) or "-")
    out[#out + 1] = ("screen %.0f x %.0f, cameraFov %s, camera distance %.1f, last error %s"):format(view.w or 0, view.h or 0,
      tostring(GetCVar and GetCVar("cameraFov")), camDistance(), tostring(DL.lastError))
    out[#out + 1] = ("views kept since standing %d, crossing %s"):format(#rays, DL.Cross(rays) and "yes" or "no (turn the camera once)")
    if cam then
      out[#out + 1] = ("camera x %.1f y %.1f z %.1f  yaw %.0f deg  pitch %.0f deg"):format(cam.x, cam.y, cam.z, math.deg(cam.yaw),
        math.deg(cam.pitch))
    end
    if fix then
      out[#out + 1] = ("fix x %.1f y %.1f z %.1f  unsure %.1f yd  age %.1fs"):format(fix.x, fix.y, fix.z, fix.sigma or 0, now - fix.t)
      out[#out + 1] = ("map %d  u %.1f  v %.1f  (for boss positions)"):format(mapId or 0, DL.C - fix.y, DL.C - fix.x)
    end
  end
  return out
end

function DL.IsRunning() return running end

-- /ofa dpos probe (6.17.0-beta12, test): what the client still tells inside this instance - the plain position calls, the map / floor,
-- the facing and the sub zone (15.12.2026 in Ragefire Chasm: all of them nothing). English only, for test reports; only on the command.
function DL.Probe()
  local out = {}
  local function v(f, ...)
    local ok, a, b, c, d = pcall(f, ...)
    if not ok then return "error" end
    local t = {}
    for _, x in ipairs({ a, b, c, d }) do
      if issecretvalue and issecretvalue(x) then t[#t + 1] = "secret"
      elseif type(x) == "table" then t[#t + 1] = (x.x and x.y) and ("{%.4f, %.4f}"):format(x.x, x.y) or "table"
      elseif type(x) == "number" then t[#t + 1] = ("%.2f"):format(x)
      else t[#t + 1] = tostring(x) end
    end
    return #t > 0 and table.concat(t, ", ") or "nil"
  end
  out[#out + 1] = "instance map " .. tostring(DL.InstanceMap())
  out[#out + 1] = "UnitPosition(player): " .. v(UnitPosition, "player")
  local best = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  out[#out + 1] = "GetBestMapForUnit(player): " .. v(C_Map.GetBestMapForUnit, "player")
  if type(best) == "number" and not (issecretvalue and issecretvalue(best)) then
    out[#out + 1] = "GetPlayerMapPosition(" .. best .. "): " .. v(C_Map.GetPlayerMapPosition, best, "player")
  end
  out[#out + 1] = "GetPlayerFacing: " .. v(GetPlayerFacing)
  out[#out + 1] = "sub zone: " .. v(GetSubZoneText) .. " / minimap zone: " .. v(GetMinimapZoneText)
  local nav = C_Navigation and C_Navigation.GetFrame and C_Navigation.GetFrame()
  if nav then
    out[#out + 1] = "marker frame: clamped flag " .. v(nav.IsClampedToScreen, nav) .. ", clamp insets " .. v(nav.GetClampRectInsets, nav)
      .. ", strata " .. v(nav.GetFrameStrata, nav) .. ", protected " .. v(nav.IsProtected, nav) .. ", forbidden " .. v(nav.IsForbidden, nav)
  else
    out[#out + 1] = "marker frame: none (no target tracked)"
  end
  return out
end

-- where the views of the cameras rays = { { x, y, z, yaw, pitch, weight }, ... } cross (least squares on the ground); nil while they
-- look from (nearly) the same side. Returns x, y, z (2 yards below the views at that distance) and the spread of the views (yards).
function DL.Cross(rs)
  local a11, a12, a22, b1, b2, W = 0, 0, 0, 0, 0, 0
  for _, r in ipairs(rs) do
    local dx, dy, w = math.cos(r[4]), math.sin(r[4]), r[6]
    local m11, m12, m22 = 1 - dx * dx, -dx * dy, 1 - dy * dy
    a11, a12, a22 = a11 + w * m11, a12 + w * m12, a22 + w * m22
    b1, b2 = b1 + w * (m11 * r[1] + m12 * r[2]), b2 + w * (m12 * r[1] + m22 * r[2])
    W = W + w
  end
  local det, tr = a11 * a22 - a12 * a12, a11 + a22
  if tr <= 0 or det < 0.04 * tr * tr then return nil end -- (two views 23 degrees apart and more)
  local px, py = (a22 * b1 - a12 * b2) / det, (a11 * b2 - a12 * b1) / det
  local zs, ds = 0, 0
  for _, r in ipairs(rs) do
    local dx, dy, w = math.cos(r[4]), math.sin(r[4]), r[6]
    local t = (px - r[1]) * dx + (py - r[2]) * dy
    if t < -3 then return nil end -- behind a camera: not a crossing of these views
    local ox, oy = r[1] + t * dx - px, r[2] + t * dy - py
    ds = ds + w * (ox * ox + oy * oy)
    zs = zs + w * (r[3] - math.max(t, 0) * math.tan(r[5]) - 2)
  end
  return px, py, zs / W, math.max(0.5, math.sqrt(ds / W))
end

-- 6.17.0-beta6: a place off every room is pulled into the nearest one. rooms = { { u, v, half width, half height }, ... } (the map's
-- room pictures); returns u, v (unchanged inside a room or when the nearest room is farther than maxD yards)
function DL.Snap(rooms, u, v, maxD)
  local bu, bv, bd
  for _, r in ipairs(rooms) do
    local du = math.max(math.abs(u - r[1]) - r[3], 0)
    local dv = math.max(math.abs(v - r[2]) - r[4], 0)
    if du == 0 and dv == 0 then return u, v end
    local d = du * du + dv * dv
    if not bd or d < bd then
      bd = d
      bu = math.max(r[1] - r[3], math.min(r[1] + r[3], u))
      bv = math.max(r[2] - r[4], math.min(r[2] + r[4], v))
    end
  end
  if bd and bd <= (maxD or 30) ^ 2 then return bu, bv end
  return u, v
end
function DL.Fix() return fix end
