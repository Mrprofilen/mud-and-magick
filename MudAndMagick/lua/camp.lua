-- Time that passes on purpose: rest, waiting and gathering, and what everyone needs meanwhile. Pure rules.
-- The live battle spends a step at a time with X.live. A deliberate stop spends hours at once with X.rest, on a
-- copy of the world. Both use the same rules, so elapsed work, sleep and meals count once either way.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/nature")
local N = require("includes/mud_and_magick/mind")
local M = require("includes/mud_and_magick/craft")
local X = {together=240}   -- how close everyone has to be to camp as one
local max,min,floor,ceil,sqrt = math.max,math.min,math.floor,math.ceil,math.sqrt
local step = 5             -- minutes that a long stop is made of
local concussion,fracture = 720,4320   -- minutes to heal. Sleep counts double, and bones need a splint.

local function apart(ax,ay,bx,by) return sqrt((ax-bx)^2+(ay-by)^2) end
local function here(world) return world.locations[world.active] end

-- ------------------------------------------------------------ meals
--- Rations within the party and how many days they last.
function X.stores(world)
  local n,mouths = 0,0
  for _,id in ipairs(W.party(world)) do n,mouths = n+(P.kit(world,id).count["mm:ration"] or 0),mouths+1 end
  return n,n/max(1,mouths)
end

