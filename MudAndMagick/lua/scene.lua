-- The live side of one location: walking routes, collision, exploration, light and test bolts.
-- Everything here is rebuilt from the world record. Only the explored map is written back.
local G = require("includes/mud_and_magick/grid")
local W = require("includes/mud_and_magick/world")
local Sky = require("includes/mud_and_magick/sky")
local Wild = require("includes/mud_and_magick/wild")
local S = {}
S.__index = S
local lantern,boltSpeed = 280,900
local fogs = {}   -- one small image per grid size, kept because QuarterMaster tracks loaded images
local clear,dim,black = 0.05,0.72,1   -- fog strength: brightest light, remembered, unexplored

function S.new(world)
  local place = world.locations[world.active]
  local s = setmetatable({world=world,place=place,bolts={},dark=place.cells ~= nil,seen=0,time=0,stale=true},S)
  if s.dark then
    s.known = {}
    s:recall()
  end
  return s
end

--- Take over what the world record knows about this map, on top of what was seen since.
function S:recall()
  for row,text in ipairs(self.dark and self.world.known[self.world.active] or {}) do
    for col=1,#text do if text:byte(col) == 49 then self.known[(row-1)*#text+col] = true end end
  end
  self.seen,self.stale = self.seen+1,true
end

function S:grid() return W.grid(self.place) end

--- Write the explored map into the world record.
function S:store()
  if not self.dark or self.stored == self.seen then return end
  local n,rows = self:grid().n,{}
  for row=0,n-1 do
    local text = {}
    for col=1,n do text[col] = self.known[row*n+col] and "1" or "0" end
    rows[row+1] = table.concat(text)
  end
  self.world.known[self.world.active],self.stored = rows,self.seen
end

--- Refresh what the party sees together when someone enters another cell or the geometry changes.
--- viewers is a list of things with x and y, and sight if it is not ordinary. With nobody watching, the last view stays.
function S:look(viewers)
  if #viewers == 0 then return end
  self.eyes = viewers
  if not self.dark then return self:survey(viewers) end
  local grid,cells = self:grid(),{}
  local parts = {}
  for i,v in ipairs(viewers) do
    cells[i] = G.at(grid,v.x,v.y)
    parts[i] = (v.id or i) .. ":" .. cells[i] .. ":" .. (v.sight or lantern)
  end
  local from = table.concat(parts,",")
  if self.viewed == grid and self.from == from then return end
  self.viewed,self.from,self.visible,self.personal = grid,from,{},{}
  for i,id in ipairs(cells) do
    local cx,cy = G.centre(grid,id)   -- the same cell always gives the same view
    local view = G.view(grid,cx,cy,viewers[i].sight or lantern)
    if viewers[i].id then self.personal[viewers[i].id] = view end
    for c,level in pairs(view) do
      if level > (self.visible[c] or 0) then self.visible[c] = level end
    end
  end
  for c in pairs(self.visible) do
    if not self.known[c] then self.known[c],self.seen = true,self.seen+1 end
  end
  self.stale = true
end

