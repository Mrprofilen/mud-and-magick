-- Abilities of every kind: what they cost, whom they reach, what they do and when they are worth using.
-- The preview, the player's order and smart casting all ask the same questions here.
-- Pure rules. The live side walks into range, waits out the cast and flies the projectiles.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local C = require("includes/mud_and_magick/combat")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/nature")
local Rules = require("includes/mud_and_magick/rules")
local A = {}
local max,min,floor,ceil,sqrt = math.max,math.min,math.floor,math.ceil,math.sqrt

local function apart(ax,ay,bx,by) return sqrt((ax-bx)^2+(ay-by)^2) end
local function trace(world,x1,y1,x2,y2) return G.trace(W.grid(world.locations[world.active]),x1,y1,x2,y2) end

--- An ability the way somebody in this world knows it, at their rank.
local function known(world,by,ability) return Q.ability(world.people[by],ability) end
A.known = known
--- Whether something is meant to hurt or hinder. Nobody in a sanctuary does that.
function A.harms(def) return def.target == "enemy" or def.blast ~= nil or def.volley ~= nil or def.strike ~= nil end
local function calm(p) for _,e in ipairs(p.effects) do if D.effects[e.id].calm then return true end end return false end
A.calm = calm

--- Abilities someone can activate, in a fixed order.
function A.list(p)
  local list = {}
  for _,id in ipairs(D.abilityOrder) do if p.known[id] and not D.abilities[id].passive then list[#list+1] = id end end
  return list
end

-- ------------------------------------------------------------ concentration
--- Everything someone sustains: rows of ability, title, cost and whom it is on. Order is stable.
function A.sustained(world,by)
  local rows,seen = {},{}
  local ids = {}
  for id in pairs(world.people) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local p = world.people[id]
    local function add(ability)
      if seen[ability] then seen[ability].on = seen[ability].on .. ", " .. p.name return end
      local def = known(world,by,ability)
      seen[ability] = {ability=ability,title=def.title,focus=def.focus or 0,on=p.name}
      rows[#rows+1] = seen[ability]
    end
    for _,e in ipairs(p.effects) do if e.by == by and not e.left then add(e.from) end end
    if p.owner == by and p.state == "up" then add(p.from) end
  end
  return rows
end
--- Concentration in use and available.
function A.focus(world,by)
  local used = 0
  for _,row in ipairs(A.sustained(world,by)) do used = used+row.focus end
  return used,P.maxFocus(world.people[by])
end
function A.sustains(world,by,ability)
  for _,row in ipairs(A.sustained(world,by)) do if row.ability == ability then return row end end
end

--- End one sustained ability on purpose or because concentration broke.
function A.dismiss(world,by,ability,events)
  for id,p in pairs(world.people) do
    for i=#p.effects,1,-1 do
      local e = p.effects[i]
      if e.by == by and e.from == ability and not e.left then
        table.remove(p.effects,i)
        events[#events+1] = {type="ended",id=id,by=by,effect=e.id}
      end
    end
    if p.owner == by and p.from == ability and p.state == "up" then P.vanish(world,id,events) end
  end
end

-- How much an effect of a group does. Of two only the stronger counts, whatever they are called.
local function might(def) return def.ward or def.rank or 0 end
--- Put an effect on someone. The same effect is renewed, and a better rank of it replaces a lesser one. Of one group only
--- the strongest stays.
--- Returns false when something at least as strong from the same group is already there.
function A.affect(world,id,effect,by,from,lasts,events)
  local p,rank = world.people[id],from and D.abilities[from] and world.people[by] and Q.rankOf(world.people[by],from) or 1
  local def = D.effect(effect,rank,from)
  if def.shakes and lasts and K.is(p,"firm") then lasts = lasts*0.5 end
  for i=#p.effects,1,-1 do
    local e = p.effects[i]
    local other = Q.effect(e)
    if e.id == effect then
      local had = e.rank or 1
      if had > rank then return false end
      if had == rank and not lasts and not e.left then return false end   -- already sustained
      if e.left and lasts then
        if had == rank and e.left >= lasts then return false end
        e.left,e.by,e.from,e.rank = had == rank and lasts or max(lasts,e.left),by,from,rank > 1 and rank or nil
        return true
      end
      table.remove(p.effects,i)
    elseif def.group and other.group == def.group then
      if might(other) >= might(def) then return false end
      table.remove(p.effects,i)
      events[#events+1] = {type="ended",id=id,by=e.by,effect=e.id}
    end
  end
  p.effects[#p.effects+1] = {id=effect,by=by,from=from,left=lasts,rank=rank > 1 and rank or nil}
  events[#events+1] = {type="effect",id=id,by=by,effect=effect,from=from,lasts=lasts}
  return true
end
local function affected(world,p,by,ability)
  local effect,rank = D.abilities[ability].effect,Q.rankOf(world.people[by],ability)
  local def = D.effect(effect,rank,ability)
  for _,e in ipairs(p.effects) do
    local other = Q.effect(e)
    if e.id == effect and (e.rank or 1) >= rank or def.group and e.id ~= effect and other.group == def.group and might(other) >= might(def) then return true end
  end
  return false
end

-- ------------------------------------------------------------ requirements and costs
--- The set that satisfies an ability's need for equipment, the current one first. nil when there is none.
function A.wields(kit,need,current)
  for _,set in ipairs(current == 2 and {2,1} or {1,2}) do
    local s = kit.sets[set]
    local def = s.mainDef
    if need == "shield" then if s.offDef and s.offDef.slot == "shield" then return set end
    elseif need == "ranged" then if def and def.range and (kit.count[def.ammo] or 0) > 0 then return set end
    elseif def and not def.range then return set end
  end
  if need == "melee" then
    if not kit.sets[current or 1].mainDef then return current or 1 end   -- bare hands
    for set=1,2 do if not kit.sets[set].mainDef then return set end end
  end
end

--- Mana an ability costs this person now. Tiredness makes it dearer and a wand in hand cheaper. What is free stays free.
--- stats: the current ones, if they are known.
function A.cost(world,by,ability,stats)
  local n = known(world,by,ability).mana or 0
  if n == 0 then return 0 end
  local s = stats or P.stats(world,by)
  return max(1,floor(ceil(n*(s.dear or 1)-1e-6)*s.thrift+0.5))
end
--- Seconds until it takes effect. Armour and tiredness slow spells down, not techniques.
function A.time(world,by,ability,stats)
  local def = known(world,by,ability)
  return def.cast*(def.school and (stats or P.stats(world,by)).hinder or 1)
end

--- Why an ability cannot be used now, or nil. Range and target are judged by the survey.
function A.refusal(world,by,ability,stats)
  local p,def = world.people[by],known(world,by,ability)
  if p.state ~= "up" then return p.name .. " cannot act" end
  if not p.known[ability] then return p.name .. " does not know that" end
  if p.cooling[ability] then return string.format("%s is ready in %.0f s",def.title,math.ceil(p.cooling[ability])) end
  if p.mana < A.cost(world,by,ability,stats) then return "Not enough mana for " .. def.title end
  if def.stamina and p.stamina < def.stamina then return p.name .. " is too tired for " .. def.title end
  if A.harms(def) and calm(p) then return p.name .. " cannot attack while Sanctuary is active" end
  if def.blink and p.carries then return p.name .. " cannot do that while carrying someone" end
  if def.needs and not A.wields(I.kit(world,by),def.needs,p.set) then
    return def.title .. (def.needs == "ranged" and " needs a bow and arrows" or def.needs == "shield" and " needs a shield" or " needs a melee weapon")
  end
  if def.sustained then
    if A.sustains(world,by,ability) then return def.title .. " is already active" end
    local used,most = A.focus(world,by)
    if used+(def.focus or 0) > most then
      return string.format("%s needs %d concentration, but %d of %d is in use",def.title,def.focus,used,most) .. (P.fatigue(p) > 0 and ". " .. p.name .. " is " .. P.wearyWords[P.fatigue(p)] or "")
    end
  end
end

local function pay(world,by,ability,share)
  local p,def = world.people[by],known(world,by,ability)
  p.mana = max(0,p.mana-A.cost(world,by,ability)*share)
  p.stamina = max(0,p.stamina-(def.stamina or 0)*share)
end
--- Interrupted: a quarter of the cost is lost and nothing cools down.
function A.falter(world,by,ability) pay(world,by,ability,0.25) end

--- How strongly someone casts. Attributes, training and aptitude all matter a little, and so does what the company
--- holds in hand. Enemies get nothing from their staves, or every group with a shaman would become harder.
function A.power(world,by,ability)
  local p,def = world.people[by],D.abilities[ability]
  if not def.school then return 1 end
  local mind = def.school == "arcane" and p.attributes.INT or p.attributes.WIS
  local gift = def.school == "arcane" and (p.aptitude-3)*0.04 or 0
  local tool = p.side == "foe" and 0 or P.stats(world,by).spell
  return max(0.4,(1+(mind-10)*0.04+gift)*(1+(Q.skill(p,def.school)-10)*0.004))*(1+tool)*(1+Q.mastery(p,def.school))
end

--- Health a healing ability is expected to restore.
function A.healing(world,by,ability)
  local heal = known(world,by,ability).heal
  if heal.share then return P.maxHealth(world.people[by])*heal.share end
  return (heal.low+heal.high)/2*A.power(world,by,ability)
end

-- ------------------------------------------------------------ where it goes
--- Range of an ability for this person. Melee techniques use the weapon's reach.
function A.range(world,by,ability)
  local p,def = world.people[by],known(world,by,ability)
  if def.needs == "melee" then
    local kit = I.kit(world,by)
    return (I.arms(kit,A.wields(kit,"melee",p.set) or p.set)).reach
  end
  return def.range
end

-- Sharing an opponent does not make two groups allies for healing and buffs.
local function allied(world,p,o)
  if p.side ~= o.side then return false end
  if p.side == "party" then return true end
  local a,b = D.roles[(world.people[p.owner] or p).role],D.roles[(world.people[o.owner] or o).role]
  return a == b or a and b and a.side == b.side
end

--- What an ability would do if it were used at a person (aim.id) or a point (aim.x, aim.y) from here.
--- aim.landed: it already arrived at that point.
--- seen(id) limits the answer to what the player may know. Leave it out for the actual effect.
--- ok: a valid target. reason: why not. far: it must come closer first. x, y: where it lands.
--- hits: everyone affected as intended. risk: friends who would be hurt.
function A.survey(world,by,ability,aim,seen)
  local p,def = world.people[by],known(world,by,ability)
  local view = {ok=true,hits={},risk={},range=A.range(world,by,ability)}
  local function no(reason) view.ok,view.reason = false,reason return view end
  local harmful = def.blast or def.volley or def.strike or def.shot or def.bolt
  -- A sweeping blow goes over those on the ground and may hit anybody else in its way.
  local function spared(id,other) return def.strike and (id == by or other.state == "down") end
  local function touch(id)
    local other = world.people[id]
    if not (harmful and other.side == p.side) then view.hits[#view.hits+1] = id
    elseif not Rules.spares(world.rules,def.volley ~= nil or def.shot ~= nil) then view.risk[#view.risk+1] = id end   -- otherwise it passes them by
  end
  -- Everyone who is alive here, in a stable order, and passes the test.
  local function each(test)
    local ids = {}
    for id,other in pairs(world.people) do
      if other.side ~= "folk" and other.location == p.location and other.state ~= "dead" and (not seen or seen(id)) and test(id,other) then ids[#ids+1] = id end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do touch(id) end
  end
  if def.target == "self" then
    view.x,view.y = p.x,p.y
    if def.heal and p.health >= P.maxHealth(p)-0.5 then return no(p.name .. " is not hurt") end
    touch(by)
    return view
  end
  if def.target == "party" then
    view.x,view.y,view.radius = p.x,p.y,def.radius
    each(function(_,other)
      return allied(world,p,other) and other.state == "up" and apart(p.x,p.y,other.x,other.y) <= def.radius
        and not trace(world,p.x,p.y,other.x,other.y)
    end)
    for _,id in ipairs(view.hits) do if not affected(world,world.people[id],by,ability) then return view end end
    return no("Everyone nearby already has this or something better")
  end
  if def.target == "enemy" or def.target == "ally" then
    local other = aim.id and world.people[aim.id]
    if not other or seen and not seen(aim.id) then return no(def.target == "enemy" and "Click an enemy" or "Click an ally") end
    view.x,view.y = other.x,other.y
    if other.state == "dead" then return no(other.name .. " is dead") end
    if def.target == "enemy" and other.side == p.side then return no("You cannot use this on an ally") end
    if def.target == "ally" and not allied(world,p,other) then return no("You cannot use this on an enemy") end
    -- Projectile attacks require a standing target, including at the end of the wind-up.
    if other.state == "down" and (def.shot or def.bolt) then return no(other.name .. " is down") end
    if other.state == "down" and not def.fallen and def.target == "ally" then return no(other.name .. (other.stable and " is unconscious but stable. You can heal them once they wake up" or " is down. Treat their wounds first")) end
    if other.owner and (def.mend or def.close or def.cure) then return no("Summoned spirits have no wounds to treat") end
    if def.cure and not other.poison then return no(other.name .. " is not poisoned") end
    if def.mend and not A.broken(other) then return no(other.name .. " has no broken bones") end
    if def.close and not P.needsCare(other) then return no(other.name .. " is not bleeding") end
    if def.heal and other.health >= P.maxHealth(other)-0.5 then return no(other.name .. " is not hurt") end
    if def.effect and affected(world,other,by,ability) then return no(other.name .. " already has this or something better") end
    view.far = aim.id ~= by and (apart(p.x,p.y,other.x,other.y) > view.range or trace(world,p.x,p.y,other.x,other.y) ~= nil)
    touch(aim.id)
    return view
  end
  local x,y = aim.x,aim.y
  if aim.id and world.people[aim.id] then x,y = world.people[aim.id].x,world.people[aim.id].y end
  if not x then return no("Click a place on the map") end
  if def.target == "cone" then   -- direction only, always possible from here
    local length = max(1,apart(p.x,p.y,x,y))
    view.dx,view.dy,view.x,view.y = (x-p.x)/length,(y-p.y)/length,p.x,p.y
    local reach,cos = view.range+(def.needs == "melee" and 8 or 0),math.cos(math.rad(def.angle/2))
    each(function(id,other)
      local d = apart(p.x,p.y,other.x,other.y)
      if id == by or d > reach or spared(id,other) then return false end
      return d < 1 or ((other.x-p.x)*view.dx+(other.y-p.y)*view.dy)/d >= cos and not trace(world,p.x,p.y,other.x,other.y)
    end)
    return view
  end
  if def.target == "line" then   -- direction only as well. It goes on behind whoever it was aimed at, up to a wall.
    local length = apart(p.x,p.y,x,y)
    if length < 1 then return no("Click in the direction to aim") end
    view.dx,view.dy = (x-p.x)/length,(y-p.y)/length
    local wall,wx,wy = trace(world,p.x,p.y,p.x+view.dx*view.range,p.y+view.dy*view.range)
    view.length = wall and apart(p.x,p.y,wx,wy) or view.range
    view.x,view.y,view.width = p.x+view.dx*view.length,p.y+view.dy*view.length,def.width
    each(function(id,other)
      local along = (other.x-p.x)*view.dx+(other.y-p.y)*view.dy
      return id ~= by and along > 0 and along <= view.length+4 and math.abs((other.x-p.x)*view.dy-(other.y-p.y)*view.dx) <= def.width
        and not trace(world,p.x,p.y,other.x,other.y)
    end)
    return view
  end
  local distance = apart(p.x,p.y,x,y)
  view.x,view.y,view.radius = x,y,def.radius
  if def.target == "place" then   -- they go nowhere to do it
    if distance > view.range then return no("That is too far away") end
    if not G.fits(W.grid(world.locations[world.active]),x,y) then return no("There is not enough room there") end
    if trace(world,p.x,p.y,x,y) then return no("Something is in the way") end
    for id,other in pairs(world.people) do
      if id ~= by and other.location == p.location and other.state == "up" and (not seen or seen(id)) and apart(x,y,other.x,other.y) < 20 then return no("Someone is standing there") end
    end
    return view
  end
  if def.target == "point" then
    if not G.fits(W.grid(world.locations[world.active]),x,y) then return no("There is not enough room there") end
    view.far = distance > view.range or trace(world,p.x,p.y,x,y) ~= nil
    return view
  end
  -- A circle. It lands at the first wall, so a doorway that is not open keeps it on this side.
  view.far = distance > view.range
  -- Once it has landed, only the place counts. The caster may have moved meanwhile.
  local wall,wx,wy
  if not aim.landed then wall,wx,wy = trace(world,p.x,p.y,x,y) end
  if wall then
    view.blocked,view.far = true,apart(p.x,p.y,wx,wy) > view.range
    local back = min(10,apart(p.x,p.y,wx,wy))/max(1,distance)
    view.x,view.y = wx-(x-p.x)*back,wy-(y-p.y)*back
  end
  each(function(id,other)
    if spared(id,other) then return false end
    return apart(view.x,view.y,other.x,other.y) <= def.radius and not trace(world,view.x,view.y,other.x,other.y)
  end)
  return view
end

function A.broken(p)
  for i,w in ipairs(p.wounds) do if w.kind ~= "bleeding" then return i end end
end

-- ------------------------------------------------------------ taking effect
-- Whether anybody is there to fight. Spells cast for practice earn no share of the next fight.
local function contested(world,p)
  for _,o in pairs(world.people) do
    if o.side ~= "folk" and o.side ~= p.side and o.location == p.location and o.state == "up" and apart(o.x,o.y,p.x,p.y) < 600 then return true end
  end
  return false
end

--- Put an effect on someone and remember who helped. Hindering an enemy counts like helping a friend.
function A.inflict(world,id,effect,by,from,lasts,events)
  local p,other = world.people[by],world.people[id]
  if not A.affect(world,id,effect,by,from,lasts,events) then return false end
  if id ~= by and (D.effects[effect].harmful or false) == (other.side ~= p.side) and contested(world,p) then Q.credit(world,by,6) end
  return true
end

--- Pay for an ability at the moment it takes effect.
function A.pay(world,by,ability)
  local def,p = known(world,by,ability),world.people[by]
  pay(world,by,ability,1)
  if def.cooldown then p.cooling[ability] = def.cooldown end
end

-- How much of its power a blast has where someone stands: all of it in the middle, less towards the edge.
local function fading(def,view,other)
  if not def.core then return 1 end
  local inner = def.radius*def.core
  return 1-(1-def.rim)*max(0,min(1,(apart(view.x,view.y,other.x,other.y)-inner)/(def.radius-inner)))
end
--- Apply everything that needs no weapon and no flight. A projectile spell calls this where it lands.
function A.apply(world,by,ability,aim,events,releasedPower)
  local def,p = known(world,by,ability),world.people[by]
  local view = A.survey(world,by,ability,aim)
  -- Switching sets while a spell is in flight cannot change its strength.
  local power = releasedPower or A.power(world,by,ability)
  if def.blast then
    -- Friends and fallen enemies can take damage but only standing opposition teaches.
    local practice = false
    for _,list in ipairs({view.hits,view.risk}) do
      for _,id in ipairs(list) do
        local other = world.people[id]
        local before = other.state
        if before == "up" and other.side ~= p.side then practice = true end
        C.resolve(world,by,id,{weapon=def.blast,sure=true,open=true,power=power*fading(def,view,other),side="front"},events)
        if def.inflict and before == "up" and other.state == "up" then A.inflict(world,id,def.inflict,by,ability,def.lasts,events) end
      end
    end
    if practice then Q.practice(world,by,def.school,0.8) end
    return
  end
  if def.blink then
    if view.ok then p.x,p.y,p.targetx,p.targety = view.x,view.y,view.x,view.y events[#events+1] = {type="blinked",id=by} end
    if contested(world,p) then Q.practice(world,by,def.school,0.4) end
    return
  end
  if def.heal then
    local id = def.target == "self" and by or aim.id
    local other = world.people[id]
    local amount = def.heal.share and A.healing(world,by,ability) or (def.heal.low+P.dice(world,def.heal.high-def.heal.low+1)-1)*power
    local given = min(amount,P.maxHealth(other)-other.health)
    other.health = other.health+given
    if def.rest then other.stamina = min(P.maxStamina(other),other.stamina+def.rest) end
    if id ~= by then Q.credit(world,by,given) end
    if given > 2 and def.school then Q.practice(world,by,def.school,0.8) end
    events[#events+1] = {type="healed",id=id,by=by,amount=given,from=ability,full=amount}
  elseif def.close then
    local other = world.people[aim.id]
    for i=#other.wounds,1,-1 do if other.wounds[i].kind == "bleeding" then table.remove(other.wounds,i) end end
    if other.state == "down" then other.stable,other.waking,other.dying = true,max(8,20-(other.attributes.CON-10)),nil end
    Q.credit(world,by,10)
    Q.practice(world,by,def.school,0.8)
    events[#events+1] = {type="tended",id=aim.id,by=by,stable=other.stable or false}
  elseif def.cure then
    P.cleanse(world,aim.id,by,ability,events)
    if aim.id ~= by then Q.credit(world,by,8) end
    Q.practice(world,by,def.school,0.8)
  elseif def.mend then
    local other = world.people[aim.id]
    local w = table.remove(other.wounds,A.broken(other))
    Q.practice(world,by,def.school,1)
    events[#events+1] = {type="mended",id=aim.id,by=by,kind=w.kind,region=w.region}
  elseif def.summon then
    local t = D.summons[def.summon]
    local id = I.id(world,"person")
    local n = {name=t.name,look=t.look,side=p.side,owner=by,from=ability,kind=def.summon,natural=t.natural,attributes={},wounds={},
      state="up",coins=0,facing=p.facing,set=1,location=p.location,x=view.x,y=view.y,targetx=view.x,targety=view.y,
      path={},known={},callings={},effects={},cooling={},auto={},prof={},aptitude=0,xp=0,credit=0,mana=0}
    for name,value in pairs(t.attributes) do n.attributes[name] = value end
    n.attributes.CON = min(20,n.attributes.CON+Q.levels(p,def.class)+(def.spirit or 0)*2)   -- grows with the caster
    n.attributes.STR = min(20,n.attributes.STR+(def.spirit or 0)*2)
    n.health,n.stamina = P.maxHealth(n),P.maxStamina(n)
    world.people[id] = n
    if def.school and contested(world,p) then Q.practice(world,by,def.school,0.8) end
    events[#events+1] = {type="summoned",id=id,by=by}
  elseif def.effect then
    local useful = false
    for _,id in ipairs(view.hits) do useful = A.inflict(world,id,def.effect,by,ability,def.lasts,events) or useful end
    if useful and def.school then Q.practice(world,by,def.school,0.4) end
  end
end

-- ------------------------------------------------------------ keeping hold
local function composure(world,id,school)
  local p = world.people[id]
  return 55+(p.attributes.CON-10)*2+(p.attributes.WIS-10)*2+(school and (Q.skill(p,school)-10)*0.3 or 0)+K.sum(p,"steady")+P.led(world,id)*1.5
end
--- Whether a cast survives being hurt. Only casualties always lose it. Returns also the chance and the roll.
function A.steady(world,id,ability,amount)
  local def = D.abilities[ability]
  if def.steady == "stable" then return true end
  local share = amount/P.maxHealth(world.people[id])
  local chance = max(5,min(95,composure(world,id,def.school)-share*150-(def.steady == "sensitive" and 25 or 0)))
  local ok,roll = P.test(world,chance)
  return ok,chance,roll
end
--- A heavy blow can break concentration. The newest burden goes first.
function A.shaken(world,id,amount,events)
  local p = world.people[id]
  if p.state ~= "up" or amount/P.maxHealth(p) < 0.2 then return end
  local rows = A.sustained(world,id)
  local most
  for _,row in ipairs(rows) do if row.focus > 0 and (not most or row.focus > most.focus) then most = row end end
  if not most then return end
  local chance = max(5,min(95,composure(world,id,D.abilities[most.ability].school)+20-amount/P.maxHealth(p)*100))
  local ok,roll = P.test(world,chance)
  if ok then return end
  events[#events+1] = {type="shaken",id=id,ability=most.ability,chance=chance,roll=roll}
  A.dismiss(world,id,most.ability,events)
end

--- Someone too tired for everything they keep up lets go of what frees just enough, or else of the greatest burden first.
--- This needs no memory of what was cast when, so a loaded game decides the same.
function A.strain(world,by,events)
  if world.people[by].state ~= "up" then return end
  while true do
    local used,most = A.focus(world,by)
    if used <= most then return end
    local least,greatest
    for _,row in ipairs(A.sustained(world,by)) do
      if row.focus >= used-most and (not least or row.focus < least.focus) then least = row end
      if row.focus > 0 and (not greatest or row.focus > greatest.focus) then greatest = row end
    end
    local row = least or greatest
    events[#events+1] = {type="strained",id=by,ability=row.ability}
    A.dismiss(world,by,row.ability,events)
  end
end

-- ------------------------------------------------------------ smart casting
--- Whether using an ability by itself leaves the mana that is kept back for emergencies. What is free always does.
function A.spare(world,by,ability,stats)
  local cost,p = A.cost(world,by,ability,stats),world.people[by]
  return cost == 0 or p.mana-cost >= P.maxMana(p)*0.2
end
local order = {"shelter","escape","heal","stop","cure","selfheal","summon","rally","protect","bless","empower","stance","bash","mark","crush","area","sweep","shot","strike","cantrip"}
-- What someone still does with an enemy at their throat, besides a cone that catches several.
local steel = {heal=true,selfheal=true,rally=true,stance=true,sweep=true,strike=true,crush=true,bash=true,shelter=true,escape=true}
--- The best automatic use right now: ability and aim, or nil. A ready cooldown alone is never a reason.
--- view: fixed (they hold their place), casts(id) whether an enemy is casting, near(id) whether a standing enemy is at someone,
--- pressed (a fighter strikes at them: they strike back, and heal only in an emergency), foes (visible enemies in the fight), foe (current target), distance, danger, ranged (a bow is in hand),
--- pending(id) health already on its way from others, casting(ability,id) whether an ally is casting the same.
function A.plan(world,by,view)
  local p = world.people[by]
  local byRole = {}
  for id in pairs(p.auto) do
    local role = D.abilities[id].role
    byRole[role] = byRole[role] or {}
    table.insert(byRole[role],id)
  end
  if not next(byRole) then return end
  local stats = P.stats(world,by)
  local function friends()
    local ids = {}
    for id,o in pairs(world.people) do if o.location == p.location and o.state ~= "dead" and allied(world,p,o) then ids[#ids+1] = id end end
    table.sort(ids)
    return ids
  end
  local function near(ability,id)
    local s = A.survey(world,by,ability,{id=id})
    return s.ok and not s.far and s
  end
  for _,role in ipairs(order) do
    table.sort(byRole[role] or {})
    for _,ability in ipairs(byRole[role] or {}) do
      local def = known(world,by,ability)
      if not A.refusal(world,by,ability,stats) and (not view.pressed or steel[role] or def.target == "cone") then
        local spare = A.spare(world,by,ability,stats)
        if role == "shelter" then   -- somebody is close to falling with an enemy upon them
          local best,worst
          for _,id in ipairs(view.danger and friends() or {}) do
            local o = world.people[id]
            local share = (o.health+view.pending(id))/P.maxHealth(o)
            if o.state == "up" and not o.owner and share < 0.35 and view.near and view.near(id) and not view.casting(ability,id)
                and (not worst or share < worst) and near(ability,id) then best,worst = id,share end
          end
          if best then return ability,{id=best} end
        elseif role == "escape" then   -- out of reach of whoever has got to them, to where nobody else waits
          if view.pressed and view.danger and spare and not view.fixed then
            local best,far
            local function clearance(x,y)
              local least = 1e9
              for _,id in ipairs(view.foes) do local o = world.people[id] if o.state == "up" then least = min(least,apart(x,y,o.x,o.y)) end end
              return least
            end
            local here = clearance(p.x,p.y)
            for _,part in ipairs({0.95,0.6}) do
              for i=0,15 do
                local x,y = p.x+math.cos(i*math.pi/8)*def.range*part,p.y+math.sin(i*math.pi/8)*def.range*part
                local gap = clearance(x,y)
                if gap > max(110,here+70) and (not far or gap > far) and A.survey(world,by,ability,{x=x,y=y}).ok and not (view.trapped and view.trapped(x,y)) then best,far = {x=x,y=y},gap end
              end
            end
            if best then return ability,best end
          end
        elseif role == "heal" then
          -- The one in most need, counting what other healers are already bringing. After a fight everyone is topped
          -- up, as long as half the mana stays for the next one. Up to half health they wait for what comes back by itself.
          local ample = not view.danger and p.mana-A.cost(world,by,ability,stats) >= P.maxMana(p)*0.5
          local best,worst
          for _,id in ipairs(friends()) do
            local o = world.people[id]
            if o.state == "up" then
              local expected = o.health+view.pending(id)
              local share = expected/P.maxHealth(o)
              local urgent = share < 0.3
              local mends = not view.danger and P.mends(world,id)   -- there is time, and half of it is free
              if not (mends and o.health < P.maxHealth(o)*0.5) and (urgent or not view.pressed and (view.danger and share < 0.65 and spare or ample)) and P.maxHealth(o)-expected >= A.healing(world,by,ability)*0.6
                  and (not worst or share < worst) and near(ability,id) then best,worst = id,share end
            end
          end
          if best then return ability,{id=best} end
        elseif role == "stop" then
          for _,id in ipairs(friends()) do
            local o = world.people[id]
            if P.needsCare(o) and (o.state == "down" or P.bleeding(o) > 1 and (spare or o.health < P.maxHealth(o)*0.3)) and not view.casting(ability,id) and near(ability,id) then return ability,{id=id} end
          end
        elseif role == "cure" then   -- the worst first. In a fight only what is getting serious.
          local best,worst
          for _,id in ipairs(friends()) do
            local o = world.people[id]
            local n = o.poison and o.poison.dose or 0
            if n > (view.danger and 1 or 0) and (spare or o.health < P.maxHealth(o)*0.3)
                and (not worst or n > worst) and not view.casting(ability,id) and near(ability,id) then best,worst = id,n end
          end
          if best then return ability,{id=best} end
        elseif role == "selfheal" then
          if p.health+view.pending(by) < P.maxHealth(p)*0.5 then return ability,{id=by} end
        elseif not view.danger then   -- everything below is for a fight
        elseif role == "summon" and spare then
          local gx,gy = p.x,p.y
          if view.foe then
            local o = world.people[view.foe]
            local d = max(1,apart(p.x,p.y,o.x,o.y))
            gx,gy = p.x+(o.x-p.x)/d*40,p.y+(o.y-p.y)/d*40
          end
          local s = A.survey(world,by,ability,{x=gx,y=gy})
          if s.ok and not s.far then return ability,{x=gx,y=gy} end
        elseif (role == "protect" or role == "empower") and spare then
          -- Those closest to the enemy profit most. The caster comes last.
          local best,least
          for _,id in ipairs(friends()) do
            local o = world.people[id]
            if o.state == "up" and view.foe and not view.casting(ability,id) and near(ability,id) then
              local f = world.people[view.foe]
              local d = apart(o.x,o.y,f.x,f.y)+(id == by and 200 or 0)
              if not least or d < least then best,least = id,d end
            end
          end
          if best then return ability,{id=best} end
        elseif role == "bless" and spare then
          if not view.casting(ability) then
            local fresh = 0
            for _,id in ipairs(A.survey(world,by,ability,{}).hits) do if not affected(world,world.people[id],by,ability) then fresh = fresh+1 end end
            if fresh >= 1 then return ability,{} end
          end
        elseif role == "rally" then   -- worth it with someone to hear it
          local s = A.survey(world,by,ability,{})
          if s.ok and #s.hits > 1 and view.foe then return ability,{} end
        elseif role == "stance" then
          if view.foe and view.distance < 90 then return ability,{id=by} end
        elseif not view.foe then
        elseif role == "bash" then   -- most of all against a spell
          local o = world.people[view.foe]
          if o.state == "up" and near(ability,view.foe) and (view.casts and view.casts(view.foe) or p.stamina >= P.maxStamina(p)*0.6) then return ability,{id=view.foe} end
        elseif role == "mark" then
          local o = world.people[view.foe]
          if o.state == "up" and o.health > P.maxHealth(o)*0.5 and not view.casting(ability,view.foe) and near(ability,view.foe) then return ability,{id=view.foe} end
        elseif role == "crush" then
          local o = world.people[view.foe]
          local s = A.survey(world,by,ability,{x=o.x,y=o.y})
          if s.ok and not s.far and #s.risk == 0 and #s.hits > 0 and o.state == "up" then return ability,{x=o.x,y=o.y} end
        elseif (role == "area" or role == "sweep") and spare then
          for _,id in ipairs(view.foes) do
            local o = world.people[id]
            local s = A.survey(world,by,ability,{x=o.x,y=o.y})
            local standing = 0
            for _,hit in ipairs(s.hits) do if world.people[hit].state == "up" then standing = standing+1 end end
            if s.ok and not s.far and #s.risk == 0 and standing >= 2 then return ability,{x=o.x,y=o.y} end
          end
        elseif role == "shot" then
          if view.ranged and view.distance > 90 and world.people[view.foe].state == "up" and near(ability,view.foe) then return ability,{id=view.foe} end
        elseif role == "strike" then
          if p.stamina >= P.maxStamina(p)*0.5 and world.people[view.foe].state == "up" and near(ability,view.foe) then return ability,{id=view.foe} end
        elseif role == "cantrip" and spare then   -- what is left is for emergencies
          if view.distance > 45 and world.people[view.foe].state == "up" and near(ability,view.foe) then return ability,{id=view.foe} end
        end
      end
    end
  end
end
return A
