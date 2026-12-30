-- The ability bar and targeting. It shows what the current adventurer can do, previews a target with the same
-- survey that decides the effect, and hands an order to the battle. It changes nothing by itself.
local U = require("includes/mud_and_magick/window")
local D = require("includes/mud_and_magick/content")
local Q = require("includes/mud_and_magick/growth")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local A = require("includes/mud_and_magick/magic")
local Prefs = require("includes/mud_and_magick/prefs")
local T = {}
T.__index = T
local keys = {"r","f","t","y","z","v","b"}   -- G belongs to Theatre, which sees it first
local high,top = 40,598   -- below it is a line for Level up, see roster.lua
local widths = {90,104,112}   -- for each text size, wide enough for every full title
local gold,pale,dim = {0.91,0.77,0.46},{0.94,0.94,0.86},{0.55,0.57,0.55}
local when = {
  heal="on the ally who needs it most. After a fight it only tops up people who are above half health, and keeps half of the mana",
  stop="on allies who are down or bleeding heavily",
  selfheal="below half health",
  summon="during a fight, if nothing is summoned yet",
  protect="during a fight, on the ally closest to the enemy",
  empower="during a fight, on the ally closest to the enemy",
  bless="during a fight, when an ally nearby does not have it yet",
  stance="when an enemy is close",
  mark="on the enemy they are fighting, while it is above half health",
  area="when it hits two or more enemies and no ally",
  rally="during a fight, when another ally is in range",
  crush="on an enemy in reach, if no ally would be hit",
  sweep="when it hits two or more enemies and no ally",
  shot="on enemies at a distance",
  strike="while at least half of the stamina is left",
  cantrip="on enemies at a distance. This comes before shooting a bow",
  shelter="on an ally below 35% health who is being attacked",
  escape="to get away when an enemy attacks up close",
  bash="to interrupt a caster, or on any enemy while stamina is above 60%",
  ritual="",
  cure="on the most poisoned ally. During a fight it only treats bad poisoning",
}
-- Automatic use of these stops before the last fifth of the mana, see A.plan.
local thrifty = {summon=true,protect=true,empower=true,bless=true,area=true,escape=true,heal=true,stop=true,cure=true}
T.sips = {["mm:healing_potion"]="in a fight, below a third of their health",["mm:strong_potion"]="in a fight, below a quarter of their health",["mm:mana_potion"]="in a fight, below a fifth of their mana",["mm:antidote"]="as soon as they are poisoned"}
local quickX,quickWide = 1074,48   -- the four places at hand

--- host: world(), battle(), current(), say(text), sync() copies live positions into the records.
function T.new(host) return setmetatable({host=host,page=1},T) end

