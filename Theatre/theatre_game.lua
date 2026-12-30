-- Theatre: the game's own modules (1.0) on a large 2D map. They were written for the 720 px strip and its few
-- hundred objects; each fix applies only while Theatre is live. (Their height limits are patched in qm.toml.)
--   infantryHazards   soldiers walk round fire and wire: it copies every wire on the map at each infantry update;
--                     it gets the wire near the soldiers.
--   vehicleTraffic    Germans' vehicles drive round buildings: it walks every building and cover area at each vehicle
--                     update; it gets those near such vehicles, and nothing when there are none.
--   corpseCleanup     dead soldiers are taken off the list once there are 64: to see who is still referred to, it
--                     walks the whole player table (every tree); the scenery is left out.

local T = Theatre
local log = T.log

T.HAZARD_NEAR = 500        -- px round a soldier (he looks 260 px ahead; a wire's x, y is its corner)
T.HAZARD_REFRESH = 0.5     -- s
T.TRAFFIC_NEAR = 2100      -- px round a vehicle (the game looks 1800 px along)
T.TRAFFIC_REFRESH = 1

-- The big lists of scenery: nothing in them refers to a soldier.
local SCENERY = { "forest", "bgPatch", "rocks", "groundType", "road", "deco", "leaves", "losBlockers" }

local function isWire(g) return g.name == "wire" or g.name == "entanglement" end

--- The entries of list `name` in the grid cells within `near` px of any of `units` (each once).
local function nearUnits(name, units, near, keep)
  local idx, list = T.indexFor(name)
  local out, seen = {}, {}
  if not idx then return out end
  local cs = T.CULL_CELL
  for i = 1, #units do
    local u = units[i]
    for cx = math.floor((u.x - near) / cs), math.floor((u.x + near) / cs) do
      for cy = math.floor((u.y - near) / cs), math.floor((u.y + near) / cs) do
        local key = cx * 65536 + cy
        if not seen[key] then
          seen[key] = true
          local cell = idx.cells[key]
          for k = 1, cell and #cell or 0 do
            local e = list[cell[k]]
            if e and (not keep or keep(e)) then out[#out + 1] = e end
          end
        end
      end
    end
  end
  return out
end

local function game(name)
  local ok, m = pcall(require, "includes/" .. name)
  if ok and type(m) == "table" then return m end
  log("the game's %s was not found; its fix is off", name)
  return {}
end

local wire = { at = -math.huge }        -- { list, ref, len, at }
local traffic = { at = -math.huge }

T.installs[#T.installs + 1] = function()
  local hazards = game("infantryHazards")
  if type(hazards.refresh) == "function" then
    local refresh = hazards.refresh
    local proxy = {}
    hazards.refresh = function(p, ...)
      if not T.live() or p ~= player or T.listsSwapped then return refresh(p, ...) end
      local now, ground = love.timer.getTime(), p.groundType
      if wire.ref ~= ground or wire.len ~= #ground or now - wire.at > T.HAZARD_REFRESH then
        local men = {}
        for _, d in ipairs(p.deployedTroops) do
          if (d.health or 0) > 0 and (d.dead or 0) == 0 then men[#men + 1] = d end
        end
        wire.list, wire.ref, wire.len, wire.at = nearUnits("groundType", men, T.HAZARD_NEAR, isWire), ground, #ground, now
      end
      proxy.fire, proxy.groundType = p.fire, wire.list
      return refresh(proxy, ...)
    end
    log("infantry hazards: wire near the soldiers only")
  end

  local vt = game("vehicleTraffic")
  if type(vt.checkBuildings) == "function" and type(vt.auto) == "function" then
    local check = vt.checkBuildings
    vt.checkBuildings = function(...)
      if not T.live() or T.listsSwapped then return check(...) end
      local now, buildings, ground = love.timer.getTime(), player.buildings, player.groundType
      if traffic.ref ~= ground or now - traffic.at > T.TRAFFIC_REFRESH then
        local cars = {}
        for _, v in ipairs(player.deployedVehicles) do if vt.auto(v) then cars[#cars + 1] = v end end
        traffic.buildings = nearUnits("buildings", cars, T.TRAFFIC_NEAR)
        traffic.ground = nearUnits("groundType", cars, T.TRAFFIC_NEAR)
        traffic.ref, traffic.at = ground, now
      end
      player.buildings, player.groundType = traffic.buildings, traffic.ground
      local ok, err = pcall(check, ...)
      player.buildings, player.groundType = buildings, ground
      if not ok then error(err, 0) end
    end
    log("vehicle traffic: buildings near its vehicles only")
  end

  local cleanup = game("corpseCleanup")
  if type(cleanup.collect) == "function" then
    local collect = cleanup.collect
    cleanup.collect = function(profile, ...)
      if not T.live() or profile ~= player then return collect(profile, ...) end
      local saved = {}
      for _, name in ipairs(SCENERY) do
        if type(profile[name]) == "table" then saved[name] = profile[name]; profile[name] = {} end
      end
      local ok, n = T.timed("corpse cleanup", pcall, collect, profile, ...)
      for name, list in pairs(saved) do profile[name] = list end
      if not ok then error(n, 0) end
      if (n or 0) > 0 then log("the game cleared %d dead soldiers off its list (%d left)", n, #profile.deployedTroops) end
      return n
    end
    log("corpse cleanup: without the scenery")
  end
end

local function forget()
  wire.list, wire.ref, wire.at = nil, nil, -math.huge
  traffic.buildings, traffic.ground, traffic.ref, traffic.at = nil, nil, nil, -math.huge
end
T.onBegin[#T.onBegin + 1] = forget
T.onFinish[#T.onFinish + 1] = forget

return T
