-- Theatre: a grid index of the game's object lists, draw culling, and local views.
--
-- The game draws every object in its lists every frame, and some of its code (and the Gamiseus mods')
-- walks every tree, rock and building, which on a 64k map (~650 000 trees) freezes it. One grid index
-- per list (512 px cells of list indices, rebuilt when the list changes length or identity) serves:
--   draw culling   while drawState0 runs, each list is swapped for the entries near the view;
--   local views    code that looks near one place gets only the objects there (theatre_compat).

local T = Theatre
local log = T.log

T.CULL_LISTS = { "forest", "bgPatch", "rocks", "buildings", "placeables", "leaves", "lootables" }
T.CULL_CELL = 512
T.CULL_MARGIN = 600        -- px around the view (the largest sprites are ~900 px)
T.TACTICAL_MIN_ZOOM = 0.5  -- the tactical view's cover areas are drawn only at this zoom or closer

local cullIndex, cullSaved, cullViews = {}, {}, {}
-- Lists the game doesn't change while drawing: their view is kept while the camera stays in the same cells.
local CULL_STATIC = { forest = true, bgPatch = true, rocks = true, buildings = true, placeables = true }

local function buildIndex(name, list)
  local t0 = love.timer.getTime()
  local cs, cells = T.CULL_CELL, {}
  for i = 1, #list do
    local e = list[i]
    if type(e) == "table" and type(e.x) == "number" and type(e.y) == "number" then
      local key = math.floor(e.x / cs) * 65536 + math.floor(e.y / cs)
      local c = cells[key]
      if not c then c = {}; cells[key] = c end
      c[#c + 1] = i
    end
  end
  cullIndex[name] = { ref = list, len = #list, cells = cells }
  if #list > 20000 then
    log("grid index for %s built (%d entries) in %.0f ms", name, #list, (love.timer.getTime() - t0) * 1000)
  end
end

--- The real list, also while the draw culling has swapped it.
function T.realList(name) return cullSaved[name] or player[name] end

--- The grid index of list `name` (built or rebuilt if needed), and the list.
function T.indexFor(name)
  local list = T.realList(name)
  if type(list) ~= "table" then return nil, nil end
  local idx = cullIndex[name]
  if not idx or idx.ref ~= list or idx.len ~= #list then buildIndex(name, list); idx = cullIndex[name] end
  return idx, list
end

--- The real indices of list `name` in the cells overlapping the box, ascending (the list's order).
function T.idsInBox(name, x1, y1, x2, y2)
  local idx = T.indexFor(name)
  if not idx then return {} end
  local cs, ids = T.CULL_CELL, {}
  for cx = math.floor(x1 / cs), math.floor(x2 / cs) do
    for cy = math.floor(y1 / cs), math.floor(y2 / cs) do
      local cell = idx.cells[cx * 65536 + cy]
      if cell then for k = 1, #cell do ids[#ids + 1] = cell[k] end end
    end
  end
  table.sort(ids)
  return ids
end

--- The entries of list `name` in the cells overlapping the box, in the list's order (a new table).
function T.localView(name, x1, y1, x2, y2)
  local idx, list = T.indexFor(name)
  if not idx then return nil end
  local ids = T.idsInBox(name, x1, y1, x2, y2)
  local view = {}
  for k = 1, #ids do view[k] = list[ids[k]] end
  return view
end

--- The entries of list `name` within `margin` px of the segment (x1,y1)-(x2,y2), by their x, y: only the cells
--- along the segment are read (a new table; order not kept).
function T.corridorView(name, x1, y1, x2, y2, margin)
  local idx, list = T.indexFor(name)
  if not idx then return nil end
  local cs = T.CULL_CELL
  local dx, dy = x2 - x1, y2 - y1
  local len2 = dx * dx + dy * dy
  local function dist2(px, py)
    local t = len2 > 0 and ((px - x1) * dx + (py - y1) * dy) / len2 or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local ex, ey = x1 + t * dx - px, y1 + t * dy - py
    return ex * ex + ey * ey
  end
  local cellReach = margin + cs * 0.7072
  local cr2, m2 = cellReach * cellReach, margin * margin
  local view, n = {}, 0
  for cx = math.floor((math.min(x1, x2) - margin) / cs), math.floor((math.max(x1, x2) + margin) / cs) do
    for cy = math.floor((math.min(y1, y2) - margin) / cs), math.floor((math.max(y1, y2) + margin) / cs) do
      local cell = idx.cells[cx * 65536 + cy]
      if cell and dist2((cx + 0.5) * cs, (cy + 0.5) * cs) <= cr2 then
        for k = 1, #cell do
          local e = list[cell[k]]
          if e and dist2(e.x, e.y) <= m2 then n = n + 1; view[n] = e end
        end
      end
    end
  end
  return view
end

-- ---------------------------------------------------------------------------------------------
-- Draw culling
-- ---------------------------------------------------------------------------------------------

function T.cullBegin()
  if not T.live() then return end
  local cs = T.CULL_CELL
  local x1, y1, x2, y2 = T.view(T.CULL_MARGIN)
  local cx1, cx2, cy1, cy2 = math.floor(x1 / cs), math.floor(x2 / cs), math.floor(y1 / cs), math.floor(y2 / cs)
  local names = T.CULL_LISTS
  -- Classic's tactical view (F9) draws every cover area (and a label each): only those near the view then, and none
  -- zoomed out past TACTICAL_MIN_ZOOM (a wide view holds thousands).
  if showTerrain == 1 then
    if (T.cam.z or 1) < T.TACTICAL_MIN_ZOOM then
      cullSaved.groundType = player.groundType
      player.groundType = {}
    else
      names = { unpack(T.CULL_LISTS) }
      names[#names + 1] = "groundType"
    end
  end
  for _, name in ipairs(names) do
    local list = player[name]
    if type(list) == "table" then
      local idx = T.indexFor(name)
      -- Reused tables, no garbage; a new view of the static lists only when the camera reaches other cells.
      local v = cullViews[name]
      if not v then v = { ids = {}, vis = {} }; cullViews[name] = v end
      local key = (cx1 + 16) + (cy1 + 16) * 1024 + (cx2 + 16) * 1048576 + (cy2 + 16) * 1073741824
      if not CULL_STATIC[name] or v.key ~= key or v.ref ~= list or v.len ~= #list then
        local ids, vis, n = v.ids, v.vis, 0
        for cx = cx1, cx2 do
          for cy = cy1, cy2 do
            local cell = idx.cells[cx * 65536 + cy]
            if cell then for k = 1, #cell do n = n + 1; ids[n] = cell[k] end end
          end
        end
        for k = #ids, n + 1, -1 do ids[k] = nil end
        table.sort(ids)   -- keep the game's drawing order
        for k = 1, n do vis[k] = list[ids[k]] end
        for k = #vis, n + 1, -1 do vis[k] = nil end
        v.key, v.ref, v.len = key, list, #list
      end
      cullSaved[name] = list
      player[name] = v.vis
    end
  end
  T.culling = true
end

function T.cullEnd()
  for name, list in pairs(cullSaved) do
    player[name] = list
    cullSaved[name] = nil
  end
  T.culling = false
end

-- ---------------------------------------------------------------------------------------------
-- Local views
-- ---------------------------------------------------------------------------------------------

T.LOCAL_LISTS = { "forest", "rocks", "buildings", "groundType", "placeables", "losBlockers" }

--- Runs fn(...) with the object lists cut down to the box (TrueSight and Wayfinder don't re-sync meanwhile).
function T.withLocalLists(x1, y1, x2, y2, fn, ...)
  if T.listsSwapped then return fn(...) end
  local saved = {}
  for _, name in ipairs(T.LOCAL_LISTS) do
    local view = T.localView(name, x1, y1, x2, y2)
    if view then saved[name] = player[name]; player[name] = view end
  end
  T.listsSwapped = true
  local res = { pcall(fn, ...) }
  for name, list in pairs(saved) do player[name] = list end
  T.listsSwapped = false
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2)
end

T.onBegin[#T.onBegin + 1] = function()
  for k in pairs(cullIndex) do cullIndex[k] = nil end
  for k in pairs(cullViews) do cullViews[k] = nil end
end
T.onFinish[#T.onFinish + 1] = function()
  T.cullEnd()
  for k in pairs(cullIndex) do cullIndex[k] = nil end
  for k in pairs(cullViews) do cullViews[k] = nil end
end

return T
