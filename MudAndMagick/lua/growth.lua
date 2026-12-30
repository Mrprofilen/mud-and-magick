-- Classes, experience, stored offers and proficiencies. path lists one class for each level taken, in order,
-- so class levels and total level are counted and never stored twice. No host objects or drawing.
local D = require("includes/mud_and_magick/content")
local K = require("includes/mud_and_magick/nature")
local Q = {cap=50}
local max,min,floor = math.max,math.min,math.floor

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end

--- A private stream of chance for one decision about one person. The same world gives the same answer.
function Q.random(world,id,purpose)
  local state = (world.seed%1000003*7919+tonumber(id:match("%d+$"))*10007+purpose*101)%2147483646+1
  for _=1,6 do state = state*48271%2147483647 end
  return function(n)
    state = state*48271%2147483647
    return floor(state/2147483647*n)+1
  end
end

-- ------------------------------------------------------------ levels
function Q.levels(p,class)
  local n = 0
  for _,c in ipairs(p.path) do if c == class then n = n+1 end end
  return n
end
function Q.total(p) return #p.path end
--- Experience needed in total for a level: 50, 150, 300, 500 and so on. Provisional.
function Q.needed(level) return 25*level*(level+1) end
function Q.earned(p)
  local level = 0
  while level < Q.cap and p.xp >= Q.needed(level+1) do level = level+1 end
  return level
end