--- Abilities on the visible page, and how many pages there are.
function T:slots()
  local a = self.host.current()
  if not a then return {},1 end
  local list,shown = A.list(a.p),{}
  local pages = math.max(1,math.ceil(#list/#keys))
  if self.page > pages then self.page = 1 end
  for i=1,#keys do shown[i] = list[(self.page-1)*#keys+i] end
  return shown,pages
end
function T.width() return widths[Prefs.data.text] or widths[1] end
local function left(n,wide) return 640-n*(wide+4)/2-(wide-90)/2 end   -- larger boxes stay clear of the places at hand

function T:use(ability)
  local a,world,battle = self.host.current(),self.host.world(),self.host.battle()
  local def = Q.ability(a.p,ability)
  self.aim = nil
  if def.sustained and A.sustains(world,a.id,ability) then
    local events = {}
    A.dismiss(world,a.id,ability,events)
    battle:apply(events)
    return self.host.say(a.p.name .. " ends " .. def.title)
  end
  local why = A.refusal(world,a.id,ability)
  if why then return self.host.say(why) end
  if def.target == "self" or def.target == "party" then
    local goal = {id=def.target == "self" and a.id or nil}
    if love.keyboard.isDown("lshift","rshift") then
      return battle:enqueue(a,{kind="cast",ability=ability,aim=goal})
    end
    why = battle:cast(a,ability,goal)
    if why then self.host.say(why) end
  else self.aim = {by=a.id,ability=ability} end
end

function T:toggle(ability)
  local p = self.host.current().p
  if D.abilities[ability].role == "ritual" then return self.host.say("Rituals cannot be used automatically") end
  p.auto[ability] = not p.auto[ability] or nil
  self.host.say(Q.ability(p,ability).title .. (p.auto[ability] and " will be used automatically " .. when[D.abilities[ability].role] or " will only be used when you order it"))
end

--- Returns true when the key belongs to the bar.
function T:key(key)
  local shown,pages = self:slots()
  if key == "n" and pages > 1 then self.page = self.page%pages+1 return true end
  for i,k in ipairs(keys) do
    if k == key then
      if shown[i] then self:use(shown[i]) end
      return true
    end
  end
end

function T:at(x,y)
  local shown,wide = self:slots(),T.width()
  local n = #shown
  if n == 0 or y < top or y > top+high then return end
  local i = math.floor((x-left(n,wide))/(wide+4))+1
  if i >= 1 and i <= n and x-left(n,wide)-(i-1)*(wide+4) <= wide then return shown[i],left(n,wide)+(i-1)*(wide+4)+wide/2 end
end

--- The place of the visible abilities on the screen, or nil when there are none.
function T:area()
  local n,wide = #self:slots(),T.width()
  if n > 0 then return {left(n,wide),top,left(n,wide)+n*(wide+4)-4,top+high} end
end
-- For the tour, when the current adventurer has no abilities yet: two buttons as they will look, where they will be. The
-- mouse right-clicks one, and its A comes and goes. A picture only, worked out from
-- the time. Returns its place, and without a time draws nothing.
local samples = {{"mm:power_strike","r"},{"mm:heal","f"}}
function T.example(now)
  local g,wide = love.graphics,T.width()
  local x0 = left(#samples,wide)
  local place = {x0,top,x0+#samples*(wide+4)-4,top+high}
  if not now then return place end
  local t = now%6
  local auto = t > 1.8 and t < 4.8
  g.setFont(daFont)
  for i,s in ipairs(samples) do
    local def,x,on = D.abilities[s[1]],x0+(i-1)*(wide+4),i == 2 and auto
    g.setColor(0.06,0.09,0.09) g.rectangle("fill",x,top,wide,high,3)
    g.setLineWidth(1.5)
    if on then g.setColor(gold) else g.setColor(0.35,0.4,0.4) end
    g.rectangle("line",x,top,wide,high,3)
    g.setColor(pale) g.print(def.title,x+5,top+2)
    g.setColor(gold) g.print(Prefs.label(s[2]),x+5,top+20)
    if on then g.print("A",x+20,top+20) end
    if def.mana then g.setColor(0.55,0.7,1) else g.setColor(0.6,0.8,0.5) end
    g.printf(def.mana or def.stamina,x,top+20,wide-5,"right")
  end
  local x,y = x0+wide+4+wide/2,top+18
  g.setColor(1,1,1,0.95) g.polygon("fill",x,y,x,y+13,x+9,y+9)
  if t > 1.5 and t < 1.9 or t > 4.5 and t < 4.9 then g.setColor(0.4,0.8,1) g.circle("line",x,y,7) end
  return place
end
--- Which of the four places at hand is under a point.
function T:hand(x,y)
  if y < top or y > top+high or x < quickX then return end
  local n = math.floor((x-quickX)/(quickWide+2))+1
  return n <= 4 and (x-quickX)%(quickWide+2) < quickWide and n or nil
end

--- Clicks on the bar. Left uses, right toggles smart casting. The places at hand work the same way.
function T:press(x,y,button)
  local slot = self:hand(x,y)
  if slot and self.host.current() and not self.host.current().p.owner then
    if button <= 2 then self.host.sip(self.host.current().id,slot,button == 2) end
    return true
  end
  local ability = self:at(x,y)
  if not ability then return false end
  if button == 2 and self.aim then self.aim = nil
  elseif button == 2 then self:toggle(ability)
  elseif button == 1 then self:use(ability) end
  return true
end

-- What the pointer means for the ability being aimed.
local function target(def,id,x,y)
  if def.target == "enemy" or def.target == "ally" then return {id=id} end
  return {x=x,y=y}
end

--- A click while aiming. id: the person under the pointer, if any. Right cancels.
function T:commit(button,id,x,y)
  local aim = self.aim
  if button ~= 1 then self.aim = nil return self.host.say("Cancelled") end
  local battle = self.host.battle()
  local a = battle.byId[aim.by]
  self.aim = nil
  if not a then return end
  local goal = target(D.abilities[aim.ability],id,x,y)
  if love.keyboard.isDown("lshift","rshift") then   -- after everything they are already told to do
    return battle:enqueue(a,{kind="cast",ability=aim.ability,aim=goal})
  end
  local why = battle:cast(a,aim.ability,goal)
  if why then self.host.say(why) self.aim = aim end   -- a wrong click does not end targeting
end

--- The survey under the pointer, for drawing and for tests.
function T:look(id,x,y)
  if not self.aim then return end
  local a = self.host.battle().byId[self.aim.by]
  if not a then self.aim = nil return end
  return self.host.battle():survey(a,self.aim.ability,target(D.abilities[self.aim.ability],id,x,y)),a
end

--- Range, area, everyone affected and friends at risk, on the map.
function T:preview(id,x,y,z)
  local view,a = self:look(id,x,y)
  if not view then return end
  local g,def,world = love.graphics,Q.ability(a.p,self.aim.ability),self.host.world()
  local px,py = a.d.x,a.d.y
  g.setLineWidth(1.5/z)
  g.setColor(0.8,0.85,1,0.35)
  if view.range then g.circle("line",px,py,view.range) end
  local danger = #view.risk > 0
  if danger then g.setColor(1,0.35,0.2,0.28) elseif not view.ok then g.setColor(0.6,0.6,0.6,0.2) else g.setColor(0.45,0.8,1,0.24) end
  if def.target == "circle" then
    g.circle("fill",view.x,view.y,view.radius)
    g.setColor(1,1,1,0.6) g.circle("line",view.x,view.y,view.radius)
    if def.core then g.setColor(1,1,1,0.35) g.circle("line",view.x,view.y,view.radius*def.core) end   -- full damage inside
    g.setColor(1,1,1,0.6)
    g.line(px,py,view.x,view.y)
    if view.blocked then g.setColor(1,0.4,0.3) g.line(view.x,view.y,x,y) end
  elseif def.target == "cone" then
    local middle,half = math.atan2(view.dy,view.dx),math.rad(def.angle/2)
    g.arc("fill",px,py,view.range,middle-half,middle+half)
    g.setColor(1,1,1,0.6) g.arc("line",px,py,view.range,middle-half,middle+half)
  elseif def.target == "line" and view.dx then
    local w = view.width
    g.polygon("fill",px-view.dy*w,py+view.dx*w,view.x-view.dy*w,view.y+view.dx*w,view.x+view.dy*w,view.y-view.dx*w,px+view.dy*w,py-view.dx*w)
    g.setColor(1,1,1,0.6) g.line(px,py,view.x,view.y)
  elseif def.target == "point" then g.circle("fill",x,y,16)
  elseif def.target == "place" then
    g.circle("fill",x,y,16)
    g.setColor(1,1,1,view.ok and 0.6 or 0.25) g.line(px,py,x,y)
  elseif view.x then g.setColor(1,1,1,0.5) g.line(px,py,view.x,view.y) end
  g.setLineWidth(2.5/z)
  for _,who in ipairs(view.hits) do local p = world.people[who] g.setColor(0.5,0.9,1) g.circle("line",p.x,p.y,20) end
  for _,who in ipairs(view.risk) do
    local p = world.people[who]
    g.setColor(1,0.25,0.15) g.circle("line",p.x,p.y,20) g.line(p.x-14,p.y-14,p.x+14,p.y+14)
  end
  local names = {}
  for i,who in ipairs(view.risk) do names[i] = world.people[who].name end
  local text = def.title .. ": " .. (not view.ok and view.reason or danger and (def.strike and "may hit " or "would hurt ") .. table.concat(names,", ")
    or view.far and "will move closer first" or view.blocked and "stops at the wall" or #view.hits > 1 and #view.hits .. " targets" or "click to use")
  g.setFont(daFont)
  local width = daFont:getWidth(text)/z
  g.setColor(0.05,0.07,0.08,0.9) g.rectangle("fill",x+14/z,y+12/z,width+12/z,20/z,3/z)
  if danger or not view.ok then g.setColor(1,0.6,0.45) else g.setColor(pale) end
  g.print(text,x+20/z,y+14/z,0,1/z)
end

-- Four places at hand: what lies there, how many, the key and whether it is used automatically.
function T:quick(a,mx,my)
  local g,world = love.graphics,self.host.world()
  local kit,over = P.kit(world,a.id),self:hand(mx,my)
  g.setFont(daFont)
  for n=1,4 do
    local x,item = quickX+(n-1)*(quickWide+2),kit.worn["quick" .. n]
    local t = item and world.items[item]
    local auto = t and a.p.sips and a.p.sips[t.def]
    g.setColor(0.06,0.09,0.09,0.94) g.rectangle("fill",x,top,quickWide,high,3)
    if a.phase == "drink" and t and a.draught == t.def then g.setColor(0.2,0.4,0.22,0.9) g.rectangle("fill",x,top,quickWide*(1-a.t/a.full),high,3) end
    g.setLineWidth(1.5)
    if auto then g.setColor(gold) else g.setColor(0.35,0.4,0.4) end
    g.rectangle("line",x,top,quickWide,high,3)
    if t then
      g.setColor(pale) g.print(D.items[t.def].short,x+4,top+2)
      g.printf(t.count or 1,x,top+20,quickWide-4,"right")
    end
    g.setColor(t and gold or dim) g.print("^" .. n .. (auto and " A" or ""),x+4,top+20)
  end
  local t = over and kit.worn["quick" .. over] and world.items[kit.worn["quick" .. over]]
  if not over then return end
  local lines = {"Quick slot " .. over,"Empty. Bandages, antidotes and potions are added here automatically."}
  if t then
    local def,drink = D.items[t.def],D.items[t.def].drink
    lines = {def.title .. " x" .. t.count,"Click or press Ctrl+" .. over .. (drink and " to make " .. a.p.name .. " drink one" or " to make " .. a.p.name .. " treat their own wounds")}
    if drink then
      lines[3] = drink.health and string.format("Restores %d to %d health",drink.health[1],drink.health[2]) or drink.mana and string.format("Restores %d to %d mana",drink.mana[1],drink.mana[2]) or "Cures poison"
      lines[4] = a.p.sips and a.p.sips[t.def] and "Used automatically " .. T.sips[t.def] .. ". Right-click to turn this off" or "Only used when you order it. Right-click to use it automatically " .. T.sips[t.def]
    end
  end
  local width = 0
  for _,s in ipairs(lines) do width = math.max(width,daFont:getWidth(s)) end
  local x = 1272-width-20
  g.setColor(0.05,0.075,0.08,0.97) g.rectangle("fill",x,top-10-#lines*18,width+20,#lines*18+6,4)
  for i,s in ipairs(lines) do g.setColor(i == 1 and gold or pale) g.print(s,x+10,top-7-(#lines-i+1)*18) end
end

function T:draw(mx,my)
  local a = self.host.current()
  if not a then return end
  if not a.p.owner then self:quick(a,mx,my) end
  local g,world = love.graphics,self.host.world()
  local shown,pages = self:slots()
  local n,wide = #shown,T.width()
  if n == 0 then return end
  local x0,p = left(n,wide),a.p
  g.setFont(daFont)
  for i,ability in ipairs(shown) do
    local def,x = Q.ability(p,ability),x0+(i-1)*(wide+4)
    local active = def.sustained and A.sustains(world,a.id,ability)
    local why = not active and A.refusal(world,a.id,ability)
    g.setColor(0.06,0.09,0.09,0.94) g.rectangle("fill",x,top,wide,high,3)
    if active then g.setColor(0.2,0.4,0.22,0.9) g.rectangle("fill",x,top,wide,high,3) end
    local cooling = p.cooling[ability]
    if cooling then
      g.setColor(0.3,0.3,0.34,0.8) g.rectangle("fill",x,top+high*(1-cooling/def.cooldown),wide,high*cooling/def.cooldown,3)
    end
    g.setLineWidth(1.5)
    if self.aim and self.aim.ability == ability then g.setColor(1,1,1) elseif p.auto[ability] then g.setColor(gold) else g.setColor(0.35,0.4,0.4) end
    g.rectangle("line",x,top,wide,high,3)
    g.setColor(why and dim or pale) g.print(D.abilities[ability].title,x+5,top+2)
    g.setColor(gold) g.print(Prefs.label(keys[i]),x+5,top+20)
    if cooling then g.setColor(pale) g.printf(string.format("%.0f",math.ceil(cooling)),x,top+20,wide-5,"right")
    elseif def.mana then
      local cost = A.cost(world,a.id,ability,a.stats)
      if cost > def.mana then g.setColor(1,0.6,0.45) elseif cost < def.mana then g.setColor(0.6,0.95,0.7) else g.setColor(0.55,0.7,1) end
      g.printf(cost == 0 and "free" or cost,x,top+20,wide-5,"right")
    elseif def.stamina then g.setColor(0.6,0.8,0.5) g.printf(def.stamina,x,top+20,wide-5,"right") end
    if p.auto[ability] then g.setColor(gold) g.print("A",x+20,top+20) end
    if Q.rankOf(p,ability) > 1 then g.setColor(pale) g.print(D.rankWords[Q.rankOf(p,ability)],x+36,top+20) end
  end
  if pages > 1 then g.setColor(pale) g.print(Prefs.label("n"),x0+n*(wide+4)+4,top+2) g.print(self.page .. "/" .. pages,x0+n*(wide+4)+4,top+20) end
  local used,most = A.focus(world,a.id)
  if used > 0 then g.setColor(pale) g.printf("Concentration " .. used .. " of " .. most,x0-190,top+12,180,"right") end
  local ability,middle = self:at(mx,my)
  if ability then
    local def = Q.ability(p,ability)
    local costs = {}
    local cost,time = A.cost(world,a.id,ability,a.stats),A.time(world,a.id,ability,a.stats)
    if def.mana then costs[#costs+1] = cost == 0 and "free" or cost .. " mana" .. (cost ~= def.mana and " instead of " .. def.mana or "") end
    if def.stamina then costs[#costs+1] = def.stamina .. " stamina" end
    if def.focus and def.focus > 0 then costs[#costs+1] = def.focus .. " concentration" end
    if def.cast > 0 then costs[#costs+1] = string.format("takes %.2g s",time) end
    if def.cooldown then costs[#costs+1] = def.cooldown .. " s cooldown" end
    local lines = {def.title,def.text,table.concat(costs,", "),
      def.role == "ritual" and "This cannot be used automatically" or p.auto[ability] and "Used automatically " .. when[def.role] .. ". Right-click to turn this off"
        or "Only used when you order it. Right-click to use it automatically " .. when[def.role]}
    if p.auto[ability] and cost > 0 and thrifty[def.role] then lines[#lines+1] = "Automatic use keeps 20% of the mana for emergencies" end
    local plain = #lines
    local why = A.refusal(world,a.id,ability)
    if P.fatigue(p) > 0 and def.school then lines[#lines+1] = p.name .. " is " .. P.wearyWords[P.fatigue(p)] .. ". Spells are slower" .. (cost > 0 and ", cost more mana" or "") .. " and fewer can stay active" end
    if def.sustained and A.sustains(world,a.id,ability) then lines[#lines+1] = "This is active now. Use it again to end it" elseif why then lines[#lines+1] = why end
    local rows,width = {},0
    for i,s in ipairs(lines) do
      for _,part in ipairs(U.split(s,760)) do rows[#rows+1],width = {part,i == 1 and gold or i > plain and {1,0.6,0.45} or pale},math.max(width,daFont:getWidth(part)) end
    end
    local x = math.max(8,math.min(1272-width-20,middle-width/2-10))
    g.setColor(0.05,0.075,0.08,0.97) g.rectangle("fill",x,top-10-#rows*18,width+20,#rows*18+6,4)
    for i,row in ipairs(rows) do g.setColor(row[2]) g.print(row[1],x+10,top-7-(#rows-i+1)*18) end
  end
end
return T
