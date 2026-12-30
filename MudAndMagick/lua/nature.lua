-- Who someone is by birth and by the life they have led. It rolls race, sex, age, background and traits once, and
-- answers what race and traits add to a rule. Effects are never stored. No host objects or drawing.
local D = require("includes/mud_and_magick/content")
local K = {}
local max,min,floor = math.max,math.min,math.floor

-- ------------------------------------------------------------ effects
--- What race and traits add. See origins.lua for the words.
function K.sum(p,word)
  local race = p.race and D.races[p.race]
  local n = race and race[word] or 0
  for _,id in ipairs(p.traits or {}) do n = n+(D.traits[id][word] or 0) end
  return n
end
--- The same for what multiplies.
function K.times(p,word)
  local race = p.race and D.races[p.race]
  local n = race and race[word] or 1
  for _,id in ipairs(p.traits or {}) do n = n*(D.traits[id][word] or 1) end
  return n
end
function K.is(p,word) return p.race ~= nil and D.races[p.race][word] or false end

-- ------------------------------------------------------------ words
function K.stage(p)
  local ages = D.races[p.race].ages
  return p.age >= ages[3] and 3 or p.age >= ages[2] and 2 or 1
end
--- "Human woman, 27, hunter". Nothing for creatures and those nobody has met.
function K.line(p)
  if not p.race then return "" end
  return string.format("%s %s, %d, %s",D.races[p.race].title,p.sex,p.age,D.backgrounds[p.background].title:lower())
end
--- Rows of title and text: what the race brings, then each trait.
function K.about(p)
  local rows = {}
  if p.race then rows[1] = {title=D.races[p.race].title,text=D.races[p.race].text} end
  for _,id in ipairs(p.traits or {}) do rows[#rows+1] = {title=D.traits[id].title,text=D.traits[id].text} end
  return rows
end

-- ------------------------------------------------------------ who they are
--- The race that goes with a look. People from before there were races all look like elves.
function K.raceOf(look) return D.bodies[look] and D.bodies[look].race or "mm:elf" end

local function draw(random,order,weigh)
  local sum = 0
  for _,id in ipairs(order) do sum = sum+weigh(id) end
  local roll = random(sum)
  for _,id in ipairs(order) do
    roll = roll-weigh(id)
    if roll <= 0 then return id end
  end
end

-- Anything already in the record stays. kit: a plain kit they are given, which says something about their work.
-- plain: no traits.
local function identity(p,random,kit,plain)
  p.race = p.race or p.look and K.raceOf(p.look) or draw(random,D.raceOrder,function(id) return D.races[id].common end)
  local known = p.look and D.bodies[p.look] and D.bodies[p.look].sex
  if not p.sex and p.name then
    for sex,names in pairs(D.given[p.race]) do for _,name in ipairs(names) do if name == p.name then known = known or sex end end end
  end
  local coin = random(2) == 1 and "woman" or "man"
  p.sex = p.sex or known or coin
  local ages,roll = D.races[p.race].ages,random(100)
  local stage = roll <= 30 and 1 or roll <= 82 and 2 or 3
  p.age = p.age or ages[stage]+random(ages[stage+1]-ages[stage])-1
  local fitting = {}
  for _,id in ipairs(D.backgroundOrder) do
    local b = D.backgrounds[id]
    if not kit or b.like == kit then fitting[#fitting+1] = id end
  end
  if #fitting == 0 then fitting = D.backgroundOrder end
  p.background = p.background or draw(random,fitting,function(id) return D.backgrounds[id].home == p.race and 3 or 1 end)
  if p.traits then return end
  p.traits = {}
  if plain then return end
  local list = {}
  for i,id in ipairs(D.traitOrder) do list[i] = id end
  for _=1,random(100) <= 45 and 2 or 1 do
    local id = table.remove(list,random(#list))
    p.traits[#p.traits+1] = id
    for _,other in ipairs(D.traits[id].not_ or {}) do
      for i=#list,1,-1 do if list[i] == other then table.remove(list,i) end end
    end
  end
  table.sort(p.traits)
end

--- Make somebody new. random(n) gives 1..n. taken: names in use. The attributes have been rolled.
function K.create(p,random,kit,taken)
  identity(p,random,kit)
  local a,race = p.attributes,D.races[p.race]
  local function add(list) for name,n in pairs(list or {}) do a[name] = a[name]+n end end
  if race.lift then   -- the first of the weakest
    local least
    for _,name in ipairs(D.attributes) do if not least or a[name] < a[least] then least = name end end
    a[least] = a[least]+race.lift
  end
  add(race.attributes)
  add(D.stages[K.stage(p)].attributes)
  add({[D.backgrounds[p.background].attribute]=1})
  for _,id in ipairs(p.traits) do add(D.traits[id].attributes) end
  for _,name in ipairs(D.attributes) do a[name] = max(3,a[name]) end
  local looks = D.looks[p.race][p.sex]
  p.look = p.look or looks[random(#looks)]
  if not p.name then
    local all,free = D.given[p.race][p.sex],{}
    for _,name in ipairs(all) do if not taken[name] then free[#free+1] = name end end
    if #free == 0 then   -- a name of another people is better than two of the same
      for _,race in ipairs(D.raceOrder) do
        for _,name in ipairs(D.given[race][p.sex]) do if not taken[name] then free[#free+1] = name end end
      end
    end
    p.name = #free > 0 and free[random(#free)] or all[random(#all)]
  end
end

--- What the work of their life has taught. Never takes anything away. weapons: families they handle.
function K.school(p,weapons)
  local b = D.backgrounds[p.background]
  local more = D.stages[K.stage(p)].skill
  for skill,value in pairs(b.skills) do p.prof[skill] = max(p.prof[skill] or 0,value+more) end
  if b.trained then for family in pairs(weapons) do p.prof[family] = max(p.prof[family] or 0,15) end end
end

--- Someone from before there were races. Race follows from their look and work from what they carry. Attributes and
--- everything they have learned stay, and nobody suddenly has a trait.
function K.recall(p,random,families)
  local kit = families.bow and "archer" or families.staff and "staff" or families.spear and "spear" or families.sword and "guard" or families.mace and "crusher" or nil
  identity(p,random,kit,true)
end

-- ------------------------------------------------------------ derived values that need nothing else
local lantern = 280   -- pixels that someone with ordinary eyes sees by the light they carry
--- How far someone sees in the dark.
function K.sight(p) return floor(max(200,min(480,lantern*(1+(p.attributes.PER-10)*0.02)*K.times(p,"sight")))+0.5) end
return K
