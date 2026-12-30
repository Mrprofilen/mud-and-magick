-- Theatre: a 2D engine layer for Mud and Blood on QuarterMaster (Persistent Mission plan, Phase 1).
--
-- The game's battle is a side-scroller strip 720 px tall. Theatre turns it into a large 2D map with a
-- vertical camera and zoom, while a game mode built on it is running. It holds no game-mode logic.
--
-- A mode calls Theatre.begin{...} once its own `player` table exists (before building the map, so the
-- game's builders see the map's height), and Theatre.finish() when it leaves. Theatre is "live" only
-- while that same player table is in battle; everything else runs exactly as in the game.
--
-- How the camera works: the game's player.screeny stays 0, as in vanilla. The vertical offset is
-- TheatreCamY, applied in the world transform (qm.toml) and added back to the mouse. The game turns a
-- click into a map point with `x + player.screenx, y + player.screeny`, so the mouse is handed to the
-- game as a "virtual" screen point: (mouse / zoom) + (0, TheatreCamY). The HUD keeps the real mouse
-- and is drawn unscaled after Theatre.beginHud().
--
-- Modules: theatre_cull (grid index, draw culling, local views), theatre_compat (the four Gamiseus
-- mods), theatre_game (the game's own 1.0 modules), theatre_wf_window (temporary), theatre_gc (collector pacing), theatre_mapsheet (M key),
-- theatre_time (pause and speed), theatre_diag (diagnostics).

local T = _G.Theatre or {}
_G.Theatre = T

T.VERSION = "0.1.0"
T.SECTOR = 2048               -- sector size: the grid overlay, sector names, the map sheet
T.ZMAX = 1.5
T.ZMIN = 0.2
T.MARKER_ZOOM = 0.6           -- below this zoom, your soldiers get a marker that keeps its size on screen
T.EAR_HEIGHT = 300

-- Globals the patched game code reads. 720 and 0 mean "the game as it is".
TheatreMapH = TheatreMapH or 720
TheatreCamY = TheatreCamY or 0

T.cam = T.cam or { x = 0, y = 0, z = 1 }
T.opts = nil                  -- the running mode's options (nil: not begun)
T.owner = nil                 -- the player table the mode began with
T.frame = 0
T.showGrid = false
T.hudPhase = false

function T.log(fmt, ...)
  print("[Theatre] " .. string.format(fmt, ...))
end
local log = T.log

function T.clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end
local clamp = T.clamp

-- ---------------------------------------------------------------------------------------------
-- Begin and finish
-- ---------------------------------------------------------------------------------------------

--- Begun by a mode, with its player table loaded (in battle or not).
function T.begun()
  return T.opts ~= nil and type(player) == "table" and player == T.owner
end

--- Begun and in battle: the camera, zoom, culling and fixes apply.
function T.live()
  return T.opts ~= nil and type(player) == "table" and player == T.owner and player.gameState == 0
end

--- Starts the 2D map. opts: w, h (map size in px); ground = fn(x1, y1, x2, y2) drawing the ground in
--- map space (default: the game's background tiled); overlay = fn() in map space; status = fn() -> text
--- for the top line; onFinish = fn().
function T.begin(opts)
  assert(type(opts) == "table" and opts.w and opts.h, "Theatre.begin needs w and h")
  T.opts = opts
  T.owner = player
  T.w, T.h = opts.w, opts.h
  TheatreMapH = opts.h
  TheatreCamY = 0
  player.endLine = opts.w
  player.mapWidth = opts.w
  player.mapHeight = opts.h
  T.cam = { x = 0, y = 0, z = 1 }
  T.hudPhase = false
  for _, fn in ipairs(T.onBegin) do fn(opts) end
  log("begun: map %d x %d", opts.w, opts.h)
end

--- Back to the game as it is.
function T.finish()
  if not T.opts then return end
  local opts = T.opts
  T.opts, T.owner = nil, nil
  TheatreMapH = 720
  TheatreCamY = 0
  T.cam = { x = 0, y = 0, z = 1 }
  T.hudPhase = false
  for _, fn in ipairs(T.onFinish) do fn() end
  if opts.onFinish then pcall(opts.onFinish) end
  log("finished")
end

-- Submodules reset their state here (each adds a function).
T.onBegin, T.onFinish = T.onBegin or {}, T.onFinish or {}

-- ---------------------------------------------------------------------------------------------
-- Camera and zoom
-- ---------------------------------------------------------------------------------------------

local function mapW() return T.w or (player and player.endLine) or 12600 end
local function mapH() return T.h or TheatreMapH or 720 end
T.mapW, T.mapH = mapW, mapH

function T.minZoom()
  return math.max(T.ZMIN, 1280 / mapW(), 720 / mapH())
end

function T.clampCamera()
  local c = T.cam
  c.z = clamp(c.z, T.minZoom(), T.ZMAX)
  local vw, vh = 1280 / c.z, 720 / c.z
  c.x = clamp(c.x, 0, math.max(0, mapW() - vw))
  c.y = clamp(c.y, 0, math.max(0, mapH() - vh))
end

--- The view in map px: x1, y1, x2, y2, plus a margin.
function T.view(margin)
  local c, m = T.cam, margin or 0
  local x, y = player.screenx or c.x, c.y
  return x - m, y - m, x + 1280 / c.z + m, y + 720 / c.z + m
end

--- Hands the camera to the game: player.screenx is the left edge, screeny stays 0.
local function applyCamera()
  local c = T.cam
  player.masterScreenx = c.x
  player.screenx = c.x
  player.masterScreeny = 0
  player.screeny = 0
  TheatreCamY = c.y
  c.lastX = c.x
end

--- In place of the game's screenControl while live: WASD / arrows in both directions.
function T.updateCamera(dt)
  local c = T.cam
  -- The game moves the camera itself sometimes (minimap click, double-click on a portrait).
  if c.lastX and player.masterScreenx and math.abs(player.masterScreenx - c.lastX) > 0.5 then
    c.x = player.masterScreenx
  end
  local kb = love.keyboard
  local vx, vy = 0, 0
  if kb.isDown("right", "d") then vx = vx + 1 end
  if kb.isDown("left", "a") then vx = vx - 1 end
  if kb.isDown("down", "s") then vy = vy + 1 end
  if kb.isDown("up", "w") then vy = vy - 1 end
  if vx ~= 0 or vy ~= 0 then
    local speed = 7 * (player.scrollSpeed or 60) * 1.5 / c.z   -- the same speed on screen at any zoom
    if kb.isDown("lshift", "rshift") then speed = speed * 3 end
    c.x = c.x + vx * speed * dt
    c.y = c.y + vy * speed * dt
  end
  T.clampCamera()
  applyCamera()
end

--- Zooms by `factor`, keeping the map point under screen point (sx, sy) where it is.
function T.zoomAt(sx, sy, factor)
  local c = T.cam
  local wx, wy = c.x + sx / c.z, c.y + sy / c.z
  c.z = clamp(c.z * factor, T.minZoom(), T.ZMAX)
  c.x, c.y = wx - sx / c.z, wy - sy / c.z
  T.clampCamera()
  applyCamera()
end

function T.zoomIn() if T.live() then T.zoomAt(640, 360, 1.25) end end
function T.zoomOut() if T.live() then T.zoomAt(640, 360, 1 / 1.25) end end

--- Centres the camera on a map point.
function T.lookAt(x, y)
  local c = T.cam
  c.x, c.y = x - 640 / c.z, y - 360 / c.z
  T.clampCamera()
  applyCamera()
end

--- The player's living soldiers (allied and under the player's control).
function T.isOwnSoldier(d)
  return d.faction == "allied" and d.playerControlled == 1 and (d.health or 0) > 0
end

function T.centerOnSquad()
  if not T.live() then return end
  local sx, sy, n = 0, 0, 0
  for _, d in ipairs(player.deployedTroops or {}) do
    if T.isOwnSoldier(d) then sx, sy, n = sx + d.x, sy + d.y, n + 1 end
  end
  if n > 0 then T.lookAt(sx / n, sy / n) end
end

function T.toggleGrid()
  if T.live() then T.showGrid = not T.showGrid end
end

--- The listener for sound volume and distance effects (patched in for the game's
--- distanceCheck(x-640, y-360, player.screenx, player.screeny) calls): the distance from the real view
--- centre, in screen pixels (what is on screen sounds near at any zoom), plus a little "height" when
--- zoomed out. Vanilla distance while not live.
function TheatreEarCheck(ax, ay, sx, sy)
  if not T.live() then return distanceCheck(ax, ay, sx, sy) end
  local z = T.cam.z
  local cx = (player.screenx or 0) + 640 / z
  local cy = T.cam.y + (player.screeny or 0) + 360 / z
  local d = distanceCheck(ax + 640, ay + 360, cx, cy)
  return d * z + (1 - math.min(z, 1)) * T.EAR_HEIGHT
end

--- Sector name for a column and row from 0: rows A, B, ... Z, AA, AB, ...; columns from 1 ("C2").
function T.sectorName(col, row)
  local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  local r
  if row < 0 then r = "?"
  elseif row < 26 then r = letters:sub(row + 1, row + 1)
  else r = letters:sub(math.floor(row / 26), math.floor(row / 26)) .. letters:sub(row % 26 + 1, row % 26 + 1) end
  return r .. tostring(col + 1)
end

-- ---------------------------------------------------------------------------------------------
-- The mouse
-- ---------------------------------------------------------------------------------------------

-- Buttons placed on the map; every other button in the game's `buttons` list is HUD.
local WORLD_BUTTONS = { "troop_", "veh_", "buildingz", "cargoCratez", "gunCratez", "lootClick",
  "lootCratez", "supplyCratez", "tipCuez" }
local worldLabel = {}
local function isWorldLabel(label)
  local v = worldLabel[label]
  if v == nil then
    v = false
    for i = 1, #WORLD_BUTTONS do
      if label:sub(1, #WORLD_BUTTONS[i]) == WORLD_BUTTONS[i] then v = true break end
    end
    worldLabel[label] = v
  end
  return v
end

local hudCache = { x = nil, y = nil, frame = -1, result = false }

--- Whether the screen point is on one of the game's HUD buttons (rebuilt every frame at
--- player.screenx + their screen position). One answer per frame and position.
function T.isHudPoint(mx, my)
  if type(buttons) ~= "table" then return false end
  if hudCache.frame == T.frame and hudCache.x == mx and hudCache.y == my then return hudCache.result end
  local px, py = mx + (player.screenx or 0), my + (player.screeny or 0)
  local result = false
  for i = 1, #buttons do
    local b = buttons[i]
    if b and type(b.label) == "string" and b.X and b.width and not isWorldLabel(b.label) then
      if px > b.X and px < b.X + b.width and py > b.Y and py < b.Y + b.height then
        result = true
        break
      end
    end
  end
  hudCache.x, hudCache.y, hudCache.frame, hudCache.result = mx, my, T.frame, result
  return result
end

--- The game's pause menu (Escape) is up: it is drawn over everything in screen coordinates and takes every click.
function T.menuOpen() return pause == 1 and type(player) == "table" and player.gameState == 0 end

--- The point the game should see for a real screen point.
function T.toVirtual(mx, my)
  if not T.live() or T.hudPhase or T.menuOpen() or T.isHudPoint(mx, my) then return mx, my end
  local c = T.cam
  return mx / c.z, my / c.z + c.y
end

--- The real mouse position (love.mouse.getPosition is replaced by the virtual one).
T.rawMousePosition = T.rawMousePosition or love.mouse.getPosition

--- The map point under the real mouse.
function T.mouseMapPoint()
  local c = T.cam
  local mx, my = T.rawMousePosition()
  return c.x + mx / c.z, c.y + my / c.z
end

local function installMouse()
  local mouse = love.mouse
  local rawPos = mouse.getPosition
  T.rawMousePosition = rawPos
  mouse.getPosition = function() return T.toVirtual(rawPos()) end
  mouse.getX = function()
    local x = T.toVirtual(rawPos())
    return x
  end
  mouse.getY = function()
    local _, y = T.toVirtual(rawPos())
    return y
  end
  -- love.mousepressed / love.mousereleased are NOT wrapped: QuarterMaster's input system re-wraps them
  -- whenever something else is in them, and two wrappers that each call the other overflow the stack.
  -- The clicks are converted on the first line of the game's own handlers (qm.toml).
  -- The wheel: QuarterMaster's handler passes it on to input.origWheelMoved (the game's own handler, for its
  -- menus), so ours goes there, passes it on to the game's, and never calls QuarterMaster's.
  local qmInput = QM and QM.Input
  if qmInput and qmInput.handleWheelMoved and love.wheelmoved == qmInput.handleWheelMoved then
    if qmInput.origWheelMoved ~= qmInput.handleWheelMoved then T.prevWheel = qmInput.origWheelMoved end
    qmInput.origWheelMoved = T.onWheel
    log("mouse wheel: at the end of QuarterMaster's input chain")
  else
    local prev = love.wheelmoved
    if qmInput and prev == qmInput.handleWheelMoved then prev = nil end
    T.prevWheel = prev
    love.wheelmoved = T.onWheel
    log("mouse wheel: love.wheelmoved")
  end
