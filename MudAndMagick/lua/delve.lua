-- Locks, bars, traps, captives, sealed goods and the places of site.lua: things in a dungeon that can be dealt with in more than one way.
-- Pure rules. options() says what someone could do and how likely it is. act() does one of them on the record and
-- returns what to say, how far it was heard, how long it took, and the events for whoever got hurt.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local C = require("includes/mud_and_magick/combat")
local Prefs = require("includes/mud_and_magick/prefs")
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/nature")
local Y = require("includes/mud_and_magick/lore")
local X = require("includes/mud_and_magick/camp")
local H = require("includes/mud_and_magick/hollow")
local S = require("includes/mud_and_magick/site")
-- notice: how close someone has to be to see a trap or a crack in the wall. toss: how far a stone is thrown at a trap.
local L = {notice=130,toss=W.toss}
local max,min,floor = math.max,math.min,math.floor

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end
local function here(world) return world.locations[world.active] end
local function clamp(n,low,high) return max(low,min(high,n)) end

-- ------------------------------------------------------------ locks and bars
--- Who of the party here carries something. The one who asks comes first.
function L.carrier(world,by,def)
  local list = {by}
  for _,id in ipairs(W.party(world)) do if id ~= by then list[#list+1] = id end end
  for _,id in ipairs(list) do
    for _,item in ipairs(I.carried(world,id)) do if world.items[item].def == def then return id,item end end
  end
end
local function lockHard(f) return f.barred and 40 or f.lock.hard end
-- Fingers, a mind for mechanisms, and what one has learned about them.
local function knack(p,skill) return K.sum(p,"fingers")+Q.skill(p,skill)*0.5 end
function L.pickChance(p,hard)
  return clamp(42+(p.attributes.DEX-10)*4+(p.attributes.INT-10)*2+knack(p,"locks")+(Q.levels(p,"mm:ranger") > 0 and 10 or 0)-hard,5,95)
end
function L.forceChance(p,hard) return clamp(40+(p.attributes.STR-10)*6+(Q.levels(p,"mm:fighter") > 0 and 8 or 0)-hard,5,90) end
function L.disarmChance(world,by,hard)
  local p = world.people[by]
  return clamp(45+(p.attributes.DEX-10)*3+(p.attributes.PER-10)+(p.attributes.INT-10)*2+knack(p,"traps")+(P.kit(world,by).count["mm:picks"] and 15 or 0)-hard,5,95)
end

-- A door is barred from the side it was made for. The room behind it is the one without another way out.
local function inside(world,f,p)
  local grid = W.grid(here(world))
  if grid.solid[G.at(grid,p.x,p.y)] then return false end
  local sealed = {n=grid.n,size=grid.size,solid=setmetatable({},{__index=grid.solid}),deep=grid.deep,slow=grid.slow}
  for row=floor((f.y-f.h/2)/G.cell),floor((f.y+f.h/2-1)/G.cell) do
    for col=floor((f.x-f.w/2)/G.cell),floor((f.x+f.w/2-1)/G.cell) do sealed.solid[row*grid.n+col+1] = true end
  end
  local _,reached = G.flood(sealed,p.x,p.y)
  return #reached < 260   -- a room, not the rest of the floor
end
L.inside = inside

-- ------------------------------------------------------------ traps
local function hurt(world,id,def,events,by)
  local p = world.people[id]
  local s = P.stats(world,id)
  local region = def.radius and "torso" or P.regions[P.dice(world,#P.regions)]
  local flat,resist = P.protection(s,region,def.type)
  local amount = C.reduce(def.low+P.dice(world,def.high-def.low+1)-1,flat,def.pen,resist)
  events[#events+1] = {type="damage",id=id,amount=amount,region=region,source=def.title}
  if amount > 0 then
    if def.bleed and P.chance(world,def.bleed) then P.wound(world,id,"bleeding",region,1,by,events) end
    if def.venom then P.envenom(world,id,def.venom,by,events) end
    if def.break_ and P.chance(world,def.break_) then P.wound(world,id,"fracture",P.regions[2+P.dice(world,4)],1,by,events) end
    if p.state ~= "dead" then P.harm(world,id,amount,def.title,by,events) end
  end
end

--- A trap goes off. id: who stepped on it. by: who set it off from afar, then it hits whoever is there. Returns the same
--- as act().
function L.spring(world,name,id,by)
  local f = here(world).features[name]
  local def,events = D.traps[f.def],{}
  f.armed,f.seen = false,true
  W.reshape(here(world))
  local who = id and world.people[id]
  if def.low then
    if def.radius or by then
      local x,y = (who or f).x,(who or f).y
      local ids = {}
      for other,p in pairs(world.people) do
        local inside = def.radius and (p.x-x)^2+(p.y-y)^2 <= def.radius^2 or not def.radius and math.abs(p.x-f.x) <= f.w/2 and math.abs(p.y-f.y) <= f.h/2
        if p.location == world.active and p.state ~= "dead" and p.side ~= "folk" and (other == id or inside) then ids[#ids+1] = other end
      end
      table.sort(ids)
      for _,other in ipairs(ids) do hurt(world,other,def,events,by) end
    else hurt(world,id,def,events) end
  end
  return {text=(who and who.name .. " set off a trap: " or world.people[by].name .. " set off the trap: ") .. def.title:lower(),noise=def.noise,events=events,x=f.x,y=f.y,radius=def.radius,sprung=f.def}
end

--- Half a second of attention from one person. Returns the first trap or crack in a wall they notice, if any.
function L.watch(world,id)
  local p,place = world.people[id],here(world)
  local names = {}
  for name,f in pairs(place.features) do
    if (f.kind == "trap" and f.armed and not f.seen or f.kind == "rubble" and not f.cleared and f.seen == false) and (f.x-p.x)^2+(f.y-p.y)^2 < L.notice^2 then names[#names+1] = name end
  end
  table.sort(names)
  for _,name in ipairs(names) do
    local f = place.features[name]
    local grid,trap = W.grid(place),f.kind == "trap"
    local wall = G.trace(grid,p.x,p.y,f.x,f.y)
    if (not wall or not trap and grid.owner[wall] == name)
        and P.chance(world,clamp(11+(p.attributes.PER-10)*2.5+(Q.levels(p,"mm:ranger") > 0 and 6 or 0)+K.sum(p,"deep")
          +Q.skill(p,"traps")*0.15-(trap and D.traps[f.def].hard*0.4 or 0),2,45)) then
      f.seen = true
      Q.credit(world,id,8)
      if trap then Q.practice(world,id,"traps",0.6) end
      W.reshape(place)
      return name
    end
  end
end

--- The armed trap someone stands on, if any.
function L.under(world,x,y)
  for name,f in pairs(here(world).features) do
    if f.kind == "trap" and f.armed and math.abs(x-f.x) <= f.w/2 and math.abs(y-f.y) <= f.h/2 then return name,f end
  end
end

-- ------------------------------------------------------------ choices
-- Recheck after a change of selection or movement, including a door that blocks its own centre.
function L.reachable(world,kind,id,by)
  local place,p = here(world),world.people[by]
  local t = (kind == "folk" and world.people or kind == "item" and world.items or place.features)[id]
  if not t or not t.x or (t.location and t.location ~= world.active) then return false end
  if (p.x-t.x)^2+(p.y-t.y)^2 > W.arm^2 then return false end
  local grid = W.grid(place)
  local wall = G.trace(grid,p.x,p.y,t.x,t.y)
  return not wall or kind == "door" and grid.owner[wall] == id
end
--- The same for one option, or for having a window about it open. A stone reaches a trap from further away.
function L.within(world,kind,id,by,key)
  if L.reachable(world,kind,id,by) then return true end
  if kind ~= "trap" or key and key ~= "stone" then return false end
  local place,p = here(world),world.people[by]
  local f = place.features[id]
  return f ~= nil and f.armed and (p.x-f.x)^2+(p.y-f.y)^2 <= L.toss^2 and not G.trace(W.grid(place),p.x,p.y,f.x,f.y)
end

-- ------------------------------------------------------------ ways down
--- Whether these stairs lead deeper, so that it is worth a look at the notes first.
function L.deeper(f) return f.kind == "stairs" and not f.sealed and Y.downward(f) end

--- What the company knows about the place behind some stairs, and what speaks against going now. Only notes, maps and
--- what is known at the camp. Rows of text and tone: nil, "bad" or "good".
function L.report(world,by,f)
  local rows = {}
  local function row(text,tone) rows[#rows+1] = {text=text,tone=tone} end
  local to,notes = W.where(world,f.to),world.notes[f.to]
  local map = W.drawn(world,f.to)
  if f.shaft then
  elseif not to then row("Nobody has explored this floor yet.")
  elseif not map and not notes then row("An earlier party has been there, but yours has not.")
  else
    local seen,open = 0,0
    for r,cells in ipairs(to.cells or {}) do
      for c=1,#cells do
        if cells:byte(c) ~= 35 then open = open+1 if map and map[r]:byte(c) == 49 then seen = seen+1 end end
      end
    end
    local share = open > 0 and seen/open or 1
    row("Your map shows " .. (share == 0 and "nothing" or share < 0.35 and "a small part" or share < 0.85 and "a large part" or "nearly all") .. " of this floor.")
    local foes,order,last = {},{},0
    for _,r in pairs(notes and notes.who or {}) do
      if r.side == "foe" and not r.dead then
        if not foes[r.name] then foes[r.name],order[#order+1] = 0,r.name end
        foes[r.name],last = foes[r.name]+1,max(last,r.at)
      end
    end
    table.sort(order)
    for i,name in ipairs(order) do order[i] = foes[name] > 1 and foes[name] .. " x " .. name or name end
    if #order > 0 then row("Enemies seen there: " .. table.concat(order,", ") .. " (last seen " .. Y.ago(world,last) .. ").","bad")
    else row("You have not seen any enemies there.") end
    local traps = 0
    for _,o in pairs(to.features) do if o.kind == "trap" and o.armed and o.seen then traps = traps+1 end end
    if traps > 0 then row(traps == 1 and "You know of 1 armed trap there." or "You know of " .. traps .. " armed traps there.","bad") end
    local danger = 0
    for _,m in ipairs(notes and notes.marks or {}) do if m.kind == "danger" then danger = danger+1 end end
    if danger > 0 then row("You marked " .. danger .. (danger == 1 and " danger" or " dangers") .. " on this map.","bad") end
    if world.folded[f.to] then row("You were there days ago, so parts of the map are missing.") end
  end
  local lost = 0
  for _,o in ipairs(world.fallen) do if o.place == f.to and not f.shaft then lost = lost+1 end end
  if lost > 0 then row(lost == 1 and "A party died there." or lost .. " parties died there.","bad") end
  local weak = {}
  local bearers = W.bearers(world,f.x,f.y)
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    if p.state == "down" and p.stable and bearers[id] then row(world.people[bearers[id]].name .. " will carry " .. p.name .. ".")
    elseif p.state == "down" then row(p.name .. (p.stable and " cannot walk, and nobody is free to carry them." or " is down. Treat them before you leave."),"bad")
    elseif (p.x-f.x)^2+(p.y-f.y)^2 > 240^2 then row(p.name .. " is too far away to follow.","bad")
    elseif P.bleeding(p) > 0 then weak[#weak+1] = p.name .. " is bleeding"
    elseif p.poison then weak[#weak+1] = p.name .. " is " .. P.venomWords[p.poison.dose]
    elseif p.health < P.maxHealth(p)*0.5 then weak[#weak+1] = p.name .. " is badly hurt"
    elseif P.fatigue(p) > 0 then weak[#weak+1] = p.name .. " is " .. P.wearyWords[P.fatigue(p)] end
  end
  if #weak > 0 then row(table.concat(weak,", ") .. ".","bad") end
  if W.rules.town then
    local _,days = X.stores(world)
    if days < 1 then row("You have less than a day of food left.","bad") end
  end
  return rows
end

-- ------------------------------------------------------------ traps, other ways
--- Hitting the right spot with a stone, and breaking the thing before it goes off.
function L.stoneChance(p) return clamp(60+(p.attributes.DEX-10)*4+(p.attributes.PER-10)*2,20,95) end
function L.smashChance(p,hard) return clamp(55+(p.attributes.STR-10)*5+(Q.levels(p,"mm:fighter") > 0 and 8 or 0)-hard*0.5,10,90) end
-- Whoever throws from here would be hit themselves.
local function beside(f,p)
  local def = D.traps[f.def]
  return def.low ~= nil and (p.x-f.x)^2+(p.y-f.y)^2 <= ((def.radius or max(f.w,f.h)/2)+24)^2
end
local function parts(list)
  local words = {}
  for i,row in ipairs(list) do words[i] = D.items[row[1]].title:lower() .. (row[2] > 1 and " x" .. row[2] or "") end
  return table.concat(words,", ")
end

-- ------------------------------------------------------------ who is best at it
-- How good someone is at a piece of work, from 0 to 100, or nil and why they cannot do it at all.
local function fit(world,kind,id,key,by)
  local p = world.people[by]
  if kind == "person" then return 100/(1+P.careTime(world,by,id)) end
  local f = here(world).features[id]
  if kind == "site" then return S.chance(world,f,key,by) end
  if key == "pick" then
    if (P.kit(world,by).count["mm:picks"] or 0) == 0 then return nil,"no lockpicks" end
    return L.pickChance(p,lockHard(f))
  elseif key == "force" then
    if p.stamina < 12 then return nil,"too tired" end
    return L.forceChance(p,lockHard(f))
  elseif key == "disarm" then return L.disarmChance(world,by,D.traps[f.def].hard)
  elseif key == "smash" then
    if p.stamina < 12 then return nil,"too tired" end
    return L.smashChance(p,D.traps[f.def].hard)
  end
end
L.fit = fit
--- Work in which people differ.
L.skilled = {pick=true,force=true,disarm=true,smash=true,sense=true,read=true,search=true,open=true}
--- The best of these people for something, and how good they are. ways(id) is false for whoever cannot get there.
--- Of two alike the first one stays.
function L.best(world,kind,id,key,ids,ways)
  local who,most
  for _,by in ipairs(ids) do
    local p = world.people[by]
    if p.state == "up" and not p.owner then
      local n = fit(world,kind,id,key,by)
      if n and (not most or n > most+0.5) and (not ways or ways(by)) then who,most = by,n end
    end
  end
  return who,most
end

--- What someone can do here: title, text and rows {key,label,detail,ok}. nil when there is nothing to decide.
--- Stairs that lead deeper also have lines, what the company knows about the place.
function L.options(world,kind,id,by)
  local p = world.people[by]
  if kind == "stairs" then
    local f = here(world).features[id]
    if not f or not L.deeper(f) then return end
    if f.shaft then   -- the deepest first
      local rows = {}
      for i=#world.lifts,1,-1 do
        local k = world.lifts[i]
        rows[#rows+1] = {key="to_" .. k,label="Floor " .. k,detail=string.format("%d minutes",H.ride(k)),ok=true}
      end
      rows[#rows+1] = {key="stay",label="Stay here",detail="",ok=true}
      return {title=f.label,text="The shaft stops at floors where the floor boss is dead",lines=L.report(world,by,f),rows=rows}
    end
    local to = W.where(world,f.to)
    return {title=f.label,text=(to and W.places[f.to].title or "Unknown") .. string.format(". The way there takes %d minutes",f.minutes),lines=L.report(world,by,f),rows={
      {key="enter",label="Enter",detail="or press " .. Prefs.label("e"),ok=true},
      {key="study",label="Look at the map",detail=to and "" or "you do not have one",ok=to ~= nil and (W.drawn(world,f.to) or world.notes[f.to]) ~= nil},
      {key="stay",label="Stay here",detail="",ok=true}}}
  end
  if kind == "door" then
    local f = here(world).features[id]
    if not f or f.kind ~= "door" or f.broken then return end
    local rows = {}
    if f.locked then
      local hard = lockHard(f)
      if f.barred then
        local within = inside(world,f,p)
        rows[1] = {key="unbar",label="Lift the bar",detail=within and "" or "only possible from the inside",ok=within}
      else
        local who = L.carrier(world,by,f.lock.key)
        local picks = P.kit(world,by).count["mm:picks"] or 0
        rows[1] = {key="key",label="Use the key",detail=who and world.people[who].name .. " has it" or "requires: " .. D.items[f.lock.key].title,ok=who ~= nil}
        rows[2] = {key="pick",label="Pick the lock",detail=picks > 0 and Prefs.odds(L.pickChance(p,hard),"quiet, you have " .. picks .. (picks == 1 and " lockpick" or " lockpicks")) or "you have no lockpicks",ok=picks > 0}
      end
      local rested = p.stamina >= 12
      rows[#rows+1] = {key="force",label="Break it down",detail=rested and Prefs.odds(L.forceChance(p,hard),"loud, may injure you") or "too tired",ok=rested}
      return {title=f.barred and "Barred door" or "Locked door",text=f.barred and "The bar can be lifted from the inside. From outside you can only break the door down." or "You need the key or lockpicks, or you can break the door down.",rows=rows}
    elseif f.bar and not f.open then
      local within = inside(world,f,p)
      return {title="Heavy door",text="You can bar this door from the inside. Enemies cannot get in while it is barred.",rows={
        {key="open",label="Open it",detail="",ok=true},
        {key="bar",label="Bar the door",detail=within and "a safe place to rest" or "only possible from the inside",ok=within}}}
    end
  elseif kind == "trap" then
    local f = here(world).features[id]
    if not f or f.kind ~= "trap" or not f.armed and not f.loose then return end
    local def,close = D.traps[f.def],L.reachable(world,kind,id,by)
    if f.loose then
      local more = 0
      for _,row in ipairs(def.parts) do more = more+D.items[row[1]].weight*row[2] end
      local room = I.canCarry(world,by,more)
      return {title=def.title .. ", disarmed",text="You can take it apart for its materials.",rows={
        {key="strip",label="Take it apart",detail=room and parts(def.parts) or "their pack is full",ok=close and room}}}
    end
    local rested,risk = p.stamina >= 12,beside(f,p)
    return {title=def.title,text="Your people step over this trap slowly. During a fight there is a 30% chance that they set it off.",rows={
      {key="disarm",label="Disarm it",detail=close and Prefs.odds(L.disarmChance(world,by,def.hard),"quiet, and you can take its parts") or "too far away",ok=close},
      {key="stone",label="Throw a stone",detail=risk and "you are too close, step back first" or Prefs.odds(L.stoneChance(p),"sets it off" .. (def.noise and ", loud" or "")),ok=not risk},
      {key="smash",label="Smash it",detail=not close and "too far away" or not rested and "too tired" or Prefs.odds(L.smashChance(p,def.hard),"loud, may set it off"),ok=close and rested}}}
  elseif kind == "site" then
    local f = here(world).features[id]
    return f and f.kind == "site" and S.options(world,f,by) or nil
  elseif kind == "folk" then
    local q = world.people[id]
    if not q or not q.captive then return end
    return {title=q.name .. ", a prisoner",text="\"I was driving the supply cart. Cut me loose and take me with you. I know a few things about this place.\"",rows={
      {key="free",label="Free " .. q.name,detail="goes with you until you reach the frontier camp",ok=true}}}
  elseif kind == "item" then
    local t = world.items[id]
    local def = t and D.items[t.def]
    if not def or not def.open or t.location ~= world.active then return end
    local parts = {}
    for item,count in pairs(def.open) do parts[#parts+1] = D.items[item].title:lower() .. " x" .. count end
    table.sort(parts)
    return {title=def.title,text=string.format("This crate is still sealed. It weighs %.0f kg.",def.weight),rows={
      {key="take",label="Take it with you",detail="Marta pays for unopened crates",ok=true},
      {key="open",label="Break it open",detail=table.concat(parts,", "),ok=true}}}
  end
end


--- Do one of the options. Returns {text, noise, busy, events, enter (someone who joins), known (the map changed)}.
function L.act(world,kind,id,by,key)
  local p,place = world.people[by],here(world)
  local view = need(L.options(world,kind,id,by),"There is nothing to do here")
  local row
  for _,r in ipairs(view.rows) do if r.key == key then row = r end end
  need(row,"That is not possible here")
  need(row.ok,"%s",row.detail)
  if kind == "door" then
    local f = place.features[id]
    local function open(how)
      f.locked,f.barred,f.open = nil,nil,true
      W.reshape(place)
      return how
    end
    if key == "key" then
      local who,item = L.carrier(world,by,f.lock.key)
      if f.lock.once then world.items[item] = nil end
      return {text=open(p.name .. " unlocked the door" .. (f.lock.once and ". The rusty key broke" or "")),noise=60,busy=0.8}
    end
    if key == "unbar" then return {text=open(p.name .. " lifted the bar"),noise=60,busy=0.8} end
    if key == "open" then
      local text,noise = W.use(world,"door",id,by)
      return {text=text,noise=noise}
    end
    if key == "bar" then
      if f.wedged then   -- the bar does the same, and nobody could take the wedge out behind it
        f.wedged = nil
        I.give(world,by,"mm:wedge",1)
      end
      f.locked,f.barred = true,true
      W.reshape(place)
      return {text=p.name .. " barred the door",noise=60,busy=0.8}
    end
    local hard = lockHard(f)
    if key == "pick" then
      if P.chance(world,L.pickChance(p,hard)) then
        W.reward(world,8)
        Q.credit(world,by,12)
        Q.practice(world,by,"locks",3)
        return {text=open(p.name .. " picked the lock"),noise=40,busy=2.5}
      end
      Q.practice(world,by,"locks",0.8)
      if P.chance(world,40) then P.spend(world,by,"mm:picks") return {text=p.name .. " failed to pick the lock and broke a lockpick",noise=40,busy=2.5} end
      return {text=p.name .. " failed to pick the lock",noise=40,busy=2.5}
    end
    p.stamina = p.stamina-12
    if P.chance(world,L.forceChance(p,hard)) then
      f.broken = true
      return {text=open(p.name .. " broke the door down"),noise=480,busy=1.5}
    end
    local events = {}
    if P.chance(world,25) then
      events[1] = {type="damage",id=by,amount=2,region="right arm",source="The door"}
      P.harm(world,by,min(2,p.health-1),"a door",nil,events)
    end
    return {text=p.name .. " failed to break the door down",noise=480,busy=1.5,events=events}
  elseif kind == "site" then return S.act(world,place.features[id],by,key)
  elseif kind == "trap" then
    local f = place.features[id]
    local def = D.traps[f.def]
    if key == "strip" then
      f.loose = nil   -- before anything is given, so it is given once
      for _,row in ipairs(def.parts) do I.give(world,by,row[1],row[2]) end
      Q.practice(world,by,"crafting",1)
      return {text=p.name .. " took the trap apart: " .. parts(def.parts),busy=3}
    elseif key == "stone" then
      if not P.chance(world,L.stoneChance(p)) then return {text="The stone missed the trap",noise=90,busy=1} end
      Q.practice(world,by,"traps",0.6)
      Q.credit(world,by,4)
      local out = L.spring(world,id,nil,by)
      out.busy = 1
      return out
    elseif key == "smash" then
      p.stamina = p.stamina-12
      if P.chance(world,L.smashChance(p,def.hard)) then
        f.armed = false
        W.reshape(place)
        Q.credit(world,by,6)
        return {text=p.name .. " smashed the trap",noise=360,busy=1.5}
      end
      if P.chance(world,50) then
        local out = L.spring(world,id,by)
        out.busy = 1
        return out
      end
      return {text=p.name .. " failed to smash the trap",noise=360,busy=1.5}
    end
    local chance = L.disarmChance(world,by,D.traps[f.def].hard)
    local roll = P.dice(world,1000)/10
    if roll <= chance then
      f.armed,f.loose = false,true
      W.reshape(place)
      W.reward(world,8)
      Q.credit(world,by,12)
      Q.practice(world,by,"traps",3)
      return {text=p.name .. " disarmed the trap",busy=2}
    end
    Q.practice(world,by,"traps",0.8)
    if roll > chance+(100-chance)*0.6 then
      local out = L.spring(world,id,by)
      out.busy = 1
      return out
    end
    return {text=p.name .. " failed to disarm the trap, but it did not go off",busy=2}
  elseif kind == "folk" then
    local q = world.people[id]
    q.captive,q.side,q.guest = nil,"party",q.deed
    q.deed = nil
    q.tired,q.meal = 0,W.rules.town and world.clock+600 or nil
    W.joined(world,id)
    Q.prepare(world,id,I.families(world,id))
    W.tip(world,"carter")
    W.reward(world,25)
    return {text=q.name .. " goes with you. \"Marta's crates are in their store. And the king's hall has a second way in, behind a cracked wall.\"",enter=id,known=true}
  end
  local t = world.items[id]
  if key == "take" then return {text=(W.use(world,"item",id,by))} end
  local def = D.items[t.def]
  local x,y = t.x,t.y
  world.items[id] = nil
  for item,count in pairs(def.open) do world.items[I.id(world,"item")] = {def=item,location=world.active,x=x,y=y,count=count} end
  W.opened(world,t.def)
  return {text=p.name .. " broke the crate open",noise=160,busy=1}
end
return L
