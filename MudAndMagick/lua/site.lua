-- Places on a floor where a company has to decide: a strange fountain and an old grave. Pure rules, used by delve.lua.
-- What was tried, taken or done is written on the place itself, so it happens once and stays that way for everybody who
-- comes later. The record says what a place really is. options() tells no more than the company has found out.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/nature")
local A = require("includes/mud_and_magick/magic")
local H = require("includes/mud_and_magick/hollow")
local Prefs = require("includes/mud_and_magick/prefs")
local S = {near=240,titles={fountain="Fountain",grave="Grave"},labels={fountain="Look at the fountain",grave="Look at the grave"}}
local max,min,floor = math.max,math.min,math.floor
local waters = {
  mending={text="The water restores 40% of your health and cures poison",bottle="mm:healing_potion"},
  clear={text="The water restores all of your stamina and half of your mana",bottle="mm:mana_potion"},
  waking={text="The water makes you as rested as 2 hours of sleep"},
  foul={text="The water is poisoned"},
}
S.waters = waters
local function clamp(n,low,high) return max(low,min(high,n)) end
local function here(world) return world.locations[world.active] end
local function class(p,id,n) return Q.levels(p,id) > 0 and n or 0 end

-- How likely someone is to manage it. The first attempt of a person is the only one that tells them anything.
local chances = {
  sense=function(p) return 35+(p.attributes.WIS-10)*5+class(p,"mm:cleric",15) end,
  read=function(p) return 35+(p.attributes.INT-10)*5+class(p,"mm:mage",15)+K.sum(p,"deep")*2 end,
  search=function(p) return 40+(p.attributes.PER-10)*5+(p.attributes.LCK-10)*2+class(p,"mm:ranger",10) end,
  open=function(p) return 45+(p.attributes.STR-10)*6+class(p,"mm:fighter",8) end,
}
local function tried(f,key,by) return f.tried[key .. " " .. by] end
--- How good someone is at it out of a hundred, or nil and why they cannot.
function S.chance(world,f,key,by)
  local p = world.people[by]
  if not chances[key] then return end
  if tried(f,key,by) then return nil,"has already tried" end
  if key == "open" and p.stamina < 12 then return nil,"too tired" end
  return clamp(chances[key](p),5,95)
end

