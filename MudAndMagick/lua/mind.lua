-- How inhabitants notice, warn each other, fight, lose heart and recover. Used by the live battle, but it touches
-- no host objects itself. What is decided here lasts only while the map is open. Homes, sleep, nerve and what a
-- commander has already done belong to the person record.
--
-- States: sleep, calm, wary (heard or glimpsed something), hunt, search, flee, rest, run (fetching help).
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local Ranks = require("includes/mud_and_magick/ranks")
local Sky = require("includes/mud_and_magick/sky")
local Wild = require("includes/mud_and_magick/wild")
local N = {}
local line,ranked   -- guards in formation, see below
local max,min,sqrt = math.max,math.min,math.sqrt
local sight,shout,howl,horn = 400,340,480,1900   -- pixels. Sound follows corridors, see G.sound.
local held = 75    -- an enemy this close to a fighter of the company does not drive an archer or caster behind them back
local brave = 10   -- courage below this makes someone run

local function apart(ax,ay,bx,by) return sqrt((ax-bx)^2+(ay-by)^2) end
local function whim(n) return love.math.random(n) end   -- idle choices are not part of the saved dice
local instinct = {title="Creature",wits=0,nerve=999,tactic="melee"}
function N.role(p) return D.roles[p.role] or instinct end

function N.new(p) return {state=p.stance == "sleep" and "sleep" or "calm",alert=0,role=N.role(p),clock=0} end
-- What an onlooker would say about them.
local words = {sleep="asleep",wary="suspicious",hunt="hostile",search="searching",flee="running away",rest="resting",run="going for help"}
function N.word(a) return a.mind and words[a.mind.state] or "unaware" end
function N.unaware(a) return a.mind ~= nil and (a.mind.state == "calm" or a.mind.state == "sleep") end

-- ------------------------------------------------------------ rules without a map
--- How fast someone fills up with certainty while another is in clear view: 1 means sure after a second.
--- ahead: cosine between where they look and where the other is. glow: what is left of the distance, for light and
--- for sneaking, see sky.lua.
function N.exposure(p,distance,ahead,wary,glow)
  local species = D.species[p.species]
  local range = sight*(1+(p.attributes.PER-10)*0.03)*(species and species.sight or 1)*(glow or 1)
  if distance > range then return 0 end
  local cone = ahead > 0.1 and 1 or distance < 90 and 0.5 or 0   -- behind the back only what is really close
  return cone*(0.5+3*(1-distance/range)^1.5)*(wary and 2 or 1)
end

--- Will to go on. facts: health (share), lost (share of the group that is out), with and against (people near),
--- leader: true while a commander is near, false once the commander has fallen.
function N.courage(p,facts)
  local n = p.nerve-40*facts.lost-7*max(0,facts.against-facts.with)+4*min(3,max(0,facts.with-facts.against))
  if facts.health < 0.5 then n = n-(0.5-facts.health)*80 end
  if facts.leader == true then n = n+12 elseif facts.leader == false then n = n-20 end
  return n+15*(p.fled or 0)   -- nobody runs for ever
end

--- What a commander does next: "horn", "withdraw", "stand" or nil. Each happens once and is remembered.
function N.phase(p)
  if not p.boss then return end
  local share = p.health/P.maxHealth(p)
  if share <= 0.7 and not p.boss.called then return "horn" end
  local proud = D.roles[p.role] and D.roles[p.role].proud   -- never leaves the hall
  if share <= 0.35 and not p.boss.withdrew and not proud then return "withdraw" end
  if share <= 0.35 and (p.boss.withdrew or proud) and not p.boss.stand and p.health > 0 then return "stand" end
end

-- ------------------------------------------------------------ becoming aware
local function show(self,a,text,r,g,b) if self.scene:shown(a.d.x,a.d.y) then self:float(a.id,text,r,g,b,1.5) end end
local function tell(self,a,text) if self.scene:shown(a.d.x,a.d.y) then self.hooks.say(a.p.name .. " " .. text) end end

-- Someone of the same side who has not joined in yet, the closest first.
local function comrade(self,a)
  local best,distance
  for _,o in ipairs(self.actors) do
    if o ~= a and o.mind and o.p.band ~= a.p.band and N.role(o.p).side == a.mind.role.side and (o.mind.state == "calm" or o.mind.state == "sleep" or o.mind.state == "wary") then
      local d = apart(a.d.x,a.d.y,o.d.x,o.d.y)
      if not best or d < distance then best,distance = o,d end
    end
  end
  return best
end

