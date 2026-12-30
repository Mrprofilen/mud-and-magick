-- The map of a floor as the company knows it: what has been explored, and what is written in the notes about it. M opens
-- it. Every floor that was ever visited can be chosen. What the map shows comes from lore.lua, so nobody in the dark
-- appears here. A click goes there, with a mark chosen it is put down instead.
local G = require("includes/mud_and_magick/grid")
local W = require("includes/mud_and_magick/world")
local Y = require("includes/mud_and_magick/lore")
local U = require("includes/mud_and_magick/window")
local H = require("includes/mud_and_magick/hollow")
local M = U.class(150,54,1130,652)
local ax,ay,side = 326,92,536   -- the map itself
M.map = {ax,ay,side}
local colours = {foe={0.95,0.35,0.28},folk={0.72,0.88,0.75},body={0.75,0.72,0.68},stairs={0.95,0.85,0.45},up={0.95,0.85,0.45},down={0.95,0.85,0.45},lock={0.85,0.6,0.35},trap={1,0.45,0.2},
  node={0.5,0.9,0.5},chest={0.9,0.75,0.35},danger={1,0.4,0.35},goods={0.55,0.85,1},camp={0.6,0.95,0.6},look={0.85,0.7,1},party={0.35,0.6,1}}
local layers = {{"ways","Exits and doors","stairs"},{"danger","Enemies and traps","foe"},{"goods","Loot and resources","chest"},{"dead","Dead bodies","body"},{"marks","My marks","danger"}}
local letters = {danger="!",goods="$",camp="C",look="?"}

--- host: world(), scene(), battle(), current(), mark(place,x,y,kind), unmark(place,mark), write(mark,text), go(x,y), book(page).
function M:show(id)
  self.open,self.tool,self.chosen,self.typing,self.grab = true,nil,nil,nil,nil
  self.off = self.off or {}
  self:turn(id or self.host.world().active)
end
function M:close() self.open,self.hits,self.typing,self.grab = false,{},nil,nil end
--- Show another place, all of it.
function M:turn(id)
  self.id,self.zoom,self.chosen,self.typing = id,1,nil,nil
  self.first = nil
  local size = W.where(self.host.world(),id).size
  self.cx,self.cy = size/2,size/2
end

-- ------------------------------------------------------------ between the map and the screen
function M:scale() return side*self.zoom/W.where(self.host.world(),self.id).size end
function M:toScreen(x,y) local k = self:scale() return ax+side/2+(x-self.cx)*k,ay+side/2+(y-self.cy)*k end
function M:toMap(x,y) local k = self:scale() return self.cx+(x-ax-side/2)/k,self.cy+(y-ay-side/2)/k end
local function on(x,y) return x >= ax and x < ax+side and y >= ay and y < ay+side end
function M:keep()
  local size = W.where(self.host.world(),self.id).size
  local half = size/2/self.zoom
  self.cx,self.cy = math.max(half,math.min(size-half,self.cx)),math.max(half,math.min(size-half,self.cy))
end
function M:wheel(dy)
  local x,y = self.host.mouse()
  if not on(x,y) then
    if x < ax and self.first then self.first = self.first-(dy > 0 and 3 or -3) end   -- the list of places
    return
  end
  local wx,wy = self:toMap(x,y)
  self.zoom = math.max(1,math.min(12,self.zoom*1.25^dy))
  local k = self:scale()   -- the spot under the pointer stays there
  self.cx,self.cy = wx-(x-ax-side/2)/k,wy-(y-ay-side/2)/k
  self:keep()
end
--- Every frame while the right button is down on the map.
function M:drag(x,y)
  local g,k = self.grab,self:scale()
  self.cx,self.cy = g[3]-(x-g[1])/k,g[4]-(y-g[2])/k
  self:keep()
end

