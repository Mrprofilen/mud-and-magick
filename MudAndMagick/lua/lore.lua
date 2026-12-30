-- What the company has written down: who and what was seen where, its own marks on the maps, and what it has learned
-- about its enemies. Pure rules. shown(x,y) says whether the party sees a spot now, so nothing gets in here that
-- nobody has seen. The notes lie with the leader when a company is lost, see W.muster and W.study.
-- world.notes[place] = {who = {[person] = {name,x,y,at,side,dead}}, loot = {[item] = {title,x,y,at}}, marks = {{x,y,kind,text,at}}}
-- world.lore[role] = {at, place, slain, health, tried = {[damage]}, does = {[deed or ability]}, arms = {[title]}}
-- from: the company that wrote it, when it was another one.
local D = require("includes/mud_and_magick/content")
local Y = {marks={{"danger","Danger"},{"goods","Loot"},{"camp","Safe place"},{"look","Come back later"}},most=40,long=48}
local floor = math.floor
local cell = 32
local kinds = {}
for _,k in ipairs(Y.marks) do kinds[k[1]] = k[2] end
Y.kinds = kinds

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end

function Y.new(world) world.notes,world.lore = {},{} end
--- The notes about a place. Made when there is something to write down.
function Y.of(world,id)
  world.notes[id] = world.notes[id] or {who={},loot={},marks={}}
  return world.notes[id]
end

--- Whether stairs, a gate or a shaft lead down from where they are. The other side is what they arrive at.
function Y.downward(f) return f.to ~= "mm:town" and f.arrive ~= "down" end
--- Whether the party has explored this spot. The country above is known to everyone.
function Y.explored(world,id,x,y)
  if not Y.place(world,id).cells then return true end
  local row = (Y.drawn(world,id) or {})[floor(y/cell)+1]
  return row ~= nil and row:byte(floor(x/cell)+1) == 49
end

-- world.lua sets Y.place, Y.drawn and Y.reveal: a place, its explored part and one of its traps, put away or not.

