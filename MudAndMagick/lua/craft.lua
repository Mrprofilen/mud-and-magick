-- Making things by hand: supplies from materials, repairs in the field, taking gear apart, and cutting rare parts from a
-- fresh carcass. Pure rules. An order is a job on the person who does it, like gathering, and camp.lua lets the time pass.
-- Nothing is spent when an order is given. Every finished piece takes its materials and gives its result in one change,
-- so whoever stops, falls or reloads loses the time spent on one piece at most, and never a thing.
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local W = require("includes/mud_and_magick/world")
local M = {reach=240,most=99}   -- how close others have to be to hand over materials, and the longest order
local max,min,floor,ceil = math.max,math.min,math.floor,math.ceil
local each = 25                 -- wear that one piece of material makes good

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end
local function clamp(n,low,high) return max(low,min(high,n)) end
local function serial(id) return tonumber(id:match("%d+$")) end
-- How far someone is beyond ordinary: training, a mind for it, and a little luck.
local function knack(p,skill,mind,luck) return Q.skill(p,skill)*0.5+(p.attributes.INT-10)*mind+(p.attributes.LCK-10)*luck end

-- ------------------------------------------------------------ materials
-- Those of the company who are close enough to hand something over. Whoever asks comes first.
local function near(world,by)
  local p,list = world.people[by],{by}
  for _,id in ipairs(W.party(world)) do
    local o = world.people[id]
    if id ~= by and (o.x-p.x)^2+(o.y-p.y)^2 <= M.reach^2 then list[#list+1] = id end
  end
  return list
end
local function spare(t) return not t.slot and not t.lock and t.mark ~= "fav" end
local function kinds(def) return {def,D.instead[def]} end   -- ore does where iron is needed

--- How many pieces of a material someone has at hand, with what others nearby carry. Locked things and favourites stay.
function M.held(world,by,def)
  local n,close = 0,{}
  for _,id in ipairs(near(world,by)) do close[id] = true end
  for _,kind in ipairs(kinds(def)) do
    for _,t in pairs(world.items) do if t.def == kind and close[t.holder] and spare(t) then n = n+(t.count or 1) end end
  end
  return n
end
local function take(world,by,def,n)
  for _,kind in ipairs(kinds(def)) do
    for _,id in ipairs(near(world,by)) do
      for _,item in ipairs(I.carried(world,id)) do
        local t = world.items[item]
        if n > 0 and t.def == kind and spare(t) then
          local part = min(n,t.count or 1)
          n = n-part
          if t.count and t.count > part then t.count = t.count-part else world.items[item] = nil end
        end
      end
    end
  end
  assert(n == 0,"materials were counted wrong")
end

--- What one attempt takes: a list of {definition, count}. Away from the camp a brew also needs wood for a fire.
function M.needs(world,id)
  local r,list = D.recipes[id],{}
  for _,row in ipairs(r.needs) do list[#list+1] = row end
  if r.fire and world.active ~= "mm:town" then list[#list+1] = {"mm:wood",1} end
  return list
end
--- Reserve only materials the other workers can reach, in the same order as take.
function M.free(world,by,def)
  local stock = {}
  for _,kind in ipairs(kinds(def)) do stock[kind] = {} end
  for _,t in pairs(world.items) do
    local pile = stock[t.def]
    if pile and t.holder and spare(t) then pile[t.holder] = (pile[t.holder] or 0)+(t.count or 1) end
  end
  for _,id in ipairs(W.party(world,true)) do
    local job = id ~= by and world.people[id].job
    local n = 0
    if job and job.make then
      for _,row in ipairs(M.needs(world,job.make)) do if row[1] == def then n = n+row[2]*job.count end end
    elseif job and job.mend and world.items[job.mend] and M.stuff(world.items[job.mend]) == def then n = job.count end
    if n > 0 then
      local close = near(world,id)
      for _,kind in ipairs(kinds(def)) do
        for _,holder in ipairs(close) do
          local have = stock[kind][holder] or 0
          local used = min(n,have)
          stock[kind][holder],n = have-used,n-used
        end
      end
    end
  end
  local n = 0
  for _,holder in ipairs(near(world,by)) do
    for _,pile in pairs(stock) do n = n+(pile[holder] or 0) end
  end
  return n
end
--- How many attempts the materials at hand allow.
function M.possible(world,by,id)
  local n = M.most
  for _,row in ipairs(M.needs(world,id)) do n = min(n,floor(M.free(world,by,row[1])/row[2])) end
  return n
end
--- What a material is good for, in words, or nil.
function M.uses(def)
  local list,tools = {},false
  for _,id in ipairs(D.recipeOrder) do
    for _,row in ipairs(D.recipes[id].needs) do
      if row[1] == def or D.instead[row[1]] == def then list[#list+1] = D.items[D.recipes[id].makes].title:lower() break end
    end
  end
  for _,parts in pairs(D.parts) do tools = tools or parts[1][1] == def or D.instead[parts[1][1]] == def end
  if tools then list[#list+1] = "repairs" end
  if #list == 0 then return end
  return "Used for " .. table.concat(list,", ",1,#list-1) .. (#list > 1 and " and " or "") .. list[#list] .. "."
    .. (def == "mm:wood" and " Away from the frontier camp, brewing potions also takes one wood each time." or "")
end
--- What an item is for: its own words, what drinking it gives, and what can be made of it. Nil for things to wear.
function M.about(id)
  local def,parts = D.items[id],{}
  parts[1] = def.text
  if def.drink and def.drink.health then parts[#parts+1] = string.format("Restores %d to %d health. It does not heal broken bones.",def.drink.health[1],def.drink.health[2]) end
  if def.drink and def.drink.mana then parts[#parts+1] = string.format("Restores %d to %d mana.",def.drink.mana[1],def.drink.mana[2]) end
  parts[#parts+1] = M.uses(id)
  return #parts > 0 and table.concat(parts," ") or nil
end

-- ------------------------------------------------------------ what somebody can expect
-- Minutes for a piece of work of this length. A quick mind and practice save time, tiredness costs it.
local function pace(p,skill,minutes)
  return minutes/max(0.4,(1+(p.attributes.INT-10)*0.03+Q.skill(p,skill)*0.006)*(1-0.2*P.fatigue(p)))
end
--- For one attempt by one person: minutes, and how likely it is to spoil or to yield more, out of a hundred.
function M.odds(world,by,id)
  local p,r = world.people[by],D.recipes[id]
  return {minutes=pace(p,r.skill,r.minutes),
    spoils=r.hard == 0 and 0 or clamp(r.hard-knack(p,r.skill,2,0.5),0,75),
    more=clamp(4+Q.skill(p,r.skill)*0.15+(p.attributes.INT-10)+(p.attributes.LCK-10)*2,0,40)}
end
function M.bonus(r) return max(1,floor(r.count/4)) end

--- The material that mends this item, or nil when only a smith can help.
function M.stuff(t) local parts = D.parts[t.def] return parts and parts[1][1] end
--- How much wear is left when this person has done what can be done without a forge.
function M.finish(p) return clamp(40-knack(p,"crafting",2,0),5,45) end
local function assigned(world,by,item)
  for _,id in ipairs(W.party(world,true)) do
    local job = id ~= by and world.people[id].job
    if job then
      if job.mend == item then return true end
      for _,other in ipairs(job.strip or {}) do if other == item then return true end end
    end
  end
end
--- A repair by one person: pieces of material, minutes for each, and the wear before and after. Or nil and why not.
function M.repair(world,by,item)
  local t,p = world.items[item],world.people[by]
  if not t then return nil,"That item is gone" end
  if assigned(world,by,item) then return nil,"Someone is already working on it" end
  if world.rules.durability == "off" then return nil,"Equipment does not get damaged in this world" end
  local stuff = M.stuff(t)
  if not stuff then return nil,"Only a smith can repair that" end
  local after = M.finish(p)
  if (t.wear or 0) <= after+3 then return nil,p.name .. " cannot repair it any further. A smith can" end
  return {stuff=stuff,count=ceil((t.wear-after)/each),minutes=pace(p,"crafting",15),before=t.wear,after=after}
end

--- Whether an item can be taken apart now, or nil and why not.
function M.loose(world,by,item)
  local t = world.items[item]
  if not t then return nil,"That item is gone" end
  if not D.parts[t.def] or D.items[t.def].unique then return nil,"It cannot be taken apart for materials" end
  if not spare(t) then return nil,t.slot and "It is equipped" or "It is locked or marked as a favourite" end
  if assigned(world,by,item) then return nil,"Someone is already working on it" end
  for _,id in ipairs(near(world,by)) do if t.holder == id then return true end end
  return nil,"It is out of reach"
end
--- Taking one thing apart: minutes, and the chance to save each part, out of a hundred. One part is always saved.
function M.salvage(p) return pace(p,"crafting",10),clamp(40+knack(p,"crafting",2,1),25,95) end

--- Bodies nearby that still hold something rare: rows of body, what, and the minutes until it has spoiled.
function M.carcasses(world,by)
  local list,p = {},world.people[by]
  for id,o in pairs(world.people) do
    if o.prize and o.location == world.active and o.prize.till > world.clock and (o.x-p.x)^2+(o.y-p.y)^2 <= M.reach^2 then
      list[#list+1] = {id=id,def=o.prize.def,left=o.prize.till-world.clock}
    end
  end
  table.sort(list,function(a,b) return serial(a.id) < serial(b.id) end)
  return list
end
--- Whether someone has a blade for fine work.
function M.blade(world,by)
  for _,item in ipairs(I.carried(world,by)) do
    local family = D.items[world.items[item].def].family
    if family == "sword" or family == "dagger" then return true end
  end
  return false
end
--- Minutes to cut a rare part out, and the chance that it comes out whole.
function M.cutting(world,by)
  local p,blade = world.people[by],M.blade(world,by)
  return pace(p,"gathering",blade and 20 or 40),
    clamp(45+Q.skill(p,"gathering")*0.6+(p.attributes.DEX-10)*3+(p.attributes.INT-10)+(p.attributes.LCK-10)-(blade and 0 or 20),10,95)
end

-- ------------------------------------------------------------ what a creature leaves
--- A creature has died. What its body gives lies with it from now on, decided once by a chance of its own. Something
--- rare has to be cut out while it is fresh.
function M.remains(world,id)
  local p = world.people[id]
  local yields = p.side == "foe" and not p.owner and p.species and D.yields[p.species]
  if not yields then return end
  local random = Q.random(world,id,4200)
  for _,row in ipairs(yields) do
    if random(100) <= row[3] then
      if row.fresh then p.prize = {def=row[1],done=0,till=world.clock+row.fresh}
      else I.give(world,id,row[1],row[2]) end
    end
  end
end

-- ------------------------------------------------------------ orders
--- What an order is called, for lists and messages.
function M.label(world,job)
  if job.node then return "gathering" end
  if job.make then return "making " .. D.items[D.recipes[job.make].makes].title:lower() end
  if job.mend then return "repairing " .. (world.items[job.mend] and I.def(world.items[job.mend]).title:lower() or "gear") end
  if job.strip then return "taking items apart" end
  return "harvesting a carcass"
end
--- Where the work is: a place to walk to, true for wherever they stand, or nil when what they worked on is gone.
function M.site(world,p)
  local job = p.job
  if job.node then local f = world.locations[p.location].features[job.node] return f and f.kind == "node" and f or nil end
  if job.cut then local o = world.people[job.cut] return o and o.prize and o.location == p.location and o or nil end
  return true
end

--- Give an order to one person. what: make, mend, strip or cut. target: a recipe, an item, a list of items or a body.
--- count: how many attempts, for make. Returns the pieces and the minutes it will take.
function M.begin(world,by,what,target,count)
  local p,pieces,minutes = world.people[by],nil,nil
  need(p.state == "up","%s cannot work right now",p.name)
  local job
  if what == "make" then
    need(D.recipes[target],"Nobody knows how to make that")
    pieces = min(count or M.most,M.possible(world,by,target))
    need(pieces >= 1,"There is not enough material")
    minutes = M.odds(world,by,target).minutes
    job = {make=target}
  elseif what == "mend" then
    local plan,why = M.repair(world,by,target)
    need(plan,"%s",why)
    local at = false
    for _,id in ipairs(near(world,by)) do at = at or world.items[target].holder == id end
    need(at,"It is out of reach")
    pieces,minutes = min(plan.count,M.free(world,by,plan.stuff)),plan.minutes
    need(pieces >= 1,"There is no %s for it",D.items[plan.stuff].title:lower())
    job = {mend=target}
  elseif what == "strip" then
    local list = {}
    for _,item in ipairs(target) do if #list < M.most and M.loose(world,by,item) then list[#list+1] = item end end
    need(#list > 0,"There is nothing to take apart")
    pieces,minutes = #list,M.salvage(p)
    job = {strip=list}
  else
    local o = world.people[target]
    need(o and o.prize and o.prize.till > world.clock,"There is nothing left to harvest")
    for id,other in pairs(world.people) do need(id == by or not other.job or other.job.cut ~= target,"%s is already working on that carcass",other.name) end
    pieces,minutes = 1,M.cutting(world,by)
    need(minutes*(1-o.prize.done) <= o.prize.till-world.clock,"The part would spoil before %s finishes",p.name)
    job = {cut=target}
  end
  require("includes/mud_and_magick/camp").quit(world,by)
  job.count,job.done = pieces,what == "cut" and world.people[target].prize.done or 0
  p.job = job
  return pieces,ceil(minutes*(pieces-job.done)-1e-6)
end
--- What was begun on a carcass stays there for whoever goes on. Anything else is begun anew.
function M.quit(world,p)
  local o = p.job.cut and world.people[p.job.cut]
  if o and o.prize then o.prize.done = min(0.99,max(o.prize.done,p.job.done)) end
end

local function weight(list) local n = 0 for _,row in ipairs(list) do n = n+D.items[row[1]].weight*row[2] end return n end
-- Each kind of work: minutes for a piece, why it cannot go on, and what happens when a piece is finished.
local kindsOf = {}
kindsOf.make = {
  minutes=function(world,id,job) return M.odds(world,id,job.make).minutes end,
  stop=function(world,id,job)
    for _,row in ipairs(M.needs(world,job.make)) do
      if M.held(world,id,row[1]) < row[2] then return "no " .. D.items[row[1]].title:lower() .. " left" end
    end
    local r = D.recipes[job.make]
    if not I.canCarry(world,id,weight({{r.makes,r.count+M.bonus(r)}})) then return "their pack is full" end
  end,
  finish=function(world,id,job,events)
    local r,odds = D.recipes[job.make],M.odds(world,id,job.make)
    local spoiled = odds.spoils > 0 and P.chance(world,odds.spoils)
    for _,row in ipairs(M.needs(world,job.make)) do   -- a rare part survives a failed attempt
      if not (spoiled and D.items[row[1]].rare) then take(world,id,row[1],row[2]) end
    end
    Q.practice(world,id,r.skill,0.6+r.hard*0.03)
    if spoiled then events[#events+1] = {type="spoiled",id=id,def=r.makes} return end
    local n = r.count+(P.chance(world,odds.more) and M.bonus(r) or 0)
    I.give(world,id,r.makes,n)
    events[#events+1] = {type="made",id=id,def=r.makes,count=n,more=n > r.count or nil}
  end}
kindsOf.mend = {
  minutes=function(world,id) return pace(world.people[id],"crafting",15) end,
  stop=function(world,id,job)
    local plan,why = M.repair(world,id,job.mend)
    if not plan then return why:sub(1,1):lower() .. why:sub(2) end
    local at = false
    for _,who in ipairs(near(world,id)) do at = at or world.items[job.mend].holder == who end
    if not at then return "it is out of reach" end
    if M.held(world,id,plan.stuff) < 1 then return "no " .. D.items[plan.stuff].title:lower() .. " left" end
  end,
  finish=function(world,id,job,events)
    local t,plan = world.items[job.mend],M.repair(world,id,job.mend)
    take(world,id,plan.stuff,1)
    t.wear = max(plan.after,t.wear-each)
    Q.practice(world,id,"crafting",1)
    events[#events+1] = {type="patched",id=id,item=job.mend,title=I.def(t).title,holder=t.holder,last=job.count == 1 or nil}
  end}
kindsOf.strip = {
  minutes=function(world,id) return (M.salvage(world.people[id])) end,
  stop=function(world,id,job)
    while job.strip[1] and not M.loose(world,id,job.strip[1]) do   -- sold, dropped or put on meanwhile
      table.remove(job.strip,1)
      job.count = job.count-1
    end
    if not job.strip[1] then return "there is nothing left to take apart" end
    local t = world.items[job.strip[1]]
    if not I.canCarry(world,id,weight(D.parts[t.def])-(t.holder == id and I.weight(t) or 0)) then return "their pack is full" end
  end,
  finish=function(world,id,job,events)
    local item = table.remove(job.strip,1)
    local t,_,chance = world.items[item],M.salvage(world.people[id])
    local random,got,sum,all = Q.random(world,item,4100),{},0,0   -- the item decides, so trying again changes nothing
    for i,row in ipairs(D.parts[t.def]) do
      got[i] = {row[1],0}
      for _=1,row[2] do all = all+1 if random(100) <= chance then got[i][2],sum = got[i][2]+1,sum+1 end end
    end
    if sum == 0 then got[1][2],sum = 1,1 end
    world.items[item] = nil
    for _,row in ipairs(got) do if row[2] > 0 then I.give(world,id,row[1],row[2]) end end
    Q.practice(world,id,"crafting",0.5)
    events[#events+1] = {type="stripped",id=id,title=D.items[t.def].title,got=got}
  end}
kindsOf.cut = {
  minutes=function(world,id) return (M.cutting(world,id)) end,
  stop=function(world,id,job,minutes)
    local o = world.people[job.cut]
    if not o or not o.prize then return "there is nothing left to harvest" end
    -- The clock already includes this step. A cut may finish before the step ends.
    if world.clock >= o.prize.till and (1-job.done)*M.cutting(world,id) > o.prize.till-world.clock+minutes+1e-8 then return "it has spoiled" end
    if not I.canCarry(world,id,D.items[o.prize.def].weight) then return "their pack is full" end
  end,
  finish=function(world,id,job,events)
    local o = world.people[job.cut]
    local def,_,chance = o.prize.def,M.cutting(world,id)
    local whole = Q.random(world,job.cut,4300)(100) <= chance   -- the carcass decides, so a reload changes nothing
    o.prize = nil
    if whole then I.give(world,id,def,1) end
    Q.practice(world,id,"gathering",3)
    events[#events+1] = {type="cut",id=id,def=def,whole=whole or nil}
  end}
local function kindOf(job) return job.make and kindsOf.make or job.mend and kindsOf.mend or job.strip and kindsOf.strip or kindsOf.cut end

--- One worker works for some minutes. Returns whether the order is over, and why if it is not filled.
function M.work(world,id,minutes,events)
  local job = world.people[id].job
  local kind = kindOf(job)
  local why = kind.stop(world,id,job,minutes)
  if why then return true,why end
  job.done = job.done+minutes/kind.minutes(world,id,job)
  while job.done >= 1-1e-9 do
    kind.finish(world,id,job,events)
    job.done,job.count = max(0,job.done-1),job.count-1
    if job.count < 1 then return true end
    why = kind.stop(world,id,job)
    if why then return true,why end
  end
  return false
end

--- Raise a readable error unless a job of this kind is well formed. What it refers to may be gone. Then the work stops.
function M.check(world,id)
  local p = world.people[id]
  local job,n = p.job,0
  for _,key in ipairs({"make","mend","strip","cut"}) do if job[key] then n = n+1 end end
  need(n == 1 and type(job.count) == "number" and job.count >= 1 and job.count <= M.most and job.count%1 == 0
    and type(job.done) == "number" and job.done >= 0 and job.done <= 1,"Invalid work of %s",p.name)
  if job.make then need(D.recipes[job.make],"Missing recipe %s",tostring(job.make)) end
  if job.strip then need(type(job.strip) == "table" and #job.strip == job.count,"Invalid work of %s",p.name) end
  for _,item in ipairs(job.strip or {job.mend}) do need(type(item) == "string" and item:match("^item:%d+$"),"Invalid work of %s",p.name) end
  if job.cut then need(type(job.cut) == "string" and job.cut:match("^person:%d+$"),"Invalid work of %s",p.name) end
end
function M.checkPrize(world,id)
  local p = world.people[id]
  local r = p.prize
  need(p.side == "foe" and p.state == "dead" and type(r) == "table" and D.items[r.def] and type(r.done) == "number" and r.done >= 0 and r.done < 1
    and type(r.till) == "number" and r.till >= 0 and r.till <= 1e12,"Invalid remains of %s",p.name)
end
return M