-- ------------------------------------------------------------ what is on it
function M:markers()
  local scene = self.host.scene()
  local rows = {}
  for _,r in ipairs(Y.markers(self.host.world(),self.id,function(x,y) return scene:shown(x,y) end)) do
    if not self.off[r.layer] then rows[#rows+1] = r end
  end
  return rows
end
function M:over(x,y)
  local best,far
  for _,r in ipairs(self:markers()) do
    local sx,sy = self:toScreen(r.x,r.y)
    local d = (sx-x)^2+(sy-y)^2
    if d <= 11^2 and on(sx,sy) and (not far or d < far) then best,far = r,d end
  end
  return best
end

function M:press(x,y,button)
  if button == 2 then
    if self.tool then self.tool = nil elseif on(x,y) then self.grab = {x,y,self.cx,self.cy} end
    return
  end
  if button ~= 1 then return end
  if self.typing then self:finish() end
  if not on(x,y) then return U.press(self,x,y,button) end
  local wx,wy = self:toMap(x,y)
  if self.tool then
    self.chosen,self.tool = self.host.mark(self.id,wx,wy,self.tool),nil
    return
  end
  local r = self:over(x,y)
  self.chosen = r and r.mark or nil
  if not self.chosen and self.id == self.host.world().active then self.host.go(wx,wy) end
end

-- ------------------------------------------------------------ writing on a mark
function M:write() self.typing = self.chosen.text or "" end
function M:finish()
  if self.typing and self.chosen then self.host.write(self.chosen,self.typing) end
  self.typing = nil
end
function M:type(text)
  if text:find("%c") or #self.typing+#text > Y.long then return end
  self.typing = self.typing .. text
end
--- While somebody writes, every key belongs to the text.
function M:key(key)
  if key == "return" or key == "kpenter" then self:finish()
  elseif key == "escape" then self.typing = nil
  elseif key == "backspace" then self.typing = self.typing:gsub("[%z\1-\127\194-\244][\128-\191]*$","") end
end

-- ------------------------------------------------------------ drawing
local images = {}   -- one for each size of grid, QuarterMaster keeps every image
local function picture(self,world)
  local place = W.where(world,self.id)
  local grid,here = W.grid(place),self.id == world.active
  local scene = self.host.scene()
  local n = grid.n
  images[n] = images[n] or {}
  local p = images[n]
  local seen = here and place.cells and scene.seen or 0
  if p.world ~= world or p.id ~= self.id or p.grid ~= grid or p.seen ~= seen then
    if not p.image then
      p.pixels = love.image.newImageData(n,n)
      p.image = love.graphics.newImage(p.pixels)
      p.image:setFilter("nearest","nearest")
    end
    local rows = W.drawn(world,self.id) or {}
    for c=1,n*n do
      local col,row = (c-1)%n,math.floor((c-1)/n)
      local known = not place.cells or here and scene.known[c] or not here and rows[row+1] ~= nil and rows[row+1]:byte(col+1) == 49
      if not known then p.pixels:setPixel(col,row,0.03,0.035,0.045,1)
      elseif grid.deep[c] then p.pixels:setPixel(col,row,0.13,0.24,0.38,1)
      elseif grid.slow[c] and place.river then p.pixels:setPixel(col,row,0.24,0.36,0.44,1)   -- a ford. Known traps are slow as well
      elseif grid.wild and grid.wild[c] then p.pixels:setPixel(col,row,0.11,0.19,0.10,1)   -- a tree
      elseif grid.solid[c] then p.pixels:setPixel(col,row,0.36,0.33,0.29,1)
      elseif place.cells then p.pixels:setPixel(col,row,0.15,0.145,0.14,1)
      else p.pixels:setPixel(col,row,0.2,0.27,0.17,1) end
    end
    p.image:replacePixels(p.pixels)
    p.world,p.id,p.grid,p.seen = world,self.id,grid,seen
  end
  return p.image,n
end

-- A sign for each kind of thing. Shapes differ, not only colours.
local function sign(g,shape,x,y,live,gone)
  local c = colours[shape] or colours.look
  local function paint(r,gr,b,alpha,d)
    g.setColor(r,gr,b,alpha)
    if shape == "up" then g.polygon("fill",x+d,y-6+d,x+6+d,y+5+d,x-6+d,y+5+d)
    elseif shape == "down" then g.polygon("fill",x-6+d,y-5+d,x+6+d,y-5+d,x+d,y+6+d)
    elseif shape == "stairs" then   -- both, for the button that shows and hides them
      g.polygon("fill",x-4+d,y-5+d,x+d,y+4+d,x-8+d,y+4+d) g.polygon("fill",x+1+d,y-4+d,x+9+d,y-4+d,x+5+d,y+5+d)
    elseif shape == "trap" then g.line(x-5+d,y-5+d,x+5+d,y+5+d) g.line(x-5+d,y+5+d,x+5+d,y-5+d)
    elseif shape == "foe" then g.circle(live and "fill" or "line",x+d,y+d,4.5)
    elseif shape == "body" then g.line(x+d,y-6+d,x+d,y+6+d) g.line(x-4+d,y-2+d,x+4+d,y-2+d)
    elseif shape == "node" then g.polygon("fill",x+d,y-6+d,x+5+d,y+d,x+d,y+6+d,x-5+d,y+d)
    elseif shape == "site" then g.circle("line",x+d,y+d,5) g.circle("fill",x+d,y+d,2)
    elseif shape == "chest" then g.rectangle("fill",x-5+d,y-4+d,10,8)
    elseif shape == "lock" then g.rectangle("line",x-4+d,y-4+d,8,8) g.line(x-4+d,y+d,x+4+d,y+d)
    elseif shape == "folk" or shape == "party" then g.circle("fill",x+d,y+d,4)
    else g.rectangle("fill",x-6+d,y-7+d,12,14,3) end
  end
  g.setLineWidth(2)
  paint(0,0,0,0.75,1)
  paint(c[1],c[2],c[3],gone and 0.35 or 1,0)
  if letters[shape] then g.setColor(0,0,0) g.printf(letters[shape],x-7,y-8,14,"center") end
end

function M:paint(world)
  local g,scene = love.graphics,self.host.scene()
  if not W.where(world,self.id) then self:turn(world.active) end
  local left,place = self.left+14,W.where(world,self.id)
  self:text(W.site(world,self.id) .. ((world.folded[self.id] or place.faded) and ". Some parts are missing" or ""),ax,self.top+12,U.gold)
  local bx = self.right-250
  for _,page in ipairs({"Tasks","Bestiary","Log"}) do bx = self:button(page,bx,self.top+9,function() self.host.book(page) end) end
  self:button("Close",bx,self.top+9,function() self:close() end)
  -- The floors. A place that nobody of this company has seen or read about is not there.
  self:text("Places",left,ay-20,U.gold)
  local y,ids = ay+2,{}
  for id in pairs(world.locations) do if id == world.active or not world.locations[id].cells or world.known[id] or world.notes[id] then ids[#ids+1] = id end end
  for id,old in pairs(world.folded) do if old.seen or world.notes[id] then ids[#ids+1] = id end end
  table.sort(ids,function(a,b)
    if (a == "mm:town") ~= (b == "mm:town") then return a == "mm:town" end
    local k,l = H.depth(a),H.depth(b)
    if k and l then return k < l end
    if k or l then return not k end
    return a < b
  end)
  local most = 17
  if #ids > most then   -- more than fit: the wheel or the buttons move the list
    if not self.first then for i,id in ipairs(ids) do if id == self.id then self.first = i-8 end end end
    self.first = math.max(1,math.min(#ids-most+1,self.first or 1))
    local nx = self:button("Up",left,y,self.first > 1 and function() self.first = self.first-most end or nil)
    self:button("Down",nx,y,self.first+most <= #ids and function() self.first = self.first+most end or nil)
    y = y+28
  else self.first = 1 end
  for i=self.first,math.min(#ids,self.first+most-1) do
    local id = ids[i]
    local title = W.places[id].title
    local short = title:match("^Blackroot Cavern (%d.*)") or title
    if #short > 21 then short = short:sub(1,20) .. "." end
    self:button(short,left,y,function() self:turn(id) end,id == self.id)
    if id == world.active then self:text("you are here",left+8,y+21,U.dim) y = y+16 end
    y = y+26
  end
  -- The map.
  local image,n = picture(self,world)
  g.push("all")
  g.intersectScissor(ax,ay,side,side)
  local k = self:scale()
  local x0,y0 = self:toScreen(0,0)
  g.setColor(1,1,1)
  g.draw(image,x0,y0,0,G.cell*k,G.cell*k)
  for _,r in ipairs(self:markers()) do
    local x,sy = self:toScreen(r.x,r.y)
    sign(g,r.shape,x,sy,r.live,r.gone)
    if r.mark and r.mark == self.chosen then g.setColor(1,1,1) g.circle("line",x,sy,12) end
    if r.mark and r.mark.text and self.zoom >= 1.5 then self:text(r.mark.text,x+10,sy-7) end
  end
  if self.id == world.active then
    for _,a in ipairs(self.host.battle().actors) do
      if not a.foe then
        local x,sy = self:toScreen(a.d.x,a.d.y)
        sign(g,"party",x,sy)
        if self.zoom >= 2 then self:text(a.p.name,x+7,sy-7,U.pale) end
      end
    end
    local c = Theatre.cam
    local x1,y1 = self:toScreen(c.x,c.y)
    g.setColor(1,0.9,0.4,0.5) g.setLineWidth(1)
    g.rectangle("line",x1,y1,1280/c.z*k,720/c.z*k)
  end
  g.pop()
  g.setColor(U.gold) g.setLineWidth(1) g.rectangle("line",ax,ay,side,side)
  -- The key, which also hides and shows.
  local x = ax+side+18
  self:text("Show on the map",x,ay+2,U.gold)
  y = ay+24
  for _,l in ipairs(layers) do
    self:button(l[2],x+22,y,function() self.off[l[1]] = not self.off[l[1]] or nil end,not self.off[l[1]])
    sign(g,l[3],x+8,y+10,true,self.off[l[1]])
    y = y+26
  end
  y = math.max(y+66,self:lines("The arrows show whether stairs lead up or down. A filled circle is an enemy you can see. A ring is where you last saw one.",x,y+4,self.right-x-12,U.dim)+8)
  self:text("Add a mark",x,y,U.gold)
  y = y+22
  for _,mark in ipairs(Y.marks) do
    self:button(mark[2],x+22,y,function() self.tool = self.tool ~= mark[1] and mark[1] or nil end,self.tool == mark[1])
    sign(g,mark[1],x+8,y+10)
    y = y+26
  end
  y = y+8
  local m = self.chosen
  if self.tool then self:text("Click the map to place the mark. Right-click to cancel.",x,y,U.pale,self.right-x-12)
  elseif m then
    self:text(self.typing and self.typing .. "_" or m.text or Y.kinds[m.kind],x,y,self.typing and U.gold or U.pale,self.right-x-12)
    y = y+50
    if self.typing then self:text("Press Enter to save or Escape to cancel.",x,y,U.dim,self.right-x-12)
    else
      local nx = self:button("Edit note",x,y,function() self:write() end)
      self:button("Remove",nx,y,function() self.host.unmark(self.id,m) self.chosen = nil end)
    end
  else self:text("Click a mark on the map to add a note or remove it.",x,y,U.dim,self.right-x-12) end
  -- What is under the pointer.
  local mx,my = self.host.mouse()
  local r = on(mx,my) and not self.tool and self:over(mx,my)
  local here = r and r.title .. (r.detail ~= "" and ", " .. r.detail or "")
  if here then
    local w = daFont:getWidth(here)+12
    local tx = math.min(mx+12,ax+side-w)
    g.setColor(0.05,0.07,0.08,0.95) g.rectangle("fill",tx,my+12,w,20,3)
    self:text(here,tx+6,my+14)
  end
  self:text("Scroll to zoom, right-drag to move the map" .. (self.id == world.active and ", click to move the camera there" or ""),ax,ay+side+3,U.dim)
end
return M
