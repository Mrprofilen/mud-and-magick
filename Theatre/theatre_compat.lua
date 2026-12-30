-- Theatre: the four Gamiseus library mods (and some game functions) on a large 2D map.
--
-- Each fix applies only while Theatre is live; otherwise the mod's own code runs unchanged. Every call
-- into another mod is guarded: with that mod off, its fix is skipped.
--   TrueSight      syncs only an active area around the units and the camera (cached views).
--   Squad Tactics  its slot planner looks ~340 px around the click but walks every object: local view.
--   Wayfinder      grid over a window around the action (TEMPORARY copy of its builder, theatre_wf_window),
--                  and no re-sync while lists are swapped.
--   PerfKit        its baked layers cover only the game's 720 px strip: the decals and particles in view are drawn.
--   stepInTree     the game's check walks every tree: from the grid index instead.

local T = Theatre
local log = T.log

-- ---------------------------------------------------------------------------------------------
-- TrueSight: the active area (where soldiers can see each other, widened, snapped to 2048 px so it
-- stays the same while units move about). The views are cached, so TrueSight sees the same lists
-- from call to call and only re-syncs when the area or a list changes.
-- ---------------------------------------------------------------------------------------------

T.TS_MARGIN, T.TS_NEAR = 1500, 2000
local TS_LISTS = { "forest", "rocks", "placeables", "losBlockers", "groundType" }
local tsCache = { key = nil, lens = {}, views = {}, frame = nil, area = nil }