--- They know someone is at (x, y). own: noticed first-hand, so they warn the others.
function N.rouse(self,a,x,y,own)
  local m = a.mind
  m.last,m.alert = {x,y},1
  if m.state == "flee" or m.state == "run" or m.state == "hunt" then return end
  m.state,m.tried,a.p.stance = "hunt",0,a.p.stance ~= "sleep" and a.p.stance or nil
  a.scan,a.d.mm_blocked,m.after = 0,nil,true
  show(self,a,"!",1,0.35,0.25)
  if not own then return end
  if m.role.tactic == "runner" then
    local help = comrade(self,a)
    if help then
      m.state,m.errand,a.repath,a.d.mm_route = "run",help.id,0,nil
      tell(self,a,"runs for help")
      return
    end
  end
  if m.role.wits >= 1 then m.call = 0.3+whim(30)/100 end
end

local function suspect(self,a,x,y)
  local m = a.mind
  if m.state ~= "calm" and m.state ~= "wary" and m.state ~= "search" then return end
  if m.state ~= "wary" then show(self,a,"?",1,0.9,0.4) end
  m.state,m.at,m.wait,m.alert = "wary",{x,y},0.6,max(m.alert,0.45)
end

--- Something changed that can be seen, like a torch that goes out. Whoever looks that way comes to see why.
function N.glimpse(self,x,y,range)
  for _,a in ipairs(self.actors) do
    local d = a.mind and apart(a.d.x,a.d.y,x,y)
    if d and d <= range and a.mind.role.wits >= 1 and a.mind.state == "calm" and not a.p.owner
        and (x-a.d.x)*-math.sin(a.d.rotation)+(y-a.d.y)*math.cos(a.d.rotation) > 0 and self.scene:clearLine(a.d.x,a.d.y,x,y) then suspect(self,a,x,y) end
  end
end

--- How far away someone can be and still hear a sound of this radius in the open.
function N.earshot(p,radius,asleep)
  local species = D.species[p.species]
  return radius*(species and species.hearing or 1)*(1+(p.attributes.PER-10)*0.03)*(asleep and 0.5 or 1)
end

--- Something can be heard from (x, y). kind: step, noise (doors, spells), fight, call. by: who made it.
--- side: whose fight it is. Everyone within reach of the sound reacts in their own way.
function N.hear(self,x,y,radius,kind,by,side)
  local cost
  for _,a in ipairs(self.actors) do
    local m = a.mind
    if m and a ~= by and m.state ~= "flee" and m.state ~= "run" and (m.state ~= "hunt" or kind == "horn") then
      local reach = N.earshot(a.p,radius,m.state == "sleep")
      if apart(x,y,a.d.x,a.d.y) <= reach then
        cost = cost or G.sound(self.scene:grid(),x,y,radius*1.7)
        if (cost[G.at(self.scene:grid(),a.d.x,a.d.y)] or 1e9) <= reach then
          local same = side ~= nil and m.role.side == side
          if kind == "call" or kind == "horn" then
            if same then
              local at = by.mind.last or {x,y}
              N.rouse(self,a,at[1],at[2],false)
              if kind == "horn" then m.last = {x,y} end   -- gather round the commander first
            end
          elseif kind == "fight" and same and m.role.wits >= 1 then N.rouse(self,a,x,y,false)
          elseif m.state == "sleep" then
            m.state,a.p.stance = "calm",nil
            suspect(self,a,x,y)
          elseif kind ~= "fight" or m.role.wits >= 2 then suspect(self,a,x,y) end
        end
      end
    end
  end
end

--- Whom to go for among those in sight. Everyone prefers what is close. The rest depends on wits and trade.
local function choose(self,a)
  local best,least
  local range = sight*1.15*(1+(a.p.attributes.PER-10)*0.03)
  local beast = Wild.beast(a.p)
  for _,o in ipairs(self.actors) do
    if not o.mind and not (beast and Wild.haven(self.world,o.d.x,o.d.y)) then
      local d = apart(a.d.x,a.d.y,o.d.x,o.d.y)
      if d <= range*max(0.4,o.shine or 1) and self:sees(a,o.id) then
        local n = d+20
        if o.id == a.target or o.id == a.found then n = n*0.7 end
        if a.mind.role.wits >= 1 and o.p.health < P.maxHealth(o.p)*0.4 then n = n*0.8 end
        local tactic = a.mind.role.tactic
        if (tactic == "skirmish" or tactic == "archer") and (o.weapon.range or o.stats.maxMana > 0) then n = n*0.65 end
        if tactic == "pack" then for _,f in ipairs(self.actors) do if f ~= o and not f.mind and apart(f.d.x,f.d.y,o.d.x,o.d.y) < 90 then n = n+40 end end end
        if a.mind.role.wits >= 2 and o.p.owner then n = n*1.3 end
        if not best or n < least then best,least = o.id,n end
      end
    end
  end
  return best
end

