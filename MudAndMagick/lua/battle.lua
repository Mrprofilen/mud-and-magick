-- Live combat on the active map. It decides who moves, whom they attack and when a blow lands or an arrow
-- arrives. Outcomes come from the rules modules. Attacks in progress, targets and arrows are never saved.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local C = require("includes/mud_and_magick/combat")
local I = require("includes/mud_and_magick/gear")
local A = require("includes/mud_and_magick/magic")
local W = require("includes/mud_and_magick/world")
local N = require("includes/mud_and_magick/mind")
local Sky = require("includes/mud_and_magick/sky")
local K = require("includes/mud_and_magick/nature")
local X = require("includes/mud_and_magick/camp")
local M = require("includes/mud_and_magick/craft")
local R = require("includes/mud_and_magick/rig")
local L = require("includes/mud_and_magick/delve")
local Q = require("includes/mud_and_magick/growth")
local F = require("includes/mud_and_magick/ranks")
local Y = require("includes/mud_and_magick/lore")
local Prefs = require("includes/mud_and_magick/prefs")
local Rules = require("includes/mud_and_magick/rules")
local B = {}
B.__index = B
local sqrt,max,min = math.sqrt,math.max,math.min
local engage = 200                -- how far adventurers look for a fight
local touch,personal = 11,20      -- arrow contact radius, and the space one body takes
local shoulder = 40               -- a friend this close in front of an archer is shot past
local afar = 100                  -- the same for a spell. More than a spear's reach, so a caster need not press up behind
local flight = 16                 -- how far a friend may walk on while the spell is in the air
local heels = 320                 -- an enemy in a fight this close to the stairs comes along
B.duck = 25                       -- how much harder a friend is to hit with a sweeping blow, provisional
B.breath = 5                      -- seconds without a fight before health starts to come back, provisional
B.over = 10                       -- what shooting past the ranks in front costs in accuracy, provisional
local close = 38                  -- an archer told not to shoot still draws a blade against someone this close
B.careful = 0.5                   -- pace of those who back away with their guard up, provisional
local pressed = 120               -- how close an enemy has to be for that
local again = 3                   -- seconds before the same person strikes out of turn once more
local caught = 1                  -- and before the same person can be struck that way by somebody else
local calm,wary = 150,240         -- nobody bends over the wounded with an enemy this close, after a fight and in one
local last = 8                    -- seconds left to the fallen at which others stop shooting to help them
local arm = 42                    -- whom someone holding their ground can treat without a step
local ambushRadius,lull = 160,10 -- arrows near a place where someone was hit out of the dark, and seconds without danger
local gleaning = 420              -- how far archers go for spent arrows, from where a fight left them: to their targets

local function apart(ax,ay,bx,by) return sqrt((ax-bx)^2+(ay-by)^2) end

