-- Geometry of one location as square cells. Movement, sight, light and projectiles all ask this module,
-- so they cannot disagree. Pure Lua: no host objects, drawing or randomness.
-- solid stops everything. deep water stops walking only. slow ground is walkable at half speed.
local G = {cell=32, body=12}
local cell,floor,min,max,abs,sqrt = G.cell,math.floor,math.min,math.max,math.abs,math.sqrt

local nothing = {}

--- Middle of a river at height y, from points stored every river.step pixels.
function G.riverX(river,y)
  local t = max(0,min(y/river.step,#river.x-1.000001))
  local i = floor(t)
  return river.x[i+1]+(river.x[i+2]-river.x[i+1])*(t-i)
end

--- doors: treat closed doors as open, for people who would simply open them. A locked one stops everybody.
function G.build(place,doors,firm)
  local n = place.size/cell
  local grid = {n=n,size=place.size,solid={},deep={},slow={},owner={},torches={}}
  if place.cells then
    for row=1,n do
      local text = place.cells[row]
      for col=1,n do if text:byte(col) == 35 then grid.solid[(row-1)*n+col] = true end end
    end
  end
  for id,f in pairs(place.features) do
    if f.kind == "torch" and not f.out then grid.torches[#grid.torches+1] = {x=f.x,y=f.y,radius=f.radius} end
    if f.kind == "trap" then   -- those who know a trap step over it with care
      for row=floor((f.y-f.h/2)/cell),floor((f.y+f.h/2-1)/cell) do
        for col=floor((f.x-f.w/2)/cell),floor((f.x+f.w/2-1)/cell) do
          if f.armed and f.seen and not doors then grid.slow[row*n+col+1] = true end
        end
      end
    elseif f.w and not f.open and not f.cleared and not (doors and f.kind == "door" and not f.locked and not (firm and f.wedged)) then
      for row=floor((f.y-f.h/2)/cell),floor((f.y+f.h/2-1)/cell) do
        for col=floor((f.x-f.w/2)/cell),floor((f.x+f.w/2-1)/cell) do
          grid.solid[row*n+col+1],grid.owner[row*n+col+1] = true,id
        end
      end
    end
  end
  if place.wild then   -- a trunk fills one cell, a rock several
    grid.wild = {}
    for _,t in ipairs(place.wild.trees) do
      local c = floor(t[2]/cell)*n+floor(t[1]/cell)+1
      grid.solid[c],grid.wild[c] = true,true
    end
    for _,r in ipairs(place.wild.rocks) do
      for row=floor((r[2]-r[4]/2)/cell),floor((r[2]+r[4]/2-1)/cell) do
        for col=floor((r[1]-r[3]/2)/cell),floor((r[1]+r[3]/2-1)/cell) do grid.solid[row*n+col+1] = true end
      end
    end
  end
  local river = place.river
  if river then
    for row=0,n-1 do
      local y = (row+0.5)*cell
      local x,kind = G.riverX(river,y),grid.deep
      for _,c in ipairs(river.crossings) do
        if abs(y-c.y) < c.half then kind = c.kind == "ford" and grid.slow or nil end
      end
      if kind then
        for col=floor((x-river.half)/cell),floor((x+river.half)/cell) do
          if abs((col+0.5)*cell-x) < river.half then kind[row*n+col+1] = true end
        end
      end
    end
  end
  return grid
end

--- Cell number at a point, or nil outside the map.
function G.at(grid,x,y)
  if x < 0 or y < 0 or x >= grid.size or y >= grid.size then return nil end
  return floor(y/cell)*grid.n+floor(x/cell)+1
end
local at = G.at
function G.centre(grid,c)
  return ((c-1)%grid.n+0.5)*cell,(floor((c-1)/grid.n)+0.5)*cell
end
local centre = G.centre

local function closed(grid,c) return not c or grid.solid[c] or grid.deep[c] or false end

--- Whether a body stands clear of walls and deep water.
function G.fits(grid,x,y,r)
  r = r or G.body
  return not (closed(grid,at(grid,x-r,y-r)) or closed(grid,at(grid,x+r,y-r))
    or closed(grid,at(grid,x-r,y+r)) or closed(grid,at(grid,x+r,y+r)))
end
local fits = G.fits

--- The closest place a body fits: the point itself, or the middle of a near cell.
function G.settle(grid,x,y,allowed)
  if fits(grid,x,y) and (not allowed or allowed[at(grid,x,y)]) then return x,y end
  local col,row = floor(x/cell),floor(y/cell)
  for ring=0,grid.n do
    local best,bx,by
    for r=row-ring,row+ring do
      for c=col-ring,col+ring,(abs(r-row) == ring) and 1 or max(1,2*ring) do
        local px,py = (c+0.5)*cell,(r+0.5)*cell
        local id = at(grid,px,py)
        if not closed(grid,id) and (not allowed or allowed[id]) then
          local d = (px-x)^2+(py-y)^2
          if not best or d < best then best,bx,by = d,px,py end
        end
      end
    end
    if best then return bx,by end
  end
end

--- Follow a straight line. Returns nil when it is clear, else the solid cell and the point of contact.
--- A line may not slip between two solid cells that touch at a corner. walking also stops at deep water.
function G.trace(grid,x1,y1,x2,y2,walking)
  local n,solid,deep = grid.n,grid.solid,walking and grid.deep or nothing
  local col,row = floor(x1/cell),floor(y1/cell)
  local lastCol,lastRow = floor(x2/cell),floor(y2/cell)
  local dx,dy = x2-x1,y2-y1
  if dx ~= dx or dy ~= dy then return -1,x1,y1 end   -- not a number: the loop below would never end
  local sx,sy = dx > 0 and 1 or -1,dy > 0 and 1 or -1
  local tx = dx ~= 0 and ((col+(dx > 0 and 1 or 0))*cell-x1)/dx or math.huge
  local ty = dy ~= 0 and ((row+(dy > 0 and 1 or 0))*cell-y1)/dy or math.huge
  local stepX,stepY = dx ~= 0 and cell/abs(dx) or math.huge,dy ~= 0 and cell/abs(dy) or math.huge
  local function hit(c,r,t)
    if c < 0 or r < 0 or c >= n or r >= n then return -1,x1+dx*t,y1+dy*t end
    local id = r*n+c+1
    if solid[id] or deep[id] then return id,x1+dx*t,y1+dy*t end
  end
  local id,hx,hy = hit(col,row,0)
  if id then return id,hx,hy end
  while col ~= lastCol or row ~= lastRow do
    -- At an exact corner only one axis may still need to cross a cell boundary.
    -- Stop each axis independently and include the endpoint despite rounding.
    if col == lastCol then tx = math.huge end
    if row == lastRow then ty = math.huge end
    local t = min(tx,ty,1)
    if abs(tx-ty) < 1e-9 then
      local a,ax,ay = hit(col+sx,row,t)
      if a and hit(col,row+sy,t) then return a,ax,ay end
      col,row,tx,ty = col+sx,row+sy,tx+stepX,ty+stepY
    elseif tx < ty then col,tx = col+sx,tx+stepX
    else row,ty = row+sy,ty+stepY end
    id,hx,hy = hit(col,row,t)
    if id then return id,hx,hy end
  end
end
local trace = G.trace

local function shine(grid,light,lit)
  local r = light.radius
  for row=max(0,floor((light.y-r)/cell)),min(grid.n-1,floor((light.y+r)/cell)) do
    for col=max(0,floor((light.x-r)/cell)),min(grid.n-1,floor((light.x+r)/cell)) do
      local id = row*grid.n+col+1
      if not grid.solid[id] then
        local x,y = (col+0.5)*cell,(row+0.5)*cell
        local level = 1-((x-light.x)^2+(y-light.y)^2)/r^2
        if level > 0.05 and level > (lit[id] or 0) and not trace(grid,light.x,light.y,x,y) then lit[id] = level end
      end
    end
  end
end

--- Brightness of the cells around one light, nil where none of it falls.
function G.shine(grid,x,y,radius) local lit = {} shine(grid,{x=x,y=y,radius=radius},lit) return lit end

--- Brightness of every cell visible from a point. A cell needs light and a clear line. Walls show when
--- the open cell beside them does. Torch light is kept until the geometry changes.
function G.view(grid,x,y,radius)
  if not grid.lit then
    grid.lit = {}
    for _,torch in ipairs(grid.torches) do shine(grid,torch,grid.lit) end
  end
  local lit,seen,walls = {},{},{}
  for id,level in pairs(grid.lit) do lit[id] = level end
  shine(grid,{x=x,y=y,radius=radius},lit)
  local n = grid.n
  for id,level in pairs(lit) do
    local cx,cy = centre(grid,id)
    if not trace(grid,x,y,cx,cy) then
      seen[id] = level
      local col = (id-1)%n
      for r=-n,n,n do
        for c=col > 0 and -1 or 0,col < n-1 and 1 or 0 do
          local near = id+r+c
          if grid.solid[near] and level > (walls[near] or 0) then walls[near] = level end
        end
      end
    end
  end
  for id,level in pairs(walls) do seen[id] = level end
  return seen
end

local clearance = G.body+1
--- Whether a body gets from one point straight to another, whatever the ground is like.
-- Tracing the four corners of the body is exact: a cell is too large to fit between those lines.
function G.open(grid,x1,y1,x2,y2)
  if not fits(grid,x1,y1,clearance) then return false end
  for dx=-clearance,clearance,2*clearance do
    for dy=-clearance,clearance,2*clearance do
      if trace(grid,x1+dx,y1+dy,x2+dx,y2+dy,true) then return false end
    end
  end
  return true
end
-- A straight walk that keeps its clearance, stays on known cells and does not enter or leave slow ground.
function G.walkable(grid,known,x1,y1,x2,y2,allowTransition)
  if not G.open(grid,x1,y1,x2,y2) then return false end
  local steps = max(1,math.ceil(sqrt((x2-x1)^2+(y2-y1)^2)/16))
  local slow = grid.slow[at(grid,x1,y1)] or false
  for i=0,steps do
    local x,y = x1+(x2-x1)*i/steps,y1+(y2-y1)*i/steps
    local id = at(grid,x,y)
    if (known and not known[id]) or (not allowTransition and (grid.slow[id] or false) ~= slow) then return false end
  end
  return true
end
local walkable = G.walkable

local function push(heap,cost,id)
  local i = #heap+1
  while i > 1 do
    local up = floor(i/2)
    if heap[up][1] <= cost then break end
    heap[i],i = heap[up],up
  end
  heap[i] = {cost,id}
end
local function pop(heap)
  local top,last,count = heap[1],heap[#heap],#heap-1
  heap[#heap] = nil
  if count > 0 then
    local i = 1
    while true do
      local child = i*2
      if child > count then break end
      if child < count and heap[child+1][1] < heap[child][1] then child = child+1 end
      if heap[child][1] >= last[1] then break end
      heap[i],i = heap[child],child
    end
    heap[i] = last
  end
  return top
end

--- Waypoints from one point to another over known cells (nil knows everything), and whether they arrive.
--- An unreachable goal gives the way to the closest reachable place, so exploring can continue from there.
function G.path(grid,known,x,y,gx,gy)
  local n,slow = grid.n,grid.slow
  local target = at(grid,gx,gy)
  if target and (not known or known[target]) then
    if not fits(grid,gx,gy,clearance) then
      if closed(grid,target) then gx,gy = G.settle(grid,gx,gy,known) else gx,gy = centre(grid,target) end
      if not gx then return {},false end
      target = at(grid,gx,gy)
    end
    if walkable(grid,known,x,y,gx,gy) then return {{gx,gy}},true end
  end
  local start = at(grid,x,y)
  local goalCol,goalRow = gx/cell-0.5,gy/cell-0.5
  local function rest(id)
    local dx,dy = abs((id-1)%n-goalCol),abs(floor((id-1)/n)-goalRow)
    return max(dx,dy)+0.41421*min(dx,dy)
  end
  local cost,from,done = {[start]=0},{},{}
  local heap = {}
  push(heap,rest(start),start)
  local best,bestRest = start,rest(start)
  while heap[1] do
    local id = pop(heap)[2]
    if id == target then best = id break end
    if not done[id] then
      done[id] = true
      local left = rest(id)
      if left < bestRest-1e-9 then best,bestRest = id,left end
      local col = (id-1)%n
      for dy=-1,1 do
        for dx=-1,1 do
          local to = id+dy*n+dx
          if (dx ~= 0 or dy ~= 0) and col+dx >= 0 and col+dx < n and to >= 1 and to <= n*n and not done[to]
              and not closed(grid,to) and (not known or known[to])
              and (dx == 0 or dy == 0 or not (closed(grid,id+dx) or closed(grid,id+dy*n))) then
            local step = (dx ~= 0 and dy ~= 0) and 1.41421 or 1
            local total = cost[id]+step*((slow[to] or slow[id]) and 2 or 1)
            if total < (cost[to] or math.huge) then
              cost[to],from[to] = total,id
              push(heap,total+rest(to),to)
            end
          end
        end
      end
    end
  end
  local nodes,id = {},best
  while id do
    local cx,cy = centre(grid,id)
    table.insert(nodes,1,{cx,cy})
    id = from[id]
  end
  if best == target then nodes[#nodes] = {gx,gy} end
  -- Cut the staircase of cell centres down to the corners that matter.
  local points,ax,ay,i = {},x,y,1
  while i <= #nodes do
    local far = i
    while far < #nodes and walkable(grid,known,ax,ay,nodes[far+1][1],nodes[far+1][2]) do far = far+1 end
    ax,ay = nodes[far][1],nodes[far][2]
    points[#points+1] = nodes[far]
    i = far+1
  end
  return points,best == target
end
--- Walking distance from a point to every cell that can be reached, along rows and columns.
function G.flood(grid,x,y)
  local n,start = grid.n,at(grid,x,y)
  local far,queue = {[start]=0},{start}
  for _,c in ipairs(queue) do
    local col = (c-1)%n
    for _,to in ipairs({col > 0 and c-1 or 0,col < n-1 and c+1 or 0,c-n,c+n}) do
      if to >= 1 and to <= n*n and not far[to] and not closed(grid,to) then far[to],queue[#queue+1] = far[c]+cell,to end
    end
  end
  return far,queue
end

--- How far sound has to travel from a point, for every cell it reaches within limit. It follows open space
--- and comes through walls and closed doors as if they were five times as thick.
function G.sound(grid,x,y,limit)
  local n,start = grid.n,at(grid,x,y)
  local cost,done,heap = {},{},{}
  if not start then return cost end
  cost[start] = 0
  push(heap,0,start)
  while heap[1] do
    local top = pop(heap)
    local id = top[2]
    if not done[id] then
      done[id] = true
      local col = (id-1)%n
      for dy=-1,1 do for dx=-1,1 do
        local to = id+dy*n+dx
        if (dx ~= 0 or dy ~= 0) and col+dx >= 0 and col+dx < n and to >= 1 and to <= n*n and not done[to] then
          local total = cost[id]+cell*(dx ~= 0 and dy ~= 0 and 1.41421 or 1)*(grid.solid[to] and 5 or 1)
          if total <= limit and total < (cost[to] or math.huge) then cost[to] = total push(heap,total,to) end
        end
      end end
    end
  end
  return cost
end
return G
