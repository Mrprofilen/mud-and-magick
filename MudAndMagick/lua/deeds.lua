-- Work that people of the camp pay for. What happened in the world, what was agreed and what was paid are looked at
-- separately, so an early kill, a missing agreement or a second report cannot confuse them. Pure rules.
-- world.deeds[id] = {state = "open", "taken" or "done", company, since, due, count, opened, outcome, paid}
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local W = require("includes/mud_and_magick/world")
local T = require("includes/mud_and_magick/town")
local J = {}
local crates = 3

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end
local function record(world,id)
  world.deeds[id] = world.deeds[id] or {state="open",count=0,opened=0,paid=0}
  return world.deeds[id]
end
J.record = record

-- ------------------------------------------------------------ what happened
--- The king's record, once somebody has met him.
function J.king(world) for id,p in pairs(world.people) do if p.role == "king" then return p,id end end end
--- The captive of a task, wherever they are now, and how things stand: held, along, home or dead. nil: not found yet.
function J.captive(world,deed)
  for id,p in pairs(world.people) do
    if p.deed == deed or p.guest == deed or p.rescued == deed then
      return p,p.state == "dead" and "dead" or p.captive and "held" or p.guest and "along" or "home",id
    end
  end
end
-- Things of one kind that the party has with it.
local function carried(world,def)
  local list = {}
  for _,id in ipairs(W.party(world)) do
    for _,item in ipairs(I.carried(world,id)) do if world.items[item].def == def then list[#list+1] = item end end
  end
  return list
end
J.carried = carried

local function late(world,r) return r.due ~= nil and world.clock > r.due end

--- One line about where a task stands, for the journal and the person who gave it.
function J.status(world,id)
  local def,r = D.deeds[id],record(world,id)
  if r.state == "done" then return J.ending(world,id) end
  if id == "mm:carter" then
    local _,how = J.captive(world,id)
    return how == "along" and "Dunstan is with you. Bring him to the frontier camp." or how == "home" and "Dunstan is home. Talk to Ysolde."
      or how == "dead" and "Dunstan is dead. Tell Ysolde." or how == "held" and "Dunstan is locked up in the goblin warrens."
      or "Find him somewhere in Blackroot Cavern."
  elseif id == "mm:shipment" then
    local n = #carried(world,"mm:crate")
    local left = r.due and math.ceil((r.due-world.clock)/1440)
    return string.format("%d of %d returned%s%s%s",r.count,crates,r.opened > 0 and ", " .. r.opened .. " broken open" or "",n > 0 and ", " .. n .. " with you" or "",
      r.state == "taken" and left and (late(world,r) and ". The deadline has passed." or ". " .. left .. (left == 1 and " day" or " days") .. " left.") or ".")
  end
  local king = J.king(world)
  return king and king.state == "dead" and "Grimjaw is dead. Talk to Tobin to collect the reward." or "Grimjaw holds court on the fifth floor of Blackroot Cavern."
end

--- What was promised, for before and after the agreement: the pay for each outcome, the deadline, and what else counts.
function J.terms(world,id)
  local def,pay = D.deeds[id],D.deeds[id].pay
  if id == "mm:carter" then
    return string.format("%s and free healing for everyone if you bring Dunstan back alive. %s if you only bring his ring. There is no reward for news of his death. No deadline.",T.money(pay.home),T.money(pay.ring))
  elseif id == "mm:shipment" then
    local r = record(world,id)
    return string.format("%s for each unopened crate, plus %s if you return all three. %s After that, %s for each crate and no bonus.",T.money(pay.crate),T.money(pay.all),
      r.due and string.format("The deadline is day %d at %02d:%02d.",math.floor(r.due/1440)+1,math.floor(r.due/60)%24,math.floor(r.due)%60)
        or "You have " .. def.days .. " days.",T.money(pay.late))
  end
  return string.format("%s if you bring his crown, %s if you only report his death. No deadline. If your party dies, the next one can still earn it.",T.money(pay.crown),T.money(pay.word))
end

local endings = {
  ["mm:carter"] = {home="You brought Dunstan home.",ring="Dunstan died. You brought back his ring.",word="Dunstan died in Blackroot."},
  ["mm:shipment"] = {all="You returned all three crates.",part="You returned some of the crates.",kept="You broke the crates open."},
  ["mm:grimjaw"] = {crown="Grimjaw is dead, and Tobin has the crown.",word="Grimjaw is dead, and you kept his crown."},
}
function J.ending(world,id) return endings[id][record(world,id).outcome] or "Completed." end

-- ------------------------------------------------------------ dealing with whoever asked
--- Everything a person of the camp has to say about their tasks: rows of deed, title, text, status and options
--- {key,label}. An option is only there when it can be used.
function J.offers(world,trade)
  local rows = {}
  for _,id in ipairs(D.deedOrder) do
    local def = D.deeds[id]
    if def.issuer == trade then
      local r = record(world,id)
      local options = {}
      local function add(key,label) options[#options+1] = {key=key,label=label} end
      if r.state ~= "done" then
        if r.state == "open" then add("take","Accept") end
        if id == "mm:carter" then
          local _,how = J.captive(world,id)
          if how == "home" then add("home","Take " .. T.money(def.pay.home) .. " and have everyone healed")
          elseif how == "dead" then
            if #carried(world,"mm:carter_ring") > 0 then add("ring","Give her the ring") end
            add("word","Tell her what happened")
          end
        elseif id == "mm:shipment" then
          local n = #carried(world,"mm:crate")
          if n > 0 then
            local each = late(world,r) and def.pay.late or def.pay.crate
            local more = r.count+n == crates and not late(world,r) and def.pay.all or 0
            add("crate",string.format("Hand over %d for %s",n,T.money(n*each+more)))
          end
          if r.opened > 0 and r.count+r.opened >= crates then add("kept","Admit that you opened the rest") end
        else
          local king = J.king(world)
          if king and king.state == "dead" then
            if #carried(world,"mm:crown") > 0 then add("crown","Hand over the crown for " .. T.money(def.pay.crown)) end
            add("word","Report his death for " .. T.money(def.pay.word))
          end
        end
      end
      rows[#rows+1] = {deed=id,title=def.title,text=def.text,status=J.status(world,id),state=r.state,options=options}
    end
  end
  return rows
end
--- Whether someone of this trade has anything to settle or offer.
function J.asks(world,trade)
  for _,row in ipairs(J.offers(world,trade)) do if #row.options > 0 then return true end end
  return false
end

local function pay(world,by,n) world.people[by].coins = world.people[by].coins+n end
local function finish(world,by,id,outcome,coins,xp)
  local r = record(world,id)
  r.state,r.outcome,r.at,r.paid,r.due = "done",outcome,world.clock,r.paid+coins,nil
  pay(world,by,coins)
  W.reward(world,xp)
end

--- Take one of the options that offers() lists now. Every payment and the change that ends the claim are one step.
function J.act(world,by,with,id,key)
  local who = need(world.people[with],"That person is no longer here")
  local def = need(D.deeds[id],"No such task")
  need(who.trade == def.issuer and who.location == world.active and W.within(world,by,who.x,who.y),"%s is out of reach",who.name)
  local offered = false
  for _,row in ipairs(J.offers(world,who.trade)) do
    if row.deed == id then for _,o in ipairs(row.options) do offered = offered or o.key == key end end
  end
  need(offered,"That is already done")
  local r = record(world,id)
  if key == "take" then
    r.state,r.company,r.since = "taken",world.company,world.clock
    if def.days then r.due = world.clock+def.days*1440 end
    return "Task accepted: " .. def.title
  end
  if id == "mm:carter" then
    if key == "ring" then world.items[carried(world,"mm:carter_ring")[1]] = nil end
    finish(world,by,id,key,def.pay[key],key == "home" and def.xp or 20)
    if key ~= "home" then return who.name .. " says nothing for a while, then thanks you" end
    for _,member in ipairs(W.party(world)) do
      local p = world.people[member]
      p.wounds,p.state,p.dying,p.stable,p.waking,p.health = {},"up",nil,nil,nil,P.maxHealth(p)
    end
    return who.name .. " thanked you, paid " .. T.money(def.pay.home) .. " and healed everyone"
  elseif id == "mm:shipment" then
    if key == "kept" then
      finish(world,by,id,r.count > 0 and "part" or "kept",0,0)
      return who.name .. " shrugs. \"Better you than them.\""
    end
    local list = carried(world,"mm:crate")
    local onTime = not late(world,r)
    local coins = #list*(onTime and def.pay.crate or def.pay.late)
    for _,item in ipairs(list) do
      world.items[item] = nil
      for what,count in pairs(D.items["mm:crate"].open) do I.give(world,with,what,count) end   -- back on her shelves
    end
    r.count = r.count+#list
    if r.count >= crates then
      coins = coins+(onTime and def.pay.all or 0)
      finish(world,by,id,"all",coins,def.xp*#list)
      return string.format("%s paid %s for all three crates. She will give you better prices from now on",who.name,T.money(coins))
    end
    r.paid = r.paid+coins
    pay(world,by,coins)
    W.reward(world,def.xp*#list)
    return string.format("%s paid %s for %d %s",who.name,T.money(coins),#list,#list == 1 and "crate" or "crates")
  end
  if key == "crown" then world.items[carried(world,"mm:crown")[1]] = nil end
  finish(world,by,id,key,def.pay[key],def.xp)
  return who.name .. " paid " .. T.money(def.pay[key]) .. ". \"The road is open again.\""
end

-- ------------------------------------------------------------ what else changes a task
--- A company is lost. Its agreements end with it and can be made again. Public notices stay as they are.
function J.fall(world)
  for id,r in pairs(world.deeds) do
    if r.state == "taken" and not D.deeds[id].public then r.state,r.company,r.since,r.due = "open",nil,nil,nil end
  end
end

--- The party reaches the camp. Whoever they brought out settles there, and what they lent them stays with the party.
function J.arrive(world)
  if world.active ~= "mm:town" then return end
  local said
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    if p.guest then
      local deed = p.guest
      p.guest = nil
      if #W.party(world,true) > 1 then
        local def
        for _,c in pairs(D.captives) do if c.deed == deed then def = c end end
        local heir
        for _,other in ipairs(W.party(world,true)) do if other ~= id then heir = heir or other end end
        P.release(world,id,{})
        P.settle(world,id)
        W.unbind(world,id)
        W.sweep(world)
        for _,item in ipairs(I.carried(world,id)) do
          local t = world.items[item]
          if t.def ~= def.kit and D.items[t.def] and t.def ~= "mm:carter_ring" then I.move(world,item,{location=world.active,x=world.people[heir].x,y=world.people[heir].y}) end
        end
        I.unmark(world,id)
        world.people[heir].coins,p.coins = world.people[heir].coins+p.coins,0
        p.side,p.rescued,p.meal,p.offer,p.job = "folk",deed,nil,nil,nil
        for i=#p.effects,1,-1 do if not p.effects[i].left then table.remove(p.effects,i) end end
        local mid = world.locations[world.active].size/2
        p.x,p.y,p.facing = mid+def.home.x,mid+def.home.y,0
        p.targetx,p.targety = p.x,p.y
        if world.leader == id then world.leader = heir end
        said = p.name .. " is home"
      else
        -- The sole survivor is a permanent member, but still came home for the rescue task.
        p.deed = deed
        said = p.name .. " stays with your party"
      end
    end
  end
  return said
end

function J.check(world)
  need(type(world.deeds) == "table","Invalid tasks")
  for id,r in pairs(world.deeds) do
    need(D.deeds[id],"Missing task definition %s",tostring(id))
    need(r.state == "open" or r.state == "taken" or r.state == "done","Invalid task %s",id)
    need((r.state == "done") == (r.outcome ~= nil) and (not r.outcome or endings[id][r.outcome]),"Invalid outcome of %s",id)
    for _,key in ipairs({"count","opened","paid"}) do need(type(r[key]) == "number" and r[key] >= 0,"Invalid %s of %s",key,id) end
  end
end
return J
