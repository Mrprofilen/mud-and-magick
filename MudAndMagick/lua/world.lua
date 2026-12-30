-- Authoritative world records and the rules that change them. No host objects or drawing.
-- Every person has one location. Every item has one holder or one ground position.
local G = require("includes/mud_and_magick/grid")
local R = require("includes/mud_and_magick/rooms")
local V = require("includes/mud_and_magick/cavern")
local H = require("includes/mud_and_magick/hollow")
local T = require("includes/mud_and_magick/treasure")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local K = require("includes/mud_and_magick/nature")
local Ranks = require("includes/mud_and_magick/ranks")
local Y = require("includes/mud_and_magick/lore")
local Rules = require("includes/mud_and_magick/rules")
local W = {pace=1, reach=75, arm=120, toss=230}   -- pace: calendar minutes per simulated second (provisional)
-- party: size of a new company. foes: mines are inhabited. town: the settlement has people and services, meals are
-- due, and a founder starts with a purse. Tests of other things turn these off. mine: the two levels of the old
-- mine from before 0.9.0 also exist in a new world. Worlds that already have them keep them.
W.rules = {party=1,foes=true,town=true,purse=60,mine=false}
W.unnamed = "First world"
local newGenerator = love.math.newRandomGenerator
local margin, spacing = 30, 45

local function fail(text,...) error(string.format(text,...),0) end
local function need(ok,text,...) if not ok then fail(text,...) end return ok end

W.items = D.items

--- Height of the old road at x. The bridge is placed where it meets the river.
function W.road(size,x)
  local t = x-size/2
  return size/2+0.24*t+64*math.sin(t/193)+11*math.sin(t/51)
end