-- Everyone eats from their own pack first, then from whoever carries most.
local function eat(world,id,events)
  local from,most = id,P.kit(world,id).count["mm:ration"] or 0
  if most == 0 then
    for _,other in ipairs(W.party(world)) do
      local n = P.kit(world,other).count["mm:ration"] or 0
      if n > most then from,most = other,n end
    end
  end
  if most == 0 then return false end
  P.spend(world,from,"mm:ration")
  local p = world.people[id]
  p.meal = (world.clock-p.meal > 720 and world.clock or p.meal)+1440
  events[#events+1] = {type="ate",id=id,by=from}
  return true
end

--- Minutes awake until a broken bone or a ringing head has healed. Sleep counts double.
function X.mending(w) return w.mend or (w.kind == "fracture" and fracture*w.severity or concussion) end
--- Needs of one person over some minutes that have just passed. asleep: they slept through them.
function X.needs(world,id,minutes,asleep,events)
  local p = world.people[id]
  if p.state == "dead" or p.owner then return end
  local before = P.fatigue(p)
  p.tired = max(0,min(P.wearyMost,(p.tired or 0)+(asleep and -2 or K.times(p,"weary"))*minutes))
  -- Waiting and stairs can cross a threshold without a battle update before the save.
  if P.fatigue(p) > before then require("includes/mud_and_magick/magic").strain(world,id,events) end
  for i=#p.wounds,1,-1 do
    local w = p.wounds[i]
    if w.kind == "concussion" or w.kind == "fracture" and w.splint then
      w.mend = X.mending(w)-minutes*(asleep and 2 or 1)
      if w.mend <= 0 then
        table.remove(p.wounds,i)
        events[#events+1] = {type="knit",id=id,kind=w.kind,region=w.region}
      end
    end
  end
  if p.state == "up" and p.meal and world.clock >= p.meal and not eat(world,id,events) and world.clock-minutes < p.meal then
    events[#events+1] = {type="hungry",id=id}
  end
end

-- ------------------------------------------------------------ gathering
--- How many pieces of work one person does here in a minute.
function X.speed(world,id,node)
  local def,p = D.nodes[node.def],world.people[id]
  local rate = (1+(p.attributes[def.mind]-10)*0.03+Q.skill(p,"gathering")*0.006)*(def.veins and K.times(p,"veins") or 1)
  if def.tool and not X.tool(world,id,def.tool) then rate = rate/def.slow end
  return max(0.1,rate*(1-0.2*P.fatigue(p)))/def.minutes
end
function X.tool(world,id,def)
  for _,item in ipairs(I.carried(world,id)) do if world.items[item].def == def then return item end end
end
--- How many more pieces someone can carry.
function X.room(world,id,node)
  local def = D.items[node.def]
  return max(0,floor((I.capacity(world.people[id])*1.3-I.load(world,id))/def.weight+1e-6))
end

-- Pieces for each worker: faster hands get more, and nobody more than they can carry.
local function shares(world,node,workers,count)
  local list,left,rate = {},count,0
  for _,id in ipairs(workers) do rate = rate+X.speed(world,id,node) end
  for i,id in ipairs(workers) do
    list[i] = min(left,X.room(world,id,node),i == #workers and left or floor(count*X.speed(world,id,node)/rate+0.5))
    left = left-list[i]
  end
  for i,id in ipairs(workers) do
    local more = min(left,X.room(world,id,node)-list[i])
    list[i],left = list[i]+more,left-more
  end
  return list
end

--- What an order would mean: pieces, minutes until the last worker is done, and what limits it.
function X.estimate(world,node,workers,count)
  local room,minutes = 0,0
  for _,id in ipairs(workers) do room = room+X.room(world,id,node) end
  local n = min(count or node.left,node.left,room)
  local list = shares(world,node,workers,n)
  for i,id in ipairs(workers) do minutes = max(minutes,(list[i]-(i == 1 and list[1] > 0 and node.done or 0))/X.speed(world,id,node)) end
  local limit = n == node.left and "everything here" or n == room and "all they can carry" or nil
  return {count=n,minutes=ceil(minutes-1e-6),limit=limit,room=room,shares=list}
end

--- Give a gathering order to several people. A piece that somebody began earlier goes to the first of them.
function X.assign(world,key,workers,count)
  local node = here(world).features[key]
  if not node or node.kind ~= "node" or node.left < 1 then error("There is nothing left to gather here",0) end
  for _,id in ipairs(workers) do X.quit(world,id) end
  local plan = X.estimate(world,node,workers,count)
  if plan.count < 1 then error("Nobody can carry any more",0) end
  for i,id in ipairs(workers) do
    if plan.shares[i] > 0 then
      world.people[id].job = {node=key,count=plan.shares[i],done=node.done}
      node.done = 0
    end
  end
  return plan
end
--- Stop working. What was begun stays at the place for whoever comes next.
function X.quit(world,id)
  local p = world.people[id]
  if p.job and not p.job.node then M.quit(world,p) end
  local node = p.job and p.job.node and world.locations[p.location].features[p.job.node]
  if node and node.kind == "node" and node.left > 0 then node.done = min(0.99,max(node.done,p.job.done)) end
  p.job = nil
end

--- One worker works for some minutes. Every finished piece leaves the place and enters the pack in one change.
function X.work(world,id,minutes,events)
  local p = world.people[id]
  local job = p.job
  if not job then return end
  local node = job.node and here(world).features[job.node]
  local function stop(why)
    local what = M.label(world,job)
    X.quit(world,id)
    events[#events+1] = {type="worked",id=id,why=why,what=what,def=node and node.def or nil}
  end
  if not job.node then
    local over,why = M.work(world,id,minutes,events)
    return over and stop(why) or nil
  end
  if not node or node.left < 1 then return stop("there is nothing left to gather") end
  if X.room(world,id,node) < 1 then return stop("their pack is full") end
  job.done = job.done+minutes*X.speed(world,id,node)
  while job.done >= 1-1e-9 do
    if node.left == node.full then node.since = world.clock end
    job.done,node.left,job.count = max(0,job.done-1),node.left-1,job.count-1
    I.give(world,id,node.def,1)
    Q.practice(world,id,"gathering",0.8)
    events[#events+1] = {type="gathered",id=id,def=node.def}
    if node.left < 1 then node.done = 0 return stop(job.count > 0 and "there is nothing left to gather" or nil) end
    if job.count < 1 then return stop() end
    if X.room(world,id,node) < 1 then return stop("their pack is full") end
  end
end

--- Fallen branches around the settlement, for firewood and shafts.
function X.thicket(world)
  local place = world.locations["mm:town"]
  local grid,mid = W.grid(place),place.size/2
  for i,h in ipairs(D.camp.wood) do
    if not place.features["wood" .. i] then
      local x,y = G.settle(grid,mid+h[1],mid+h[2])
      place.features["wood" .. i] = {kind="node",def="mm:wood",x=x,y=y,left=h[3],full=h[3],done=0}
    end
  end
end

--- Living things grow back while the calendar runs.
function X.regrow(world)
  for _,place in pairs(world.locations) do
    for _,f in pairs(place.features) do
      local every = f.kind == "node" and D.nodes[f.def].regrow
      while every and f.left < f.full and world.clock-(f.since or world.clock) >= every do
        f.left,f.since = f.left+1,f.since+every
      end
    end
  end
end

--- Veins of ore in the walls of a mine, once per level. random(n) gives 1..n.
--- place: a floor that is not in the world yet.
function X.prospect(world,id,random,x,y,place)
  place = place or world.locations[id]
  if place.veins or not place.cells then return end
  place.veins = true
  local grid = W.routes(place)
  local n,far,queue = grid.n,G.flood(grid,x,y)
  for i=1,2 do
    for _=1,60 do
      local c = queue[random(#queue)]
      local cx,cy = G.centre(grid,c)
      local free = far[c] > 600 and (grid.solid[c-n] or grid.solid[c-1] or grid.solid[c+1])
      for _,f in pairs(place.features) do if apart(f.x,f.y,cx,cy) < 110 then free = false end end
      if free then
        local size = 5+random(5)
        place.features["vein" .. i] = {kind="node",def="mm:ore",x=cx,y=cy,left=size,full=size,done=0}
        break
      end
    end
  end
end

-- ------------------------------------------------------------ while time runs
local function ticked(clock,minutes,every) return floor(clock/every) ~= floor((clock-minutes)/every) end

--- Minutes that have just passed with everyone awake. A battle step and a walk through stairs use this.
function X.live(world,minutes,events)
  for _,id in ipairs(W.party(world)) do X.needs(world,id,minutes,false,events) end
  if ticked(world.clock,minutes,10) then
    X.regrow(world)
    if world.active == "mm:town" then require("includes/mud_and_magick/town").tide(world) end
  end
end

-- ------------------------------------------------------------ camp
--- Bandages, splints and steady hands before anyone lies down. The best medic does it.
local function care(world,events)
  local medic,best
  for _,id in ipairs(W.party(world,true)) do
    local n = Q.skill(world.people[id],"medicine")+world.people[id].attributes.WIS*0.5
    if not best or n > best then medic,best = id,n end
  end
  if not medic then return end
  for _,id in ipairs(W.party(world)) do P.lower(world,id) end
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    for _=1,4 do
      local by = medic
      if (P.kit(world,medic).count["mm:bandage"] or 0) == 0 then   -- someone else may have the bandages
        for _,other in ipairs(W.party(world,true)) do if P.kit(world,other).count["mm:bandage"] then by = other end end
      end
      if P.needsCare(p) then P.tend(world,by,id,events) end
    end
    if p.poison and not P.needsCare(p) then P.tend(world,medic,id,events) end   -- with an antidote, if there is one
    for _,w in ipairs(p.wounds) do
      if w.kind == "fracture" and not w.splint then
        for _,other in ipairs(W.party(world)) do
          if not w.splint and P.spend(world,other,"mm:splint") then
            w.splint = true
            Q.practice(world,medic,"medicine",2)
            events[#events+1] = {type="splinted",id=id,by=medic,region=w.region}
          end
        end
      end
    end
  end
  return medic
end

-- Someone with a hand for it looks after everybody's gear by the fire. It takes the edge off ordinary wear. What is
-- badly worn or broken still needs a smith.
local function upkeep(world,events)
  local by,best
  for _,id in ipairs(W.party(world,true)) do
    local p = world.people[id]
    local n = Q.skill(p,"crafting")*0.3+(p.attributes.INT-10)*0.5+3
    if not best or n > best then by,best = id,n end
  end
  if not by or best < 1 or world.rules.durability == "off" then return end
  local mended = 0
  for _,id in ipairs(W.party(world)) do
    for _,item in ipairs(I.carried(world,id)) do
      local t = world.items[item]
      if t.slot and t.wear and t.wear > 10 and t.wear <= 60 then
        t.wear,mended = max(10,t.wear-min(12,best)),mended+1
      end
    end
  end
  if mended == 0 then return end
  Q.practice(world,by,"crafting",min(3,0.6*mended))
  events[#events+1] = {type="mended_gear",id=by,count=mended}
end

--- Why the party cannot stop here now, or nil. Enemies in view are the caller's business.
function X.refusal(world,by)
  local p = world.people[by]
  for _,id in ipairs(W.party(world)) do
    local o = world.people[id]
    if apart(o.x,o.y,p.x,p.y) > X.together then return o.name .. " is too far away" end
  end
end

--- Who is on watch in which part of the night. The sharpest eyes take the darkest hours.
--- watch: true for everybody, false for nobody, or a list of those who do.
function X.watches(world,watch)
  local list = W.party(world,true)
  if not watch or #list < 2 then return {} end
  if type(watch) == "table" then
    local chosen = {}
    for _,id in ipairs(watch) do chosen[id] = true end
    for i=#list,1,-1 do if not chosen[list[i]] then table.remove(list,i) end end
  end
  table.sort(list,function(a,b)
    local x,y = world.people[a].attributes.PER,world.people[b].attributes.PER
    return x < y or x == y and a < b
  end)
  return list
end

-- How likely each inhabitant is to find a camp at (x, y) in one hour, and the way they would come. A closed door
-- stops everyone who does not open doors. Nobody comes without a way.
local function threats(world,x,y)
  local place,list = here(world),{}
  local foes = {}
  for id,p in pairs(world.people) do
    if p.side == "foe" and p.location == world.active and p.state == "up" and not p.owner and p.home and not N.role(p).prey then foes[#foes+1] = id end
  end
  if #foes == 0 or require("includes/mud_and_magick/wild").haven(world,x,y) then return list end
  table.sort(foes)
  local grid,ways = W.grid(place),{[true]=G.flood(W.routes(place),x,y),[false]=G.flood(W.grid(place),x,y)}
  -- Whoever opens doors takes any other way before breaking open one with a wedge.
  local firm
  for _,f in pairs(place.features) do firm = firm or f.wedged end
  firm = firm and G.build(place,true,true)
  local broken = ways[true]
  if firm then ways[true] = G.flood(firm,x,y) end
  local noise = G.sound(grid,x,y,500)
  for _,id in ipairs(foes) do
    local p = world.people[id]
    local able = N.role(p).wits >= 2
    local far = ways[able]
    local d,forced = far[G.at(grid,p.x,p.y)],nil
    if not d and able and firm then far,forced = broken,true d = far[G.at(grid,p.x,p.y)] end
    if d and d > 0 then
      local asleep,rate = p.stance == "sleep",d < 1500 and 2 or 1
      if (noise[G.at(grid,p.x,p.y)] or 1e9) <= N.earshot(p,260,asleep) then rate = 45 end   -- voices and a fire
      if asleep and rate < 45 then rate = 0 end
      if p.stance == "patrol" and p.beat then
        rate = 4
        local px,py = p.x,p.y
        for _,q in ipairs((G.path(able and W.routes(place) or grid,nil,p.x,p.y,p.beat.x,p.beat.y))) do
          for s=0,1,0.1 do
            local qx,qy = px+(q[1]-px)*s,py+(q[2]-py)*s
            local near = far[G.at(grid,qx,qy)] or 1e9
            if apart(qx,qy,x,y) < 380 and not G.trace(grid,qx,qy,x,y) then rate = 70   -- their round passes in sight
            elseif near < 700 then rate = max(rate,16) end
          end
          px,py = q[1],q[2]
        end
      end
      if rate > 0 then list[#list+1] = {id=id,rate=forced and rate/2 or rate,forced=forced,grid=able and (not forced and firm or W.routes(place)) or grid} end
    end
  end
  return list
end
X.threats = threats

-- Someone walks up to the camp until gap pixels of the way are left. Doors on their way stay open behind them. Breaking
-- open a wedged one wakes everybody, so they get no further than that. grid: the ways they take.
local function approach(world,id,x,y,gap,grid)
  local place,p = here(world),world.people[id]
  local points = G.path(grid,nil,p.x,p.y,x,y)
  local total,px,py = 0,p.x,p.y
  for _,q in ipairs(points) do total,px,py = total+apart(px,py,q[1],q[2]),q[1],q[2] end
  local go = total-gap
  px,py = p.x,p.y
  for _,q in ipairs(points) do
    if go <= 0 then break end
    local length = apart(px,py,q[1],q[2])
    local share = min(1,go/max(1,length))
    local nx,ny = px+(q[1]-px)*share,py+(q[2]-py)*share
    -- A straight stretch can cross several doors. Open them in walking order.
    while true do
      local current = W.grid(place)
      local wall = G.trace(current,px,py,nx,ny)
      local name = wall and current.owner[wall]
      local f = name and place.features[name]
      if not f or f.kind ~= "door" or f.open then break end
      if f.wedged then
        f.wedged,f.open,go,nx,ny = nil,true,0,f.x,f.y
        W.reshape(place)
        break
      end
      W.use(world,"door",name)
    end
    px,py,go = nx,ny,go-length
  end
  p.x,p.y = G.settle(W.grid(place),px,py)
  p.targetx,p.targety,p.stance = p.x,p.y,p.stance ~= "sleep" and p.stance or nil
  p.facing = math.atan2(p.x-x,y-p.y)
end

-- Something that lives elsewhere wanders in by the stairs, if there is an open way from there.
local function wanderer(world,x,y)
  local place = here(world)
  local far = G.flood(W.grid(place),x,y)
  for _,name in ipairs({"down","up"}) do
    local s = place.features[name]
    local cell = s and s.kind == "stairs" and G.at(W.grid(place),s.x,s.y)
    if cell and far[cell] and far[cell] > 500 then
      local band = world.active .. "/wandering" .. world.nextId
      if place.generator >= 3 then return require("includes/mud_and_magick/deep").strays(world,s.x-14,s.y+50,band) end
      local kind = P.dice(world,2) == 1 and "rat" or "wolf"
      local ids = {}
      for i=1,kind == "rat" and 2 or 1 do
        local sx,sy = G.settle(W.grid(place),s.x+i*26-40,s.y+50)
        ids[i] = W.recruit(world,kind,world.active,sx,sy,band)
      end
      return ids
    end
  end
end

--- Spend up to plan.minutes at once. plan: minutes, by (whose place), kind ("camp", "wait" or "inn"), watch
--- (who shares the night, see X.watches), alarm (alarm bells around the camp), quiet (nothing can find them), untilDone (stop when the gathering is finished).
--- Changes world, so give it a copy. Returns what happened: minutes, slept and healed for each person, events,
--- and attack when it was cut short: by, warning ("early", "late" or "none"), asleep and wandering.
function X.rest(world,plan)
  local why = plan.kind ~= "inn" and X.refusal(world,plan.by)
  if why then error(why,0) end
  local events,place,camp = {},here(world),world.people[plan.by]
  if plan.worker and camp.job and camp.job.cut then
    local body = M.site(world,camp)
    if not body or apart(camp.x,camp.y,body.x,body.y) > 60 then error("Move closer to the carcass, or click Start to walk there",0) end
  end
  local x,y = camp.x,camp.y
  local party = W.party(world)
  world.unrest = nil
  local bells
  for _,id in ipairs(party) do if plan.alarm and P.kit(world,id).count["mm:alarm"] then bells = id end end
  local report = {minutes=0,planned=plan.minutes,slept={},watched={},before={},events=events}
  for _,id in ipairs(party) do report.slept[id],report.watched[id],report.before[id] = 0,0,world.people[id].health end
  local medic = plan.kind ~= "wait" and care(world,events)
  local skill = medic and Q.skill(world.people[medic],"medicine") or 0
  if plan.kind ~= "wait" then for _,id in ipairs(party) do P.release(world,id,events) end end   -- nobody concentrates asleep
  local rota = plan.kind == "camp" and X.watches(world,plan.watch) or {}
  local danger = not plan.quiet and plan.kind ~= "inn"
  -- Everyone on this level shares the clock, including casualties and spirits left on guard.
  local others = {}
  for id,p in pairs(world.people) do
    if p.location == world.active and p.state ~= "dead" and (p.side == "foe" or p.owner) then
      others[#others+1] = id
    end
  end
  table.sort(others)
  local list
  while report.minutes < plan.minutes do
    local part = min(step,plan.minutes-report.minutes)
    local awake = #rota > 0 and rota[min(#rota,floor(report.minutes/plan.minutes*#rota)+1)] or nil
    if awake and world.people[awake].state ~= "up" then awake = nil end
    world.clock = world.clock+part
    report.minutes = report.minutes+part
    local asleep,busy = {},false
    for _,id in ipairs(party) do
      local p = world.people[id]
      if p.state ~= "dead" then
        local site = p.job and (M.site(world,p) or p)   -- if it is gone they notice when they go on
        local working = plan.kind ~= "inn" and p.state == "up" and site and (site == true or apart(p.x,p.y,site.x,site.y) <= 60)
        local sleeps = plan.kind ~= "wait" and not working and id ~= awake
        if working then X.work(world,id,part,events) busy = busy or p.job ~= nil end
        X.needs(world,id,part,sleeps,events)
        local mending = P.mendingTime(p,part/W.pace)
        P.tick(world,id,part/W.pace,1,events)
        if p.state == "up" then   -- awake only what comes back by itself, up to half. Sleep goes beyond that.
          local hungry = P.hunger(world,p)
          local rate = (1+skill/150)*(plan.kind == "inn" and 1.5 or 1)*(hungry == 2 and 0 or hungry == 1 and 0.5 or 1)
          P.mend(world,id,mending,sleeps and P.maxHealth(p)*part/720*rate or 0)
          if sleeps then P.dream(p,part) end
        end
        if sleeps then report.slept[id],asleep[#asleep+1] = report.slept[id]+part,id end
        if id == awake and p.state == "up" then report.watched[id] = report.watched[id]+part end
      end
    end
    if ticked(world.clock,part,10) then
      X.regrow(world)
      if world.active == "mm:town" then
        require("includes/mud_and_magick/town").tide(world)
        require("includes/mud_and_magick/wild").turn(world)
        list = nil   -- night and day change who is about
      end
    end
    for _,id in ipairs(others) do
      local p = world.people[id]
      local before = p.state
      P.tick(world,id,part/W.pace,1,events)
      if p.state ~= before then
        list = nil -- the next threat check needs the new set of standing inhabitants
        if before == "up" and not p.owner then W.defeat(world,id) end
      end
    end
    W.recover(world,world.active,part)
    if report.minutes == 10 then W.disperse(world,world.active,x,y) end
    if #W.party(world,true) == 0 then break end
    if danger and report.minutes >= 10 then
      list = list or threats(world,x,y)
      local found,wandering
      for _,t in ipairs(list) do if not found and P.chance(world,t.rate*part/60) then found = t end end
      if not found and world.rules.wandering ~= false and W.rules.foes and place.cells and P.chance(world,3*part/60) then
        local ids = wanderer(world,x,y)
        if ids then found,wandering = {id=ids[1],grid=W.grid(place)},true end
      end
      if found then
        local eyes = awake and world.people[awake]
        if eyes and eyes.state ~= "up" then eyes = nil end
        local sharp = plan.kind == "wait" or eyes and P.chance(world,max(15,min(95,75+(eyes.attributes.PER-10)*4-20*P.fatigue(eyes))))
        local rung = bells and not sharp and not found.forced
        if rung then sharp = P.chance(world,70) end
        local warning = (sharp or found.forced) and "early" or (eyes or rung) and "late" or "none"
        local gap = found.forced and 0 or warning == "early" and 420 or warning == "late" and 210 or 110
        local first,by = world.people[found.id],{}
        for id,p in pairs(world.people) do
          if p.side == "foe" and p.state == "up" and p.location == world.active and p.band == first.band and p.stance ~= "sleep"
              and apart(p.x,p.y,first.x,first.y) < 500 then by[#by+1] = id end
        end
        if #by == 0 then by[1] = found.id end
        table.sort(by)
        for i,id in ipairs(by) do
          approach(world,id,x,y,gap+(i-1)*36,found.grid)
          if found.forced and i == 1 then gap = apart(world.people[id].x,world.people[id].y,x,y) end   -- the others are behind the first at the door
        end
        if rung then P.spend(world,bells,"mm:alarm") end   -- torn down
        report.attack = {by=by,warning=warning,asleep=asleep,wandering=wandering,bells=rung,forced=found.forced}
        if plan.minutes-report.minutes >= 5 and not plan.untilDone then
          world.unrest = {minutes=plan.minutes-report.minutes,clock=world.clock,location=world.active}
        end
        break
      end
    end
    if plan.untilDone and (not busy or plan.worker and not world.people[plan.worker].job) then break end
  end
  if plan.kind == "camp" and not report.attack and report.minutes >= 240 then upkeep(world,events) end
  if world.active == "mm:town" then require("includes/mud_and_magick/wild").tide(world) end
  W.sweep(world)
  W.succeed(world)
  return report
end

--- One line about a stop for the player.
function X.tell(world,report,kind)
  local parts,ate,made,hungry = {},0,{},false
  local spoiled,stripped = 0,0
  for _,e in ipairs(report.events) do
    local p = world.people[e.id]
    if e.type == "ate" then ate = ate+1
    elseif e.type == "gathered" then made[e.def] = (made[e.def] or 0)+1
    elseif e.type == "made" then made[e.def] = (made[e.def] or 0)+e.count
    elseif e.type == "spoiled" then spoiled = spoiled+1
    elseif e.type == "stripped" then
      stripped = stripped+1
      for _,row in ipairs(e.got) do if row[2] > 0 then made[row[1]] = (made[row[1]] or 0)+row[2] end end
    elseif e.type == "patched" and e.last then parts[#parts+1] = p.name .. " repaired the " .. e.title:lower()
    elseif e.type == "cut" then
      if e.whole then made[e.def] = (made[e.def] or 0)+1 else parts[#parts+1] = "the " .. D.items[e.def].title:lower() .. " was ruined" end
    elseif e.type == "worked" and e.why then parts[#parts+1] = p.name .. " stopped " .. (e.what or "working") .. " because " .. e.why
    elseif e.type == "hungry" then hungry = true
    elseif e.type == "strained" then parts[#parts+1] = p.name .. " got too tired, so " .. D.abilities[e.ability].title .. " ended"
    elseif e.type == "mended_gear" then parts[#parts+1] = p.name .. " repaired some of your equipment"
    elseif e.type == "cured" and e.by then parts[#parts+1] = p.name .. " was cured of poison"
    elseif e.type == "splinted" then parts[#parts+1] = p.name .. " got a splint"
    elseif e.type == "knit" then parts[#parts+1] = p.name .. "'s " .. P.describe({kind=e.kind,region=e.region,severity=1}) .. " has healed"
    elseif e.type == "death" then parts[#parts+1] = p.name .. " died of " .. e.cause end
  end
  if stripped > 0 then table.insert(parts,1,stripped .. (stripped == 1 and " item" or " items") .. " taken apart") end
  if spoiled > 0 then table.insert(parts,1,spoiled .. (spoiled == 1 and " batch" or " batches") .. " failed") end
  local kinds = {}
  for def in pairs(made) do kinds[#kinds+1] = def end
  table.sort(kinds,function(a,b) return a > b end)
  for _,def in ipairs(kinds) do table.insert(parts,1,made[def] .. " " .. D.items[def].title:lower()) end
  if ate > 0 then parts[#parts+1] = ate .. (ate == 1 and " ration eaten" or " rations eaten") end
  if hungry then parts[#parts+1] = "you ran out of rations" end
  local time = report.minutes >= 60 and string.format("%dh %02dm",floor(report.minutes/60),report.minutes%60) or report.minutes .. " minutes"
  local text = report.attack and (kind == "wait" and "You were interrupted after " or "Your rest was interrupted after ") .. time or (kind == "wait" and "Waited " or "Rested ") .. time
  return text .. (#parts > 0 and ". " .. table.concat(parts,", ") or "")
end
return X