--- "Fighter 2, Mage 1", in the order the classes were first taken.
function Q.title(p)
  local parts,seen = {},{}
  for _,c in ipairs(p.path) do
    if not seen[c] then seen[c] = true parts[#parts+1] = D.classes[c].title .. " " .. Q.levels(p,c) end
  end
  return #parts > 0 and table.concat(parts,", ") or "No class yet"
end

-- ------------------------------------------------------------ ranks and mastery
--- Which rank somebody has an ability at. ranks keeps only what goes beyond the first.
function Q.rankOf(p,ability) return 1+(p.ranks and p.ranks[ability] or 0) end
--- An ability the way this person knows it.
function Q.ability(p,id) return D.ability(id,p and Q.rankOf(p,id)) end
--- What an effect on somebody does, at the rank it was cast with.
function Q.effect(e) return D.effect(e.id,e.rank,e.from) end
--- Share of damage or healing that levels beyond the first few add. what: melee, ranged, arcane or divine.
--- Every level counts by its own class, so a second class adds to the first one.
function Q.mastery(p,what)
  local sum = 0
  for i=D.veteran+1,min(D.peak,#p.path) do sum = sum+(D.classes[p.path[i]].mastery[what] or 0) end
  return sum
end

--- Growth from every level taken, plus what passive abilities add.
function Q.growth(p,what)
  local sum = 0
  for _,c in ipairs(p.path) do sum = sum+(D.classes[c][what] or 0) end
  for id in pairs(p.known) do
    local passive = Q.ability(p,id).passive
    if passive then sum = sum+(passive[what] or 0) end
  end
  return sum
end

-- ------------------------------------------------------------ proficiency
-- Ten is ordinary training with a weapon one has always carried. It changes nothing.
local ranks = {{100,"Grandmaster"},{80,"Master"},{60,"Expert"},{45,"Skilled"},{30,"Competent"},{15,"Apprentice"},{5,"Novice"},{0,"Untrained"}}
function Q.rank(value) for _,r in ipairs(ranks) do if value >= r[1] then return r[2] end end end
function Q.skill(p,family) return p.prof[family] or 0 end

--- Learn from meaningful use. Each step is smaller than the last. A quick mind helps. Callers only report real opposition or need.
function Q.practice(world,id,family,amount)
  local p = world.people[id]
  if not family or p.owner then return end
  local now = Q.skill(p,family)
  p.prof[family] = min(100,now+amount*(1-now/100)^2*max(0.5,1+(p.attributes.INT-10)*0.02)*K.times(p,"train"))
end

--- Remember a contribution until the next share of experience. A summoned creature works for its owner.
function Q.credit(world,id,points)
  local p = world.people[id]
  if p.owner then p = world.people[p.owner] end
  if p and p.side == "party" and points > 0 then p.credit = p.credit+points end
end

-- ------------------------------------------------------------ opportunities and offers
local function pick(random,list,weigh)
  local sum = 0
  for _,v in ipairs(list) do sum = sum+weigh(v) end
  if sum <= 0 then return end
  local roll = (random(10000)-1)/10000*sum
  for i,v in ipairs(list) do
    roll = roll-weigh(v)
    if roll < 0 then return table.remove(list,i) end
  end
  return table.remove(list)
end

--- Everything a new character needs for progression. families: what they are used to handling.
function Q.begin(world,id,families)
  local p = world.people[id]
  local random = Q.random(world,id,1)
  local roll = random(100)
  p.aptitude = roll <= 5 and 0 or roll <= 15 and 1 or roll <= 35 and 2 or roll <= 70 and 3 or roll <= 88 and 4 or roll <= 97 and 5 or 6
  p.aptitude = min(6,p.aptitude+K.sum(p,"gift"))
  p.path,p.known,p.xp,p.credit,p.mana = {},{},0,0,0
  p.effects,p.cooling,p.auto,p.prof = {},{},{},{}
  for family in pairs(families) do p.prof[family] = 10 end
  p.callings = {}
  if p.side ~= "party" then return p end
  p.prof.medicine = 5
  local list = {}
  for i,c in ipairs(D.classOrder) do list[i] = c end
  local leans = p.background and D.backgrounds[p.background].leans or {}
  local function weight(c)
    local def,n = D.classes[c],2+(leans[c] or 0)
    if def.gifted and p.aptitude == 0 then return 0 end
    for name,times in pairs(def.prime) do
      n = n+max(0,name == "APT" and p.aptitude-2 or p.attributes[name]-9)*times
    end
    for family,more in pairs(def.kits) do if families[family] then n = n+more end end
    return n
  end
  for _=1,(random(100) <= 60 or K.is(p,"broad")) and 3 or 2 do p.callings[#p.callings+1] = pick(random,list,weight) end
  table.sort(p.callings,function(a,b) return D.classes[a].title < D.classes[b].title end)
  return p
end

--- The highest rank that a class level allows: II from 8, III from 11, IV from 14.
function Q.rankLimit(level) return level < 8 and 1 or min(D.rankMost,2+floor((level-8)/3)) end
local function open(p,class,level)
  local list,most = {},Q.rankLimit(level)
  for _,id in ipairs(D.abilityOrder) do
    local a = D.abilities[id]
    local granted = false
    for _,g in pairs(D.classes[class].grants) do for _,other in ipairs(g) do if other == id then granted = true end end end
    if a.class == class and (p.known[id] and a.better and Q.rankOf(p,id) < most or not p.known[id] and not granted and a.level <= level) then list[#list+1] = id end
  end
  return list
end

-- Up to three things a class offers at one of its levels: something new, or a better rank of something known.
local function draw(p,class,level,random,families)
  local list,choices = open(p,class,level),{}
  for _=1,3 do
    local choice = pick(random,list,function(a) return families and families[D.abilities[a].likes] and 3 or 1 end)
    if choice then choices[#choices+1] = choice end
  end
  return choices
end
--- Somebody from a world where levels above 7 offered nothing gets one choice for each of them. A level that waits for
--- them already keeps what it offers. Only where it offered nothing, there is something to choose now.
function Q.owe(world,id,families)
  local p = world.people[id]
  for _,c in ipairs(D.classOrder) do
    local n = min(D.peak,Q.levels(p,c))-7
    if n > 0 then p.owed = p.owed or {} p.owed[c] = n end
  end
  for i,c in ipairs(D.classOrder) do
    local choices,next = p.offer and p.offer.classes[c],Q.levels(p,c)+1
    if choices and #choices == 0 and next > 7 and D.classes[c].picks[next] then p.offer.classes[c] = draw(p,c,next,Q.random(world,id,3000+p.offer.level*10+i),families) end
  end
end

--- Roll and store the offer for the next level once it is earned. families as above, for preferences.
--- What is still owed for earlier levels comes first, one choice at a time: owed marks such an offer, which takes no level.
--- Returns true when a new offer appeared.
function Q.prepare(world,id,families)
  local p = world.people[id]
  if p.offer or p.state == "dead" or p.owner then return false end
  for i,c in ipairs(D.classOrder) do
    local n = p.owed and p.owed[c]
    if n then
      local choices = draw(p,c,min(D.peak,Q.levels(p,c)),Q.random(world,id,2000+n*10+i),families)
      if #choices > 0 then p.offer = {level=Q.total(p),owed=true,classes={[c]=choices}} return true end
      p.owed[c] = nil   -- nothing is left to learn there
      if not next(p.owed) then p.owed = nil end
    end
  end
  if Q.earned(p) <= Q.total(p) or #p.callings == 0 then return false end
  local level = Q.total(p)+1
  local offer = {level=level,classes={}}
  local random = Q.random(world,id,1000+level)
  for _,c in ipairs(p.callings) do
    local next = Q.levels(p,c)+1
    local choices = {}
    if D.classes[c].picks[next] then choices = draw(p,c,next,random,families) end
    offer.classes[c] = choices
  end
  p.offer = offer
  return true
end

local function mana(p) return require("includes/mud_and_magick/people").maxMana(p) end   -- people needs this file first
-- Learn an ability, or know it one rank better. What somebody keeps up with it grows along.
local function learn(world,id,ability,level)
  local p = world.people[id]
  if not p.known[ability] then p.known[ability] = level
  else
    p.ranks = p.ranks or {}
    p.ranks[ability] = (p.ranks[ability] or 0)+1
    for _,o in pairs(world.people) do
      for _,e in ipairs(o.effects) do if e.by == id and e.from == ability and not e.left then e.rank = Q.rankOf(p,ability) end end
    end
  end
  local school = D.abilities[ability].school
  if school then p.prof[school] = max(10,Q.skill(p,school)) end
end
--- Take the pending level. choice: class, pick (an offered ability) and attribute, where they are due.
function Q.advance(world,id,choice)
  local p = world.people[id]
  local offer = need(p.offer,"%s has no new level to choose",p.name)
  local choices = need(offer.classes[choice.class],"%s cannot take that class",p.name)
  local def = D.classes[choice.class]
  if #choices > 0 then
    local found = false
    for _,c in ipairs(choices) do if c == choice.pick then found = true end end
    need(found,"Choose one of the abilities on the list")
  else need(not choice.pick,"There is nothing to choose at this level") end
  local due = not offer.owed and offer.level%4 == 0
  if due then
    need(p.attributes[choice.attribute or ""],"Choose an attribute to improve")
    need(p.attributes[choice.attribute] < 20,"%s is already at the maximum of 20",D.attributeNames[choice.attribute])
  else need(not choice.attribute,"You cannot improve an attribute at this level") end
  -- Everything is checked. Change the record.
  local health,stamina = Q.growth(p,"health"),Q.growth(p,"stamina")
  local con,pool = p.attributes.CON,mana(p)
  if offer.owed then
    p.owed[choice.class] = p.owed[choice.class] > 1 and p.owed[choice.class]-1 or nil
    if not next(p.owed) then p.owed = nil end
  else p.path[#p.path+1] = choice.class end
  if p.past and not offer.owed then p.past.levels[#p.past.levels+1] = {level=#p.path,class=choice.class,at=world.clock} end
  if due then p.attributes[choice.attribute] = p.attributes[choice.attribute]+1 end
  local learned = {}
  for _,a in ipairs(not offer.owed and def.grants[Q.levels(p,choice.class)] or {}) do learned[#learned+1] = a end
  if choice.pick then learned[#learned+1] = choice.pick end
  for _,a in ipairs(learned) do learn(world,id,a,offer.level) end
  -- New strength is there at once. Old injuries are not healed by it.
  if p.state == "up" then
    local more = 3*(p.attributes.CON-con)
    p.health = p.health+Q.growth(p,"health")-health+more
    p.stamina = p.stamina+Q.growth(p,"stamina")-stamina+more
  end
  -- The first level that opens magic comes with a full mind. A later one adds what it widens and fills up nothing else.
  p.mana = min(mana(p),p.mana+mana(p)-pool)
  p.offer = nil
  return learned
end

--- Raise a readable error unless a progression record is usable.
function Q.check(world,id)
  local p = world.people[id]
  local function number(v,low,high,what) need(type(v) == "number" and v >= low and v <= high,"Invalid %s of %s",what,id) end
  number(p.aptitude,0,6,"aptitude")
  number(p.xp,0,1e9,"experience")
  number(p.credit,0,1e9,"contribution")
  for _,key in ipairs({"path","known","callings","effects","cooling","auto","prof"}) do need(type(p[key]) == "table","Invalid %s of %s",key,id) end
  need(#p.path <= Q.cap and #p.path <= Q.earned(p),"%s has more levels than experience",id)
  local function class(c) return need(D.classes[c],"Missing class definition %s",tostring(c)) end
  local function ability(a) return need(D.abilities[a],"Missing ability definition %s",tostring(a)) end
  for _,c in ipairs(p.path) do class(c) end
  for _,c in ipairs(p.callings) do class(c) end
  for a,level in pairs(p.known) do ability(a) number(level,0,#p.path,"ability") end
  if p.ranks then
    need(type(p.ranks) == "table","Invalid ranks of %s",id)
    for a,n in pairs(p.ranks) do
      need(ability(a).better and p.known[a] and type(n) == "number" and n%1 == 0 and n >= 1 and n < D.rankMost,"Invalid rank of %s",id)
    end
  end
  if p.owed then
    need(type(p.owed) == "table","Invalid training of %s",id)
    for c,n in pairs(p.owed) do class(c) need(type(n) == "number" and n%1 == 0 and n >= 1 and n <= min(D.peak,Q.levels(p,c)),"Invalid training of %s",id) end
  end
  for a,left in pairs(p.cooling) do ability(a) number(left,0,1e6,"cooldown") end
  for a,on in pairs(p.auto) do ability(a) need(on == true and p.known[a],"Invalid smart casting of %s",id) end
  local families = {}
  for _,s in ipairs(D.skills) do families[s[1]] = true end
  for family,value in pairs(p.prof) do need(families[family],"Unknown proficiency %s",tostring(family)) number(value,0,100,"proficiency") end
  if p.offer then
    need(type(p.offer) == "table" and (p.offer.owed == nil or p.offer.owed == true) and p.offer.level == #p.path+(p.offer.owed and 0 or 1) and type(p.offer.classes) == "table","Invalid offer for %s",id)
    for c,choices in pairs(p.offer.classes) do
      class(c)
      need(not p.offer.owed or p.owed and p.owed[c] and #choices > 0,"Invalid offer for %s",id)
      for _,a in ipairs(choices) do need(ability(a).class == c and (not p.known[a] or D.abilities[a].better and Q.rankOf(p,a) < D.rankMost),"Invalid offer for %s",id) end
    end
  end
  local seen = {}
  for _,e in ipairs(p.effects) do
    need(D.effects[e.id],"Missing effect definition %s",tostring(e.id))
    need(not seen[e.id] and world.people[e.by],"Invalid effect on %s",id)
    seen[e.id] = true
    need(e.rank == nil or type(e.rank) == "number" and e.rank%1 == 0 and e.rank >= 2 and e.rank <= D.rankMost,"Invalid effect on %s",id)
    if e.left then number(e.left,0,1e6,"effect")
    else
      need(ability(e.from).effect == e.id and world.people[e.by].state == "up","Nobody sustains %s on %s",D.effects[e.id].title,id)
    end
  end
  if p.owner then
    local owner = need(world.people[p.owner],"%s has no owner",id)
    need(D.summons[p.kind] and D.naturals[p.natural] and ability(p.from).summon == p.kind,"Missing summon definition %s",tostring(p.kind))
    need(owner.state == "up" and owner.location == p.location and owner.side == p.side and p.state == "up","%s is not with its owner",id)
  end
end
return Q