end

--- The mouse wheel: the map sheet, else zoom while live, else whatever handled it before.
function T.onWheel(dx, dy, ...)
  if T.live() and not T.menuOpen() and dy and dy ~= 0 then
    if T.mapWheel and T.mapWheel(dy) then return end
    if dy > 0 then
      local mx, my = T.rawMousePosition()
      T.zoomAt(mx, my, 1.15 ^ dy)                    -- in: toward the cursor
    else
      T.zoomAt(640, 360, 1 / (1.15 ^ -dy))           -- out: around the middle of the screen
    end
    return
  end
  if T.prevWheel and T.prevWheel ~= T.onWheel then return T.prevWheel(dx, dy, ...) end
end

--- From the first lines of the game's love.mousepressed / mousereleased (qm.toml): the map sheet
--- may take the click (returns true), else the point the game should see.
--- The mode's HUD: T.hudDraws = { fn() } drawn in screen space after the time bar; T.hudPresses = { fn(x, y, button)
--- -> true when it takes the click } (screen coordinates; the release that follows is swallowed too).
T.hudDraws, T.hudPresses = T.hudDraws or {}, T.hudPresses or {}
local hudSwallow = false

function T.mousePressed(x, y, button)
  if T.menuOpen() then return false, x, y end
  if T.mapMousePressed and T.mapMousePressed(x, y, button) then return true end
  if T.timeBarPressed and T.timeBarPressed(x, y, button) then return true end
  for i = 1, #T.hudPresses do
    local ok, took = pcall(T.hudPresses[i], x, y, button)
    if ok and took then hudSwallow = true; return true end
  end
  return false, T.toVirtual(x, y)