--- hooks: spawn(id) returns a host soldier, say(text), sound(name,x,y), search(by,body), meet(by,id) for someone
--- of the settlement, disturbed() when enemies end people's work. The last two are optional.
function B.new(world,scene,hooks)
  local s = setmetatable({world=world,scene=scene,hooks=hooks,actors={},byId={},floats={},flashes={},history={},struck={},spent={},ambush={},quiet=0,calm=0},B)
  local ids = {}
  for id,p in pairs(world.people) do if p.location == world.active and p.state == "up" and p.side ~= "folk" then ids[#ids+1] = id end end
  table.sort(ids,function(a,b) return tonumber(a:match("%d+$")) < tonumber(b:match("%d+$")) end)
  for _,id in ipairs(ids) do s:enter(id) end
  local march = {}   -- a formation that was saved on its way
  for _,a in ipairs(s.actors) do if a.going and a.orders.line then a.march,march[#march+1] = march,a end end
  return s
end

-- Standing orders are part of the record and so survive travel and reload. Enemies and spirits have theirs for as long
-- as they are here.
function B:enter(id)
  local p = self.world.people[id]
  local d = self.hooks.spawn(id)
  if p.side == "party" and not p.owner then p.orders = p.orders or {} end
  local a = {id=id,p=p,d=d,orders=p.orders or {},queue={},foe=p.side == "foe",stats=P.stats(self.world,id),speed=d.speed,x=d.x,y=d.y,vx=0,vy=0,
    post={d.targetx,d.targety},scan=0,repath=0}
  a.going = not a.foe and apart(d.x,d.y,d.targetx,d.targety) > 10   -- a saved march continues
  d.mm_foe = a.foe
  if a.foe then
    a.mind = N.new(p)
    d.mm_doors = a.mind.role.wits >= 2
  end
  self.actors[#self.actors+1],self.byId[id] = a,a
  player.deployedTroops[#player.deployedTroops+1] = d
  self:arm(a,C.choose(a.stats.kit,999,nil,p.pin))
  return a
end

function B:leave(id)
  local a = self.byId[id]
  if not a then return end
  a.p.x,a.p.y,a.p.facing = a.d.x,a.d.y,a.d.rotation
  a.p.targetx,a.p.targety = a.d.x,a.d.y
  self.byId[id] = nil
  -- A dismissed spirit loses its record before the next perception scan.
  for _,other in ipairs(self.actors) do
    if other.found == id then other.found = nil end
  end
  for _,list in ipairs({self.actors,player.deployedTroops}) do
    for i=#list,1,-1 do if list[i] == a or list[i] == a.d then table.remove(list,i) end end
  end
end

--- Take one weapon set in hand. Sight of the other hand and the shield follows from it.
function B:arm(a,set)
  a.p.set,a.set = set,set
  a.stats = P.stats(self.world,a.id)
  a.weapon,a.item,a.off,a.offItem = I.arms(a.stats.kit,set)
  a.offphase = nil
  a.d.weapon.tag,a.d.mm_off = "mm_" .. (a.weapon.art or "none"),a.off and "mm_" .. a.off.art or nil
  B.dress(self.world,a.id,a.d)
end

--- Equipment changed. Statistics, weapons in hand and appearance follow at once.
function B:refresh(id)
  -- A manual pickup can be dropped again while paused, before the next search.
  for item in pairs(self.spent) do
    local t = self.world.items[item]
    if not t or t.location ~= self.world.active then self.spent[item] = nil end
  end
  if self.dressed then self.dressed[id] = nil end   -- a body that lost something
  local a = self.byId[id]
  if not a then return end
  if a.phase == "windup" or a.phase == "cast" then a.phase = nil end
  self:arm(a,(C.choose(P.kit(self.world,id),a.target and a.distance or 999,a.set,a.p.pin)))
end

--- Handling gear in a fight costs time. Several changes add up.
function B:busy(a,time)
  a.t = (a.phase == "busy" and a.t or 0)+time*a.stats.handling
  a.phase,a.target,a.offphase = "busy",nil,nil
end

--- The player's choice of set. It holds until automatic choice is turned on again.
function B:swap(a,set)
  local s = P.kit(self.world,a.id).sets[set]
  if not s.main and not s.off then return false end
  a.p.pin = set
  if a.set ~= set then
    -- A recovery or other handling still has to end first. A blow or treatment in preparation is given up.
    local left = (a.phase == "recover" or a.phase == "switch" or a.phase == "busy") and a.t or 0
    self:arm(a,set)
    a.phase,a.t = "switch",left+0.6*a.stats.handling
  end
  return true
end

-- ------------------------------------------------------------ orders
-- A new order drops a blow or a treatment being prepared. Recovering from the last one still takes its time.
-- Someone told to hold keeps doing so wherever they are sent, until they are let go or ordered to fight.
local function cancel(a,free)
  a.settling = nil
  a.errand = nil
  a.queue,a.march,a.legs,a.falling,a.stopped = {},nil,nil,nil,nil
  a.orders.follow,a.orders.back = nil,nil
  if a.phase == "windup" or a.phase == "tend" or a.phase == "cast" or a.phase == "drink" then a.phase,a.t = nil,nil end
  if a.offphase == "windup" then a.offphase = nil end
  a.thirst = nil
  a.target,a.order,a.aside,a.fetch,a.base,a.aid = nil,nil,nil,nil,nil,nil
  if free then a.orders.hold = nil end
end
-- back: they back away from enemies close by, slowly and with their guard up.
function B:move(a,x,y,back)
  cancel(a)
  X.quit(self.world,a.id)
  a.d.targetx,a.d.targety,a.d.mm_hold = x,y,false
  a.post,a.going,a.orders.back = {x,y},true,back and not a.p.owner or nil
  if a.going and not a.foe and apart(a.d.x,a.d.y,x,y) > 10 then
    a.away = true   -- sent somewhere: no walk back for arrows, see glean
    for by,spots in pairs(self.ambush) do   -- the player wants them here, not necessarily at the other doorway
      for i=#spots,1,-1 do
        if apart(x,y,spots[i][1],spots[i][2]) <= ambushRadius then table.remove(spots,i) end
      end
      if #spots == 0 then self.ambush[by] = nil end
    end
  end
  if not a.orders.line then a.orders.face,a.orders.turn = nil,nil end
  if a.p.owner then a.p.stay = true end   -- a called creature sent somewhere waits there
end
--- Stop, forget what was to come next, and hold the ground. They still strike and shoot at whoever comes within reach.
function B:halt(a)
  self:move(a,a.d.x,a.d.y)
  a.going,a.orders.hold = false,true
end
--- They may act by themselves again, from where they stand.
function B:free(a)
  a.orders.hold,a.away = nil,nil
  if not a.going then a.post = {a.d.x,a.d.y} end
end
--- Leave the formation. Everybody fights as their behaviour says, from where they stand.
function B:disperse(list)
  for _,a in ipairs(list) do
    a.orders.line,a.orders.face,a.orders.turn,a.march = nil,nil,nil,nil
    if not a.going then a.post = {a.d.x,a.d.y} end
  end
end

-- The rotation that looks from one point to another.
local function toward(x1,y1,x2,y2) return math.atan2(x1-x2,y2-y1) end
--- Those of the company who watch, for the scene. lamp: how far their lantern shines, unless it is out.
function B:eyes()
  local eyes = {}
  for _,a in ipairs(self.actors) do
    if not a.foe then
      eyes[#eyes+1] = {id=a.id,x=a.d.x,y=a.d.y,sight=Sky.sight(a.p),far=not self.scene.dark and Sky.afar(a.p,self.world.clock) or nil,
        lamp=not (a.orders.dark and not a.p.owner) and K.sight(a.p) or nil}
    end
  end
  return eyes
end
-- How much metal somebody wears, which can be heard.
local function clatter(a)
  local weight = 0
  for _,piece in ipairs(a.stats.kit.armour) do weight = weight+1-piece.def.pace end
  return weight
end
--- How easily each of the company is noticed: by the light on them, and whether they sneak. shine is the light alone.
function B:expose()
  local lights = self.scene:lights()
  for _,a in ipairs(self.actors) do
    if not a.foe then
      a.light = a.p.owner and 1 or self.scene:light(a.d.x,a.d.y,lights)
      a.shine = Sky.glow(a.light)
      a.glow = a.shine*(a.orders.sneak and Sky.stealth(a.p,Q.skill(a.p,"stealth"),clatter(a)) or 1)
    end
  end
end
--- Put a torch out or light it. Whoever lives here may wonder.
function B:torch(f) if f.out then N.glimpse(self,f.x,f.y,420) end end

-- What ranks.lua needs to know about these people. from: where they start, unless it is where they are.
local function lined(list,from)
  local people = {}
  for i,a in ipairs(list) do
    local at,o = from and from[a.id] or {a.d.x,a.d.y},a.orders
    people[i] = {id=a.id,x=at[1],y=at[2],rank=a.p.owner and 1 or F.rank(a.p,a.stats.kit),lead=o.rank == "lead",
      worth=F.worth(a.stats.kit,a.stats.maxHealth),spot=o.spot,a=a}
  end
  return people
end
-- Where people belong: their place in the formation, or where they stand.
local function places(list)
  local at = {}
  for _,a in ipairs(list) do at[a.id] = (a.orders.line or a.going) and a.post or {a.d.x,a.d.y} end
  return at
end
-- The closest enemy in sight of a place, no further than this.
local function threat(self,x,y,range)
  local best,least
  for _,o in ipairs(self.actors) do
    local d = o.foe and not o.mind.role.prey and self.scene:shown(o.d.x,o.d.y) and apart(o.d.x,o.d.y,x,y)
    if d and d < (least or range) then best,least = o,d end
  end
  return best
end
--- The front these people have, if they have one.
function B:front(list) for _,a in ipairs(list) do if a.orders.face then return a.orders.face end end end
--- Who would stand where, for a picture. Nothing about the ground. Returns a list of {person,{right,rear,turn}}.
function B:sketch(list)
  return F.plan(lined(list,places(list)),self:front(list) or list[1].d.rotation,self.world.formation.shape,1)
end
--- Where each of these people would stand in formation around a point, and the way they look. face: chosen by the
--- player, or nil to look the way they walk. A small adjustment keeps the front where it was.
function B:array(list,x,y,face,from,spacing)
  local grid,known = self.scene:grid(),self.scene.known
  local cx,cy,people = 0,0,lined(list,from)
  for _,p in ipairs(people) do cx,cy = cx+p.x/#list,cy+p.y/#list end
  local near,least = nil,nil
  for _,p in ipairs(people) do local d = apart(p.x,p.y,x,y) if not near or d < least then near,least = p,d end end
  local trail = {{cx,cy}}
  if least > 48 then trail = {{near.x,near.y}} for _,q in ipairs((G.path(grid,known,near.x,near.y,x,y))) do trail[#trail+1] = q end end
  if not face and least <= 90 then face = self:front(list) end
  if not face then
    local foe = least <= 48 and threat(self,x,y,460)   -- standing still they turn to an enemy in sight
    local q = trail[#trail-1] or trail[1]
    if foe then face = toward(x,y,foe.d.x,foe.d.y) elseif apart(q[1],q[2],x,y) > 1 then face = toward(q[1],q[2],x,y)
    else
      face = list[1].d.rotation
      for _,a in ipairs(list) do if a.orders.rank == "lead" then face = a.d.rotation end end
    end
  end
  local formation = self.world.formation
  return F.form(grid,people,x,y,face,formation.shape,trail,spacing or formation.spacing),face
end
--- Spots for people who walk without a formation: the point itself, then beside it. Everybody keeps the side they are on,
--- so that they do not push past each other. taken: places that others already have, as a list of {x,y}.
function B:spread(list,x,y,taken)
  local grid,free,spots,step = self.scene:grid(),{},{},0
  taken = taken or {}
  for i=1,#list do
    local px,py,open
    repeat
      px,py = x+math.ceil(step/2)*30*(step%2 == 0 and -1 or 1),y
      if step > 0 then px,py = G.settle(grid,px,py) end
      step = step+1
      open = true
      for _,t in ipairs(taken) do open = open and apart(t[1],t[2],px,py) >= 24 end
    until open or step > 40
    taken[#taken+1],free[i] = {px,py},{px,py}
  end
  local people = {}
  for i,a in ipairs(list) do people[i] = a end
  table.sort(people,function(a,b) return a.d.x < b.d.x or a.d.x == b.d.x and a.id < b.id end)
  table.sort(free,function(a,b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
  for i,a in ipairs(people) do spots[a.id] = free[i] end
  return spots
end
--- These people walk to a place together and keep their formation there.
function B:form(list,x,y,face,back)
  local slots,front = self:array(list,x,y,face)
  local march = {}
  for _,a in ipairs(list) do
    local q = slots[a.id]
    self:move(a,q[1],q[2],back)
    a.orders.line,a.orders.face,a.orders.turn,a.march,march[#march+1] = true,front,q[3],march,a
  end
  return slots,front
end
--- They form up around where they are, with their middle where it is now. So a new shape or distance does not make them
--- wander, and people who already stand right do not move at all.
function B:gather(list,face)
  local at,x,y = places(list),0,0
  for _,q in pairs(at) do x,y = x+q[1]/#list,y+q[2]/#list end
  face = face or self:front(list)
  if not face then
    local foe = threat(self,x,y,460)
    face = foe and toward(x,y,foe.d.x,foe.d.y) or list[1].d.rotation
    for _,a in ipairs(list) do if not foe and a.orders.rank == "lead" then face = a.d.rotation end end
  end
  local formation = self.world.formation
  local fx,fy,r,b = -math.sin(face),math.cos(face),0,0
  for _,o in ipairs(F.plan(lined(list,at),face,formation.shape,formation.spacing)) do r,b = r+o[2][1]/#list,b+o[2][2]/#list end
  return self:form(list,x+fy*r+fx*b,y-fx*r+fy*b,face)
end
--- The player's own formation: everybody keeps the place where they stand now, seen from their front. Returns nil, or why
--- that is not possible.
function B:keep(list)
  local own = {}
  for _,a in ipairs(list) do if not a.p.owner then own[#own+1] = a end end
  if #own < 2 then return "A formation needs at least two people" end
  local at,x,y,face,same = places(own),0,0,own[1].orders.face,true
  for _,a in ipairs(own) do x,y,same = x+at[a.id][1]/#own,y+at[a.id][2]/#own,same and a.orders.face == face end
  for _,a in ipairs(own) do if apart(at[a.id][1],at[a.id][2],x,y) > F.far then return a.p.name .. " is too far away from the others" end end
  if not face or not same then
    -- Toward an enemy in sight, or from the archers and casters to the fighters. Else the way the leader looks.
    local foe,sum = threat(self,x,y,460),{0,0,0,0,0,0}
    for _,a in ipairs(own) do
      local k = F.rank(a.p,a.stats.kit) == 3 and 3 or 0
      sum[k+1],sum[k+2],sum[k+3] = sum[k+1]+at[a.id][1],sum[k+2]+at[a.id][2],sum[k+3]+1
    end
    local ax,ay,bx,by = sum[4]/sum[6],sum[5]/sum[6],sum[1]/sum[3],sum[2]/sum[3]
    if foe then face = toward(x,y,foe.d.x,foe.d.y)
    elseif sum[3] > 0 and sum[6] > 0 and apart(ax,ay,bx,by) > 20 then face = toward(ax,ay,bx,by)
    else
      face = own[1].d.rotation
      for _,a in ipairs(own) do if a.orders.rank == "lead" then face = a.d.rotation end end
    end
  end
  for _,p in pairs(self.world.people) do if p.orders then p.orders.spot = nil end end
  self.world.formation.shape,self.world.formation.spacing = "custom",1
  self:regard(own,at,face)
end
--- Note these places on the map as the player's own formation with its front this way.
function B:regard(list,at,face)
  at = at or places(list)
  local x,y,fx,fy = 0,0,-math.sin(face),math.cos(face)
  for _,a in ipairs(list) do x,y = x+at[a.id][1]/#list,y+at[a.id][2]/#list end
  for _,a in ipairs(list) do
    local dx,dy = at[a.id][1]-x,at[a.id][2]-y
    a.orders.spot,a.orders.face,a.orders.turn = {-dx*fy+dy*fx,-dx*fx-dy*fy},face,nil
  end
end

-- ------------------------------------------------------------ one order after another
-- A queue lasts until a new order without it, a halt, or the end of this map. A move waits until everyone who walks
-- together has come, and then they set off together again.
local function idle(a) return not a.stopped and not a.going and not a.order and not a.phase end
--- Add an order to what someone is doing. do is a function of the battle, with is what it needs.
function B:enqueue(a,order) a.queue[#a.queue+1] = order end
--- Where someone will be once everything in the queue is done, as far as that is known.
function B:final(a)
  for i=#a.queue,1,-1 do if a.queue[i].x then return a.queue[i].x,a.queue[i].y end end
  if a.going then return a.post[1],a.post[2] end
  return a.d.x,a.d.y
end
--- The whole formation walks on to another place afterwards.
function B:formNext(list,x,y,face,back)
  local from,march = {},{}
  for _,a in ipairs(list) do from[a.id] = {self:final(a)} end
  local slots,front = self:array(list,x,y,face,from)
  for _,a in ipairs(list) do
    local q = slots[a.id]
    march[#march+1] = a
    self:enqueue(a,{kind="move",x=q[1],y=q[2],face=front,turn=q[3],march=march,back=back})
  end
  return slots,front
end
local function advance(self,a)
  local q = a.queue[1]
  if not q or not idle(a) then return false end
  if q.march then
    for _,o in ipairs(q.march) do
      if self.byId[o.id] == o and o.queue[1] and o.queue[1].march == q.march and not idle(o) then return false end
    end
  end
  local rest = a.queue
  table.remove(rest,1)
  if q.kind == "move" then
    self:move(a,q.x,q.y,q.back)
    if q.march then a.march,a.orders.line,a.orders.face,a.orders.turn = q.march,true,q.face,q.turn end
  elseif q.kind == "attack" then self:attack(a,q.id)
  elseif q.kind == "tend" then self:tend(a,q.id)
  elseif q.kind == "lift" then self:lift(a,q.id)
  elseif q.kind == "search" then self:search(a,q.id)
  elseif q.kind == "cast" then
    local why = self:cast(a,q.ability,q.aim)
    if why then self.hooks.say(a.p.name .. ": " .. why) end
  end
  a.queue = rest
  return true
end
--- The company's own people in a box between two map points. A body counts when its edge is inside.
function B:boxed(x1,y1,x2,y2)
  local list,edge = {},personal/2
  local left,right,top,bottom = min(x1,x2)-edge,max(x1,x2)+edge,min(y1,y2)-edge,max(y1,y2)+edge
  for _,a in ipairs(self.actors) do
    if not a.foe and a.d.x >= left and a.d.x <= right and a.d.y >= top and a.d.y <= bottom then list[#list+1] = a end
  end
  return list
end

--- Put down whoever they carry, where they stand.
function B:lower(a)
  local id = P.lower(self.world,a.id)
  if not id then return end
  self:note({type="lowered",id=id,by=a.id})
  self.hooks.say(a.p.name .. " put " .. self.world.people[id].name .. " down")
end
--- Go to a casualty and take them on their back. Returns why not, or nil.
function B:lift(a,id)
  local why = P.burden(self.world,a.id,id)
  if why then return why end
  cancel(a)
  X.quit(self.world,a.id)
  a.order,a.going = {lift=id},false
end
--- Drink a potion or an antidote from their own belongings, as soon as they have a hand free. Bandages go on their own
--- wounds. Returns why not, or nil. Nothing is spent before it is drunk.
function B:sip(a,def)
  if def == "mm:bandage" then
    if not P.needsCare(a.p) then return a.p.name .. " is not bleeding" end
    return self:tend(a,a.id)
  end
  local why = P.sober(self.world,a.id,def)
  if why then return why end
  if a.phase == "windup" or a.phase == "tend" or a.phase == "cast" then
    a.phase,a.t = nil,nil
    if a.order and a.order.cast then a.order = nil end
  end
  a.thirst = def
end

function B:attack(a,id)
  if a.p.carries then self:lower(a) end
  cancel(a,true)
  a.order,a.going = {attack=id},false
end
function B:tend(a,id)
  if a.p.owner then return end
  if a.p.carries then self:lower(a) end
  cancel(a)
  a.order,a.going = {tend=id},false
end

--- Use an ability at a person (aim.id) or a place (aim.x, aim.y). Returns nil or why it cannot be used.
function B:cast(a,ability,aim)
  local why = A.refusal(self.world,a.id,ability)
  local view = not why and self:survey(a,ability,aim)
  if why or not view.ok then return why or view.reason end
  if a.p.carries then self:lower(a) end
  cancel(a)
  a.order,a.going = {cast=ability,id=aim.id,x=aim.x,y=aim.y},false
end
--- What the player is told about an ability aimed from here. Nobody aims at a place no one can see, so a preview
--- never gives away walls or people in the dark.
function B:survey(a,ability,aim)
  local view,kind = A.survey(self.world,a.id,ability,aim,self:knows()),D.abilities[ability].target
  if (kind == "circle" or kind == "point" or kind == "place") and aim.x and not self.scene:shown(aim.x,aim.y) then
    return {ok=false,reason="You cannot see that spot",hits={},risk={},range=view.range,radius=view.radius,x=aim.x,y=aim.y}
  end
  return view
end
--- What the player may know about: anyone the party can see now, and the party itself.
function B:knows()
  return function(id)
    local p = self.world.people[id]
    return p.side == "party" or self.scene:shown(p.x,p.y)
  end
end
--- A called creature returns to its owner.
function B:follow(a)
  cancel(a,true)
  a.p.stay,a.going = nil,false
end
--- Walk with someone from now on, until another order.
function B:accompany(a,id)
  if a.id == id then return false end
  cancel(a,true)
  X.quit(self.world,a.id)
  a.orders.line,a.orders.face,a.orders.turn,a.going = nil,nil,nil,false
  a.orders.follow = id
  return true
end
-- Whom someone stays with: a spirit with its owner, a follower with their guide, a protector with their charge.
local function company(self,a)
  if a.orders.hold then return nil end
  if a.p.owner then return not a.p.stay and self.byId[a.p.owner] or nil end
  local o = a.orders
  local id = o.follow or o.stance == "protect" and o.with
  local guide = id and self.byId[id]
  return guide and not guide.foe and guide or nil
end
local function stance(a) return D.stances[a.orders.stance or "balanced"] end
local function fixed(self,a)
  return a.orders.hold or a.orders.line and not a.foe and not a.order and D.strict[self.world.formation.strict][3] == 0
end

--- Search a body, or walk up to someone of the settlement.
function B:search(a,id)
  cancel(a)
  X.quit(self.world,a.id)
  a.order,a.going = {search=id},false
end

-- ------------------------------------------------------------ awareness
--- The adventurers' shared view decides what the player sees. An inhabitant needs a clear line of its own.
function B:sees(a,id)
  local p = self.world.people[id]
  if not self.scene:clearLine(a.d.x,a.d.y,p.x,p.y) then return false end
  return a.foe or self.scene:shown(p.x,p.y)
end
--- Those close enough behind the party to come through stairs with it, the closest first. A king stays in his hall,
--- and nothing that magic called leaves its place.
function B:hunters(x,y)
  local list = {}
  for _,a in ipairs(self.actors) do
    if a.mind and a.mind.state == "hunt" and not a.p.owner and not a.mind.role.proud and (a.found or a.target) then
      local d = apart(a.d.x,a.d.y,x,y)
      if d <= heels then
        -- A hunter must actually reach the stairs before the party gets away.
        -- Use current collision, not the planning grid that assumes doors can open.
        local px,py = a.d.x,a.d.y
        local path,arrives = G.path(self.scene:grid(),nil,px,py,x,y)
        local length = 0
        for _,point in ipairs(path) do
          length = length+apart(px,py,point[1],point[2])
          px,py = point[1],point[2]
        end
        if arrives and length <= heels then list[#list+1] = {a.id,length} end
      end
    end
  end
  table.sort(list,function(m,n) return m[2] < n[2] or m[2] == n[2] and m[1] < n[1] end)
  for i,row in ipairs(list) do list[i] = row[1] end
  return list
end
--- They arrive one after another and know whom they are after.
function B:pursue(ids)
  local lead = W.lead(self.world)
  for i,id in ipairs(ids) do
    local a = self.byId[id]
    if a then
      N.rouse(self,a,lead.x,lead.y,false)
      self:busy(a,0.8+0.5*i)
    end
  end
end
--- Something made a sound. See mind.lua for who cares.
function B:noise(x,y,radius,kind,by,side) N.hear(self,x,y,radius,kind,by,side) end

-- Whether an enemy is out of reach and on the way out of the fight: running, giving ground, or walking off.
local function leaving(a,other,d)
  if d <= a.weapon.reach then return false end
  local m,o = other.mind,other.d
  if m and (m.state == "flee" or m.state == "run" or m.step) then return true end
  if o.mm_hold then return false end
  local q = o.mm_route and o.mm_route.points[o.mm_route.at] or {o.targetx,o.targety}
  local far = apart(o.x,o.y,q[1],q[2])
  return far > 10 and ((q[1]-o.x)*(o.x-a.d.x)+(q[2]-o.y)*(o.y-a.d.y))/(far*max(1,d)) > 0.5
end
-- How much someone wants this enemy. Lower is better. The player's choice of target decides first.
-- fights: with a melee weapon. They let go of whoever leaves while another enemy stands close by.
local function appeal(self,a,other,d,fights)
  local want,o = a.orders.target,other.p
  if fights and want ~= "weak" and leaving(a,other,d) then d = d+100
  elseif other.id == a.target then d = d*0.7 end      -- keep a fight unless something is clearly closer
  if want == "weak" then d = d*0.3+200*o.health/other.stats.maxHealth
  elseif want == "shooters" and not other.weapon.range and other.stats.maxMana <= 0 then d = d+400
  elseif want == "leader" then
    local lead = self.byId[self.world.leader]
    if lead and lead ~= a and other.id ~= (lead.order and lead.order.attack or lead.target or lead.found) then d = d+400 end
  end
  local charge = a.orders.stance == "protect" and a.orders.with
  if charge and other.target ~= charge and other.found ~= charge then d = d+150 end
  return d
end
-- How far the attack spell reaches that someone may cast at will. It is free, so they never run out. 0 without one.
local function volt(a)
  local range = 0
  for id in pairs(a.p.auto) do
    if D.abilities[id].role == "cantrip" then range = max(range,Q.ability(a.p,id).range) end
  end
  return range
end
-- One of the company who fights hand to hand and stands.
local function brawler(o) return not o.foe and o.p.state == "up" and not o.weapon.range and volt(o) == 0 end
-- On Defensive nobody opens a fight from afar. Archers and casters join in once it has begun.
local function waits(self,a,other)
  if not a.foe and (other.mind and other.mind.role.prey or a.orders.sneak and N.unaware(other)) then return true end
  return not a.foe and stance(a).waits and (not self.fighting or N.unaware(other))
end
-- The set someone would strike with: the player's choice, or the first with a melee weapon.
local function blade(a)
  local sets = a.stats.kit.sets
  local function melee(set) local def = sets[set].mainDef return def and not def.range and set end
  if a.p.pin then return melee(a.p.pin) or nil end
  return melee(a.set) or melee(1) or melee(2) or nil
end
-- The fighter who has come close enough to strike someone and is after them. Shooting and casting at one only gives
-- them time. Left alone are those told not to fight, those with another order, and those without a melee weapon.
local function beset(self,a)
  if a.foe or a.p.owner or a.going or a.order and not a.order.attack then return nil end
  if not a.order and (a.orders.quiet or stance(a).passive) then return nil end
  local set = blade(a)
  if not set then return nil end
  local best,least
  for _,o in ipairs(self.actors) do
    if o.foe and not o.weapon.range and (o.target == a.id or o.found == a.id) and (not a.order or a.order.attack == o.id) then
      local d = apart(a.d.x,a.d.y,o.d.x,o.d.y)
      local most = o.weapon.reach+(a.beset == o.id and not stance(a).keep and 30 or 12)
      if fixed(self,a) then most = min(most,a.stats.kit.sets[set].mainDef.reach) end
      if d <= most and (not least or d < least) and self:sees(a,o.id) then best,least = o.id,d end
    end
  end
  return best
end

-- Whom someone without orders fights. Behaviour, formation and a cease fire say how far they go for it.
local function pick(self,a)
  local best,least
  local s,o = stance(a),a.orders
  if s.passive and not a.foe then return nil end
  local range = max(a.weapon.range or 0,volt(a))*0.9   -- someone who may cast at will fights from further away
  if range > 0 and a.beset then return a.beset end
  if range <= engage then range = 0 end
  local guide = company(self,a)
  local px,py = a.post[1],a.post[2]
  if guide and not a.p.owner then px,py = guide.d.x,guide.d.y end
  local leash = o.line and D.strict[self.world.formation.strict][3]
  for _,other in ipairs(self.actors) do   -- game is only hunted on order, and those who sneak do not start a fight
    if other.foe ~= a.foe and not (other.mind and (other.mind.role.prey or a.orders.sneak and N.unaware(other))) then
      local d = apart(a.d.x,a.d.y,other.d.x,other.d.y)
      local home = apart(px,py,other.d.x,other.d.y)
      local near
      if o.quiet then near = d <= max(close,a.weapon.range and 0 or a.weapon.reach) and not N.unaware(other)
      elseif range > 0 then near = d <= range and not waits(self,a,other)
      elseif leash then near = d <= a.weapon.reach+8 or home <= leash+min(a.weapon.reach,F.arm)   -- long weapons do not run out before the front
      else near = d <= s.engage and home <= s.chase end
      if near then
        local n = appeal(self,a,other,d,not a.foe and range == 0 and not a.weapon.range)
        if (not best or n < least) and self:sees(a,other.id) then best,least = other.id,n end
      end
    end
  end
  return best
end

-- Whether an archer or caster shoots past this friend: someone directly in front of them, or in formation anyone of the
-- ranks before them. Those ranks stand close by and keep still.
-- Of the enemies only an adept (see D.roles) knows how to do that with a spell. more: extra distance.
local function past(self,a,o,x,y,spell,more)
  if spell and a.foe and not (a.mind and a.mind.role.adept) then return false end
  local d = apart(x,y,o.d.x,o.d.y)
  if d <= (spell and afar or shoulder)+(more or 0) then return true end
  if not a.orders.line or not o.orders.line then return false end
  local formation = self.world.formation
  if a.foe then return d <= F.file and F.front(o.p,o.stats.kit) and not F.front(a.p,a.stats.kit),true end
  if d > F.file*max(1,formation.spacing) then return false end
  if formation.shape == "custom" and a.orders.face then   -- whoever has their place further forward
    local fx,fy = -math.sin(a.orders.face),math.cos(a.orders.face)
    return (o.post[1]-a.post[1])*fx+(o.post[2]-a.post[2])*fy >= 14,true
  end
  return o.p.owner ~= nil or F.rank(o.p,o.stats.kit) < F.rank(a.p,a.stats.kit),true
end
-- How far along the way someone friendly stands between the shooter and the target, those left out that are
-- shot past. What an area or a line is made of never comes here. The second result says that the shot passes over ranks.
local function obstructed(self,a,x1,y1,x2,y2,ignore,spell)
  if Rules.spares(self.world.rules,not spell) then return false end
  local dx,dy = x2-x1,y2-y1
  local length,over = max(1,sqrt(dx*dx+dy*dy)),nil
  for _,o in ipairs(self.actors) do
    if o ~= a and o.foe == a.foe and o.id ~= ignore then
      local along = ((o.d.x-x1)*dx+(o.d.y-y1)*dy)/length
      if along > 0 and along < length and math.abs((o.d.x-x1)*dy-(o.d.y-y1)*dx)/length < touch+6 then
        local clear,ranks = past(self,a,o,x1,y1,spell)
        if not clear then return along end
        over = over or ranks
      end
    end
  end
  return false,over
end

-- Whether a friend is about to set this place on fire or worse. Nobody runs into that on purpose.
local function doomed(self,a,x,y)
  local rules = self.world.rules
  if rules.friendly == false then return false end
  for _,o in ipairs(self.actors) do
    if o.foe == a.foe then
      local c = o.phase == "cast" and o.casting or o.order and o.order.cast and {ability=o.order.cast,x=o.order.x,y=o.order.y}
      local def = c and c.x and D.abilities[c.ability]
      if def and Rules.spares(rules,def.volley ~= nil) then def = nil end
      if def and def.target == "circle" and (def.blast or def.volley) and apart(c.x,c.y,x,y) <= def.radius+16
          and apart(o.d.x,o.d.y,c.x,c.y) <= def.range+20 then return true end
      if def and def.target == "line" and o ~= a and o.phase == "cast" then
        local length = max(1,apart(o.d.x,o.d.y,c.x,c.y))
        local dx,dy = (c.x-o.d.x)/length,(c.y-o.d.y)/length
        local along = (x-o.d.x)*dx+(y-o.d.y)*dy
        if along > 0 and along < def.range and math.abs((x-o.d.x)*dy-(y-o.d.y)*dx) <= def.width+12 then return true end
      end
    end
  end
  for _,b in ipairs(self.scene.bolts) do
    local by = b.blast and self.world.people[b.blast.by]
    if by and not Rules.spares(rules) and (by.side == "foe") == a.foe and apart(b.blast.x,b.blast.y,x,y) <= D.abilities[b.blast.ability].radius+16 then return true end
  end
  return false
end

-- ------------------------------------------------------------ outcomes
function B:float(id,text,r,g,b,size)
  local p = self.world.people[id]
  self.floats[#self.floats+1] = {x=p.x,y=p.y-26-#self.floats%3*9,text=text,r=r,g=g,b=b,t=1.1,size=size or 1,id=id}
end

--- Remember that something happened, and pass it on to whoever keeps a log.
function B:note(e)
  self.history[#self.history+1] = e
  if #self.history > 400 then table.remove(self.history,1) end
  if self.hooks.record then self.hooks.record(e) end
end

--- Show and react to events that the rules have already applied, in their order.
function B:apply(events)
  local people,later = self.world.people,{}
  -- What the log has in its own words is not taken down a second time. Nobody out of sight has a name.
  local function shout(text) self.hooks.say(text,true) end
  local function called(p) return (p.side == "party" or self.scene:shown(p.x,p.y)) and p.name or "Someone you cannot see" end
  for _,e in ipairs(events) do
    local p,a = people[e.id],self.byId[e.id]
    self:note(e)
    if (e.type == "attack" or e.type == "damage") and p.side == "party" and people[e.by] and people[e.by].side == "foe" then
      self.struck[e.id] = self.world.clock
    end
    if e.type == "attack" then
      local by = people[e.by]
      if a and a.mind and by.side ~= p.side then N.struck(self,a,by.x,by.y) end
      if p.side == "party" and by.side == "foe" then   -- see glean
        self.calm = 0
        if not self.scene:shown(by.x,by.y) then
          local spots = self.ambush[e.by] or {}
          local seen = false
          for _,s in ipairs(spots) do if s[1] == p.x and s[2] == p.y then seen = true break end end
          if not seen then spots[#spots+1] = {p.x,p.y} end
          self.ambush[e.by] = spots
        else self.ambush[e.by] = nil end
      end
      if (self.clatter or 0) <= 0 then   -- fighting is loud
        self.clatter = 0.5
        self:noise(p.x,p.y,230,"fight",a,p.side == "foe" and N.role(p).side or by.side == "foe" and N.role(by).side or nil)
      end
      if e.result == "miss" then self:float(e.id,"miss",0.8,0.8,0.8) self.hooks.sound("cqcMiss",6,p)
      elseif e.result == "block" then self:float(e.id,"blocked",0.6,0.8,1) self.hooks.sound("cqcParry",3,p)
      elseif e.result == "parry" then
        self:float(e.id,"parried",0.6,0.8,1)
        self.hooks.sound("cqcParry",3,p)
        if a then a.guarding = 0.3 end
      else self.hooks.sound("cqcHit",5,p) end
      if e.friendly and e.result == "hit" and (p.side == "party" or self.scene:shown(p.x,p.y)) then
        shout(called(by) .. " hit " .. p.name .. " by accident")
      end
    elseif e.type == "damage" then
      self:float(e.id,e.amount < 0.5 and "no effect" or string.format("-%.0f%s",e.amount,e.crit and "!" or ""),1,e.crit and 0.8 or e.fire and 0.6 or 0.35,e.fire and 0.1 or 0.3,e.crit and 1.4 or 1)
      if a and a.phase == "tend" then a.phase,a.order = nil,nil end
      if a and a.phase == "cast" and e.amount > 0 then
        local ok,chance,roll = A.steady(self.world,e.id,a.casting.ability,e.amount)
        if not ok then
          A.falter(self.world,e.id,a.casting.ability)
          self:float(e.id,"interrupted",1,0.5,0.9)
          self:note({type="interrupted",id=e.id,by=e.by,ability=a.casting.ability,chance=chance,roll=roll})
          if a.order and a.order.cast then a.order,a.post = nil,{a.d.x,a.d.y} end
          a.phase,a.target = nil,nil
          a.scan = max(a.scan,0.3)
        end
      end
      if a and a.phase == "call" and e.amount >= a.stats.maxHealth*0.07 then   -- a hard blow takes the horn from the lips
        a.phase,a.mind.patience = nil,a.mind.clock+5
        self:float(e.id,"horn stopped",1,0.5,0.9)
        self:note({type="silenced",id=e.id})
      end
      if a and e.amount > 0 then A.shaken(self.world,e.id,e.amount,later) end
    elseif e.type == "wound" then self:float(e.id,P.describe(e,p),1,0.6,0.3)
    elseif e.type == "poisoned" then
      self:float(e.id,P.venomWords[e.dose],0.6,0.9,0.3)
      if a then a.stats = P.stats(self.world,e.id) end
      if e.worse and p.side == "party" then self.hooks.say(p.name .. " is now " .. P.venomWords[e.dose]) end
    elseif e.type == "cured" then
      if a then a.stats = P.stats(self.world,e.id) end
      if p.side == "party" then
        self.hooks.say(e.by and e.by ~= e.id and people[e.by].name .. " cured " .. p.name .. " of the poison" or e.by and p.name .. " is cured of the poison" or p.name .. " is no longer poisoned")
      end
    elseif e.type == "splinted" then
      if a then a.stats = P.stats(self.world,e.id) end
      self.hooks.say(people[e.by].name .. " splinted " .. (e.by == e.id and "their own " or p.name .. "'s ") .. (e.region == "torso" and "ribs" or e.region))
    elseif e.type == "drank" then
      local drink = D.items[e.def].drink
      if e.amount > 0 then self:float(e.id,string.format("+%.0f%s",e.amount,drink.mana and " mana" or ""),drink.mana and 0.5 or 0.45,drink.mana and 0.7 or 1,drink.mana and 1 or 0.5) end
      if a then a.stats = P.stats(self.world,e.id) end
    elseif e.type == "broken" then
      self:refresh(e.id)
      if p.side == "party" then shout(p.name .. "'s " .. e.title:lower() .. " broke") end
    elseif e.type == "tended" then
      self.hooks.say(people[e.by].name .. (e.stable and " stabilized " or " treated ") .. p.name)
    elseif e.type == "healed" then
      self:float(e.id,string.format("+%.0f",e.amount),0.45,1,0.5)
      self:flash(p.x,p.y,24,{0.5,1,0.55})
    elseif e.type == "mended" then self.hooks.say(people[e.by].name .. " healed " .. p.name .. "'s " .. P.describe(e))
    elseif e.type == "effect" then
      local def = D.effects[e.effect]
      if a then
        a.stats = P.stats(self.world,e.id)
        if def.calm and (a.phase == "windup" or a.phase == "cast" and A.harms(D.abilities[a.casting.ability])) then
          a.phase,a.target,a.offphase = nil,nil,nil
          if a.order and a.order.cast then a.order = nil end
        end
      end
      self:float(e.id,def.title:lower(),def.colour[1],def.colour[2],def.colour[3])
    elseif e.type == "ended" then self:float(e.id,D.effects[e.effect].title:lower() .. " ends",0.7,0.7,0.75)
    elseif e.type == "shaken" then shout(p.name .. " lost concentration on " .. D.abilities[e.ability].title)
    elseif e.type == "strained" then self.hooks.say(p.name .. " is too tired to keep " .. D.abilities[e.ability].title .. " active")
    elseif e.type == "summoned" then
      self:enter(e.id)
      self:flash(p.x,p.y,34,{0.6,0.75,1})
      self.hooks.say(people[e.by].name .. " summoned a " .. p.name:lower())
    elseif e.type == "vanish" then
      self:leave(e.id)
      self:flash(p.x,p.y,34,{0.6,0.75,1})
    elseif e.type == "gathered" then self:float(e.id,"+1 " .. D.items[e.def].title:lower(),0.75,0.95,0.55)
    elseif e.type == "worked" then
      if a then a.post = {a.d.x,a.d.y} end
      self.hooks.say(p.name .. (e.why and " stopped: " .. e.why or " finished " .. (e.what or "gathering")))
    elseif e.type == "made" then
      self:float(e.id,"+" .. e.count .. " " .. D.items[e.def].title:lower(),0.75,0.95,0.55)
      if a then self:refresh(e.id) end
    elseif e.type == "spoiled" then
      self:float(e.id,"spoiled",1,0.6,0.4)
      self.hooks.say(p.name .. " failed to make it, and the materials are lost")
    elseif e.type == "patched" then
      self:float(e.id,"repaired",0.75,0.95,0.55)
      self:refresh(e.holder)
    elseif e.type == "stripped" then
      local list = {}
      for _,row in ipairs(e.got) do if row[2] > 0 then list[#list+1] = row[2] .. " " .. D.items[row[1]].title:lower() end end
      self:float(e.id,"+" .. table.concat(list,", "),0.75,0.95,0.55)
    elseif e.type == "cut" then
      self:float(e.id,e.whole and "+1 " .. D.items[e.def].title:lower() or "ruined",e.whole and 0.75 or 1,e.whole and 0.95 or 0.6,0.5)
      self.hooks.say(p.name .. (e.whole and " harvested " .. D.items[e.def].title:lower() or " failed to harvest the " .. D.items[e.def].title:lower() .. ", and it is ruined"))
    elseif e.type == "ate" then
      local left,days = X.stores(self.world)
      if days < 2 and self.world.clock >= (self.told or 0) then   -- early enough to turn back
        self.told = self.world.clock+360
        self.hooks.say(left == 0 and "You ate your last ration" or "You only have " .. left .. (left == 1 and " ration" or " rations") .. " left")
      end
    elseif e.type == "shaft" then shout("The shaft on floor " .. e.floor .. " is open. You can now use it to travel to and from the frontier camp")
    elseif e.type == "hungry" then self.hooks.say(p.name .. " is hungry and nobody has a ration")
    elseif e.type == "knit" then self.hooks.say(p.name .. "'s " .. P.describe({kind=e.kind,region=e.region,severity=1}) .. " has healed")
    elseif e.type == "rise" then
      self:enter(e.id)
      self.hooks.say(p.name .. " is back on their feet")
    elseif e.type == "down" then
      self:leave(e.id)
      N.fell(self,p)
      self.hooks.say(called(p) .. " is down" .. (p.side == "party" and " and will die without treatment" or "") .. self:learn(e.id,e.by))
    elseif e.type == "death" then
      self:leave(e.id)
      N.fell(self,p)
      local gained = self:learn(e.id,e.by)
      self.hooks.say(called(p) .. " was killed (" .. e.cause:lower() .. ")" .. gained .. (W.succeed(self.world) and W.lead(self.world) ~= p and ". " .. W.lead(self.world).name .. " is now the leader" or ""))
    end
  end
  if #later > 0 then self:apply(later) end
  W.sweep(self.world)
  if not self.fallen and #W.party(self.world,true) == 0 then
    self.fallen = true
    self.hooks.say("Your whole party is down")
  end
end

--- Share experience for an enemy that is out of the fight. Returns what to add to the message.
function B:learn(id,by)
  local p = self.world.people[id]
  if p.side == "foe" and not p.paid and self.scene:shown(p.x,p.y) then Y.slain(self.world,p,P.maxHealth(p)) end
  local amount,ready = W.defeat(self.world,id,by)
  if not amount then return "" end
  local names = {}
  for i,who in ipairs(ready) do names[i] = self.world.people[who].name end
  return ". Everyone gets " .. amount .. " experience" .. (#names > 0 and ". " .. table.concat(names," and ") .. " can level up (" .. Prefs.label("c") .. ")" or "")
end

--- A short light on the ground.
function B:flash(x,y,radius,tint) self.flashes[#self.flashes+1] = {x=x,y=y,radius=radius,tint=tint,t=0.45} end

--- Whether an enemy has gone for someone in the last seconds.
function B:attacked(id) return self.struck[id] ~= nil and self.world.clock-self.struck[id] <= 2.5*W.pace end

-- Where a blow comes from. Someone who has noticed nothing yet is open from every side.
local function bearing(other,v,x,y)
  if other and N.unaware(other) then return "rear",true end
  return C.side(other and other.d.rotation or v.facing,v.x,v.y,x,y)
end

--- How likely someone is to be on target as things stand now, in percent. The same numbers as for the real attack.
--- weapon: instead of what they hold. weak: whether they are too tired, else from their stamina. more: from an ability.
function B:chance(a,id,weapon,weak,more)
  local v,other = self.world.people[id],self.byId[id]
  local tx,ty = v.x,v.y
  weapon = weapon or a.weapon
  if weak == nil then weak = not weapon.spell and a.p.stamina < weapon.cost end
  local how = {weapon=weapon,weak=weak,accuracy=more or 0,distance=max(1,apart(a.d.x,a.d.y,tx,ty)),side=(bearing(other,v,a.d.x,a.d.y))}
  if weapon.range then
    how.moving = other ~= nil and sqrt(other.vx^2+other.vy^2) > 20
    local _,over = obstructed(self,a,a.d.x,a.d.y,tx,ty,id,not weapon.ammo)   -- over the heads of others it is harder
    how.accuracy = how.accuracy-(over and B.over or 0)
  else how.pair,how.hand = a.off,a.off and "main" or nil end
  return C.accuracy(self.world,a.id,id,how)
end

-- Whoever backs away on purpose keeps their eyes on the enemy: those told to, those who fall back hurt, and archers and
-- skirmishers with their few steps. Everybody else who walks off turns their back.
local function retiring(a) return a.orders.back and a.going or a.falling and a.falling.x ~= nil end
local function stepping(a) return a.legs and a.legs.step ~= nil or a.mind and a.mind.step ~= nil or false end
-- The guard stays up until the last of such steps is done, unless they then walk off.
local function guarded(a) return retiring(a) or stepping(a) or not a.going and (a.settling or 0) > 0 end
-- The closest enemy with a melee weapon who is up to something, within range.
local function menace(self,a,range)
  local near,least
  for _,o in ipairs(self.actors) do
    if o.foe ~= a.foe and not o.weapon.range and not o.stats.calm and not N.unaware(o) then
      local d = apart(a.d.x,a.d.y,o.d.x,o.d.y)
      if d <= range and (not least or d < least) and self.scene:clearLine(a.d.x,a.d.y,o.d.x,o.d.y) then near,least = o,d end
    end
  end
  return near
end

-- Whether someone can strike out of turn now: weapon in hand, on their feet, not on their way, and with breath left.
local function ready(a)
  local m = a.mind
  return a.p.state == "up" and not a.weapon.range and (a.react or 0) <= 0 and not a.stats.calm and not a.p.carries
    and (not a.phase or a.phase == "windup" or a.phase == "recover") and (not a.going or a.orders.back)
    and (not a.order or a.order.attack) and not (stance(a).passive and not a.order) and a.p.stamina >= a.weapon.cost
    and not (m and (m.state ~= "hunt" or m.step))
end
local strike,begin
-- One blow out of turn. It takes the place of the one being prepared, costs as much, and is never answered by another.
local function react(self,a,other,kind)
  a.react = again
  local distance = apart(a.d.x,a.d.y,other.d.x,other.d.y)
  C.commit(self.world,a.id,a.weapon)
  self:float(a.id,kind == "riposte" and "riposte" or "free attack",1,0.85,0.4)
  strike(self,a,other.id,{weak=false,distance=distance,reaction=kind})
  if self.byId[a.id] == a and a.phase ~= "recover" then begin(a,"recover",a.weapon.recover) end
end
-- People who turned their back on an enemy they were fighting and have just walked out of reach. One blow for each time,
-- however many stood around them, from the closest who can.
local function exposed(self,dt)
  local people = {}
  for i,a in ipairs(self.actors) do people[i] = a end
  for _,a in ipairs(people) do
    a.react,a.caught = max(0,(a.react or 0)-dt),max(0,(a.caught or 0)-dt)
    a.settling = stepping(a) and 0.4 or max(0,(a.settling or 0)-dt)
    local walked = apart(a.d.x,a.d.y,a.ox or a.d.x,a.oy or a.d.y)
    if self.byId[a.id] == a and a.caught <= 0 and not a.d.mm_hold and walked > 20*dt and walked < 40+400*dt and not guarded(a) then
      local best,least
      for _,o in ipairs(people) do
        -- A direct order supersedes the last perception scan, even before the next one.
        local opponent = o.order and o.order.attack or o.target or o.found
        if o.foe ~= a.foe and self.byId[o.id] == o and ready(o) and opponent == a.id then
          local reach = o.weapon.reach+6
          local before,now = apart(a.ox,a.oy,o.ox or o.d.x,o.oy or o.d.y),apart(a.d.x,a.d.y,o.d.x,o.d.y)
          if before <= reach and now > reach and ((a.d.x-a.ox)*(a.ox-o.d.x)+(a.d.y-a.oy)*(a.oy-o.d.y)) > 0.3*walked*before
              and C.side(o.d.rotation,o.d.x,o.d.y,a.d.x,a.d.y) ~= "rear" and (not least or now < least)
              and self.scene:clearLine(o.d.x,o.d.y,a.d.x,a.d.y) then best,least = o,now end
        end
      end
      if best then
        a.caught = caught
        react(self,best,a,"opportunity")
        if not a.foe and not a.p.owner and not self.warned then
          self.warned = true
          self.hooks.say(a.p.name .. " walked away from an enemy, who got a free attack. Hold Alt and right-click to back away safely")
        end
      end
    end
  end
end

function strike(self,a,id,how)
  local v,other = self.world.people[id],self.byId[id]
  if not how.weapon then how.weapon,how.item,how.hand = a.weapon,a.item,a.off and "main" or nil end
  if how.weak == nil then how.weak = a.weak or false end
  how.pair = how.hand and a.off
  how.side,how.surprise = bearing(other,v,how.fromx or a.d.x,how.fromy or a.d.y)
  if other and other.phase ~= "switch" and other.phase ~= "busy" and not other.weapon.range then
    how.guard,how.guardItem = other.weapon,other.item
  end
  how.unready = other and (other.phase == "switch" or other.phase == "busy")
  how.guarded = other and guarded(other)
  local events = {}
  local attack = C.resolve(self.world,a.id,id,how,events)
  self:apply(events)
  if attack and attack.result == "parry" and not attack.friendly and not how.reaction and self.byId[a.id] == a and self.byId[id] == other and ready(other)
      and apart(a.d.x,a.d.y,other.d.x,other.d.y) <= other.weapon.reach+10
      and P.chance(self.world,P.riposte(other.p,other.stats,other.weapon)) then react(self,other,a,"riposte") end
  return attack and attack.result
end

--- Loose an arrow or a bolt of magic toward a point. It hits whatever it touches first, friend or foe.
function B:loose(a,x,y,target,weapon)
  local b = self.scene:fire(a.d.x,a.d.y,x,y)
  if not b then return end
  weapon = weapon or a.weapon
  b.fromx,b.fromy = a.d.x,a.d.y
  b.by,b.target,b.weapon,b.item,b.speed,b.left,b.weak = a,target,weapon,not weapon.spell and a.item or nil,weapon.speed,weapon.range*1.15,a.weak
  self.hooks.sound("cqcMiss",6,a.p)
  return b
end

-- extra: accuracy, force and power added by an ability, and the tint of a spell.
local function shoot(self,a,target,weapon,extra)
  local w,v = self.world,target.p
  weapon,extra = weapon or a.weapon,extra or {}
  local distance = max(1,apart(a.d.x,a.d.y,v.x,v.y))
  a.weak = false
  if weapon.ammo then P.spend(w,a.id,weapon.ammo) a.away = nil end
  if not extra.paid then a.weak = C.commit(w,a.id,weapon) end
  local chance = self:chance(a,target.id,weapon,a.weak,extra.accuracy)
  local sure,roll = P.test(w,chance)
  local time = min(0.8,distance/weapon.speed)
  local x,y = v.x+target.vx*time,v.y+target.vy*time
  if not sure then   -- wide by more than a body, to a random side
    self:note({type="wide",id=target.id,by=a.id,weapon=weapon.title,chance=chance,roll=roll})
    local off = (24+P.dice(w,40))*(P.dice(w,2) == 1 and 1 or -1)
    x,y = x-(v.y-a.d.y)/distance*off,y+(v.x-a.d.x)/distance*off
  end
  local b = self:loose(a,x,y,target.id,weapon)
  if b then b.wide,b.ammo,b.force,b.power,b.tint,b.chance,b.roll = not sure,not I.endless(w,a.id,weapon.ammo) and weapon.ammo or nil,extra.force,extra.power,extra.tint,chance,roll end
end

-- First body on the path of an arrow or a bolt between two points.
function B:hit(b,x1,y1,x2,y2)
  if not b.weapon then return false end
  local dx,dy = x2-x1,y2-y1
  local length2 = dx*dx+dy*dy
  local first,at
  for _,o in ipairs(self.actors) do
    local clear = o.foe == b.by.foe and o.id ~= b.target and (Rules.spares(self.world.rules,b.weapon.ammo ~= nil) or past(self,b.by,o,b.fromx,b.fromy,not b.weapon.ammo,not b.weapon.ammo and flight))
    if o ~= b.by and not clear then
      local t = length2 > 0 and max(0,min(1,((o.d.x-x1)*dx+(o.d.y-y1)*dy)/length2)) or 0
      if apart(o.d.x,o.d.y,x1+dx*t,y1+dy*t) < touch and (not at or t < at) then first,at = o,t end
    end
  end
  if not first then return false end
  b.x,b.y,b.victim = x1+dx*at,y1+dy*at,first.id
  strike(self,b.by,first.id,{weapon=b.weapon,item=b.item,weak=b.weak or false,force=b.force,power=b.power,sure=true,chance=b.chance,roll=b.roll,stray=first.id ~= b.target,fromx=b.x-b.dx*50,fromy=b.y-b.dy*50})
  return true
end

-- ------------------------------------------------------------ behaviour
local function stand(a) a.d.targetx,a.d.targety,a.d.mm_hold = a.d.x,a.d.y,true end
local function face(a,x,y) a.d.rotation = math.atan2(a.d.x-x,y-a.d.y) end
local function go(a,x,y,dt)
  a.repath = a.repath-dt
  a.d.mm_hold = false
  if a.repath <= 0 then a.d.targetx,a.d.targety,a.repath = x,y,0.35 end
end
-- Haste and cold change how long everything takes.
function begin(a,phase,time)
  time = time/a.stats.quick
  a.phase,a.t,a.full,a.repath = phase,time,time,0
end

-- A hard knock ends whatever somebody was about to do. They need a moment before they can do anything else.
local function upset(self,id,by)
  local o = self.byId[id]
  if not o then return end
  if o.phase == "cast" then
    A.falter(self.world,id,o.casting.ability)
    self:float(id,"interrupted",1,0.5,0.9)
    self:note({type="interrupted",id=id,by=by,ability=o.casting.ability})
    if o.order and o.order.cast then o.order,o.post = nil,{o.d.x,o.d.y} end
  elseif o.phase == "call" then
    o.mind.patience = o.mind.clock+5
    self:float(id,"horn stopped",1,0.5,0.9)
    self:note({type="silenced",id=id})
  end
  o.target,o.offphase = nil,nil
  o.react = max(o.react or 0,1.5)
  begin(o,"recover",0.5)
end

B.hands = {go=go,stand=stand,face=face,begin=begin,brawler=brawler}   -- for mind.lua
B.affect = A.affect

-- The second weapon keeps its own time while its owner is committed to a melee.
local function second(self,a,dt)
  -- The main hand may already be recovering when Sanctuary starts.
  if a.stats.calm then a.offphase = nil return end
  local target = a.target and self.world.people[a.target]
  local distance = target and target.state ~= "dead" and apart(a.d.x,a.d.y,target.x,target.y)
  if a.offphase then
    a.offt = a.offt-dt
    if a.offt > 0 then return end
    local phase = a.offphase
    a.offphase = nil
    if phase ~= "windup" then return end
    if distance and distance <= a.off.reach+10 and self.scene:clearLine(a.d.x,a.d.y,target.x,target.y) then
      strike(self,a,a.target,{weapon=a.off,item=a.offItem,hand="off",weak=a.offweak or false,distance=distance})
    end
    if a.off then a.offphase,a.offt = "recover",a.off.recover*(a.offweak and 2 or 1.4)/a.stats.quick end
  elseif (a.phase == "windup" or a.phase == "recover") and distance and distance <= a.off.reach then
    a.offweak = C.commit(self.world,a.id,a.off)
    a.offphase,a.offt = "windup",(a.off.windup+0.15)/a.stats.quick
  end
end

-- ------------------------------------------------------------ abilities
-- Volley: each arrow falls somewhere in the circle and may find anyone who stands there.
local function volley(self,a,def,view)
  local world,weapon = self.world,a.weapon
  local there = {}
  for _,list in ipairs({view.hits,view.risk}) do for _,id in ipairs(list) do there[#there+1] = id end end
  a.away = nil
  for _=1,min(def.volley,P.kit(world,a.id).count[weapon.ammo] or 0) do
    P.spend(world,a.id,weapon.ammo)
    local id = #there > 0 and P.chance(world,65) and there[P.dice(world,#there)]
    local p = id and world.people[id]
    if p and p.state ~= "dead" then strike(self,a,id,{weapon=weapon,item=a.item,weak=false,sure=true,stray=p.side == a.p.side})
    else
      local angle,r = P.dice(world,628)/100,sqrt(P.dice(world,1000)/1000)*def.radius
      local x,y = view.x+r*math.cos(angle),view.y+r*math.sin(angle)
      self:flash(x,y,8,{0.85,0.8,0.65})
      if P.chance(world,65) and not I.endless(world,a.id,weapon.ammo) and G.fits(self.scene:grid(),x,y) then W.scatter(world,weapon.ammo,x,y,self.spent) end
    end
  end
  self:flash(view.x,view.y,def.radius,{0.85,0.8,0.65})
end

-- The moment a cast completes. Everything is judged again, because the fight went on meanwhile.
local function release(self,a,c)
  local world,def = self.world,Q.ability(a.p,c.ability)
  local ordered = a.order and a.order.cast ~= nil
  local why = A.refusal(world,a.id,c.ability)
  local view = not why and A.survey(world,a.id,c.ability,c)
  if view and view.ok and view.far and (def.target == "enemy" or def.target == "ally") then   -- a step away does not save anyone
    local near = apart(a.d.x,a.d.y,view.x,view.y) <= view.range*1.1+8 and self.scene:clearLine(a.d.x,a.d.y,view.x,view.y)
    if not near then self:float(a.id,"out of reach",0.8,0.8,0.8) return end   -- an order goes after them
  end
  local shot = def.shot or def.bolt
  if shot and view and view.ok and obstructed(self,a,a.d.x,a.d.y,view.x,view.y,c.id,def.bolt) then
    self:float(a.id,"no clear line",0.8,0.8,0.8)
    if ordered then a.order = nil end
    return
  end
  if ordered then a.order,a.post = nil,{a.d.x,a.d.y} end
  if why or not view.ok then   -- nothing is spent on what is no longer needed
    self:note({type="spared",id=a.id,ability=c.ability})
    if not c.auto then self.hooks.say(why or view.reason) else self:float(a.id,"not needed",0.8,0.8,0.8) end
    return
  end
  A.pay(world,a.id,c.ability)
  if def.school or def.target == "circle" then self:noise(a.d.x,a.d.y,200,"noise",a) end
  if def.target == "circle" and not def.flies then self:flash(view.x,view.y,def.radius,def.tint or {0.9,0.85,0.7}) end
  self:note({type="cast",id=a.id,ability=c.ability,target=c.id,auto=c.auto})
  local power = A.power(world,a.id,c.ability)
  if def.strike then
    for _,id in ipairs(view.hits) do
      local p = world.people[id]
      -- A spirit is gone at once when the same blow has just felled its owner.
      local result
      if p and self.byId[a.id] then
        local shield = def.strike.shield
        result = strike(self,a,id,{force=def.strike.force,pen=def.strike.pen,weak=false,weapon=shield and D.bash or nil,item=shield and a.stats.kit.shieldItem or nil})
        if shield and result ~= "hit" then p = nil elseif shield and world.people[id] and p.state == "up" then upset(self,id,a.id) end
      end
      if def.inflict and p and self.byId[id] and p.state == "up" then
        local events = {}
        A.inflict(world,id,def.inflict,a.id,c.ability,def.lasts,events)
        self:apply(events)
      end
    end
    for _,id in ipairs(view.risk) do   -- friends see it coming and duck, not always in time
      if world.people[id] and self.byId[a.id] and self.byId[id] then
        strike(self,a,id,{force=def.strike.force,pen=def.strike.pen,weak=false,stray=true,accuracy=-B.duck})
      end
    end
  elseif def.shot then shoot(self,a,self.byId[c.id],a.weapon,{paid=true,force=def.shot.force,accuracy=def.shot.accuracy})
  elseif def.volley then volley(self,a,def,view)
  elseif def.bolt then shoot(self,a,self.byId[c.id],def.bolt,{paid=true,power=power,tint=def.tint})
  elseif def.flies then
    local b = self.scene:fire(a.d.x,a.d.y,view.x,view.y)
    local blast = {by=a.id,ability=c.ability,x=view.x,y=view.y,power=power}
    if b then b.speed,b.left,b.tint,b.blast,b.large = def.flies,apart(a.d.x,a.d.y,view.x,view.y),def.tint,blast,true
    else self:burst(blast) end
  else
    local events = {}
    A.apply(world,a.id,c.ability,c,events,power)
    if def.blink then
      local d = a.d
      self:flash(d.x,d.y,26,def.tint) self:flash(a.p.x,a.p.y,34,def.tint)
      d.x,d.y,d.targetx,d.targety = a.p.x,a.p.y,a.p.x,a.p.y
      a.x,a.y,a.post,a.target,a.aside,a.going,a.repath = d.x,d.y,{d.x,d.y},nil,nil,false,0
      d.mm_route,d.mm_blocked = nil,nil
      if a.legs then a.legs.step = nil end
    elseif def.target == "line" then
      local bolt,x,y = {a.d.x,a.d.y},a.d.x,a.d.y   -- crooked, with ends where the rule has them
      for i=1,7 do
        local side = math.random(-9,9)
        bolt[#bolt+1],bolt[#bolt+2] = x+view.dx*view.length*i/8-view.dy*side,y+view.dy*view.length*i/8+view.dx*side
      end
      bolt[#bolt+1],bolt[#bolt+2] = view.x,view.y
      self:flash(x,y,def.width,def.tint)
      self.flashes[#self.flashes].bolt = bolt
    end
    if def.target == "cone" then
      for i=1,4 do self:flash(a.d.x+view.dx*def.range*i/4,a.d.y+view.dy*def.range*i/4,10+i*8,def.tint) end
    end
    self:apply(events)
    for _,list in ipairs(def.halts and {view.hits,view.risk} or {}) do
      for _,id in ipairs(list) do
        local o = self.byId[id]
        if o and o.p.state == "up" and o.phase == "cast" then upset(self,id,a.id) end
      end
    end
  end
  if self.byId[a.id] then begin(a,"recover",def.recover) end
end

--- A spell that flew to a place takes effect there.
function B:burst(blast)
  local p = self.world.people[blast.by]
  local events,def = {},D.ability(blast.ability,p and Q.rankOf(p,blast.ability))
  if not p or p.location ~= self.world.active then return end
  A.apply(self.world,blast.by,blast.ability,{x=blast.x,y=blast.y,landed=true},events,blast.power)
  self:flash(blast.x,blast.y,def.radius,def.tint)
  self:noise(blast.x,blast.y,420,"noise")
  self:apply(events)
end

-- Begin a cast that is possible from here.
local function start(self,a,c)
  a.casting,a.target = c,c.id
  local def = D.abilities[c.ability]
  begin(a,"cast",A.time(self.world,a.id,c.ability,a.stats))
end

-- An ordered ability: draw what it needs, come close enough, then cast.
local function perform(self,a,dt)
  local o,d = a.order,a.d
  local def = Q.ability(a.p,o.cast)
  local why = A.refusal(self.world,a.id,o.cast)
  local view = not why and A.survey(self.world,a.id,o.cast,o,self:knows())
  if not why and view.ok and view.far and d.mm_blocked then why = "There is no known way to get there" end
  if why or not view.ok then
    local other = o.id and self.world.people[o.id]
    if not why and other and not self:knows()(o.id) then why = "Lost sight of " .. other.name end
    a.order,a.post,d.mm_blocked = nil,{d.x,d.y},nil
    self.hooks.say(why or view.reason)
    return stand(a)
  end
  if view.far then return go(a,o.id and view.x or o.x,o.id and view.y or o.y,dt) end
  stand(a)
  local set = def.needs and A.wields(a.stats.kit,def.needs,a.set)
  if set and set ~= a.set then
    self:arm(a,set)
    return begin(a,"switch",0.6*a.stats.handling)
  end
  start(self,a,{ability=o.cast,id=o.id,x=o.x,y=o.y})
end

--- Healing that others are already bringing to someone. Orders on the way count too.
function B:pending(id,except)
  local sum = 0
  for _,o in ipairs(self.actors) do
    local c = o.phase == "cast" and o.casting or o.order and o.order.cast and {ability=o.order.cast,id=o.order.id}
    if o ~= except and c and c.id == id and D.abilities[c.ability].heal then sum = sum+A.healing(self.world,o.id,c.ability) end
  end
  return sum
end

-- Whether a straight walk passes over or close to a feature with a size.
local function near(f,x1,y1,x2,y2)
  local dx,dy = x2-x1,y2-y1
  local t = max(0,min(1,((f.x-x1)*dx+(f.y-y1)*dy)/max(1,dx*dx+dy*dy)))
  return apart(x1+dx*t,y1+dy*t,f.x,f.y) < max(f.w,f.h)/2+24
end

-- Someone friendly stands in the line of fire. Walk to the closest place with a free one: a step aside, around the
-- enemy, or close behind the friend, where they can shoot past. Being near the enemy counts as a long detour, so they
-- only close up where there is no room to the side. A caster steps straight forward first, up behind a friend, and goes
-- around only if that does not help. None of the company goes further forward for it than those who fight
-- hand to hand.
local function reposition(self,a,p,id,range,friend,spell)
  local d,grid = a.d,self.scene:grid()
  local distance = max(1,apart(d.x,d.y,p.x,p.y))
  local spots,front = {},distance
  for _,o in ipairs(not a.foe and self.actors or {}) do
    if o ~= a and brawler(o) and self.scene:clearLine(o.d.x,o.d.y,p.x,p.y) then
      front = min(front,apart(o.d.x,o.d.y,p.x,p.y)+12)
    end
  end
  local function add(x,y,cost)
    local gap = apart(x,y,p.x,p.y)
    if not a.foe and gap < front then return end
    if a.orders.line and apart(x,y,a.post[1],a.post[2]) > 70 then return end   -- a step is all they leave the ranks for
    if gap <= range and gap > 50 then spots[#spots+1] = {x,y,cost or apart(d.x,d.y,x,y)+max(0,130-gap)*4} end
  end
  if spell and not a.foe then
    for step=16,distance,16 do add(d.x+(p.x-d.x)*step/distance,d.y+(p.y-d.y)*step/distance,step-1e4) end
  end
  local ahead = max(16,friend-(spell and afar or shoulder)+8)/distance   -- a shorter step would count as having arrived
  add(d.x+(p.x-d.x)*ahead,d.y+(p.y-d.y)*ahead)
  local towards = math.atan2(p.y-d.y,p.x-d.x)
  for ring=1,3 do
    for i=0,11 do local angle = towards+i*math.pi/6 add(d.x+math.cos(angle)*ring*40,d.y+math.sin(angle)*ring*40) end
  end
  for _,gap in ipairs({distance,distance*0.75,140}) do
    for i=1,5 do
      for sign=-1,1,2 do local angle = towards+math.pi+sign*i*0.3 add(p.x+math.cos(angle)*gap,p.y+math.sin(angle)*gap) end
    end
  end
  table.sort(spots,function(one,two) return one[3] < two[3] end)
  for _,s in ipairs(spots) do
    local x,y = s[1],s[2]
    if G.fits(grid,x,y) and self.scene:clearLine(d.x,d.y,x,y) and self.scene:clearLine(x,y,p.x,p.y)
        and not obstructed(self,a,x,y,p.x,p.y,id,spell) then
      local safe = true
      for _,f in pairs(self.scene.place.features) do if f.kind == "trap" and f.armed and near(f,d.x,d.y,x,y) then safe = false end end
      if safe then
        d.targetx,d.targety,d.mm_hold,a.aside = x,y,false,0.6+apart(d.x,d.y,x,y)/50
        return true
      end
    end
  end
  return false
end

-- Smart casting. Only abilities the player switched on, and only when the rules see a use for one.
local function automatic(self,a,target,danger,dt)
  local p,d = a.p,a.d
  a.think = (a.think or 0)-dt
  if a.think > 0 then return false end
  a.think = 0.15
  local foes = {}
  if a.falling or a.aid or not a.order and (a.orders.quiet or stance(a).passive and not a.foe) then target = nil else
  for _,o in ipairs(not a.foe and self.actors or a.mind.state == "hunt" and self.actors or {}) do
    if o.foe ~= a.foe and apart(d.x,d.y,o.d.x,o.d.y) < 460 and self:sees(a,o.id)
        and (a.order and a.order.attack == o.id or not waits(self,a,o)) then foes[#foes+1] = o.id end
  end
  end
  local t = target and self.world.people[target]
  if t and (t.state == "dead" or not self:sees(a,target)) then target,t = nil,nil end
  local ability,aim = A.plan(self.world,a.id,{foes=foes,foe=target,distance=t and apart(d.x,d.y,t.x,t.y),danger=danger or #foes > 0,
    ranged=a.weapon.range ~= nil,pressed=a.beset ~= nil,fixed=a.order ~= nil or a.orders.hold or a.orders.line,
    casts=function(id) local o = self.byId[id] return o and (o.phase == "cast" or o.phase == "call") or false end,
    near=function(id)
      local one = self.byId[id]
      for _,o in ipairs(one and self.actors or {}) do
        if o.foe ~= one.foe and o.p.state == "up" and apart(o.d.x,o.d.y,one.d.x,one.d.y) < (o.weapon.range and 40 or o.weapon.reach+20) then return true end
      end
      return false
    end,
    trapped=function(x,y)   -- known traps only
      for _,f in pairs(self.scene.place.features) do if f.kind == "trap" and f.armed and f.seen and near(f,x,y,x,y) then return true end end
      return false
    end,
    pending=function(id) return self:pending(id,a) end,
    casting=function(which,id)
      for _,o in ipairs(self.actors) do
        local c = o.phase == "cast" and o.casting or o.order and o.order.cast and {ability=o.order.cast,id=o.order.id}
        if o ~= a and o.foe == a.foe and c and c.ability == which and (not id or c.id == id) then return true end
      end
      return false
    end})
  if not ability then return false end
  local def = Q.ability(p,ability)
  if def.needs and A.wields(a.stats.kit,def.needs,a.set) ~= a.set then return false end
  local friend = (def.shot or def.bolt) and obstructed(self,a,d.x,d.y,t.x,t.y,aim.id,def.bolt)
  if friend then   -- with a bow in hand there is another way to help. Others look for a free line before they close in.
    return not a.weapon.range and not fixed(self,a) and reposition(self,a,t,aim.id,def.range*0.95,friend,def.bolt)
  end
  stand(a)
  start(self,a,{ability=ability,id=aim.id,x=aim.x,y=aim.y,auto=true})
  return true
end

-- What they were told to drink, or what the player lets them drink by themselves from the places at hand: a healing
-- potion below a third of their health in a fight, when no friend is already healing them, a mana potion when a caster
-- is nearly out, and an antidote as soon as there is poison.
local function drinks(self,a)
  local def = a.thirst
  a.thirst,a.sipping = nil,nil
  if not def and a.p.sips and next(a.p.sips) and not a.foe then
    local p = a.p
    local kit
    local function ready(what)
      if not p.sips[what] or P.sober(self.world,a.id,what) then return false end
      kit = kit or a.stats.kit
      local t = kit.stacks[what] and self.world.items[kit.stacks[what]]
      return t ~= nil and t.slot ~= nil and t.slot:find("^quick") ~= nil
    end
    if p.poison and ready("mm:antidote") then def = "mm:antidote"
    elseif self.fighting and p.health+self:pending(a.id,a) < a.stats.maxHealth/3 and ready("mm:healing_potion") then def = "mm:healing_potion"
    elseif self.fighting and p.health+self:pending(a.id,a) < a.stats.maxHealth/4 and ready("mm:strong_potion") then def = "mm:strong_potion"
    elseif self.fighting and a.stats.maxMana > 0 and p.mana < a.stats.maxMana*0.2 and ready("mm:mana_potion") then def = "mm:mana_potion" end
    a.sipping = def and true or nil
  end
  if not def then return false end
  local why = P.sober(self.world,a.id,def)
  if why then if not a.sipping then self.hooks.say(why) end a.sipping = nil return false end
  a.draught = def
  begin(a,"drink",0.9*a.stats.handling)
  return true
end

-- An attack or a treatment in progress. The attacker is committed until it ends.
local function continue(self,a,dt)
  if a.phase == "tend" then
    local patient = self.world.people[a.target]
    -- A walking patient may have left reach since treatment began. A direct
    -- order can approach again, while automatic help waits for a safe opening.
    if not patient or not P.aid(self.world,a.id,a.target) or apart(a.d.x,a.d.y,patient.x,patient.y) > arm
        or not self.scene:clearLine(a.d.x,a.d.y,patient.x,patient.y)
        or a.aid and not a.order and (self:threatened(a.d.x,a.d.y) or self:threatened(patient.x,patient.y)) then
      a.phase,a.target,a.aid = nil,nil,nil
      return
    end
  end
  if a.going then a.d.mm_hold = true else stand(a) end   -- a march ordered meanwhile starts afterwards
  local target = a.target and self.world.people[a.target]
  if a.phase == "cast" and a.casting.x then face(a,a.casting.x,a.casting.y)
  elseif target and a.phase ~= "recover" and a.target ~= a.id then face(a,target.x,target.y) end
  a.t = a.t-dt
  if a.t > 0 then return end
  local phase = a.phase
  a.phase,a.think = nil,0   -- free again: consider abilities at once
  if phase == "windup" then
    -- A dismissed guardian has no remaining record to strike.
    if not target then return begin(a,"recover",a.weapon.recover) end
    local other = self.byId[a.target]
    if a.weapon.range then
      -- The lane may have closed while drawing. Keep the arrow.
      if not other or not self:sees(a,a.target) or obstructed(self,a,a.d.x,a.d.y,target.x,target.y,a.target) then return end
      shoot(self,a,other)
    else
      local distance = apart(a.d.x,a.d.y,target.x,target.y)
      if target.state ~= "dead" and distance <= a.weapon.reach+10 and self.scene:clearLine(a.d.x,a.d.y,target.x,target.y) then
        strike(self,a,a.target,{distance=distance})
        a.struck = true
      else self:float(a.target,"out of reach",0.8,0.8,0.8) end
    end
    if self.byId[a.id] then begin(a,"recover",a.weapon.recover*(a.weak and 1.5 or 1)) end
  elseif phase == "cast" then
    a.target = nil
    release(self,a,a.casting)
  elseif phase == "call" then N.horn(self,a)
  elseif phase == "tend" then
    local events = {}
    P.tend(self.world,a.id,a.target,events)
    self:apply(events)
    if a.order and not P.aid(self.world,a.id,a.target) then a.order = nil end
    a.target = nil
  elseif phase == "drink" then
    local events = {}
    local ok,why = P.drink(self.world,a.id,a.draught,events)
    a.draught = nil
    if ok then self:apply(events) else self:float(a.id,"not needed",0.8,0.8,0.8) if not a.sipping then self.hooks.say(why) end end
    a.sipping = nil
  elseif phase == "lift" then
    local id = a.target
    a.target,a.order = nil,nil
    local ok,why = pcall(P.lift,self.world,a.id,id)
    if ok then
      a.post,a.stats = {a.d.x,a.d.y},P.stats(self.world,a.id)
      self:note({type="lifted",id=id,by=a.id})
      self.hooks.say(a.p.name .. " carries " .. self.world.people[id].name)
    else self.hooks.say(why) end
  end
end

local function care(self,a,dt)
  local id = a.order.tend
  local p = self.world.people[id]
  if p.location ~= self.world.active or not P.aid(self.world,a.id,id) then a.order = nil return stand(a) end
  if apart(a.d.x,a.d.y,p.x,p.y) <= 34 and self.scene:clearLine(a.d.x,a.d.y,p.x,p.y) then
    a.target = id
    return begin(a,"tend",P.careTime(self.world,a.id,id))
  end
  go(a,p.x,p.y,dt)
end

-- On the way to somebody who has to be carried.
local function fetch(self,a,dt)
  local id = a.order.lift
  local why = P.burden(self.world,a.id,id)
  if why then a.order = nil self.hooks.say(why) return stand(a) end
  local p = self.world.people[id]
  if apart(a.d.x,a.d.y,p.x,p.y) <= 34 and self.scene:clearLine(a.d.x,a.d.y,p.x,p.y) then
    a.target = id
    return begin(a,"lift",1.2)
  end
  if a.d.mm_blocked then
    a.order,a.d.mm_blocked = nil,nil
    self.hooks.say("There is no known way to get there")
    return stand(a)
  end
  go(a,p.x,p.y,dt)
end

--- Whether an enemy who is awake is too close to a place to treat someone there.
function B:threatened(x,y)
  local least = self.fighting and wary or calm
  for _,o in ipairs(self.actors) do if o.foe and not N.unaware(o) and apart(x,y,o.d.x,o.d.y) < least then return true end end
  return false
end
-- Who looks after whom without being told. The fallen come first, those with the least time before the others. Bleeding
-- people on their feet wait for the end of the fight and may treat themselves. Whoever is there soonest goes. Those with
-- somebody to fight stay in the fight until the fallen have hardly any time left: every bandage then costs blows.
-- After a fight they also give antidotes and put on splints, as long as somebody close has them.
local function broken(p) for _,w in ipairs(p.wounds) do if w.kind == "fracture" and not w.splint then return true end end return false end
local function nurse(self,dt)
  self.rounds = (self.rounds or 0)-dt
  if self.rounds > 0 then return end
  self.rounds = 0.4
  local world,patients,taken = self.world,{},{}
  local stock   -- what the company has against poison and broken bones, looked up once and only if somebody needs it
  local function treatable(p)
    if P.needsCare(p) then return true end
    if self.quiet < 1 or not p.poison and not broken(p) then return false end
    if not stock then
      stock = {}
      for _,t in pairs(world.items) do
        if (t.def == "mm:antidote" or t.def == "mm:splint") and t.holder and world.people[t.holder].side == "party" and world.people[t.holder].location == world.active then stock[t.def] = true end
      end
    end
    return p.poison and stock["mm:antidote"] or broken(p) and stock["mm:splint"] or false
  end
  for id,p in pairs(world.people) do
    local own = self.byId[id]
    if p.side == "party" and not p.owner and p.location == world.active and treatable(p)
        and (P.needsCare(p) and p.state == "down" or self.quiet >= 1 and not (own and (own.going or own.order))) and not self:threatened(p.x,p.y) then patients[#patients+1] = id end
  end
  table.sort(patients,function(m,n)
    local one,two = world.people[m].dying or 1e6,world.people[n].dying or 1e6
    return one < two or one == two and m < n
  end)
  for _,a in ipairs(self.actors) do
    if a.shun then a.shun = a.shun > 0.4 and a.shun-0.4 or nil end
    if a.aid and a.phase == "tend" and not a.order then taken[a.id],taken[a.aid] = true,true
    elseif a.order and a.order.tend then taken[a.order.tend] = true
    elseif a.phase == "cast" and a.casting.id and D.abilities[a.casting.ability].role == "stop" then taken[a.casting.id] = true end
  end
  local tasks = {}
  for _,id in ipairs(patients) do
    local p,best,least = world.people[id],nil,nil
    for _,a in ipairs(not taken[id] and self.actors or {}) do
      if not a.foe and not a.p.owner and not taken[a.id] and not a.order and not a.going and not a.falling and not a.beset and not a.shun
          and not a.p.carries and not a.thirst and #a.queue == 0 and not self:threatened(a.d.x,a.d.y) then
        local d = apart(a.d.x,a.d.y,p.x,p.y)
        local free = d <= arm or not fixed(self,a) and apart(a.post[1],a.post[2],p.x,p.y) <= gleaning
        for _,f in pairs(d > arm and self.scene.place.features or {}) do
          if f.kind == "trap" and f.armed and near(f,a.d.x,a.d.y,p.x,p.y) then free = false end
        end
        if free and not P.needsCare(p) and not P.aid(world,a.id,id) then free = false end
        local need = d/60+P.careTime(world,a.id,id)
        if self.fighting and a.found and (p.dying or 1e6) > need+last then free = false end
        local cost = need-(a.aid == id and 2 or 0)
        if free and (not least or cost < least) then best,least = a,cost end
      end
    end
    if best then taken[best.id],tasks[best.id] = true,id end
  end
  for _,a in ipairs(self.actors) do
    if not (a.aid and a.phase == "tend" and not a.order) and a.aid ~= tasks[a.id] then a.aid,a.d.mm_blocked,a.repath = tasks[a.id],nil,0 end
  end
end
local function assist(self,a,dt)
  local id,d = a.aid,a.d
  local p = self.world.people[id]
  a.working = nil
  if not p or p.location ~= self.world.active or not P.aid(self.world,a.id,id) then a.aid = nil return stand(a) end
  local far = apart(d.x,d.y,p.x,p.y)
  if a.id == id or far <= (fixed(self,a) and arm or 34) and self.scene:clearLine(d.x,d.y,p.x,p.y) then
    stand(a)
    a.target = id
    return begin(a,"tend",P.careTime(self.world,a.id,id))
  end
  if d.mm_blocked or fixed(self,a) then a.aid,a.shun,d.mm_blocked = nil,10,nil return stand(a) end   -- no way there
  go(a,p.x,p.y,dt)
end

-- Work at a gathering place, on a carcass or on the spot until the order is filled. A fight comes first, and work goes on after it.
local function labour(self,a,dt)
  local node = M.site(self.world,a.p)
  if node == true then node = nil a.d.mm_blocked = nil   -- done wherever they are
  elseif not node or a.d.mm_blocked then
    a.d.mm_blocked,a.post = nil,{a.d.x,a.d.y}
    X.quit(self.world,a.id)
    self.hooks.say(node and "There is no known way to get there" or a.p.name .. " stopped, because nothing is left here")
    return stand(a)
  end
  if node and apart(a.d.x,a.d.y,node.x,node.y) > (a.working and 52 or 40) then
    a.working = nil
    return go(a,node.x,node.y,dt)
  end
  stand(a)
  if node then face(a,node.x,node.y) end
  a.working,a.post = true,{a.d.x,a.d.y}
  local events = {}
  X.work(self.world,a.id,dt*W.pace,events)
  if #events > 0 then self:apply(events) end
end

local function search(self,a,dt)
  local id = a.order.search
  local p = self.world.people[id]
  if not p then a.order = nil return stand(a) end   -- a recruit who found other work
  if p.side == "folk" and apart(a.d.x,a.d.y,p.x,p.y) <= 60 and self.scene:clearLine(a.d.x,a.d.y,p.x,p.y) then
    a.order,a.post = nil,{a.d.x,a.d.y}
    stand(a)
    face(a,p.x,p.y)
    if self.hooks.meet then self.hooks.meet(a.id,id) end
    return
  end
  if apart(a.d.x,a.d.y,p.x,p.y) <= 40 and self.scene:clearLine(a.d.x,a.d.y,p.x,p.y) then
    a.order,a.post = nil,{a.d.x,a.d.y}
    stand(a)
    return self.hooks.search(a.id,id)
  end
  if a.d.mm_blocked then
    a.order,a.d.mm_blocked,a.post = nil,nil,{a.d.x,a.d.y}
    self.hooks.say("There is no known way to get there")
    return stand(a)
  end
  go(a,p.x,p.y,dt)
end

-- The set someone wants in hand: the player's choice, or a bow for those who prefer to shoot.
local function wants(a,distance,id)
  if a.beset == id then return blade(a) end
  local pressed = distance < close and a.legs and (a.legs.kited or 0) >= 1.5   -- no more room to step back
  if a.p.pin or not stance(a).bow or pressed then return a.p.pin end
  for set=1,2 do local def = a.stats.kit.sets[set].mainDef if def and def.range then return set end end
end

local function fight(self,a,id,dt)
  local p,d = self.world.people[id],a.d
  local distance = apart(d.x,d.y,p.x,p.y)
  a.distance = p.state == "down" and 0 or distance   -- arrows pass over the fallen
  local set,weapon = C.choose(a.stats.kit,a.distance,a.set,wants(a,distance,id))
  local orders = a.orders
  if set ~= a.set or weapon ~= a.weapon then
    self:arm(a,set)
    return begin(a,"switch",0.6*a.stats.handling)
  end
  local clear = self.scene:clearLine(d.x,d.y,p.x,p.y)
  if not clear or distance > (weapon.range and weapon.range*0.95 or (a.off and min(weapon.reach,a.off.reach) or weapon.reach)-3) then
    if fixed(self,a) then stand(a) return face(a,p.x,p.y) end
    -- Casters whose line is not free do not walk into the melee instead.
    if clear and not a.order and not a.foe and not weapon.range and a.beset ~= id and distance > 45 and volt(a) > 0 then
      stand(a)
      return face(a,p.x,p.y)
    end
    if orders.line and not a.order and not a.foe and weapon.range then   -- the ranks behind wait in their place
      if apart(d.x,d.y,a.post[1],a.post[2]) > 14 and not d.mm_blocked then return go(a,a.post[1],a.post[2],dt) end
      stand(a)
      return face(a,p.x,p.y)
    end
    if (not a.mind or a.mind.role.wits >= 2) and doomed(self,a,p.x,p.y) and not doomed(self,a,d.x,d.y) then
      stand(a)
      return face(a,p.x,p.y)
    end
    return go(a,p.x,p.y,dt)
  end
  stand(a)
  face(a,p.x,p.y)
  if orders.quiet and not a.order and weapon.range then return end
  local friend = weapon.range and obstructed(self,a,d.x,d.y,p.x,p.y,id)
  if friend then
    if fixed(self,a) then return end
    a.waited = (a.waited or 0)+dt
    if a.waited < 0.3 then return end
    a.waited = 0
    reposition(self,a,p,id,weapon.range*0.95,friend)
    return
  end
  a.target,a.waited = id,0
  if not weapon.range then a.weak = C.commit(self.world,a.id,weapon) end
  begin(a,"windup",weapon.windup)
end


-- Where the party last saw an enemy who may still be up. Someone in view counts where they stand, and not while they sleep.
local function peril(self)
  local list,notes = {},self.world.notes[self.world.active]
  for _,o in ipairs(self.actors) do
    if o.foe and not o.p.owner and not o.mind.role.prey and o.p.state == "up" then
      if self.scene:shown(o.d.x,o.d.y) then
        self.ambush[o.id] = nil
        if o.mind.state ~= "sleep" then list[#list+1] = {o.d.x,o.d.y} end
      else
        local r = notes and notes.who[o.id]
        if r and not r.dead then list[#list+1] = {r.x,r.y} end
      end
    end
  end
  for by in pairs(self.ambush) do
    local o = self.byId[by]
    if not o or o.p.state ~= "up" then self.ambush[by] = nil end
  end
  return list
end
-- Whether the way from here to there passes such an enemy, lies open before them, or leads to where someone was hit out of
-- the dark.
local function risky(self,list,x1,y1,x2,y2)
  local steps = max(1,math.ceil(apart(x1,y1,x2,y2)/48))
  for i=0,steps do
    local x,y = x1+(x2-x1)*i/steps,y1+(y2-y1)*i/steps
    for _,spots in pairs(self.ambush) do
      for _,s in ipairs(spots) do if apart(x,y,s[1],s[2]) <= ambushRadius then return true end end
    end
    for _,e in ipairs(list) do
      local gap = apart(x,y,e[1],e[2])
      if gap <= 120 or gap <= 360 and self.scene:clearLine(e[1],e[2],x,y) then return true end
    end
  end
  return false
end
-- Archers get back what they shot, once the fight is over: at once when nobody is left nearby, otherwise after a while
-- without a hit or an enemy who is after them. They stay near and in sight of where it left them, or near where the
-- player has sent them since their last shot. They avoid traps and enemies they know of, and leave what someone put down.
-- Returns whether this keeps them busy.
local function glean(self,a,dt)
  if a.p.owner or self.quiet < 1 or self.calm < 1 or not next(self.spent) then a.fetch = nil return false end
  local world,d = self.world,a.d
  a.base = a.base or {d.x,d.y}
  if a.fetch then   -- no way there, or something holds them up
    a.fetching = a.fetching+dt
    if d.mm_blocked or a.fetching > 12 then self.spent[a.fetch],a.fetch,d.mm_blocked = nil,nil,nil end
  end
  a.gleaned = (a.gleaned or 0)-dt   -- looking around twice a second is enough
  local list
  if a.gleaned <= 0 then
    list = peril(self)
    local wait = next(self.ambush) ~= nil
    for _,e in ipairs(list) do wait = wait or apart(d.x,d.y,e[1],e[2]) <= 700 end
    local t = a.fetch and world.items[a.fetch]
    if wait and self.calm < lull or t and t.location == world.active and risky(self,list,d.x,d.y,t.x,t.y) then
      a.fetch,a.gleaned = nil,0.5
      return false
    end
  end
  local goal = a.fetch and self.spent[a.fetch] and world.items[a.fetch]
  if goal and goal.location == world.active and apart(d.x,d.y,goal.x,goal.y) > 30 then go(a,goal.x,goal.y,dt) return true end
  if not a.fetch and a.gleaned > 0 then return false end
  a.gleaned,list = 0.5,list or peril(self)
  local wants = {}
  for _,set in pairs(a.stats.kit.sets) do if set.mainDef and set.mainDef.ammo then wants[set.mainDef.ammo] = true end end
  if not next(wants) then return false end
  local function within(t)
    local x,y = unpack(a.away and a.post or a.base)
    return apart(x,y,t.x,t.y) <= (a.away and 120 or gleaning) and self.scene:clearLine(x,y,t.x,t.y)
  end
  local best,distance
  for item in pairs(self.spent) do
    local t = world.items[item]
    if not t or t.location ~= world.active then self.spent[item] = nil
    elseif wants[t.def] and I.canCarry(world,a.id,D.items[t.def].weight) then
      local far,free = apart(d.x,d.y,t.x,t.y),true
      for _,o in ipairs(self.actors) do if o ~= a and o.fetch == item and not o.found and not o.going then free = false end end
      if free and (far <= 30 or not a.orders.hold and within(t))
          and (not best or far < distance or far == distance and item < best) then
        -- A clear shot can cross water or graze a wall. Do not take an unchecked detour.
        if far > 30 and not G.walkable(self.scene:grid(),self.scene.known,d.x,d.y,t.x,t.y) then free = false end
        for _,f in pairs(self.scene.place.features) do   -- never a reason to walk into a trap, known or not
          if f.kind == "trap" and f.armed and near(f,d.x,d.y,t.x,t.y) then free = false end
        end
        if free and far > 30 and risky(self,list,d.x,d.y,t.x,t.y) then free = false end
        if free then best,distance = item,far end
      end
    end
  end
  if not best then a.fetch = nil return false end
  if best ~= a.fetch then a.fetch,a.fetching = best,0 end
  if distance > 30 then go(a,world.items[best].x,world.items[best].y,dt) return true end
  local t = world.items[best]
  local count,weight = t.count,D.items[t.def].weight
  while not I.canCarry(world,a.id,weight*count) do count = count-1 end
  I.move(world,best,{holder=a.id},count)
  self:float(a.id,"+" .. count .. " " .. D.items[t.def].title:lower(),0.75,0.95,0.55)
  self:note({type="gleaned",id=a.id,count=count})
  self:refresh(a.id)
  a.fetch = nil
  return true
end

-- Companions fight someone this archer or caster cannot see from here. Come closer until there is a line. Those who
-- hold their ground stay, and everybody returns to their place afterwards.
local function support(self,a,dt)
  if a.orders.hold or a.orders.line or a.orders.quiet or stance(a).passive or a.p.owner or not self.fighting then return false end
  if not a.weapon.range and volt(a) == 0 then return false end
  local best,distance
  for _,o in ipairs(self.actors) do
    local friend = o.foe and self.byId[o.target or o.found]
    if friend and not friend.foe and self.scene:shown(o.d.x,o.d.y) then
      local away = apart(a.post[1],a.post[2],o.d.x,o.d.y)
      if away <= gleaning and (not best or away < distance) then best,distance = o,away end
    end
  end
  if not best or a.d.mm_blocked then return false end
  go(a,best.d.x,best.d.y,dt)
  return true
end

-- Badly hurt people get away from the enemy, as far as the player allows it, and wait there. An order or having
-- nowhere to go keeps them in the fight. They come back to their place once they are better or it is over.
local function withdraw(self,a,dt)
  local limit,share,d = a.orders.retreat,a.p.health/a.stats.maxHealth,a.d
  if not limit or a.order or a.going or a.foe or a.orders.hold then a.falling = nil return false end
  if not a.falling then
    if share > limit or not self.fighting then return false end
    a.falling = {t=0}
    self.hooks.say(a.p.name .. " is badly hurt and falls back")
    self:note({type="withdraws",id=a.id})
  elseif share > limit+0.1 or not self.fighting then a.falling,d.mm_blocked = nil,nil return false end
  local f = a.falling
  local function safety(x,y)
    local least = 340
    for _,o in ipairs(self.actors) do if o.foe and not N.unaware(o) then least = min(least,apart(x,y,o.d.x,o.d.y)) end end
    return least
  end
  f.t = f.t-dt
  if f.x and f.t > 0 and not d.mm_blocked and apart(d.x,d.y,f.x,f.y) > 14 then go(a,f.x,f.y,dt) return true end
  local now = safety(d.x,d.y)
  if now >= 260 then stand(a) return true end
  if f.x and f.t > 0 and not d.mm_blocked then return false end
  local grid,best,x,y = self.scene:grid(),nil,nil,nil
  for i=0,15 do
    for _,far in ipairs({90,180,280}) do
      local px,py = d.x+far*math.cos(i*math.pi/8),d.y+far*math.sin(i*math.pi/8)
      if G.fits(grid,px,py) and G.walkable(grid,self.scene.known,d.x,d.y,px,py,true) then
        local n = safety(px,py)-far*0.15
        for _,o in ipairs(self.actors) do   -- behind friends is better than behind nobody
          if not o.foe and o ~= a and o.p.health > o.stats.maxHealth*0.5 and apart(px,py,o.d.x,o.d.y) < 90 then n = n+25 break end
        end
        if not best or n > best then best,x,y = n,px,py end
      end
    end
  end
  f.t,d.mm_blocked,a.repath = 1.2,nil,0
  if not best or best < now+25 then f.x = nil return false end   -- cornered
  f.x,f.y = x,y
  go(a,x,y,dt)
  return true
end

-- How far someone still has to walk.
local function ahead(a)
  local d,r = a.d,a.d.mm_route
  if not r then return apart(d.x,d.y,d.targetx,d.targety) end
  local n,x,y = 0,d.x,d.y
  for i=r.at,#r.points do local q = r.points[i] n,x,y = n+apart(x,y,q[1],q[2]),q[1],q[2] end
  return n
end
-- People who march together go as fast as the slowest of them. Whoever is ahead of their place slows down and whoever
-- is behind catches up, so they arrive in formation however they came through a door.
local function tempo(self,a)
  local m = a.march
  if m.tick ~= self.tick then
    m.tick,m.slow,m.mean = self.tick,nil,0
    local n = 0
    for _,o in ipairs(m) do
      if o.march == m and o.going and self.byId[o.id] == o then
        o.rest,n = ahead(o),n+1
        m.mean,m.slow = m.mean+o.rest,min(m.slow or 1e9,o.pace or o.d.speed)
      end
    end
    m.mean = m.mean/max(1,n)
  end
  return (m.slow or a.d.speed)*max(0.35,min(1.8,1+((a.rest or m.mean)-m.mean)/70))
end
-- An enemy who stands in the way of a formation has to be fought first. One behind it does not stop anybody.
local function barred(a,self)
  local o = a.orders.line and a.march and a.found and self.byId[a.found]
  if not o or N.unaware(o) then return false end
  local d,r = a.d,a.d.mm_route
  local q = r and r.points[r.at] or {d.targetx,d.targety}
  local far,length = apart(d.x,d.y,o.d.x,o.d.y),max(1,apart(d.x,d.y,q[1],q[2]))
  return far <= (a.weapon.range and close or a.weapon.reach)+10 and ((q[1]-d.x)*(o.d.x-d.x)+(q[2]-d.y)*(o.d.y-d.y))/(length*max(1,far)) > 0.3
end

local function think(self,a,dt)
  local d = a.d
  a.scan = a.scan-dt
  if a.scan <= 0 then
    a.scan,a.stats = 0.2,P.stats(self.world,a.id)
    a.found = nil
    a.beset = beset(self,a)
    if not a.beset and a.legs then a.legs.stood = nil end
    if a.mind then N.scan(self,a,0.2) elseif not self.fallen then a.found = pick(self,a) end
  end
  local bulk = d.weapon.bulk or 0
  d.speed = bulk+(a.speed-bulk)*a.stats.pace*(a.p.stamina < 1 and 0.8 or 1)*(a.stroll and 0.55 or 1)
  if retiring(a) and menace(self,a,pressed) then d.speed = d.speed*B.careful
  elseif a.orders.sneak and not a.foe then d.speed = d.speed*Sky.pace end
  a.stroll,a.pace = nil,d.speed
  if a.march and a.going then d.speed = min(d.speed,tempo(self,a)) elseif a.tempo then d.speed = min(d.speed,a.tempo) end
  if self.fighting and not a.foe then a.base = a.base or {} a.base[1],a.base[2] = d.x,d.y end   -- see glean
  if a.guarding then a.guarding = a.guarding > dt and a.guarding-dt or nil end
  if a.off then
    second(self,a,dt)
    if self.byId[a.id] ~= a then return end   -- a riposte felled them before the main blow
  end
  if a.phase then return continue(self,a,dt) end
  if (a.thirst or a.p.sips) and drinks(self,a) then return end
  if a.p.carries then   -- hands full. They only defend themselves when somebody is upon them and they are not on their way.
    if a.beset and not a.going then self:lower(a) else a.found = nil end
  end
  if advance(self,a) then return end
  if a.stats.calm then   -- in a sanctuary: they walk, heal and drink, and leave the enemy alone
    a.found = nil
    if a.order and a.order.attack then a.order = nil self.hooks.say(a.p.name .. " cannot attack while Sanctuary is active") end
  end
  if a.order and a.order.cast then return perform(self,a,dt) end
  if a.mind and N.act(self,a,dt) then return end
  if a.aside then   -- on the way to a free line of fire
    a.aside = a.aside-dt
    if a.aside > 0 and not a.beset and not a.aid and apart(d.x,d.y,d.targetx,d.targety) > 10 then return end
    a.aside = nil
  end
  local manner = stance(a)
  if a.beset and a.legs and (a.legs.kited or 0) >= 1.5 then a.legs.stood = true end   -- twice is enough, then they fight
  local after = manner.strike and not a.weapon.range   -- a fighter steps back once after each blow
  local yields = manner.keep and not a.foe and not a.order and not a.going and not a.aid and not (a.legs and a.legs.stood)
    and not a.orders.hold and not a.orders.line and not a.orders.quiet and (a.weapon.range or after or manner.bow and volt(a) > 0)
  if not yields and a.legs then a.legs.step = nil end
  if not a.going and not self.fallen and not (a.legs and a.legs.step) and not a.p.carries and (not a.order or a.order.attack) and next(a.p.auto)
      and automatic(self,a,a.order and a.order.attack or a.found,not a.foe and self.fighting,dt) then return end
  if withdraw(self,a,dt) then a.target = nil return end
  if a.legs and a.legs.kited then a.legs.kited = max(0,a.legs.kited-dt/6) end
  if yields then
    a.legs = a.legs or {}
    if not after or a.struck or a.legs.step then
      a.struck = nil
      if N.giveGround(self,a,dt,a.legs,manner.keep,after) then return end
    end
  end
  if a.order and a.order.search then return search(self,a,dt) end
  if a.order and a.order.tend then return care(self,a,dt) end
  if a.order and a.order.lift then return fetch(self,a,dt) end
  if a.order then
    local p = self.world.people[a.order.attack]
    if not p or p.state == "dead" or p.location ~= self.world.active then a.order,a.last = nil,nil
    elseif self.scene:shown(p.x,p.y) then
      a.last = {p.x,p.y}
      return fight(self,a,a.order.attack,dt)
    elseif a.last and apart(d.x,d.y,a.last[1],a.last[2]) > 24 then return go(a,a.last[1],a.last[2],dt)
    else a.order = nil end
  end
  if a.going then
    d.mm_hold = false
    if barred(a,self) then a.going,a.stopped,a.orders.back = false,true,nil
    elseif apart(d.x,d.y,d.targetx,d.targety) > 10 then return
    else
      a.going,a.orders.back = false,nil
      if not a.orders.line or d.mm_blocked then a.post = {d.x,d.y} end   -- the place itself, or the ranks would drift
    end
    if d.mm_blocked then self.hooks.say("There is no known way to get there") end
  end
  if a.aid and not a.order then return assist(self,a,dt) end
  local id = a.found
  if id and not self.byId[id] then a.found,id = nil,nil end
  if id then
    a.last = {self.world.people[id].x,self.world.people[id].y}
    a.wait = 3
    return fight(self,a,id,dt)
  end
  a.target,a.aside = nil,nil
  if a.foe then return stand(a) end
  if a.p.job then a.orders.hold = nil return labour(self,a,dt) end
  a.working = nil
  if not a.p.carries and (support(self,a,dt) or glean(self,a,dt)) then return end
  local guide = company(self,a)
  if guide and apart(d.x,d.y,guide.d.x,guide.d.y) > 60 then a.post = {guide.d.x,guide.d.y} d.mm_blocked = nil
  elseif guide then a.post = {d.x,d.y} end
  if apart(d.x,d.y,a.post[1],a.post[2]) > (a.orders.line and 14 or 30) then
    if not d.mm_blocked then return go(a,a.post[1],a.post[2],dt) end
    a.post = {d.x,d.y}
  end
  d.mm_blocked,a.stopped = nil,nil
  stand(a)
  if a.orders.line and a.orders.face then d.rotation = a.orders.face+(a.orders.turn or 0) end
end

-- Bodies push each other apart gently, never into a wall. Of two on their way the one with less far to go is not pushed,
-- or they would keep each other out of a door for ever. Outside a fight the company lets each other through.
local function crowd(self,dt)
  local list,grid = self.actors,self.scene:grid()
  for i=1,#list do
    for j=i+1,#list do
      local one,two = list[i],list[j]
      local a,b = one.d,two.d
      local dx,dy = b.x-a.x,b.y-a.y
      local distance = sqrt(dx*dx+dy*dy)
      local through = not self.fighting and not one.foe and not two.foe and (one.going or two.going or not a.mm_hold or not b.mm_hold)
      if distance < personal and not through then
        if distance < 0.01 then dx,dy,distance = 1,0,1 end
        local push = min((personal-distance)/2,50*dt)
        local first = one.going and two.going and (ahead(one) <= ahead(two) and one or two)
        for sign,who in pairs({[-1]=one,[1]=two}) do
          local d = who.d
          local push = first == who and 0 or first and push*2 or push
          local x,y = d.x+dx/distance*push*sign,d.y+dy/distance*push*sign
          if G.fits(grid,x,y) then
            if d.mm_hold and not who.going then d.targetx,d.targety = x,y end
            d.x,d.y = x,y
          end
        end
      end
    end
  end
end

--- Show what a rule from delve.lua did: the noise, the time it took, who got hurt and who joins.
function B:done(a,out)
  if out.enter then self:enter(out.enter) end
  for _,id in ipairs(out.rise or {}) do   -- out of a grave, and they know who opened it
    N.rouse(self,self:enter(id),a.d.x,a.d.y)
    self:flash(self.world.people[id].x,self.world.people[id].y,30,{0.6,0.8,0.7})
  end
  if out.sprung then
    self:flash(out.x,out.y,out.radius or 24,out.sprung == "mm:flame" and {1,0.5,0.15} or {0.9,0.8,0.6})
    self:note({type="trap",id=a.id,def=out.sprung})
  end
  if out.noise then self:noise(out.x or a.d.x,out.y or a.d.y,out.noise,"noise",a) end
  if out.busy and self.byId[a.id] then self:busy(a,out.busy) end
  self.hooks.say(out.text)
  if out.events then self:apply(out.events) end
end

-- The party looks where it goes. An unseen trap catches whoever steps on it. A known one is only a danger to
-- someone who has to cross it in a fight. Those who live here know their traps.
local function traps(self,dt)
  self.gaze = (self.gaze or 0)-dt
  local look = self.gaze <= 0
  if look then self.gaze = 0.5 end
  local world,walkers = self.world,{}
  for i,a in ipairs(self.actors) do walkers[i] = a end
  for _,a in ipairs(walkers) do
    if not a.foe and not a.p.owner and self.byId[a.id] == a then
      if look then
        for _,o in ipairs(self.actors) do   -- whoever sees them first, before they know, has done the company a service
          if o.foe and not o.p.met and o.p.state == "up" and self.scene:witness(a.id,o.d.x,o.d.y) and self:sees(a,o.id) then
            o.p.met = true
            if N.unaware(o) then Q.credit(world,a.id,6) end
          end
        end
        local found = L.watch(world,a.id)
        if found then
          local f = self.scene.place.features[found]
          self:flash(f.x,f.y,30,{1,0.85,0.3})
          if f.kind == "trap" then self:note({type="spotted",id=a.id,trap=found}) end
          self.hooks.say(a.p.name .. " notices something: " .. (f.kind == "trap" and D.traps[f.def].title:lower() or "a crack in the wall"))
          if a.going and not self.fighting then a.repath,a.d.mm_route = 0,nil end
        end
      end
      local name,f = L.under(world,a.d.x,a.d.y)
      if name and a.over ~= name then
        if not f.seen or self.fighting and P.chance(world,30) then self:done(a,L.spring(world,name,a.id)) end
      end
      a.over = name
    end
  end
end

--- One simulation step, after the host has moved everyone.
function B:step(dt)
  local world = self.world
  self.tick,self.time = (self.tick or 0)+1,(self.time or 0)+dt
  self.scene.time = self.time
  crowd(self,dt)
  for _,a in ipairs(self.actors) do
    local d = a.d
    a.vx,a.vy,a.ox,a.oy = (d.x-a.x)/dt,(d.y-a.y)/dt,a.x,a.y
    if guarded(a) then
      local o = menace(self,a,pressed)
      if o then d.rotation = math.atan2(d.x-o.d.x,o.d.y-d.y) end
    end
    a.x,a.y,a.p.x,a.p.y,a.p.facing = d.x,d.y,d.x,d.y,d.rotation
  end
  if self.scene.dark then traps(self,dt) end
  self.clatter,self.tread = (self.clatter or 0)-dt,(self.tread or 0)-dt
  if self.tread <= 0 then   -- footsteps, louder in heavy armour
    self.tread = 0.5
    for _,a in ipairs(self.actors) do
      if not a.foe and a.vx^2+a.vy^2 > 900 then
        self:noise(a.d.x,a.d.y,(55+600*clatter(a))*(a.orders.sneak and Sky.hush or 1),"step",a)
        if a.orders.sneak then   -- they learn it where somebody could have noticed them
          for _,o in ipairs(self.actors) do
            if o.foe and o.mind.state == "calm" and apart(o.d.x,o.d.y,a.d.x,a.d.y) < 320 and self.scene:clearLine(o.d.x,o.d.y,a.d.x,a.d.y) then
              Q.practice(world,a.id,"stealth",0.12)
              break
            end
          end
        end
      end
    end
    self:expose()
  end
  local ids,events = {},{}
  local before = self.fighting
  self.fighting = self:danger()
  self.quiet = self.fighting and 0 or self.quiet+dt
  self.calm = self.fighting and 0 or self.calm+dt
  if self.fighting then   -- nobody sneaks in a fight
    local some = false
    for _,a in ipairs(self.actors) do if not a.foe and a.orders.sneak then a.orders.sneak,some = nil,true end end
    if some then self:expose() self.hooks.say("Sneaking ended because a fight started") end
  end
  if self.fighting and not before and self.hooks.disturbed then
    for _,a in ipairs(self.actors) do if a.p.job then self.hooks.disturbed() break end end
  end
  for _,a in ipairs(self.actors) do
    local o = a.p.carries and world.people[a.p.carries]
    if o then o.x,o.y,o.targetx,o.targety = a.d.x,a.d.y,a.d.x,a.d.y end
  end
  X.live(world,dt*W.pace,events)
  for _,a in ipairs(self.actors) do   -- too tired for all they keep up
    local weary = P.fatigue(a.p)
    if weary ~= a.weary then a.weary = weary A.strain(world,a.id,events) end
  end
  for id,p in pairs(world.people) do if p.location == world.active and p.state ~= "dead" and p.side ~= "folk" then ids[#ids+1] = id end end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local a = self.byId[id]
    local rest = a and (a.phase and 0 or a.vx^2+a.vy^2 > 400 and 0.4) or 1
    P.tick(world,id,dt,rest,events,a and a.stats,self.quiet >= B.breath)
  end
  self:apply(events)
  exposed(self,dt)
  nurse(self,dt)
  local acting = {}
  for i,a in ipairs(self.actors) do acting[i] = a end
  for _,a in ipairs(acting) do if self.byId[a.id] == a then think(self,a,dt) end end
  for _,b in ipairs(self.scene.bolts) do
    if b.blast and b.hit then
      local blast = b.blast
      b.blast = nil
      self:burst(blast)
    end
  end
  for _,b in ipairs(self.scene.bolts) do   -- some arrows survive their flight and can be picked up
    if b.ammo and b.hit then
      if P.chance(world,b.victim and 45 or 65) then
        local x,y = b.x-b.dx*10,b.y-b.dy*10
        if G.fits(self.scene:grid(),x,y) then W.scatter(world,b.ammo,x,y,self.spent) end
      end
      b.ammo = nil
    end
  end
  for _,b in ipairs(self.scene.bolts) do   -- a missed shot is only known once it has passed
    if b.wide and not b.victim then
      local v = self.byId[b.target]
      if not v then b.wide = nil
      elseif b.hit or (v.d.x-b.x)*b.dx+(v.d.y-b.y)*b.dy < 0 then
        b.wide = nil
        self:float(b.target,"miss",0.8,0.8,0.8)
      end
    end
  end
  for i=#self.floats,1,-1 do
    local f = self.floats[i]
    f.t,f.y = f.t-dt,f.y-18*dt
    if f.t <= 0 then table.remove(self.floats,i) end
  end
  for i=#self.flashes,1,-1 do
    local f = self.flashes[i]
    f.t = f.t-dt
    if f.t <= 0 then table.remove(self.flashes,i) end
  end
end

--- Whether a fight is on: someone hostile has noticed the party or is being fought.
function B:danger(camping)
  for _,a in ipairs(self.actors) do
    if a.foe then
      if a.target or a.found then return true end
      -- An ambush is already on its way before the first scan or a clear line of sight.
      if camping and (a.mind.state == "hunt" or a.mind.state == "run") then return true end
    elseif a.phase == "windup" or a.phase == "cast" and self.byId[a.target] and self.byId[a.target].foe then return true end
  end
  return false
end

-- ------------------------------------------------------------ appearance
--- Pose for drawing only. The host runs its own melee and firing when it sees these states.
function B:pose(a)
  if a.guarding then return "parry" end
  if a.phase == "windup" then return a.weapon.range and "aim" or a.t > 0.12 and "attack1" or "attack2" end
  if a.phase == "recover" then
    local since = a.full-a.t
    if a.weapon.range then return since < 0.2 and "fire" or "reload" end
    return since < 0.25 and "attack3" or "aim"
  end
  if a.phase == "cast" then local def = D.abilities[a.casting.ability] return (def.needs == "melee" or def.strike) and "attack1" or "aim" end
  if a.phase == "tend" or a.phase == "drink" or a.phase == "lift" or a.phase == "busy" or a.working and not a.phase and a.p.job then return "reload" end
  if a.found and a.d.mm_hold then return "aim" end
end

--- Put the look and worn equipment of a record on a host soldier or a body.
function B.dress(world,id,target)
  local p = world.people[id]
  Wardrobe.clear(target)   -- what was taken off must not linger
  if p.species then return target end   -- no human body to dress. See B:bodies.
  assert(Wardrobe.setLook(target,p.look),"Missing appearance " .. p.look)
  for _,piece in ipairs(P.kit(world,id).armour) do
    if piece.def.wear then assert(Wardrobe.equip(target,piece.def.wear),"Missing appearance " .. piece.def.wear) end
  end
  return target
end

-- Where the blade in the other hand points, in degrees. The hand itself is part of the body picture.
local blade = {idle=-14,aim=16,attack1=-40,attack2=6,attack3=30,parry=60}
--- Draw the second weapon. Wardrobe places one weapon and leaves this hand free at a known point.
function B:other(d,grips)
  local a = self.byId[d.mm_id]
  local image = d.mm_off and _G["top_" .. d.mm_off]
  local hold,state = grips.hold("one_hand",d.state,false)
  if not a or not image or not hold or hold.stock then return end
  local hand = type(hold.other) == "table" and hold.other or grips.rest.hand
  local angle = a.offphase == "windup" and -75 or a.offphase == "recover" and a.offt > a.off.recover*1.4/a.stats.quick-0.2 and 25 or blade[state] or 0
  grips.draw(image,{at=hand,angle=angle},d.x,d.y,d.rotation)
end

-- Creatures are not in the list the host draws. They stay low, so they go under everyone who stands.
function B:creature(id,p)
  local g,a = love.graphics,self.byId[id]
  local pose = p.state == "dead" and "dead" or p.state == "down" and "down" or "stand"
  local x,y,r = p.x,p.y,p.facing
  if a then
    x,y,r = a.d.x,a.d.y,a.d.rotation
    a.walked = (a.walked or 0)+min(20,apart(x,y,a.drawnx or x,a.drawny or y))
    a.drawnx,a.drawny = x,y
    if a.mind and a.mind.state == "sleep" then pose = "sleep"
    elseif a.phase == "windup" then pose = a.t > 0.1 and "crouch" or "lunge"
    elseif a.phase == "recover" and a.full-a.t < 0.2 then pose = "lunge" end
  end
  if p.state == "dead" or P.bleeding(p) > 0 then
    g.setColor(0.30,0.03,0.03,0.55)
    g.ellipse("fill",x+3,y+2,18,13)
  end
  R.draw(D.species[p.species].rig,x,y,r,pose,a and a.walked,nil,a and a.weapon.art)
end

-- Someone of the settlement. They stand about and turn to whoever comes close.
function B:resident(id,p)
  local g = love.graphics
  self.dressed = self.dressed or {}
  local body = self.dressed[id] or B.dress(self.world,id,{})
  self.dressed[id] = body
  local near,want = 130,p.facing
  for _,a in ipairs(self.actors) do
    local d = apart(a.d.x,a.d.y,p.x,p.y)
    if d < near then near,want = d,math.atan2(p.x-a.d.x,a.d.y-p.y) end
  end
  body.turn = body.turn or p.facing
  local off = (want-body.turn+math.pi)%(2*math.pi)-math.pi
  body.turn = body.turn+max(-0.06,min(0.06,off))
  local frame = Wardrobe.frame(body.modularVariant,"idle","one_hand")
  if not frame then return end
  g.setColor(0,0,0,0.25) g.ellipse("fill",p.x+2,p.y+3,13,11)
  g.setColor(1,1,1)
  g.draw(frame,p.x,p.y,body.turn,0.5,0.5,frame:getWidth()/2,frame:getHeight()/2)
end

--- Casualties and corpses, drawn on the ground from their records, and the light of called creatures.
function B:bodies()
  local g,world = love.graphics,self.world
  for _,a in ipairs(self.actors) do
    if a.p.owner then
      for i=3,1,-1 do g.setColor(0.45,0.65,1,0.16) g.circle("fill",a.d.x,a.d.y,10+i*7) end
    end
  end
  for id,p in pairs(world.people) do
    if p.side == "folk" and p.location == world.active then if self.scene:shown(p.x,p.y) then self:resident(id,p) end
    elseif p.species and p.location == world.active and self.scene:shown(p.x,p.y) then self:creature(id,p)
    elseif p.location == world.active and p.state ~= "up" and self.scene:shown(p.x,p.y) then
      self.dressed = self.dressed or {}
      local body = self.dressed[id] or B.dress(world,id,{})
      self.dressed[id] = body
      local frame = Wardrobe.frame(body.modularVariant,p.state == "dead" and "dead" or "pinned")
      if p.state == "dead" or P.bleeding(p) > 0 then
        g.setColor(0.30,0.03,0.03,0.55)
        g.ellipse("fill",p.x+4,p.y+3,24,17)
      end
      if frame then
        local shade = p.state == "dead" and 0.62 or 0.9
        g.setColor(shade,shade,shade)
        g.draw(frame,p.x,p.y,p.facing,0.5,0.5,frame:getWidth()/2,frame:getHeight()/2)
      end
    end
  end
end

--- Condition bars, casualty rings and floating results, over the fog.
--- show: what the player wants to see, by the names in prefs.lua. Signs of danger to one of the party are always there.
function B:draw(z,show)
  local g,world = love.graphics,self.world
  for _,a in ipairs(self.actors) do
    local d,p = a.d,a.p
    local full = a.stats.maxHealth
    if show.bars and self.scene:shown(d.x,d.y) and (a.foe or p.health < full or self:danger()) then
      g.setColor(0,0,0,0.6)
      g.rectangle("fill",d.x-15,d.y-25,30,4)
      if a.foe then g.setColor(0.85,0.25,0.2) else g.setColor(0.35,0.8,0.35) end
      g.rectangle("fill",d.x-14,d.y-24,28*min(1,p.health/full),2)
      if P.bleeding(p) > 0 then g.setColor(1,0.2,0.2) g.circle("fill",d.x+20,d.y-23,2.5) end
    end
    if self.scene:shown(d.x,d.y) then
      local state = a.mind and a.mind.state
      local mark = state == "sleep" and "z" or (state == "wary" or state == "search") and "?" or state == "run" and "!" or nil
      if mark and show.signs then
        g.setFont(daFont)
        local size = 1.2/max(0.6,z)
        g.setColor(0,0,0,0.8) g.print(mark,d.x+17,d.y-39,0,size)
        if mark == "?" then g.setColor(1,0.9,0.4) elseif mark == "!" then g.setColor(1,0.4,0.3) else g.setColor(0.7,0.8,1) end
        g.print(mark,d.x+16,d.y-40,0,size)
      end
      if a.phase == "call" then   -- a horn at the lips. A hard blow stops it.
        local left = 1-a.t/a.full
        g.setLineWidth(3)
        g.setColor(0,0,0,0.5) g.circle("line",d.x,d.y,28)
        g.setColor(1,0.75,0.3,0.95) g.arc("line","open",d.x,d.y,28,-math.pi/2,-math.pi/2+2*math.pi*left)
        g.setLineWidth(1.5)
        for i=0,2 do g.setColor(1,0.75,0.3,0.6*(1-(left*3+i/3)%1)) g.circle("line",d.x,d.y,28+45*((left*3+i/3)%1)) end
      end
      for i,e in ipairs(p.effects) do
        local c = D.effects[e.id].colour
        g.setColor(0,0,0,0.7) g.circle("fill",d.x-15+(i-1)*7,d.y-30,3.2)
        g.setColor(c[1],c[2],c[3]) g.circle("fill",d.x-15+(i-1)*7,d.y-30,2.3)
      end
      if a.phase == "cast" and a.full > 0 then   -- how far the cast has come
        local c = D.abilities[a.casting.ability].tint or {0.95,0.9,0.7}
        g.setLineWidth(3)
        g.setColor(0,0,0,0.5) g.circle("line",d.x,d.y,28)
        g.setColor(c[1],c[2],c[3],0.95)
        g.arc("line","open",d.x,d.y,28,-math.pi/2,-math.pi/2+2*math.pi*(1-a.t/a.full))
      end
    end
  end
  g.setFont(daFont)
  for _,p in pairs(world.people) do
    if show.names and p.side == "folk" and p.location == world.active and self.scene:shown(p.x,p.y) then
      local text = p.name .. (p.captive and ", prisoner" or p.patient and ", recovering" or p.trade and ", " .. D.folk[p.trade].title:lower() or "")
      local x = p.x-daFont:getWidth(text)*0.5/max(0.6,z)
      g.setColor(0,0,0,0.75) g.print(text,x+1/z,p.y+18+1/z,0,1/max(0.6,z))
      if p.trade then g.setColor(0.95,0.82,0.5) else g.setColor(0.72,0.88,0.75) end
      g.print(text,x,p.y+18,0,1/max(0.6,z))
    end
  end
  for _,a in ipairs(self.actors) do   -- progress of a piece of work
    local job = a.working and a.p.job
    if job then
      g.setLineWidth(3)
      g.setColor(0,0,0,0.5) g.circle("line",a.d.x,a.d.y,28)
      g.setColor(0.7,0.95,0.5,0.95) g.arc("line","open",a.d.x,a.d.y,28,-math.pi/2,-math.pi/2+2*math.pi*min(1,job.done))
    end
  end
  for _,a in ipairs(self.actors) do   -- where a slow blow or a spell of the enemy will land
    local c = a.foe and a.phase == "cast" and a.casting
    local def = c and D.abilities[c.ability]
    if def and def.target == "circle" and c.x and self.scene:shown(c.x,c.y) then
      local t = def.tint or {1,0.4,0.2}
      local left = 1-a.t/a.full
      g.setColor(t[1],t[2],t[3],0.16) g.circle("fill",c.x,c.y,def.radius)
      g.setColor(t[1],t[2],t[3],0.32) g.circle("fill",c.x,c.y,def.radius*left)
      g.setColor(t[1],t[2],t[3],0.95) g.setLineWidth(2.5) g.circle("line",c.x,c.y,def.radius)
    end
  end
  for _,p in pairs(world.people) do
    if p.location == world.active and p.state == "down" and self.scene:shown(p.x,p.y) then
      local full = 30+(p.attributes.CON-10)*2
      if p.stable then g.setColor(0.4,0.8,1,0.9) elseif p.side == "party" then g.setColor(1,0.3,0.2,0.95) else g.setColor(0.7,0.4,0.3,0.6) end
      g.setLineWidth(3)
      local left = p.stable and 1 or max(0.02,min(1,(p.dying or 0)/full))
      g.arc("line","open",p.x,p.y,26,-math.pi/2,-math.pi/2+2*math.pi*left)
    end
  end
  for _,f in ipairs(self.flashes) do
    if f.bolt and (self.scene:shown(f.x,f.y) or self.scene:shown(f.bolt[#f.bolt-1],f.bolt[#f.bolt])) then
      local left = f.t/0.45
      g.setColor(f.tint[1],f.tint[2],f.tint[3],0.3*left) g.setLineWidth(f.radius) g.line(f.bolt)
      g.setColor(f.tint[1],f.tint[2],f.tint[3],0.8*left) g.setLineWidth(5) g.line(f.bolt)
      g.setColor(1,1,1,left) g.setLineWidth(2) g.line(f.bolt)
    elseif not f.bolt and self.scene:shown(f.x,f.y) then
      local left = f.t/0.45
      g.setColor(f.tint[1],f.tint[2],f.tint[3],0.45*left) g.circle("fill",f.x,f.y,f.radius*(1-left*0.4))
      g.setColor(1,1,1,0.5*left) g.setLineWidth(2) g.circle("line",f.x,f.y,f.radius*(1-left*0.4))
    end
  end
  g.setFont(daFont)
  for _,f in ipairs(show.floats and self.floats or {}) do
    if self.scene:shown(f.x,f.y+26) then
      local size = f.size/max(0.6,z)
      local x = f.x-daFont:getWidth(f.text)*size/2
      g.setColor(0,0,0,min(1,f.t*2)*0.8) g.print(f.text,x+1/z,f.y+1/z,0,size)
      g.setColor(f.r,f.g,f.b,min(1,f.t*2)) g.print(f.text,x,f.y,0,size)
    end
  end
end
return B
