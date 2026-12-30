-- What happens to the floors of Hollowdeep in a world: they are built and lived in, others move in after some days, the
-- shaft opens, and old floors are put away so that a save does not grow with every floor. hollow.lua says what they are like.
-- A floor put away keeps what cannot be derived from the seed: changed doors, chests and traps, who is left alive, how
-- deep the ore is worked, the company's marks and a rough map. It comes back the moment somebody goes there.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local H = require("includes/mud_and_magick/hollow")
local W = require("includes/mud_and_magick/world")
local Y = require("includes/mud_and_magick/lore")
local X = require("includes/mud_and_magick/camp")
local I = require("includes/mud_and_magick/gear")
local P = require("includes/mud_and_magick/people")
-- away: minutes until others move in, or until a floor may be put away. full: this many floors stay complete anyway.
-- quiet: with no larger share than this left alive a floor counts as cleared.
local Z = {away=2*1440,full=6,quiet=0.25}
local newGenerator = love.math.newRandomGenerator
local floor,max = math.floor,math.max
local block = 4   -- cells along the side of one spot of a rough map

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end
local function stream(low,high) local rng = newGenerator(low,high) return function(n) return rng:random(1,n) end end

-- ------------------------------------------------------------ building
--- A floor as nobody has touched it, and what lies around on it. record: what is known of it already, for its seed.
function Z.build(world,id,record)
  local k = need(H.depth(id),"No such floor")
  local def,seed = H.place(k),record and record.seed or world.seed
  local plain = record and (record.generator or 3) < 4
  local features,items,extra = def.layout(stream(seed,def.stream),seed,plain)
  local place = {generator=plain and 3 or 4,size=def.size,features=features,seed=record and record.seed}
  for key,v in pairs(extra) do place[key] = v end
  if place.theme == "mine" then X.prospect(world,id,stream(seed,def.stream+990),features.up.x,features.up.y,place) end
  return place,items
end