end

function T.mouseReleased(x, y, button)
  if T.menuOpen() then                       -- a drag begun before the menu opened ends here; the menu gets the click
    if T.mapMouseReleased then T.mapMouseReleased(x, y, button) end
    if T.timeBarReleased then T.timeBarReleased() end
    hudSwallow = false
    return false, x, y
  end
  if T.mapMouseReleased and T.mapMouseReleased(x, y, button) then return true end
  if T.timeBarReleased and T.timeBarReleased() then return true end
  if hudSwallow then hudSwallow = false; return true end
  return false, T.toVirtual(x, y)
end

-- ---------------------------------------------------------------------------------------------
-- Once per frame, before the game's update (qm.toml)
-- ---------------------------------------------------------------------------------------------

T.preUpdates = T.preUpdates or {}   -- fn(dt), in order; submodules and modes add theirs

function T.preUpdate(dt)
  T.frame = T.frame + 1
  for i = 1, #T.preUpdates do T.preUpdates[i](dt) end
end

-- ---------------------------------------------------------------------------------------------
-- Drawing hooks (called from the patched drawState0)
-- ---------------------------------------------------------------------------------------------

--- In place of the background image: the mode's ground (or the game's background tiled) over the view,
--- then the zoom for the rest of drawState0 (the game's own translate comes next).
function T.drawGround()
  local g = love.graphics
  local c = T.cam
  local z = c.z
  local cx, cy = player.screenx or 0, (player.screeny or 0) + c.y
  local x2, y2 = cx + 1280 / z, cy + 720 / z
  g.push()
  g.scale(z)
  g.translate(-cx, -cy)
  g.setColor(1, 1, 1, 1)
  if T.opts.ground then
    local ok, err = pcall(T.opts.ground, cx, cy, x2, y2)
    if not ok and not T.groundError then T.groundError = true; log("ground layer failed: %s", tostring(err)) end
  elseif bg then
    local w, h = bg:getWidth(), bg:getHeight()
    local y = math.floor(cy / h) * h
    while y < y2 do
      local x = math.floor(cx / w) * w
      while x < x2 do g.draw(bg, x, y); x = x + w end
      y = y + h
    end
  end
  g.setColor(1, 1, 1, 1)
  g.pop()
  g.scale(z)
end

--- Zoomed out: a ring on each of your soldiers (white when selected), the same size on screen.
local function drawSquadMarkers()
  local c = T.cam
  if c.z >= T.MARKER_ZOOM then return end
  local g = love.graphics
  local r = 9 / c.z
  g.setLineWidth(2.5 / c.z)
  for _, d in ipairs(player.deployedTroops or {}) do
    if T.isOwnSoldier(d) then
      if d.selected then g.setColor(1, 1, 1, 0.95) else g.setColor(0.35, 0.7, 1, 0.9) end
      g.circle("line", d.x, d.y, r)
    end
  end
end

local function drawGrid()
  local g = love.graphics
  local c = T.cam
  local x0, y0, x1, y1 = T.view()
  local s = T.SECTOR
  g.setLineWidth(2 / c.z)
  g.setColor(1, 0.85, 0.2, 0.8)
  local cs, rs = math.floor(x0 / s), math.floor(y0 / s)
  for col = cs, math.floor(x1 / s) + 1 do g.line(col * s, y0, col * s, y1) end
  for row = rs, math.floor(y1 / s) + 1 do g.line(x0, row * s, x1, row * s) end
  for col = cs, math.floor(x1 / s) do
    for row = rs, math.floor(y1 / s) do
      if col >= 0 and row >= 0 then g.print(T.sectorName(col, row), col * s + 12, row * s + 12, 0, 2 / c.z, 2 / c.z) end
    end
  end
  g.setColor(1, 0.3, 0.3, 0.9)
  g.rectangle("line", 0, 0, mapW(), mapH())
end

--- World-space overlay (where other mods draw theirs): squad markers, the mode's overlay, the grid.
function T.drawWorldOverlay()
  local g = love.graphics
  local pr, pg, pb, pa = g.getColor()
  local lw = g.getLineWidth()
  drawSquadMarkers()
  if T.opts.overlay then pcall(T.opts.overlay) end
  if T.showGrid then drawGrid() end
  g.setLineWidth(lw)
  g.setColor(pr, pg, pb, pa)
end

--- From here on drawState0 draws the HUD: no zoom, no vertical offset, the real mouse.
function T.beginHud()
  local g = love.graphics
  g.origin()
  local c = T.cam
  local wx, wy = T.mouseMapPoint()
  local sector = T.sectorName(math.floor(wx / T.SECTOR), math.floor(wy / T.SECTOR))
  local extra = T.opts.status and T.opts.status() or ""
  local text = string.format("%szoom %.2f  |  map %d x %d  |  mouse %d, %d  |  sector %s  |  FPS %d", extra, c.z,
    mapW(), mapH(), wx, wy, sector, love.timer.getFPS())
  local pr, pg, pb, pa = g.getColor()
  g.setColor(0, 0, 0, 0.55)
  g.rectangle("fill", 0, 0, 1280, 18)
  g.setColor(1, 1, 1, 1)
  g.print(text, 6, 2)
  g.setColor(pr, pg, pb, pa)
  if T.drawTimeBar then T.drawTimeBar() end
  for i = 1, #T.hudDraws do pcall(T.hudDraws[i]) end
  g.setColor(pr, pg, pb, pa)
  g.translate(-(player.screenx or 0), -(player.screeny or 0))
  T.hudPhase = true
end

-- ---------------------------------------------------------------------------------------------
-- Wrapping the game's functions (from love.load, once everything is defined)
-- ---------------------------------------------------------------------------------------------

--- Replaces global function `name` with fn(orig, ...). Logs and does nothing if it isn't a function.
function T.wrap(name, fn)
  local orig = _G[name]
  if type(orig) ~= "function" then
    log("could not wrap %s: not a function", name)
    return false
  end
  _G[name] = function(...) return fn(orig, ...) end
  return true
end

-- Diagnostic spans (theatre_diag): time per part of the frame. No-ops until theatre_diag is loaded.
T.spans = T.spans or {}
local function spanEnd(label, t0, ...)
  T.spans[label] = (T.spans[label] or 0) + (love.timer.getTime() - t0) * 1000
  return ...
end
--- Runs fn(...) and adds its time to span `label`; returns what fn returns.
function T.timed(label, fn, ...)
  return spanEnd(label, love.timer.getTime(), fn(...))
end

T.installs = T.installs or {}   -- fn(), run once from love.load; submodules add theirs

function T.install()
  if T.installDone then return end
  T.installDone = true
  installMouse()
  -- Our camera in place of the game's.
  T.wrap("screenControl", function(orig, dt, ...)
    if T.live() then return T.updateCamera(dt) end
    return orig(dt, ...)
  end)
  -- The draw: culling around the game's drawing, the map sheet on top; the HUD phase ends with the frame.
  T.wrap("drawState0", function(orig, ...)
    if not T.live() then return orig(...) end
    local t0 = love.timer.getTime()
    if T.updateStart then T.spans["update (all)"] = (t0 - T.updateStart) * 1000; T.updateStart = nil end
    if T.cullBegin then T.timed("draw: cull", T.cullBegin) end
    local ok, err = T.timed("draw: game", pcall, orig, ...)
    if T.cullEnd then T.cullEnd() end
    T.hudPhase = false
    T.spans["draw (all)"] = (love.timer.getTime() - t0) * 1000
    if ok and T.drawMapSheet then T.drawMapSheet() end
    if not ok then error(err, 0) end
  end)
  for _, fn in ipairs(T.installs) do
    local ok, err = pcall(fn)
    if not ok then log("an install step failed: %s", tostring(err)) end
  end
  log("installed (version %s)", T.VERSION)
end

-- The submodules, each adding to T.
require "includes/theatre_cull"
require "includes/theatre_compat"
require "includes/theatre_game"
require "includes/theatre_gc"
require "includes/theatre_mapsheet"
require "includes/theatre_time"
require "includes/theatre_diag"
require "includes/theatre_strip"

return T
