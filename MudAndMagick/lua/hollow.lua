-- Hollowdeep: a dungeon without a last floor. What lies on a floor, who lives there and what they own follows from the
-- seed of the world and the depth alone, never from how strong the party is or which floors it has seen before.
-- Every fifth floor has a master with a hoard, and a shaft to the camp behind them. Pure Lua: random(n) gives 1..n.
-- The rules that change a world are in deep.lua.
local V = require("includes/mud_and_magick/cavern")
local T = require("includes/mud_and_magick/treasure")
local H = {every=5,crowd=24}   -- a master on every floor that divides by this, and the most people on one floor
local max,min,floor = math.max,math.min,math.floor

function H.id(k) return string.format("mm:deep_%d",k) end
--- How deep a place of Hollowdeep lies, or nil for any other place.
function H.depth(id)
  local k = type(id) == "string" and id:match("^mm:deep_([1-9]%d*)$")
  return k and #k <= 9 and tonumber(k) or nil
end
function H.milestone(k) return k%H.every == 0 end
--- Minutes through the shaft. On foot it is ten for each floor, and the way across.
function H.ride(k) return 15+2*k end
-- Streams of chance far away from those of everything else. people(g): for those who moved in as the g-th lot.
function H.stream(k) return 2^22+k*1000 end
function H.people(k,g) return H.stream(k)+1+(g-1)%800 end