-- ------------------------------------------------------------ inhabitants
--- The g-th lot moves in. The same floor of the same seed always gets the same people, whenever that is.
--- only: {[kin] = {x,y}}, to bring back just these at these places. at: where, if not on their own floor.
function Z.inhabit(world,id,g,only,at,room)
  local k = H.depth(id)
  local record = world.locations[id] or world.folded[id]
  local seed = record and record.seed or world.seed
  local base = Z.build(world,id,record)
  local random,grid = stream(seed,H.people(k,g)),W.grid(base)
  local up = base.features.up
  local n,far,queue = grid.n,G.flood(grid,G.settle(grid,up.x,up.y))
  local open,taken = {},{}
  for _,c in ipairs(queue) do
    local roomy = true
    for r=-2*n,2*n,n do for dx=-2,2 do if grid.solid[c+r+dx] then roomy = false end end end
    if roomy then open[#open+1] = c end
  end
  if #open == 0 then return 0 end
  local function near(x,y) taken[#taken+1] = (G.flood(grid,G.settle(grid,x,y))) end
  if base.features.lift then near(base.features.lift.x,base.features.lift.y) end
  local function spot(cells)   -- away from the way in and from every other group. A small floor relaxes both.
    for relax=0,30,3 do
      local list = {}
      for _,c in ipairs(open) do
        local free = far[c] >= max(12,cells-relax)*G.cell
        for _,other in ipairs(taken) do if (other[c] or 1e9) < (18-relax*0.5)*G.cell then free = false end end
        if free then list[#list+1] = c end
      end
      if #list > 0 then return list[random(#list)] end
    end
    return open[#open]
  end
  local groups,i,made = H.roster(random,k,base.theme,g),0,0
  for _,group in ipairs(groups) do
    local keep = group.at and base.features[group.at]
    if keep then near(keep.x,keep.y) group.keep = keep end
  end
  if g > 1 then near(base.features.down.x,base.features.down.y) end
  for _,group in ipairs(groups) do
    local cx,cy,beat
    if group.keep then cx,cy = group.keep.x,group.keep.y
    else
      local c = spot(group.far or 22)
      cx,cy = G.centre(grid,c)
      near(cx,cy)
      if group.stance == "patrol" then
        for _=1,20 do
          local b = open[random(#open)]
          local bx,by = G.centre(grid,b)
          if far[b] >= 14*G.cell and (bx-cx)^2+(by-cy)^2 > 300^2 then beat = {bx,by} break end
        end
      end
    end
    for h,head in ipairs(group.heads) do
      -- The master comes first. Trim only the tail of a replacement roster.
      if room and made >= room then return made end
      i = i+1
      local own = random(2^30)   -- chance of their own, so that nobody depends on who else is still there
      local kin = k .. "." .. g .. "." .. i
      local angle,wide = h*2.4,group.keep and 51 or 34
      local dx,dy = wide*math.cos(angle),wide*math.sin(angle)
      if not only or only[kin] then
        local x,y = G.settle(grid,cx+dx,cy+dy)
        local home = only and only[kin]
        if home then x,y = home.x,home.y end
        local def = D.roles[head.role]
        local who = W.enlist(world,{name=head.name or H.name(def.title,head.level),role=head.role,side="foe",location=at or id,x=x,y=y,
          home={x=x,y=y},band=(at or id) .. "/" .. group.id .. g,kin=kin},head.kit or head.role,
          {random=stream(own,k),level=head.level,makes=H.makes(k,head.good and "good" or "common"),way=H.ways[head.role]})
        local p = world.people[who]
        if home then p.paid = home.paid end
        if group.stance ~= "camp" then p.stance = group.stance end
        if beat and not home then
          local ex,ey = G.settle(grid,beat[1]+dx,beat[2]+dy)
          p.beat = {x=ex,y=ey}
        elseif p.stance == "patrol" then p.stance = nil end
        if def.boss then p.boss = {} end
        if head.boss then p.lair = k end
        made = made+1
      end
    end
  end
  return made
end

--- One or two who are about at night, fit for the depth. They belong to no floor. Returns their IDs.
function Z.strays(world,x,y,band)
  local k = H.depth(world.active)
  local theme,ids = world.locations[world.active].theme,{}
  for i=1,P.dice(world,2) do
    local head = H.stray(function(n) return P.dice(world,n) end,k,theme)
    local sx,sy = G.settle(W.grid(world.locations[world.active]),x+(i-1)*30,y)
    ids[i] = W.enlist(world,{name=H.name(D.roles[head.role].title,head.level),role=head.role,side="foe",location=world.active,x=sx,y=sy,home={x=sx,y=sy},band=band},
      head.kit or head.role,{random=stream(P.dice(world,2^30),k),level=head.level,makes=H.makes(k,"common"),way=H.ways[head.role]})
  end
  return ids
end

-- ------------------------------------------------------------ others move in
local function precious(t) return D.items[t.def].unique or t.lost or t.lock end
-- The enemies who belong to a floor, wherever they are now, and those who lie dead on it.
local function natives(world,id)
  local living,dead = {},{}
  for who,p in pairs(world.people) do
    if p.side == "foe" and not p.owner then
      if p.state == "dead" then if p.location == id then dead[#dead+1] = who end
      elseif p.location == id or p.den and p.den.location == id then living[#living+1] = who end
    end
  end
  table.sort(living) table.sort(dead)
  return living,dead
end
-- Take someone out of the world, with everything they have.
local function forget(world,who)
  for item,t in pairs(world.items) do if t.holder == who then world.items[item] = nil end end
  for _,o in pairs(world.people) do
    for i=#o.effects,1,-1 do if o.effects[i].by == who then table.remove(o.effects,i) end end
  end
  world.people[who] = nil
end
-- The fallen enemies are carried off with their ordinary things. Whoever has something precious stays with it.
local function bury(world,dead)
  for _,who in ipairs(dead) do
    local keep = false
    for item,t in pairs(world.items) do if t.holder == who then if precious(t) then keep = true else world.items[item] = nil end end end
    if not keep then forget(world,who) end
  end
end
--- Called when the company arrives. A floor left for some days and nearly empty has new inhabitants with things of their
--- own. Chests stay empty, except the hoard of a master who is dead: whoever takes the place brings another. Returns
--- whether anybody moved in.
function Z.restock(world,id)
  local k,place = H.depth(id),world.locations[id]
  if not k or not W.rules.foes or not place.peopled or not place.left or world.clock-place.left < Z.away then return false end
  local living,dead = natives(world,id)
  if #living > place.heads*Z.quiet then return false end
  for _,who in ipairs(living) do if world.people[who].lair == k then return false end end
  bury(world,dead)
  local g = place.generation+1
  place.generation = g
  place.heads = #living+Z.inhabit(world,id,g,nil,nil,H.crowd-#living)
  local hoard = place.features.hoard
  if hoard and hoard.opened then
    local new = H.hoard(stream(place.seed or world.seed,H.stream(k)+801+(g-1)%180),k)
    hoard.opened,hoard.coins,hoard.holds = false,new.coins,new.holds
  end
  return true
end
--- The first inhabitants, when somebody comes for the first time.
function Z.populate(world,id)
  local place = world.locations[id]
  if place.peopled or not W.rules.foes then return end
  place.peopled,place.generation = true,1
  place.heads = Z.inhabit(world,id,1)
end

-- ------------------------------------------------------------ the shaft
--- The master of a floor is dead. From now on the shaft goes there, for every company. Returns true the first time.
function Z.opened(world,k)
  for _,other in ipairs(world.lifts) do if other == k then return false end end
  world.lifts[#world.lifts+1] = k
  table.sort(world.lifts)
  local town,place = world.locations["mm:town"],world.locations[H.id(k)]
  if town and town.features.shaft then town.features.shaft.sealed = nil end
  if place and place.features.lift then place.features.lift.sealed = nil end
  return true
end
--- The way from the camp to one of the floors the shaft goes to.
function Z.ride(world,k)
  for _,open in ipairs(world.lifts) do if open == k then return {to=H.id(k),arrive="lift",minutes=H.ride(k)} end end
  error("The shaft does not go to that floor yet",0)
end

-- ------------------------------------------------------------ rough maps
local function solid(cells,row,col) return cells[row]:byte(col) == 35 end
--- 64 hexadecimal digits: which spots of four by four cells somebody knew at least half of.
function Z.rough(rows,cells)
  local out,any = {},false
  for br=0,15 do
    for bc=0,15,4 do
      local digit = 0
      for bit=0,3 do
        local known,open = 0,0
        for r=br*block+1,br*block+block do
          for c=(bc+bit)*block+1,(bc+bit)*block+block do
            if not solid(cells,r,c) then open = open+1 if rows[r]:byte(c) == 49 then known = known+1 end end
          end
        end
        if open > 0 and known*2 >= open then digit,any = digit+2^bit,true end
      end
      out[#out+1] = string.format("%x",digit)
    end
  end
  return any and table.concat(out) or nil
end
--- The same as rows of a map.
function Z.fine(rough)
  local rows = {}
  for br=0,15 do
    local text = {}
    for bc=0,15 do
      local digit = tonumber(rough:sub(br*4+floor(bc/4)+1,br*4+floor(bc/4)+1),16)
      text[#text+1] = string.rep(floor(digit/2^(bc%4))%2 == 1 and "1" or "0",block)
    end
    local row = table.concat(text)
    for _=1,block do rows[#rows+1] = row end
  end
  return rows
end
local function both(a,b)
  if not a or not b then return a or b end
  local out = {}
  for i=1,64 do
    local x,y,sum = tonumber(a:sub(i,i),16),tonumber(b:sub(i,i),16),0
    for bit=0,3 do if floor(x/2^bit)%2 == 1 or floor(y/2^bit)%2 == 1 then sum = sum+2^bit end end
    out[i] = string.format("%x",sum)
  end
  return table.concat(out)
end
--- Add an old drawing to what the company knows. rows: a map or a rough one.
function Z.learn(world,id,rows)
  local place,old = world.locations[id],world.folded[id]
  if place then
    if type(rows) == "string" then rows = Z.fine(rows) end
    local mine = world.known[id]
    for i,row in ipairs(mine or {}) do
      local text = {}
      for col=1,#row do text[col] = (row:byte(col) == 49 or rows[i]:byte(col) == 49) and "1" or "0" end
      rows[i] = table.concat(text)
    end
    world.known[id] = rows
  elseif old then
    if type(rows) == "table" then rows = Z.rough(rows,Z.recall(world,id).cells) end
    old.seen = both(old.seen,rows)
  end
end

-- ------------------------------------------------------------ putting away and bringing back
local function same(a,b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for key,v in pairs(a) do if not same(v,b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end
-- What changed: set holds new values of a feature, gone the names of what it no longer has. Whole features can be new or gone.
local function changes(from,to)
  local list = {}
  for name,f in pairs(to) do
    local old = from[name]
    if not old then list[name] = {new=W.copy(f)}
    elseif not same(old,f) then
      local c = {set={},gone={}}
      for key,v in pairs(f) do if not same(v,old[key]) then c.set[key] = W.copy(v) end end
      for key in pairs(old) do if f[key] == nil then c.gone[#c.gone+1] = key end end
      table.sort(c.gone)
      list[name] = c
    end
  end
  for name in pairs(from) do if not to[name] then list[name] = {lost=true} end end
  return list
end
local function apply(features,list)
  for name,c in pairs(list) do
    if c.new then features[name] = W.copy(c.new)
    elseif c.lost then features[name] = nil
    elseif features[name] then
      for key,v in pairs(c.set) do features[name][key] = W.copy(v) end
      for _,key in ipairs(c.gone) do features[name][key] = nil end
    end
  end
end

--- Why a floor has to stay complete, or nil: the dead of a company, a prisoner, a living master, or anything unique or
--- taken from the company, in the hands of an enemy or on the ground.
function Z.protected(world,id)
  for _,p in pairs(world.people) do
    if p.location == id or p.den and p.den.location == id then
      if p.side ~= "foe" then return "a company's dead" end
      if p.state ~= "dead" and (p.boss or p.den) then return "somebody who matters" end
    elseif p.home and p.den and p.den.location == id then return "somebody who matters"
    end
  end
  for _,t in pairs(world.items) do
    local at = t.holder and world.people[t.holder].location or t.location
    if at == id and precious(t) then return "something precious" end
  end
end
--- Put one floor away. Refuses, and changes nothing, when it could not be rebuilt exactly.
function Z.fold(world,id)
  local place = world.locations[id]
  if id == world.active or Z.protected(world,id) then return false end
  local base = Z.build(world,id,place)
  if place.theme ~= base.theme or not same(place.cells,base.cells) then return false end
  local old = {generator=place.generator > 3 and place.generator or nil,left=place.left,seed=place.seed,peopled=place.peopled,generation=place.generation,heads=place.heads,
    features=changes(base.features,place.features),alive={}}
  local living,dead = natives(world,id)
  for _,who in ipairs(living) do
    local p = world.people[who]
    if p.kin then old.alive[p.kin] = {x=floor((p.home or p).x),y=floor((p.home or p).y),paid=p.paid} end   -- who wandered in, wanders on
    forget(world,who)
  end
  for _,who in ipairs(dead) do forget(world,who) end
  for _,p in pairs(world.people) do if p.state == "dead" and p.den and p.den.location == id then p.den = nil end end
  for item,t in pairs(world.items) do if t.location == id and D.items[t.def].use == "ammo" then world.items[item] = nil end end
  if world.known[id] then old.seen,world.known[id] = Z.rough(world.known[id],place.cells),nil end
  for _,p in pairs(world.people) do
    if p.notes and type(p.notes[id]) == "table" then p.notes[id] = Z.rough(p.notes[id],place.cells) end
    if p.papers and p.papers.notes[id] then p.papers.notes[id].who,p.papers.notes[id].loot = {},{} end
  end
  local notes = world.notes[id]
  if notes then
    if #notes.marks > 0 then notes.who,notes.loot = {},{} else world.notes[id] = nil end
  end
  if world.unrest and world.unrest.location == id then world.unrest = nil end
  world.locations[id],world.folded[id] = nil,old
  return true
end
--- Put away what has been left alone for days, except the floors the company knows best.
function Z.tidy(world)
  local list = {}
  for id,place in pairs(world.locations) do if H.depth(id) and id ~= world.active then list[#list+1] = {id,place.left or world.clock} end end
  table.sort(list,function(a,b) if a[2] ~= b[2] then return a[2] > b[2] end return H.depth(a[1]) > H.depth(b[1]) end)
  for i=Z.full+1,#list do if world.clock-list[i][2] >= Z.away then Z.fold(world,list[i][1]) end end
end

local memory = setmetatable({},{__mode="k"})   -- by the record itself, which is a new one in every copy of the world
-- A search can reveal offerings without identifying the water. No other secret may change on this floor.
function Z.forgetOfferings(old,change)
  change.set.found = nil
  memory[old] = nil
end
--- A floor that was put away, to look at. Nobody may change it.
function Z.recall(world,id)
  local old = world.folded[id]
  if not memory[old] then
    local place = Z.build(world,id,old)
    apply(place.features,old.features)
    memory[old] = place
  end
  return memory[old]
end
--- Hide or show a trap, a cracked wall or what a place is about on a floor that was put away.
function Z.reveal(world,id,name,seen)
  local old = world.folded[id]
  local f = Z.recall(world,id).features[name]
  local key = f and Y.secret(f)
  if not key then return false end
  old.features[name] = old.features[name] or {set={},gone={}}
  old.features[name].set[key] = seen
  memory[old] = nil
  return true
end

--- A floor as it is when somebody enters: new, or brought back. Returns the place.
function Z.enter(world,id)
  local old = world.folded[id]
  local place,items = Z.build(world,id,old)
  world.locations[id] = place
  if not old then
    for _,item in ipairs(items) do
      world.items[I.id(world,"item")] = {def=item.def,location=id,x=item.x,y=item.y,count=item.count}
    end
    return place
  end
  apply(place.features,old.features)
  place.left,place.peopled,place.generation,place.heads = old.left,old.peopled,old.generation,old.heads
  world.folded[id] = nil
  if old.seen then world.known[id],place.faded = Z.fine(old.seen),true end
  -- Some of those who are left may have come from another floor.
  local lots = {}
  for kin,at in pairs(old.alive) do
    local lot = kin:match("^%d+%.%d+")
    lots[lot] = lots[lot] or {}
    lots[lot][kin] = at
  end
  local names = {}
  for lot in pairs(lots) do names[#names+1] = lot end
  table.sort(names)
  for _,lot in ipairs(names) do
    local k,g = lot:match("^(%d+)%.(%d+)$")
    Z.inhabit(world,H.id(tonumber(k)),tonumber(g),lots[lot],id)
  end
  return place
end
--- The seed of the world is about to change, which only the workshop does. Floors that exist keep theirs.
function Z.reseed(world)
  for id,place in pairs(world.locations) do if H.depth(id) then place.seed = place.seed or world.seed end end
  for _,old in pairs(world.folded) do old.seed = old.seed or world.seed end
end

-- ------------------------------------------------------------ validation
function Z.check(world)
  local function number(v,low,high) need(type(v) == "number" and v >= low and v <= high,"Invalid record of the depths") end
  need(type(world.lifts) == "table" and type(world.folded) == "table","Invalid record of the depths")
  local last = 0
  for _,k in ipairs(world.lifts) do
    number(k,last+1,1e9) need(H.milestone(k),"Invalid shaft")
    last = k
  end
  local function lived(r,id)
    number(r.left or 0,0,world.clock)
    if r.seed then number(r.seed,1,2^31-1) end
    need(r.generator == nil or r.generator == 3 or r.generator == 4,"Unsupported layout version in %s",id)
    if r.peopled then number(r.generation,1,1e6) number(r.heads,0,1000) end
  end
  for id,place in pairs(world.locations) do
    if H.depth(id) then
      need(H.words[place.theme] and place.cells,"Invalid theme of %s",id)
      lived(place,id)
    end
  end
  for id,old in pairs(world.folded) do
    need(H.depth(id) and not world.locations[id] and id ~= world.active and type(old) == "table" and type(old.features) == "table" and type(old.alive) == "table","Invalid record of %s",tostring(id))
    lived(old,id)
    need(old.seen == nil or Z.sketched(old.seen),"Invalid exploration of %s",id)
    for _,c in pairs(old.features) do need(type(c) == "table" and (c.new or c.lost or type(c.set) == "table" and type(c.gone) == "table"),"Invalid record of %s",id) end
    for kin,at in pairs(old.alive) do need(kin:match("^%d+%.%d+%.%d+$") and (at.paid == nil or at.paid == true),"Invalid record of %s",id) number(at.x,0,2048) number(at.y,0,2048) end
  end
  for id,p in pairs(world.people) do
    if p.kin then need(p.side == "foe" and type(p.kin) == "string" and p.kin:match("^%d+%.%d+%.%d+$"),"Invalid origin of %s",id) end
    if p.lair then need(p.boss and H.milestone(p.lair),"Invalid lair of %s",id) end
  end
end
function Z.sketched(text) return type(text) == "string" and #text == 64 and not text:find("%X") end
return Z
