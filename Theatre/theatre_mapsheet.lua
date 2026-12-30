-- Theatre: the M-key map sheet. The mode paints its world once into a canvas and hands it over with
-- Theatre.setMapSheet{ canvas, size, names, title }; Theatre shows it over the game with the sector grid,
-- place names, live markers (your soldiers blue, enemies red) and the camera's view. Wheel zooms the
-- sheet, right-drag pans it, a click moves the camera there (the sheet stays open).

local T = Theatre
local clamp = T.clamp

local SHEET = { x = 300, y = 18, w = 680, h = 694 }       -- the panel, screen px
local AREA = { x = 336, y = 66, w = 620, h = 620 }        -- the map inside it
T.map = { open = false, zoom = 1, cx = 0, cy = 0 }

--- canvas: a square image of the whole map; size: the map's side in px; names: { name, tier, x, y }
--- (tiers "metropolis", "city", "town" are always shown, the rest when zoomed in); title: header text;
--- markers (optional): fn() -> list of { x, y, r, g, b, hollow = bool, shape = "square"|"circle"|"diamond", size = px }
--- drawn after the live markers; legend (optional): fn() -> list of { text, r, g, b, hollow, shape } added to the footer.
function T.setMapSheet(sheet)
  T.sheet = sheet
  T.map.open, T.map.zoom, T.map.cx, T.map.cy, T.map.drag = false, 1, sheet.size / 2, sheet.size / 2, nil
end

local function mapK() return AREA.w * T.map.zoom / T.sheet.size end            -- screen px per map px

local function drawMarker(g, shape, x, y, size, hollow)
  local mode, h = hollow and "line" or "fill", size / 2
  if shape == "circle" then
    g.circle(mode, x, y, h)
  elseif shape == "diamond" then
    g.polygon(mode, x, y - h, x + h, y, x, y + h, x - h, y)
  else
    g.rectangle(mode, x - h, y - h, size, size)
  end
end
local function mapView()
  local k = mapK()
  return T.map.cx - AREA.w / 2 / k, T.map.cy - AREA.h / 2 / k
end
local function clampMapView()
  local half = T.sheet.size / 2 / T.map.zoom
  T.map.cx = clamp(T.map.cx, half, T.sheet.size - half)
  T.map.cy = clamp(T.map.cy, half, T.sheet.size - half)
end
local function screenToMap(sx, sy)
  local k = mapK()
  local vx, vy = mapView()
  return vx + (sx - AREA.x) / k, vy + (sy - AREA.y) / k
end
local function inArea(sx, sy) return sx >= AREA.x and sx < AREA.x + AREA.w and sy >= AREA.y and sy < AREA.y + AREA.h end
local function inSheet(sx, sy) return sx >= SHEET.x and sx < SHEET.x + SHEET.w and sy >= SHEET.y and sy < SHEET.y + SHEET.h end
local function isOpen() return T.map.open and T.sheet and T.live() end

function T.toggleMap()
  if not (T.live() and T.sheet) then return end
  T.map.open = not T.map.open
  T.map.drag = nil
end

--- A mouse button pressed: true when the sheet takes the click.
function T.mapMousePressed(x, y, button)
  if not isOpen() or not inSheet(x, y) then return false end
  if button == 2 then
    T.map.drag = { x, y, T.map.cx, T.map.cy }
  elseif button == 1 and inArea(x, y) then
    T.lookAt(screenToMap(x, y))
  end
  T.map.swallowRelease = true
  return true
end

function T.mapMouseReleased(_, _, button)
  if button == 2 then T.map.drag = nil end
  if T.map.swallowRelease then
    T.map.swallowRelease = false
    return true
  end
  return false
end

