-- What chests, graves and fountains hold, and what the inhabitants of Blackroot have in hand. Pure Lua: random(n) gives
-- 1..n. Everything is rolled when a floor is made and stored with it, so a reload never changes a find.
local D = require("includes/mud_and_magick/content")
local T = {}
local max,min,floor = math.max,math.min,math.floor
local function pick(random,list) return list[random(#list)] end

-- ------------------------------------------------------------ workmanship and goods
--- Out of a thousand, as in D.makes. common: the ranks. good: those who lead them. treasure: hidden or locked away.
function T.makes(k,kind)
  if kind == "common" then
    return {crude=max(0,200-25*k),fine=min(350,40+18*k),superior=min(300,max(0,(k-3)*12)),masterwork=min(200,max(0,(k-8)*6))}
  end
  return {fine=min(420,220+15*k),superior=min(330,50+14*k),masterwork=min(250,max(0,(k-2)*9))}
end
local function graded(random,makes)
  local roll = random(1000)
  for _,grade in ipairs({"crude","fine","superior","masterwork"}) do
    roll = roll-(makes[grade] or 0)
    if roll <= 0 then return grade end
  end
end
-- def, from which floor, weight.
local gear = {{"mm:sword",1,3},{"mm:mace",1,3},{"mm:spear",1,3},{"mm:bow",1,3},{"mm:leather",1,3},{"mm:round_shield",1,3},{"mm:helm",1,4},{"mm:mail",1,3},
  {"mm:greatsword",2,3},{"mm:kite_shield",2,3},{"mm:horn_bow",3,3},{"mm:wand",2,2},{"mm:staff",2,2},{"mm:marsh_boots",2,2},{"mm:plate",5,4},{"mm:hare_ring",3,1},{"mm:amber",3,1}}
local ungraded = {["mm:hare_ring"]=true,["mm:amber"]=true}
local supplies = {{"mm:healing_potion",2},{"mm:mana_potion",1},{"mm:antidote",2},{"mm:ration",4},{"mm:arrow",20},{"mm:bandage",4},{"mm:picks",3},{"mm:splint",2},{"mm:herb",3}}
--- One piece of a kind, with a grade of its own.
function T.piece(random,k,def) return {def=def,grade=not ungraded[def] and graded(random,T.makes(k,"treasure")) or nil} end
--- What a chest holds besides coins. pieces: how many weapons and pieces of armour, more: how many kinds of supplies.
function T.goods(random,k,pieces,more)
  local list,sum = {},0
  for _,g in ipairs(gear) do if k >= g[2] then sum = sum+g[3] end end
  for _=1,pieces do
    local roll = random(sum)
    for _,g in ipairs(gear) do
      if k >= g[2] then
        roll = roll-g[3]
        if roll <= 0 then list[#list+1] = T.piece(random,k,g[1]) break end
      end
    end
  end
  for _=1,more do
    local s = pick(random,supplies)
    list[#list+1] = {def=s[1],count=s[2]+floor(min(k,20)/7)}
  end
  return list
end
function T.coins(random,k,share) return floor((12+5*min(k,200)+random(10+2*min(k,200)))*share) end

-- ------------------------------------------------------------ places with a decision
-- What the water does, out of a hundred. See site.lua.
local waters = {{"mending",35},{"clear",25},{"waking",20},{"foul",20}}
--- A fountain or a grave as nobody has touched it. known: whether the company has found out what it is about.
function T.site(random,def,k)
  if def == "fountain" then
    local roll,nature = random(100),nil
    for _,w in ipairs(waters) do roll = roll-w[2] if roll <= 0 then nature = w[1] break end end
    return {kind="site",def=def,known=false,nature=nature,left=4,coins=T.coins(random,k,0.7),found=false,tried={},drunk={}}
  end
  return {kind="site",def=def,known=false,guarded=random(100) <= 60,coins=T.coins(random,k,0.6),holds=T.goods(random,k,random(100) <= 50 and 2 or 1,1),tried={}}
end

-- ------------------------------------------------------------ what enemies carry
-- Changes to the usual kit of a role: chance out of a hundred, what goes and what comes. Better and worse things turn up
-- about equally often. Weapons and armour are used, potions only carried. All of it lies with them when they fall.
local habits = {
  gwarrior={{30,"mm:sword","mm:mace"},{20,nil,"mm:leather"},{15,"mm:round_shield"},{8,nil,"mm:healing_potion"}},
  gspear={{20,nil,"mm:helm"},{25,"mm:leather"},{8,nil,"mm:healing_potion"}},
  gbrute={{30,"mm:mace","mm:greatsword"},{30,"mm:helm"},{20,"mm:leather"}},
  garcher={{20,nil,"mm:leather"},{12,"mm:bow","mm:horn_bow"},{20,"mm:dagger"}},
  gscout={{25,"mm:hood"},{20,nil,"mm:leather"},{30,"mm:antidote"}},
  gshaman={{25,nil,"mm:leather"},{25,"mm:hood"},{20,nil,"mm:mana_potion"}},
  gcaptain={{30,"mm:sword","mm:mace"},{20,"mm:kite_shield","mm:round_shield"},{25,nil,"mm:healing_potion"}},
  skeleton={{20,"mm:sword","mm:mace"},{20,"mm:sword","mm:dagger"},{12,nil,"mm:round_shield"},{10,nil,"mm:helm"}},
  bonearcher={{25,nil,"mm:dagger"},{15,nil,"mm:hood"}},
  foreman={{35,"mm:mace","mm:greatsword"},{20,"mm:helm"}},
}
--- The kit of one enemy, a new list, or nil for the usual one.
function T.kit(random,role)
  if not habits[role] then return end
  local kit = {}
  for key,v in pairs(D.kits[role]) do kit[key] = v end
  for _,h in ipairs(habits[role]) do
    if random(100) <= h[1] then
      local at = not h[2] and #kit+1
      if h[2] and type(kit[h[2]]) == "number" then kit[h[2]] = nil end
      for i=1,#kit do if kit[i] == h[2] then at = i end end
      if at and h[3] and D.items[h[3]].stack then kit[h[3]] = (kit[h[3]] or 0)+1
      elseif at and h[3] then kit[at] = h[3]
      elseif at and h[2] then table.remove(kit,at) end
    end
  end
  return kit
end
return T
