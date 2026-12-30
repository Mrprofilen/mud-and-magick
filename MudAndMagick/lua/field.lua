-- Decorative terrain and simple markers drawn from world records. No collision or gameplay state.
-- One seamless tile per theme is painted once per session, then repeated by the GPU.
local G = require("includes/mud_and_magick/grid")
local W = require("includes/mud_and_magick/world")
local Y = require("includes/mud_and_magick/lore")
local D = require("includes/mud_and_magick/content")
local g = love.graphics
local cell = G.cell
local side = 1024
local tiles, F = {}, {}

local function grass()
  local rng = love.math.newRandomGenerator(1701)
  local function random(n) return rng:random(1,n) end
  local ground = g.newCanvas(side,side)
  g.push("all")
  g.setCanvas(ground)
  g.origin()
  g.clear(0.25,0.32,0.20)
  for i=1,2300 do
    local x,y,r = random(side),random(side),random(85)
    if i%2 == 0 then g.setColor(0.12,0.23,0.19,0.12)
    else g.setColor(0.54,0.55,0.27,0.10) end
    local function patch(px,py) g.ellipse("fill",px,py,r,r*0.62,12) end
    patch(x,y)
    local dx = x<r and side or (x>side-r and -side or 0)
    local dy = y<r and side or (y>side-r and -side or 0)
    if dx~=0 then patch(x+dx,y) end
    if dy~=0 then patch(x,y+dy) end
    if dx~=0 and dy~=0 then patch(x+dx,y+dy) end
  end
  for i=1,12000 do
    local x,y = random(side),random(side)
    local v = random(10)*0.03
    g.setColor(0.14+v,0.21+v,0.11+v*0.6,0.58)
    g.polygon("fill",x,y,x+3,y,x+random(7)-2,y-random(6))
    if i%120 == 0 then
      g.setColor(0.96,0.82,0.49,0.72)
      for j=1,4 do g.circle("fill",x+random(14),y+random(12),1.4,6) end
    end
  end
  g.pop()
  return ground
end

local function stone()
  local rng = love.math.newRandomGenerator(1702)
  local function random(n) return rng:random(1,n) end
  local ground = g.newCanvas(side,side)
  g.push("all")
  g.setCanvas(ground)
  g.origin()
  g.clear(0.10,0.10,0.11)
  for row=0,15 do
    for col=0,7 do
      local v = 0.19+random(10)*0.008
      local x,y = col*128+(row%2)*64,row*64
      g.setColor(v,v*0.98,v*0.94)
      for shift=0,(x+128>side and 1 or 0) do   -- the half slab wraps to the other edge
        g.rectangle("fill",x+2-shift*side,y+2,124,60,5)
      end
    end
  end
  for i=1,5000 do
    local x,y,v = random(side-4),random(side-4),random(10)*0.02
    g.setColor(v,v,v,0.35)
    g.rectangle("fill",x,y,random(4),random(3))
  end
  g.pop()
  return ground
end

-- Trodden earth for caves: soft patches and pebbles in one tint.
local function earth(r,b,seed)
  local rng = love.math.newRandomGenerator(seed)
  local function random(n) return rng:random(1,n) end
  local ground = g.newCanvas(side,side)
  g.push("all")
  g.setCanvas(ground)
  g.origin()
  g.clear(r,r*0.86,r*b)
  for i=1,900 do
    local x,y,size,v = random(side),random(side),20+random(60),i%2 == 0 and 0.55 or 1.35
    g.setColor(r*v,r*0.86*v,r*b*v,0.12)
    for dx=-side,side,side do for dy=-side,side,side do
      if x+dx > -size and x+dx < side+size and y+dy > -size and y+dy < side+size then g.ellipse("fill",x+dx,y+dy,size,size*0.7,14) end
    end end
  end
  for _=1,2600 do
    local x,y,v = 4+random(side-8),4+random(side-8),0.6+random(10)*0.12
    g.setColor(r*v,r*0.9*v,r*b*v,0.7)
    g.ellipse("fill",x,y,1+random(3),1+random(2),6)
  end
  g.pop()
  return ground
end
-- tone: colour of the slabs. Used for everything that somebody built.
local function slabs(tone,seed)
  local rng = love.math.newRandomGenerator(seed)
  local function random(n) return rng:random(1,n) end
  local ground = g.newCanvas(side,side)
  g.push("all")
  g.setCanvas(ground)
  g.origin()
  g.clear(tone[1]*0.4,tone[2]*0.4,tone[3]*0.4)
  for row=0,15 do
    for col=0,15 do
      local v = 0.82+random(10)*0.035
      g.setColor(tone[1]*v,tone[2]*v,tone[3]*v)
      g.rectangle("fill",col*64+1.5,row*64+1.5,61,61,3)
      if random(7) == 1 then
        g.setColor(0,0,0,0.25) g.setLineWidth(1.5)
        local x,y = col*64+10+random(20),row*64+4
        g.line(x,y,x+8,y+20,x+2,y+38,x+12,y+54)
      end
    end
  end
  for _=1,3000 do g.setColor(0,0,0,0.12) g.rectangle("fill",random(side-4),random(side-4),random(4),random(3)) end
  g.pop()
  return ground
