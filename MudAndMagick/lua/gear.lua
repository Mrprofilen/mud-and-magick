-- Equipment: slots, weapon sets, stacks, weight and condition. An item is where its record says it is.
-- holder names the carrier. slot, if present, says how that carrier uses it. No host objects or drawing.
local D = require("includes/mud_and_magick/content")
local K = require("includes/mud_and_magick/nature")
local Q = require("includes/mud_and_magick/growth")
local I = {}

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end

I.slots = {"head","chest","hands","legs","feet","cloak","belt","amulet","ring1","ring2","trinket1","trinket2",
  "backpack","main1","off1","ammo1","main2","off2","ammo2","quick1","quick2","quick3","quick4"}
local known = {}
for _,slot in ipairs(I.slots) do known[slot] = slot:match("^%a+") end

function I.id(world,kind)
  local id = kind .. ":" .. world.nextId
  world.nextId = world.nextId+1
  return id
end
local function serial(id) return tonumber(id:match("%d+$")) end

--- Everything someone carries, oldest first.
function I.carried(world,id)
  local ids = {}
  for item,t in pairs(world.items) do if t.holder == id then ids[#ids+1] = item end end
  table.sort(ids,function(a,b) return serial(a) < serial(b) end)
  return ids
end

--- What an item is, the way it was made. See D.made.
function I.def(t) return D.made(t.def,t.grade) end

function I.fits(def,slot)
  local kind = known[slot]
  if not kind then return false end
  if kind == "main" then return def.slot == "weapon" end
  if kind == "off" then return def.slot == "shield" or def.slot == "weapon" and def.hands ~= 2 end
  if kind == "ammo" or kind == "quick" then return def.use == kind end
  return def.slot == kind
end

--- Where an item goes when nobody says otherwise.
function I.home(def,set)
  if def.slot == "weapon" then return "main" .. (set or 1) end
  if def.slot == "shield" then return "off" .. (set or 1) end
  if def.use == "ammo" then return "ammo" .. (set or 1) end
  if def.use == "quick" then return "quick1" end
  if def.slot == "ring" or def.slot == "trinket" then return def.slot .. "1" end
  return def.slot
end

-- ------------------------------------------------------------ condition
local wearing = {off=0,normal=1,harsh=4}   -- how fast things wear, a rule of the world
I.wearing = wearing
function I.condition(t)
  local left = 100-(t.wear or 0)
  return left <= 0 and "Broken" or left < 40 and "Damaged" or left < 75 and "Worn" or "Good",left
end
--- Share of its strength an item still has. Ordinary use shows no effect until it is really damaged.
local function left(world,t)
  if not t or not t.wear or world.rules.durability == "off" then return 1 end
  return t.wear >= 100 and 0.4 or t.wear > 60 and 0.8 or 1
end
--- How strong an item is against an ordinary one in good order: its condition times its workmanship.
function I.quality(world,t) return left(world,t)*(t and t.grade and D.grades[t.grade].power or 1) end
function I.strain(world,item,amount,events)
  local t,rate = item and world.items[item],wearing[world.rules.durability]
  if not t or t.count or rate == 0 or (t.wear or 0) >= 100 then return end
  t.wear = math.min(100,(t.wear or 0)+amount*rate*(t.grade and D.grades[t.grade].wear or 1))
  if t.wear >= 100 then
    events[#events+1] = {type="broken",id=t.holder,item=item,title=I.def(t).title}
  end
end

-- ------------------------------------------------------------ weight
-- Share of capacity, then walking pace and stamina recovery. Provisional.
I.bands = {{0.35,"Light",1,1},{0.65,"Normal",1,1},{0.85,"Burdened",0.9,0.85},{1.0,"Heavy",0.75,0.65},{1.3,"Overloaded",0.5,0.35}}
function I.weight(t) return D.items[t.def].weight*(t.count or 1) end
--- What someone can carry. Strength counts most. Broken bones and a ringing head take their share.
function I.capacity(p)
  local n = (10+2.4*p.attributes.STR+0.6*p.attributes.CON)*K.times(p,"load")
  for _,w in ipairs(p.wounds or {}) do
    if w.kind ~= "bleeding" then n = n*(w.splint and 0.93 or 0.86) end
  end
  return n
end
function I.load(world,id)
  local sum = 0
  for _,t in pairs(world.items) do if t.holder == id then sum = sum+I.weight(t) end end
  return sum
end
function I.band(p,load)
  local share = load/I.capacity(p)
  for _,b in ipairs(I.bands) do if share <= b[1]+1e-9 then return b end end
  return {share,"Immobilized",0.2,0}
end
function I.canCarry(world,id,extra)
  local p = world.people[id]
  return p.trade ~= nil or I.load(world,id)+extra <= I.capacity(p)*1.3+1e-9   -- a merchant has a store
end

-- ------------------------------------------------------------ what is in use
--- Whether someone never runs out of this. A rule of the world, for the company only.
function I.endless(world,id,def)
  return def == "mm:arrow" and world.rules.arrows == "endless" and world.people[id].side == "party"
end
--- Equipment in use. armour lists every piece that counts now, so only the shield of the active set.
function I.kit(world,id)
  local p = world.people[id]
  local kit = {natural=p.natural and D.naturals[p.natural],worn={},sets={{},{}},armour={},count={},stacks={},set=p.set or 1,load=0}
  for _,item in ipairs(I.carried(world,id)) do
    local t = world.items[item]
    local def = I.def(t)
    kit.load = kit.load+I.weight(t)
    if t.slot then
      kit.worn[t.slot] = item
      local kind,set = t.slot:match("^(%a+)([12])$")
      if kind == "main" or kind == "off" then
        local s = kit.sets[tonumber(set)]
        s[kind],s[kind .. "Def"] = item,def
      elseif def.cover or def.pace then kit.armour[#kit.armour+1] = {def=def,item=item,quality=I.quality(world,t)} end
    end
    if def.stack then kit.count[t.def],kit.stacks[t.def] = (kit.count[t.def] or 0)+t.count,item end
  end
  if I.endless(world,id,"mm:arrow") then kit.count["mm:arrow"] = 999 end
  local s = kit.sets[kit.set]
  if s.offDef and s.offDef.slot == "shield" then
    local quality = I.quality(world,world.items[s.off])
    kit.armour[#kit.armour+1] = {def=s.offDef,item=s.off,quality=quality}
    kit.shield,kit.shieldItem = s.offDef,s.off
    kit.block = (world.items[s.off].wear or 0) >= 100 and world.rules.durability ~= "off" and 0 or s.offDef.block*left(world,world.items[s.off])   -- its grade is in the block already
  end
  return kit
end

--- The families of everything in someone's sets and of their armour, for training and preferences.
function I.families(world,id)
  local list,kit = {},I.kit(world,id)
  for _,s in ipairs(kit.sets) do
    for _,def in ipairs({s.mainDef or false,s.offDef or false}) do
      if def then list[def.slot == "shield" and "shield" or def.family] = true end
    end
  end
  for _,piece in ipairs(kit.armour) do if piece.def.weighs then list[piece.def.weighs] = true end end
  return list
end

--- The weapons of one set: main definition and item, then an off-hand weapon and item if there is one.
function I.arms(kit,set)
  local s = kit.sets[set]
  local main,item = s.mainDef,s.main
  if not main or main.range and (kit.count[main.ammo] or 0) == 0 then main,item = kit.natural or D.fists,nil end
  if s.offDef and s.offDef.slot == "weapon" then return main,item,s.offDef,s.off end
  return main,item
end

-- What the player has noted about an item. mark: "fav" or "junk". lock: true. Both stay out of bulk sales, and a locked
-- item is neither sold nor dropped at all. Only junk is sold in bulk. Two stacks that become one keep the careful word:
-- locked if either was, junk only if both were.
I.marks = {fav=true,junk=true}
--- Put a mark on something the company has, or take it off again. what: "fav", "junk" or "lock". on: nil turns it over.
function I.mark(world,item,what,on)
  local t = need(world.items[item],"That item is gone")
  need(t.holder and world.people[t.holder].side == "party","That is not yours")
  if what == "lock" then
    if on == nil then on = not t.lock end
    t.lock = on or nil
    if on and t.mark == "junk" then t.mark = nil end
    return
  end
  if on == nil then on = t.mark ~= what end
  need(not (on and what == "junk" and t.slot),"%s is equipped",I.def(t).title)
  need(not (on and what == "junk" and t.lock),"Unlock %s before marking it as junk",I.def(t).title)
  if on then t.mark = what elseif t.mark == what then t.mark = nil end
end
--- Whoever leaves the company takes no notes along.
function I.unmark(world,id) for _,item in ipairs(I.carried(world,id)) do world.items[item].mark,world.items[item].lock = nil,nil end end
local function blend(t,other)
  t.lock = t.lock or other.lock
  if t.mark ~= other.mark then t.mark = (t.mark == "fav" or other.mark == "fav") and "fav" or nil end
end

-- Put one person's belongings in order: one stack of each kind, ammunition ready beside a weapon that uses
-- it, supplies at hand.
local function tidy(world,id)
  local first,worn = {},{}
  local ids = I.carried(world,id)
  for _,item in ipairs(ids) do   -- a stack in use absorbs the others
    local t = world.items[item]
    if D.items[t.def].stack and (not first[t.def] or t.slot and not world.items[first[t.def]].slot) then first[t.def] = item end
  end
  for _,item in ipairs(ids) do
    local t = world.items[item]
    if first[t.def] and first[t.def] ~= item then
      world.items[first[t.def]].count = world.items[first[t.def]].count+t.count
      blend(world.items[first[t.def]],t)
      world.items[item] = nil
    elseif t.slot then worn[t.slot] = item end
  end
  if world.people[id].trade then return end   -- goods for sale are not in use
  local function def(slot) return worn[slot] and D.items[world.items[worn[slot]].def] end
  for set=1,2 do
    local ammo,main = "ammo" .. set,def("main" .. set)
    if worn[ammo] and not (main and main.ammo == world.items[worn[ammo]].def) then
      world.items[worn[ammo]].slot,worn[ammo] = nil,nil
    end
  end
  for set=1,2 do
    local ammo,main = "ammo" .. set,def("main" .. set)
    local stack = main and main.ammo and first[main.ammo]
    if stack and not world.items[stack].slot then world.items[stack].slot,worn[ammo] = ammo,stack end
  end
  for kind,item in pairs(first) do
    if D.items[kind].use == "quick" and not world.items[item].slot then
      for n=1,4 do
        if not worn["quick" .. n] then world.items[item].slot,worn["quick" .. n] = "quick" .. n,item break end
      end
    end
  end
end
I.tidy = tidy

--- Start using an item that this person carries. Whatever was in the way goes into the pack.
function I.equip(world,id,item,slot)
  local t = need(world.items[item],"That item is gone")
  local def = I.def(t)
  need(t.holder == id,"%s is not carrying that",world.people[id].name)
  need(I.fits(def,slot),"%s does not fit in that slot",def.title)
  local worn = I.kit(world,id).worn
  local kind,set = slot:match("^(%a+)([12])$")
  if kind == "off" then
    local main = worn["main" .. set]
    local mainDef = main and main ~= item and I.def(world.items[main])
    need(not mainDef or mainDef.hands ~= 2,"%s needs both hands",mainDef and mainDef.title)
  end
  local displaced = {}
  local function clear(place)
    local other = worn[place]
    if other and other ~= item then world.items[other].slot = nil displaced[#displaced+1] = other end
  end
  clear(slot)
  if kind == "main" and def.hands == 2 then clear("off" .. set) end
  t.slot = slot
  if t.mark == "junk" then t.mark = nil end   -- it is of use after all
  tidy(world,id)
  return displaced
end

function I.unequip(world,id,item)
  local t = need(world.items[item],"That item is gone")
  need(t.holder == id and t.slot,"That item is not equipped")
  t.slot = nil
  if not t.count then tidy(world,id) end
end

--- Give someone a list of new items and put each to use. Array entries are single items, named keys counts.
function I.issue(world,id,list)
  for _,def in ipairs(list) do
    local item = I.id(world,"item")
    world.items[item] = {def=def,holder=id}
    local worn,slot = I.kit(world,id).worn,I.home(D.items[def],1)
    if worn[slot] and D.items[def].slot == "weapon" then slot = "main2" end
    if slot and not worn[slot] then I.equip(world,id,item,slot) end
  end
  if list.off then   -- a second weapon in the same set
    local item = I.id(world,"item")
    world.items[item] = {def=list.off,holder=id}
    I.equip(world,id,item,"off1")
  end
  local named = {}
  for def in pairs(list) do if type(def) == "string" and def ~= "off" then named[#named+1] = def end end
  table.sort(named)
  for _,def in ipairs(named) do world.items[I.id(world,"item")] = {def=def,holder=id,count=list[def]} end
  tidy(world,id)
end

--- How well a new item was made. from: one of D.makes. It has chance of its own that belongs to the item, so nothing else
--- in the world is decided differently for it. from may also be such a list itself, and random another source of chance.
function I.craft(world,item,from,random)
  local t = world.items[item]
  if t.grade or not D.gradable(D.items[t.def]) then return end
  local roll,makes = (random or Q.random(world,item,4000))(1000),type(from) == "table" and from or D.makes[from]
  for _,grade in ipairs(D.gradeOrder) do
    roll = roll-(makes[grade] or 0)
    if roll <= 0 then t.grade = grade return grade end
  end
end

--- Something new comes into the world in someone's pack. Returns nothing. The caller has judged the weight.
--- grade: how well it was made, nil for ordinary.
function I.give(world,id,def,count,grade)
  need(not grade or D.grades[grade] and D.gradable(D.items[def]),"There is no such %s",D.items[def].title:lower())
  if not D.items[def].stack then
    for _=1,count or 1 do world.items[I.id(world,"item")] = {def=def,grade=grade,holder=id} end
    return
  end
  world.items[I.id(world,"item")] = {def=def,holder=id,count=count or 1}
  tidy(world,id)
end

--- Hand over an item, or part of a stack, to a person or to the ground. Reach is the caller's business.
function I.move(world,item,to,count)
  local t = need(world.items[item],"That item is gone")
  local from = t.holder
  count = t.count and math.min(count or t.count,t.count) or nil
  need(not count or count >= 1,"Nothing to move")
  if to.holder then
    need(to.holder ~= from,"They are already carrying that")
    need(I.canCarry(world,to.holder,D.items[t.def].weight*(count or 1)),"%s cannot carry that much",world.people[to.holder].name)
  end
  if count and count < t.count then
    t.count = t.count-count
    item = I.id(world,"item")
    t = {def=t.def,count=count,mark=t.mark,lock=t.lock}
    world.items[item] = t
  end
  t.slot,t.holder,t.location,t.x,t.y = nil,to.holder,to.location,to.x,to.y
  if to.holder and world.people[to.holder].side ~= "party" then t.mark,t.lock = nil,nil end   -- notes of the company, not of the next owner
  if to.holder and world.people[to.holder].side == "party" then t.lost = nil end
  if from and world.people[from].state ~= "dead" then tidy(world,from) end
  if to.holder then tidy(world,to.holder) end
  return item
end

--- Raise a readable error unless this person's equipment is consistent.
function I.check(world)
  local worn = {}
  for item,t in pairs(world.items) do
    local def = D.items[t.def]
    need((t.mark == nil or I.marks[t.mark]) and (t.lock == nil or t.lock == true),"Invalid mark on %s",def.title)
    need(t.grade == nil or D.grades[t.grade] and D.gradable(def),"Invalid workmanship of %s",def.title)
    if t.wear then need(not def.stack and type(t.wear) == "number" and t.wear >= 0 and t.wear <= 100,"Invalid condition of %s",def.title) end
    if t.slot then
      need(t.holder,"%s is in use by nobody",def.title)
      need(type(t.slot) == "string" and I.fits(def,t.slot),"%s is in the wrong place",def.title)
      local mine = worn[t.holder] or {}
      worn[t.holder] = mine
      need(not mine[t.slot],"Two items in one place on %s",t.holder)
      mine[t.slot] = def
    end
  end
  for id,mine in pairs(worn) do
    for set=1,2 do
      local main = mine["main" .. set]
      need(not (main and main.hands == 2 and mine["off" .. set]),"%s has no hand free",id)
    end
  end
end
return I