local function pick(random,list) return list[random(#list)] end

-- ------------------------------------------------------------ themes
local themes = {"cave","warren","mine","keep","hall"}
H.words = {cave="deep caves",warren="warrens",mine="old mine",keep="barracks",hall="sunken halls"}
--- Five floors in a row have all five themes, in an order of their own in every world.
function H.theme(seed,k)
  local band = floor((k-1)/5)
  local state = (seed%1000003*7919+band*10007+4243)%2147483646+1
  for _=1,6 do state = state*48271%2147483647 end
  local list = {}
  for i,t in ipairs(themes) do list[i] = t end
  for i=5,2,-1 do
    state = state*48271%2147483647
    local j = floor(state/2147483647*i)+1
    list[i],list[j] = list[j],list[i]
  end
  return list[(k-1)%5+1]
end

H.makes,H.goods,H.coins = T.makes,T.goods,T.coins
--- The hoard of the g-th master of a floor.
function H.hoard(random,k) return {coins=H.coins(random,k,2.5),holds=H.goods(random,k,3,2)} end

-- ------------------------------------------------------------ the way a floor is laid out
local looks = {
  cave={shape="cave",torches=30,props={"stalagmites","mushrooms","bones"},crowded=2},
  warren={shape="cave",torches=65,props={"bed","barrel","crates","bones","rack"},crowded=3},
  mine={shape="hall",torches=25,props={"rails","cart","beam","bones","bones"},crowded=3},
  keep={shape="hall",torches=75,props={"rack","table","barrel","banner","crates"},crowded=3},
  hall={shape="hall",torches=50,props={"banner","rack","table","bones"},crowded=3},
}
local snares = {{"mm:bells",1},{"mm:dart",1},{"mm:rocks",2},{"mm:flame",4}}
--- plain: a floor from before cracked walls were hidden and fountains and graves were there. It stays as it was.
function H.plan(random,k,theme,plain)
  local plan = {plain=plain,depth=k,sites={{"fountain",35},{"grave",30}}}
  for key,v in pairs(looks[theme]) do plan[key] = v end
  plan.up = k == 1 and {kind="stairs",to="mm:town",arrive="hollow",minutes=25,label="Leave Hollowdeep"}
    or {kind="stairs",to=H.id(k-1),arrive="down",minutes=10,label="Climb to floor " .. k-1}
  plan.down = {kind="stairs",to=H.id(k+1),arrive="up",minutes=10,label="Descend to floor " .. k+1}
  plan.loops,plan.traps,plan.dead = random(2),{},{}
  local known = {}
  for _,t in ipairs(snares) do if k >= t[2] then known[#known+1] = t[1] end end
  for i=1,min(5,1+floor((k+random(3))/4)) do plan.traps[i] = pick(random,known) end
  if random(100) <= 40 then plan.shortcut = true end
  if random(100) <= 35 then plan.lost = {{"mm:ration",2+random(3)},{"mm:bandage",1+random(3)}} end
  if H.milestone(k) then
    plan.throne,plan.gate,plan.hoard = true,{close="door"},H.hoard(random,k)
    plan.lift = {kind="stairs",to="mm:town",arrive="shaft",minutes=H.ride(k),label="Take the shaft to the frontier camp",sealed=true,lift=k}
  elseif random(100) <= 65 then
    plan.key = "mm:old_key"
    plan.dead[1] = {id="vault",close="lock",lock={key="mm:old_key",hard=min(70,18+2*k),once=true},post="vault_post",furniture=theme == "mine" and "cart" or "rack",
      chest=H.coins(random,k,1.4),holds=H.goods(random,k,2,1)}
  end
  if random(100) <= 30 then plan.dead[#plan.dead+1] = {id="refuge",close="bar",cot=true,props={"bed","barrel"}}
  else plan.dead[#plan.dead+1] = {id="cache",close=random(100) <= 50 and "wall" or "door",chest=H.coins(random,k,0.8),holds=H.goods(random,k,random(100) <= 35 and 1 or 0,2)} end
  return plan
end

-- ------------------------------------------------------------ who lives there
-- way: how they fight, which decides what they learn and wear.
local ways = {gwarrior="front",gspear="pike",gbrute="heavy",garcher="archer",gshaman="shaman",gscout="knife",gcaptain="lead",
  raider="front",reaver="pike",brigand="heavy",brute="heavy",poacher="archer",healer="cleric",hexer="mage",cutthroat="knife",lookout="knife",captain="lead",
  skeleton="front",bonearcher="archer",foreman="heavy",wolf="beast",rat="beast",gwarden="lead",owarden="lead",uwarden="lead"}
H.ways = ways
local classes = {front={"mm:fighter"},pike={"mm:fighter"},heavy={"mm:fighter"},lead={"mm:fighter"},knife={"mm:ranger","mm:fighter"},archer={"mm:ranger"},beast={"mm:fighter"},
  cleric={"mm:cleric"},mage={"mm:mage"},shaman={"mm:cleric","mm:mage"}}
H.classes = classes
-- What they have learned at which level, besides what their role knows anyway.
H.lessons = {
  front={{"mm:shield_wall",2},{"mm:shield_bash",4},{"mm:toughness",5},{"mm:power_strike",7},{"mm:second_wind",9}},
  pike={{"mm:power_strike",2},{"mm:toughness",5},{"mm:weapon_drill",7},{"mm:second_wind",9}},
  heavy={{"mm:power_strike",2},{"mm:cleave",4},{"mm:toughness",5},{"mm:weapon_drill",8}},
  lead={{"mm:power_strike",1},{"mm:rally",2},{"mm:ground_slam",3},{"mm:cleave",4},{"mm:toughness",5},{"mm:shield_bash",6},{"mm:second_wind",8}},
  knife={{"mm:quick_hands",3},{"mm:fleet_foot",5}},
  archer={{"mm:keen_eye",2},{"mm:aimed_shot",3},{"mm:volley",6},{"mm:hunters_mark",8}},
  cleric={{"mm:sacred_flame",1},{"mm:bless",4},{"mm:ward",6},{"mm:sanctuary",7}},
  mage={{"mm:frost_cone",1},{"mm:mage_armour",3},{"mm:fireball",5},{"mm:lightning",7},{"mm:blink",9}},
  shaman={{"mm:sacred_flame",2},{"mm:bless",5},{"mm:fireball",8},{"mm:lightning",11}},
  beast={{"mm:toughness",6}},
}
-- Which attribute grows with their levels, in turn.
H.gains = {front={"CON","STR"},pike={"STR","CON"},heavy={"STR","CON"},lead={"CON","STR"},knife={"DEX","CON"},archer={"DEX","PER"},beast={"CON","DEX"},
  cleric={"WIS","CON"},mage={"INT","CON"},shaman={"WIS","CON"}}

--- The level of ordinary fighters at a depth. It never stops rising, up to what the rules allow.
function H.level(k) return min(44,1+floor(k*0.75)) end
-- Whether they wear plate, mail or leather. Heavy fighters get it first.
local function body(random,k,way)
  local plate = k >= 5 and min(way == "lead" and 85 or 60,(k-4)*(way == "lead" and 14 or 6)+(way == "lead" and 25 or 0)) or 0
  local mail = min(90,k*9)
  if random(100) <= plate then return "mm:plate" end
  return random(100) <= mail and "mm:mail" or "mm:leather"
end
local function outfit(random,k,way)
  local kit = {}
  local function add(...) for _,def in ipairs({...}) do kit[#kit+1] = def end end
  if way == "beast" then return end
  if way == "front" or way == "lead" then
    add(random(100) <= 65 and "mm:sword" or "mm:mace",(way == "lead" or random(100) <= 10+k*5) and "mm:kite_shield" or "mm:round_shield",body(random,k,way))
  elseif way == "pike" then add("mm:spear",body(random,k,way))
  elseif way == "heavy" then add(random(100) <= min(70,20+4*k) and "mm:greatsword" or "mm:mace",body(random,k,way))
  elseif way == "knife" then add("mm:dagger","mm:leather","mm:hood") kit.off = k >= 3 and "mm:dagger" or nil
  elseif way == "archer" then
    add(random(100) <= min(80,(k-2)*8) and "mm:horn_bow" or "mm:bow","mm:dagger",random(100) <= min(60,(k-6)*6) and "mm:mail" or "mm:leather")
    kit["mm:arrow"] = 14+random(8)
  else add("mm:staff",k >= 3 and "mm:leather" or "mm:hood") kit["mm:bandage"] = 1 end
  if (way == "front" or way == "pike" or way == "heavy") and random(100) <= min(85,15+7*k) or way == "lead" then add("mm:helm") end
  if way == "lead" then add("mm:horn") kit["mm:healing_potion"] = 1+floor(min(k,20)/10) end
  if way == "knife" and random(100) <= 40 then kit["mm:antidote"] = 1 end
  if random(100) <= min(25,2*k) then kit["mm:healing_potion"] = (kit["mm:healing_potion"] or 0)+1 end
  return kit
end

local peoples = {
  goblins={front={"gwarrior"},pike={"gspear"},heavy={"gbrute"},archer={"garcher"},cast={"gshaman"},knife={"gscout"},lead="gcaptain",master="gwarden"},
  outlaws={front={"raider"},pike={"reaver"},heavy={"brute","brigand"},archer={"poacher"},cast={"healer","hexer"},knife={"cutthroat"},lead="captain",master="owarden"},
  undead={front={"skeleton"},pike={"skeleton"},heavy={"foreman"},archer={"bonearcher"},cast={"bonearcher"},knife={"skeleton"},lead="foreman",master="uwarden"},
}
local natives = {cave={"goblins"},warren={"goblins"},mine={"undead"},keep={"outlaws"},hall={"outlaws","undead","goblins"}}
local beasts = {cave={"wolf","rat"},warren={"rat","wolf"},mine={"rat"},keep={"wolf"},hall={"rat"}}
local first = {"Morg","Ulfa","Skarn","Veshka","Brond","Ilsa","Gorrim","Thane","Yrsa","Dagor","Mirel","Hask","Orla","Ragnok","Sune","Velk"}
local second = {"the Flayer","Bonebreaker","the Quiet","Ironjaw","the Pale","Oathless","the Hungry","Blackhand","Longknife","the Patient","Halfcrown","the Unburied"}
local seasoned = {{26,"Dread"},{17,"Elite"},{10,"Veteran"},{5,"Seasoned"}}

-- Line-ups for a group of up to five. The deeper, the more they complete each other.
local shapes = {
  {{"front","archer"},{"pike","front"},{"knife","archer"}},
  {{"front","archer","front"},{"pike","front","archer"},{"heavy","cast"},{"front","pike","cast"}},
  {{"front","pike","archer","cast"},{"heavy","front","archer","archer"},{"front","front","pike","cast"}},
  {{"front","heavy","pike","archer","cast"},{"front","front","archer","archer","cast"},{"heavy","heavy","front","cast","archer"}},
}
--- The g-th lot of inhabitants of a floor: groups of id, stance, at or far, and heads of role, level, name and kit.
function H.roster(random,k,theme,g)
  local folk = peoples[pick(random,natives[theme])]
  local usual,groups = H.level(k),{}
  local function head(way,more,boss)
    local role = way == "lead" and folk.lead or way == "master" and folk.master or pick(random,folk[way] or {way})
    if way == "beast" then role = pick(random,beasts[theme]) end
    local level = max(way == "beast" and 0 or 1,min(48,usual+(more or 0)+random(3)-2))
    return {role=role,level=level,kit=outfit(random,k,ways[role]),good=way == "lead" or boss,boss=boss,
      name=boss and pick(random,first) .. " " .. pick(random,second) or nil}
  end
  local total = 0
  --- first: the one who leads them, on top of the others but never a sixth.
  local function group(id,stance,where,shape,first)
    local heads = {first}
    for _,way in ipairs(shape) do if #heads < 5 then heads[#heads+1] = head(way) end end
    if total+#heads > H.crowd then return end   -- a floor has room for so many
    total = total+#heads
    groups[#groups+1] = {id=id,stance=stance,at=where.at,far=where.far,heads=heads}
  end
  local function shape()
    local size = min(#shapes,1+floor((k+random(4)-1)/6))
    return pick(random,shapes[size])
  end
  if H.milestone(k) then
    group("master","camp",{at="throne"},shape(),head("master",3+floor(k/10),true))
  elseif g == 1 then group("post","camp",{at=random(2) == 1 and "vault_post" or "down",far=24},shape()) end
  if not H.milestone(k) and k >= 3 and random(100) <= 30 then
    group("captain","camp",{far=26},shape(),head("lead",2))
  end
  group("patrol","patrol",{far=22},shape())
  group("hearth","camp",{far=24},shape())
  if random(100) <= 55 then
    local pack = {}
    for i=1,1+random(2)+(k >= 10 and 1 or 0) do pack[i] = "beast" end
    group("pack",random(2) == 1 and "sleep" or "camp",{far=18},pack)
  end
  if k >= 4 or random(2) == 1 then group("sleepers","sleep",{far=20},shape()) end
  if k >= 15 then group("reserve","camp",{far=26},shape()) end
  return groups
end
--- Somebody who climbs out of an old grave.
function H.riser(random,k) return {level=max(1,min(48,H.level(k)+random(3)-2)),kit=outfit(random,k,"front")} end
--- Somebody who roams at night: an animal where there are any, or a scout.
function H.stray(random,k,theme)
  local way = random(3) == 1 and "front" or "beast"
  local folk = peoples[pick(random,natives[theme])]
  local role = way == "beast" and pick(random,beasts[theme]) or pick(random,folk.front)
  return {role=role,level=max(way == "beast" and 0 or 1,min(48,H.level(k)+random(3)-2)),kit=outfit(random,k,ways[role])}
end
function H.name(title,level)
  for _,s in ipairs(seasoned) do if level >= s[1] then return s[2] .. " " .. title:sub(1,1):lower() .. title:sub(2) end end
  return title
end

-- ------------------------------------------------------------ the places
--- How much a beaten enemy teaches here. Deep floors are crowded with strong ones, so each counts for less. At a depth
--- that suits a company a floor is about half a level, on floors far above it a small part of one.
function H.lesson(k) return max(0.13,0.30-0.02*k) end
local places = {}
--- The definition of a floor, the same whenever it is asked for. It says nothing about any one world.
function H.place(k)
  places[k] = places[k] or {title="Hollowdeep " .. k,size=2048,stream=H.stream(k),site="Hollowdeep",depth=k,lesson=H.lesson(k),
    garrison=H.milestone(k) and H.id(k-1) or nil,
    layout=function(random,seed,plain)
      local theme = H.theme(seed,k)
      local features,items,extra = V.floor(random,H.plan(random,k,theme,plain))
      extra.theme = theme
      return features,items,extra
    end}
  return places[k]
end

--- The way in and the head of the shaft, west of the camp. Nobody has used the shaft for a long time.
function H.entrances(place)
  local mid = place.size/2
  return {hollow={kind="stairs",x=mid-800,y=mid+110,to=H.id(1),arrive="up",minutes=25,label="Enter Hollowdeep"},
    shaft={kind="stairs",x=mid-790,y=mid-390,to=H.id(H.every),arrive="lift",minutes=H.ride(H.every),label="Go down the old shaft",sealed=true,shaft=true}}
end
return H
