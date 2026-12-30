-- A starter settlement: the people who keep it going, their goods and money, beginners looking for a company,
-- and care for the injured. Pure rules. Merchants own real items, so what is sold to one stays until it is sold
-- again. Prices are whole copper coins.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/nature")
local X = require("includes/mud_and_magick/camp")
local T = {bed=4,home="mm:town"}
local max,min,floor,ceil = math.max,math.min,math.floor,math.ceil
local bedded = 960   -- minutes in bed from nothing to full health
local every = 360   -- minutes between changes in stock, money and people looking for work

local function need(ok,text,...) if not ok then error(string.format(text,...),0) end return ok end

-- ------------------------------------------------------------ money
--- An amount in gold, silver and copper.
function T.money(n)
  n = floor(n+0.5)
  local gold,silver,copper = floor(n/10000),floor(n/100)%100,n%100
  local parts = {}
  if gold > 0 then parts[#parts+1] = gold .. "g" end
  if silver > 0 then parts[#parts+1] = silver .. "s" end
  if copper > 0 or #parts == 0 then parts[#parts+1] = copper .. "c" end
  return table.concat(parts," ")
end
--- The party's purse is what its living members carry together. The share of the dead lies with their bodies.
function T.purse(world)
  local n = 0
  for _,id in ipairs(W.party(world)) do n = n+world.people[id].coins end
  return n
end
function T.pay(world,amount)
  need(T.purse(world) >= amount,"That costs %s, but you only have %s",T.money(amount),T.money(T.purse(world)))
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    local n = min(p.coins,amount)
    p.coins,amount = p.coins-n,amount-n
  end
end

-- Whoever bargains best does the talking: charm, experience in trade and sheer greed.
local function charm(world)
  local best,by
  for _,id in ipairs(W.party(world,true)) do
    local p = world.people[id]
    local n = (p.attributes.CHA-10)*0.015+Q.skill(p,"trade")*0.002+K.sum(p,"bargain")
    if not best or n > best then best,by = n,id end
  end
  local king = world.deeds["mm:grimjaw"]   -- everyone likes to deal with those who ended the raids
  return max(-0.1,min(0.18,best or 0))+(king and king.state == "done" and 0.05 or 0),by
end
T.charm = charm
-- They learn from what is at stake, not from the number of deals.
local function dealt(world,cost)
  local _,by = charm(world)
  if by then Q.practice(world,by,"trade",min(1.5,cost/40)) end
end
local function worth(t)
  local left = 100-(t.wear or 0)
  return I.def(t).value*(0.25+0.75*left/100)
end

--- Share of its worth a merchant pays for an item, or nil when they have no use for it.
function T.rate(trader,t)
  local buys,def = D.folk[trader.trade].buys,I.def(t)
  if def.value <= 0 or def.open then return end   -- nobody deals in somebody else's sealed goods
  return buys[t.def] or def.slot and buys.gear or buys.any
end
--- What the party pays for count of an item, or gets for it. Never less than a coin to buy, nor a coin for nothing.
function T.price(world,trader,t,selling,count)
  local n = worth(t)*(t.count and (count or t.count) or 1)
  if selling then
    local rate = T.rate(trader,t)
    return rate and floor(n*rate*(1+charm(world))+1e-6)
  end
  local thanks = trader.trade == "supplier" and world.deeds["mm:shipment"]   -- she remembers who brought her goods back
  return max(1,ceil(n*1.25*(1-charm(world))*(thanks and thanks.outcome == "all" and 0.9 or 1)-1e-6))
end

local function present(world,by,id)
  local trader = need(world.people[id],"That person is no longer here")
  need(trader.side == "folk" and trader.location == world.active,"That person is no longer here")
  need(W.within(world,by,trader.x,trader.y),"%s is out of reach",trader.name)
  return trader
end

--- Goods for sale, without what the merchant wears.
function T.goods(world,id)
  local list = {}
  for _,item in ipairs(W.held(world,id)) do list[#list+1] = item end
  return list
end

function T.buy(world,by,id,item,count)
  local trader = present(world,by,id)
  local t = need(world.items[item],"That has already been sold")
  need(t.holder == id and not t.slot,"That is not for sale")
  count = t.count and min(count or t.count,t.count) or nil
  local cost,title = T.price(world,trader,t,false,count),I.def(t).title
  need(T.purse(world) >= cost,"That costs %s, but you only have %s",T.money(cost),T.money(T.purse(world)))
  I.move(world,item,{holder=by},count)   -- fails when it is too heavy, before any money changes hands
  T.pay(world,cost)
  trader.coins = trader.coins+cost
  dealt(world,cost)
  return string.format("%s bought %s for %s",world.people[by].name,title .. (count and count > 1 and " x" .. count or ""),T.money(cost))
end

local function sellable(world,by,item)
  local t = need(world.items[item],"That item is gone")
  local problem = W.outOfReach(world,by,item)
  need(t.holder and world.people[t.holder].side == "party" and not problem,"%s",problem or "That is not yours to sell")
  need(not t.lock,"%s is locked. Unlock it before you sell it",W.title(t))
  return t
end

local function transferSale(world,by,id,trader,item,count,price)
  I.move(world,item,{holder=id},count)
  trader.coins,world.people[by].coins = trader.coins-price,world.people[by].coins+price
  dealt(world,price)
end

function T.sell(world,by,id,item,count)
  local trader = present(world,by,id)
  local t = sellable(world,by,item)
  count = t.count and min(count or t.count,t.count) or nil
  local price,title = T.price(world,trader,t,true,count),I.def(t).title
  need(price,"%s does not buy that",trader.name)
  need(price >= 1,"%s pays nothing for so little. Sell more at once",trader.name)
  need(trader.coins >= price,"%s has only %s left",trader.name,T.money(trader.coins))
  transferSale(world,by,id,trader,item,count,price)
  return string.format("Sold %s for %s",title .. (count and count > 1 and " x" .. count or ""),T.money(price))
end

--- Everything marked as junk that this trader takes, with what each piece brings. Nothing that is in use, locked or a
--- favourite, whatever else it is marked.
function T.junk(world,by,id)
  local trader,list,sum = present(world,by,id),{},0
  for _,row in ipairs(W.stock(world,by)) do
    local t = world.items[row.item]
    if row.where == "party" and row.reach and t.mark == "junk" and not t.slot and not t.lock then
      local price = T.price(world,trader,t,true)
      if price and price >= 1 then list[#list+1],sum = {item=row.item,price=price},sum+price end
    end
  end
  return list,sum
end
-- Sell each of these, as far as the trader's money goes. one, several: what the message calls them.
local function clear(world,by,id,list,one,several)
  local trader,n,sum = present(world,by,id),0,0
  for _,row in ipairs(list) do
    if trader.coins >= row.price then
      -- Trade practice can change the next price. Honour the quote for this entire sale.
      transferSale(world,by,id,trader,row.item,nil,row.price)
      n,sum = n+1,sum+row.price
    end
  end
  need(n > 0,"%s has only %s left",trader.name,T.money(trader.coins))
  return string.format("Sold %d %s for %s",n,n == 1 and one or several,T.money(sum))
    .. (n < #list and string.format(". %s has no money for the other %d",trader.name,#list-n) or "")
end
--- Sell all of that, as far as the trader's money goes.
function T.unload(world,by,id)
  local trader,list = present(world,by,id),T.junk(world,by,id)
  need(#list > 0,"You have no junk that %s buys",trader.name)
  return clear(world,by,id,list,"piece of junk","pieces of junk")
end
--- Sell the items the player has selected, whole stacks. Nothing is sold if one of them cannot be.
function T.sellAll(world,by,id,items)
  local trader,list,seen = present(world,by,id),{},{}
  for i,item in ipairs(items) do
    need(not seen[item],"Select each item only once")
    seen[item] = true
    local t = sellable(world,by,item)
    local price = need(T.price(world,trader,t,true),"%s does not buy that",trader.name)
    need(price >= 1,"%s pays nothing for %s",trader.name,W.title(t))
    list[i] = {item=item,price=price}
  end
  need(#list > 0,"Select at least one item to sell")
  return clear(world,by,id,list,"item","items")
end

-- ------------------------------------------------------------ services
--- What a smith asks to make something whole again. nil when it needs nothing.
function T.repairCost(t)
  if t.count or not t.wear or t.wear < 1 then return end
  return max(1,ceil(I.def(t).value*0.35*t.wear/100))
end
function T.repair(world,by,id,item)
  local smith = present(world,by,id)
  need(smith.trade == "smith","%s does not repair equipment",smith.name)
  local problem,t = W.outOfReach(world,by,item),world.items[item]
  need(not problem and t.holder and world.people[t.holder].side == "party","%s",problem or "That is not yours")
  local cost = need(T.repairCost(t),"Nothing to repair")
  T.pay(world,cost)
  smith.coins,t.wear = smith.coins+cost,nil
  return string.format("%s repaired %s for %s",smith.name,I.def(t).title:lower(),T.money(cost))
end

--- What a healer asks for one person and what it covers. 0 when they are well.
function T.careCost(p)
  local cost,what = 0,{}
  local lost = P.maxHealth(p)-p.health
  if lost >= 1 then cost,what[1] = ceil(lost*0.25),string.format("%d health",ceil(lost)) end
  for _,w in ipairs(p.wounds) do
    cost = cost+(w.kind == "fracture" and 12*w.severity or w.kind == "concussion" and 8 or 3*w.severity)
    what[#what+1] = P.describe(w,p)
  end
  if p.poison then cost,what[#what+1] = cost+6*p.poison.dose,P.venomWords[p.poison.dose] end
  return cost,what
end
function T.treat(world,by,id,patient)
  local healer,p = present(world,by,id),world.people[patient]
  need(healer.trade == "healer","%s is not a healer",healer.name)
  need(p and p.side == "party" and p.state ~= "dead" and p.location == world.active,"There is nobody to treat")
  need(W.within(world,by,p.x,p.y) or (p.x-healer.x)^2+(p.y-healer.y)^2 < 240^2,"%s is too far away",p.name)
  local cost = T.careCost(p)
  need(cost > 0,"%s is healthy",p.name)
  T.pay(world,cost)
  healer.coins = healer.coins+cost
  p.wounds,p.poison = {},nil
  P.loose(world,patient)
  p.state,p.dying,p.stable,p.waking = "up",nil,nil,nil
  p.health = P.maxHealth(p)
  return string.format("%s treated %s for %s",healer.name,p.name,T.money(cost))
end

--- Pay for a night under a roof. Supper is part of it. The caller lets the hours pass.
function T.lodge(world,by,id)
  local host = present(world,by,id)
  need(host.trade == "innkeeper","%s has no beds",host.name)
  local party = W.party(world)
  local cost = T.bed*#party
  T.pay(world,cost)
  host.coins = host.coins+cost
  for _,member in ipairs(party) do
    local p = world.people[member]
    p.meal = max(p.meal or 0,world.clock+1440)
  end
  return cost
end

-- ------------------------------------------------------------ people for hire
--- A single payment. Nobody draws wages.
function T.fee(p)
  local sum = 0
  for _,name in ipairs(D.attributes) do sum = sum+p.attributes[name] end
  return max(12,floor((22+(sum-86)*0.6+45*#p.path)*K.times(p,"fee")+0.5))
end
--- The fee after some bargaining.
function T.asks(world,id) return max(8,ceil(world.people[id].hire*(1-(charm(world))))) end

--- Everyone who can be hired, the longest waiting first.
function T.recruits(world)
  local ids = {}
  for id,p in pairs(world.people) do if p.side == "folk" and p.hire then ids[#ids+1] = id end end
  table.sort(ids,function(a,b) return tonumber(a:match("%d+$")) < tonumber(b:match("%d+$")) end)
  return ids
end

-- A free place around the fire.
local function seat(world)
  local place = world.locations[T.home]
  local fire = place.features.fire
  local x,y = fire and fire.x or place.size/2,fire and fire.y or place.size/2
  for ring=66,186,40 do
    for i=0,8 do
      local angle = math.pi*(0.02+i*0.12)
      local sx,sy = G.settle(W.grid(place),x+ring*math.cos(angle),y+ring*math.sin(angle)*0.8)
      local free = true
      for _,p in pairs(world.people) do
        if p.location == T.home and p.state ~= "dead" and (p.x-sx)^2+(p.y-sy)^2 < 34^2 then free = false end
      end
      if free then return sx,sy,math.atan2(sx-x,y-sy) end
    end
  end
  return x,y+80,0
end

--- One more person looking for a company. levels: classes they already have.
function T.arrive(world,levels)
  local x,y,facing = seat(world)
  local id = W.enlist(world,{side="party",location=T.home,x=x,y=y,facing=facing})
  local p = world.people[id]
  if levels > 0 and #p.callings > 0 then
    p.xp = Q.needed(levels)
    while Q.prepare(world,id,I.families(world,id)) do
      local class = p.path[1] or p.callings[P.dice(world,#p.callings)]
      Q.advance(world,id,{class=class,pick=p.offer.classes[class][1],attribute=p.offer.level%4 == 0 and "CON" or nil})
    end
    p.health,p.stamina,p.mana = P.maxHealth(p),P.maxStamina(p),P.maxMana(p)
  end
  p.side,p.hire,p.meal = "folk",T.fee(p),nil
  return id
end

--- A recruit joins for a single payment, with everything they carry.
function T.hire(world,by,id)
  local p = present(world,by,id)
  need(p.hire,"%s is not for hire",p.name)
  local cost = T.asks(world,id)
  T.pay(world,cost)
  p.side,p.hire,p.former = "party",nil,nil
  p.tired,p.meal = 0,max(world.clock+600,world.clock)
  W.joined(world,id)
  Q.prepare(world,id,I.families(world,id))
  return string.format("%s joined the party for %s",p.name,T.money(cost))
end

--- Someone leaves the company and waits by the fire with everything they carry. The purse stays.
function T.dismiss(world,id,events)
  local p = need(world.people[id],"That person is no longer here")
  need(world.active == T.home and W.rules.town,"You can only send people away at the frontier camp")
  need(not p.guest,"%s is a guest and cannot be sent away",p.name)
  need(p.side == "party" and p.state == "up" and not p.owner,"%s cannot leave now",p.name)
  local rest = {}
  for _,other in ipairs(W.party(world,true)) do if other ~= id then rest[#rest+1] = other end end
  need(#rest > 0,"You cannot send your last person away")
  for _,item in ipairs(I.carried(world,id)) do
    need(not world.items[item].lock,"%s is carrying a locked item (%s). Take it or unlock it first",p.name,W.title(world.items[item]))
  end
  P.release(world,id,events)
  X.quit(world,id)
  P.settle(world,id)
  W.unbind(world,id)
  local heir = world.people[rest[1]]
  heir.coins,p.coins = heir.coins+p.coins,0
  p.side,p.hire,p.former,p.meal = "folk",T.fee(p),true,nil
  I.unmark(world,id)
  for i=#p.effects,1,-1 do if not p.effects[i].left then table.remove(p.effects,i) end end   -- a companion's spell ends
  p.x,p.y,p.facing = seat(world)
  p.targetx,p.targety = p.x,p.y
  if world.leader == id then world.leader = rest[1] end
  return p.name .. " left the party and is waiting at the frontier camp"
end

-- ------------------------------------------------------------ recovering at the camp
--- Someone hurt stays with the healer until they are fetched. They keep their name, their things, their way of fighting
--- and a fair share of the purse. The healer sees to what cannot wait. The rest is up to time, see T.mend.
function T.stay(world,by,with,id,events)
  local healer,p = present(world,by,with),need(world.people[id],"That person is no longer here")
  need(healer.trade == "healer" and world.active == T.home,"%s is not a healer",healer.name)
  need(p.side == "party" and p.state ~= "dead" and not p.owner,"%s cannot stay",p.name)
  need(not p.guest,"%s is a guest and cannot stay here",p.name)
  need(T.careCost(p) > 0,"%s is healthy",p.name)
  need(p.location == T.home and (W.within(world,by,p.x,p.y) or (p.x-healer.x)^2+(p.y-healer.y)^2 < 240^2),"%s is too far away",p.name)
  local rest = {}
  for _,other in ipairs(W.party(world,true)) do if other ~= id then rest[#rest+1] = other end end
  need(#rest > 0,"At least one person has to stay in the party")
  P.release(world,id,events)
  X.quit(world,id)
  P.settle(world,id)
  local old = p.orders or {}
  local purse,members = T.purse(world),#W.party(world)
  W.unbind(world,id)
  p.orders = {stance=old.stance,rank=old.rank,target=old.target,retreat=old.retreat,quiet=old.quiet}
  local heir,share = world.people[rest[1]],floor(purse/members)
  if p.coins > share then heir.coins,p.coins = heir.coins+p.coins-share,share end
  p.side,p.patient,p.meal,p.offer = "folk",{since=world.clock,at=world.clock},nil,nil
  for i=#p.wounds,1,-1 do
    local w = p.wounds[i]
    if w.kind == "bleeding" then table.remove(p.wounds,i) elseif w.kind == "fracture" then w.splint = true end
  end
  for i=#p.effects,1,-1 do if not p.effects[i].left then table.remove(p.effects,i) end end   -- a companion's spell ends
  p.x,p.y,p.facing = seat(world)
  p.targetx,p.targety = p.x,p.y
  local lead = ""
  if world.leader == id then world.leader = rest[1] lead = ". " .. heir.name .. " is now the leader" end
  return p.name .. " is staying with the healer" .. (p.coins > 0 and " and keeps " .. T.money(p.coins) or "") .. lead
end
--- How long until someone is well again, in minutes.
function T.recovery(p)
  local n = (P.maxHealth(p)-p.health)/P.maxHealth(p)*bedded
  for _,w in ipairs(p.wounds) do if w.kind ~= "bleeding" then n = max(n,X.mending(w)/2) end end
  return max(0,ceil(n-1e-6))
end
--- The time since the last look, once for everybody who stays here. They lie in bed: wounds close, bones
--- knit and mana returns as in sleep. This is all that heals them. What the company regains by itself is not added.
function T.mend(world)
  for _,id in ipairs(W.patients(world)) do
    local p = world.people[id]
    local n = world.clock-p.patient.at
    if n > 0 then
      p.patient.at = world.clock
      X.needs(world,id,n,true,{})
      P.pass(world,id,n/W.pace)
      P.dream(p,n)
      p.health = min(P.maxHealth(p),p.health+P.maxHealth(p)*n/bedded)
      p.stamina = min(P.maxStamina(p),p.stamina+n)
    end
  end
end
-- A member of the expedition again, last in the order. Leading is for somebody else until the player says so.
function T.back(world,id)
  local p = world.people[id]
  p.side,p.patient,p.meal,p.place = "party",nil,world.clock+600,nil
  Q.prepare(world,id,I.families(world,id))
end
--- Someone who stayed here comes along again, well or not.
function T.fetch(world,by,id)
  local p = need(world.people[id],"There is no such person")
  need(p.patient,"%s is not staying here",p.name)
  if not pcall(present,world,by,id) then present(world,by,world.market.healer) end   -- the healer fetches them
  T.mend(world)
  T.back(world,id)
  return p.name .. " is back in the party"
end

-- ------------------------------------------------------------ the settlement goes on
local function stock(world,trade,id,full)
  local p = world.people[id]
  local have = {}
  for _,item in ipairs(T.goods(world,id)) do
    local t = world.items[item]
    have[t.def] = (have[t.def] or 0)+(t.count or 1)
  end
  local defs = {}
  local goods,raw = D.folk[trade].goods,D.folk[trade].raw or {}
  for def in pairs(goods) do defs[#defs+1] = def end
  if not full then for def in pairs(raw) do defs[#defs+1] = def end end   -- a new settlement gets those last, see T.found
  table.sort(defs)
  for _,def in ipairs(defs) do
    local want = goods[def] or raw[def]
    local short = want-(have[def] or 0)
    if short > 0 then
      if full then I.give(world,id,def,short)
      elseif D.items[def].stack then I.give(world,id,def,min(short,ceil(want*0.12)))
      elseif P.chance(world,22) then
        local item = "item:" .. world.nextId
        I.give(world,id,def,1)
        I.craft(world,item,"shop")
      end
    end
  end
  local cash = D.folk[trade].cash
  if full then p.coins = cash
  else p.coins = p.coins+(p.coins < cash and ceil((cash-p.coins)*0.12) or -floor((p.coins-cash)*0.12)) end
end

--- At least three people look for a company, two of them beginners. levels() decides who is more than that.
local function gather(world)
  local list,green = T.recruits(world),0
  for _,id in ipairs(list) do if #world.people[id].path == 0 then green = green+1 end end
  while green < 2 or #list < 3 do
    local id = T.arrive(world,0)
    list[#list+1],green = id,green+1
  end
  return #list
end

--- Everything that changed in the settlement since the last look: stock, money and people for hire.
function T.tide(world)
  T.mend(world)
  local m = world.market
  if not m then return end
  local n = min(60,floor((world.clock-m.at)/every))
  if n < 1 then return end
  m.at = world.clock-(world.clock-m.at)%every
  for _=1,n do
    for id,p in pairs(world.people) do if p.trade then m[p.trade] = id end end
    for _,trade in ipairs(D.folkOrder) do if m[trade] then stock(world,trade,m[trade]) end end
    local waiting = T.recruits(world)
    for _,id in ipairs(waiting) do   -- someone finds work elsewhere, with their own things
      if not world.people[id].former and #waiting > 3 and P.chance(world,18) then
        for _,item in ipairs(I.carried(world,id)) do world.items[item] = nil end
        world.people[id] = nil
        break
      end
    end
    if gather(world) < 5 and P.chance(world,25) then
      local days = world.clock/1440
      T.arrive(world,P.chance(world,min(45,days*4+m.falls*15)) and P.dice(world,2) or 0)
    end
  end
end

--- Build the settlement once. An older world gets it around its camp, and nothing that lies there is lost.
function T.found(world)
  local place = world.locations[T.home]
  if not W.rules.town or not place or place.founded then return end
  place.founded = true
  local mid,plan = place.size/2,D.camp
  local function add(name,f) if not place.features[name] then place.features[name] = f end end
  for trade,at in pairs(plan.tents) do add("tent_" .. trade,{kind="tent",trade=trade,x=mid+at.x,y=mid+at.y,w=96,h=64}) end
  add("fire",{kind="fire",x=mid+plan.fire.x,y=mid+plan.fire.y})
  W.reshape(place)
  local grid = W.grid(place)
  for i,h in ipairs(plan.herbs) do
    local x,y = G.settle(grid,mid+h[1],mid+h[2])
    add("herbs" .. i,{kind="node",def="mm:herb",x=x,y=y,left=h[3],full=h[3],done=0})
  end
  for _,list in ipairs({world.items,world.people}) do
    for _,t in pairs(list) do
      if t.location == T.home then
        t.x,t.y = G.settle(grid,t.x,t.y)
        if t.targetx then t.targetx,t.targety = G.settle(grid,t.targetx,t.targety) end
      end
    end
  end
  world.market = {at=world.clock,falls=0}
  for _,trade in ipairs(D.folkOrder) do
    local def = D.folk[trade]
    local id = W.enlist(world,{name=def.name,look=def.look,sex=def.sex,background=def.background,side="folk",trade=trade,location=T.home,x=mid+def.x,y=mid+def.y},def.kit)
    world.market[trade] = id
    stock(world,trade,id,true)
  end
  gather(world)
  T.arrive(world,0)
  X.thicket(world)
  for _,trade in ipairs(D.folkOrder) do   -- last, so that the people of older seeds stay who they are
    for def,n in pairs(D.folk[trade].raw or {}) do I.give(world,world.market[trade],def,n) end
  end
end

--- A company was lost. Word gets around, and the camp is ready for whoever comes next.
function T.mourn(world)
  if not world.market then return end
  world.market.falls = world.market.falls+1
  T.tide(world)
  gather(world)
end
return T
