-- Theatre: time controls (plan §3.1, D2). A bar at the top right: II (pause), > (play), x2, x4, x10;
-- keys P (pause / resume), = and - (faster / slower). Always optional: the speed stays x1 unless chosen.
--   Pause   the battle update doesn't run; orders can still be given (the game's own pause, Escape or
--           Space, still opens its menu as before).
--   Faster  the battle update (runTime0) runs several times a frame, at most MAX_STEP seconds each, so
--           movement and collisions stay as stable as at x1.
-- Options (Theatre's settings): "time_controls" (default on) shows the bar and enables the keys;
-- "drop_on_contact" (default off) goes back to x1 when anyone fires within CONTACT_RANGE px of your soldiers.

local T = Theatre
local log = T.log

T.SPEEDS = { 0, 1, 2, 4, 10 }
T.MAX_STEP = 1 / 30
T.CONTACT_RANGE = 2000
T.time = { speed = 1, resume = 1, contactFlash = 0 }

local function setting(id, default)
  local s = QM and QM.settings and QM.settings.theatre
  local v = s and s[id]
  if v == nil then return default end
  return v
end

function T.timeControlsOn() return setting("time_controls", true) ~= false end

function T.setSpeed(s)
  if not (T.live() and T.timeControlsOn()) then return end
  local t = T.time
  if s == 0 and t.speed ~= 0 then t.resume = t.speed end
  t.speed = s
end

function T.togglePause()
  local t = T.time
  if t.speed == 0 then T.setSpeed(t.resume or 1) else T.setSpeed(0) end
end

local function stepSpeed(dir)
  local cur = 1
  for i, s in ipairs(T.SPEEDS) do if s == T.time.speed then cur = i end end
  T.setSpeed(T.SPEEDS[T.clamp(cur + dir, 2, #T.SPEEDS)])   -- the keys step between x1 and x10; P pauses
end
function T.speedUp() stepSpeed(1) end
function T.speedDown() stepSpeed(-1) end

-- ---------------------------------------------------------------------------------------------
-- The bar (screen space, drawn from beginHud; clicks from Theatre.mousePressed)
-- ---------------------------------------------------------------------------------------------

local BAR = { x = 1280 - 8 - 5 * 46, y = 24, w = 42, h = 22, gap = 4 }
local LABELS = { "II", ">", "x2", "x4", "x10" }

local function slotAt(mx, my)
  if my < BAR.y or my > BAR.y + BAR.h then return nil end
  for i = 1, #T.SPEEDS do
    local x = BAR.x + (i - 1) * (BAR.w + BAR.gap)
    if mx >= x and mx <= x + BAR.w then return i end
  end
  return nil
end

function T.drawTimeBar()
  if not T.timeControlsOn() then return end
  local g = love.graphics
  local pr, pg, pb, pa = g.getColor()
  for i, s in ipairs(T.SPEEDS) do
    local x = BAR.x + (i - 1) * (BAR.w + BAR.gap)
    local on = T.time.speed == s
    if on then g.setColor(1, 0.85, 0.3, 0.9) else g.setColor(0, 0, 0, 0.55) end
    g.rectangle("fill", x, BAR.y, BAR.w, BAR.h)
    g.setColor(1, 1, 1, 0.9)
    g.rectangle("line", x, BAR.y, BAR.w, BAR.h)
    if on then g.setColor(0, 0, 0, 1) else g.setColor(1, 1, 1, 1) end
    g.printf(LABELS[i], x, BAR.y + 4, BAR.w, "center")
  end
  local t = T.time
  local note = t.speed == 0 and "PAUSED" or (t.contactFlash > 0 and "CONTACT: x1" or nil)
  if note then
    g.setColor(0, 0, 0, 0.6)
    g.rectangle("fill", BAR.x - 96, BAR.y, 90, BAR.h)
    g.setColor(1, 0.85, 0.3, 1)
    g.printf(note, BAR.x - 96, BAR.y + 4, 90, "center")
  end
  g.setColor(pr, pg, pb, pa)
end

local swallowRelease = false
function T.timeBarPressed(x, y, button)
  if not T.timeControlsOn() then return false end
  local i = slotAt(x, y)
  if not i then return false end
  if button == 1 then T.setSpeed(T.SPEEDS[i]) end
  swallowRelease = true
  return true
end

function T.timeBarReleased()
  if swallowRelease then swallowRelease = false; return true end
  return false
end

-- ---------------------------------------------------------------------------------------------
-- Contact: anyone firing near one of your soldiers (checked 4 times a second while faster than x1)
-- ---------------------------------------------------------------------------------------------

local function contact()
  local troops = player.deployedTroops or {}
  local r2 = T.CONTACT_RANGE * T.CONTACT_RANGE
  for _, s in ipairs(troops) do
    if (s.activeShooter or 0) > 0 and (s.health or 0) > 0 then
      if T.isOwnSoldier(s) then return true end
      for _, d in ipairs(troops) do
        if T.isOwnSoldier(d) and (d.x - s.x) ^ 2 + (d.y - s.y) ^ 2 < r2 then return true end
      end
    end
  end
  return false
end

local checkTimer = 0
T.preUpdates[#T.preUpdates + 1] = function(dt)
  local t = T.time
  if t.contactFlash > 0 then t.contactFlash = t.contactFlash - dt end
  if not T.live() or t.speed <= 1 or not setting("drop_on_contact", false) then return end
  checkTimer = checkTimer + dt
  if checkTimer < 0.25 then return end
  checkTimer = 0
  if contact() then
    t.speed = 1
    t.contactFlash = 3
    log("contact: back to x1")
  end
end

-- ---------------------------------------------------------------------------------------------
-- The battle update at the chosen speed
-- ---------------------------------------------------------------------------------------------

T.installs[#T.installs + 1] = function()
  T.wrap("runTime0", function(orig, dt, ...)
    local s = T.time.speed
    if s == 1 or not T.live() then return orig(dt, ...) end
    if s == 0 then return end
    local total = dt * s
    local n = math.max(1, math.ceil(total / T.MAX_STEP - 1e-9))
    for _ = 1, n do orig(total / n, ...) end
  end)
end

T.onBegin[#T.onBegin + 1] = function() T.time.speed, T.time.resume, T.time.contactFlash = 1, 1, 0 end
T.onFinish[#T.onFinish + 1] = function() T.time.speed, T.time.resume, T.time.contactFlash = 1, 1, 0 end

return T
