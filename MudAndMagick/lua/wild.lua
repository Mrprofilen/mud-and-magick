-- The land around the settlement: woods and rocks, more to gather, and animals that live there and come back in time.
-- Pure rules. The layout is made once for each world and saved. Everything stays clear of the ways that lead somewhere.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local I = require("includes/mud_and_magick/gear")
local W = require("includes/mud_and_magick/world")
local Sky = require("includes/mud_and_magick/sky")
local V = {home="mm:town",safe=640}   -- no animal comes closer to the middle of the settlement than this
local cell,floor,max,min,sqrt = G.cell,math.floor,math.max,math.min,math.sqrt
local away = 7200                     -- minutes until others take the place of animals that were killed
local groups = {   -- who lives there. most: how many at the most
  {id="pack1",role="wolf",least=1,most=2},{id="pack2",role="wolf",least=2,most=2},
  {id="herd1",role="deer",least=2,most=3},{id="herd2",role="deer",least=2,most=4},
}
V.groups = groups
local function apart(ax,ay,bx,by) return sqrt((ax-bx)^2+(ay-by)^2) end

--- Whether a place is within the settlement, where the fires keep animals away.
function V.haven(world,x,y)
  local place = world.locations[world.active]
  return world.active == V.home and place.founded == true and apart(x,y,place.size/2,place.size/2) < V.safe
end
--- Whether someone is one of the animals of the open country.
function V.beast(p) return p.band ~= nil and p.location == V.home and p.band:sub(1,8) == "mm:town/" end

-- ------------------------------------------------------------ the land
-- How far a point is from the stretch between two others.
local function beside(x,y,ax,ay,bx,by)
  local dx,dy = bx-ax,by-ay
  local t = max(0,min(1,((x-ax)*dx+(y-ay)*dy)/max(1,dx*dx+dy*dy)))
  return apart(x,y,ax+dx*t,ay+dy*t)
end