--- Under the open sky the land is known, but nobody sees who is behind a tree, too far away or out there in the dark.
function S:survey(viewers)
  self.sighted = {}
  self.lamps = {}
  for _,f in pairs(self.place.features) do
    if f.kind == "fire" then self.lamps[#self.lamps+1] = {x=f.x,y=f.y,radius=430} elseif f.kind == "tent" then self.lamps[#self.lamps+1] = {x=f.x,y=f.y+f.h/2+14,radius=190} end
  end
  for _,v in ipairs(viewers) do if v.lamp then self.lamps[#self.lamps+1] = {x=v.x,y=v.y,radius=v.lamp} end end
end
local function spies(self,v,x,y)
  local d = math.sqrt((v.x-x)^2+(v.y-y)^2)
  if d > S.reach or G.trace(self:grid(),v.x,v.y,x,y) then return false end
  if d <= (v.far or S.reach) then return true end
  for _,l in ipairs(self.lamps) do   -- somebody in the light can be seen from the dark
    if (l.x-x)^2+(l.y-y)^2 < (l.radius*0.8)^2 and not G.trace(self:grid(),l.x,l.y,x,y) then return true end
  end
  return false
end
S.reach = Sky.open

--- What shines here, for how well somebody can be seen. See sky.lua.
function S:lights()
  if not self.dark then return self.lamps or {} end
  local list = {}
  for i,t in ipairs(self:grid().torches) do list[i] = t end
  for _,v in ipairs(self.eyes or {}) do if v.lamp then list[#list+1] = {x=v.x,y=v.y,radius=v.lamp} end end
  return list
end
--- The light on a place, 0 to 1.
function S:light(x,y,lights) return Sky.at(self.place,self:grid(),self.world.clock,x,y,lights or self:lights()) end

--- The shared view is for orders. Only actual witnesses earn discovery credit.
function S:witness(id,x,y)
  if not self.dark then
    for _,v in ipairs(self.eyes or {}) do if v.id == id then return spies(self,v,x,y) end end
    return false
  end
  local view = self.personal and self.personal[id]
  return view and view[G.at(self:grid(),x,y)] ~= nil
end

--- Whether the party can see this spot now. The settlement is always in view.
function S:shown(x,y)
  if not self.dark then
    if not self.eyes or Wild.haven(self.world,x,y) then return true end
    local c = G.at(self:grid(),x,y)
    if not c then return false end
    local known = self.sighted[c]
    if known == nil then
      known = false
      for _,v in ipairs(self.eyes) do if spies(self,v,x,y) then known = true break end end
      self.sighted[c] = known
    end
    return known
  end
  return not self.dark or (self.visible or {})[G.at(self:grid(),x,y)] ~= nil
end

function S:reveal()
  if not self.dark then return end
  local n = self:grid().n
  for c=1,n*n do self.known[c] = true end
  self.seen,self.stale = self.seen+1,true
end

--- Where the host should walk next, false to wait, or nil when the order is complete.
--- The ordered goal stays in targetx and targety, so saving it needs no route.
function S:steer(d)
  local grid,r = d.mm_doors and W.routes(self.place) or self:grid(),d.mm_route
  local known = not d.mm_foe and self.known or nil   -- inhabitants know their own level
  if d.mm_hold then return false end
  if not d.targetx or not d.targety then return nil end
  if (d.targetx-d.x)^2+(d.targety-d.y)^2 < 100 then d.mm_route = nil return nil end
  local function stop()
    d.targetx,d.targety,d.mm_route = d.x,d.y,nil
    d.mm_blocked = true
    return false
  end
  -- A pursuit asks for the same spot again and again. The spot may have been moved off a wall, and a new route from
  -- every step could waver between two ways of equal length for ever.
  if r and r.askx == d.targetx and r.asky == d.targety then d.targetx,d.targety = r.x,r.y end
  if not r or r.x ~= d.targetx or r.y ~= d.targety or r.grid ~= grid or not r.arrives and r.seen ~= self.seen then
    local points,arrives = G.path(grid,known,d.x,d.y,d.targetx,d.targety)
    local last,askx,asky = points[#points],d.targetx,d.targety
    if not last then return stop() end
    -- A goal inside a wall or against one becomes the nearest place to stand.
    if arrives then d.targetx,d.targety = last[1],last[2]
    elseif (last[1]-d.x)^2+(last[2]-d.y)^2 < 24^2 then return stop() end
    r = {points=points,at=1,arrives=arrives,grid=grid,seen=self.seen,x=d.targetx,y=d.targety,askx=askx,asky=asky}
    d.mm_route = r
  end
  while r.points[r.at] and (r.points[r.at][1]-d.x)^2+(r.points[r.at][2]-d.y)^2 < 9 do r.at = r.at+1 end
  local point,after = r.points[r.at],r.points[r.at+1]
  local far = 0
  if point then
    far = math.sqrt((point[1]-d.x)^2+(point[2]-d.y)^2)
    if r.on ~= r.at or far < r.near-3 then r.on,r.near,r.since = r.at,far,self.time end   -- in seconds, frames differ
    if self.time-r.since > 0.6 and not G.open(grid,d.x,d.y,point[1],point[2]) then   -- others pushed them against a corner
      d.mm_route = nil
      return d.x,d.y
    end
  end
  if point and after then   -- two who want the same point push each other off it, so near enough will do
    if self.time-r.since > 1 and far <= 24 and G.walkable(grid,known,d.x,d.y,after[1],after[2],true) then r.at,point = r.at+1,after end
  end
  if point then return point[1],point[2] end
  if r.arrives then return nil end
  return stop()
end

--- Keep a soldier out of walls and deep water after the host moved them from (x, y).
function S:confine(d,x,y)
  local grid = self:grid()
  if G.fits(grid,d.x,d.y) then return end
  if G.fits(grid,d.x,y) then d.y = y
  elseif G.fits(grid,x,d.y) then d.x = x
  elseif G.fits(grid,x,y) then d.x,d.y = x,y
  else d.x,d.y = G.settle(grid,x,y) end
end

function S:slow(d)
  local grid = self:grid()
  return grid.slow[G.at(grid,d.x,d.y)] or false
end

function S:clearLine(x1,y1,x2,y2) return G.trace(self:grid(),x1,y1,x2,y2) == nil end

--- A projectile. It flies until a body or solid geometry stops it. Without a weapon it is harmless.
function S:fire(x,y,tx,ty)
  local length = math.sqrt((tx-x)^2+(ty-y)^2)
  if length < 1 then return end
  local bolt = {x=x,y=y,dx=(tx-x)/length,dy=(ty-y)/length,left=1600}
  self.bolts[#self.bolts+1] = bolt
  return bolt
end

--- hit(bolt,x1,y1,x2,y2) reports whether a body stopped it on this stretch.
function S:fly(dt,hit)
  local grid = self:grid()
  for i=#self.bolts,1,-1 do
    local b = self.bolts[i]
    if b.hit then
      b.hit = b.hit-dt
      if b.hit <= 0 then table.remove(self.bolts,i) end
    else
      local length = math.min(b.left,(b.speed or boltSpeed)*dt)
      local nx,ny = b.x+b.dx*length,b.y+b.dy*length
      local wall,hx,hy = G.trace(grid,b.x,b.y,nx,ny)
      nx,ny = hx or nx,hy or ny
      if hit and hit(b,b.x,b.y,nx,ny) then b.hit = 0.05
      else b.x,b.y,b.left = nx,ny,b.left-length end
      if not b.hit and (wall or b.left <= 0) then b.hit,b.wall = 0.35,wall end
    end
  end
end

local function paint(self)
  local n = self:grid().n
  if not fogs[n] then
    local pixels = love.image.newImageData(n,n)
    fogs[n] = {pixels=pixels,image=love.graphics.newImage(pixels)}
    fogs[n].image:setFilter("linear","linear")
  end
  local visible,known,pixels = self.visible or {},self.known,fogs[n].pixels
  for c=1,n*n do
    local level = visible[c]
    local alpha = level and dim-0.1-(dim-0.1-clear)*level or known[c] and dim or black
    pixels:setPixel((c-1)%n,math.floor((c-1)/n),0.015,0.015,0.03,alpha)
  end
  fogs[n].image:replacePixels(pixels)
  self.stale = false
end

-- The night over the open country, with holes where something shines. Only what changed is painted again.
local function dusk(self)
  local n = self:grid().n
  local key = "sky" .. n
  if not fogs[key] then
    local pixels = love.image.newImageData(n,n)
    fogs[key] = {pixels=pixels,image=love.graphics.newImage(pixels)}
    fogs[key].image:setFilter("linear","linear")
  end
  local fog,grid = fogs[key],self:grid()
  local alpha = math.floor(66*(1-Sky.light(self.world.clock))+0.5)/100
  local parts = {alpha}
  for i,l in ipairs(self.lamps or {}) do parts[i+1] = G.at(grid,l.x,l.y) or 0 end
  local from = table.concat(parts," ")
  if fog.owner == self and fog.grid == grid and fog.from == from then return fog.image end
  local function put(c,a) fog.pixels:setPixel((c-1)%n,math.floor((c-1)/n),0.02,0.03,0.10,a) end
  if fog.owner ~= self or fog.alpha ~= alpha then for c=1,n*n do put(c,alpha) end else for c in pairs(fog.lit) do put(c,alpha) end end
  fog.lit = {}
  for i,l in ipairs(self.lamps or {}) do
    if parts[i+1] ~= 0 then
      local x,y = G.centre(grid,parts[i+1])
      for c,level in pairs(G.shine(grid,x,y,l.radius)) do if level > (fog.lit[c] or 0) then fog.lit[c] = level end end
    end
  end
  for c,level in pairs(fog.lit) do put(c,alpha*(1-0.92*level)) end
  fog.image:replacePixels(fog.pixels)
  fog.owner,fog.alpha,fog.grid,fog.from = self,alpha,grid,from
  return fog.image
end

--- Drawn over the map and everyone on it.
function S:draw()
  local g = love.graphics
  if not self.dark and Sky.light(self.world.clock) < 0.98 then
    local image = dusk(self)
    g.setColor(1,1,1,1)
    g.draw(image,0,0,0,G.cell,G.cell)
  end
  if self.dark then
    if self.stale then paint(self) end
    g.setColor(1,1,1,1)
    g.draw(fogs[self:grid().n].image,0,0,0,G.cell,G.cell)
  end
  for _,b in ipairs(self.bolts) do
    if b.tint then   -- magic: a bright core with a tail
      if self:shown(b.x,b.y) and not b.hit then
        local c,r = b.tint,b.large and 9 or 5
        for i=3,1,-1 do g.setColor(c[1],c[2],c[3],0.3) g.circle("fill",b.x-b.dx*i*r*0.8,b.y-b.dy*i*r*0.8,r*(1-i*0.2)) end
        g.setColor(c[1],c[2],c[3],0.85) g.circle("fill",b.x,b.y,r)
        g.setColor(1,1,1) g.circle("fill",b.x,b.y,r*0.45)
      end
    elseif b.weapon then
      if self:shown(b.x,b.y) then
        g.setColor(0.85,0.78,0.6,b.hit and b.hit*2.5 or 1)
        g.setLineWidth(1.6)
        g.line(b.x-b.dx*18,b.y-b.dy*18,b.x,b.y)
        g.setColor(0.8,0.82,0.86,b.hit and b.hit*2.5 or 1)
        g.circle("fill",b.x,b.y,2)
      end
    elseif b.hit then
      g.setColor(1,0.75,0.35,b.hit*2)
      g.circle("line",b.x,b.y,26-b.hit*50)
    else
      g.setColor(0.55,0.85,1,0.4)
      g.circle("fill",b.x,b.y,9)
      g.setColor(0.9,1,1)
      g.circle("fill",b.x,b.y,4)
    end
  end
end

return S