-- A river from north to south, east of the camp. The road crosses by bridge and a ford lies downstream.
local function river(random,size)
  local x0 = size/2+606
  local y0,phase = W.road(size,x0),random(628)/100
  local function bend(y) return 110*math.sin(y/900+phase)+25*math.sin(y/230+2*phase) end
  local x = {}
  for y=0,size,128 do x[#x+1] = x0+bend(y)-bend(y0) end
  return {step=128,half=70,x=x,crossings={{kind="bridge",y=y0,half=48},{kind="ford",y=y0+520,half=80}}}
end

-- Fixed prototype sites. The layout is generated once, then only the saved copy is used.
W.places = {
  ["mm:town"] = {title="Frontier camp", size=8192, theme="field", stream=1, layout=function(random)
    local mid = 4096
    local features = V.entrances({size=8192})
    for name,f in pairs(H.entrances({size=8192})) do features[name] = f end
    features.rubble = {kind="rubble",x=mid-300,y=mid+170,cleared=false}
    features.cache = {kind="chest",x=mid+900,y=mid-60,opened=false,coins=5}
    if W.rules.mine then
      features.down = {kind="stairs",x=mid+330,y=mid-200,to="mm:mine_1",arrive="up",minutes=20,label="Enter the old mine"}
    end
    return features, {}, {river=river(random,8192)}
  end},
  ["mm:mine_1"] = {title="Old mine, level 1", size=2048, theme="stone", stream=2, layout=function(random)
    return R.mine(random,{coins=10,item="mm:warden_signet",
      up={kind="stairs",to="mm:town",arrive="down",minutes=20,label="Leave the mine"},
      down={kind="stairs",to="mm:mine_2",arrive="up",minutes=10,label="Descend to level 2"}})
  end},
  ["mm:mine_2"] = {title="Old mine, level 2", size=2048, theme="stone", stream=3, layout=function(random)
    return R.mine(random,{coins=25,
      up={kind="stairs",to="mm:mine_1",arrive="down",minutes=10,label="Climb to level 1"}})
  end},
}
for id,def in pairs(V.places) do W.places[id] = def end
-- Hollowdeep has no last floor, so its places are made when somebody asks for one.
setmetatable(W.places,{__index=function(_,id) local k = H.depth(id) return k and H.place(k) or nil end})

-- Geometry is derived from the stored record and rebuilt when a door or wall changes.
local grids,routes = setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
function W.grid(place)
  if not grids[place] then grids[place] = G.build(place) end
  return grids[place]
end
--- The same place for those who live there. A closed door does not stop them.
function W.routes(place)
  if not routes[place] then routes[place] = G.build(place,true) end
  return routes[place]
end
local function reshape(place) grids[place],routes[place] = nil,nil end
W.reshape = reshape

function W.copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for key,value in pairs(v) do t[key] = W.copy(value) end
  return t
end

local newId = I.id
-- Loaded later, because both use this module.
local function town() return require("includes/mud_and_magick/town") end
local function camp() return require("includes/mud_and_magick/camp") end
local function craft() return require("includes/mud_and_magick/craft") end
local function deeds() return require("includes/mud_and_magick/deeds") end
local function depths() return require("includes/mud_and_magick/deep") end
local function site() return require("includes/mud_and_magick/site") end
local function wild() return require("includes/mud_and_magick/wild") end

--- A place as it is, or as it was when it was put away. For looking only.
function W.where(world,id) return world.locations[id] or world.folded[id] and depths().recall(world,id) or nil end
--- The explored part of a place, rows of 0 and 1.
function W.drawn(world,id)
  if world.known[id] then return world.known[id] end
  local old = world.folded[id]
  return old and old.seen and depths().fine(old.seen) or nil
end
--- What a place is called in this world.
function W.site(world,id)
  local place = H.depth(id) and W.where(world,id)
  return W.places[id].title .. (place and ", " .. H.words[place.theme] or "")
end
Y.place,Y.drawn = W.where,W.drawn
function Y.reveal(...) return depths().reveal(...) end

-- Generate on first visit. Later visits keep the stored record whatever the layout code does now.
local function ensure(world,id)
  local place = world.locations[id]
  if place then return place end
  if H.depth(id) then return depths().enter(world,id) end
  local def = need(W.places[id],"Missing location definition %s",tostring(id))
  local rng = newGenerator(world.seed,def.stream)
  local features,items,extra = def.layout(function(n) return rng:random(1,n) end)
  place = {generator=2,size=def.size,features=features}
  for key,value in pairs(extra or {}) do place[key] = value end
  world.locations[id] = place
  for _,item in ipairs(items or {}) do
    local new = newId(world,"item")
    world.items[new] = {def=item.def,grade=item.grade,location=id,x=item.x,y=item.y,count=item.count}
    I.craft(world,new,"treasure")
  end
  return place
end

-- Characters use their own stream, so a change to the terrain never changes who someone is.
local function stream(world,number)
  local rng = newGenerator(world.seed,number)
  return function(n) return rng:random(1,n) end
end
local function identityRoll(world,id) return stream(world,1000+tonumber(id:match("%d+$"))) end
-- Where they come from has a stream of its own, so that nothing rolled before changes. Q.random would not
-- do: its streams for one person move together, and race would decide about aptitude.
local function originRoll(world,id) return stream(world,2^20+tonumber(id:match("%d+$"))) end

-- What a role adds to someone who has just been created or comes from an older world.
local function employ(world,id,role)
  local p,def = world.people[id],D.roles[role]
  local random = Q.random(world,id,2)
  p.role = role
  p.nerve = def.nerve+random(21)-11
  for i,class in ipairs(def.path or {}) do p.path[i] = class end
  p.xp = Q.needed(#p.path)
  for _,ability in ipairs(def.knows or {}) do
    p.known[ability] = #p.path
    if not D.abilities[ability].passive then p.auto[ability] = true end
    local school = D.abilities[ability].school
    if school then p.prof[school] = 15 end
  end
  p.health,p.stamina,p.mana = P.maxHealth(p),P.maxStamina(p),P.maxMana(p)
end

-- Names that somebody living already has, or that the last lost leader had.
local function named(world)
  local taken = {}
  for _,p in pairs(world.people) do if p.state ~= "dead" and p.side ~= "foe" and not p.owner then taken[p.name] = true end end
  local last = world.fallen and world.fallen[#world.fallen]
  if last then taken[last.leader] = true end
  return taken
end

-- Someone from the depths: levels, what they learned with them, and the strength that comes of it. make: random, level,
-- makes (see I.craft) and way, how they fight.
local function train(p,make)
  local role,random,classes = D.roles[p.role],make.random,H.classes[make.way]
  local n = math.max(make.level,#(role.path or {}))
  p.path = {}
  for i=1,n do p.path[i] = classes[(i-1)%#classes+1] end
  p.xp = Q.needed(n)
  for _,l in ipairs(H.lessons[make.way]) do if n >= l[2] and not p.known[l[1]] then p.known[l[1]] = l[2] end end
  for id in pairs(p.known) do p.known[id] = math.min(n,p.known[id]) end
  local list = {}   -- from level 8 on one of them gets better with every level, as it does for adventurers
  for _,id in ipairs(D.abilityOrder) do
    if p.known[id] then
      local def = D.abilities[id]
      if not def.passive then p.auto[id] = true end
      if def.school then p.prof[def.school] = 15 end
      if def.better then list[#list+1] = id end
    end
  end
  local most,spare = Q.rankLimit(Q.levels(p,classes[1]))-1,math.min(D.peak,n)-7
  for rank=1,most do
    for _,id in ipairs(list) do if spare > 0 then p.ranks = p.ranks or {} p.ranks[id],spare = rank,spare-1 end end
  end
  for i=1,math.floor(n/3) do
    local name = H.gains[make.way][(i-1)%2+1]
    p.attributes[name] = math.min(24,p.attributes[name]+1)
  end
  for family,value in pairs(p.prof) do p.prof[family] = math.min(90,value+2*n) end
  p.aptitude = 2+random(3)
  p.nerve = math.min(190,role.nerve+math.min(40,n)+random(21)-11)
  p.health,p.stamina,p.mana = P.maxHealth(p),P.maxStamina(p),P.maxMana(p)
end

-- A person record is complete before anything else can see it. who may preset any field. kit: a name or a list.
--- What someone lives through with the company, from now on. Whoever comes back goes on where they left off.
--- since: when they joined, not known for people from before format 12. slain: enemies they brought down. falls: how
--- often they went down. treated: how often they treated others. deep: the deepest floor of the cavern.
function W.joined(world,id)
  local p = world.people[id]
  if not p.owner then p.past = p.past or {since=world.clock,slain=0,falls=0,treated=0,levels={}} end
end

local function enlist(world,who,kit,make)
  local id = newId(world,"person")
  local random = make and make.random or identityRoll(world,id)
  local p = {attributes=P.roll(random,who.side ~= "foe" and world.rules or nil),wounds={},state="up",coins=0,facing=0,set=1,path={},known={},aptitude=0,effects={}}
  for key,value in pairs(who) do p[key] = value end
  local role = D.roles[who.role]
  if p.side ~= "foe" then K.create(p,originRoll(world,id),type(kit) == "string" and kit or nil,named(world))
  else p.look = p.look or string.format("elf%02d",random(24)) end
  if role and role.looks then p.look = "mm_" .. role.looks .. random(#D.kin[role.looks]) end
  if role then
    p.species = role.species
    local species = D.species[p.species]
    if species then   -- two steps around what is usual for the kind
      p.natural = species.natural
      for _,name in ipairs(D.attributes) do p.attributes[name] = math.max(1,species.attributes[name]+random(5)-3) end
    end
    for name,more in pairs(role.attributes or {}) do p.attributes[name] = math.max(3,p.attributes[name]+more) end
  end
  p.health,p.stamina = P.maxHealth(p),P.maxStamina(p)
  p.targetx,p.targety = p.x,p.y
  world.people[id] = p
  local work = D.backgrounds[p.background]
  I.issue(world,id,type(kit) == "table" and kit or kit and D.kits[kit] or work.kit)
  Q.begin(world,id,I.families(world,id))
  if work then K.school(p,I.families(world,id)) end
  if p.side == "foe" then   -- they have used their gear before and have a little money
    p.coins = p.species and 0 or random(8+(make and make.level*2 or 0))
    for _,item in ipairs(I.carried(world,id)) do
      if not world.items[item].count and D.items[world.items[item].def].slot then world.items[item].wear = random(56)-1 end
      I.craft(world,item,make and make.makes or (p.boss or role and #(role.path or {}) >= 3) and "good" or "common",make and make.random)
    end
    if role then employ(world,id,who.role) end
    if make then train(p,make) end
  end
  if p.side == "party" then
    p.tired = 0
    W.joined(world,id)
    if W.rules.town then p.meal = world.clock+600 end
  end
  return id
end
W.enlist = enlist

local function company(world,name,look)
  local mid = world.locations["mm:town"].size/2
  world.active = "mm:town"
  for i=1,W.rules.party do
    local id = enlist(world,{name=i == 1 and name or nil,look=i == 1 and look or nil,side="party",
      location=world.active,x=mid+(i-1)*34,y=mid},i > 1 and "archer" or nil)
    if i == 1 then world.leader = id end
    if W.rules.town then
      I.give(world,id,"mm:ration",2)
      if i == 1 then world.people[id].coins = W.rules.purse+(D.backgrounds[world.people[id].background].coins or 0) end   -- savings, not an inheritance
    end
  end
end

--- options: name, seed and rules of the world, see rules.lua. The same seed and rules make the same world.
function W.new(name,look,options)
  options = options or {}
  local world = {format=18,lifts={},folded={},name=options.name or W.unnamed,notes={},lore={},formation={shape="line",strict=2,spacing=1},company=1,fallen={},deeds={},tips={},rules=Rules.copy(options.rules),seed=options.seed or love.math.random(1,2^31-1),clock=8*60,nextId=1,active="mm:town",
    people={},items={},locations={},known={}}
  world.dice = world.seed%2147483646+1
  ensure(world,world.active)
  company(world,name,look)
  town().found(world)
  wild().plant(world)
  return world
end

--- Living members of the expedition in the player's order, whoever joined last at the end. onlyUp leaves out casualties. Creatures called by
--- magic are not members. They never lead, keep an expedition alive or fill a place. Those who recover at the camp belong to the company, but
--- not to the expedition: see W.patients.
function W.party(world,onlyUp)
  local ids = {}
  for id,p in pairs(world.people) do
    if p.side == "party" and not p.owner and (p.state == "up" or not onlyUp and p.state == "down") then ids[#ids+1] = id end
  end
  local at = {}
  for _,id in ipairs(ids) do at[id] = (world.people[id].place or 1e6)*1e9+tonumber(id:match("%d+$")) end
  table.sort(ids,function(a,b) return at[a] < at[b] end)
  return ids
end
--- Members who stay with the healer until they are fetched, whoever stayed first at the front. They are people of the camp meanwhile: they
--- take no orders, fight nobody and earn nothing. See T.stay and T.fetch.
function W.patients(world)
  local ids = {}
  for id,p in pairs(world.people) do if p.patient then ids[#ids+1] = id end end
  table.sort(ids,function(a,b)
    local x,y = world.people[a],world.people[b]
    if x.patient.since ~= y.patient.since then return x.patient.since < y.patient.since end
    return tonumber(a:match("%d+$")) < tonumber(b:match("%d+$"))
  end)
  return ids
end
--- Move someone to another place in that order. The first who can stand takes over when the leader dies.
function W.place(world,id,to)
  local list,from = W.party(world),nil
  for i,other in ipairs(list) do if other == id then from = i end end
  need(from,"That person is no longer here")
  table.insert(list,math.max(1,math.min(#list,to)),table.remove(list,from))
  for i,other in ipairs(list) do world.people[other].place = i end
end
--- The player chooses who leads. It counts at once.
function W.appoint(world,id)
  local p = need(world.people[id],"That person is no longer here")
  need(p.side == "party" and not p.owner,"%s is not in your party",p.name)
  need(p.state == "up","%s cannot be the leader right now",p.name)
  need(not p.guest,"%s is a guest and cannot be the leader",p.name)
  world.leader = id
  return p.name .. " is now the leader"
end

--- Creatures called by the party, in a stable order.
function W.called(world)
  local ids = {}
  for id,p in pairs(world.people) do if p.owner and p.side == "party" and p.state == "up" then ids[#ids+1] = id end end
  table.sort(ids)
  return ids
end
--- Someone leaves the company. Nobody goes on following or protecting them.
function W.unbind(world,id)
  world.people[id].orders,world.people[id].place = nil,nil
  for _,p in pairs(world.people) do
    local o = p.orders
    if o then
      if o.with == id then o.with = nil end
      if o.follow == id then o.follow = nil end
    end
  end
end
--- Forget called creatures that are gone. They leave nothing behind.
function W.sweep(world)
  for id,p in pairs(world.people) do if p.owner and p.state ~= "up" then world.people[id] = nil end end
end

--- Shared experience for the whole living party, wherever they stand. personal adds up to a fifth by contribution.
--- Returns the shared amount and who can take a new level.
function W.reward(world,amount,personal)
  local party,best,ready = W.party(world),0,{}
  for _,id in ipairs(party) do best = math.max(best,world.people[id].credit) end
  for _,id in ipairs(party) do
    local p = world.people[id]
    local learn = K.times(p,"learn")
    p.xp = p.xp+amount*learn
    if personal then
      if best > 0 then p.xp = p.xp+amount*0.2*p.credit/best*learn end
      p.credit = 0
    end
    if Q.prepare(world,id,I.families(world,id)) then ready[#ready+1] = id end
  end
  return amount,ready
end

--- An enemy is out of the fight. Each one pays once, however often it gets up again. by: who did it, if anybody.
function W.defeat(world,id,by)
  local p = world.people[id]
  if p.side ~= "foe" or p.paid then return end
  p.paid = true
  local hand = world.people[by]
  hand = hand and hand.owner and world.people[hand.owner] or hand   -- a spirit fights in somebody's name
  if hand and hand.side == "party" and hand.past then
    hand.past.slain = hand.past.slain+1
    if p.boss then hand.past.boss = p.name end
  end
  if D.roles[p.role] and D.roles[p.role].prey then return end
  local flat = 0
  for _,piece in ipairs(I.kit(world,id).armour) do flat = flat+(piece.def.flat or 0) end
  local role = D.roles[p.role]
  if p.role == "king" then   -- word gets around below, too
    for _,o in pairs(world.people) do if o.side == "foe" and o.state == "up" and D.roles[o.role] and D.roles[o.role].side == role.side then o.nerve = math.max(-100,o.nerve-20) end end
  end
  local lesson = W.places[p.location].lesson or 1   -- crowded floors teach less for each head
  return W.reward(world,math.floor(((p.species and 4 or 15)+P.maxHealth(p)*0.4+flat*2+(role and role.bounty or 0)+10*#p.path)*lesson),true)
end

--- A survivor takes over from a dead leader.
function W.succeed(world)
  if world.people[world.leader].state ~= "dead" then return end
  world.leader = W.party(world,true)[1] or W.party(world)[1] or world.leader
  return world.leader
end

-- Whoever followed the party to another floor goes home again.
local function disband(world,location)
  for _,p in pairs(world.people) do
    if p.den and p.location == location and p.state ~= "dead" then
      p.location,p.x,p.y = p.den.location,p.den.x,p.den.y
      p.targetx,p.targety,p.home,p.den = p.x,p.y,{x=p.x,y=p.y},nil
    end
  end
end

--- Nobody is left standing: the expedition is lost. The world, the bodies and everything they carried stay where they are.
--- Members who were recovering at the camp go on with the same company and its agreements. Without any a new one starts.
function W.muster(world)
  world.unrest = nil
  local lost,kept = {},W.patients(world)
  local names,since = {},world.fallen[#world.fallen] and world.fallen[#world.fallen].clock or 0
  local lead = world.people[world.leader]
  for _,id in ipairs(W.party(world)) do P.die(world,id,"wounds, with nobody left to help",nil,lost) end
  local traps = {}   -- what nobody alive knows about is hidden again: traps, cracked walls, what a fountain does
  for id,place in pairs(world.locations) do
    for name,f in pairs(place.features) do
      if f.kind == "site" and f.found then f.found = false end
      local key = Y.secret(f)
      if key and f[key] then
        f[key] = false
        traps[id] = traps[id] or {}
        traps[id][#traps[id]+1] = name
      end
    end
    if traps[id] then table.sort(traps[id]) reshape(place) end
  end
  for id,old in pairs(world.folded) do
    local seen = {}
    for name,c in pairs(old.features) do
      if c.set and c.set.found then depths().forgetOfferings(old,c) end
      if c.set and (c.set.seen or c.set.known) then seen[#seen+1] = name end
    end
    table.sort(seen)
    for _,name in ipairs(seen) do if depths().reveal(world,id,name,false) then traps[id] = traps[id] or {} table.insert(traps[id],name) end end
  end
  for id,p in pairs(world.people) do
    if p.side == "party" and not p.owner and p.state == "dead" and not p.death.recorded and
        (p.death.company == world.company or not p.death.company and p.death.clock > since) then
      names[#names+1] = p.name
      p.death.recorded = true   -- patients can continue this company, even at the same clock time
    end
    p.notes,p.papers = nil,nil   -- older notes have rotted by now
  end
  for _,t in pairs(world.items) do   -- nobody is left who knows what they meant
    if not (t.holder and world.people[t.holder].patient) then t.mark,t.lock = nil,nil end
  end
  table.sort(names)
  world.fallen[#world.fallen+1] = {company=world.company,clock=world.clock,place=world.active,leader=lead.name,names=names}
  Y.bury(world,lead,traps)
  if #kept == 0 then world.company = world.company+1 end
  -- What they had drawn of the depths lies with their leader. The country above is known to everyone.
  for id,rows in pairs(world.known) do
    if world.locations[id].cells then lead.notes = lead.notes or {} lead.notes[id],world.known[id] = rows,nil end
  end
  for id,old in pairs(world.folded) do
    if old.seen then lead.notes = lead.notes or {} lead.notes[id],old.seen = old.seen,nil end
  end
  if #kept == 0 then deeds().fall(world) end
  world.locations[world.active].left = world.clock
  disband(world,world.active)
  W.sweep(world)
  if #kept == 0 then company(world)
  else
    world.active = "mm:town"
    town().mend(world)
    for i,id in ipairs(kept) do
      town().back(world,id)
      if i == 1 then world.leader = id end
    end
  end
  town().mourn(world)
  return lost
end

--- Worlds from 0.4.0 only marked equipment as in use. Give every piece its slot.
local function assignSlots(world)
  world.format,world.rules = 3,{durability="normal"}
  for id,p in pairs(world.people) do
    p.set = 1
    for _,item in ipairs(I.carried(world,id)) do
      local t = world.items[item]
      local def = need(D.items[t.def],"Missing item definition %s",tostring(t.def))
      if t.kit and not def.stack then
        local slot = I.home(def,1)
        if def.slot == "weapon" and I.kit(world,id).worn[slot] then slot = "main2" end
        I.equip(world,id,item,slot)
      end
      t.kit = nil
    end
    I.tidy(world,id)
  end
  return world
end

--- Bring an older world up to date. Worlds from 0.3.0 and earlier hold one traveller with a single health
--- number. A newer format is left alone, so the check can refuse it.
local function older(world)
  if world.format == 2 then return assignSlots(world) end
  if world.format then return world end
  world.format,world.dice,world.rules = 3,world.seed%2147483646+1,{durability="normal"}
  local old = {}
  for id in pairs(world.people) do old[#old+1] = id end
  for _,id in ipairs(old) do
    local p = world.people[id]
    p.attributes = P.roll(identityRoll(world,id))
    p.side,p.state,p.wounds,p.facing,p.set = "party","up",{},0,1
    p.path,p.known,p.aptitude,p.effects = {},{},0,{}
    p.health = math.max(1,P.maxHealth(p)*p.health/100)
    p.stamina = P.maxStamina(p)
    I.issue(world,id,D.kits.staff)
  end
  local lead,place = W.lead(world)
  for _=2,W.rules.party do
    local x,y = G.settle(W.grid(place),lead.x+34,lead.y)
    enlist(world,{side="party",location=lead.location,x=x,y=y},"archer")
  end
  return world
end
-- Inhabitants from before 0.7.0 were known by their trade alone. They keep what they are and carry and learn to
-- work together. Condition and experience stay.
local function band(world)
  world.format = 5
  local trade = {}
  for id,role in pairs(D.roles) do trade[role.title] = id end
  for id,p in pairs(world.people) do
    local role = p.side == "foe" and not p.owner and not p.role and (trade[p.name] or "brigand")
    if role then
      local health,stamina = p.health/P.maxHealth(p),p.stamina/P.maxStamina(p)
      employ(world,id,role)
      p.health,p.stamina,p.band = P.maxHealth(p)*health,P.maxStamina(p)*stamina,p.location .. "/camp"
      p.home = p.home or {x=p.x,y=p.y}
    end
  end
  return world
end
-- Worlds from 0.7.0 have an empty camp and nobody eats. The camp fills with people, and everyone starts rested
-- and with something to eat.
local function settled(world)
  world.format = 6
  for _,p in pairs(world.people) do if p.side == "party" and not p.owner then p.tired = p.tired or 0 end end   -- the dead, too
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    p.tired = 0
    if W.rules.town then
      p.meal = world.clock+600
      I.give(world,id,"mm:ration",2)
    end
  end
  town().found(world)
  return world
end
-- Worlds from 0.8.0 have only the old mine, if any. They keep it, and Blackroot Cavern opens beside it.
local function delved(world)
  world.format,world.company,world.fallen,world.deeds,world.tips = 7,1+(world.market and world.market.falls or 0),{},{},{}
  local place = world.locations["mm:town"]
  if place then
    for name,f in pairs(V.entrances(place)) do
      if not place.features[name] then
        f.x,f.y = G.settle(W.grid(place),f.x,f.y)
        place.features[name] = f
      end
    end
    reshape(place)
  end
  return world
end
-- Worlds from 0.9.0 know nothing about where people come from. What they can do, own and look like stays.
local function peopled(world)
  world.format = 8
  for id,p in pairs(world.people) do
    if not p.owner then
      local families = I.families(world,id)
      for _,weighs in ipairs({"light","medium","heavy"}) do   -- they are used to what they wear
        if families[weighs] then p.prof[weighs] = math.max(10,p.prof[weighs] or 0) end
      end
      if p.side ~= "foe" and not p.race then
        if p.trade then p.sex,p.background = D.folk[p.trade].sex,D.folk[p.trade].background end
        K.recall(p,originRoll(world,id),families)
        K.school(p,families)
      end
    end
  end
  return world
end
-- Worlds of format 9 could switch formations off as a shape. Nobody is in one now unless they form up, so that is a line.
local function drilled(world)
  local f = world.formation
  world.format,world.formation = 10,{shape=f.shape == "loose" and "line" or f.shape,strict=f.strict,spacing=1}
  return world
end
-- Worlds of format 8 have no standing orders. Everybody starts with the usual ones, and the company walks in a line.
local function ordered(world)
  world.format,world.formation = 9,{shape="line",strict=2}
  return world
end
-- Worlds of format 10 had maps but no notes and no bestiary. Those begin empty, also for companies long lost.
local function written(world)
  world.format = 11
  Y.new(world)
  return world
end
-- Worlds of format 11 kept no account of what each of the company lived through. It begins now, without a date.
local function lived(world)
  world.format = 12
  for id,p in pairs(world.people) do if p.side == "party" and not p.owner then W.joined(world,id) p.past.since = nil end end
  return world
end
-- Worlds of format 12 were alone and had no name. Two of their rules were settings of the mod, which each world kept a
-- copy of. The new rules start as everything was before.
local function titled(world)
  world.format,world.name,world.rules = 13,W.unnamed,Rules.copy(world.rules)
  return world
end
-- Before format 14 nobody was poisoned, carried or left with the healer, so there is nothing to change.
local function tended(world)
  world.format = 14
  return world
end
-- Before format 15 class levels above 7 offered nothing, and everything was of ordinary make.
local function mastered(world)
  world.format = 15
  for id,p in pairs(world.people) do if not p.owner and p.path then Q.owe(world,id,I.families(world,id)) end end
  return world
end
-- Before format 16 there was no Hollowdeep. Its entrance and the old shaft are found west of the camp.
local function hollowed(world)
  world.format,world.lifts,world.folded = 16,{},{}
  local place = world.locations["mm:town"]
  if place then
    for name,f in pairs(H.entrances(place)) do
      if not place.features[name] then
        f.x,f.y = G.settle(W.grid(place),f.x,f.y)
        place.features[name] = f
      end
    end
    reshape(place)
  end
  return world
end
-- Before format 17 nobody made anything themselves. Bodies that lie there already give nothing more.
local function handy(world)
  world.format = 17
  if world.locations["mm:town"] and world.locations["mm:town"].founded then camp().thicket(world) end
  return world
end
-- Before format 18 the land around the camp was empty.
local function planted(world)
  world.format = 18
  wild().plant(world)
  return world
end
--- Worlds from 0.5.0 have no classes. Everyone gets the opportunities they would have started with.
function W.upgrade(world)
  world = older(world)
  if world.format == 3 then
    world.format = 4
    for id,p in pairs(world.people) do if not p.callings then Q.begin(world,id,I.families(world,id)) end end
  end
  if world.format == 4 then band(world) end
  if world.format == 5 then settled(world) end
  if world.format == 6 then delved(world) end
  if world.format == 7 then peopled(world) end
  if world.format == 8 then ordered(world) end
  if world.format == 9 then drilled(world) end
  if world.format == 10 then written(world) end
  if world.format == 11 then lived(world) end
  if world.format == 12 then titled(world) end
  if world.format == 13 then tended(world) end
  if world.format == 14 then mastered(world) end
  if world.format == 15 then hollowed(world) end
  if world.format == 16 then handy(world) end
  return world.format == 17 and planted(world) or world
end

function W.lead(world) return world.people[world.leader], world.locations[world.active] end

-- Loose belongings, without the equipment in use. Ordered so that dropping and drawing are stable.
function W.held(world,person)
  local ids = {}
  for _,id in ipairs(I.carried(world,person)) do if not world.items[id].slot then ids[#ids+1] = id end end
  return ids
end

function W.title(t) return I.def(t).title .. (t.count and t.count ~= 1 and " x" .. t.count or "") end

-- ------------------------------------------------------------ handling belongings
--- Whether someone can reach a spot with their hands. Walls and closed doors are in the way.
function W.within(world,by,x,y)
  local p = world.people[by]
  return (p.x-x)^2+(p.y-y)^2 <= W.arm^2 and not G.trace(W.grid(world.locations[world.active]),p.x,p.y,x,y)
end

--- Why an item is out of reach for someone, or nil when it can be taken.
function W.outOfReach(world,by,item)
  local t = world.items[item]
  if not t then return "That item is gone" end
  if t.holder == by then return end
  local at = t.holder and world.people[t.holder] or t
  if at.location ~= world.active then return "That is not on this map" end
  if t.holder and at.state ~= "dead" and at.side ~= "party" then return at.name .. " is still holding that" end
  if not W.within(world,by,at.x,at.y) then
    return t.holder and at.name .. " is out of reach" or "That is out of reach"
  end
end

--- Bodies within reach that still have something, nearest first.
function W.bodies(world,by)
  local rich,found,p = {},{},world.people[by]
  for _,t in pairs(world.items) do if t.holder then rich[t.holder] = true end end
  for id,body in pairs(world.people) do
    if body.state == "dead" and body.location == world.active and (body.notes or rich[id] or body.coins > 0 or body.prize and body.prize.till > world.clock) and W.within(world,by,body.x,body.y) then
      found[#found+1] = id
    end
  end
  local function far(id) local b = world.people[id] return (b.x-p.x)^2+(b.y-p.y)^2 end
  table.sort(found,function(a,b) local x,y = far(a),far(b) return x < y or x == y and a < b end)
  return found
end

--- Everything the party owns or could pick up from here: rows of item, where and carrier, in a stable order.
--- where is party, body or ground. reach is false for what someone else holds too far away.
function W.stock(world,by)
  local rows = {}
  local function add(list,where,holder)
    local near = not holder or list[1] and not W.outOfReach(world,by,list[1])   -- the same for all that one person has
    for _,item in ipairs(list) do rows[#rows+1] = {item=item,where=where,holder=holder,reach=near and (holder ~= nil or not W.outOfReach(world,by,item))} end
  end
  for _,id in ipairs(W.party(world)) do add(I.carried(world,id),"party",id) end
  for _,id in ipairs(W.bodies(world,by)) do add(I.carried(world,id),"body",id) end
  local ground = {}
  for item,t in pairs(world.items) do
    if t.location == world.active and W.within(world,by,t.x,t.y) then ground[#ground+1] = item end
  end
  table.sort(ground)
  add(ground,"ground")
  return rows
end

--- Move an item, or count of a stack. to is a living companion within reach, or nil for the ground.
function W.transfer(world,by,item,to,count)
  local problem = W.outOfReach(world,by,item)
  need(not problem,"%s",problem)
  local title,p = W.title(world.items[item]),world.people[by]
  if count and world.items[item].count then title = D.items[world.items[item].def].title .. (count > 1 and " x" .. count or "") end
  if not to then
    need(not world.items[item].lock,"%s is marked as locked. Unlock it before you drop it",title)
    I.move(world,item,{location=world.active,x=p.x,y=p.y},count)
    return "Dropped " .. title
  end
  local other = need(world.people[to],"That person is no longer here")
  need(other.side == "party" and other.state ~= "dead" and other.location == world.active,"%s cannot take that",other.name)
  need(to == by or W.within(world,by,other.x,other.y),"%s is out of reach",other.name)
  I.move(world,item,{holder=to},count)
  return (to == by and p.name .. " took " or other.name .. " received ") .. title
end

--- Coins and supplies from every body and pile within reach. Gear is worth a decision, so it stays.
function W.gather(world,by)
  local p,coins,taken,full = world.people[by],0,{},false
  for _,id in ipairs(W.bodies(world,by)) do
    coins,world.people[id].coins = coins+world.people[id].coins,0
  end
  p.coins = p.coins+coins
  for _,row in ipairs(W.stock(world,by)) do
    local t = world.items[row.item]
    if row.where ~= "party" and t and t.count then
      local room = math.floor((I.capacity(p)*1.3-I.load(world,by))/D.items[t.def].weight+1e-6)
      local n = math.min(t.count,room)
      if n < t.count then full = true end
      if n > 0 then
        taken[t.def] = (taken[t.def] or 0)+n
        I.move(world,row.item,{holder=by},n)
      end
    end
  end
  local parts = {}
  if coins > 0 then parts[1] = coins .. " coins" end
  local defs = {}
  for def in pairs(taken) do defs[#defs+1] = def end
  table.sort(defs)
  for _,def in ipairs(defs) do parts[#parts+1] = D.items[def].title .. " x" .. taken[def] end
  if #parts == 0 then return full and p.name .. " cannot carry more" or "No coins or supplies here" end
  return p.name .. " took " .. table.concat(parts,", ")
end

-- What is shared out, and how it is called. Ore, herbs and the like are goods, and picks belong to whoever knows locks.
local shares = {{"mm:arrow","arrows"},{"mm:bandage","bandages"},{"mm:ration","rations"},{"mm:splint","splints"},{"mm:antidote","antidotes"},{"mm:healing_potion","healing potions"},{"mm:mana_potion","mana potions"},{"mm:strong_potion","strong potions"}}
local comfort = 0.65   -- of what someone can carry. Nobody is given more than leaves them quick
--- Share out arrows and supplies among those within reach. Everyone gets the same number as far as they can carry it.
--- Arrows go to those who have a bow for them. Locked stacks stay where they are, and so does what nobody has room for.
--- Returns what to say.
function W.share(world,by)
  local near,names,far = {},{},{}
  for _,id in ipairs(W.party(world,true)) do
    local p = world.people[id]
    if id == by or W.within(world,by,p.x,p.y) then near[#near+1] = id else far[#far+1] = p.name end
  end
  for _,kind in ipairs(shares) do
    local def = D.items[kind[1]]
    local mine,free,room,takes,total = {},{},{},{},0
    for _,id in ipairs(near) do
      local kit = I.kit(world,id)
      local t = kit.stacks[kind[1]] and world.items[kit.stacks[kind[1]]]
      mine[id],free[id] = 0,t and not t.lock
      if free[id] then mine[id] = t.count total = total+t.count end
      local uses = def.use ~= "ammo"
      for _,set in ipairs(kit.sets) do uses = uses or set.mainDef and set.mainDef.ammo == kind[1] end
      if uses and not (t and t.lock) then
        takes[#takes+1] = id
        room[id] = math.max(0,math.floor((I.capacity(world.people[id])*comfort-kit.load)/def.weight+mine[id]+1e-6))
      end
    end
    local gets,left = {},total
    for _,id in ipairs(near) do gets[id] = 0 end
    while left > 0 do   -- one after another to whoever has the least and still has room
      local who
      for _,id in ipairs(takes) do if gets[id] < room[id] and (not who or gets[id] < gets[who]) then who = id end end
      if not who then break end
      gets[who],left = gets[who]+1,left-1
    end
    for _,id in ipairs(near) do   -- the rest stays with those who had it
      local stays = math.min(left,math.max(0,mine[id]-gets[id]))
      gets[id],left = gets[id]+stays,left-stays
    end
    local moved = false
    for _,from in ipairs(near) do
      for _,to in ipairs(near) do
        local n = math.min(mine[from]-gets[from],gets[to]-mine[to])
        if n > 0 then
          I.move(world,I.kit(world,from).stacks[kind[1]],{holder=to},n)
          mine[from],mine[to],moved = mine[from]-n,mine[to]+n,true
        end
      end
    end
    if moved then names[#names+1] = kind[2] end
  end
  return (#names > 0 and "Divided evenly: " .. table.concat(names,", ") or "Supplies are already divided evenly")
    .. (#far > 0 and ". Out of reach: " .. table.concat(far,", ",1,math.min(3,#far)) .. (#far > 3 and " and " .. #far-3 .. " more" or "") or "")
end

--- Leave a few of something on the ground, joining a pile that is already there. Returns the pile.
function W.scatter(world,def,x,y,spent)
  for id,t in pairs(world.items) do
    if (not spent or spent[id]) and t.def == def and t.location == world.active and (t.x-x)^2+(t.y-y)^2 < 28^2 then
      t.count = t.count+1
      return id
    end
  end
  local id = newId(world,"item")
  world.items[id] = {def=def,location=world.active,x=x,y=y,count=1}
  if spent then spent[id] = true end
  return id
end

--- The closest thing someone can use from (x, y): a kind, its ID and its record.
function W.near(world,x,y,by)
  local best,kind,id,thing = W.reach^2
  local place = world.locations[world.active]
  local grid = W.grid(place)
  local function consider(k,i,t)
    local d = (t.x-x)^2+(t.y-y)^2
    if d > best then return end
    local wall = G.trace(grid,x,y,t.x,t.y)   -- a closed door or cracked wall blocks its own middle
    if not wall or grid.owner[wall] == i then best,kind,id,thing = d,k,i,t end
  end
  for i,f in pairs(place.features) do
    if not f.cleared and not f.opened and not f.broken and (f.kind ~= "site" or not f.done)
        and (f.kind ~= "rubble" or f.seen ~= false) and f.kind ~= "torch" and f.kind ~= "tent" and f.kind ~= "fire" and f.kind ~= "prop"
        and f.left ~= 0 and (f.kind ~= "trap" or f.armed and f.seen or f.loose) then consider(f.kind,i,f) end
  end
  for i,item in pairs(world.items) do
    if item.location == world.active then consider("item",i,item) end
  end
  for i,p in pairs(world.people) do
    if i ~= by and p.location == world.active and p.side == "party" and P.needsCare(p) then consider("person",i,p) end
    if p.side == "folk" and p.location == world.active then consider("folk",i,p) end
  end
  if not kind and by then   -- poison, bones, one's own wounds and a body never hide something else to use
    local function reach(p) return p.location == world.active and (p.x-x)^2+(p.y-y)^2 <= best and not G.trace(grid,x,y,p.x,p.y) end
    if P.needsCare(world.people[by]) then return "person",by,world.people[by] end
    if world.people[by].carries then return "burden",world.people[by].carries,world.people[world.people[by].carries] end
    for _,i in ipairs(W.party(world)) do
      local p = world.people[i]
      if (p.poison or #p.wounds > 0) and (i == by or reach(p)) and P.aid(world,by,i) then return "person",i,p end
      if p.state == "down" and p.stable and reach(p) and not P.burden(world,by,i) then return "lift",i,p end
    end
    for _,i in ipairs(W.bodies(world,by)) do consider("body",i,world.people[i]) end
    if not kind then for i,f in pairs(place.features) do if f.kind == "torch" then consider("torch",i,f) end end end
    -- A stone can reach farther. Keep every ordinary nearby interaction first.
    if not kind then
      best = W.toss^2
      for i,f in pairs(place.features) do
        if f.kind == "trap" and f.armed and f.seen then consider("trap",i,f) end
      end
    end
  end
  return kind,id,thing
end

function W.prompt(kind,thing)
  if kind == "stairs" and thing.sealed and (thing.lift or thing.shaft) then return thing.lift and "The shaft is locked. Kill the floor boss to open it" or "The old shaft is locked. Kill a floor boss in Hollowdeep to open it" end
  if kind == "stairs" then return thing.sealed and "This gate is barred from the other side" or thing.label end
  if kind == "rubble" then return thing.w and "Break the cracked wall" or "Clear the rubble" end
  if kind == "trap" then return D.traps[thing.def].title .. (thing.loose and ", disarmed" or "") end
  if kind == "site" then return site().labels[thing.def] end
  if kind == "door" and thing.locked then return thing.barred and "The door is barred" or "The door is locked" end
  if kind == "door" and thing.wedged then return "Remove the wedge" end
  if kind == "door" then return thing.open and "Close the door" or "Open the door" end
  if kind == "chest" then return "Open the chest" end
  if kind == "torch" then return thing.out and "Light the torch" or "Put out the torch" end
  if kind == "person" then return "Treat " .. thing.name end
  if kind == "lift" then return "Carry " .. thing.name end
  if kind == "burden" then return "Put " .. thing.name .. " down" end
  if kind == "body" then return "Search " .. thing.name end
  if kind == "folk" and thing.captive then return "Talk to the prisoner" end
  if kind == "folk" and (thing.rescued or thing.patient) then return "Talk to " .. thing.name end
  if kind == "folk" then return "Talk to " .. thing.name .. ", " .. (thing.trade and D.folk[thing.trade].title:lower() or "for hire") end
  if kind == "node" then return D.nodes[thing.def].verb .. " (" .. thing.left .. " left)" end
  return "Take " .. W.title(thing)
end

--- How far the luck of the living party is from ordinary. Everyone counts alike, so it does not matter who opens a chest.
function W.fortune(world)
  local n,sum = 0,0
  for _,id in ipairs(W.party(world)) do n,sum = n+1,sum+world.people[id].attributes.LCK end
  return n > 0 and sum/n-10 or 0
end
--- Something that was overlooked lies beside the chest. Returns what.
function W.find(world,x,y)
  local sum = 0
  for _,row in ipairs(D.finds) do sum = sum+row[3] end
  local roll = P.dice(world,sum)
  for _,row in ipairs(D.finds) do
    roll = roll-row[3]
    if roll <= 0 then
      local place = world.locations[world.active]
      local fx,fy = G.settle(W.grid(place),x,y+30)
      local t = {def=row[1],location=world.active,x=fx,y=fy,count=D.items[row[1]].stack and row[2] or nil}
      world.items[newId(world,"item")] = t
      return W.title(t):lower()
    end
  end
end

--- Resolves everything except stairs and treatment. The changed state is also the claim, so a reward is paid once.
--- Returns what to say and how far it is heard, if at all.
function W.use(world,kind,id,by)
  local person,place = W.lead(world)
  if kind == "item" then
    local item = world.items[id]
    need(item and item.location == world.active,"That item is not here")
    local title = W.title(item)
    I.move(world,id,{holder=by or world.leader})
    return "Took " .. title
  end
  local feature = need(place.features[id],"There is nothing here to use")
  if kind == "rubble" then
    need(not feature.cleared,"Already cleared")
    need(feature.seen ~= false,"There is only a wall here")
    feature.cleared = true
    reshape(place)
    if feature.w then W.reward(world,10) end   -- a way that was hidden
    return feature.w and "You broke through the wall" or "You cleared the rubble",feature.w and 480 or 260
  end
  if kind == "door" then
    need(not feature.locked,"The door is locked")
    need(not feature.broken,"The door is broken")
    if feature.wedged then
      feature.wedged = nil
      I.give(world,by or world.leader,"mm:wedge",1)
      return "You removed the wedge. The door can be opened again",60
    end
    feature.open = not feature.open
    reshape(place)
    if not feature.open then
      for _,p in pairs(world.people) do
        if p.location == world.active and p.state ~= "dead" and not G.fits(W.grid(place),p.x,p.y) then
          feature.open = true
          reshape(place)
          fail("Someone is in the doorway")
        end
      end
    end
    return feature.open and "Door opened" or "Door closed",140
  end
  if kind == "torch" then
    feature.out = not feature.out or nil
    reshape(place)
    return feature.out and "You put out the torch" or "You lit the torch"
  end
  need(kind == "chest" and not feature.opened,"Already opened")
  feature.opened = true
  local names = {}
  for i,t in ipairs(feature.holds or {}) do   -- laid out in front of the chest
    local x,y = G.settle(W.grid(place),feature.x+34*(i-1-#feature.holds/2),feature.y+40)
    local item = {def=t.def,grade=t.grade,count=D.items[t.def].stack and t.count or nil,location=world.active,x=x,y=y}
    world.items[newId(world,"item")] = item
    names[i] = W.title(item):lower()
  end
  feature.holds = nil
  local fortune = W.fortune(world)
  local coins = math.floor(feature.coins*math.max(0.6,1+fortune*0.05)+0.5)
  person.coins = person.coins+coins
  W.reward(world,15)
  local extra = P.chance(world,math.max(2,math.min(60,14+fortune*5))) and W.find(world,feature.x,feature.y)
  if extra then names[#names+1] = extra end
  return "Found " .. coins .. " coins" .. (#names > 0 and ". On the ground: " .. table.concat(names,", ") or "")
end

function W.drop(world,by)
  by = by or world.leader
  local id
  for _,item in ipairs(W.held(world,by)) do if not world.items[item].lock then id = item break end end
  if not id then return "There are no unlocked items in the pack to drop" end
  return W.transfer(world,by,id)
end

local function arrival(world,id,stairs)
  local place = world.locations[id]
  local function free(x,y)
    if math.min(x,y) < margin or math.max(x,y) > place.size-margin or not G.fits(W.grid(place),x,y) then return false end
    for _,f in pairs(place.features) do
      if not f.cleared and f.kind ~= "torch" and f.kind ~= "prop" and (f.x-x)^2+(f.y-y)^2 < spacing^2 then return false end
    end
    for _,p in pairs(world.people) do
      if p.location == id and p.state ~= "dead" and (p.x-x)^2+(p.y-y)^2 < spacing^2 then return false end
    end
    return true
  end
  for ring=60,240,60 do   -- below the stairs first, then around them, then further out
    for i=0,7 do
      local angle = math.pi/2+i*math.pi/4
      local x,y = stairs.x+ring*math.cos(angle),stairs.y+ring*math.sin(angle)
      if free(x,y) and not G.trace(W.grid(place),stairs.x,stairs.y,x,y) then return x,y end
    end
  end
  fail("There is no room to arrive on the other side")
end

-- Who lives on a level is rolled once, from its own stream, when the party first arrives. Each group gets its
-- own open spot, away from the stairs and from the others. Open ground from 0.2.0 stays empty.
local function populate(world,id,x,y)
  if H.depth(id) then return depths().populate(world,id) end
  local place,groups = world.locations[id],D.encounters[id]
  if place.peopled or not W.rules.foes or not place.cells or not groups then return end
  place.peopled = true
  local grid,random = W.grid(place),stream(world,500+W.places[id].stream)
  local arms = stream(world,700+W.places[id].stream)   -- of its own, so that nobody stands elsewhere because of it
  local n = grid.n
  local function flood(start)
    local steps,queue = {[start]=0},{start}
    for _,c in ipairs(queue) do
      for _,to in ipairs({c-1,c+1,c-n,c+n}) do
        if not steps[to] and not grid.solid[to] then steps[to],queue[#queue+1] = steps[c]+1,to end
      end
    end
    return steps,queue
  end
  local steps,queue = flood(G.at(grid,x,y))
  local open = {}
  for _,c in ipairs(queue) do
    local roomy = true
    for r=-2*n,2*n,n do for dx=-2,2 do if grid.solid[c+r+dx] then roomy = false end end end
    if roomy then open[#open+1] = c end
  end
  if #open == 0 then return end
  local taken = {}
  -- As far from the stairs as asked and from every other group as possible. A small level relaxes both.
  local function spot(far)
    for relax=0,30,3 do
      local list = {}
      for _,c in ipairs(open) do
        local free = steps[c] >= math.max(12,far-relax)
        for _,other in ipairs(taken) do if (other[c] or 999) < 18-relax*0.5 then free = false end end
        if free then list[#list+1] = c end
      end
      if #list > 0 then return list[random(#list)] end
    end
    return open[#open]
  end
  if W.places[id].site then   -- those with a post of their own are there first
    for _,group in ipairs(groups) do
      local f = group.at and place.features[group.at]
      if f then taken[#taken+1] = flood(G.at(grid,G.settle(grid,f.x,f.y))) end
    end
  end
  for _,group in ipairs(groups) do
    local cx,cy,beat
    local keep = group.at and place.features[group.at]
    if keep then cx,cy = keep.x,keep.y
    else
      local c = spot(group.far)
      taken[#taken+1] = flood(c)
      cx,cy = G.centre(grid,c)
      if group.stance == "patrol" then
        local bx,by = G.centre(grid,open[random(#open)])
        for _=1,20 do
          if (steps[G.at(grid,bx,by)] or 0) >= 14 and (bx-cx)^2+(by-cy)^2 > 300^2 then break end
          bx,by = G.centre(grid,open[random(#open)])
        end
        if (steps[G.at(grid,bx,by)] or 0) >= 14 then beat = {bx,by} end
      end
    end
    for i,role in ipairs(group.any[random(#group.any)]) do
      local def = D.roles[role]
      local angle = i*2.4
      local dx,dy = 34*math.cos(angle),34*math.sin(angle)
      if keep then dx,dy = dx*1.5,dy*1.5 end
      local hx,hy = G.settle(grid,cx+dx,cy+dy)
      local who = enlist(world,{name=def.title .. ((role == "captain" or role == "gcaptain") and " " .. D.surnames[random(#D.surnames)] or ""),role=role,side="foe",
        location=id,x=hx,y=hy,home={x=hx,y=hy},band=id .. "/" .. group.id},W.places[id].site and T.kit(arms,role) or role)
      local p = world.people[who]
      if group.stance ~= "camp" then p.stance = group.stance end
      if beat then
        local ex,ey = G.settle(grid,beat[1]+dx,beat[2]+dy)
        p.beat = {x=ex,y=ey}
      elseif p.stance == "patrol" then p.stance = nil end
      if def.boss then p.boss = {} end
      if i == 1 then for _,item in ipairs(group.carry or {}) do I.give(world,who,item) end end
    end
  end
  local c = D.captives[id]
  local f = c and place.features[c.at]
  if f then
    local cx,cy = G.settle(grid,f.x+26,f.y)
    local p = world.people[enlist(world,{name=c.name,look=c.look,sex=c.sex,background=c.background,side="party",location=id,x=cx,y=cy,facing=1.6},c.kit)]
    p.side,p.captive,p.deed,p.meal,p.tired = "folk",true,c.deed,nil,nil
    p.health = P.maxHealth(p)*0.6
  end
end

--- Whoever is left of the garrison of another floor comes when their king calls. They arrive by the stairs.
--- Nobody appears from nothing: a floor that was cleared sends no one. Returns their IDs.
function W.answer(world,most)
  local from = W.places[world.active].garrison
  local place,ids = world.locations[world.active],{}
  if not from or not world.locations[from] or not place.features.up then return ids end   -- nobody comes from a floor long left behind
  local list = {}
  for id,p in pairs(world.people) do
    if p.side == "foe" and p.location == from and p.state == "up" and p.home and D.roles[p.role].wits >= 2 then list[#list+1] = id end
  end
  table.sort(list)
  for _,id in ipairs(list) do
    local ok,x,y = pcall(arrival,world,world.active,place.features.up)
    if #ids >= most or not ok then break end
    local p = world.people[id]
    p.location,p.x,p.y,p.targetx,p.targety,p.home,p.beat,p.stance = world.active,x,y,x,y,{x=x,y=y},nil,nil
    ids[#ids+1] = id
  end
  return ids
end

--- Add the surroundings of a point to the explored map of a floor, as if someone had drawn it there.
function W.sketch(world,location,x,y,radius)
  local place = world.locations[location]
  if not place or not place.cells then return end
  local rows,size = world.known[location] or {},#place.cells
  for row=1,size do
    local text = {}
    for col=1,size do
      local near = ((col-0.5)*G.cell-x)^2+((row-0.5)*G.cell-y)^2 <= radius^2
      text[col] = (near or rows[row] and rows[row]:byte(col) == 49) and "1" or "0"
    end
    rows[row] = table.concat(text)
  end
  world.known[location] = rows
end
-- What somebody told the party, put on the maps of the floors that exist already.
local tips = {carter={{"mm:blackroot_2","store",230},{"mm:blackroot_5","side_wall",150}}}
local function mark(world,only)
  for key in pairs(world.tips) do
    for _,t in ipairs(tips[key]) do
      local place = world.locations[t[1]]
      local f = place and (not only or t[1] == only) and place.features[t[2]]
      if f then
        W.sketch(world,t[1],f.x,f.y,t[3])
        if f.seen == false then f.seen = true end
      end
    end
  end
end
function W.tip(world,key) world.tips[key] = true mark(world) end
Y.tip = W.tip

--- Goods that somebody else wanted back were opened.
function W.opened(world,def)
  if def == "mm:crate" then local r = deeds().record(world,"mm:shipment") r.opened = r.opened+1 end
end

--- Read what a lost company had drawn. The notes are used up. Returns what to say, or nil.
function W.study(world,body)
  local p = world.people[body]
  if not p or not p.notes then return end
  local deep = {}
  for id,rows in pairs(p.notes) do if H.depth(id) then deep[id] = rows end end
  for id in pairs(deep) do p.notes[id] = nil end
  for id,rows in pairs(p.notes) do
    local mine = world.known[id]
    for i,row in ipairs(mine or {}) do
      local text = {}
      for col=1,#row do text[col] = (row:byte(col) == 49 or rows[i]:byte(col) == 49) and "1" or "0" end
      rows[i] = table.concat(text)
    end
    world.known[id] = rows
  end
  p.notes = nil
  for id,rows in pairs(deep) do depths().learn(world,id,rows) end
  local learned = Y.recover(world,p)
  for _,place in pairs(world.locations) do reshape(place) end   -- traps they knew of
  W.reward(world,30)
  return "You recovered the " .. (learned and "maps and notes" or "maps") .. " of " .. p.name .. "'s party and added them to your own"
end

--- One more inhabitant of a level, as if they had been living there. For reinforcements from outside and tests.
function W.recruit(world,role,location,x,y,group)
  return enlist(world,{name=D.roles[role].title,role=role,side="foe",location=location,x=x,y=y,home={x=x,y=y},band=group},role)
end

-- What a share of someone's belongings is worth to a looter.
local function worth(t) return I.def(t).value*(t.count or 1)/math.max(0.3,D.items[t.def].weight*(t.count or 1)) end

--- An inhabitant helps themselves to a body or to things on the ground nearby. They carry no more than leaves
--- them quick, and put on what is better than their own. The items stay the same records, so the party can get
--- every one of them back. Returns the titles taken.
function W.scavenge(world,id,body,x,y)
  local p = world.people[id]
  local list,titles = {},{}
  for item,t in pairs(world.items) do
    local mine = body and t.holder == body
      or not body and t.location == p.location and (t.x-x)^2+(t.y-y)^2 <= 60^2
    if mine and D.items[t.def].value > 0 then list[#list+1] = item end
  end
  table.sort(list,function(a,b)
    local one,two = worth(world.items[a]),worth(world.items[b])
    return one > two or one == two and a < b
  end)
  if body and world.people[body].coins > 0 then titles[1] = world.people[body].coins .. " coins" end
  if body then p.coins,world.people[body].coins = p.coins+world.people[body].coins,0 end
  for _,item in ipairs(list) do
    local t = world.items[item]
    if t and I.load(world,id)+I.weight(t) <= I.capacity(p)*0.65 then
      titles[#titles+1] = W.title(t)
      if not t.count and (not body or world.people[body].side == "party") then t.lost = true end   -- until the company has it back
      item = I.move(world,item,{holder=id})
      t = world.items[item]
      local def = t and I.def(t)
      if def and def.slot and not def.range then
        local slot = I.home(def,1)
        local worn = I.kit(world,id).worn
        local old = worn[slot] and I.def(world.items[worn[slot]])
        -- Nobody gives up a bow, or a shield for a two-handed weapon.
        if (not old or not old.range and def.value > old.value) and not (def.hands == 2 and worn.off1) then pcall(I.equip,world,id,item,slot) end
      end
    end
  end
  return titles
end

-- Inhabitants of a level who are on their feet, and dead adventurers there.
local function left(world,location)
  local survivors,dead = {},{}
  for id,p in pairs(world.people) do
    if p.location == location then
      if p.side == "foe" and p.state == "up" and not p.owner then survivors[#survivors+1] = id
      elseif p.side == "party" and p.state == "dead" then dead[#dead+1] = id end
    end
  end
  table.sort(survivors) table.sort(dead)
  return survivors,dead
end
--- Inhabitants recover from their wounds, and their casters rest, when nobody disturbs them.
function W.recover(world,location,minutes)
  for _,id in ipairs((left(world,location))) do
    local p = world.people[id]
    p.health = math.min(P.maxHealth(p),p.health+P.maxHealth(p)*minutes/480)
    P.dream(p,minutes)
  end
end
--- They go home and strip the dead of the last party. A camp at (x, y) guards the bodies around it.
function W.disperse(world,location,x,y)
  local survivors,dead = left(world,location)
  for _,id in ipairs(survivors) do
    local p = world.people[id]
    if p.home then
      p.x,p.y = G.settle(W.grid(world.locations[location]),p.home.x,p.home.y)
      p.targetx,p.targety = p.x,p.y
    end
  end
  for _,id in ipairs(survivors) do   -- whoever lives here does not sit in the dark for long
    if D.roles[world.people[id].role].wits >= 2 then
      local lit = false
      for _,f in pairs(world.locations[location].features) do if f.kind == "torch" and f.out then f.out,lit = nil,true end end
      if lit then reshape(world.locations[location]) end
      break
    end
  end
  for _,body in ipairs(dead) do
    local best,far
    local guarded = x and (world.people[body].x-x)^2+(world.people[body].y-y)^2 < 400^2
    for _,id in ipairs(guarded and {} or survivors) do
      local p,b = world.people[id],world.people[body]
      local d = (p.home.x-b.x)^2+(p.home.y-b.y)^2
      if D.roles[p.role].wits >= 2 and I.load(world,id) < I.capacity(p)*0.6 and (not best or d < far) then best,far = id,d end
    end
    if best then W.scavenge(world,best,body) end
  end
end
-- Someone who lost the rest of their group joins the closest other group of their side.
local function regroup(world,location)
  local bands,survivors = {},left(world,location)
  for _,p in pairs(world.people) do
    if p.side == "foe" and p.location == location and p.band then
      local b = bands[p.band] or {size=0,up=0}
      bands[p.band] = b
      b.size,b.up = b.size+1,b.up+(p.state == "up" and 1 or 0)
    end
  end
  for _,id in ipairs(survivors) do
    local p = world.people[id]
    local b = bands[p.band]
    if p.home and not p.boss and b.up == 1 and b.size > 1 and D.roles[p.role].wits >= 1 then
      local best,far
      for _,other in ipairs(survivors) do
        local o = world.people[other]
        if other ~= id and o.home and o.band ~= p.band and D.roles[o.role].side == D.roles[p.role].side then
          local d = (o.home.x-p.home.x)^2+(o.home.y-p.home.y)^2
          if not best or d < far then best,far = o,d end
        end
      end
      if best then
        local x,y = G.settle(W.grid(world.locations[location]),best.home.x+36,best.home.y+14)
        b.up,p.band,p.home,p.beat = 0,best.band,{x=x,y=y},nil
        bands[p.band].size,bands[p.band].up = bands[p.band].size+1,bands[p.band].up+1
        if p.stance == "patrol" then p.stance = nil end
      end
    end
  end
end
-- What the inhabitants did while nobody was there.
local function aftermath(world,location,minutes)
  W.recover(world,location,minutes)
  if minutes >= 120 then regroup(world,location) end
  if minutes >= 10 then W.disperse(world,location) end
end

-- A walk takes time that an open wound does not have.
local function drain(world,id,minutes)
  local p = world.people[id]
  local venom,blood = p.state == "up" and P.sicken(world,id,minutes/W.pace,{}) or 0,0
  for i=#p.wounds,1,-1 do
    local w = p.wounds[i]
    if w.kind == "bleeding" then
      blood = blood+math.min(w.left,minutes)*w.severity*0.35
      table.remove(p.wounds,i)
    end
  end
  if p.state == "up" then p.health = math.max(1,p.health-math.max(venom,blood)) end   -- nobody dies between two floors
end
-- They come down the same stairs a moment later and remember where they belong. Nobody follows into the camp.
local function chase(world,ids,from,far,minutes)
  local came = {}
  for _,id in ipairs(ids) do
    local ok,x,y = pcall(arrival,world,world.active,far)
    if not ok then break end
    local p = world.people[id]
    local home = p.home or {x=p.x,y=p.y}
    if p.den and p.den.location == world.active then home,p.den = {x=p.den.x,y=p.den.y},nil
    else
      p.den = p.den or {location=from,x=home.x,y=home.y}
      home = {x=x,y=y}
    end
    p.location,p.x,p.y,p.targetx,p.targety,p.home,p.beat,p.stance = world.active,x,y,x,y,home,nil,nil
    drain(world,id,minutes)
    P.pass(world,id,minutes/W.pace)
    came[#came+1] = id
  end
  return came
end

--- Who would carry each stable casualty through stairs at (x, y): those who already do, and then the strongest with free
--- hands. Returns the bearer for each casualty who has one.
function W.bearers(world,x,y)
  local free,list = {},{}
  for _,id in ipairs(W.party(world,true)) do
    local p = world.people[id]
    if p.carries then list[p.carries] = id
    elseif (p.x-x)^2+(p.y-y)^2 <= 240^2 then free[#free+1] = id end
  end
  local spare = {}
  for i,id in ipairs(free) do spare[id] = I.capacity(world.people[id])-I.load(world,id) free[id] = i end
  table.sort(free,function(a,b) if spare[a] ~= spare[b] then return spare[a] > spare[b] end return free[a] < free[b] end)
  for _,id in ipairs(W.party(world)) do
    if world.people[id].state == "down" and world.people[id].stable and not list[id] then list[id] = table.remove(free,1) end
  end
  return list
end

--- Moves the whole party through stairs. Somebody with free hands carries each stable casualty. Call with a copy: an error can leave it half changed. hunters: those on
--- their heels, see B:hunters. stop: the floor, for the shaft at the camp. Returns what to say and who came after them.
function W.travel(world,id,by,hunters,stop)
  local place = world.locations[world.active]
  local person = world.people[by or world.leader]
  local stairs = place.features[id]
  need(stairs and stairs.kind == "stairs","This does not lead anywhere")
  need(not stairs.sealed,stairs.lift and "The shaft stays locked until you kill the floor boss" or stairs.shaft and "The shaft is locked. Kill a floor boss in Hollowdeep to open it" or "This gate is barred from the other side")
  need((stairs.x-person.x)^2+(stairs.y-person.y)^2 <= W.reach^2,"Move closer to use this")
  if stairs.shaft then
    local ride = depths().ride(world,stop or world.lifts[1])
    ride.x,ride.y,stairs = stairs.x,stairs.y,ride
  end
  local party,bearers = W.party(world),W.bearers(world,stairs.x,stairs.y)
  for _,member in ipairs(party) do
    local p = world.people[member]
    need(p.state == "up" or p.stable,"%s cannot travel. Treat them first",p.name)
    need((p.x-stairs.x)^2+(p.y-stairs.y)^2 <= 240^2,"%s is too far away to follow",p.name)
    need(p.state == "up" or bearers[member],"Nobody is free to carry %s",p.name)
  end
  for _,member in ipairs(party) do   -- only now, when nothing is in the way any more
    if bearers[member] and world.people[bearers[member]].carries ~= member then P.lift(world,bearers[member],member) end
  end
  local new = not world.locations[stairs.to] and not world.folded[stairs.to]
  local far = ensure(world,stairs.to).features[stairs.arrive]
  need(far and far.kind == "stairs","The route has no far side")
  local from,everyone = world.active,{}
  for _,member in ipairs(party) do everyone[#everyone+1] = member camp().quit(world,member) end
  for _,member in ipairs(W.called(world)) do everyone[#everyone+1] = member end
  for _,member in ipairs(everyone) do
    local p = world.people[member]
    local x,y = arrival(world,stairs.to,far)
    p.location,p.x,p.y,p.targetx,p.targety = stairs.to,x,y,x,y
    local floor = tonumber(stairs.to:match("blackroot_(%d+)$")) or H.depth(stairs.to)
    if p.past and floor and floor > (tonumber((p.past.deep or ""):match("%d+$")) or 0)   -- of either dungeon
      then p.past.deep = stairs.to end
    local mending = P.mendingTime(p,stairs.minutes/W.pace)
    drain(world,member,stairs.minutes)
    P.pass(world,member,stairs.minutes/W.pace)
    if not hunters or #hunters == 0 then P.mend(world,member,mending) end
  end
  for _,member in ipairs(party) do   -- the carried arrive on a back, and may be close to waking
    local p = world.people[member]
    local on = P.bearer(world,member)
    if on then
      p.x,p.y,p.targetx,p.targety = world.people[on].x,world.people[on].y,world.people[on].x,world.people[on].y
      p.waking = math.max(4,p.waking-stairs.minutes/W.pace)
    end
  end
  if new then W.reward(world,20) mark(world,stairs.to) end   -- a place nobody here had seen
  if far.sealed then   -- the way out of the depths, open from now on
    far.sealed = nil
    world.escaped = world.escaped or {clock=world.clock,company=world.company}
    W.reward(world,100)
  end
  place.left = world.clock
  world.clock,world.active = world.clock+stairs.minutes,stairs.to
  local events = {}
  camp().live(world,stairs.minutes,events)
  W.sweep(world)
  if stairs.to == "mm:town" then town().tide(world) wild().tide(world) end
  -- Those left behind lived through the time in between.
  local there = world.locations[stairs.to]
  local passed = there.left and math.min(600,world.clock-there.left) or 0
  for other,p in pairs(world.people) do
    if p.side == "foe" and p.location == stairs.to then
      for _=1,passed do P.tick(world,other,1/W.pace,1,{}) end
    end
  end
  if there.left then aftermath(world,stairs.to,world.clock-there.left) end
  if stairs.to == "mm:town" then wild().turn(world) end
  local others = H.depth(stairs.to) and depths().restock(world,stairs.to)
  populate(world,stairs.to,person.x,person.y)
  if W.rules.town and not H.depth(stairs.to) and W.places[stairs.to].ore ~= false then camp().prospect(world,stairs.to,stream(world,600+W.places[stairs.to].stream),person.x,person.y) end
  local came = stairs.to ~= "mm:town" and chase(world,hunters or {},from,far,stairs.minutes) or {}
  disband(world,from)
  depths().tidy(world)
  local said = deeds().arrive(world)
  if others then said = (said and said .. ". " or "") .. "New enemies have moved in since your last visit" end
  for _,e in ipairs(events) do
    if e.type == "strained" then
      said = (said and said .. ". " or "") .. world.people[e.id].name .. " is too tired to keep " .. D.abilities[e.ability].title .. " active"
    end
  end
  return said,came
end

--- The whole party stands in another place at once, for development only. With a seed that place is built anew and
--- everybody and everything of the old one is gone, except the party itself.
function W.jump(world,id,seed)
  if seed then
    for who,p in pairs(world.people) do
      if p.location == id and (p.side == "foe" or p.side == "folk" and id ~= "mm:town") then
        for item,t in pairs(world.items) do if t.holder == who then world.items[item] = nil end end
        world.people[who] = nil
      end
    end
    if id ~= "mm:town" then
      for item,t in pairs(world.items) do if t.location == id then world.items[item] = nil end end
      depths().reseed(world)
      world.locations[id],world.folded[id],world.known[id],world.notes[id],world.seed = nil,nil,nil,nil,seed
    end
  end
  local place = ensure(world,id)
  local near = place.features.up or place.features.cavern
  local list = W.party(world)
  for _,member in ipairs(W.called(world)) do list[#list+1] = member end
  for _,member in ipairs(list) do
    camp().quit(world,member)
    local p = world.people[member]
    p.location = nil   -- nobody is in their own way
    p.x,p.y = arrival(world,id,near)
    p.location,p.targetx,p.targety = id,p.x,p.y
  end
  for _,p in pairs(world.people) do   -- the dead of the party lie where the new floor has room
    if p.location == id then p.x,p.y = G.settle(W.grid(place),p.x,p.y) p.targetx,p.targety = p.x,p.y end
  end
  world.locations[world.active].left = world.clock
  world.active = id
  if id ~= "mm:town" then populate(world,id,near.x,near.y) end
  if W.rules.town and not H.depth(id) and W.places[id].ore ~= false then camp().prospect(world,id,stream(world,600+W.places[id].stream),near.x,near.y) end
end

local function number(v,low,high,what)
  need(type(v) == "number" and v >= low and v <= high,"Invalid %s",what)
end

-- Stored geometry must be complete before anything builds a grid from it.
local function checkGeometry(place,id)
  local n = place.size/G.cell
  need(n == math.floor(n),"Invalid size in %s",id)
  if place.cells then
    need(type(place.cells) == "table" and #place.cells == n,"Invalid walls in %s",id)
    for _,row in ipairs(place.cells) do
      need(type(row) == "string" and #row == n and not row:find("[^#%.]"),"Invalid walls in %s",id)
    end
  end
  local river = place.river
  if river then
    need(type(river) == "table" and type(river.x) == "table" and type(river.crossings) == "table","Invalid river in %s",id)
    number(river.step,16,1024,"river")
    number(river.half,16,1024,"river")
    need(#river.x == place.size/river.step+1,"Invalid river in %s",id)
    for _,x in ipairs(river.x) do number(x,0,place.size,"river") end
    for _,c in ipairs(river.crossings) do
      need(c.kind == "bridge" or c.kind == "ford","Invalid crossing in %s",id)
      number(c.y,0,place.size,"crossing")
      number(c.half,G.cell,1024,"crossing")
    end
  end
end

--- Raises a readable error unless every reference and ownership rule holds.
function W.check(world)
  need(type(world) == "table" and type(world.people) == "table" and type(world.items) == "table"
    and type(world.locations) == "table","Invalid world record")
  number(world.seed,1,2^31-1,"seed")
  number(world.clock,0,1e12,"calendar")
  number(world.nextId,1,1e12,"ID counter")
  need(world.format == 18,"Unsupported world format %s",tostring(world.format))
  number(world.dice,1,2147483646,"dice")
  number(world.company,1,1e9,"company")
  need(type(world.fallen) == "table" and type(world.tips) == "table","Invalid history")
  for _,f in ipairs(world.fallen) do
    number(f.clock,0,world.clock,"history")
    need(W.places[f.place] and type(f.leader) == "string" and type(f.names) == "table","Invalid history")
  end
  for key in pairs(world.tips) do need(tips[key],"Invalid history") end
  if world.unrest then
    -- Sky.untilHour skips a stop less than an hour away and rounds up to five minutes.
    number(world.unrest.minutes,1,1500,"rest") number(world.unrest.clock,0,world.clock,"rest")
    need(world.locations[world.unrest.location],"Invalid rest")
  end
  if world.escaped then number(world.escaped.clock,0,world.clock,"history") end
  need(type(world.formation) == "table" and Ranks.known[world.formation.shape] and D.strict[world.formation.strict],"Invalid formation")
  number(world.formation.spacing,Ranks.least,Ranks.most,"formation")
  need(Rules.valid(world.rules),"Invalid world rules")
  need(type(world.name) == "string" and world.name:find("%S") and #world.name <= 40,"Invalid world name")
  local function identity(id,kind)
    local n = tonumber(type(id) == "string" and id:match("^" .. kind .. ":(%d+)$"))
    need(n and n < world.nextId,"Invalid %s ID %s",kind,tostring(id))
  end
  local function position(t,what)
    local place = need(world.locations[t.location] or world.folded[t.location] and W.places[t.location],"%s is in an unknown location",what)
    number(t.x,0,place.size,what .. " position")
    number(t.y,0,place.size,what .. " position")
    return place
  end
  for id,place in pairs(world.locations) do
    need(W.places[id],"Missing location definition %s",tostring(id))
    -- Version 1 levels are open ground. They stay exactly as visited.
    need(place.generator == 1 or place.generator == 2 or (place.generator == 3 or place.generator == 4) and H.depth(id),"Unsupported layout version in %s",id)
    number(place.size,1024,65536,"location size")
    need(type(place.features) == "table","Invalid layout in %s",id)
    if place.left then number(place.left,0,world.clock,"departure from " .. id) end
    checkGeometry(place,id)
    if place.wild then wild().check(place,number,need) end
    for name,f in pairs(place.features) do
      local what = id .. " " .. tostring(name)
      number(f.x,0,place.size,what)
      number(f.y,0,place.size,what)
      if f.w or f.h then
        number(f.w,G.cell,1024,what)
        number(f.h,G.cell,1024,what)
      end
      if f.kind == "stairs" then
        need(W.places[f.to],"Missing location definition %s",tostring(f.to))
        need(type(f.arrive) == "string" and type(f.label) == "string","Invalid %s",what)
        local other = world.locations[f.to]
        if f.shaft or f.lift then
          local there = world.locations["mm:town"].features.shaft
          need(f.shaft and id == "mm:town" or f.lift and f.lift == H.depth(id) and f.to == "mm:town" and there and there.shaft,"Broken route at %s",what)
        elseif other then
          local back = other.features[f.arrive]
          need(back and back.kind == "stairs" and back.to == id and back.arrive == name,
            "Broken route at %s",what)
        end
        number(f.minutes,0,1e6,what)
        need(f.sealed == nil or f.sealed == true,"Invalid %s",what)
      elseif f.kind == "chest" then
        need(type(f.opened) == "boolean","Invalid %s",what)
        number(f.coins,0,1e9,what)
        for _,t in ipairs(f.holds or {}) do need(D.items[t.def] and (not t.grade or D.grades[t.grade]) and not D.items[t.def].unique,"Invalid goods in %s",what) number(t.count or 1,1,1e6,what) end
      elseif f.kind == "door" then
        need(type(f.open) == "boolean" and f.w,"Invalid %s",what)
        if f.locked then
          need(not f.open and not f.broken and (f.barred and f.bar or type(f.lock) == "table" and D.items[f.lock.key]),"Invalid lock at %s",what)
        end
        need(f.wedged == nil or f.wedged == true and not f.open and not f.locked and not f.broken,"Invalid %s",what)
        if f.lock then number(f.lock.hard,0,100,what) end
      elseif f.kind == "trap" then
        need(D.traps[f.def] and f.w and type(f.armed) == "boolean" and type(f.seen) == "boolean" and (f.loose == nil or f.loose == true and not f.armed),"Invalid %s",what)
      elseif f.kind == "site" then site().check(f,number,need,what)
      elseif f.kind == "prop" then need(type(f.def) == "string" and not f.w,"Invalid %s",what)
      elseif f.kind == "torch" then
        number(f.radius,G.cell,1024,what)
        need(f.out == nil or f.out == true,"Invalid %s",what)
      elseif f.kind == "tent" then need(f.w and D.folk[f.trade],"Invalid %s",what)
      elseif f.kind == "node" then
        need(D.nodes[f.def] and D.items[f.def],"Missing definition of %s",what)
        number(f.full,1,1000,what) number(f.left,0,f.full,what) number(f.done,0,1,what)
        if f.since then number(f.since,0,world.clock,what) end
      elseif f.kind == "fire" then need(not f.w,"Invalid %s",what)
      else
        need(f.kind == "rubble" and type(f.cleared) == "boolean" and (f.seen == nil or type(f.seen) == "boolean"),"Invalid %s",what)
      end
    end
  end
  local function explored(known)
    need(type(known) == "table","Invalid exploration record")
    for id,rows in pairs(known) do
      local place = world.locations[id]
      if type(rows) == "string" and known ~= world.known then need(H.depth(id) and (place or world.folded[id]) and depths().sketched(rows),"Invalid exploration of %s",id)
      else
      need(place,"Exploration of an unknown location")
      need(place.cells and type(rows) == "table" and #rows == #place.cells,"Invalid exploration of %s",id)
      for _,row in ipairs(rows) do
        need(type(row) == "string" and #row == #place.cells and not row:find("[^01]"),"Invalid exploration of %s",id)
      end
      end
    end
  end
  explored(world.known)
  local carried = {}
  for id,p in pairs(world.people) do
    identity(id,"person")
    if p.papers and p.papers.tips then
      need(type(p.papers.tips) == "table","Invalid tips")
      for key in pairs(p.papers.tips) do need(tips[key],"Invalid tip") end
    end
    need(type(p.name) == "string" and p.name:match("^%a[%a ]*$"),"Invalid name for %s",id)
    need(type(p.look) == "string" and p.look:match("^[%w_]+$"),"Invalid look for %s",id)
    need(p.side == "party" or p.side == "foe" or p.side == "folk","Invalid side for %s",id)
    if p.side == "folk" then
      local places = (p.trade and 1 or 0)+(p.hire and 1 or 0)+(p.captive and 1 or 0)+(p.rescued and 1 or 0)+(p.patient and 1 or 0)
      need(places == 1 and p.state == "up","%s has no place here",p.name)
      if p.trade then need(D.folk[p.trade],"Missing trade definition %s",tostring(p.trade)) end
      if p.hire then number(p.hire,1,1e6,"fee") end
      if p.captive then need(D.deeds[p.deed],"Missing task definition %s",tostring(p.deed)) end
      if p.rescued then need(D.deeds[p.rescued],"Missing task definition %s",tostring(p.rescued)) end
      if p.patient then
        need(type(p.patient) == "table" and p.location == "mm:town" and type(p.past) == "table","%s has no bed here",p.name)
        number(p.patient.since,0,world.clock,"stay") number(p.patient.at,p.patient.since,world.clock,"stay")
        number(p.tired,0,P.wearyMost,"fatigue")
      end
    else need(not p.trade and not p.hire and not p.captive and not p.rescued and not p.patient,"Invalid occupation of %s",id) end
    if p.side ~= "foe" and not p.owner then
      need(D.races[p.race],"Missing race definition %s",tostring(p.race))
      need(p.sex == "woman" or p.sex == "man","Invalid sex of %s",id)
      number(p.age,16,2000,"age")
      need(D.backgrounds[p.background],"Missing background definition %s",tostring(p.background))
      need(type(p.traits) == "table","Invalid traits of %s",id)
      local seen = {}
      for _,trait in ipairs(p.traits) do
        need(D.traits[trait] and not seen[trait],"Missing trait definition %s",tostring(trait))
        seen[trait] = true
      end
    end
    local o = p.orders
    if o then
      need(type(o) == "table" and (p.side == "party" or p.patient) and not p.owner,"Invalid orders of %s",id)
      need((o.stance == nil or D.stances[o.stance]) and (o.rank == nil or Ranks.wished[o.rank]),"Invalid orders of %s",id)
      local aims = o.target == nil
      for _,t in ipairs(D.targets) do aims = aims or t[1] == o.target end
      need(aims,"Invalid orders of %s",id)
      for _,flag in ipairs({"hold","quiet","line","back","sneak","dark"}) do need(o[flag] == nil or o[flag] == true,"Invalid orders of %s",id) end
      if o.retreat then number(o.retreat,0,1,"orders of " .. id) end
      if o.face then number(o.face,-1e6,1e6,"orders of " .. id) end
      if o.turn then number(o.turn,-1e6,1e6,"orders of " .. id) end
      if o.spot then need(type(o.spot) == "table","Invalid orders of %s",id) for i=1,2 do number(o.spot[i],-2*Ranks.far,2*Ranks.far,"orders of " .. id) end end
      for _,with in ipairs({o.with or false,o.follow or false}) do
        need(not with or with ~= id and world.people[with] and not world.people[with].owner,"Invalid orders of %s",id)
      end
    end
    if p.place then need(p.side == "party" and not p.owner,"Invalid place of %s",id) number(p.place,1,1e6,"place of " .. id) end
    if p.past then
      for _,key in ipairs({"slain","falls","treated"}) do number(p.past[key],0,1e9,"history of " .. id) end
      if p.past.since then number(p.past.since,0,world.clock,"history of " .. id) end
      need((p.past.deep == nil or W.places[p.past.deep]) and (p.past.boss == nil or type(p.past.boss) == "string") and type(p.past.levels) == "table","Invalid history of %s",id)
      for _,l in ipairs(p.past.levels) do
        need(D.classes[l.class],"Missing class definition %s",tostring(l.class))
        number(l.level,1,1000,"history of " .. id) number(l.at,0,world.clock,"history of " .. id)
      end
    else need(p.side ~= "party" or p.owner,"Missing history of %s",id) end
    if p.guest then need(p.side == "party" and D.deeds[p.guest],"Invalid guest %s",id) end
    if p.notes then explored(p.notes) end
    if p.side == "party" and not p.owner then
      number(p.tired,0,P.wearyMost,"fatigue")
      if p.meal then number(p.meal,0,1e12,"meal") end
      if p.job and not p.job.node then craft().check(world,id)
      elseif p.job then
        local node = need(world.locations[p.location],"%s is nowhere",id).features[p.job.node]
        need(node and node.kind == "node","%s works nowhere",p.name)
        number(p.job.count,1,1000,"work") number(p.job.done,0,1,"work")
      end
    end
    if p.prize then craft().checkPrize(world,id) end
    need(type(p.attributes) == "table" and type(p.wounds) == "table","Invalid character %s",id)
    for _,name in ipairs(D.attributes) do number(p.attributes[name],1,40,id .. " " .. name) end
    if p.species then need(D.species[p.species],"Missing species definition %s",tostring(p.species)) end
    if p.natural then need(D.naturals[p.natural],"Missing natural weapon %s",tostring(p.natural)) end
    Q.check(world,id)
    if p.side == "foe" and not p.owner then
      need(D.roles[p.role],"Missing role definition %s",tostring(p.role))
      number(p.nerve,-100,200,"nerve")
      need(type(p.band) == "string","%s belongs to no group",id)
      need(p.stance == nil or p.stance == "sleep" or p.stance == "patrol","Invalid stance of %s",id)
      need(type(p.home) == "table","%s has no home",id)
      for _,spot in ipairs({p.home,p.beat}) do
        number(spot.x,0,world.locations[p.location].size,"home of " .. id)
        number(spot.y,0,world.locations[p.location].size,"home of " .. id)
      end
      need(p.boss == nil or type(p.boss) == "table","Invalid command of %s",id)
      if p.den then
        local den = need(world.locations[p.den.location],"%s belongs nowhere",id)
        number(p.den.x,0,den.size,"home of " .. id) number(p.den.y,0,den.size,"home of " .. id)
      end
    end
    number(p.mana,0,P.maxMana(p)+1e-6,"mana")
    number(p.health,0,P.maxHealth(p)+1e-6,"health")
    number(p.stamina,0,P.maxStamina(p)+1e-6,"stamina")
    number(p.facing,-1e6,1e6,"facing")
    need((p.state == "up") == (p.health > 0),"Health and condition of %s disagree",id)
    if p.state == "down" then number(p.stable and p.waking or p.dying,0,1e6,"condition of " .. id)
    elseif p.state == "dead" then need(type(p.death) == "table" and type(p.death.cause) == "string","Missing cause of death for %s",id)
    else need(p.state == "up","Invalid condition of %s",id) end
    for _,w in ipairs(p.wounds) do
      need((w.kind == "bleeding" or w.kind == "fracture" or w.kind == "concussion") and P.part[w.region],"Invalid wound on %s",id)
      number(w.severity,1,3,"wound")
      if w.kind == "bleeding" then number(w.left,0,1e6,"wound") end
      if w.mend then number(w.mend,0,1e6,"wound") end
    end
    if p.poison then
      need(type(p.poison) == "table" and p.state ~= "dead" and p.poison.dose%1 == 0,"Invalid poison in %s",id)
      number(p.poison.dose,1,P.venom.most,"poison") number(p.poison.left,0,1e6,"poison") number(p.poison.turn,0,1e6,"poison")
      need(p.poison.by == nil or type(p.poison.by) == "string","Invalid poison in %s",id)
    end
    if p.carries then
      local o = need(world.people[p.carries],"%s carries nobody",id)
      need(p.side == "party" and not p.owner and p.state == "up" and o.side == "party" and not o.owner and o.state == "down" and o.stable
        and o.location == p.location and not carried[p.carries],"%s cannot carry %s",id,tostring(p.carries))
      carried[p.carries] = true
    end
    if p.sips then
      need(type(p.sips) == "table","Invalid habits of %s",id)
      for def,on in pairs(p.sips) do need(on == true and D.items[def] and D.items[def].drink,"Invalid habits of %s",id) end
    end
    number(p.coins,0,1e12,"coins")
    need((p.set == 1 or p.set == 2) and (p.pin == nil or p.pin == 1 or p.pin == 2),"Invalid weapon set for %s",id)
    local place = position(p,id)
    number(p.targetx,0,place.size,"destination")
    number(p.targety,0,place.size,"destination")
  end
  local leader = need(world.people[world.leader],"The expedition has no leader")
  need(leader.side == "party" and not leader.owner and leader.state ~= "dead","The expedition has no living leader")
  for _,id in ipairs(W.party(world)) do
    need(world.people[id].location == world.active,"%s is outside the active location",world.people[id].name)
  end
  if world.market then number(world.market.at,0,world.clock,"market") number(world.market.falls,0,1e6,"market") end
  local seen = {}
  for id,item in pairs(world.items) do
    identity(id,"item")
    local def = need(W.items[item.def],"Missing item definition %s",tostring(item.def))
    need(not (def.unique and seen[item.def]),"Duplicate %s",def.title)
    seen[item.def] = true
    if def.stack then number(item.count,1,1e6,def.title) else need(item.count == nil,"Invalid count of %s",def.title) end
    need((item.holder == nil) ~= (item.location == nil),"%s needs exactly one owner or position",def.title)
    if item.holder then need(world.people[item.holder],"%s has an unknown holder",def.title)
    else position(item,def.title) end
  end
  I.check(world)
  deeds().check(world)
  Y.check(world)
  depths().check(world)
  return world
end

function W.time(world)
  local minutes = math.floor(world.clock)
  return string.format("Day %d  %02d:%02d",math.floor(minutes/1440)+1,math.floor(minutes/60)%24,minutes%60)
end
return W
