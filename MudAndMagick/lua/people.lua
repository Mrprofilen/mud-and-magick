-- Characters: rolled attributes, derived values, wounds, falling, dying and treatment.
-- Records change here and nowhere else. Every change returns or appends events in the order it happened.
-- Pure Lua: no host objects or drawing.
local D = require("includes/mud_and_magick/content")
local Rules = require("includes/mud_and_magick/rules")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local K = require("includes/mud_and_magick/nature")
local P = {}
local max,min,floor = math.max,math.min,math.floor

P.regions = {"head","torso","left arm","right arm","left leg","right leg"}
P.part = {head="head",torso="torso",["left arm"]="arms",["right arm"]="arms",["left leg"]="legs",["right leg"]="legs"}
local bleedRate = 0.35   -- health per second for each point of severity
local venomRate = 0.08   -- the same for each dose of poison
P.venom = {last=75,turn=30,worse=35,most=3}   -- seconds a dose lasts, between turns for the worse, and the chance of one
local function deep(p)
  local place = tostring(p.location)
  return tonumber(place:match("blackroot_(%d+)$") or place:match("deep_(%d+)$")) or 9
end
--- How many doses the place brings: one on the first two floors of either dungeon, where people are new to it.
function P.venomMost(p) return deep(p) <= 2 and 1 or P.venom.most end
--- Whether weapons are poisoned there. On the first floor only traps are.
function P.venomous(p) return deep(p) > 1 end
P.venomWords = {"poisoned","badly poisoned","severely poisoned"}
P.near = 240             -- from how far away the others hand over what a treatment needs

--- The world's own dice, 1..n. The state is saved, so a reload continues the same sequence.
function P.dice(world,n)
  world.dice = world.dice*48271%2147483647
  return math.floor(world.dice/2147483647*n)+1
end
function P.chance(world,percent) return P.dice(world,1000) <= percent*10 end
--- The same, with what was rolled out of a hundred, for the log.
function P.test(world,percent)
  local n = P.dice(world,1000)
  return n <= percent*10,n/10
end

--- Attributes of a new character. random(n) gives 1..n. rules: those of the world, for people it creates.
function P.roll(random,rules)
  local t = {}
  for _,name in ipairs(D.attributes) do t[name] = Rules.attribute(random(6)+random(6)+random(6),rules) end
  return t
end

P.kit = I.kit   -- equipment in use. See gear.lua

--- Take one from a stack. An empty stack disappears.
function P.spend(world,id,def)
  if I.endless(world,id,def) then return true end
  local item = P.kit(world,id).stacks[def]
  if not item then return false end
  local t = world.items[item]
  t.count = t.count-1
  if t.count == 0 then world.items[item] = nil end
  return true
end

--- Who has one of these for a treatment: the person at work first, then anyone of the company close by.
function P.source(world,by,def)
  if (P.kit(world,by).count[def] or 0) > 0 then return by end
  local p = world.people[by]
  if p.side ~= "party" then return end
  local best,least
  for id,o in pairs(world.people) do
    local far = (o.x-p.x)^2+(o.y-p.y)^2
    if o.side == "party" and not o.owner and o.state ~= "dead" and o.location == p.location and far <= P.near^2 and (P.kit(world,id).count[def] or 0) > 0
        and (not best or far < least or far == least and id < best) then best,least = id,far end
  end
  return best
end

function P.maxHealth(p)
  return max(6,20+3*p.attributes.CON+Q.growth(p,"health")+K.sum(p,"health")+(p.species and D.species[p.species].health or 0)
    +(p.role and D.roles[p.role] and D.roles[p.role].health or 0))
end
function P.maxStamina(p) return 30+3*p.attributes.CON+Q.growth(p,"stamina") end
--- Only trained casters can use mana. Aptitude, ancestry and the better mind attribute widen what training gives. It has
--- to last for a day: only sleep and potions bring it back.
function P.maxMana(p)
  local trained = Q.growth(p,"mana")
  if trained == 0 then return 0 end
  return floor((24+2*trained+4*p.aptitude+3*max(0,max(p.attributes.INT,p.attributes.WIS)-8))*K.times(p,"pool")+1e-6)
end
local function casterLevels(p)
  local n = 0
  for _,c in ipairs(p.path) do if D.classes[c].mana > 0 then n = n+1 end end
  return n
end
-- Fatigue grows by a minute for each minute awake and falls twice as fast asleep. A meal is due once a day.
P.weary = {960,1440}      -- minutes awake: tired, exhausted
P.wearyMost = 2160
P.wearyWords = {"tired","exhausted"}
P.hungerWords = {"hungry","starving"}
--- Hours until somebody gets tired, or exhausted if they are tired already. Nil when it cannot get worse.
function P.untilTired(p)
  local next = P.weary[P.fatigue(p)+1]
  return next and max(1,floor((next-(p.tired or 0))/K.times(p,"weary")/60+0.5))
end
--- How tired someone is and how long until it gets worse, in words. Races and traits tire at their own pace.
function P.sleepiness(p)
  local weary,hours = P.fatigue(p),P.untilTired(p)
  local soon = hours and string.format("%s in about %d %s",P.wearyWords[weary+1],hours,hours == 1 and "hour" or "hours")
  return weary == 0 and soon or P.wearyWords[weary] .. (soon and ", " .. soon or "")
