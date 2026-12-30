-- Decisions about time: making camp, gathering, and work by hand: making, repairing, taking apart and harvesting. The forecast runs the real rules on a copy where nothing
-- can happen, so what it shows is what an undisturbed night brings.
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local X = require("includes/mud_and_magick/camp")
local T = require("includes/mud_and_magick/town")
local M = require("includes/mud_and_magick/craft")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local U = require("includes/mud_and_magick/window")
local R = U.class(330,58,1180,560)
local min = math.min
local Sky = require("includes/mud_and_magick/sky")
local S = require("includes/mud_and_magick/safety")
local Prefs = require("includes/mud_and_magick/prefs")
local gold,pale,dim,good,bad = U.gold,U.pale,U.dim,U.good,U.bad

--- host: world(), current(), rest(plan), gather(node,workers,count), craft(by,what,target,count,wait), sync().
--- node: a gathering place, or nil for a camp. page: the one of the camp to open.
function R:show(node,page)
  self.page,self.chosen,self.picks,self.worker = page or "Rest",nil,{},nil
  self.open,self.node,self.seen,self.scroll = true,node,nil,0
  self.hours = self.hours or 8
  if self.watch == nil or self.watch == "awake" then self.watch = true end
  self.count = "all"
  self.off = {}
end

-- As many people as there is room for, from the line where the wheel has moved to.
local shown = 9
function R:wheel(dy) self.scroll = math.max(0,(self.scroll or 0)-dy*2) end
function R:part(list,y,most)
  local shown = most or shown
  self.scroll = math.max(0,math.min(self.scroll or 0,#list-shown))
  if #list > shown then self:text(string.format("%d to %d of %d, scroll for more",self.scroll+1,self.scroll+shown,#list),self.right-250,y,dim) end
  local part = {}
  for i=self.scroll+1,math.min(#list,self.scroll+shown) do part[#part+1] = i end
  return part
end

local function clock(minutes) minutes = math.floor(minutes)%1440 return string.format("%02d:%02d",math.floor(minutes/60),minutes%60) end
local function span(minutes)
  return minutes >= 60 and string.format("%d h %02d min",math.floor(minutes/60),minutes%60) or string.format("%d min",minutes)
end
local function sleepy(p) return P.wearyWords[P.fatigue(p)] or P.untilTired(p) .. " h" end
-- Those the player has chosen for the watch.
function R:guards(world)
  local list = {}
  for _,id in ipairs(W.party(world,true)) do if self.eyes and self.eyes[id] then list[#list+1] = id end end
  return list
end
function R:plan(world,id)
  local minutes = self.hours == "morning" and Sky.untilHour(world.clock,Sky.morning) or self.hours == "evening" and Sky.untilHour(world.clock,Sky.evening) or self.hours*60
  local watch = self.watch
  if watch == "chosen" then watch = self:guards(world) end
  return {minutes=minutes,by=id,kind=self.watch == "awake" and "wait" or "camp",watch=watch ~= "awake" and watch,alarm=self.bells ~= false and S.count(world,"mm:alarm") > 0}
end
--- What is left of a rest that somebody interrupted, for four hours and in the same place.
function R:unfinished(world)
  local u = world.unrest
  return u and u.location == world.active and world.clock-u.clock < 240 and u.minutes or nil
end

function R:camp(world,id)
  local x,y = self.left+14,self.top+10
  self:tabs(x,y)
  self:text(W.time(world),self.right-214,y,pale,200,"right")
  y = y+30
  local function set(key) return function(v) self[key],self.seen = v,nil end end
  self:text("Rest for",x,y+2,dim)
  self:choice({{1,"1 h"},{4,"4 h"},{8,"8 h"},{"evening","Until nightfall"},{"morning","Until morning"}},self.hours,x+80,y,set("hours"))
  y = y+28
  local several = #W.party(world,true) > 1
  self:text("Watch",x,y+2,dim)
  if not several and self.watch ~= "awake" then self.watch = false end
  self:choice(several and {{true,"Take turns"},{"chosen","Select who"},{false,"No watch"},{"awake","Everyone stays awake"}} or {{false,"Sleep"},{"awake","Stay awake"}},self.watch,x+80,y,set("watch"))
  if self.watch == "chosen" then
    y = y+26
    self.eyes = self.eyes or {}
    local bx = x+80
    for _,member in ipairs(W.party(world,true)) do
      local label = world.people[member].name
      if bx+daFont:getWidth(label)+16 > self.right-10 then bx,y = x+80,y+24 end
      bx = self:button(label,bx,y,function() self.eyes[member],self.seen = not self.eyes[member] or nil,nil end,self.eyes[member])
    end
  end
  y = y+34
  local plan = self:plan(world,id)
  local key,now = plan.minutes .. plan.kind .. (type(plan.watch) == "table" and table.concat(plan.watch," ") or tostring(plan.watch)) .. id,love.timer.getTime()
  if not self.seen or self.seen.key ~= key or now-self.seen.at > 1 then
    self.host.sync()
    local trial = W.copy(world)
    plan.quiet = true
    local ok,report = pcall(X.rest,trial,plan)
    self.seen = {key=key,at=now,world=ok and trial,report=report}
  end
  local seen = self.seen
  if not seen.world then return self:text(tostring(seen.report),x,y,bad,self.right-x-20) end
  self:text("Asleep",x+150,y,dim) self:text("Health",x+250,y,dim) self:text("Mana",x+360,y,dim) self:text("Tired in",x+470,y,dim) self:text("Wounds",x+610,y,dim)
  self:tip(x+470,y,130,18,"The hours until someone gets tired, now and after the rest.")
  y = y+20
  local party = W.party(world)
  for _,i in ipairs(self:part(party,self.bottom-52,6)) do
    local member = party[i]
    local p,q = world.people[member],seen.world.people[member]
    self:text(p.name,x,y,gold)
    self:text(span(seen.report.slept[member]),x+150,y)
    self:text(string.format("%.0f  to  %.0f",math.ceil(p.health),math.ceil(q.health)),x+250,y,q.health > p.health+1 and good or pale)
    if P.maxMana(p) > 0 then self:text(string.format("%.0f  to  %.0f",p.mana,q.mana),x+360,y,q.mana > p.mana+0.5 and good or pale) end
    self:text(sleepy(p) .. "  to  " .. sleepy(q),x+470,y,q.tired < p.tired and good or P.fatigue(q) > 0 and bad or pale)
    local wounds = {}
    for i,w in ipairs(p.wounds) do wounds[i] = P.describe(w,p) end
    self:text(U.cut(table.concat(wounds,", "),self.right-x-620),x+610,y)
    self:tip(x+610,y,self.right-x-620,18,#wounds > 2 and table.concat(wounds,", ") or nil)
    y = y+20
  end
  y = y+10
  local stores,days = X.stores(world)
  local after = X.stores(seen.world)
  self:text(string.format("%d %s, enough for %.1f days%s",stores,stores == 1 and "ration" or "rations",days,after < stores and ". You will eat " .. stores-after .. " while you rest" or ""),x,y,days < 1 and bad or pale)
  y = y+20
  local splints,broken = 0,0
  for _,member in ipairs(W.party(world)) do
    splints = splints+(P.kit(world,member).count["mm:splint"] or 0)
    for _,w in ipairs(world.people[member].wounds) do if w.kind == "fracture" and not w.splint then broken = broken+1 end end
  end
  if broken > 0 and plan.kind == "camp" then
    self:text(splints >= broken and "Broken bones will be splinted before you sleep" or splints > 0 and "You do not have enough splints for every broken bone" or "A broken bone needs a splint to heal, and you have none",x,y,splints >= broken and pale or bad)
    y = y+20
  end
  y = y+4
  if not seen.view then
    local p = world.people[id]
    seen.view = S.survey(world,p.x,p.y)
  end
  local view = seen.view
  for _,row in ipairs(view.lines) do
    self:text(row[1],x,y,row[2] == "bad" and bad or row[2] == "good" and good or pale,self.right-x-14)
    y = y+18*math.max(1,math.ceil(daFont:getWidth(row[1])/(self.right-x-20)))
  end
  if not view.haven then
    local wedges,bells,bx = S.count(world,"mm:wedge"),S.count(world,"mm:alarm"),x
    y = y+4
    if bells > 0 then
      local on = self.bells ~= false
      bx = self:button("Alarm bells around the camp",bx,y,function() self.bells = not on end,on)+8
    end
    for _,way in ipairs(view.ways) do
      if way.kind == "door" and not way.wedged and not way.locked and wedges > 0 and bx < self.right-260 then
        bx = self:button("Wedge the door to the " .. way.toward,bx,y,function() self.host.wedge(id,way.id) self.seen = nil end)
      end
    end
    if bx == x then self:text("You can buy wedges to shut doors and alarm bells to wake sleeping people from Marta.",x,y,dim) end
  end
  if self.host.working() then
    self:button("Wait until the work is done",x+330,self.bottom-30,function()
      self.host.rest({minutes=1440,by=id,kind="wait",untilDone=true})
    end)
  end
  local stop = clock(world.clock+plan.minutes)
  if plan.minutes >= 1440 then stop = stop .. " (" .. span(plan.minutes) .. ")" end
  local bx = self:button((plan.kind == "wait" and "Stay awake until " or "Rest until ") .. stop,x,self.bottom-30,function()
    self.host.rest(self:plan(world,id))
  end,true)
  local left = self:unfinished(world)
  if left then
    self:button("Resume rest for " .. span(left),bx+4,self.bottom-30,function()
      local again = self:plan(world,id)
      again.minutes = left
      self.host.rest(again)
    end)
  end
end

function R:gathering(world,id)
  local node = world.locations[world.active].features[self.node]
  if not node or node.kind ~= "node" or node.left < 1 then return self:close() end
  local def,item = D.nodes[node.def],D.items[node.def]
  local x,y = self.left+14,self.top+10
  self:text(def.title,x,y,gold)
  self:text(string.format("%d of %d left. %s",node.left,node.full,def.regrow and "It grows back over time" or "It does not grow back"),x+120,y,dim)
  y = y+30
  self:text("Workers",x,y+2,dim)
  local workers,bx = {},x+80
  for i,member in ipairs(W.party(world,true)) do
    local on = not self.off[member]
    if on then workers[#workers+1] = member end
    local label = i .. " " .. world.people[member].name
    if bx+daFont:getWidth(label)+16 > self.right-10 then bx,y = x+80,y+24 end
    bx = self:button(label,bx,y,function() self.off[member] = on or nil end,on)
  end
  y = y+28
  self:text("Take",x,y+2,dim)
  self:choice({{1,"1"},{3,"3"},{6,"6"},{"all","All"}},self.count,x+80,y,function(v) self.count = v end)
  y = y+36
  if #workers == 0 then return self:text("Select at least one person to do the work",x,y,dim) end
  local plan = X.estimate(world,node,workers,self.count ~= "all" and self.count or nil)
  self:text(string.format("%d %s, %.1f kg, worth about %s",plan.count,item.title:lower(),plan.count*item.weight,T.money(math.floor(plan.count*item.value))),x,y)
  self:text(string.format("This takes about %s%s",span(plan.minutes),plan.limit == "everything here" and " and leaves nothing behind" or plan.limit and ". They cannot carry more than this" or ""),x,y+20)
  y = y+50
  for _,i in ipairs(self:part(workers,self.bottom-52)) do
    local member = workers[i]
    local p = world.people[member]
    self:text(string.format("%s   %d %s   %.0f min each%s",p.name,plan.shares[i],plan.shares[i] == 1 and "piece" or "pieces",1/X.speed(world,member,node),
      def.tool and (X.tool(world,member,def.tool) and "   with a miner's pick" or "   no miner's pick, takes 3 times as long") or ""),x,y,pale)
    y = y+20
  end
  self:lines("They keep working while you play, and stop if they are attacked. To skip ahead, press " .. Prefs.label("k") .. " and click Wait until the work is done.",x,y+10,self.right-x-14,dim)
  if plan.count > 0 then
    self:button("Start",x,self.bottom-30,function() self.host.gather(self.node,workers,self.count ~= "all" and self.count or nil) end,true)
  end
end

function R:paint(world,id)
  if self.node then self:gathering(world,id) elseif self.page == "Rest" then self:camp(world,id) else self:craft(world,id) end
end

-- ------------------------------------------------------------ work by hand
local pages = {{"Rest","Rest"},{"Make","Make"},{"Repair","Repair"},{"Take apart","Take apart"},{"Harvest","Harvest"}}
function R:tabs(x,y)
  self:choice(pages,self.page,x,y,function(v) self.page,self.chosen,self.scroll,self.worker = v,nil,0,nil end)
end
-- Who is best at it, unless the player says otherwise.
local skills = {Repair="crafting",["Take apart"]="crafting",Harvest="gathering"}
function R:hand(world,recipe)
  if self.worker and world.people[self.worker] and world.people[self.worker].state == "up" and world.people[self.worker].side == "party" then return self.worker end
  local best,most
  for _,id in ipairs(W.party(world,true)) do
    local p = world.people[id]
    local n = Q.skill(p,recipe and D.recipes[recipe].skill or skills[self.page])*0.5+(p.attributes.INT-10)*2+(p.job and -1000 or 0)
    if not most or n > most then best,most = id,n end
  end
  return best
end
local function percent(n)
  -- P.chance rolls in tenths of a percent. Never round a real risk down to zero.
  if n > 0 and n < 1 then return string.format("%.1f%%",math.floor(n*10)/10) end
  return string.format("%.0f%%",n)
end
-- The last lines of every page: who does it, and the two ways to begin.
function R:order(world,who,what,target,count,ready)
  local x,y = self.left+14,self.bottom-30
  local function start(wait) return ready and function() self.host.craft(who,what,target,count,wait) end or nil end
  x = self:button("Start",x,y,start(false),ready)
  x = self:button("Start and wait until it is done",x,y,start(true))
  self:text(world.people[who].job and world.people[who].name .. " is " .. M.label(world,world.people[who].job) .. " and will stop that to do this"
    or "They keep working while you play. Moving them cancels the work, a fight only pauses it",x+6,y+2,dim,self.right-x-20)
end
function R:who(world,who,y)
  self:text("Worker",self.left+14,y+2,dim)
  self:people(W.party(world,true),who,self.left+80,y,self.right-self.left-94,function(id) self.worker = id end)
end

function R:making(world,y)
  local x = self.left+14
  self.chosen = self.chosen and D.recipes[self.chosen] and self.chosen or D.recipeOrder[1]
  local who = self:hand(world,self.chosen)
  for _,id in ipairs(D.recipeOrder) do
    local r,n = D.recipes[id],M.possible(world,who,id)
    self:button(D.items[r.makes].title .. (r.count > 1 and " x" .. r.count or ""),x,y,function() self.chosen = id end,self.chosen == id,D.items[r.makes].title)
    local px = x+190
    for i,row in ipairs(M.needs(world,id)) do
      local have = M.free(world,who,row[1])
      local text = string.format("%d %s (%d)%s",row[2],(row[2] == 1 and D.items[row[1]].title:lower():gsub("herbs$","herb") or D.items[row[1]].title:lower()),have,i < #M.needs(world,id) and "," or "")
      self:text(text,px,y+2,have >= row[2] and pale or bad)
      px = px+daFont:getWidth(text)+10
    end
    self:text(n > 0 and "enough for " .. n or "",self.right-160,y+2,n > 0 and good or dim,146,"right")
    y = y+23
  end
  y = y+6
  self:who(world,who,y)
  y = y+27
  local r,odds,n = D.recipes[self.chosen],M.odds(world,who,self.chosen),M.possible(world,who,self.chosen)
  self:text("Batches",x,y+2,dim)
  self:choice({{1,"1"},{3,"3"},{6,"6"},{"all","All"}},self.count,x+66,y,function(v) self.count = v end)
  local count = self.count == "all" and n or min(self.count,n)
  y = y+27
  self:text(string.format("%s skill: %.0f (%s). One batch takes %.0f minutes%s",r.skill:gsub("^%l",string.upper),Q.skill(world.people[who],r.skill),Q.rank(Q.skill(world.people[who],r.skill)):lower(),odds.minutes,
    count > 1 and ", all of them " .. span(math.ceil(count*odds.minutes)) or ""),x,y)
  self:text(odds.spoils < 0.1 and "This never fails" or percent(odds.spoils) .. " chance to fail and lose the " .. (self.chosen == "mm:strong_potion" and "herbs. You keep the heart" or "materials"),x,y+18,odds.spoils >= 25 and bad or pale)
  self:text(string.format("%s chance to make %d extra",percent(odds.more),M.bonus(r)),x+470,y+18,good)
  self:text(n < 1 and "You do not have enough materials. Only what people nearby are carrying counts" or r.fire and world.active ~= "mm:town" and "Away from the frontier camp, each batch also uses 1 wood for the fire"
    or "Locked items and favourites are not used",x,y+36,dim)
  self:order(world,who,"make",self.chosen,count,count > 0)
end

function R:repairing(world,y)
  local x,who = self.left+14,self:hand(world)
  self:who(world,who,y)
  y = y+28
  local list = {}
  for _,id in ipairs(W.party(world)) do
    local o,p = world.people[id],world.people[who]
    if (o.x-p.x)^2+(o.y-p.y)^2 <= M.reach^2 then
      for _,item in ipairs(I.carried(world,id)) do
        local plan = (world.items[item].wear or 0) > 5 and M.repair(world,who,item)
        if plan then list[#list+1] = {item=item,holder=id,plan=plan} end
      end
    end
  end
  if #list == 0 then
    return self:text(world.rules.durability == "off" and "Equipment does not get damaged in this world" or world.people[who].name .. " cannot repair any of your equipment. The smith at the frontier camp can repair everything. Light damage on equipped items is also repaired automatically when you rest for at least 4 hours.",x,y,dim,self.right-x-20)
  end
  local found
  for _,row in ipairs(list) do if row.item == self.chosen then found = row end end
  if not found then found,self.chosen = list[1],list[1].item end
  for _,i in ipairs(self:part(list,self.bottom-74)) do
    local row = list[i]
    local t,plan = world.items[row.item],row.plan
    self:button(U.cut(W.title(t),180),x,y,function() self.chosen = row.item end,self.chosen == row.item)
    self:text(U.cut(world.people[row.holder].name,100),x+210,y+2)
    self:text(string.format("%.0f%%  to  %.0f%%",100-plan.before,100-plan.after),x+320,y+2,good)
    local have = M.free(world,who,plan.stuff)
    self:text(string.format("%d %s (%d)",plan.count,D.items[plan.stuff].title:lower(),have),x+450,y+2,have > 0 and pale or bad)
    self:text(span(math.ceil(plan.count*plan.minutes)),self.right-130,y+2,pale,116,"right")
    y = y+23
  end
  self:text("This does not repair an item completely. The smith at the frontier camp can do that",x,self.bottom-52,dim)
  self:order(world,who,"mend",found.item,nil,M.free(world,who,found.plan.stuff) > 0)
end

function R:stripping(world,y)
  local x,who = self.left+14,self:hand(world)
  self:who(world,who,y)
  y = y+28
  local list,picked,junk = {},{},{}
  for _,id in ipairs(W.party(world)) do
    for _,item in ipairs(I.carried(world,id)) do
      if M.loose(world,who,item) then
        list[#list+1] = {item=item,holder=id}
        if world.items[item].mark == "junk" then junk[#junk+1] = item end
        if self.picks[item] then picked[#picked+1] = item end
      end
    end
  end
  if #list == 0 then return self:lines("Nobody nearby has anything to take apart. Equipped items, locked items and favourites are not listed.",x,y,self.right-x-14,dim) end
  local minutes,chance = M.salvage(world.people[who])
  for _,i in ipairs(self:part(list,self.bottom-74)) do
    local row = list[i]
    local t,parts = world.items[row.item],{}
    for k,part in ipairs(D.parts[t.def]) do parts[k] = part[2] .. " " .. D.items[part[1]].title:lower() end
    self:button(U.cut(W.title(t),180),x,y,function() self.picks[row.item] = not self.picks[row.item] or nil end,self.picks[row.item],W.title(t))
    self:text(U.cut(world.people[row.holder].name,100),x+210,y+2)
    self:text("up to " .. table.concat(parts,", "),x+320,y+2)
    self:text((t.mark == "junk" and "junk   " or "") .. string.format("worth %.0f",I.def(t).value),self.right-160,y+2,dim,146,"right")
    y = y+23
  end
  local bx = self:button("All junk",x,self.bottom-55,#junk > 0 and function() for _,item in ipairs(junk) do self.picks[item] = true end end or nil)
  self:text(#picked == 0 and "Select the items to take apart. This destroys them" or string.format("%d selected, takes %s. %s chance to get each material, at least one per item",#picked,span(math.ceil(#picked*minutes)),percent(chance)),
    bx+6,self.bottom-53,#picked > 0 and pale or dim)
  self:order(world,who,"strip",picked,nil,#picked > 0)
end

function R:harvesting(world,y)
  local x,who = self.left+14,self:hand(world)
  self:who(world,who,y)
  y = y+28
  local list,found = M.carcasses(world,who),nil
  if #list == 0 then return self:lines("There is no carcass nearby that you can harvest. Some wolves have a heart that you can cut out within 4 hours of killing them.",x,y,self.right-x-14,dim) end
  for _,row in ipairs(list) do if row.id == self.chosen then found = row end end
  if not found then found,self.chosen = list[1],list[1].id end
  for _,i in ipairs(self:part(list,self.bottom-74)) do
    local row = list[i]
    self:button(world.people[row.id].name .. ", " .. D.items[row.def].title:lower(),x,y,function() self.chosen = row.id end,self.chosen == row.id)
    self:text("spoils in " .. span(math.floor(row.left)),x+240,y+2,row.left < 60 and bad or pale)
    y = y+23
  end
  local minutes,chance = M.cutting(world,who)
  local left = math.ceil(minutes*(1-world.people[found.id].prize.done))
  self:lines(string.format("This takes %s and has a %s chance to work. You only get one try.%s",span(left),percent(chance),M.blade(world,who) and "" or " A sword or dagger would halve the time and raise the chance by 20%."),x,self.bottom-68,self.right-x-14,chance < 50 and bad or pale)
  self:order(world,who,"cut",found.id,nil,left <= found.left)
end

function R:craft(world,id)
  local x,y = self.left+14,self.top+10
  self:tabs(x,y)
  self:text(W.time(world),self.right-214,y,pale,200,"right")
  y = y+32
  if self.page == "Make" then self:making(world,y) elseif self.page == "Repair" then self:repairing(world,y)
  elseif self.page == "Take apart" then self:stripping(world,y) else self:harvesting(world,y) end
end
return R