--- Woods, rocks and places to live, once for each world. Nothing that lies or stands there already is in the way.
function V.plant(world)
  local place = world.locations[V.home]
  if not place or not place.founded or place.wild then return end
  local rng = love.math.newRandomGenerator(world.seed,700)
  local function random(n) return rng:random(1,n) end
  local size,mid = place.size,place.size/2
  local wild = {trees={},rocks={},dens={},gone={}}
  local river,keep,ways = place.river,{},{}
  for _,f in pairs(place.features) do
    keep[#keep+1] = {f.x,f.y,f.w and 130 or 100}
    if f.kind == "stairs" or f.kind == "node" or f.kind == "chest" then ways[#ways+1] = {f.x,f.y} end
  end
  for _,list in ipairs({world.items,world.people}) do
    for _,t in pairs(list) do
      if t.location == V.home then
        keep[#keep+1] = {t.x,t.y,70}
        if t.targetx then keep[#keep+1] = {t.targetx,t.targety,70} end
      end
    end
  end
  local function clear(x,y,room)
    if x < 200 or y < 200 or x > size-200 or y > size-200 or apart(x,y,mid,mid) < V.safe+20 then return false end
    if math.abs(y-W.road(size,x)) < 95+room then return false end
    if river then
      if math.abs(x-G.riverX(river,y)) < river.half+45+room then return false end
      for _,c in ipairs(river.crossings) do if math.abs(y-c.y) < c.half+50+room and math.abs(x-G.riverX(river,y)) < 420 then return false end end
    end
    for _,k in ipairs(keep) do if apart(x,y,k[1],k[2]) < k[3]+room then return false end end
    for _,w in ipairs(ways) do if beside(x,y,mid,mid,w[1],w[2]) < 70+room then return false end end
    for _,t in ipairs(wild.trees) do if math.abs(t[1]-x) < 84+room and math.abs(t[2]-y) < 84+room then return false end end
    for _,r in ipairs(wild.rocks) do if math.abs(r[1]-x) < r[3]/2+70+room and math.abs(r[2]-y) < r[4]/2+70+room then return false end end
    return true
  end
  local function snap(v) return (floor(v/cell)+0.5)*cell end
  local function spot(least,most)
    local angle,far = random(6283)/1000,least+random(most-least)
    return mid+far*math.cos(angle),mid+far*math.sin(angle)
  end
  local function tree(x,y)
    x,y = snap(x),snap(y)
    if clear(x,y,0) then wild.trees[#wild.trees+1] = {x,y,random(4)} return true end
  end
  for _=1,34 do local x,y = spot(700,1300) tree(x,y) end
  local woods = {}
  for i=1,150 do
    if #woods == 20 then break end
    local x,y = spot(i <= 40 and 1250 or 1500,i <= 40 and 2000 or 3700)
    local free = clear(x,y,60)
    for _,w in ipairs(woods) do free = free and apart(x,y,w[1],w[2]) > 620 end
    if free then
      woods[#woods+1] = {x,y}
      keep[#keep+1] = {x,y,75}   -- a clearing in the middle
      for _=1,16+random(12) do
        local a,r = random(6283)/1000,110+random(300)
        tree(x+r*math.cos(a),y+r*math.sin(a))
      end
    end
  end
  for _=1,46 do
    local x,y = spot(720,3400)
    local w,h = (1+random(2))*cell,(1+random(2))*cell
    x,y = floor(x/cell)*cell+(w/cell%2)*cell/2,floor(y/cell)*cell+(h/cell%2)*cell/2
    if clear(x,y,h/2) then wild.rocks[#wild.rocks+1] = {x,y,w,h,random(1000)} end
  end
  -- The closest woods are where the animals live, not too close to any way in.
  table.sort(woods,function(a,b) return apart(a[1],a[2],mid,mid) < apart(b[1],b[2],mid,mid) end)
  for _,w in ipairs(woods) do
    local free = #wild.dens < 8
    for _,f in pairs(place.features) do free = free and (f.kind ~= "stairs" or apart(f.x,f.y,w[1],w[2]) > 650) end
    if free then wild.dens[#wild.dens+1] = {w[1],w[2]} end
  end
  local herbs = 0
  for i,w in ipairs(woods) do   -- the richer places are out here
    if herbs < 3 and i%2 == 0 then
      herbs = herbs+1
      place.features["wildherbs" .. herbs] = {kind="node",def="mm:herb",x=w[1]+40,y=w[2],left=9,full=9,done=0}
    elseif i == 1 or i == 3 then place.features["wildwood" .. i] = {kind="node",def="mm:wood",x=w[1]-40,y=w[2]+20,left=9,full=9,done=0} end
  end
  place.wild = wild
  W.reshape(place)
  V.tide(world,true)
end

-- ------------------------------------------------------------ those who live there
--- Animals live where they were, and others come some days after a group was killed. first: when the land is made.
function V.tide(world,first)
  local place = world.locations[V.home]
  local wild = place and place.wild
  if not wild or #wild.dens == 0 or not W.rules.foes then return end
  local alive,dead,last = {},{},{}
  for id,p in pairs(world.people) do
    if p.side == "foe" and V.beast(p) then
      if p.state == "dead" then
        dead[#dead+1] = id
        last[p.band] = max(last[p.band] or 0,p.death.clock or p.death.at or world.clock)
      elseif not p.owner then alive[p.band] = true end
    end
  end
  for i,g in ipairs(groups) do
    local band = V.home .. "/" .. g.id
    if alive[band] then wild.gone[g.id] = nil
    else
      wild.gone[g.id] = last[band] or wild.gone[g.id] or world.clock
      if first or world.clock-wild.gone[g.id] >= away then
        if V.settle(world,g,first and i or nil) then wild.gone[g.id] = nil end
      end
    end
  end
  for _,id in ipairs(dead) do   -- what is left of an animal is gone after as many days
    local p = world.people[id]
    if world.clock-(p.death.clock or p.death.at or 0) >= away then
      local bare = true
      for _,t in pairs(world.items) do if t.holder == id and D.items[t.def].value > 60 then bare = false end end
      if bare then
        for item,t in pairs(world.items) do if t.holder == id then world.items[item] = nil end end
        world.people[id] = nil
      end
    end
  end
end

--- A group moves in. n: the number of its den, or nil for one that nobody is close to.
function V.settle(world,g,n)
  local place = world.locations[V.home]
  local dens,rng = place.wild.dens,love.math.newRandomGenerator(world.seed,710+world.nextId%1e6)
  local function random(m) return rng:random(1,m) end
  local den = n and dens[(n-1)%#dens+1]
  if not den then
    local free = {}
    for _,d in ipairs(dens) do
      local far = true
      for _,p in pairs(world.people) do if p.location == V.home and p.state ~= "dead" and apart(p.x,p.y,d[1],d[2]) < 1000 then far = false end end
      if far then free[#free+1] = d end
    end
    if #free == 0 then return end
    den = free[random(#free)]
  end
  local grid,mid = W.grid(place),place.size/2
  -- By night wolves come this close to the settlement, always on their own side of it.
  local far = apart(den[1],den[2],mid,mid)
  local reach = 1010+random(140)
  local bx,by = mid+(den[1]-mid)/far*reach,mid+(den[2]-mid)/far*reach
  for i=1,g.least+random(g.most-g.least+1)-1 do
    local id = W.recruit(world,g.role,V.home,G.settle(grid,den[1]+i*34-50,den[2]+(i%2)*30))
    local p = world.people[id]
    p.band = V.home .. "/" .. g.id
    p.home = {x=p.x,y=p.y}
    if D.roles[g.role].nocturnal then
      local ex,ey = G.settle(grid,bx+i*30,by+(i%2)*26)
      p.beat = {x=ex,y=ey}
    end
  end
  V.turn(world)
  return true
end

--- Night animals are up at night and asleep by day. For everybody whom nobody is watching. See mind.lua for the others.
function V.turn(world)
  local dark = Sky.dark(world.clock)
  for _,p in pairs(world.people) do
    if p.beat and p.state == "up" and V.beast(p) and D.roles[p.role].nocturnal then p.stance = dark and "patrol" or "sleep" end
  end
end

--- Whether the record is what plant() makes.
function V.check(place,number,need)
  local wild = place.wild
  need(type(wild) == "table" and place.founded and type(wild.gone) == "table","Invalid land")
  for _,t in ipairs(wild.trees) do number(t[1],0,place.size,"tree") number(t[2],0,place.size,"tree") number(t[3],1,4,"tree") end
  for _,r in ipairs(wild.rocks) do
    number(r[1],0,place.size,"rock") number(r[2],0,place.size,"rock")
    number(r[3],cell,256,"rock") number(r[4],cell,256,"rock")
  end
  for _,d in ipairs(wild.dens) do number(d[1],0,place.size,"den") number(d[2],0,place.size,"den") end
  local known = {}
  for _,g in ipairs(groups) do known[g.id] = true end
  for id,at in pairs(wild.gone) do need(known[id],"Invalid land") number(at,0,1e12,"land") end
end
return V