end
function P.fatigue(p)
  local n = p.tired or 0
  return n >= P.weary[2] and 2 or n >= P.weary[1] and 1 or 0
end
-- What tiredness does to spells: time and mana as factors, and concentration that is missing.
P.drowsy = {{1.15,1},{1.35,3}}
--- Concentration someone can hold in total. Sustained effects and summoned creatures share it.
function P.maxFocus(p)
  local weary = P.drowsy[P.fatigue(p)]
  return max(1,4+min(6,casterLevels(p))+max(0,floor((p.attributes.WIS-10)/4))-(weary and weary[2] or 0))
end
--- 0 fed, 1 a missed meal, 2 a day without food.
function P.hunger(world,p)
  local late = p.meal and world.clock and world.clock-p.meal or 0
  return late >= 1440 and 2 or late > 0 and 1 or 0
end

--- What a leader who is on their feet and close to their people gives to everyone else in the company.
function P.led(world,id)
  local p,lead = world.people[id],world.leader and world.people[world.leader]
  if p.side ~= "party" or not lead or lead == p or lead.state ~= "up" or lead.location ~= p.location then return 0 end
  return max(-3,min(6,(lead.attributes.CHA+K.sum(lead,"lead")-10)*0.6))
end

-- How much of the trouble that armour makes is left with practice. Ten is ordinary, untrained people have half more.
local function awkward(p,weighs)
  local skill = Q.skill(p,weighs)
  return (skill < 10 and 1.5-skill*0.05 or 1-(skill-10)*0.005)*K.times(p,"harness")
end

--- Everything derived from attributes, equipment, wounds and needs. Never stored.
function P.stats(world,id)
  local p = world.people[id]
  local a,kit = p.attributes,P.kit(world,id)
  local s = {kit=kit,maxHealth=P.maxHealth(p),maxStamina=P.maxStamina(p),
    accuracy=(a.DEX-10)*2.5,aim=(a.PER-10)*1.5,evasion=(a.DEX-10)*2.5,
    strong=1+(a.STR-10)*0.04,deft=1+((a.DEX+a.STR)/2-10)*0.04,
    crit=(a.LCK-10)*0.8,parry=(a.DEX-10)*1.5,
    pace=1+(a.DEX-10)*0.012,regen=4+(a.CON-10)*0.2,
    maxMana=P.maxMana(p),thrift=1,
    melee=0,shooting=0,resist={},quick=1,handling=1,bonus=0,burn=0,exposed=1,ward=0,hinder=1,spell=0,
    force=1+Q.mastery(p,"melee"),draw=1+Q.mastery(p,"ranged")}
  s.aim,s.evasion,s.bonus = s.aim+K.sum(p,"aim"),s.evasion+K.sum(p,"evasion"),s.bonus+K.sum(p,"bonus")
  s.pace,s.regen = s.pace*K.times(p,"pace"),s.regen*K.times(p,"regen")
  s.accuracy = s.accuracy+P.led(world,id)
  for _,piece in ipairs(kit.armour) do
    local pace,dodge,weighs = piece.def.pace,piece.def.dodge,piece.def.weighs
    if weighs then
      local left = awkward(p,weighs)
      pace,dodge = 1-(1-pace)*left,dodge*left
      if weighs == "light" then dodge = dodge+max(-3,(Q.skill(p,weighs)-10)*(Q.skill(p,weighs) < 10 and 0.3 or 0.04)) end
      s.hinder = s.hinder+(D.hinder[weighs] or 0)*left
    end
    s.pace,s.evasion = s.pace*pace,s.evasion+dodge
    for name,more in pairs(piece.def.gain or {}) do s[name] = s[name]+more end
  end
  local held = kit.sets[kit.set].mainDef
  for name,more in pairs(held and held.gain or {}) do s[name] = s[name]+more end
  s.band = I.band(p,kit.load)
  s.pace,s.regen = s.pace*s.band[3],s.regen*s.band[4]
  for id in pairs(p.known) do
    local t = Q.ability(p,id).passive
    if t then
      s.melee,s.shooting,s.evasion = s.melee+(t.melee or 0),s.shooting+(t.aim or 0),s.evasion+(t.evasion or 0)
      s.pace,s.handling = s.pace*(t.pace or 1),s.handling*(t.handling or 1)
    end
  end
  local block = 0
  for _,e in ipairs(p.effects) do
    local t = Q.effect(e)
    s.calm = s.calm or t.calm
    s.accuracy,s.bonus,s.ward = s.accuracy+(t.accuracy or 0),s.bonus+(t.bonus or 0),s.ward+(t.ward or 0)
    s.burn = s.burn+(t.burn or 0)
    s.pace,s.quick,s.exposed = s.pace*(t.pace or 1),s.quick*(t.quick or 1),s.exposed*(t.exposed or 1)
    block = block+(t.block or 0)
  end
  local species = p.species and D.species[p.species]
  if species then s.pace,s.evasion,s.ward = s.pace*species.pace,s.evasion+species.evasion,s.ward+species.hide
    s.resist = species.resist or s.resist
  end
  if p.kind then s.ward = s.ward+(D.summons[p.kind].ward or 0) end
  if kit.shield and kit.block > 0 then kit.block = kit.block+block+(Q.skill(p,"shield")-10)*0.1 end
  for _,w in ipairs(p.wounds) do
    local part = P.part[w.region]
    if w.kind == "concussion" then s.accuracy,s.evasion = s.accuracy-15,s.evasion-10
    elseif w.kind == "fracture" then
      local bad = w.splint and 0.5 or 1   -- a splint takes half of the trouble away
      if part == "legs" then s.pace,s.evasion = s.pace*(1-0.4*bad),s.evasion-8*bad
      elseif part == "arms" then s.accuracy,s.strong,s.deft = s.accuracy-10*bad,s.strong*(1-0.25*bad),s.deft*(1-0.25*bad)
      else s.regen = s.regen*(1-0.5*bad) end
    end
  end
  if p.poison then
    local n = p.poison.dose
    s.accuracy,s.regen,s.pace = s.accuracy-4*n,s.regen*(1-0.15*n),s.pace*(1-0.05*n)
  end
  if p.carries then s.pace,s.evasion,s.regen = s.pace*0.6,s.evasion-15,s.regen*0.7 end
  local weary,hungry = P.fatigue(p),P.hunger(world,p)
  if weary > 0 then
    s.accuracy,s.regen = s.accuracy-(weary == 2 and 10 or 4),s.regen*(weary == 2 and 0.6 or 0.85)
    if weary == 2 then s.pace = s.pace*0.9 end
    s.hinder,s.dear = s.hinder*P.drowsy[weary][1],P.drowsy[weary][1]
  end
  if hungry > 0 then s.regen = s.regen*(hungry == 2 and 0.6 or 0.85) end
  if hungry == 2 then s.strong,s.deft = s.strong*0.85,s.deft*0.85 end
  return s