end
-- What each theme looks like: its ground and the colour of its walls.
local looks = {
  field={grass,{1,1,1}},stone={stone,{1,1,1}},
  cave={function() return earth(0.24,0.70,1801) end,{0.86,0.88,0.84}},
  warren={function() return earth(0.27,0.58,1802) end,{1.02,0.88,0.70}},
  mine={function() return earth(0.21,0.92,1803) end,{0.86,0.84,0.90}},
  keep={function() return slabs({0.25,0.26,0.28},1804) end,{0.92,0.98,1.10}},
  hall={function() return slabs({0.27,0.22,0.20},1805) end,{1.08,0.90,0.84}},
}

local function track(size)
  local path = {}
  for x=0,size,16 do
    path[#path+1] = x
    path[#path+1] = W.road(size,x)
  end
  return path
end

local function stairs(f)
  if f.arrive == "up" and (f.to == "mm:blackroot_1" or f.to == "mm:deep_1") or f.shaft or f.sealed ~= nil or f.arrive == "out" then   -- a hole in a hillside
    for i=0,8 do
      local a = i*0.7
      local v = 0.34+i%3*0.04
      g.setColor(0.10,0.10,0.10,0.6) g.circle("fill",f.x+48*math.cos(a)+3,f.y+38*math.sin(a)+4,17,8)
      g.setColor(v,v*0.97,v*0.9) g.circle("fill",f.x+48*math.cos(a),f.y+38*math.sin(a),17,8)
    end
  end
  g.setColor(0.07,0.07,0.08)
  g.rectangle("fill",f.x-34,f.y-30,68,60,6)
  for i=0,4 do   -- the far step is dark going down and light going up
    local v = Y.downward(f) and 0.52-i*0.09 or 0.30+i*0.09
    g.setColor(v,v*0.96,v*0.88)
    g.rectangle("fill",f.x-26,f.y+16-i*10,52,8)
  end
  g.setColor(0.91,0.77,0.46,0.85)
  g.setLineWidth(2)
  g.rectangle("line",f.x-34,f.y-30,68,60,6)
  if f.lift or f.shaft then   -- a wheel over the opening
    g.setColor(0.42,0.30,0.18) g.setLineWidth(6)
    g.line(f.x-34,f.y+26,f.x-22,f.y-40,f.x+22,f.y-40,f.x+34,f.y+26)
    g.setColor(0.62,0.60,0.56) g.setLineWidth(2)
    g.circle("line",f.x,f.y-34,9) g.line(f.x+9,f.y-34,f.x+9,f.y+6)
  end
  if f.sealed then   -- an iron gate without a handle
    g.setColor(0.30,0.31,0.34) g.setLineWidth(4)
    for i=-2,2 do g.line(f.x+i*13,f.y-28,f.x+i*13,f.y+28) end
    g.line(f.x-32,f.y-10,f.x+32,f.y-10) g.line(f.x-32,f.y+12,f.x+32,f.y+12)
  end
end

local boulders = {{-16,4,15},{12,8,14},{-2,-10,16},{18,-9,9},{-20,-13,8}}
local function rubble(f)
  if f.w then   -- a cracked section of wall
    local x,y = f.x-f.w/2,f.y-f.h/2
    if f.cleared then
      g.setColor(0.40,0.38,0.35,0.8)
      for i=0,11 do g.circle("fill",x+(i*37)%f.w,y+(i*23)%f.h,3+i%4,6) end
      return
    end
    g.setColor(0.37,0.34,0.30)
    g.rectangle("fill",x,y,f.w,f.h)
    g.setColor(0.10,0.09,0.09)
    g.setLineWidth(2)
    g.line(x+f.w*0.2,y,x+f.w*0.45,y+f.h*0.35,x+f.w*0.3,y+f.h*0.6,x+f.w*0.55,y+f.h)
    g.line(x+f.w*0.45,y+f.h*0.35,x+f.w*0.8,y+f.h*0.25,x+f.w,y+f.h*0.5)
    return
  end
  if f.cleared then
    g.setColor(0.42,0.40,0.37,0.5)
    for i,b in ipairs(boulders) do g.circle("fill",f.x+b[1]*1.4,f.y+b[2]*1.4,2+i%3,7) end
    return
  end
  for i,b in ipairs(boulders) do
    local v = 0.38+i*0.03
    g.setColor(0.12,0.12,0.12,0.7)
    g.circle("fill",f.x+b[1]+2,f.y+b[2]+3,b[3],9)
    g.setColor(v,v*0.97,v*0.91)
    g.circle("fill",f.x+b[1],f.y+b[2],b[3],9)
  end
end

-- Rocks and trunks lie on the ground. The leaves are over everybody, see F.leaves.
local greens = {{0.17,0.30,0.13},{0.21,0.34,0.14},{0.15,0.27,0.15},{0.25,0.33,0.13}}
local function land(wild,x1,y1,x2,y2)
  for _,r in ipairs(wild.rocks) do
    local x,y,w,h = r[1],r[2],r[3],r[4]
    if x+w > x1 and x-w < x2 and y+h > y1 and y-h < y2 then
      g.setColor(0,0,0,0.28) g.ellipse("fill",x+7,y+9,w*0.56,h*0.56)
      for i=0,4 do   -- a few boulders grown together
        local a = i*1.257+r[5]
        local bx,by,v = x+w*0.2*math.cos(a),y+h*0.2*math.sin(a),0.36+(r[5]+i*3)%5*0.025
        g.setColor(0.13,0.13,0.12) g.ellipse("fill",bx,by,w*0.33+2,h*0.33+2,9)
        g.setColor(v,v*0.98,v*0.92) g.ellipse("fill",bx,by,w*0.33,h*0.33,9)
        g.setColor(v*1.25,v*1.23,v*1.15,0.5) g.ellipse("fill",bx-w*0.07,by-h*0.09,w*0.17,h*0.14,8)
      end
    end
  end
  for _,t in ipairs(wild.trees) do
    local x,y = t[1],t[2]
    if x > x1-70 and x < x2+70 and y > y1-70 and y < y2+70 then
      g.setColor(0,0,0,0.22) g.ellipse("fill",x+10,y+13,44,36)
      g.setColor(0.13,0.08,0.04) g.circle("fill",x,y,13) g.setColor(0.33,0.22,0.12) g.circle("fill",x,y,10.5)
      g.setColor(0.45,0.32,0.18) g.circle("fill",x-2,y-2,5)
    end
  end
end
--- The tops of the trees, thinner above anybody of the company so that nobody is lost under them.
function F.leaves(world,actors)
  local wild = world.locations[world.active].wild
  if not wild then return end
  local c = Theatre.cam
  local x1,y1,x2,y2 = c.x-70,c.y-70,c.x+1280/c.z+70,c.y+720/c.z+70
  for _,t in ipairs(wild.trees) do
    local x,y = t[1],t[2]
    if x > x1 and x < x2 and y > y1 and y < y2 then
      local alpha = 0.9
      for _,a in ipairs(actors) do if not a.foe and (a.d.x-x)^2+(a.d.y-y)^2 < 75^2 then alpha = 0.32 break end end
      local tone = greens[t[3]]
      for i=0,6 do
        local a,r = i*0.9+x,i == 0 and 0 or 21
        local v = 0.85+(i*7+t[3])%4*0.09
        g.setColor(tone[1]*0.55,tone[2]*0.55,tone[3]*0.55,alpha) g.circle("fill",x+r*math.cos(a),y+r*math.sin(a),20,12)
        g.setColor(tone[1]*v,tone[2]*v,tone[3]*v,alpha) g.circle("fill",x+r*math.cos(a)-1.5,y+r*math.sin(a)-2,17.5,12)
      end
      g.setColor(tone[1]*1.4,tone[2]*1.35,tone[3]*1.3,alpha*0.6) g.circle("fill",x-8,y-9,11,10)
    end
  end
end

local function chest(f)
  g.setColor(0.30,0.18,0.09)
  g.rectangle("fill",f.x-18,f.y-12,36,24,3)
  if f.opened then g.setColor(0.06,0.05,0.04) else g.setColor(0.47,0.29,0.14) end
  g.rectangle("fill",f.x-15,f.y-9,30,f.opened and 18 or 9,2)
  g.setColor(0.88,0.72,0.36)
  g.setLineWidth(2)
  g.rectangle("line",f.x-18,f.y-12,36,24,3)
  if not f.opened then g.rectangle("fill",f.x-3,f.y-2,6,7) end
end

local function door(f)
  local x,y,w,h = f.x-f.w/2,f.y-f.h/2,f.w,f.h
  if f.broken then   -- splinters
    g.setColor(0.34,0.21,0.11)
    for i=0,7 do g.push() g.translate(x+(i*13)%w,y+(i*19)%h) g.rotate(i*1.7) g.rectangle("fill",-8,-2,16,4) g.pop() end
    return
  end
  if f.open then   -- folded against one side of the passage
    if w > h then w = 8 else h = 8 end
  end
  g.setColor(0.36,0.22,0.11)
  g.rectangle("fill",x,y,w,h)
  g.setColor(0.20,0.12,0.06)
  g.setLineWidth(2)
  g.rectangle("line",x+1,y+1,w-2,h-2)
  if not f.open then
    if w > h then for i=1,3 do g.line(x+w*i/4,y,x+w*i/4,y+h) end
    else for i=1,3 do g.line(x,y+h*i/4,x+w,y+h*i/4) end end
    if f.wedged then   -- a wedge of light wood on either side
      g.setColor(0.80,0.66,0.42)
      for i=-1,1,2 do
        if w > h then g.polygon("fill",f.x+i*14-6,y+h,f.x+i*14+6,y+h,f.x+i*14,y+h-12) else g.polygon("fill",x+w,f.y+i*14-6,x+w,f.y+i*14+6,x+w-12,f.y+i*14) end
      end
    end
    if f.locked then   -- iron bands and a lock, or a beam across
      g.setColor(0.42,0.43,0.46)
      if w > h then g.rectangle("fill",x,f.y-3,w,6) else g.rectangle("fill",f.x-3,y,6,h) end
      if not f.barred then g.setColor(0.10,0.09,0.09) g.rectangle("fill",f.x-7,f.y-7,14,14,3) g.setColor(0.88,0.72,0.36) g.circle("fill",f.x,f.y-1,3) g.rectangle("fill",f.x-1,f.y,2,5) end
    else
      g.setColor(0.88,0.72,0.36)
      g.circle("fill",f.x+(w > h and 8 or 0),f.y+(w > h and 0 or 8),4)
    end
  end
end

local function torch(f)
  if f.out then
    g.setColor(0.30,0.19,0.10) g.rectangle("fill",f.x-2,f.y-8,4,14)
    g.setColor(0.12,0.10,0.09) g.circle("fill",f.x,f.y-9,3.5)
    return
  end
  local flicker = 1+0.12*math.sin(love.timer.getTime()*9+f.x)
  g.setColor(1,0.62,0.2,0.10)
  for r=1,3 do g.circle("fill",f.x,f.y,30*r*flicker) end
  g.setColor(0.30,0.19,0.10)
  g.rectangle("fill",f.x-2,f.y-8,4,14)
  g.setColor(1,0.78,0.32)
  g.circle("fill",f.x,f.y-9,5*flicker)
end

local cloths = {supplier={0.62,0.46,0.26},smith={0.42,0.40,0.42},healer={0.72,0.72,0.66},innkeeper={0.52,0.26,0.20}}
local function tent(f)
  local x,y,w,h = f.x-f.w/2,f.y-f.h/2,f.w,f.h
  local c = cloths[f.trade]
  g.setColor(0,0,0,0.28) g.polygon("fill",x+6,y+8,x+w+10,y+8,x+w+10,y+h+7,x+6,y+h+7)
  g.setColor(c[1]*0.78,c[2]*0.78,c[3]*0.78) g.rectangle("fill",x,y,w,h/2,3)      -- far slope
  g.setColor(c[1],c[2],c[3]) g.rectangle("fill",x,y+h/2,w,h/2,3)                  -- near slope
  g.setLineWidth(1)
  for i=1,5 do
    g.setColor(0,0,0,0.13) g.line(x+w*i/6,y+2,x+w*i/6,y+h-2)
  end
  g.setColor(0.24,0.16,0.09) g.setLineWidth(3) g.line(x-4,y+h/2,x+w+4,y+h/2)      -- ridge pole
  g.setColor(0.10,0.07,0.05) g.polygon("fill",f.x-12,y+h,f.x+12,y+h,f.x,y+h-24)    -- entrance
  g.setColor(c[1]*0.6,c[2]*0.6,c[3]*0.6) g.setLineWidth(1.5) g.rectangle("line",x,y,w,h,3)
  if f.trade == "supplier" then   -- crates and sacks
    g.setColor(0.45,0.30,0.16) g.rectangle("fill",x-26,y+h-20,20,18) g.rectangle("fill",x-22,y+h-36,16,15)
    g.setColor(0.25,0.16,0.08) g.rectangle("line",x-26,y+h-20,20,18) g.rectangle("line",x-22,y+h-36,16,15)
  elseif f.trade == "smith" then   -- anvil on a block
    g.setColor(0.36,0.23,0.12) g.circle("fill",x+w+20,y+h-10,11)
    g.setColor(0.20,0.21,0.24) g.rectangle("fill",x+w+8,y+h-15,24,8,2)
    g.setColor(0.55,0.57,0.62) g.rectangle("fill",x+w+8,y+h-15,24,3,1)
  elseif f.trade == "healer" then
    g.setColor(0.75,0.20,0.18) g.rectangle("fill",f.x-3,y+7,6,20) g.rectangle("fill",f.x-10,y+14,20,6)
  else   -- barrels
    for i=0,1 do
      g.setColor(0.42,0.26,0.13) g.circle("fill",x+w+14,y+h-12-i*20,9)
      g.setColor(0.20,0.13,0.07) g.circle("line",x+w+14,y+h-12-i*20,9)
    end
  end
end

local function fire(f)
  local t = love.timer.getTime()
  for r=3,1,-1 do g.setColor(1,0.55,0.18,0.07) g.circle("fill",f.x,f.y,32*r*(1+0.05*math.sin(t*7+r))) end
  for i=0,7 do
    local a = i*math.pi/4
    g.setColor(0.36,0.35,0.34) g.circle("fill",f.x+17*math.cos(a),f.y+13*math.sin(a),5,8)
  end
  g.setColor(0.24,0.14,0.07) g.setLineWidth(5) g.line(f.x-10,f.y+5,f.x+10,f.y-3) g.line(f.x-9,f.y-4,f.x+10,f.y+5)
  for i=1,3 do
    local s = 1+0.25*math.sin(t*(8+i)+i*2)
    g.setColor(1,0.35+i*0.18,0.10+i*0.08,0.85) g.ellipse("fill",f.x+math.sin(t*5+i)*2,f.y-3-i*2,(9-i*2)*s,(11-i*2)*s)
  end
end

-- As many plants or lumps as are left.
local function node(f)
  local rng = f.x*7+f.y*13
  for i=1,f.full do
    local a,r = i*2.4,8+i*3.2
    local x,y = f.x+r*math.cos(a),f.y+r*math.sin(a)*0.7
    if f.def == "mm:herb" then
      g.setColor(0.16,0.33,0.15)
      for k=-1,1 do g.ellipse("fill",x+k*4,y+(k == 0 and -2 or 1),3,5) end
      if i <= f.left then
        g.setColor(0.42,0.72,0.34) for k=-1,1 do g.ellipse("fill",x+k*3,y-3,2,4) end
        g.setColor(0.93,0.86,0.98) g.circle("fill",x+(rng+i)%3-1,y-6,2.6) g.setColor(0.75,0.55,0.9) g.circle("fill",x+(rng+i)%3-1,y-6,1.2)
      end
    elseif f.def == "mm:wood" then   -- branches, one across the other
      if i <= f.left then
        local dx,dy = 15*math.cos(i*1.3+rng),7*math.sin(i*1.3+rng)
        g.setLineWidth(5) g.setColor(0.2,0.13,0.07) g.line(x-dx,y-dy+1.5,x+dx,y+dy+1.5)
        g.setLineWidth(3) g.setColor(0.5,0.36,0.21) g.line(x-dx,y-dy,x+dx,y+dy) g.line(x,y,x+dy*0.8,y-dx*0.45)
        g.setLineWidth(1)
      else g.setColor(0.27,0.22,0.13,0.5) g.ellipse("fill",x,y,6,3) end
    else
      g.setColor(0.24,0.23,0.23) g.circle("fill",x,y,8,7)
      if i <= f.left then
        g.setColor(0.52,0.33,0.24) g.circle("fill",x-1,y-1,6,7)
        g.setColor(0.86,0.66,0.48) g.polygon("fill",x-3,y-3,x+1,y-4,x,y)
      end
    end
  end
end

-- Furniture. No collision: it stands against the walls.
local props = {}
local function box(x,y,w,h,v)
  g.setColor(0.10,0.06,0.03) g.rectangle("fill",x-1.5,y-1.5,w+3,h+3,2)
  g.setColor(0.46*v,0.31*v,0.17*v) g.rectangle("fill",x,y,w,h,1)
  g.setColor(0.30*v,0.19*v,0.10*v) g.setLineWidth(1.5) g.line(x+2,y+2,x+w-2,y+h-2) g.line(x+w-2,y+2,x+2,y+h-2)
end
function props.crates(x,y) box(x-18,y-6,18,17,1) box(x+2,y-3,16,15,0.9) box(x-9,y-16,16,14,1.1) end
function props.barrel(x,y)
  for _,b in ipairs({{-8,3},{9,-2}}) do
    g.setColor(0.12,0.07,0.04) g.circle("fill",x+b[1],y+b[2],10)
    g.setColor(0.44,0.28,0.14) g.circle("fill",x+b[1],y+b[2],8.5)
    g.setColor(0.25,0.24,0.24) g.setLineWidth(1.5) g.circle("line",x+b[1],y+b[2],6) g.line(x+b[1]-6,y+b[2],x+b[1]+6,y+b[2])
  end
end
function props.bed(x,y)
  g.setColor(0.16,0.11,0.07) g.rectangle("fill",x-14,y-20,28,40,3)
  g.setColor(0.42,0.36,0.26) g.rectangle("fill",x-12,y-18,24,36,3)
  g.setColor(0.60,0.56,0.46) g.rectangle("fill",x-9,y-16,18,9,3)
  g.setColor(0.40,0.20,0.15) g.rectangle("fill",x-12,y-2,24,20,2)
end
props.cot = props.bed
function props.table(x,y)
  g.setColor(0.10,0.06,0.03) g.rectangle("fill",x-24,y-14,48,28,3)
  g.setColor(0.42,0.28,0.15) g.rectangle("fill",x-22,y-12,44,24,2)
  g.setColor(0.72,0.68,0.58) g.circle("fill",x-10,y-3,5) g.setColor(0.85,0.70,0.35) g.circle("fill",x+8,y+3,3)
  g.setColor(0.55,0.30,0.18) g.circle("fill",x-10,y-3,2.5)
end
function props.bones(x,y)
  g.setLineWidth(2) g.setColor(0.70,0.66,0.56)
  for i=0,4 do local a = i*1.3+x g.line(x-7*math.cos(a),y-5*math.sin(a),x+7*math.cos(a),y+5*math.sin(a)) end
  g.circle("fill",x+9,y-4,4.5) g.setColor(0.1,0.08,0.08) g.circle("fill",x+8,y-3,1.1) g.circle("fill",x+11,y-3,1.1)
end
function props.mushrooms(x,y)
  for i=0,5 do
    local a,r = i*2.4,3+i*2.6
    local mx,my = x+r*math.cos(a),y+r*math.sin(a)*0.7
    g.setColor(0.30,0.75,0.70,0.10) g.circle("fill",mx,my,9)
    g.setColor(0.75,0.72,0.62) g.rectangle("fill",mx-1,my,2,4) g.setColor(0.35,0.70,0.66) g.ellipse("fill",mx,my,4,3)
  end
end
function props.stalagmites(x,y)
  for i,s in ipairs({{-10,3,8},{3,-4,11},{13,6,7}}) do
    g.setColor(0.08,0.07,0.06,0.6) g.ellipse("fill",x+s[1]+2,y+s[2]+2,s[3],s[3]*0.75)
    for k=3,1,-1 do local v = 0.48-k*0.08+i*0.01 g.setColor(v,v*0.93,v*0.82) g.ellipse("fill",x+s[1]-(3-k),y+s[2]-(3-k)*1.5,s[3]*k/3,s[3]*0.75*k/3) end
  end
end
function props.rack(x,y)
  g.setColor(0.24,0.15,0.08) g.rectangle("fill",x-24,y-6,48,5) g.rectangle("fill",x-24,y+5,48,4)
  for i=-2,2 do g.setColor(0.42,0.29,0.16) g.setLineWidth(2) g.line(x+i*9,y+12,x+i*9,y-14) g.setColor(0.65,0.67,0.70) g.polygon("fill",x+i*9-3,y-13,x+i*9+3,y-13,x+i*9,y-21) end
end
function props.banner(x,y)
  g.setColor(0.25,0.17,0.10) g.rectangle("fill",x-15,y-17,30,4)
  g.setColor(0.45,0.10,0.09) g.polygon("fill",x-12,y-14,x+12,y-14,x+12,y+12,x,y+19,x-12,y+12)
  g.setColor(0.88,0.72,0.36) g.setLineWidth(2) g.line(x-6,y+2,x-6,y-5,x,y,x+6,y-5,x+6,y+2,x-6,y+2)   -- a crown
end
function props.rails(x,y)
  for i=-2,2 do g.setColor(0.26,0.17,0.10) g.rectangle("fill",x+i*15-3,y-13,6,26) end
  g.setColor(0.46,0.42,0.40) g.setLineWidth(2.5) g.line(x-38,y-8,x+38,y-8) g.line(x-38,y+8,x+38,y+8)
end
function props.cart(x,y)
  props.rails(x,y)
  g.setColor(0.12,0.10,0.10) g.rectangle("fill",x-19,y-13,38,26,3)
  g.setColor(0.36,0.32,0.30) g.setLineWidth(3) g.rectangle("line",x-18,y-12,36,24,3)
  for i=0,6 do g.setColor(0.42+i%2*0.12,0.30,0.24) g.circle("fill",x-11+(i*7)%23,y-6+(i*5)%13,4.5,6) end
end
function props.beam(x,y)
  g.setColor(0.10,0.06,0.03) g.push() g.translate(x,y) g.rotate((x+y)%3-1.5)
  g.rectangle("fill",-30,-6,60,12) g.setColor(0.36,0.24,0.13) g.rectangle("fill",-29,-5,58,9) g.setColor(0.24,0.15,0.08) g.line(-26,-1,24,0)
  g.pop()
end
function props.pack(x,y)
  g.setColor(0.13,0.09,0.05) g.ellipse("fill",x,y,14,11) g.setColor(0.45,0.35,0.22) g.ellipse("fill",x,y-1,12,9)
  g.setColor(0.62,0.50,0.33) g.ellipse("fill",x,y-5,9,4) g.setColor(0.25,0.17,0.10) g.setLineWidth(2) g.line(x-5,y-5,x-5,y+7) g.line(x+5,y-5,x+5,y+7)
end
function props.throne(x,y)
  g.setColor(0.12,0.09,0.08) g.rectangle("fill",x-34,y-28,68,58,4)
  g.setColor(0.33,0.29,0.28) g.rectangle("fill",x-31,y-25,62,52,3)
  g.setColor(0.20,0.12,0.07) g.rectangle("fill",x-19,y-20,38,36,4)
  g.setColor(0.55,0.13,0.12) g.rectangle("fill",x-13,y-12,26,26,3)
  g.setColor(0.88,0.72,0.36) g.setLineWidth(2.5) g.rectangle("line",x-19,y-20,38,36,4) g.circle("fill",x-19,y-20,4) g.circle("fill",x+19,y-20,4)
end
function props.carpet(x,y)
  g.setColor(0.36,0.09,0.09) g.rectangle("fill",x-26,y-64,52,150)
  g.setColor(0.75,0.58,0.28) g.setLineWidth(2) g.rectangle("line",x-22,y-60,44,142)
end
local function prop(f) props[f.def](f.x,f.y) end
-- A fountain or a grave. What it looks like tells only what has happened to it.
local function site(f)
  local x,y = f.x,f.y
  if f.def == "fountain" then
    g.setColor(0.10,0.10,0.11) g.ellipse("fill",x+3,y+4,40,29)
    g.setColor(0.42,0.42,0.40) g.ellipse("fill",x,y,38,27)
    g.setColor(0.27,0.27,0.27) g.ellipse("fill",x,y,29,19)
    if f.done then g.setColor(0.17,0.16,0.15) else g.setColor(0.18,0.42,0.46) end
    g.ellipse("fill",x,y,26,16)
    if not f.done then
      g.setColor(0.60,0.82,0.84,0.7) g.setLineWidth(1.2)
      g.ellipse("line",x-4,y-2,12,6) g.ellipse("line",x+7,y+4,7,3)
    end
    g.setColor(0.72,0.66,0.45,0.8) g.setLineWidth(1.5)
    for i=0,7 do   -- runes on the rim
      local a = i*0.785+0.3
      local px,py = x+33*math.cos(a),y+23*math.sin(a)
      g.line(px-2,py-3,px+1,py+3,px+3,py-2)
    end
    return
  end
  g.setColor(0.08,0.07,0.07) g.rectangle("fill",x-22,y-34,44,68,4)
  local dx = f.done == "opened" and 26 or 0
  if dx > 0 then g.setColor(0.03,0.03,0.03) g.rectangle("fill",x-17,y-29,34,58,3) end
  g.setColor(0.12,0.12,0.12) g.rectangle("fill",x-18+dx+3,y-30+4,36,60,3)
  g.setColor(0.46,0.46,0.44) g.rectangle("fill",x-18+dx,y-30,36,60,3)
  g.setColor(0.28,0.28,0.27) g.setLineWidth(1.5)
  for i=0,3 do g.line(x-11+dx,y-18+i*9,x+(i == 3 and 2 or 11)+dx,y-18+i*9) end
  if f.done == "honoured" then
    for i,c in ipairs({{0.85,0.75,0.35},{0.75,0.35,0.40},{0.85,0.85,0.80}}) do g.setColor(c[1],c[2],c[3]) g.circle("fill",x-12+i*6,y+22,3,7) end
  end
end
-- Nobody has noticed the crack: the same stones as beside it.
local function masked(f,place,sheet)
  local n = #place.cells
  local c1,c2 = math.floor((f.x-f.w/2)/cell),math.floor((f.x+f.w/2-1)/cell)
  local r1,r2 = math.floor((f.y-f.h/2)/cell),math.floor((f.y+f.h/2-1)/cell)
  local function open(col,row)
    if col >= c1 and col <= c2 and row >= r1 and row <= r2 then return false end
    return col >= 0 and row >= 0 and col < n and row < n and place.cells[row+1]:byte(col+1) ~= 35
  end
  g.setColor(1,1,1)
  for row=r1,r2 do for col=c1,c2 do
    local i = open(col,row+1) and 5 or 1+(col*7+row*13)%4
    g.draw(sheet,g.newQuad((i-1)*cell,0,cell,cell,cell*6,cell),col*cell,row*cell)
  end end
end

-- Only traps that somebody has seen are drawn. A sprung one is just a scar on the floor.
local function trap(f)
  if not f.seen then return end
  local x,y = f.x-f.w/2,f.y-f.h/2
  if f.loose then   -- the plate lies there with nothing behind it
    g.setColor(0.62,0.58,0.50,0.7) g.setLineWidth(1.5) g.rectangle("line",x+3,y+3,f.w-6,f.h-6,3)
    g.line(x+8,y+8,x+f.w-8,y+f.h-8)
  end
  g.setColor(0.05,0.04,0.04,f.armed and 0.55 or 0.3) g.rectangle("fill",x+3,y+3,f.w-6,f.h-6,3)
  if not f.armed then return end
  g.setColor(0.95,0.62,0.22,0.9) g.setLineWidth(1.5) g.rectangle("line",x+3,y+3,f.w-6,f.h-6,3)
  for i=0,3 do for k=0,1 do
    local px,py = x+f.w*(k+0.5)/2,y+f.h*(i+0.5)/4
    if f.def == "mm:bells" then g.setColor(0.85,0.72,0.35) g.circle("fill",px,py,2.4)
    elseif f.def == "mm:flame" then g.setColor(1,0.45,0.15) g.circle("fill",px,py,2.8)
    elseif f.def == "mm:rocks" then g.setColor(0.62,0.58,0.52) g.circle("fill",px,py,3.2,6)
    else g.setColor(0.72,0.74,0.78) g.polygon("fill",px-2.5,py+3,px+2.5,py+3,px,py-4) end
  end end
end

local draws = {prop=prop,trap=trap,stairs=stairs,rubble=rubble,chest=chest,door=door,torch=torch,tent=tent,fire=fire,node=node,site=site}

-- Wall tiles: four rough tops, a lit front face, and plain rock for the inside.
local function wallTiles(t)
  t = t or {1,1,1}
  local rng = love.math.newRandomGenerator(1703)
  local sheet = g.newCanvas(cell*6,cell)
  g.push("all")
  g.setCanvas(sheet)
  g.origin()
  g.clear(0.045,0.045,0.055)
  for i=0,3 do
    g.setColor(0.27*t[1],0.25*t[2],0.23*t[3])
    g.rectangle("fill",i*cell,0,cell,cell)
    for _=1,26 do
      local v = 0.19+rng:random()*0.15
      g.setColor(v*t[1],v*0.95*t[2],v*0.88*t[3],0.7)
      g.rectangle("fill",i*cell+rng:random(0,cell-7),rng:random(0,cell-6),rng:random(3,7),rng:random(2,6))
    end
  end
  g.setColor(0.36*t[1],0.33*t[2],0.29*t[3])
  g.rectangle("fill",4*cell,0,cell,cell)
  g.setColor(0.46*t[1],0.43*t[2],0.38*t[3])
  for row=0,2 do
    for col=0,1 do g.rectangle("fill",4*cell+1+col*16,2+row*10,14,8) end
  end
  g.setColor(0,0,0,0.4)
  g.rectangle("fill",4*cell,cell-5,cell,5)
  g.pop()
  return sheet
end

local function walls(place,grid,sheet)
  local n = grid.n
  local batch = g.newSpriteBatch(sheet,n*n)
  local quads = {}
  for i=1,6 do quads[i] = g.newQuad((i-1)*cell,0,cell,cell,cell*6,cell) end
  local function open(col,row)
    return col >= 0 and row >= 0 and col < n and row < n and place.cells[row+1]:byte(col+1) ~= 35
  end
  for row=0,n-1 do
    for col=0,n-1 do
      if not open(col,row) then
        local quad = quads[6]
        if open(col,row+1) then quad = quads[5]
        else
          for dy=-1,1 do for dx=-1,1 do
            if open(col+dx,row+dy) then quad = quads[1+(col*7+row*13)%4] end
          end end
        end
        batch:add(quad,col*cell,row*cell)
      end
    end
  end
  return batch
end

-- One unbroken ribbon: bank, shallows, deep middle. The deep edge follows the cells that stop walking.
local function water(river,size)
  local profile = {
    {-34,0.42,0.40,0.26,0},{-16,0.47,0.43,0.29,1},{0,0.36,0.52,0.50,1},{24,0.13,0.36,0.44,1},{1,0.07,0.25,0.36,1},
  }
  local vertices = {}
  local function across(y)
    local x,row = G.riverX(river,y),{}
    for i=1,9 do
      local side = i <= 5 and -1 or 1
      local p = profile[i <= 5 and i or 10-i]
      local offset = i == 5 and 0 or side*(river.half-p[1])
      row[i] = {x+offset,y,0,0,p[2],p[3],p[4],p[5]}
    end
    return row
  end
  local above = across(0)
  for y=32,size,32 do
    local below = across(y)
    for i=1,8 do
      for _,v in ipairs({above[i],above[i+1],below[i],above[i+1],below[i+1],below[i]}) do vertices[#vertices+1] = v end
    end
    above = below
  end
  return g.newMesh(vertices,"triangles","static")
end

local function ripples(river,y1,y2)
  local time = love.timer.getTime()
  g.setLineWidth(1.5)
  for i=math.floor(y1/46)-1,math.ceil(y2/46)+1 do
    local y = i*46+(time*14)%46
    local lane = ((i-math.floor(time*14/46))*37)%90-45
    local x = G.riverX(river,y)+lane
    g.setColor(0.72,0.88,0.90,0.20+0.10*math.sin(time*2+i))
    g.line(x-13,y,x-4,y-2,x+5,y,x+13,y-2)
  end
end

local function crossings(river)
  for _,c in ipairs(river.crossings) do
    local x = G.riverX(river,c.y)
    local reach = river.half+34
    if c.kind == "bridge" then
      g.setColor(0,0,0,0.3)
      g.rectangle("fill",x-reach,c.y-c.half+8,2*reach,2*c.half)
      for i=0,math.floor(2*reach/13)-1 do
        local v = 0.40+((i*5)%4)*0.03
        g.setColor(v,v*0.72,v*0.45)
        g.rectangle("fill",x-reach+i*13,c.y-c.half,12,2*c.half)
      end
      g.setColor(0.24,0.15,0.08)
      g.rectangle("fill",x-reach,c.y-c.half-4,2*reach,7)
      g.rectangle("fill",x-reach,c.y+c.half-3,2*reach,7)
    else
      -- Shallow gravel right across, with stones that mark the way.
      for i=0,4 do
        g.setColor(0.52,0.60,0.52,0.20)
        g.rectangle("fill",x-river.half-10,c.y-c.half+i*7,2*river.half+20,2*(c.half-i*7),18)
      end
      for i=0,17 do
        local v = 0.50+(i%4)*0.05
        g.setColor(v,v*0.98,v*0.9,0.9)
        g.ellipse("fill",x-river.half+(i*41)%(2*river.half),c.y-c.half+12+(i*59)%(2*c.half-24),6+i%4,4+i%3,9)
      end
    end
  end
end

--- The ground layer for the active location. Reads the records each frame, so changes show at once.
-- One thing on the ground. The angle comes from its position, so it never changes.
local function lying(item)
  local g,x,y,def = love.graphics,item.x,item.y,D.items[item.def]
  local turn = (x*13+y*7)%6.28
  local image = def.art and _G["top_mm_" .. def.art]
  if def.unique then
    g.setColor(0.95,0.80,0.35) g.setLineWidth(3) g.circle("line",x,y,7)
    g.setColor(0.45,0.75,0.95) g.circle("fill",x,y-7,4)
  elseif image then
    g.setColor(0.9,0.9,0.9) g.draw(image,x,y,turn,1,1,image:getWidth()/2,image:getHeight()/2+14)
  elseif def.key then
    g.setColor(0.88,0.72,0.36) g.setLineWidth(2) g.circle("line",x-5,y,4) g.line(x-1,y,x+9,y,x+9,y+4) g.line(x+5,y,x+5,y+3)
  elseif def.open then props.crates(x,y)
  elseif def.use == "ammo" then
    for i=0,math.min(4,item.count-1) do
      local a = turn+i*0.5
      local dx,dy = 9*math.cos(a),9*math.sin(a)
      g.setLineWidth(1.6) g.setColor(0.80,0.72,0.52) g.line(x-dx,y-dy,x+dx,y+dy)
      g.setColor(0.85,0.87,0.9) g.circle("fill",x+dx,y+dy,1.8)
    end
  else   -- clothing, armour and supplies as a bundle
    g.setColor(0.13,0.10,0.07) g.ellipse("fill",x,y,12,9)
    if def.stack then g.setColor(0.82,0.80,0.72) else g.setColor(0.48,0.36,0.23) end
    g.ellipse("fill",x,y,10,7)
    g.setColor(0.25,0.18,0.11) g.setLineWidth(1.5) g.line(x-9,y,x+9,y)
  end
end

--- people() draws casualties and corpses over the terrain and under everyone standing.
function F.ground(world,theme,people)
  local place,id = world.locations[world.active],world.active
  if not tiles[theme] then
    tiles[theme] = looks[theme][1]()
    tiles[theme]:setWrap("repeat","repeat")
  end
  local key = "walls " .. theme
  if place.cells and not tiles[key] then tiles[key] = wallTiles(looks[theme][2]) end
  local tile,size,river = tiles[theme],place.size,place.river
  local batch = place.cells and walls(place,W.grid(place),tiles[key])
  local ribbon = river and water(river,size)
  local quad = g.newQuad(0,0,size,size,side,side)
  local path = theme == "field" and track(size)
  return function(x1,y1,x2,y2)
    g.push("all")
    g.draw(tile,quad,0,0)
    if path then
      for width=94,14,-8 do
        g.setColor(0.61,0.46,0.31,0.09)
        g.setLineWidth(width)
        g.line(path)
      end
    end
    if ribbon then
      g.setColor(1,1,1)
      g.draw(ribbon)
      ripples(river,y1,y2)
      crossings(river)
    end
    if batch then g.setColor(1,1,1) g.draw(batch) end
    if place.wild then land(place.wild,x1,y1,x2,y2) end
    for _,f in pairs(place.features) do if f.def == "carpet" or f.kind == "trap" then draws[f.kind](f) end end   -- flat things first
    for _,f in pairs(place.features) do if f.def ~= "carpet" and f.kind ~= "trap" then
      if f.kind == "rubble" and f.w and f.seen == false and not f.cleared and place.cells then masked(f,place,tiles[key]) else draws[f.kind](f) end
    end end
    for _,item in pairs(world.items) do
      if item.location == id then
        lying(item)
      end
    end
    people()
    g.pop()
  end
end

function F.release()
  for theme,tile in pairs(tiles) do
    tile:release()
    tiles[theme] = nil
  end
end
return F