-- ------------------------------------------------------------ seeing
--- Take down everybody and everything in view. What is no longer where the notes say goes from the notes as soon as
--- somebody sees the empty spot. Returns the roles that nobody of this company had met before.
function Y.watch(world,shown)
  local here,at = world.active,floor(world.clock)
  local new = {}
  for id,p in pairs(world.people) do
    if p.location == here and not p.owner and (p.side ~= "party" or p.state == "dead") and shown(p.x,p.y) then
      Y.of(world,here).who[id] = {name=p.name,x=floor(p.x),y=floor(p.y),at=at,side=p.side,dead=p.state == "dead" or nil}
      for place,n in pairs(world.notes) do if place ~= here then n.who[id] = nil end end   -- they have moved here
      if p.side == "foe" and D.roles[p.role] and not world.lore[p.role] then
        world.lore[p.role] = {at=at,place=here,slain=0,health=0,tried={},does={},arms={}}
        new[#new+1] = p.role
      end
    end
  end
  for id,t in pairs(world.items) do
    if t.location == here and D.items[t.def].use ~= "ammo" and shown(t.x,t.y) then
      Y.of(world,here).loot[id] = {title=D.made(t.def,t.grade).title .. ((t.count or 1) > 1 and " x" .. t.count or ""),x=floor(t.x),y=floor(t.y),at=at}
    end
  end
  local n = world.notes[here]
  if n then
    local function there(t) return t and t.location == here and not (t.side == "party" and t.state ~= "dead") and shown(t.x,t.y) end
    for list,records in pairs({who=world.people,loot=world.items}) do
      for id,r in pairs(n[list]) do if not there(records[id]) and shown(r.x,r.y) then n[list][id] = nil end end
    end
  end
  table.sort(new)
  return new
end

-- ------------------------------------------------------------ marks
function Y.mark(world,id,x,y,kind,text)
  local list = Y.of(world,id).marks
  need(kinds[kind],"No such mark")
  need(#list < Y.most,"This map already has the maximum of %d marks",Y.most)
  local size = Y.place(world,id).size
  list[#list+1] = {x=floor(math.max(0,math.min(size,x))),y=floor(math.max(0,math.min(size,y))),kind=kind,text=text ~= "" and text or nil,at=floor(world.clock)}
  return list[#list]
end
function Y.unmark(world,id,mark)
  local list = Y.of(world,id).marks
  for i=#list,1,-1 do if list[i] == mark then table.remove(list,i) end end
end

-- ------------------------------------------------------------ what a map shows
local function ago(world,at)
  local minutes = floor(world.clock)-at
  if minutes < 2 then return "just now" elseif minutes < 90 then return minutes .. " minutes ago"
  elseif minutes < 2880 then return floor(minutes/60+0.5) .. " hours ago" end
  return floor(minutes/1440+0.5) .. " days ago"
end
Y.ago = ago
local function told(r) return r.from and ", from the notes of party " .. r.from or "" end

local function site() return require("includes/mud_and_magick/site") end   -- later, because it uses this module
--- What somebody has to find out about a feature: the name of the field that says whether it is known, or nil.
function Y.secret(f)
  if f.kind == "trap" then return f.armed and "seen" or nil end
  if f.kind == "rubble" then return not f.cleared and f.seen ~= nil and "seen" or nil end
  return f.kind == "site" and not f.done and "known" or nil
end
--- Everything the notes and the explored map of a place have to show: rows of layer, shape, x, y, title and detail.
--- live: seen this moment. gone: used up. shown: only for the place where the party is.
function Y.markers(world,id,shown)
  local rows = {}
  local here = id == world.active and shown or function() return false end
  local function add(layer,shape,t,title,detail) rows[#rows+1] = {layer=layer,shape=shape,x=t.x,y=t.y,title=title,detail=detail or ""} return rows[#rows] end
  local place,drawn = Y.place(world,id),Y.drawn(world,id) or {}
  for name,f in pairs(place.features) do
    local row = drawn[floor(f.y/cell)+1]
    if not place.cells or row and row:byte(floor(f.x/cell)+1) == 49 then
      if f.kind == "stairs" then add("ways",Y.downward(f) and "down" or "up",f,f.label,f.sealed and ((f.lift or f.shaft) and "locked" or "barred from the other side") or "").way = name
      elseif f.kind == "door" and f.locked then add("ways","lock",f,f.barred and "Barred door" or "Locked door")
      elseif f.kind == "rubble" and not f.cleared and f.seen ~= false then add("ways","lock",f,f.w and "Cracked wall" or "Rubble")
      elseif f.kind == "trap" and f.seen then add("danger","trap",f,D.traps[f.def].title,f.armed and "" or f.loose and "disarmed, can be taken apart" or "already set off or broken").gone = not f.armed or nil
      elseif f.kind == "site" then add("goods","site",f,site().titles[f.def],site().note(f)).gone = f.done and true or nil
      elseif f.kind == "node" then add("goods","node",f,D.nodes[f.def].title,here(f.x,f.y) and f.left .. " left" or "")
      elseif f.kind == "chest" then add("goods","chest",f,f.opened and "Empty chest" or "Chest").gone = f.opened or nil end
    end
  end
  local n = world.notes[id]
  if n then
    for who,r in pairs(n.who) do
      local p = world.people[who]
      local live = here(r.x,r.y) and p ~= nil and p.location == id
      local when = live and "" or (r.dead and "seen " or "last seen ") .. ago(world,r.at) .. told(r)
      local row
      if r.dead then row = add("dead","body",r,r.name .. ", dead",when)
      elseif r.side == "foe" then row = add("danger","foe",r,r.name,when)
      else row = add("ways","folk",r,r.name,when) end
      row.live,row.who = live or nil,who
    end
    for _,r in pairs(n.loot) do add("goods","chest",r,r.title,here(r.x,r.y) and "" or "seen " .. ago(world,r.at) .. told(r)) end
    for _,m in ipairs(n.marks) do add("marks",m.kind,m,m.text or kinds[m.kind],"marked " .. ago(world,m.at) .. told(m)).mark = m end
  end
  table.sort(rows,function(a,b) if a.layer ~= b.layer then return a.layer < b.layer end if a.x ~= b.x then return a.x < b.x end if a.y ~= b.y then return a.y < b.y end return a.title < b.title end)
  return rows
end

-- ------------------------------------------------------------ the bestiary
--- Learn from something that happened. eyes(id): whether the party sees that person.
function Y.learn(world,e,eyes)
  local p,by = world.people[e.id],world.people[e.by]
  local function entry(o) return o and o.side == "foe" and eyes(o == p and e.id or e.by) and world.lore[o.role] end
  if e.type == "damage" and e.kind and by and by.side == "party" and entry(p) then
    entry(p).tried[e.kind] = true
  elseif e.type == "attack" and entry(by) then entry(by).arms[e.weapon] = true
  elseif entry(p) then
    if e.type == "cast" and e.ability then entry(p).does[e.ability] = true
    elseif Y.deeds[e.type] then entry(p).does[e.type] = true end
  end
end
Y.deeds = {flees="Runs away when it is losing.",horn="Blows a horn for help.",alarm="Runs to warn others.",plunder="Steals from the dead."}

--- One of them was beaten in view.
function Y.slain(world,p,health)
  local l = p.role and world.lore[p.role]
  if not l then return end
  l.health = (l.health*l.slain+health)/(l.slain+1)
  l.slain = l.slain+1
end

local peoples = {outlaws="Outlaws",wolves="Wolves",vermin="Vermin",game="Prey",goblins="Goblins",undead="Undead"}
--- Everyone in the bestiary: rows of role, title and family, sorted.
function Y.met(world)
  local rows = {}
  for role in pairs(world.lore) do rows[#rows+1] = {role=role,title=D.roles[role].title,family=peoples[D.roles[role].side] or "Others"} end
  table.sort(rows,function(a,b) if a.family ~= b.family then return a.family < b.family end return a.title < b.title end)
  return rows
end
--- What damage of a kind does to a role, as far as this company or its notes know. nil: nobody has tried.
--- Relatives have the same body, so what is known of one holds for all.
function Y.resists(world,role,kind)
  local species = D.roles[role].species
  for other,l in pairs(world.lore) do
    if l.tried[kind] and (other == role or species and D.roles[other].species == species) then
      return species and (D.species[species].resist or {})[kind] or 0
    end
  end
end
local damages = {"slash","pierce","blunt","fire","frost","lightning","arcane","radiant"}
--- An entry: rows of title, text and whether it is known.
function Y.entry(world,role,where)
  local l,def,rows = world.lore[role],D.roles[role],{}
  if not l then return rows end
  local function row(title,text) rows[#rows+1] = {title=title,text=text or "Not known yet",known=text ~= nil} end
  local function list(t,name)
    local names = {}
    for key in pairs(t) do names[#names+1] = name(key) end
    table.sort(names)
    return #names > 0 and table.concat(names,", ") or nil
  end
  row("First met",string.format("%s, day %d%s",where(l.place),floor(l.at/1440)+1,l.from and ", by party " .. l.from or ""))
  row("Killed",l.slain > 0 and tostring(l.slain) or nil)
  row("Health",l.slain > 0 and string.format("about %.0f",l.health) or nil)
  row("Fights with",list(l.arms,function(title) return title end))
  row("Uses",list(l.does,function(key) return D.abilities[key] and D.abilities[key].title or nil end))
  local ways = {}
  for key,text in pairs(Y.deeds) do if l.does[key] then ways[#ways+1] = text end end
  table.sort(ways)
  row("Habits",#ways > 0 and table.concat(ways," ") or nil)
  local hard,soft,same,untried = {},{},{},{}
  for _,kind in ipairs(damages) do
    local r = Y.resists(world,role,kind)
    if not r then untried[#untried+1] = kind
    elseif r > 0 then hard[#hard+1] = string.format("%s %.0f%%",kind,r*100)
    elseif r < 0 then soft[#soft+1] = string.format("%s, +%.0f%% damage",kind,-r*100)
    else same[#same+1] = kind end
  end
  local tried = #untried < #damages
  row("Resists",tried and (#hard > 0 and table.concat(hard,", ") or "nothing found so far") or nil)
  row("Weak against",tried and (#soft > 0 and table.concat(soft,", ") or "nothing found so far") or nil)
  if #same > 0 then row("Normal damage",table.concat(same,", ")) end
  if tried and #untried > 0 then rows[#rows+1] = {title="Not tried",text=table.concat(untried,", "),known=false} end
  if def.species and D.species[def.species].bloodless and l.slain > 0 then row("Immune to","bleeding") end
  return rows
end

-- ------------------------------------------------------------ losing and finding the notes
--- The company is lost. Everything written down goes to its leader's body. traps: {[place] = {names}} of what it knew about, see Y.secret.
function Y.bury(world,lead,traps)
  if next(world.notes) or next(world.lore) or next(traps) or next(world.tips) then
    lead.notes = lead.notes or {}   -- so the body is known to carry something to read
    lead.papers = {company=world.company,notes=world.notes,lore=world.lore,traps=traps}
    if next(world.tips) then lead.papers.tips,world.tips = world.tips,{} end
  end
  Y.new(world)
end
local function sign(r,company) r.from = r.from or company return r end
--- Add what the papers of a lost company say. Newer knowledge of one's own stays. Returns whether there was anything.
function Y.recover(world,p)
  local papers = p.papers
  if not papers then return false end
  p.papers = nil
  for key in pairs(papers.tips or {}) do Y.tip(world,key) end
  for id,theirs in pairs(papers.notes) do
    if Y.place(world,id) then
      local mine = Y.of(world,id)
      for _,list in ipairs({"who","loot"}) do
        for key,r in pairs(theirs[list]) do
          local elsewhere
          for _,n in pairs(world.notes) do elsewhere = elsewhere or n[list][key] end
          if not elsewhere then mine[list][key] = sign(r,papers.company) end
        end
      end
      for _,m in ipairs(theirs.marks) do if #mine.marks < Y.most then mine.marks[#mine.marks+1] = sign(m,papers.company) end end
    end
  end
  for role,l in pairs(papers.lore) do
    local mine = world.lore[role]
    if not mine then world.lore[role] = sign(l,papers.company)
    else
      local slain = mine.slain+l.slain
      if slain > 0 then mine.health = (mine.health*mine.slain+l.health*l.slain)/slain end
      mine.slain = slain
      if l.at < mine.at then mine.at,mine.place,mine.from = l.at,l.place,l.from or papers.company end
      for _,list in ipairs({"tried","does","arms"}) do for key in pairs(l[list]) do mine[list][key] = true end end
    end
  end
  for id,names in pairs(papers.traps) do
    for _,name in ipairs(names) do
      local f = world.locations[id] and world.locations[id].features[name]
      local key = f and Y.secret(f)
      if key then f[key] = true end
      if world.folded[id] then Y.reveal(world,id,name,true) end
    end
  end
  return true
end

-- ------------------------------------------------------------ the dead
--- Everybody a company has lost, newest company first: {company, falls = its ends as in world.fallen, people = IDs in the
--- order they died}. It reads the records of the dead themselves. Whoever ever removes one has to keep it elsewhere.
function Y.lost(world)
  local groups,list = {},{}
  local function group(n)
    if not groups[n] then groups[n] = {company=n,falls={},people={}} list[#list+1] = groups[n] end
    return groups[n]
  end
  for _,f in ipairs(world.fallen) do table.insert(group(f.company).falls,f) end
  for id,p in pairs(world.people) do
    if p.state == "dead" and p.side == "party" and not p.owner then
      local n = p.death.company
      if not n then   -- from before anybody wrote it down
        n = world.company
        for i=#world.fallen,1,-1 do if (p.death.clock or 0) <= world.fallen[i].clock then n = world.fallen[i].company end end
      end
      table.insert(group(n).people,id)
    end
  end
  for _,g in ipairs(list) do
    table.sort(g.people,function(a,b)
      local x,y = world.people[a].death.clock or 0,world.people[b].death.clock or 0
      if x ~= y then return x < y end
      return tonumber(a:match("%d+$")) < tonumber(b:match("%d+$"))
    end)
  end
  table.sort(list,function(a,b) return a.company > b.company end)
  return list
end

-- ------------------------------------------------------------ validation
local function check(world,notes,lore)
  local function number(v,low,high) need(type(v) == "number" and v >= low and v <= high,"Invalid notes") end
  need(type(notes) == "table" and type(lore) == "table","Invalid notes")
  for id,n in pairs(notes) do
    local place = need(Y.place(world,id),"Notes about an unknown location")
    need(type(n) == "table" and type(n.who) == "table" and type(n.loot) == "table" and type(n.marks) == "table" and #n.marks <= Y.most,"Invalid notes")
    local function spot(r) number(r.x,0,place.size) number(r.y,0,place.size) number(r.at,0,world.clock) end
    for _,r in pairs(n.who) do need(type(r.name) == "string" and (r.side == "party" or r.side == "foe" or r.side == "folk"),"Invalid notes") spot(r) end
    for _,r in pairs(n.loot) do need(type(r.title) == "string","Invalid notes") spot(r) end
    for _,m in ipairs(n.marks) do need(kinds[m.kind] and (m.text == nil or type(m.text) == "string" and #m.text <= Y.long*4),"Invalid notes") spot(m) end
  end
  for role,l in pairs(lore) do
    need(D.roles[role],"Missing role definition %s",tostring(role))
    number(l.at,0,world.clock) number(l.slain,0,1e6) number(l.health,0,1e4)
    need(type(l.place) == "string" and type(l.tried) == "table" and type(l.does) == "table" and type(l.arms) == "table","Invalid notes")
    for key in pairs(l.does) do need(Y.deeds[key] or D.abilities[key],"Missing ability definition %s",tostring(key)) end
  end
end
function Y.check(world)
  check(world,world.notes,world.lore)
  for _,p in pairs(world.people) do
    if p.papers then
      need(p.notes and type(p.papers.traps) == "table" and type(p.papers.company) == "number","Invalid notes")
      check(world,p.papers.notes,p.papers.lore)
      for id,names in pairs(p.papers.traps) do need(Y.place(world,id) and type(names) == "table","Invalid notes") end
    end
  end
end
return Y