end

--- Armour over one region: flat protection and resistance to a damage type.
function P.protection(stats,region,kind)
  local flat,resist = stats.ward,stats.resist[kind] or 0   -- magic protects everywhere, and so does what one is made of
  for _,piece in ipairs(stats.kit.armour) do
    local def = piece.def
    if def.cover and def.cover[P.part[region]] then
      flat,resist = flat+def.flat*piece.quality,1-(1-resist)*(1-min(0.85,(def.resist[kind] or 0)*piece.quality))
    end
  end
  return flat,resist
end

function P.wound(world,id,kind,region,severity,by,events)
  local p = world.people[id]
  if kind == "bleeding" and p.species and D.species[p.species].bloodless then return end
  local found
  for _,w in ipairs(p.wounds) do if w.kind == kind and w.region == region then found = w end end
  if not found then
    found = {kind=kind,region=region,severity=0}
    p.wounds[#p.wounds+1] = found
  end
  found.severity,found.by = max(found.severity,severity),by
  found.splint,found.mend = nil,nil   -- a new injury to the same place starts over
  if kind == "bleeding" then found.left = 25*found.severity end
  events[#events+1] = {type="wound",id=id,by=by,kind=kind,region=region,severity=found.severity}
end

function P.bleeding(p)
  local total = 0
  for _,w in ipairs(p.wounds) do if w.kind == "bleeding" then total = total+w.severity end end
  return total
end

--- Poison gets into someone. chance: for an ordinary person. A strong body and the blood of dwarves help. Another dose
--- makes it worse and lasts from the beginning.
function P.envenom(world,id,chance,by,events)
  local p = world.people[id]
  if p.state == "dead" or p.owner or p.species and D.species[p.species].bloodless then return false end
  local frail = K.times(p,"venom")
  if not P.chance(world,max(2,chance*frail*(1-(p.attributes.CON-10)*0.04))) then return false end
  local v = P.venom
  p.poison = {dose=max(p.poison and p.poison.dose or 0,min(P.venomMost(p),(p.poison and p.poison.dose or 0)+1)),left=v.last*frail,turn=v.turn,by=by}
  events[#events+1] = {type="poisoned",id=id,by=by,dose=p.poison.dose}
  return true
end
--- Poison does its work for some seconds. Untreated it can get worse before it wears off. Returns the health it costs.
function P.sicken(world,id,dt,events)
  local p,loss = world.people[id],0
  local v = p.poison
  while v and dt > 0 do
    local part = min(dt,v.left,v.turn)
    loss,dt,v.left,v.turn = loss+v.dose*venomRate*part,dt-part,v.left-part,v.turn-part
    if v.left <= 1e-6 then
      p.poison = nil
      events[#events+1] = {type="cured",id=id}
      return loss
    end
    if v.turn <= 1e-6 then
      v.turn = P.venom.turn
      if v.dose < P.venomMost(p) and P.chance(world,P.venom.worse*K.times(p,"venom")*(1-(p.attributes.CON-10)*0.04)) then
        v.dose = v.dose+1
        events[#events+1] = {type="poisoned",id=id,dose=v.dose,worse=true}
      end
    end
  end
  return loss
end
--- All poison is gone. by: who helped, from: with which ability.
function P.cleanse(world,id,by,from,events)
  local p = world.people[id]
  if not p.poison then return false end
  p.poison = nil
  events[#events+1] = {type="cured",id=id,by=by,from=from}
  return true
end

-- ------------------------------------------------------------ carrying somebody
--- Who carries this casualty.
function P.bearer(world,id) for by,p in pairs(world.people) do if p.carries == id then return by end end end
--- Why someone cannot take a casualty on their back, or nil. Reach is the caller's business.
function P.burden(world,by,id)
  local p,o = world.people[by],world.people[id]
  if not o or o.side ~= "party" or o.owner or o.location ~= p.location or o.state ~= "down" then return "Nobody here needs to be carried" end
  if not o.stable then return o.name .. " needs treatment first" end
  if p.side ~= "party" or p.owner or p.state ~= "up" then return p.name .. " cannot carry anyone right now" end
  if p.carries then return p.name .. " is already carrying " .. (p.carries == id and "them" or world.people[p.carries].name) end
  local other = P.bearer(world,id)
  if other then return world.people[other].name .. " is already carrying " .. o.name end
end
function P.lift(world,by,id)
  local why = P.burden(world,by,id)
  if why then error(why,0) end
  local p,o = world.people[by],world.people[id]
  p.carries,o.x,o.y,o.targetx,o.targety = id,p.x,p.y,p.x,p.y
end
--- Put them down. They lie where the bearer stands. Returns who it was.
function P.lower(world,by)
  local p = world.people[by]
  local id = p.carries
  p.carries = nil
  return id
end

--- Everything someone was sustaining ends: effects on anyone and the creatures they called.
function P.release(world,id,events)
  local ids = {}
  for other in pairs(world.people) do ids[#ids+1] = other end
  table.sort(ids)
  for _,other in ipairs(ids) do
    local p = world.people[other]
    for i=#p.effects,1,-1 do
      local e = p.effects[i]
      if e.by == id and not e.left then
        table.remove(p.effects,i)
        events[#events+1] = {type="ended",id=other,by=id,effect=e.id}
      end
    end
    if p.owner == id and p.state == "up" then P.vanish(world,other,events) end
  end
end

--- A called creature leaves no body. Its record is swept away once everyone has seen the events.
function P.vanish(world,id,events,by)
  local p = world.people[id]
  p.state,p.health,p.stamina,p.effects = "dead",0,0,{}
  events[#events+1] = {type="vanish",id=id,by=by,name=p.name}
end

local function die(world,id,cause,by,events)
  local p = world.people[id]
  P.release(world,id,events)
  if p.job then require("includes/mud_and_magick/camp").quit(world,id) end
  p.effects,p.poison,p.carries = {},nil,nil
  p.state,p.health,p.stamina = "dead",0,0
  p.dying,p.stable,p.waking = nil,nil,nil
  p.targetx,p.targety = p.x,p.y
  p.death = {cause=cause,by=by,clock=world.clock,location=p.location,company=p.side == "party" and world.company or nil}
  events[#events+1] = {type="death",id=id,by=by,cause=cause}
  if p.side == "foe" then require("includes/mud_and_magick/craft").remains(world,id) end
  if p.lair and require("includes/mud_and_magick/deep").opened(world,p.lair) then events[#events+1] = {type="shaft",id=id,floor=p.lair} end
end
P.die = die

-- Nobody goes on carrying someone who wakes, dies or starts to bleed again.
local function loose(world,id)
  local on = P.bearer(world,id)
  if on then P.lower(world,on) end
end
P.loose = loose
--- Whoever settles at a camp puts down whom they carried, and the people there see to poison and those who cannot stand.
function P.settle(world,id)
  local p = world.people[id]
  P.lower(world,id) loose(world,id)
  p.poison,p.dying,p.stable,p.waking = nil,nil,nil,nil
  if p.state == "down" then p.state,p.health,p.stamina = "up",1,0 end
end

--- Lose health. Falling, dying from a fall and outright death all happen here.
function P.harm(world,id,amount,cause,by,events)
  local p = world.people[id]
  if p.state == "dead" then return end
  if p.state == "down" then
    p.dying,p.stable,p.waking = (p.dying or 5)-amount,nil,nil
    loose(world,id)
    if p.dying <= 0 then die(world,id,cause,by,events) end
    return
  end
  p.health = p.health-amount
  if p.health > 0 then return end
  if p.owner then return P.vanish(world,id,events,by) end
  local beyond = -p.health
  if beyond >= P.maxHealth(p)*0.5 then return die(world,id,cause,by,events) end
  P.release(world,id,events)
  if p.job then require("includes/mud_and_magick/camp").quit(world,id) end
  p.state,p.health,p.stamina,p.carries = "down",0,0,nil
  p.targetx,p.targety = p.x,p.y
  p.dying = max(8,30+(p.attributes.CON-10)*2-beyond)
  if p.past then p.past.falls = p.past.falls+1 end
  events[#events+1] = {type="down",id=id,by=by,cause=cause}
end

--- Whether health comes back by itself as long as nobody fights, up to half. The company only: enemies recover while they
--- are left alone, see W.recover.
function P.mends(world,id)
  local p = world.people[id]
  return p.state == "up" and p.side == "party" and not p.owner and not p.poison and P.bleeding(p) == 0 and P.hunger(world,p) < 2
end
--- Count only the part after the last condition expires, before advancing its timer.
function P.mendingTime(p,dt)
  if p.state ~= "up" then return 0 end
  local blocked = p.poison and p.poison.left or 0
  for _,w in ipairs(p.wounds) do if w.kind == "bleeding" then blocked = max(blocked,w.left) end end
  return max(0,dt-blocked)
end
--- What health comes back by itself in this time. Sleep can take it beyond half.
function P.mend(world,id,dt,asleep)
  local p,full = world.people[id],P.maxHealth(world.people[id])
  local own = P.mends(world,id) and min(full/2,p.health+full*dt/P.halfway/2*(P.hunger(world,p) == 1 and 0.5 or 1)) or 0
  p.health = max(p.health,own,min(full,p.health+(asleep or 0)))
end
--- Mana comes back only in actual sleep. minutes: how long they slept.
function P.dream(p,minutes)
  if p.state == "up" then p.mana = min(P.maxMana(p),p.mana+P.maxMana(p)*minutes/P.night) end
end
P.halfway = 120   -- seconds from nothing to half
P.night = 480     -- minutes of sleep that fill an empty mind

--- Cooldowns and timed effects.
function P.pass(world,id,dt)
  local p = world.people[id]
  for a,left in pairs(p.cooling) do p.cooling[a] = left > dt and left-dt or nil end
  for i=#p.effects,1,-1 do
    local e = p.effects[i]
    if e.left then
      e.left = e.left-dt
      if e.left <= 0 then table.remove(p.effects,i) end
    end
  end
end

--- Let time pass for one person. rest scales stamina recovery. calm: no fight, so health comes back by itself up to half.
function P.tick(world,id,dt,rest,events,stats,calm)
  local p = world.people[id]
  if p.state == "dead" then return end
  P.pass(world,id,dt)
  local mending = calm and p.side == "party" and P.mendingTime(p,dt)
  local loss,by = 0,nil
  for i=#p.wounds,1,-1 do
    local w = p.wounds[i]
    if w.kind == "bleeding" then
      loss,by = loss+w.severity*bleedRate*dt,w.by
      w.left = w.left-dt
      if w.left <= 0 then table.remove(p.wounds,i) end
    end
  end
  local poisoner = p.poison and p.poison.by
  -- Poison and blood loss do not add up. The worse of the two counts.
  local venom = max(0,(p.poison and P.sicken(world,id,dt,events) or 0)-loss)
  if p.state == "up" then
    if loss > 0 then P.harm(world,id,loss,"blood loss",by,events) end
    if venom > 0 and p.state == "up" then P.harm(world,id,venom,"poison",poisoner,events) end
    if p.state == "up" then
      stats = stats or P.stats(world,id)
      p.stamina = min(stats.maxStamina,p.stamina+stats.regen*rest*dt)
      if mending and mending > 0 then P.mend(world,id,mending) end
    end
  elseif p.stable then
    p.waking = p.waking-dt
    if p.waking <= 0 then
      p.state,p.health,p.stamina = "up",max(1,P.maxHealth(p)*0.2),10
      p.dying,p.stable,p.waking = nil,nil,nil
      loose(world,id)
      events[#events+1] = {type="rise",id=id}
    end
  else
    p.dying = p.dying-dt-loss-venom
    if p.dying <= 0 then die(world,id,"untreated wounds",by,events) end
  end
end

function P.needsCare(p) return p.state == "down" and not p.stable or p.state ~= "dead" and P.bleeding(p) > 0 end

--- What someone could do for a person now: "bandage" for bleeding and the fallen, "antidote", "splint", or nil. The second
--- result: who has what it takes. The third, without anything to do: what is missing.
function P.aid(world,by,id)
  local p = world.people[id]
  if not p or p.state == "dead" or p.owner then return end
  if P.needsCare(p) then return "bandage",by end
  local missing
  if p.poison then
    local from = P.source(world,by,"mm:antidote")
    if from then return "antidote",from end
    missing = "an antidote"
  end
  for _,w in ipairs(p.wounds) do
    if w.kind == "fracture" and not w.splint then
      local from = P.source(world,by,"mm:splint")
      if from then return "splint",from end
      return nil,nil,missing or "a splint"
    end
  end
  return nil,nil,missing
end

--- Seconds to treat someone. On one's own body it is awkward and takes longer.
function P.careTime(world,by,id)
  local kind = P.aid(world,by,id)
  if kind == "antidote" then return 1.5 end
  local quick = kind == "splint" and 8 or P.kit(world,by).count["mm:bandage"] and 3 or 6
  local p = world.people[by]
  return max(1.5,quick*(1-(p.attributes.WIS-10)*0.04)*(1-(Q.skill(p,"medicine")-5)*0.004))*(by == id and 1.75 or 1)
end

--- Stop bleeding and stabilize, or else give an antidote or put on a splint, one of them each time. Lost health remains,
--- and a bone still needs time.
function P.tend(world,by,id,events)
  local p = world.people[id]
  local kind,from = P.aid(world,by,id)
  if not kind then return end
  if kind ~= "bandage" then
    if not P.spend(world,from,"mm:" .. kind) then return end
    if kind == "antidote" then P.cleanse(world,id,by,nil,events)
    else
      for _,w in ipairs(p.wounds) do
        if w.kind == "fracture" and not w.splint then
          w.splint = true
          events[#events+1] = {type="splinted",id=id,by=by,region=w.region}
          break
        end
      end
    end
    Q.practice(world,by,"medicine",kind == "splint" and 2 or 1)
    if by ~= id then Q.credit(world,by,6) world.people[by].past.treated = world.people[by].past.treated+1 end
    return
  end
  local bandaged = P.spend(world,by,"mm:bandage")
  for i=#p.wounds,1,-1 do
    local w = p.wounds[i]
    if w.kind == "bleeding" then
      w.severity = bandaged and 0 or w.severity-1   -- bare hands only slow a serious wound
      if w.severity == 0 then table.remove(p.wounds,i) end
    end
  end
  if p.state == "down" and P.bleeding(p) == 0 then
    p.stable,p.waking,p.dying = true,max(8,20-(p.attributes.CON-10)),nil
  end
  Q.practice(world,by,"medicine",2)
  Q.credit(world,by,10)
  local past = world.people[by].past
  if past and by ~= id then past.treated = past.treated+1 end
  events[#events+1] = {type="tended",id=id,by=by,stable=p.stable or false,bandage=bandaged}
end

-- ------------------------------------------------------------ potions
--- Why drinking this would be a waste now, or nil.
function P.sober(world,id,def)
  local p,drink = world.people[id],D.items[def].drink
  if not drink then return D.items[def].title .. " cannot be drunk" end
  if p.state ~= "up" then return p.name .. " cannot drink now" end
  if (P.kit(world,id).count[def] or 0) == 0 then return p.name .. " has no " .. D.items[def].title:lower() end
  if drink.health and p.health >= P.maxHealth(p)-0.5 then return p.name .. " is not hurt" end
  if drink.mana and P.maxMana(p) == 0 then return p.name .. " does not use mana" end
  if drink.mana and p.mana >= P.maxMana(p)-0.5 then return p.name .. " already has full mana" end
  if drink.cure and not p.poison then return p.name .. " is not poisoned" end
end
--- Drink one. It is spent and works in the same moment. Returns whether it was drunk, or false and why not.
function P.drink(world,id,def,events)
  local why = P.sober(world,id,def)
  if why then return false,why end
  if not P.spend(world,id,def) then return false,"It is gone" end
  local p,drink = world.people[id],D.items[def].drink
  local gave = 0
  if drink.health then
    local before = p.health
    p.health = min(P.maxHealth(p),p.health+drink.health[1]+P.dice(world,drink.health[2]-drink.health[1]+1)-1)
    gave = p.health-before
  elseif drink.mana then
    local before = p.mana
    p.mana = min(P.maxMana(p),p.mana+drink.mana[1]+P.dice(world,drink.mana[2]-drink.mana[1]+1)-1)
    gave = p.mana-before
  end
  events[#events+1] = {type="drank",id=id,def=def,amount=gave}
  if drink.cure then P.cleanse(world,id,id,nil,events) end
  return true
end

--- Everything about a person and a weapon that makes a hit likelier, before distance, side and the victim.
function P.handling(p,stats,weapon)
  local n = 62+weapon.accuracy+(weapon.range and stats.aim or stats.aim/3)
  if weapon.spell then return n+max(0,max(p.attributes.INT,p.attributes.WIS)-10)*1.5 end
  n = n+stats.accuracy+(weapon.range and stats.shooting or stats.melee)
  return n+(weapon.family and (Q.skill(p,weapon.family)-10)*0.2 or 0)
end

function P.describe(w,p)
  if p and p.species and D.species[p.species].beast and w.kind == "fracture" and P.part[w.region] ~= "torso" and P.part[w.region] ~= "head" then
    return "broken " .. w.region:gsub("arm","foreleg"):gsub("leg$","leg")
  end
  if w.kind == "bleeding" then return (w.severity > 1 and "heavy bleeding" or "bleeding") end
  if w.kind == "fracture" then return (w.region == "torso" and "broken ribs" or "broken " .. w.region) .. (w.splint and ", splinted" or "") end
  return w.kind
end

-- What one person can do with a weapon set, in the numbers combat uses. Order is display order.
-- better: 1 when more is better, -1 when less is better.
local function summary(world,id,set)
  local s = P.stats(world,id)
  local main,item,off,offItem = I.arms(s.kit,set)
  local rows = {}
  local function row(label,value,better,style) rows[#rows+1] = {label=label,value=value,better=better,style=style or "%.0f"} end
  local function hits(def,which,hand)
    local quality = I.quality(world,which and world.items[which])
    local damage = (def.low+def.high)/2*(def.finesse and s.deft or s.strong)*(def.range and s.draw or s.force)*quality
    return damage+s.bonus+s.burn,P.handling(world.people[id],s,def)-P.clumsy(world.people[id],off,hand)
  end
  row("Health",s.maxHealth,1)
  row("Stamina",s.maxStamina,1)
  row("Mana",s.maxMana,1)
  row("Concentration",P.maxFocus(world.people[id]),1)
  if s.maxMana > 0 then row("Spell strength",100+s.spell*100,1,"%.0f%%") end
  local p = world.people[id]
  for _,school in ipairs({"arcane","divine"}) do
    local n = Q.mastery(p,school)
    if n > 0 then row(school == "arcane" and "Arcane mastery" or "Divine mastery",n*100,1,"%.0f%%") end
  end
  if s.maxMana > 0 then row("Time to cast",s.hinder*100,-1,"%.0f%%") end
  if s.maxMana > 0 then row("Mana per spell",(s.dear or 1)*s.thrift*100,-1,"%.0f%%") end
  local damage,sure = hits(main,item,"main")
  row("Damage",damage,1,"%.1f")
  row("Seconds per attack",main.windup+main.recover,-1,"%.2f")
  row("Chance to hit",math.max(5,math.min(95,sure)),1,"%.0f%%")
  row(main.range and "Range" or "Reach",main.range or main.reach,1)
  row("Penetration",main.pen,1)
  row("Stamina per attack",main.cost,-1)
  if off then
    damage,sure = hits(off,offItem,"off")
    row("Off-hand damage",damage,1,"%.1f")
    row("Off-hand chance to hit",math.max(5,math.min(95,sure)),1,"%.0f%%")
  end
  row("Block",(s.kit.block or 0) > 0 and math.max(0,s.kit.block+s.parry) or 0,1,"%.0f%%")
  row("Parry",main.parry > 0 and math.max(0,main.parry+s.parry) or 0,1,"%.0f%%")
  if P.riposte(p,s,main) > 0 then row("Riposte after a parry",P.riposte(p,s,main),1,"%.0f%%") end
  for _,region in ipairs({"head","torso","left arm","left leg"}) do
    local flat = P.protection(s,region,"slash")
    row("Protection, " .. P.part[region],flat,1,"%.1f")
  end
  for _,kind in ipairs({"slash","pierce","blunt"}) do
    local _,resist = P.protection(s,"torso",kind)
    row((kind:gsub("^%l",string.upper)) .. " resistance, torso",resist*100,1,"%.0f%%")
  end
  row("Evasion",s.evasion,1)
  row("Walking pace",s.pace*100,1,"%.0f%%")
  row("Load, kg",s.kit.load,-1,"%.1f")
  return rows,s
end

--- How likely someone is to strike back at once after parrying with this weapon, in percent. Practice, quickness and a
--- light blade help. s: their statistics, for the chance to parry at all.
function P.riposte(p,s,weapon)
  if (weapon.parry or 0) <= 0 or weapon.parry+s.parry <= 0 then return 0 end
  return max(5,min(75,25+Q.skill(p,weapon.family)*0.5+(p.attributes.DEX-10)*2-(weapon.weight or 1)*3))
end

--- Penalty to hit while fighting with two weapons. Dexterity makes up for it.
function P.clumsy(p,off,hand)
  if not off then return 0 end
  return max(0,(hand == "off" and 16 or 6)*(off.light and 0.6 or 1)*K.times(p,"both")-(p.attributes.DEX-10)*0.8)
end

P.summary = summary

local function deep(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for key,value in pairs(v) do t[key] = deep(value) end
  return t
end
-- Rows before and after a change, matched by label.
local function contrast(before,after)
  local rows,seen = {},{}
  for _,r in ipairs(before) do seen[r.label] = r end
  for _,r in ipairs(after) do
    local old = seen[r.label]
    seen[r.label] = nil
    rows[#rows+1] = {label=r.label,style=r.style,before=old and old.value,after=r.value,
      better=old and (math.abs(r.value-old.value) < 0.005 and 0 or r.value > old.value and r.better or -r.better) or 1}
  end
  for _,r in ipairs(before) do if seen[r.label] then rows[#rows+1] = {label=r.label,style=r.style,before=r.value,better=-r.better} end end
  return rows
end

--- What a level would change. The real rules run on a small copy. Returns rows and the abilities learned,
--- or nil and the reason it cannot be taken.
function P.foresee(world,id,choice)
  local trial = {people={[id]=deep(world.people[id])},items={},rules=world.rules,nextId=world.nextId,clock=world.clock}
  for item,t in pairs(world.items) do if t.holder == id then trial.items[item] = t end end
  local set = world.people[id].set
  local before = summary(trial,id,set)
  local ok,learned = pcall(Q.advance,trial,id,choice)
  if not ok then return nil,learned end
  return contrast(before,(summary(trial,id,set))),learned
end

--- What would change if someone used an item in a slot. The real equipment rules run on a small copy.
--- Returns rows with before and after, the titles it would replace, or nil and the reason it cannot be used.
function P.compare(world,id,item,slot)
  local who = {}
  for key,value in pairs(world.people[id]) do who[key] = value end
  local trial = {people={[id]=who},items={},rules=world.rules,nextId=world.nextId,clock=world.clock}
  for other,t in pairs(world.items) do
    if t.holder == id or other == item then
      local copy = {}
      for key,value in pairs(t) do copy[key] = value end
      trial.items[other] = copy
    end
  end
  local set = tonumber(slot:match("^%a+([12])$") or who.set)
  if not slot:find("^%a+[12]$") or slot:find("^quick") or slot:find("^ring") or slot:find("^trinket") then set = who.set end
  who.set = set
  local before = summary(trial,id,set)
  local candidate = trial.items[item]
  if candidate.holder ~= id then candidate.holder,candidate.slot,candidate.location = id,nil,nil end
  local ok,displaced = pcall(I.equip,trial,id,item,slot)
  if not ok then return nil,displaced end
  local rows = contrast(before,(summary(trial,id,set)))
  for i,other in ipairs(displaced) do displaced[i] = I.def(world.items[other]).title end
  return rows,displaced
end

-- ------------------------------------------------------------ where the numbers come from
--- What race, background, traits, the leader, effects, wounds, hunger and tiredness each do to someone at the moment:
--- rows of kind, title, text and changes {label, delta, style, better}. Each is found by taking that one thing away
--- and asking the real rules again, so it cannot disagree with them.
function P.influences(world,id)
  local p,rows = world.people[id],{}
  local lead = world.leader and world.people[world.leader]
  local items = {}
  for item,t in pairs(world.items) do if t.holder == id then items[item] = t end end
  local function numbers(change)
    local q = {}
    for key,value in pairs(p) do q[key] = value end
    local trial = {people={[id]=q},items=items,rules=world.rules,nextId=world.nextId,clock=world.clock,leader=world.leader}
    if lead and lead ~= p then trial.people[world.leader] = lead end
    if change then change(q,trial) end
    return (summary(trial,id,p.set))
  end
  local with = numbers()
  local function add(kind,title,text,change)
    local changes = {}
    for _,r in ipairs(change and contrast(numbers(change),with) or {}) do
      local delta = (r.after or 0)-(r.before or 0)
      if r.better ~= 0 and math.abs(delta) >= 0.005 then changes[#changes+1] = {label=r.label,delta=delta,style=r.style,better=r.better} end
    end
    rows[#rows+1] = {kind=kind,title=title,text=text or "",changes=changes}
  end
  local function without(list,at)
    local rest = {}
    for i,v in ipairs(list) do if i ~= at then rest[#rest+1] = v end end
    return rest
  end
  local function lower(q,list)
    local a = {}
    for name,n in pairs(q.attributes) do a[name] = max(1,n-(list and list[name] or 0)) end
    q.attributes = a
  end
  if p.race then
    local race = D.races[p.race]
    add("race",race.title,race.text,function(q) q.race = nil end)
    local b,taught = D.backgrounds[p.background],{}
    for skill in pairs(b.skills) do for _,s in ipairs(D.skills) do if s[1] == skill then taught[#taught+1] = s[2]:lower() end end end
    if b.trained then taught[#taught+1] = "starting weapons" end
    table.sort(taught)
    local made = #(p.traits or {}) > 0   -- people from old worlds got a background without its attribute
    add("background",b.title,(#taught > 0 and "Learned: " .. table.concat(taught,", ") .. "." or "") .. (made and " 1 more " .. D.attributeNames[b.attribute] .. "." or ""),
      made and function(q) lower(q,{[b.attribute]=1}) end)
  end
  for i,trait in ipairs(p.traits or {}) do
    local t = D.traits[trait]
    add("trait",t.title,t.text,function(q) q.traits = without(p.traits,i) lower(q,t.attributes) end)
  end
  local led = P.led(world,id)
  if led ~= 0 then
    add("leader","Led by " .. lead.name,string.format("%s has %d Charisma. This gives everyone else %+.1f%% chance to hit and %+.1f%% chance to keep casting when hurt, as long as %s is not down.",
      lead.name,lead.attributes.CHA,led,led*1.5,lead.name),function(_,trial) trial.leader = nil end)
  end
  for i,e in ipairs(p.effects or {}) do
    local by = world.people[e.by]
    local from = D.ability(e.from,e.rank)
    add("effect",D.effects[e.id].title,(from and from.title or "") .. (by and by ~= p and " by " .. by.name or "")
      .. (e.left and string.format(", %.0f seconds left.",e.left) or ". Lasts until the caster ends it or loses concentration."),function(q) q.effects = without(p.effects,i) end)
  end
  for i,w in ipairs(p.wounds) do
    local s = P.describe(w,p)
    add("wound",s:sub(1,1):upper() .. s:sub(2),"",function(q) q.wounds = without(p.wounds,i) end)
  end
  if p.poison then
    local s = P.venomWords[p.poison.dose]
    add("wound",s:sub(1,1):upper() .. s:sub(2),"Lasts until it wears off or someone cures it.",function(q) q.poison = nil end)
  end
  if p.carries then add("need","Carrying someone","",function(q) q.carries = nil end) end
  if P.fatigue(p) > 0 then add("need",P.fatigue(p) == 2 and "Exhausted" or "Tired","",function(q) q.tired = 0 end) end
  if P.hunger(world,p) > 0 then add("need","Hungry","",function(q) q.meal = nil end) end
  for _,a in ipairs(D.abilityOrder) do
    if p.known[a] and D.abilities[a].passive then
      add("skill",Q.ability(p,a).title,D.abilities[a].text,function(q) q.known = {} for key,value in pairs(p.known) do if key ~= a then q.known[key] = value end end end)
    end
  end
  return rows
end
return P
