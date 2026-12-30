-- Development tools. The mode loads this file only when QuarterMaster runs in debug mode, so normal play has neither the
-- key nor the window. Everything goes through the ordinary rules and leaves a valid world, but it does change the save.
-- A remembered case can be set up again exactly, dice included.
local D = require("includes/mud_and_magick/content")
local I = require("includes/mud_and_magick/gear")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local G = require("includes/mud_and_magick/grid")
local H = require("includes/mud_and_magick/hollow")
local U = require("includes/mud_and_magick/window")
local S = U.class(20,58,700,470)

local function sorted(t,test) local list = {} for id,v in pairs(t) do if not test or test(v) then list[#list+1] = id end end table.sort(list) return list end
local roles,items,kits = sorted(D.roles),sorted(D.items),sorted(D.kits)
local places = {}
for _,id in ipairs(sorted(W.places)) do if not id:find("mine") then places[#places+1] = id end end
for _,k in ipairs({1,2,5,8,10,15,20,30,50}) do places[#places+1] = H.id(k) end

-- ------------------------------------------------------------ rules
--- People of one kind around a point, all of one group. Returns their IDs.
function S.encounter(world,role,count,x,y)
  local grid,ids = W.grid(world.locations[world.active]),{}
  for i=1,count do
    local angle = i*2.4
    local px,py = G.settle(grid,x+(i > 1 and 40*math.cos(angle) or 0),y+(i > 1 and 40*math.sin(angle) or 0))
    ids[i] = W.recruit(world,role,world.active,px,py,world.active .. "/workshop")
  end
  return ids
end
--- A new member of the company with this equipment.
function S.person(world,kit,x,y)
  local px,py = G.settle(W.grid(world.locations[world.active]),x,y)
  return W.enlist(world,{side="party",location=world.active,x=px,y=py},D.kits[kit])
end
--- Make a world equal to another one, for a change that works on a copy.
function S.replace(world,other)
  for key in pairs(world) do world[key] = nil end
  for key,v in pairs(W.copy(other)) do world[key] = v end
end

-- ------------------------------------------------------------ window
--- host: world(), battle(), current(), chosen(), say(text), sync(), change(what,fn) commits a change to a copy,
--- middle() the map point in the middle of the view, slot() what the last checkpoint was.
function S:show()
  self.open = true
  self.role,self.item,self.kit,self.place = self.role or 1,self.item or 1,self.kit or 1,self.place or 1
  self.count,self.seed = self.count or 1,self.seed or self.host.world().seed
end
function S:cycle(key,list,name,x,y)
  local step = love.keyboard.isDown("lshift","rshift") and 10 or 1
  x = self:button("<",x,y,function() self[key] = (self[key]-1-step)%#list+1 end)
  self:text(name,x+4,y+2,U.pale,190)
  return self:button(">",x+200,y,function() self[key] = (self[key]-1+step)%#list+1 end)
end
function S:remember()
  self.host.sync()
  self.case = W.copy(self.host.world())
  love.math.setRandomSeed(self.case.seed)
  self.host.say("Case remembered")
end
function S:inspect()
  self.host.sync()
  local w = self.host.world()
  local ok,err = pcall(W.check,W.copy(w))
  local people,things,foes = 0,0,0
  for _,p in pairs(w.people) do people = people+1 if p.side == "foe" and p.state == "up" and p.location == w.active then foes = foes+1 end end
  for _ in pairs(w.items) do things = things+1 end
  local levels = 0
  for _ in pairs(w.locations) do levels = levels+1 end
  self.report = {string.format("Format %d, seed %d, dice %d, company %d",w.format,w.seed,w.dice,w.company),
    string.format("%d people, %d enemies standing here, %d items, %d places",people,foes,things,levels),
    self.host.slot(),ok and "The world is valid" or "INVALID: " .. tostring(err)}
  for _,line in ipairs(self.report) do print("[Mud and Magick] workshop: " .. line) end
end
function S:paint(world,id)
  local x,y,h = self.left+14,self.top+10,self.host
  local field = x+92
  self:text("Workshop. For development, this changes your save. Shift steps by ten",x,y,U.gold)
  self:button("Close",self.right-70,y-2,function() self:close() end)
  local function row(title) y = y+30 self:text(title,x,y+2,U.dim) return field end
  local at = self:cycle("role",roles,D.roles[roles[self.role]].title .. " (" .. roles[self.role] .. ")",row("Enemies"),y)
  at = self:button("x" .. self.count,at+6,y,function() self.count = self.count%6+1 end)
  self:button("Add enemies",at,y,function()
    h.sync()
    local mx,my = h.middle()
    for _,who in ipairs(S.encounter(world,roles[self.role],self.count,mx,my)) do h.battle():enter(who) end
  end)
  local thing = D.items[items[self.item]]
  at = self:cycle("item",items,thing.title,row("Item"),y)
  local grade = self.grade and D.gradable(thing) and D.gradeOrder[self.grade] or nil
  at = self:button(grade and D.grades[grade].title or "Ordinary",at+6,y,function() self.grade = (self.grade or 0)+1 if self.grade > #D.gradeOrder then self.grade = nil end end)
  self:button("Give item",at,y,function()
    I.give(world,id,items[self.item],thing.stack and 10 or 1,grade)
    h.battle():refresh(id)
    h.say(world.people[id].name .. " has " .. D.made(items[self.item],grade).title)
  end)
  at = self:cycle("kit",kits,kits[self.kit],row("Companion"),y)
  self:button("Add companion",at+6,y,function()
    h.sync()
    h.battle():enter(S.person(world,kits[self.kit],h.middle()))
  end)
  at = row("People")
  at = self:button("Heal all",at,y,function()
    for _,who in ipairs(W.party(world)) do
      local p = world.people[who]
      p.state,p.wounds,p.stable,p.dying,p.waking = "up",{},nil,nil,nil
      p.health,p.stamina,p.mana,p.cooling = P.maxHealth(p),P.maxStamina(p),P.maxMana(p),{}
      if not h.battle().byId[who] then h.battle():enter(who) end
    end
  end)
  at = self:button("+500 experience",at,y,function() W.reward(world,500) end)
  self:button("Bring selected here",at,y,function()
    local mx,my = h.middle()
    for i,a in ipairs(h.chosen()) do
      local px,py = G.settle(W.grid(world.locations[world.active]),mx+(i-1)*26,my)
      a.d.x,a.d.y = px,py
      h.battle():move(a,px,py)
    end
  end)
  at = self:cycle("place",places,W.places[places[self.place]].title,row("Go to"),y)
  at = self:button("Visit",at+6,y,function() h.change("Visit",function(w) W.jump(w,places[self.place]) return "Visiting " .. W.places[places[self.place]].title end) end)
  at = row("New floor")
  at = self:button("-",at,y,function() self.seed = math.max(1,self.seed-1) end)
  self:text("seed " .. self.seed,at+4,y+2,U.pale)
  at = self:button("+",at+130,y,function() self.seed = self.seed+1 end)
  self:button("Build it again from this seed",at,y,function()
    h.change("Rebuild",function(w) W.jump(w,places[self.place],self.seed) return W.places[places[self.place]].title .. " from seed " .. self.seed end)
  end)
  at = row("Time")
  for _,t in ipairs({{60,"+1 h"},{360,"+6 h"},{1440,"+1 day"}}) do at = self:button(t[2],at,y,function() world.clock = world.clock+t[1] end) end
  at = self:button("Set 08:00",at,y,function() world.clock = world.clock+(480-world.clock)%1440 end)
  self:button("Set 22:00",at,y,function() world.clock = world.clock+(1320-world.clock)%1440 end)
  at = row("Case")
  at = self:button("Remember this case",at,y,function() self:remember() end)
  at = self:button("Set it up again",at,y,self.case and function()
    local case = self.case
    if h.change("Repeat",function(w) S.replace(w,case) return "The case is set up again. Paused" end) then
      love.math.setRandomSeed(case.seed)
      Theatre.time.speed = 0   -- or it would have moved on before anybody looks
    end
  end)
  self:button("Inspect save",at,y,function() self:inspect() end)
  for i,line in ipairs(self.report or {}) do self:text(line,x,y+14+i*18,U.pale) end
end
return S