-- ------------------------------------------------------------ losing heart
-- Somewhere on this level that is away from the party, with friends if possible, and that can be reached without
-- pushing past anyone. Standing in the only way out therefore stops an escape.
local function refuge(self,a)
  local world,place = self.world,self.scene.place
  local grid = a.d.mm_doors and W.routes(place) or self.scene:grid()
  local spots,enemies = {},{}
  for _,o in ipairs(self.actors) do if not o.mind then enemies[#enemies+1] = o.d end end
  local function offer(x,y,bonus)
    if apart(x,y,a.d.x,a.d.y) < 220 then return end
    for _,s in ipairs(spots) do if apart(s[1],s[2],x,y) < 90 then s[3] = max(s[3],bonus) return end end
    for _,e in ipairs(enemies) do if apart(e.x,e.y,x,y) < 240 then return end end
    spots[#spots+1] = {x,y,bonus}
  end
  if Wild.beast(a.p) then   -- back into the woods, never to where people live
    for _,q in ipairs({a.p.home,a.p.beat}) do if apart(q.x,q.y,a.d.x,a.d.y) >= 220 then return q.x,q.y end end
    return
  end
  for _,o in ipairs(self.actors) do if o.mind and o ~= a and o.mind.role.side == a.mind.role.side then offer(o.d.x,o.d.y,400) end end
  if a.p.home then offer(a.p.home.x,a.p.home.y,100) end
  for _,f in pairs(place.features) do
    if f.kind == "stairs" or f.kind == "torch" or f.kind == "chest" then offer(f.x,f.y+(f.kind == "torch" and 40 or 60),0) end
  end
  table.sort(spots,function(m,n) return apart(m[1],m[2],a.d.x,a.d.y)-m[3] < apart(n[1],n[2],a.d.x,a.d.y)-n[3] end)
  for i=1,min(6,#spots) do
    local x,y = G.settle(grid,spots[i][1],spots[i][2])
    local points,arrives = G.path(grid,nil,a.d.x,a.d.y,x,y)
    if arrives then
      local free,walked,px,py = true,0,a.d.x,a.d.y
      for _,q in ipairs(points) do
        local length = max(1,apart(px,py,q[1],q[2]))
        for s=0,length,16 do
          local sx,sy = px+(q[1]-px)*s/length,py+(q[2]-py)*s/length
          if walked+s > 24 and walked+s < 520 then
            for _,e in ipairs(enemies) do if apart(e.x,e.y,sx,sy) < 38 then free = false end end
          end
        end
        walked,px,py = walked+length,q[1],q[2]
      end
      if free then return x,y end
    end
  end
end

--- Run, if there is a way. Returns false when cornered. That gives the courage of despair for a while.
function N.flee(self,a)
  local m = a.mind
  local x,y = refuge(self,a)
  if not x then
    m.cornered = 5
    return false
  end
  m.state,m.refuge,m.check,m.watch = "flee",{x,y},nil,0.5
  if a.phase == "windup" or a.phase == "cast" then a.phase = nil end
  a.target,a.found,a.d.mm_blocked = nil,nil,nil
  a.repath,a.d.mm_route = 0,nil   -- the old route led to the opponent
  show(self,a,"flees",1,0.9,0.4)
  tell(self,a,a.p.boss and "withdraws" or "runs away")
  self:note({type="flees",id=a.id})
  return true
end

-- Game runs from whoever is closest, over open ground, and then grazes where it ends up.
local function bolt(self,a)
  local d,near,far = a.d,nil,nil
  for _,o in ipairs(self.actors) do
    if not o.mind then local n = apart(d.x,d.y,o.d.x,o.d.y) if not near or n < far then near,far = o,n end end
  end
  local away = near and math.atan2(d.y-near.d.y,d.x-near.d.x) or whim(628)/100
  local size = self.scene.place.size
  for _,turn in ipairs({0,0.5,-0.5,1,-1,1.6,-1.6}) do
    local x,y = d.x+430*math.cos(away+turn),d.y+430*math.sin(away+turn)
    if x > 80 and y > 80 and x < size-80 and y < size-80 and not Wild.haven(self.world,x,y) and G.fits(self.scene:grid(),x,y) then
      a.mind.state,a.mind.refuge,a.mind.watch,a.repath,d.mm_route = "flee",{x,y},9,0,nil
      return
    end
  end
  a.mind.state = "calm"
end

local function facts(self,a)
  local f = {health=a.p.health/P.maxHealth(a.p),with=1,against=0}
  local size,out = 0,0
  for id,p in pairs(self.world.people) do
    if p.side == "foe" and p.location == a.p.location and p.band == a.p.band then
      size = size+1
      if p.state ~= "up" then out = out+1 end
    end
    if p.boss and id ~= a.id and p.location == a.p.location and N.role(p).side == a.mind.role.side then
      if p.state == "up" then if apart(p.x,p.y,a.d.x,a.d.y) < 420 then f.leader = true end
      elseif a.mind.after then f.leader = false end
    end
  end
  for _,o in ipairs(self.actors) do
    if o ~= a and apart(o.d.x,o.d.y,a.d.x,a.d.y) < 320 then
      if o.mind then if o.mind.role.side == a.mind.role.side then f.with = f.with+1 end else f.against = f.against+1 end
    end
  end
  f.lost = out/max(1,size)
  return f
end
N.facts = facts

--- A few times per second: look around, judge the odds, choose a target.
function N.scan(self,a,dt)
  local m,d = a.mind,a.d
  m.clock = m.clock+dt
  if m.kited and m.kited > 0 then m.kited = max(0,m.kited-dt/6) end
  if m.cornered then m.cornered = m.cornered > dt and m.cornered-dt or nil end
  a.found = nil
  if m.state ~= "hunt" then a.slot,a.orders.line,a.tempo = nil,nil,nil end
  local nocturnal = m.role.nocturnal and a.p.beat and Wild.beast(a.p)   -- the open country: asleep by day, about by night
  local dark = nocturnal and Sky.dark(self.world.clock)
  if dark and m.state == "sleep" then m.state,a.p.stance = "calm","patrol" end
  if m.state == "sleep" or m.state == "flee" or m.state == "run" or self.fallen then return end
  if m.role.prey and m.state == "hunt" then return end
  if nocturnal and not dark and m.state == "calm" then
    a.p.stance = nil
    if apart(d.x,d.y,a.p.home.x,a.p.home.y) < 40 then m.state,a.p.stance = "sleep","sleep" return end
  end
  if m.state == "hunt" then
    a.found = choose(self,a)
    local l = a.found and line(self,a)
    a.slot = l and l.places and l.places[a.id] or nil
    a.orders.line,a.tempo = a.slot and true or nil,a.slot and l.pace or nil
    if a.found then local o = self.world.people[a.found] m.last,m.tried = {o.x,o.y},0 end
    if (m.check or a.found and m.clock > (m.judged or 0)+1) and not m.cornered and not a.p.boss then
      m.check,m.judged = nil,m.clock
      if N.courage(a.p,facts(self,a)) < brave then N.flee(self,a) end
    end
    return
  end
  local fx,fy = -math.sin(d.rotation),math.cos(d.rotation)
  local strongest,x,y = 0
  local beast = Wild.beast(a.p)
  for _,o in ipairs(self.actors) do
    if not o.mind and not (beast and Wild.haven(self.world,o.d.x,o.d.y)) then
      local dx,dy = o.d.x-d.x,o.d.y-d.y
      local distance = max(1,sqrt(dx*dx+dy*dy))
      local e = N.exposure(a.p,distance,(dx*fx+dy*fy)/distance,m.state ~= "calm" or m.after,o.glow)
      if e > strongest and self.scene:clearLine(d.x,d.y,o.d.x,o.d.y) then strongest,x,y = e,o.d.x,o.d.y end
    end
  end
  if strongest > 0 then
    m.alert = m.alert+strongest*dt
    if m.alert >= 1 then N.rouse(self,a,x,y,true)
    elseif m.alert >= 0.4 then suspect(self,a,x,y) end
  else m.alert = max(m.state == "wary" and 0.3 or 0,m.alert-0.12*dt) end
end

--- Someone was attacked. They know now, and from where.
function N.struck(self,a,x,y)
  a.mind.hit = a.mind.clock
  a.mind.check = true
  N.rouse(self,a,x,y,true)
end
--- Someone fell. Others of that side think again.
function N.fell(self,p)
  for _,a in ipairs(self.actors) do if a.mind and p.side == "foe" and N.role(p).side == a.mind.role.side then a.mind.check = true end end
end

-- ------------------------------------------------------------ acting
-- Whoever lives here opens the doors in their way.
local function door(self,a)
  local d,route = a.d,a.d.mm_route
  if not d.mm_doors or d.mm_hold or not route then return end
  local point = route.points[route.at]
  if not point then return end
  local grid = self.scene:grid()
  local cell,x,y = G.trace(grid,d.x,d.y,point[1],point[2])
  local id = cell and grid.owner[cell]
  local f = id and self.scene.place.features[id]
  if f and f.kind == "door" and not f.open and apart(d.x,d.y,x,y) < 44 then
    if f.wedged then   -- they throw themselves against it, and everybody hears that
      local m = a.mind
      if not m.shove or m.shove.id ~= id or self.world.clock-m.shove.last > 2 then
        m.shove = {id=id,since=self.world.clock,heard=-9}
        if self.scene:shown(f.x,f.y) then self.hooks.say(a.p.name .. " is trying to force the wedged door") end
      end
      m.shove.last = self.world.clock
      if self.world.clock-m.shove.heard >= 2 then m.shove.heard = self.world.clock N.hear(self,f.x,f.y,320,"noise",a) self.hooks.sound("cqcParry",3,a.p) end
      if self.world.clock-m.shove.since < 7 then return end
      f.wedged,m.shove = nil,nil
    end
    W.use(self.world,"door",id)
    if self.scene:shown(f.x,f.y) then self.hooks.say(a.p.name .. " opens the door") end
    N.hear(self,f.x,f.y,140,"noise",a)
  end
end

-- Whether a companion who fights hand to hand holds this enemy, closer to it than the archer or caster behind them.
local function engaged(self,a,o,distance)
  if a.foe or a.beset == o.id then return false end
  for _,f in ipairs(self.actors) do
    if f ~= a and self.hands.brawler(f) and f.orders.stance ~= "passive"
        and apart(f.d.x,f.d.y,o.d.x,o.d.y) < math.min(distance,held)
        and self.scene:clearLine(f.d.x,f.d.y,o.d.x,o.d.y) then return true end
  end
  return false
end

-- Archers and casters give ground to whoever closes in, a few steps at a time and not without end.
-- m: where this is remembered. keep: how close a fighter may come. once: a single step, for someone who has just struck.
function N.giveGround(self,a,dt,m,keep,once)
  local d = a.d
  if m.step then
    m.step[3] = m.step[3]-dt
    if m.step[3] > 0 and not d.mm_blocked and apart(d.x,d.y,m.step[1],m.step[2]) > 12 then self.hands.go(a,m.step[1],m.step[2],dt) return true end
    m.step,d.mm_blocked = nil,nil
    if once then return false end
  end
  if not once and ((m.kited or 0) >= 2.5 or m.cornered) then return false end
  local near,distance
  for _,o in ipairs(self.actors) do
    if o.foe ~= a.foe and not o.weapon.range then
      local r = apart(d.x,d.y,o.d.x,o.d.y)
      if r < keep and not (not once and engaged(self,a,o,r)) and (not near or r < distance) then near,distance = o,r end
    end
  end
  if not near then return false end
  local away = math.atan2(d.y-near.d.y,d.x-near.d.x)
  for _,turn in ipairs({0,0.6,-0.6,1.2,-1.2}) do
    local x,y = d.x+120*math.cos(away+turn),d.y+120*math.sin(away+turn)
    if G.fits(self.scene:grid(),x,y) and self.scene:clearLine(d.x,d.y,x,y) then
      m.step,m.kited = {x,y,1.6},(m.kited or 0)+1
      d.mm_blocked,a.repath = nil,0
      self.hands.go(a,x,y,dt)
      return true
    end
  end
  return false
end

-- A pack comes from several sides at once.
local function surround(self,a,dt)
  local target = self.world.people[a.found]
  local distance = apart(a.d.x,a.d.y,target.x,target.y)
  if distance < 80 or distance > 330 then return false end
  local mine,n = 0,0
  for _,o in ipairs(self.actors) do
    if o.mind and o.p.band == a.p.band and o.found == a.found then n = n+1 if o == a then mine = n end end
  end
  if n < 2 then return false end
  local angle = math.atan2(a.d.y-target.y,a.d.x-target.x)+(mine-(n+1)/2)*1.3
  local x,y = target.x+64*math.cos(angle),target.y+64*math.sin(angle)
  if not G.fits(self.scene:grid(),x,y) or not self.scene:clearLine(x,y,target.x,target.y) then return false end
  self.hands.go(a,x,y,dt)
  return true
end

-- Guards and those who live with them fight as a body: fighters in front, archers and casters behind, at the pace of the
-- slowest, with the same distances as an adventurers' formation. The line comes on until it meets someone and then
-- stands where it is.
local step,contact = 48,95
function line(self,a)
  self.lines = self.lines or {}
  local l = self.lines[a.p.band] or {at=-1}
  self.lines[a.p.band] = l
  if self.time and self.time-l.at < 0.4 then return l end
  l.at = self.time or 0
  local people,guards,x,y,fronts = {},0,0,0,0
  for _,o in ipairs(self.actors) do
    local t = o.mind and o.mind.role.tactic
    if o.mind and o.p.band == a.p.band and o.mind.state == "hunt" and o.mind.role.wits >= 2 and not o.p.boss and t ~= "runner" and t ~= "skirmish"
        and (o.loose or 0) <= l.at then
      local front = Ranks.front(o.p,o.stats.kit)
      people[#people+1] = {id=o.id,x=o.d.x,y=o.d.y,front=front,rank=front and 1 or 3,o=o}
      if t == "guard" then guards = guards+1 end
      if front then fronts,x,y = fronts+1,x+o.d.x,y+o.d.y end
    end
  end
  if guards == 0 or fronts == 0 or #people < 2 then l.places = nil return l end
  x,y = x/fronts,y/fronts
  local first,least,foe,far
  for _,p in ipairs(people) do
    if p.front then local n = apart(p.x,p.y,x,y) if not first or n < least then first,least = p,n end end
    local o = p.o.found and self.byId[p.o.found]
    if o then local n = apart(o.d.x,o.d.y,x,y) if not foe or n < far then foe,far = o,n end end
  end
  if not foe then l.places = nil return l end
  l.met = false
  for _,p in ipairs(people) do
    if p.front then for _,o in ipairs(self.actors) do if not o.mind and apart(p.x,p.y,o.d.x,o.d.y) <= contact then l.met = true end end end
  end
  l.pace = nil
  for _,p in ipairs(people) do l.pace = math.min(l.pace or 1e9,p.o.pace or p.o.d.speed) end
  if l.met and l.places then return l end   -- they stand
  local grid = first.o.d.mm_doors and W.routes(self.scene.place) or self.scene:grid()
  local points = G.path(grid,nil,first.x,first.y,foe.d.x,foe.d.y)
  local ax,ay,left,trail = first.x,first.y,l.met and 0 or step,{{first.x,first.y}}
  local tx,ty = foe.d.x,foe.d.y
  for _,q in ipairs(points) do
    local n = apart(ax,ay,q[1],q[2])
    tx,ty = q[1],q[2]
    if n > left then ax,ay = ax+(q[1]-ax)*left/n,ay+(q[2]-ay)*left/n break end
    ax,ay,left = q[1],q[2],left-n
    trail[#trail+1] = {ax,ay}
  end
  if apart(ax,ay,tx,ty) < 1 then tx,ty = foe.d.x,foe.d.y end
  l.places = Ranks.form(self.scene:grid(),people,ax,ay,math.atan2(ax-tx,ty-ay),"line",trail)
  for _,p in ipairs(people) do l.places[p.id].front = p.front end
  return l
end
-- What a guard does about the place in the line. Returns true when that takes care of this frame.
function ranked(self,a,dt)
  local slot,d,foe = a.slot,a.d,self.world.people[a.found]
  local l = self.lines[a.p.band]
  if d.mm_blocked then a.loose,a.slot,a.orders.line,a.tempo,d.mm_blocked = self.time+3,nil,nil,nil,nil return false end
  local here = apart(d.x,d.y,slot[1],slot[2])
  if slot.front then
    if apart(d.x,d.y,foe.x,foe.y) <= a.weapon.reach+8 or apart(slot[1],slot[2],foe.x,foe.y) <= a.weapon.reach+(l.met and 150 or 60) then return false end
  elseif here <= 45 then return false end
  if here > 12 then self.hands.go(a,slot[1],slot[2],dt)
  else self.hands.stand(a) self.hands.face(a,foe.x,foe.y) end
  return true
end

--- The horn has been blown to its end.
function N.horn(self,a)
  local m = a.mind
  a.p.boss.called = true
  m.last = m.last or {a.d.x,a.d.y}
  self:note({type="horn",id=a.id})
  self:flash(a.d.x,a.d.y,120,{1,0.75,0.3})
  self.hooks.say(a.p.name .. " blew a horn to call for help")
  N.hear(self,a.d.x,a.d.y,horn,"horn",a,m.role.side)
  local more = W.answer(self.world,3)
  for _,id in ipairs(more) do N.rouse(self,self:enter(id),a.d.x,a.d.y,false) end
  if #more > 0 then
    self:note({type="garrison",id=a.id,count=#more})
    self.hooks.say("Enemy reinforcements have arrived")
  end
end

-- A commander calls the reserve, withdraws once if the way is free, and makes a last stand.
local function command(self,a,dt)
  local m,p = a.mind,a.p
  if m.state ~= "hunt" then return false end
  local next = N.phase(p)
  if next == "horn" and m.clock >= (m.patience or 0) then
    self.hands.stand(a)
    self.hands.begin(a,"call",1.6)
    show(self,a,"raises a horn",1,0.8,0.3)
    return true
  elseif next == "withdraw" then
    p.boss.withdrew = true
    if N.flee(self,a) then return true end
    show(self,a,"cornered",1,0.4,0.3)
  elseif next == "stand" then
    p.boss.stand = true
    local events = {}
    self.affect(self.world,a.id,"mm:enraged",a.id,nil,600,events)
    self:apply(events)
    tell(self,a,"makes a last stand")
  end
  return false
end

-- Things worth taking near someone who has won, or come back to a place where people died.
local function plunder(self,a,dt)
  local m,world = a.mind,self.world
  if m.role.wits < 2 or not m.after then return false end
  if m.spoil then
    local at = m.spoil.body and world.people[m.spoil.body] or m.spoil
    if a.d.mm_blocked or not at then m.spoil,a.d.mm_blocked = nil,nil return false end
    if apart(a.d.x,a.d.y,at.x,at.y) > 36 then self.hands.go(a,at.x,at.y,dt) return true end
    self.hands.stand(a)
    m.spoil.t = m.spoil.t-dt
    if m.spoil.t > 0 then return true end
    local titles = W.scavenge(world,a.id,m.spoil.body,at.x,at.y)
    if m.spoil.body then self:refresh(m.spoil.body) end
    self:refresh(a.id)
    if #titles > 0 then
      self:note({type="plunder",id=a.id,titles=titles})
      tell(self,a,"takes " .. table.concat(titles,", "))
    end
    m.spoil = nil
    return true
  end
  m.sift = (m.sift or 1)-dt
  if m.sift > 0 then return false end
  m.sift = 2
  m.seen = m.seen or {}
  local best,far
  local function consider(key,x,y,body)
    local d = apart(a.d.x,a.d.y,x,y)
    if d < 420 and not m.seen[key] and (not best or d < far) and self.scene:clearLine(a.d.x,a.d.y,x,y) then best,far = {key=key,body=body,x=x,y=y,t=2.2},d end
  end
  local rich = {}
  for id,t in pairs(world.items) do
    if D.items[t.def].value >= 2 then
      if t.holder then rich[t.holder] = true
      elseif t.location == world.active then consider(id,t.x,t.y) end
    end
  end
  for id,p in pairs(world.people) do
    if p.side == "party" and p.state == "dead" and p.location == world.active and (rich[id] or p.coins > 0) then consider(id,p.x,p.y,id) end
  end
  if best then m.seen[best.key],m.spoil = true,best end   -- each thing is considered once
  return best ~= nil
end

--- Everything apart from the blows themselves. Returns true when this frame is taken care of.
function N.act(self,a,dt)
  local m,p,d,go,stand = a.mind,a.p,a.d,self.hands.go,self.hands.stand
  -- An old swing must not keep the party in combat throughout a search or patrol.
  if not a.found then a.target = nil end
  if m.state == "sleep" then stand(a) return true end
  door(self,a)
  if m.call then
    m.call = m.call-dt
    if m.call <= 0 then
      m.call = nil
      if m.state == "hunt" then
        show(self,a,m.role.wits == 1 and "howls" or "shouts",1,0.7,0.3)
        self:note({type="alarm",id=a.id})
        N.hear(self,d.x,d.y,m.role.wits == 1 and howl or shout,"call",a,m.role.side)
      end
    end
  end
  if m.role.prey and (m.state == "hunt" or m.state == "search") then
    if m.state == "hunt" then bolt(self,a) else m.state = "calm" end
    return true
  end
  if m.state == "flee" then
    m.watch = m.watch-dt
    if d.mm_blocked or apart(d.x,d.y,m.refuge[1],m.refuge[2]) < 40 then
      local reached = not d.mm_blocked
      d.mm_blocked = nil
      p.fled = (p.fled or 0)+1
      if reached then
        if m.role.prey then p.fled = 0 end
        if not p.beat or not Wild.beast(p) then p.home,p.beat = {x=d.x,y=d.y},nil end
        if p.stance == "patrol" and not p.beat then p.stance = nil end
        m.state,m.wait = "rest",9
        N.hear(self,d.x,d.y,shout,"call",a,m.role.side)
      else m.state = "hunt" end
      return true
    end
    if m.watch <= 0 then   -- someone may have stepped into the way
      m.watch = 0.5
      for _,o in ipairs(self.actors) do
        local near = apart(d.x,d.y,o.d.x,o.d.y)
        if not o.mind and near < 36 and d.mm_route then
          local q = d.mm_route.points[d.mm_route.at]
          local ahead = q and apart(d.x,d.y,q[1],q[2]) or 0
          if ahead > 1 and ((q[1]-d.x)*(o.d.x-d.x)+(q[2]-d.y)*(o.d.y-d.y))/(ahead*max(1,near)) > 0.7 then
            m.state = "hunt"
            m.last = {o.d.x,o.d.y}
            m.cornered,p.fled = 5,(p.fled or 0)+1
            a.scan = 0
            stand(a)
            return true
          end
        end
      end
    end
    go(a,m.refuge[1],m.refuge[2],dt)
    return true
  end
  if m.state == "rest" then
    stand(a)
    for i=#p.wounds,1,-1 do if p.wounds[i].kind == "bleeding" then table.remove(p.wounds,i) end end
    p.health = min(max(p.health,P.maxHealth(p)*0.5),p.health+P.maxHealth(p)*0.03*dt)
    m.wait = m.wait-dt
    if m.wait <= 0 then m.state,m.alert = "calm",0.3 end
    return true
  end
  if m.state == "run" then
    local help = self.byId[m.errand]
    if not help or help.mind.state == "hunt" or d.mm_blocked then m.state,d.mm_blocked,a.scan = "hunt",nil,0 return true end
    if apart(d.x,d.y,help.d.x,help.d.y) < 170 and self.scene:clearLine(d.x,d.y,help.d.x,help.d.y) then
      m.state,a.scan = "hunt",0
      self:note({type="alarm",id=a.id,fetched=true})
      show(self,a,"shouts",1,0.7,0.3)
      N.hear(self,d.x,d.y,shout,"call",a,m.role.side)
      return true
    end
    go(a,help.d.x,help.d.y,dt)
    return true
  end
  if p.boss and command(self,a,dt) then return true end
  if m.state == "hunt" and Wild.beast(p) and (Wild.haven(self.world,d.x,d.y) or not a.found and m.last and Wild.haven(self.world,m.last[1],m.last[2])) then
    m.state,m.alert,m.last,a.found,a.target,d.mm_blocked = "calm",0,nil,nil,nil,nil   -- the fires are too close
    show(self,a,"turns back",1,0.9,0.4)
    return true
  end
  if m.state == "hunt" then
    if a.found then
      local t = m.role.tactic
      if t == "guard" and m.clock-(m.hit or -9) > 5 and apart(self.world.people[a.found].x,self.world.people[a.found].y,p.home.x,p.home.y) > 640 then
        m.state,m.alert,a.found = "calm",0.3,nil   -- not their business any more
        return false
      end
      if (t == "archer" or t == "support") and N.giveGround(self,a,dt,m,a.slot and 60 or 100) then return true end
      if a.slot and ranked(self,a,dt) then return true end
      if t == "pack" and surround(self,a,dt) then return true end
      return false
    end
    if m.last and apart(d.x,d.y,m.last[1],m.last[2]) > 40 and not d.mm_blocked then go(a,m.last[1],m.last[2],dt) return true end
    d.mm_blocked = nil
    m.state,m.wait,m.looks = "search",1.5,3
    stand(a)
    return true
  end
  if m.state == "wary" then
    if m.wait > 0 then
      m.wait = m.wait-dt
      stand(a)
      self.hands.face(a,m.at[1],m.at[2])
      return true
    end
    if m.role.prey then m.state = "calm" return true end
    if apart(d.x,d.y,m.at[1],m.at[2]) > 60 and not d.mm_blocked then go(a,m.at[1],m.at[2],dt) return true end
    d.mm_blocked = nil
    m.state,m.wait,m.looks = "search",1.5,1
    stand(a)
    return true
  end
  if m.state == "search" then
    if m.wait > 0 then
      m.wait = m.wait-dt
      stand(a)
      d.rotation = d.rotation+1.6*dt
      return true
    end
    if m.goal and not d.mm_blocked and apart(d.x,d.y,m.goal[1],m.goal[2]) > 24 then go(a,m.goal[1],m.goal[2],dt) return true end
    d.mm_blocked,m.looks = nil,m.looks-1
    m.goal = nil
    if m.looks <= 0 then m.state,m.alert = "calm",0.2 return true end
    for _=1,8 do
      local angle,r = whim(628)/100,90+whim(140)
      local x,y = d.x+r*math.cos(angle),d.y+r*math.sin(angle)
      if G.fits(self.scene:grid(),x,y) and self.scene:clearLine(d.x,d.y,x,y) then m.goal,m.wait = {x,y},0 return true end
    end
    m.wait = 1
    return true
  end
  -- Calm.
  if plunder(self,a,dt) then return true end
  if d.mm_blocked then d.mm_blocked,m.pause = nil,3 end
  if m.pause and m.pause > 0 then m.pause = m.pause-dt stand(a) return true end
  if p.stance == "patrol" and p.beat then
    m.leg = m.leg or 1
    local goal = m.leg == 1 and p.beat or p.home
    if apart(d.x,d.y,goal.x,goal.y) > 30 then
      a.stroll = true
      go(a,goal.x,goal.y,dt)
    else m.leg,m.pause = 3-m.leg,4 stand(a) end
    return true
  end
  if p.home and apart(d.x,d.y,p.home.x,p.home.y) > 30 then go(a,p.home.x,p.home.y,dt) else
    stand(a)
    m.turn = (m.turn or whim(60)/10)-dt   -- look somewhere else now and then
    if m.turn <= 0 then m.turn,d.rotation = 3+whim(50)/10,d.rotation+(whim(200)-100)/80 end
  end
  return true
end
return N