-- The area: the player's soldiers who are moving, selected or fighting, or have a living enemy within TS_NEAR, and
-- the enemies within TS_NEAR of them. Every sight check is between things there (soldiers, a blast and the men round
-- it, mines). Not every living soldier (men idle at a base far away stretched it over kilometres, and when a shell
-- broke a tree the whole area was re-synced, up to 0.9 s), and not the view: zoomed out on a 64k map it spans ~10
-- km, and each pan or zoom past a 2048 px line made TrueSight build and destroy thousands of bodies (100-600 ms).
-- Worked out once a frame (each sight check asks). nil: no one to see anyone.
local function trueSightArea()
  if tsCache.frame == T.frame then return tsCache.area end
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  local function add(x, y) x1, y1, x2, y2 = math.min(x1, x), math.min(y1, y), math.max(x2, x), math.max(y2, y) end
  local own, foes = {}, {}
  for _, d in ipairs(player.deployedTroops or {}) do
    if d.x and d.y then
      if T.isOwnSoldier(d) then own[#own + 1] = d
      elseif (d.health or 0) > 0 and (d.dead or 0) ~= 1 then foes[#foes + 1] = d end
    end
  end
  local r2 = T.TS_NEAR * T.TS_NEAR
  local core = {}
  for _, d in ipairs(own) do
    local busy = d.selected or (d.activeShooter or 0) > 0 or (d.targetPointer or 0) ~= 0
      or (type(d.targetx) == "number" and (d.targetx - d.x) ^ 2 + (d.targety - d.y) ^ 2 > 1600)
    if not busy then
      for k = 1, #foes do
        if (foes[k].x - d.x) ^ 2 + (foes[k].y - d.y) ^ 2 < r2 then busy = true; break end
      end
    end
    if busy then add(d.x, d.y); core[#core + 1] = d end
  end
  for _, d in ipairs(foes) do
    for k = 1, #core do
      if (core[k].x - d.x) ^ 2 + (core[k].y - d.y) ^ 2 < r2 then add(d.x, d.y); break end
    end
  end
  local area
  if #core > 0 then
    local m, g = T.TS_MARGIN, 2048
    area = { math.floor((x1 - m) / g) * g, math.floor((y1 - m) / g) * g, math.ceil((x2 + m) / g) * g,
      math.ceil((y2 + m) / g) * g }
  end
  tsCache.frame, tsCache.area = T.frame, area
  return area
end
T.trueSightArea = trueSightArea

function T.trueSightViews()
  local area = trueSightArea()
  local x1, y1, x2, y2, key = 0, 0, 0, 0, "none"   -- (no one to see anyone: empty views, no obstacles to keep)
  if area then
    x1, y1, x2, y2 = area[1], area[2], area[3], area[4]
    key = x1 .. "," .. y1 .. "," .. x2 .. "," .. y2
  end
  local changed = key ~= tsCache.key
  for _, name in ipairs(TS_LISTS) do
    local list = T.realList(name)
    if type(list) == "table" and tsCache.lens[name] ~= #list then changed = true end
  end
  if changed then
    tsCache.key = key
    for _, name in ipairs(TS_LISTS) do
      local list = T.realList(name)
      tsCache.lens[name] = type(list) == "table" and #list or nil
      tsCache.views[name] = area and T.localView(name, x1, y1, x2, y2) or (type(list) == "table" and {} or nil)
    end
  end
  return tsCache.views
end

-- ---------------------------------------------------------------------------------------------
-- The game's stepInTree (is the soldier inside a tree's radius?), from the nearby trees only.
-- ---------------------------------------------------------------------------------------------

function T.stepInTreeIndexed(dude)
  if dude == nil or dude.buff == nil then return false end
  local idx, list = T.indexFor("forest")
  if not idx then return false end
  local cs = T.CULL_CELL
  local cx0, cy0 = math.floor(dude.x / cs), math.floor(dude.y / cs)
  for cx = cx0 - 1, cx0 + 1 do
    for cy = cy0 - 1, cy0 + 1 do
      local cell = idx.cells[cx * 65536 + cy]
      if cell then
        for k = 1, #cell do
          local t = list[cell[k]]
          if t and distanceCheck(dude.x, dude.y, t.x, t.y) < t.radius then return true end
        end
      end
    end
  end
  return false
end

-- ---------------------------------------------------------------------------------------------
-- Wayfinder (TEMPORARY, with theatre_wf_window.lua, until Wayfinder can build a window itself): its
-- grid covers a window around the player's units, their recent move goals, the camera, and every other living
-- soldier within WF_NEAR px of the player's units or the camera (a soldier outside the grid gets paths to its
-- edge). Wayfinder clamps other goals to its grid's edge.
-- ---------------------------------------------------------------------------------------------

T.WF_MARGIN, T.WF_SNAP, T.WF_CAP, T.WF_EDGE, T.WF_NEAR = 2048, 1024, 16384, 768, 2000
T.WF_RESYNC = 2.5        -- s (real) between Wayfinder's own change checks on Theatre maps
T.wf = { win = nil, goals = {} }

--- One of the player's soldiers who needs paths now: walking somewhere, or selected (about to be ordered).
local function active(d)
  return d.selected or (type(d.targetx) == "number" and (d.targetx - d.x) ^ 2 + (d.targety - d.y) ^ 2 > 40 * 40)
end
T.wfActive = active

-- The window covers where paths are wanted: the player's soldiers on the move or selected (not those standing about
-- far away, e.g. at the FOB: they stretched it over kilometres and every rebuild cost a grid of a million cells
-- copied to Wayfinder's worker), their goals, and the enemies near them. Not the view (zoomed out it is ~10 km, and
-- a window built where the camera happened to be helps no one); with none of that, a box round the camera. Units
-- outside the window walk straight (T.wfDirect). The player's vehicles steer by the mode's own routes (Area of
-- Operations), not Wayfinder.
local function wfBox()
  local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
  local function add(x, y) x1, y1, x2, y2 = math.min(x1, x), math.min(y1, y), math.max(x2, x), math.max(y2, y) end
  local own = {}
  for _, d in ipairs(player.deployedTroops or {}) do
    if d.x and d.y and T.isOwnSoldier(d) and active(d) then add(d.x, d.y); own[#own + 1] = d end
  end
  local r2 = T.WF_NEAR * T.WF_NEAR
  for _, d in ipairs(player.deployedTroops or {}) do
    if d.x and d.y and (d.health or 0) > 0 and not T.isOwnSoldier(d) then
      local near = false                      -- (enemies only near the player's active soldiers: not round the view)
      for k = 1, #own do
        if near then break end
        near = (own[k].x - d.x) ^ 2 + (own[k].y - d.y) ^ 2 < r2
      end
      if near then add(d.x, d.y) end
    end
  end
  local now = love.timer.getTime()
  for k = #T.wf.goals, 1, -1 do
    local gl = T.wf.goals[k]
    if now - gl.t > 30 then table.remove(T.wf.goals, k) else add(gl.x, gl.y) end
  end
  if x1 == math.huge then
    local vx1, vy1, vx2, vy2 = T.view()
    add((vx1 + vx2) / 2, (vy1 + vy2) / 2)
  end
  return x1, y1, x2, y2
end

--- The window for the next grid build.
function T.wfWindow()
  local x1, y1, x2, y2 = wfBox()
  local m, g = T.WF_MARGIN, T.WF_SNAP
  x1, y1 = math.floor((x1 - m) / g) * g, math.floor((y1 - m) / g) * g
  x2, y2 = math.ceil((x2 + m) / g) * g, math.ceil((y2 + m) / g) * g
  if x2 - x1 > T.WF_CAP or y2 - y1 > T.WF_CAP then   -- still too big: the cap, around the camera
    local c = T.cam
    local cx, cy = (player.screenx or 0) + 640 / c.z, c.y + 360 / c.z
    x1, y1 = math.floor((cx - T.WF_CAP / 2) / g) * g, math.floor((cy - T.WF_CAP / 2) / g) * g
    x2, y2 = x1 + T.WF_CAP, y1 + T.WF_CAP
  end
  x1, y1 = math.max(-256, x1), math.max(0, y1)
  x2, y2 = math.min(T.mapW() + 256, x2), math.min(T.mapH(), y2)
  local win = { x1 = x1, y1 = y1, x2 = x2, y2 = y2 }
  T.wf.win = win
  return win
end

local function wfInside(x, y, inset)
  local w = T.wf.win
  return w and x >= w.x1 + inset and x <= w.x2 - inset and y >= w.y1 + inset and y <= w.y2 - inset
end

local function ownUnit(unit) return type(unit) == "table" and unit.faction == "allied" and unit.playerControlled == 1 end

-- Wayfinder clamps points outside its grid to the grid's edge: a unit (or its target) outside the window would be
-- sent toward the edge, and back to its target when it re-plans (a live patrol paced on the spot). Such a unit walks
-- straight to its target, as the game alone would (Wayfinder's own "direct" mode: no path, no safe-destination nudge,
-- no unsticking), until the window covers it. Not the player's own units: their far goals widen the window
-- (noteGoal), which needs their path requests.
T.WF_DIRECT_INSET = 48    -- px: three of Wayfinder's cells
function T.wfDirect(unit)
  if not (T.live() and T.wf.win and type(unit) == "table" and type(unit.x) == "number" and type(unit.y) == "number")
      or ownUnit(unit) then
    return false
  end
  local i = T.WF_DIRECT_INSET
  if not wfInside(unit.x, unit.y, i) then return true end
  return type(unit.targetx) == "number" and type(unit.targety) == "number" and not wfInside(unit.targetx, unit.targety, i)
end

local function noteGoal(unit, gx, gy, sx, sy)
  if not (T.live() and ownUnit(unit)) then return end
  local outside = false
  if gx and gy and not wfInside(gx, gy, 200) then
    T.wf.goals[#T.wf.goals + 1] = { x = gx, y = gy, t = love.timer.getTime() }
    outside = true
  end
  if sx and sy and not wfInside(sx, sy, 200) then           -- a soldier outside the window got an order
    T.wf.goals[#T.wf.goals + 1] = { x = sx, y = sy, t = love.timer.getTime() }
    outside = true
  end
  if outside then pathfinding.markDirty() end
end

-- Twice a second: one of the player's soldiers near the window's edge means a new window at the next sync.
local wfTimer = 0
T.preUpdates[#T.preUpdates + 1] = function(dt)
  wfTimer = wfTimer + dt
  if wfTimer < 0.5 then return end
  wfTimer = 0
  if not (T.wf.win and T.live() and type(pathfinding) == "table") then return end
  for _, d in ipairs(player.deployedTroops or {}) do
    if d.x and d.y and T.isOwnSoldier(d) and active(d) and not wfInside(d.x, d.y, T.WF_EDGE) then
      pathfinding.markDirty()
      return
    end
  end
end

-- ---------------------------------------------------------------------------------------------
-- Installation (from love.load)
-- ---------------------------------------------------------------------------------------------

-- Per-soldier searches and their reach (px; urb_engine): a tree under or near him, rocks underfoot, the nearest
-- sight blocker and cover (800 px), cover anywhere (gotoClosestCover2: kept to 1500 px), a hedge line (insideHedge
-- counts the trees in line with a near one: 1000 px).
T.LOCAL_FNS = { underTree = 150, closeTree = 150, stepOnRock = 100, findClosestLOSBlocker = 850, gotoClosestCover = 850,
  gotoClosestCover2 = 1500, insideHedge = 1000, slowedDown = 700, onIncline = 700 }   -- (the last two: every moving
  -- soldier, every frame, walks the cover list; 700 px reaches the largest box, a city block, from its corner)

T.DECAL_MARGIN = 200
T.PARTICLE_MARGIN = 700   -- px round the view (smoke and explosion sprites reach ~ 200 + 300 x their scale)
T.LOS3_MARGIN = 120   -- px: the largest tree trunk (65), rock (35), sight blocker (75), placeable (50)
local LINE_LISTS = { "forest", "rocks", "losBlockers", "placeables" }

--- The cover areas (groundType) whose box or circle reaches the box of the line.
local function coverNearLine(x1, y1, x2, y2)
  local list = player.groundType
  if type(list) ~= "table" then return nil end
  local bx1, by1, bx2, by2 = math.min(x1, x2), math.min(y1, y2), math.max(x1, x2), math.max(y1, y2)
  local view, n = {}, 0
  for i = 1, #list do
    local e = list[i]
    if e and e.x and e.y then
      local r = e.radius or 0
      local ex1, ey1, ex2, ey2
      if r ~= 0 then ex1, ey1, ex2, ey2 = e.x - r, e.y - r, e.x + r, e.y + r
      else ex1, ey1, ex2, ey2 = e.x, e.y, e.x + (e.width or 0), e.y + (e.length or 0) end
      if ex2 >= bx1 and ex1 <= bx2 and ey2 >= by1 and ey1 <= by2 then n = n + 1; view[n] = e end
    end
  end
  return view
end

--- Runs fn(...) with the object lists cut down to those near the line (x1,y1)-(x2,y2) (los3).
function T.withLineLists(x1, y1, x2, y2, fn, ...)
  local saved = {}
  for _, name in ipairs(LINE_LISTS) do
    local view = T.corridorView(name, x1, y1, x2, y2, T.LOS3_MARGIN)
    if view then saved[name] = player[name]; player[name] = view end
  end
  local cover = coverNearLine(x1, y1, x2, y2)
  if cover then saved.groundType = player.groundType; player.groundType = cover end
  T.listsSwapped = true
  local res = { pcall(fn, ...) }
  for name, list in pairs(saved) do player[name] = list end
  T.listsSwapped = false
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2)
end

T.installs[#T.installs + 1] = function()
  -- TrueSight: the active area only; never re-synced while the lists are swapped.
  if type(los_physics) == "table" and type(los_physics.ensureSynced) == "function" then
    local ensure = los_physics.ensureSynced
    los_physics.ensureSynced = function(...)
      if T.culling or T.listsSwapped then return end
      if not T.live() then return ensure(...) end
      local views = T.timed("TrueSight views", T.trueSightViews)
      local saved = {}
      for name, view in pairs(views) do saved[name] = player[name]; player[name] = view end
      local ok, err = T.timed("TrueSight sync", pcall, ensure, ...)
      for name, list in pairs(saved) do player[name] = list end
      if not ok then error(err, 0) end
    end
    log("TrueSight: active area on Theatre maps")

    -- A sight line not inside the area (a strike on a site far from your men, a mine there) has no TrueSight
    -- obstacles: it gets the game's own check (vanilla_los / vanilla_los2, which TrueSight keeps) on the objects near
    -- the line, as los3. That check knows trees, rocks, smoke, placeables and vehicles, not buildings (the game's).
    local function inArea(a, x, y) return x >= a[1] and x <= a[3] and y >= a[2] and y <= a[4] end
    local function outside(x1, y1, x2, y2)
      if not T.live() or T.culling or T.listsSwapped then return false end
      local a = trueSightArea()
      return not (a and inArea(a, x1, y1) and inArea(a, x2, y2))
    end
    if type(los_physics.checkLOS) == "function" then
      local check = los_physics.checkLOS
      los_physics.checkLOS = function(x1, x2, y1, y2, ...)
        if type(vanilla_los) == "function" and type(x1) == "number" and type(x2) == "number" and type(y1) == "number"
            and type(y2) == "number" and outside(x1, y1, x2, y2) then
          return T.timed("los (local)", T.withLineLists, x1, y1, x2, y2, vanilla_los, x1, x2, y1, y2)
        end
        return check(x1, x2, y1, y2, ...)
      end
    end
    if type(los_physics.checkLOS2) == "function" then
      local check2 = los_physics.checkLOS2
      los_physics.checkLOS2 = function(shooter, target, ...)
        if type(vanilla_los2) == "function" and type(shooter) == "table" and type(target) == "table"
            and type(shooter.x) == "number" and type(shooter.y) == "number" and type(target.x) == "number"
            and type(target.y) == "number" and outside(shooter.x, shooter.y, target.x, target.y) then
          return T.timed("los (local)", T.withLineLists, shooter.x, shooter.y, target.x, target.y, vanilla_los2, shooter,
            target)
        end
        return check2(shooter, target, ...)
      end
    end
  end

  -- Squad Tactics: the slot planner sees the objects within 1500 px of the click.
  if type(smart_move) == "table" and type(smart_move.generateCandidateSlots) == "function" then
    local gen = smart_move.generateCandidateSlots
    smart_move.generateCandidateSlots = function(clickX, clickY, ...)
      if not (T.live() and clickX and clickY) then return gen(clickX, clickY, ...) end
      return T.timed("Squad Tactics planner", T.withLocalLists, clickX - 1500, clickY - 1500, clickX + 1500,
        clickY + 1500, gen, clickX, clickY, ...)
    end
    log("Squad Tactics: slot planner on local lists")
  end

  -- The game's los3 (soldier <-> vehicle and vehicle <-> vehicle sight): every 10 px along the line it walks every
  -- tree, rock, sight blocker and placeable, and twice the cover list: ~650 000 trees on a 64k map. It gets only
  -- the objects near the line (trees, rocks, blockers, placeables within LOS3_MARGIN of it; the cover areas whose
  -- box or circle reaches its box).
  T.wrap("los3", function(orig, shooter, target, ...)
    if not (T.live() and not T.listsSwapped and type(shooter) == "table" and type(target) == "table"
        and shooter.x and shooter.y and target.x and target.y) then
      return orig(shooter, target, ...)
    end
    return T.timed("los3 (local)", T.withLineLists, shooter.x, shooter.y, target.x, target.y, orig, shooter, target, ...)
  end)

  -- The game's per-soldier searches that walk every tree, rock or cover area (~650 000 trees on a 64k map) run on
  -- the objects within their own reach of the soldier (T.LOCAL_FNS: px). Only functions that return no list index.
  for name, reach in pairs(T.LOCAL_FNS) do
    T.wrap(name, function(orig, dude, ...)
      if not (T.live() and not T.listsSwapped and type(dude) == "table" and type(dude.x) == "number"
          and type(dude.y) == "number") then
        return orig(dude, ...)
      end
      return T.withLocalLists(dude.x - reach, dude.y - reach, dude.x + reach, dude.y + reach, orig, dude, ...)
    end)
  end

  -- Is there a roof over (x, y): the same, by position (1.0; an air burst asks it for every man under it).
  T.wrap("underRoof", function(orig, x, y, ...)
    if not (T.live() and not T.listsSwapped and type(x) == "number" and type(y) == "number") then return orig(x, y, ...) end
    return T.withLocalLists(x - 700, y - 700, x + 700, y + 700, orig, x, y, ...)
  end)

  -- The game's stepInTree.
  T.wrap("stepInTree", function(orig, dude, ...)
    if T.live() then return T.stepInTreeIndexed(dude) end
    return orig(dude, ...)
  end)

  -- The game's decal and particle loops draw every item on the map. QuarterMaster hands each loop over (QM.Draw): it
  -- is run over the items in view. PerfKit takes the loops itself, but for Classic's strip: its baked layers are
  -- 720 px high and its cull is by x only. So on our maps its draws give way to ours, and it doesn't bake settled
  -- debris (baked, it leaves the game's list, and would vanish below y 720).
  local bufs = {}
  local function inView(layer, list, margin)
    local buf = bufs[layer]
    if not buf then buf = {}; bufs[layer] = buf end
    local x1, y1, x2, y2 = T.view(margin)
    local n = 0
    for i = 1, #list do
      local p = list[i]
      -- (Flares are kept: the game rolls dice for them as they are drawn.)
      if p and ((p.x and p.y and p.x > x1 and p.x < x2 and p.y > y1 and p.y < y2)
          or p.typez == "flarePart" or p.typez == "redFlarePart") then
        n = n + 1
        buf[n] = p
      end
    end
    for i = #buf, n + 1, -1 do buf[i] = nil end
    return buf
  end
  local taken = {}
  if type(PerfKit) == "table" and type(PerfKit.Decals) == "table" and type(PerfKit.Particles) == "table" then
    local decals, particles, setBaking = PerfKit.Decals.draw, PerfKit.Particles.draw, PerfKit.Particles.setBaking
    if type(decals) == "function" and type(particles) == "function" then
      PerfKit.Decals.draw = function(list, draw, ...)
        if not T.live() then return decals(list, draw, ...) end
        return draw(inView("decals", list, T.DECAL_MARGIN))
      end
      PerfKit.Particles.draw = function(list, isTop, cull, draw, ...)
        if not T.live() then return particles(list, isTop, cull, draw, ...) end
        return draw(inView(isTop and "top_particles" or "particles", list, T.PARTICLE_MARGIN))
      end
      taken = { decals = true, particles = true, top_particles = true }
    end
    if type(setBaking) == "function" then
      PerfKit.Particles.setBaking = function(on, ...) return setBaking(on and not T.live(), ...) end
    end
  end
  if type(QM) == "table" and type(QM.Draw) == "table" and type(QM.Draw.take) == "function" then
    for layer, margin in pairs({ decals = T.DECAL_MARGIN, particles = T.PARTICLE_MARGIN, top_particles = T.PARTICLE_MARGIN }) do
      local owner = QM.Draw.taken and QM.Draw.taken(layer)
      if not owner then
        taken[layer] = QM.Draw.take(layer, function(list, draw)
          return draw(T.live() and inView(layer, list, margin) or list)
        end, "theatre")
      elseif not taken[layer] then
        log("the %s are drawn by %s: not culled", layer, tostring(owner))
        taken[layer] = false
      end
    end
  end
  log("drawn in view only: decals %s, particles %s, top particles %s", tostring(taken.decals or false),
    tostring(taken.particles or false), tostring(taken.top_particles or false))

  -- Wayfinder: no re-sync while the lists are swapped (its Shift+F9 overlay syncs while drawing).
  if type(pathfinding) == "table" and type(pathfinding.ensureSynced) == "function" then
    -- Wayfinder also rebuilds when its world signature changes (checked every 0.75 s of mission time), and a fire
    -- growing changes it at each check: at x10 a rebuild, and a copy of the whole grid to its worker, every frame or
    -- so. On Theatre maps such rebuilds wait WF_RESYNC real seconds; a marked change (markDirty: an order outside
    -- the window, a mine, ...) still goes at once.
    local ensureWF = pathfinding.ensureSynced
    T.wf.lastSync = -math.huge
    for _, name in ipairs({ "markDirty", "invalidateHazards" }) do
      local f = pathfinding[name]
      if type(f) == "function" then
        pathfinding[name] = function(...) T.wf.dirty = true; return f(...) end
      end
    end
    pathfinding.ensureSynced = function(force, ...)
      if T.culling or T.listsSwapped then return end
      if not T.live() then return ensureWF(force, ...) end
      local now = love.timer.getTime()
      if not force and not T.wf.dirty and now - T.wf.lastSync < T.WF_RESYNC then return end
      T.wf.lastSync, T.wf.dirty = now, false
      return T.timed("Wayfinder sync", ensureWF, force, ...)
    end
  end

  -- Wayfinder (TEMPORARY): the windowed grid builder.
  if type(pathfinding) == "table" and type(pathfinding.rebuildGrid) == "function" then
    local okReq, WFW = pcall(require, "includes/theatre_wf_window")
    local origRebuild = pathfinding.rebuildGrid
    local windowed, why
    if okReq then windowed, why = WFW.make(origRebuild) else why = tostring(WFW) end
    if windowed then
      pathfinding.rebuildGrid = function(...)
        if not T.live() then return origRebuild(...) end
        local win = T.wfWindow()
        local ids = {}
        for _, name in ipairs({ "forest", "groundType", "buildings", "rocks", "placeables" }) do
          ids[name] = T.idsInBox(name, win.x1 - 700, win.y1 - 700, win.x2 + 700, win.y2 + 700)
        end
        return T.timed("Wayfinder rebuild", windowed, win, ids)
      end
      local request = pathfinding.requestPathAsync
      pathfinding.requestPathAsync = function(unit, sx, sy, gx, gy, ...)
        noteGoal(unit, gx, gy, sx, sy)
        return T.timed("Wayfinder path request", request, unit, sx, sy, gx, gy, ...)
      end
      -- Units outside the window (not the player's) walk straight: T.wfDirect.
      if type(pathfinding.movesDirect) == "function" then
        local direct = pathfinding.movesDirect
        pathfinding.movesDirect = function(unit, ...)
          if T.wfDirect(unit) then return true end
          return direct(unit, ...)
        end
      end
      local compute = pathfinding.computePath
      pathfinding.computePath = function(sx, sy, gx, gy, unit, ...)
        noteGoal(unit, gx, gy, sx, sy)
        return compute(sx, sy, gx, gy, unit, ...)
      end
      log("Wayfinder: windowed grid on Theatre maps (temporary)")
    else
      log("Wayfinder: windowed grid not available (%s); whole-map grid", tostring(why))
    end
  end
end

T.onBegin[#T.onBegin + 1] = function()
  tsCache.key, tsCache.frame, tsCache.area = nil, nil, nil
  for k in pairs(tsCache.lens) do tsCache.lens[k] = nil end
  for k in pairs(tsCache.views) do tsCache.views[k] = nil end
  T.wf.win, T.wf.goals = nil, {}
  if type(pathfinding) == "table" and pathfinding.markDirty then pathfinding.markDirty() end
end
T.onFinish[#T.onFinish + 1] = function()
  tsCache.key, tsCache.frame, tsCache.area = nil, nil, nil
  for k in pairs(tsCache.views) do tsCache.views[k] = nil end
  T.wf.win, T.wf.goals = nil, {}
  if type(pathfinding) == "table" and pathfinding.markDirty then pathfinding.markDirty() end
end

return T