--- The wheel over the open sheet zooms the sheet (true when the sheet is open).
function T.mapWheel(dy)
  if not isOpen() then return false end
  local mx, my = T.rawMousePosition()
  if not inArea(mx, my) then return true end
  local wx, wy = screenToMap(mx, my)
  T.map.zoom = clamp(T.map.zoom * (dy > 0 and 1.25 ^ dy or 1 / (1.25 ^ -dy)), 1, 16)
  local k = mapK()
  T.map.cx = wx - (mx - AREA.x - AREA.w / 2) / k
  T.map.cy = wy - (my - AREA.y - AREA.h / 2) / k
  clampMapView()
  return true
end

T.preUpdates[#T.preUpdates + 1] = function()
  local d = T.map.drag
  if d and isOpen() then
    if not love.mouse.isDown(2) then T.map.drag = nil; return end
    local mx, my = T.rawMousePosition()
    local k = mapK()
    T.map.cx, T.map.cy = d[3] - (mx - d[1]) / k, d[4] - (my - d[2]) / k
    clampMapView()
  end
end

--- Draws the open sheet on top of everything (screen space).
function T.drawMapSheet()
  if not isOpen() then return end
  local g = love.graphics
  g.push("all")
  g.origin()
  local font = g.getFont()
  g.setColor(0, 0, 0, 0.35)
  g.rectangle("fill", SHEET.x + 6, SHEET.y + 6, SHEET.w, SHEET.h)
  g.setColor(0.86, 0.82, 0.70, 1)
  g.rectangle("fill", SHEET.x, SHEET.y, SHEET.w, SHEET.h)
  g.setColor(0.25, 0.22, 0.16, 1)
  g.setLineWidth(2)
  g.rectangle("line", SHEET.x + 4, SHEET.y + 4, SHEET.w - 8, SHEET.h - 8)
  local R, k = T.sheet.size, mapK()
  local vx, vy = mapView()
  local mx, my = T.rawMousePosition()
  local hover = ""
  if inArea(mx, my) then
    local wx, wy = screenToMap(mx, my)
    hover = "  |  " .. T.sectorName(math.floor(wx / T.SECTOR), math.floor(wy / T.SECTOR))
  end
  g.setColor(0.15, 0.13, 0.10, 1)
  g.print(string.format("%s1:%d  |  %d x %d%s", T.sheet.title and (T.sheet.title .. "  |  ") or "", math.floor(1 / k + 0.5),
    R, R, hover), SHEET.x + 14, SHEET.y + 12)
  g.printf("M: CLOSE", SHEET.x, SHEET.y + 12, SHEET.w - 14, "right")
  -- the map
  g.setScissor(AREA.x, AREA.y, AREA.w, AREA.h)
  g.setColor(1, 1, 1, 1)
  local cv = T.sheet.canvas
  local cs = k * R / cv:getWidth()
  g.draw(cv, AREA.x - vx * k, AREA.y - vy * k, 0, cs, cs)
  -- sector grid
  local sec = T.SECTOR
  g.setColor(0.12, 0.18, 0.10, 0.55)
  g.setLineWidth(1)
  local c0, c1 = math.floor(vx / sec), math.floor((vx + AREA.w / k) / sec) + 1
  local r0, r1 = math.floor(vy / sec), math.floor((vy + AREA.h / k) / sec) + 1
  for c = c0, c1 do local x = AREA.x + (c * sec - vx) * k; g.line(x, AREA.y, x, AREA.y + AREA.h) end
  for r = r0, r1 do local y = AREA.y + (r * sec - vy) * k; g.line(AREA.x, y, AREA.x + AREA.w, y) end
  -- names
  for _, nm in ipairs(T.sheet.names or {}) do
    local big = nm.tier == "metropolis" or nm.tier == "city" or nm.tier == "town"
    if big or T.map.zoom >= 2.5 then
      local x, y = AREA.x + (nm.x - vx) * k, AREA.y + (nm.y - vy) * k
      local text = big and nm.name:upper() or nm.name
      local w = font:getWidth(text)
      g.setColor(0, 0, 0, 0.6)
      g.rectangle("fill", x - w / 2 - 3, y - 20, w + 6, 15)
      g.setColor(1, 1, 1, 1)
      g.print(text, x - w / 2, y - 19)
    end
  end
  -- live markers
  for _, d in ipairs(player.deployedTroops or {}) do
    if (d.health or 0) > 0 and d.x and d.y then
      local x, y = AREA.x + (d.x - vx) * k, AREA.y + (d.y - vy) * k
      if d.faction == "allied" then g.setColor(0.2, 0.45, 1, 1) else g.setColor(0.9, 0.2, 0.15, 1) end
      g.rectangle("fill", x - 2, y - 2, 4, 4)
    end
  end
  -- the mode's own markers
  if T.sheet.markers then
    local ok, list = pcall(T.sheet.markers)
    if ok and type(list) == "table" then
      for _, m in ipairs(list) do
        local x, y = AREA.x + (m.x - vx) * k, AREA.y + (m.y - vy) * k
        g.setColor(m.r or 1, m.g or 1, m.b or 1, 1)
        drawMarker(g, m.shape, x, y, m.size or 6, m.hollow)
      end
    end
  end
  -- the camera's view
  local x1, y1, x2, y2 = T.view()
  g.setColor(1, 0.9, 0.3, 0.9)
  g.setLineWidth(1.5)
  g.rectangle("line", AREA.x + (x1 - vx) * k, AREA.y + (y1 - vy) * k, (x2 - x1) * k, (y2 - y1) * k)
  g.setScissor()
  -- edge labels: numbers on top, letters on the left (every n-th when crowded)
  g.setColor(0.15, 0.13, 0.10, 1)
  local every = math.max(1, math.ceil(22 / (sec * k)))
  for col = math.max(0, c0), c1 - 1 do
    if col % every == 0 then
      local x = AREA.x + ((col + 0.5) * sec - vx) * k
      if x > AREA.x and x < AREA.x + AREA.w then g.printf(tostring(col + 1), x - 20, AREA.y - 18, 40, "center") end
    end
  end
  for row = math.max(0, r0), r1 - 1 do
    if row % every == 0 then
      local y = AREA.y + ((row + 0.5) * sec - vy) * k
      if y > AREA.y and y < AREA.y + AREA.h then
        local label = T.sectorName(0, row):gsub("%d+$", "")
        g.printf(label, SHEET.x + 6, y - 7, AREA.x - SHEET.x - 10, "right")
      end
    end
  end
  g.setColor(0.2, 0.45, 1, 1); g.rectangle("fill", SHEET.x + 16, SHEET.y + SHEET.h - 22, 8, 8)
  g.setColor(0.9, 0.2, 0.15, 1); g.rectangle("fill", SHEET.x + 96, SHEET.y + SHEET.h - 22, 8, 8)
  g.setColor(0.15, 0.13, 0.10, 1)
  g.print("SQUAD", SHEET.x + 28, SHEET.y + SHEET.h - 25)
  g.print("ENEMY", SHEET.x + 108, SHEET.y + SHEET.h - 25)
  if T.sheet.legend then
    local ok, list = pcall(T.sheet.legend)
    if ok and type(list) == "table" then
      local lx = SHEET.x + 176
      for _, e in ipairs(list) do
        g.setColor(e.r or 1, e.g or 1, e.b or 1, 1)
        drawMarker(g, e.shape, lx + 4, SHEET.y + SHEET.h - 18, 8, e.hollow)
        g.setColor(0.15, 0.13, 0.10, 1)
        g.print(e.text, lx + 12, SHEET.y + SHEET.h - 25)
        lx = lx + 22 + g.getFont():getWidth(e.text)
      end
    end
  end
  g.printf("WHEEL ZOOM  R-DRAG PAN  CLICK GO", SHEET.x, SHEET.y + SHEET.h - 25, SHEET.w - 14, "right")
  g.pop()
end

T.onBegin[#T.onBegin + 1] = function() T.sheet = nil; T.map.open = false end
T.onFinish[#T.onFinish + 1] = function() T.sheet = nil; T.map.open = false; T.map.drag = nil end

return T