function S.options(world,f,by)
  local p,rows = world.people[by],{}
  if f.done then return end
  local function row(key,label,detail,ok) rows[#rows+1] = {key=key,label=label,detail=detail or "",ok=ok ~= false} end
  local function try(key,label,text)
    local n,why = S.chance(world,f,key,by)
    row(key,label,n and Prefs.odds(n,text) or p.name .. (why == "too tired" and " is " or " ") .. why,n ~= nil)
  end
  if f.def == "fountain" then
    local water = f.known and waters[f.nature]
    row("drink","Drink",f.drunk[by] and p.name .. " already drank from it" or water and "" or "nobody knows what the water does",not f.drunk[by])
    if water and water.bottle then
      local bottle = D.items[water.bottle]
      local why = f.left < 2 and "there is not enough water left" or not I.canCarry(world,by,bottle.weight) and "their pack is full"
      row("fill","Fill a bottle",why or bottle.title .. ", uses 2 drinks",not why)
    end
    if not f.known then
      try("sense","Sense danger","uses Wisdom, one try per person")
      try("read","Read the runes","uses Intelligence, one try per person")
    end
    if f.found then row("take","Take the offerings",f.coins .. " coins, but this dries up the fountain")
    else try("search","Search the rim","uses Perception, one try per person") end
    return {title=S.titles.fountain,text=(water and water.text or "Nobody knows what this water does. You can drink it to find out, or look for clues first")
      .. (f.left == 1 and ". There is 1 drink left." or ". There are " .. f.left .. " drinks left."),rows=rows}
  end
  row("honour","Pay your respects","everyone nearby gets 8% more chance to hit for 5 minutes, but the grave stays closed")
  try("open","Open the grave","uses Strength and makes noise")
  if not f.known then try("read","Read the slab","uses Intelligence, one try per person") end
  return {title=S.titles.grave,text=f.known and (f.guarded and "The slab says: \"Whoever wakes us stays with us.\" Undead will attack if you open the grave." or "The slab says: \"Rest without a watch.\" Nothing guards this grave, so it is safe to open.")
    or "There may be valuables inside, but undead may guard them. Reading the slab can tell you.",rows=rows}
end

-- The dead beside their grave. They belong to no group of the floor.
local function rise(world,f)
  local place,ids = here(world),{}
  local k = H.depth(world.active)
  local function random(n) return P.dice(world,n) end
  for i=1,1+random(2) do
    local x,y = G.settle(W.grid(place),f.x+46*math.cos(i*2.1),f.y+46*math.sin(i*2.1))
    local who = {name=D.roles.skeleton.title,role="skeleton",side="foe",location=world.active,x=x,y=y,home={x=x,y=y},band=world.active .. "/grave"}
    if k then
      local head = H.riser(random,k)
      who.name = H.name(who.name,head.level)
      ids[i] = W.enlist(world,who,head.kit,{random=random,level=head.level,makes=H.makes(k,"common"),way=H.ways.skeleton})
    else ids[i] = W.enlist(world,who,"skeleton") end
  end
  return ids
end

local function dry(f) f.done = "dry" f.left = 0 end
--- Do one of the options, which delve.lua has checked. Returns the same as its act().
function S.act(world,f,by,key)
  local p,events = world.people[by],{}
  local passed
  if chances[key] then
    passed = P.dice(world,1000)/10 <= S.chance(world,f,key,by)
    if key == "open" then p.stamina = p.stamina-12 else f.tried[key .. " " .. by] = true end
    if passed then Q.credit(world,by,8) end
  end
  local function learned() if not f.known then f.known = true W.reward(world,6) end end
  if key == "sense" or key == "read" then
    if not passed then return {text=p.name .. (key == "sense" and " did not notice anything" or " could not read it"),busy=2} end
    learned()
    return {text=f.def == "fountain" and waters[f.nature].text or f.guarded and "The slab warns that undead guard this grave" or "Nothing guards this grave, so it is safe to open",busy=2}
  elseif key == "search" then
    if not passed then return {text=p.name .. " found nothing",busy=2} end
    f.found = true
    return {text=p.name .. " found offerings under the rim: " .. f.coins .. " coins",busy=2}
  elseif key == "take" then
    p.coins = p.coins+f.coins
    local coins = f.coins
    f.coins = 0
    dry(f)
    return {text=p.name .. " took " .. coins .. " coins. The fountain dried up",busy=1}
  elseif key == "fill" then
    I.give(world,by,waters[f.nature].bottle,1)
    f.left = f.left-2
    if f.left < 1 then dry(f) end
    return {text=p.name .. " filled a bottle: " .. D.items[waters[f.nature].bottle].title:lower(),busy=1.5}
  elseif key == "drink" then
    f.drunk[by],f.left = true,f.left-1
    local text
    if f.nature == "mending" then
      local had = p.health
      p.health = min(P.maxHealth(p),had+P.maxHealth(p)*0.4)
      if p.health > had then events[1] = {type="healed",id=by,by=by,amount=p.health-had} end
      if p.poison then P.cleanse(world,by,by,nil,events) end
      text = p.name .. " drank and recovered health"
    elseif f.nature == "clear" then
      p.stamina,p.mana = P.maxStamina(p),min(P.maxMana(p),p.mana+P.maxMana(p)*0.5)
      text = p.name .. " drank and recovered stamina" .. (P.maxMana(p) > 0 and " and mana" or "")
    elseif f.nature == "waking" then
      p.tired = max(0,(p.tired or 0)-240)
      text = p.name .. " drank and is less tired"
    else
      text = P.envenom(world,by,85,nil,events) and p.name .. " drank and was poisoned" or p.name .. " spat it out in time. The water is poisoned"
    end
    learned()
    if f.left < 1 then dry(f) end
    return {text=text,busy=1.5,events=events}
  elseif key == "honour" then
    f.done = "honoured"
    for _,id in ipairs(W.party(world,true)) do
      local o = world.people[id]
      if o.state == "up" and (o.x-f.x)^2+(o.y-f.y)^2 <= S.near^2 then A.affect(world,id,"mm:blessed",by,nil,300,events) end
    end
    W.reward(world,15)
    return {text=p.name .. " paid their respects. Everyone nearby is blessed",busy=2.5,events=events}
  end
  -- open
  if not passed then return {text=p.name .. " could not move the slab",noise=300,busy=2} end
  f.done = "opened"
  local names,place = {},here(world)
  for i,t in ipairs(f.holds) do
    local x,y = G.settle(W.grid(place),f.x+34*(i-1-#f.holds/2),f.y+40)
    local item = {def=t.def,grade=t.grade,count=D.items[t.def].stack and t.count or nil,location=world.active,x=x,y=y}
    world.items[I.id(world,"item")] = item
    names[i] = W.title(item):lower()
  end
  p.coins = p.coins+f.coins
  local coins = f.coins
  f.holds,f.coins = nil,0
  local ids = f.guarded and rise(world,f) or nil
  return {text=p.name .. " opened the grave and found " .. coins .. " coins" .. (#names > 0 and ", " .. table.concat(names,", ") or "") .. (ids and ". Undead are attacking!" or ""),
    noise=300,busy=2,rise=ids}
end

--- For the map: what the company knows about it.
function S.note(f)
  if f.def == "fountain" then return f.done and "dried up" or f.known and waters[f.nature].text or "nobody knows what the water does" end
  return f.done == "opened" and "opened" or f.done and "respects paid" or f.known and (f.guarded and "guarded by undead" or "not guarded") or "closed"
end
--- Raises an error for a record that cannot be right.
function S.check(f,number,need,what)
  local function flag(v) return type(v) == "boolean" end
  need(S.titles[f.def] and flag(f.known) and type(f.tried) == "table" and not f.w,"Invalid %s",what)
  number(f.coins,0,1e6,what)
  if f.def == "fountain" then
    need(waters[f.nature] and flag(f.found) and type(f.drunk) == "table" and (f.done == nil or f.done == "dry") and (f.left == 0) == (f.done ~= nil),"Invalid %s",what)
    number(f.left,0,4,what)
  else
    need(flag(f.guarded) and (f.done == nil or f.done == "opened" or f.done == "honoured") and (f.done == "opened") == (f.holds == nil),"Invalid %s",what)
    for _,t in ipairs(f.holds or {}) do
      need(D.items[t.def] and (not t.grade or D.grades[t.grade]) and not D.items[t.def].unique,"Invalid goods in %s",what)
      number(t.count or 1,1,1e6,what)
    end
  end
end
return S
