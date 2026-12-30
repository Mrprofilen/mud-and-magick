-- Theatre: Classic's support call-ins on Theatre maps. The game was written for a 720 px strip:
--   * strafe, bomb, paratroopers and the B-17 take only an x and pick their y inside the strip (randNbr(720) ...);
--     here that strip is moved to the target: around the radio man's click (bomb, strafe), the squad
--     (paratroopers) or the camera (B-17, which also covers 2 screens instead of the whole map);
--   * artillery-type salvoes re-roll a shell that lands outside y 0-720 (qm.toml "Map height" patches call
--     T.stripReroll: here such a shell is kept on the map instead);
--   * planes fly along the top of the view, as they do on the game's own screen.
-- With Theatre not live, everything runs as the game's own.

local T = Theatre

T.STRIP_H = 720
T.B17_WIDTH = 2560
T.strip = nil   -- { dx, dy } while a call-in runs: its immediate explosions are moved by it

-- The delayed actions a call-in queues, and which of their arguments are x and y.
local SHIFT = {
  createExplosion = { x = "arg2", y = "arg3" },
  createAirborneParachute = { x = "arg1", y = "arg2" },
}

--- From the patched re-roll lines: a shell outside the strip is kept on the map (nil when not live: the game's
--- own re-roll).
function T.stripReroll(y)
  if not T.live() then return nil end
  return T.clamp(y, 0, T.mapH())
end

local function squadCentre()
  local sx, sy, n = 0, 0, 0
  for _, d in ipairs(player.deployedTroops or {}) do
    if T.isOwnSoldier(d) then sx, sy, n = sx + d.x, sy + d.y, n + 1 end
  end
  if n > 0 then return sx / n, sy / n end
  local x1, y1, x2, y2 = T.view()
  return (x1 + x2) / 2, (y1 + y2) / 2
end

-- The y the radio man was given with this x (the game passes only callx on); else the squad's.
local function calledY(x)
  for _, d in ipairs(player.deployedTroops or {}) do
    if d.callx == x and type(d.cally) == "number" then return d.cally end
  end
  local _, y = squadCentre()
  return y
end

local function stripCall(name, where)
  T.wrap(name, function(orig, ...)
    if not T.live() or T.strip then return orig(...) end
    local dx, dy, width = where(...)
    local queue = player.delayedAction
    local n0 = queue and #queue or 0
    local endLine = player.endLine
    T.strip = { dx = dx, dy = dy }
    if width then player.endLine = width end
    local ok, a, b = pcall(orig, ...)
    player.endLine = endLine
    T.strip = nil
    for i = n0 + 1, queue and #queue or 0 do
      local q, f = queue[i], SHIFT[queue[i].action]
      if f then
        if type(q[f.x]) == "number" then q[f.x] = q[f.x] + dx end
        if type(q[f.y]) == "number" then q[f.y] = q[f.y] + dy end
      end
    end
    if not ok then error(a, 0) end
    return a, b
  end)
end

T.installs[#T.installs + 1] = function()
  -- Bomb: y 120-620 in the strip (a flare's spot is a real one: left as it is).
  stripCall("alliedBomb", function(x)
    if type(player.alliedFlarex) == "number" and player.alliedFlarex ~= -99 then return 0, 0 end
    return 0, calledY(x) - 370
  end)
  stripCall("alliedStrafe", function(x) return 0, calledY(x) - T.STRIP_H / 2 end)
  stripCall("alliedAirborneDrop", function()
    local _, y = squadCentre()
    return 0, y - T.STRIP_H / 2
  end)
  stripCall("b17Run", function()
    local x1, y1, x2, y2 = T.view()
    return (x1 + x2) / 2 - T.B17_WIDTH / 2, (y1 + y2) / 2 - T.STRIP_H / 2, T.B17_WIDTH
  end)
  T.wrap("createExplosion", function(orig, tag, x, y, ...)
    local s = T.strip
    if s and type(x) == "number" and type(y) == "number" then x, y = x + s.dx, y + s.dy end
    return orig(tag, x, y, ...)
  end)
  T.wrap("addPlane", function(orig, plane, typez, x, y, ...)
    if T.live() and type(y) == "number" then
      local _, top = T.view()
      y = y + top
    end
    return orig(plane, typez, x, y, ...)
  end)
end

--- fireUpdate (qm.toml flee_fire_*): on a Theatre map a burnt soldier runs FLEE_FIRE px straight away from the
--- fire, kept on the map; sets dude.targety and returns the x (nil off Theatre: the game's own x).
T.FLEE_FIRE = 500
function T.fleeFire(dude, fire)
  if not (T.live() and type(dude) == "table" and type(fire) == "table" and fire.x and fire.y) then return nil end
  local dx, dy = dude.x - fire.x, dude.y - fire.y
  local d = math.sqrt(dx * dx + dy * dy)
  if d < 1 then
    local a = math.random() * 2 * math.pi
    dx, dy, d = math.cos(a), math.sin(a), 1
  end
  local x = math.max(100, math.min((T.w or dude.x + 600) - 100, dude.x + dx / d * T.FLEE_FIRE))
  local y = math.max(100, math.min((T.h or TheatreMapH or 720) - 100, dude.y + dy / d * T.FLEE_FIRE))
  dude.targety = y
  return x
end

return T
