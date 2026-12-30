-- Dealing with the people of a settlement: buying, selling, repairs, treatment, a bed, and hiring. It shows what
-- the rules in town.lua would do and hands requests to the host.
local D = require("includes/mud_and_magick/content")
local I = require("includes/mud_and_magick/gear")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local Q = require("includes/mud_and_magick/growth")
local T = require("includes/mud_and_magick/town")
local J = require("includes/mud_and_magick/deeds")
local K = require("includes/mud_and_magick/nature")
local U = require("includes/mud_and_magick/window")
local Craft = require("includes/mud_and_magick/craft")
local M = U.class(330,58,1272,604)
local gold,pale,dim,good,bad = U.gold,U.pale,U.dim,U.good,U.bad
local split,rowHeight,rows,listTop = 800,22,18,122
local pages = {supplier={"Buy","Sell"},smith={"Buy","Sell","Repair"},healer={"Treat","Buy","Sell"},innkeeper={"Bed","Buy"}}
local names = {STR="Strength",DEX="Dexterity",CON="Constitution",INT="Intelligence",WIS="Wisdom",CHA="Charisma",LCK="Luck",PER="Perception"}

--- host: world(), current(), choose(id), deal(id,change), hire(by,id), lodge(by,id), settle(by,with,deed,key).
function M:show(with)
  local p = self.host.world().people[with]
  self.open,self.with,self.item,self.scroll,self.amount = true,with,nil,0,1
  self.picked,self.anchor = {},nil   -- several items to sell
  self.page = p.trade and pages[p.trade][1] or "Hire"
end
function M:wheel(dy) self.scroll = math.max(0,(self.scroll or 0)-dy*3) end

-- What the page lists: item records with their price.
function M:rows(world,id,trader)
  local list = {}
  local function add(item,price)
    local t = world.items[item]
    list[#list+1] = {item=item,t=t,def=I.def(t),price=price}
  end
  if self.page == "Buy" then
    for _,item in ipairs(T.goods(world,self.with)) do add(item,T.price(world,trader,world.items[item],false,1)) end
  else
    for _,row in ipairs(W.stock(world,id)) do
      if row.where == "party" and row.reach then
        local t = world.items[row.item]
        if self.page == "Repair" then
          local cost = T.repairCost(t)
          if cost then add(row.item,cost) end
        elseif T.rate(trader,t) then add(row.item,T.price(world,trader,t,true)) end
      end
    end
  end
  return list
end

-- A click on a row. To sell, Ctrl adds or removes one item and Shift takes everything from the last one to this.
-- Locked items never count, and a range leaves out what is equipped or a favourite.
function M:pick(list,row)
  local held = love.keyboard.isDown
  local add,range = held("lctrl","rctrl"),held("lshift","rshift")
  local picked = self.picked
  if self.page ~= "Sell" or not add and not range then self.picked,self.item,self.amount,self.anchor = {},row.item,1,row.item return end
  local at,from = nil,nil
  for i,r in ipairs(list) do
    if r == row then at = i end
    if r.item == self.anchor then from = i end
    if not next(picked) and add and r.item == self.item and r ~= row and M.sells(r) then picked[r.item] = true end
  end
  if range then
    if not add then self.picked = {} picked = self.picked end
    from = from or at
    for i=math.min(at,from),math.max(at,from) do
      local r = list[i]
      if M.sells(r) and not r.t.slot and r.t.mark ~= "fav" then picked[r.item] = true end
    end
    self.item,self.amount = nil,1
    return
  end
  if picked[row.item] or not next(picked) and self.item == row.item then picked[row.item] = nil
  elseif M.sells(row) then picked[row.item] = true end
  self.item,self.amount,self.anchor = nil,1,row.item
end
function M.sells(row) return not row.t.lock and row.price ~= nil and row.price >= 1 end
-- What is selected and still there, in the order of the list, and what it brings.
function M:chosen(list)
  local rows,sum,left = {},0,{}
  for _,r in ipairs(list) do if self.page == "Sell" and self.picked[r.item] and M.sells(r) then rows[#rows+1],sum,left[r.item] = r,sum+r.price,true end end
  self.picked = left
  return rows,sum
end

function M:trade(world,id,person,trader)
  local list = self:rows(world,id,trader)
  local several,worth = self:chosen(list)
  if #several == 1 then self.item = several[1].item end
  self.scroll = math.max(0,math.min(self.scroll,#list-rows))
  local left = self.left
  self:text(self.page == "Buy" and "For sale" or self.page == "Sell" and "Items " .. trader.name .. " buys" or "Damaged equipment",left+14,listTop-22,dim)
  self:text(self.page == "Buy" and "each" or self.page == "Repair" and "cost" or "for all",left+392,listTop-22,dim,60,"right")
  if #list == 0 then self:text(self.page == "Repair" and "None of your equipment needs repairs" or self.page == "Sell" and "You have nothing " .. trader.name .. " buys" or "Nothing for sale right now",left+14,listTop+4,dim) end
  local found
  for i=1,#list do
    local row = list[i]
    if row.item == self.item then found = row end
    if i > self.scroll and i <= self.scroll+rows then
      local y,t = listTop+(i-self.scroll-1)*rowHeight,row.t
      if self.picked[row.item] or #several == 0 and self.item == row.item then love.graphics.setColor(0.3,0.26,0.14) love.graphics.rectangle("fill",left+8,y-1,split-left-26,rowHeight-1,2) end
      local label,condition = I.condition(t)
      self:text(U.cut(W.title(t),154),left+14,y+1,t.slot and gold or pale)
      self:text(t.lock and "L" or t.mark == "fav" and "*" or t.mark == "junk" and "J" or "",left+176,y+1,t.lock and bad or t.mark == "fav" and gold or dim)
      self:text(t.count and "" or label,left+190,y+1,condition < 40 and bad or pale)
      self:text(string.format("%.1f kg",I.weight(t)),left+252,y+1,pale,60,"right")
      self:text(self.page ~= "Buy" and U.cut(world.people[t.holder].name .. (t.slot and ", equipped" or ""),88) or "",left+322,y+1,dim)
      self:text(T.money(row.price),left+392,y+1,pale,60,"right")
      self:area(row.item,left+8,y-1,split-left-26,rowHeight-1,function() self:pick(list,row) end)
    end
  end
  if #list > rows then self:text(string.format("%d to %d of %d, scroll for more",self.scroll+1,math.min(#list,self.scroll+rows),#list),left+14,self.bottom-22,dim) end
  if self.page == "Sell" then   -- in the lower left corner, where it does not depend on the chosen item
    local junk,sum = T.junk(world,id,self.with)
    if #junk > 0 then
      self:button(string.format("Sell all junk, %d for %s",#junk,T.money(sum)),split-230,self.bottom-26,function()
        self.host.deal(id,function() return T.unload(world,id,self.with) end)
      end)
    end
  end
  if self.page == "Repair" and #list > 1 then
    local sum = 0
    for _,row in ipairs(list) do sum = sum+row.price end
    self:button("Repair all for " .. T.money(sum),split,self.bottom-60,function()
      self.host.deal(id,function()
        if T.purse(world) < sum then error("That costs " .. T.money(sum) .. ", but you only have " .. T.money(T.purse(world)),0) end
        for _,row in ipairs(list) do T.repair(world,id,self.with,row.item) end
        return trader.name .. " repaired everything for " .. T.money(sum)
      end)
    end)
  end

  -- ---------------------------------------------------------- the chosen item
  local x,y = split,96
  if #several > 1 then
    self:text(#several .. " items selected",x,y,gold)
    y = y+24
    local most = math.floor((self.bottom-74-y)/17)
    for i,r in ipairs(several) do
      if i == most and #several > most then self:text("and " .. #several-most+1 .. " more",x,y,dim) y = y+17 break end
      self:text(U.cut(W.title(r.t) .. (r.t.count and r.t.count > 1 and " x" .. r.t.count or ""),260),x,y)
      self:text(T.money(r.price),x+280,y,pale,90,"right")
      y = y+17
    end
    if worth > trader.coins then self:text(trader.name .. " only has " .. T.money(trader.coins) .. " and cannot buy everything.",x,self.bottom-54,bad) end
    local nx = self:button("Sell " .. #several .. " for " .. T.money(worth),x,self.bottom-30,function()
      local items = {} for i,r in ipairs(several) do items[i] = r.item end
      self.host.deal(id,function() return T.sellAll(world,id,self.with,items) end)
    end)
    self:button("Clear selection",nx,self.bottom-30,function() self.picked,self.anchor,self.item = {},nil,nil end)
    return
  end
  local hint = self.page == "Sell" and #list > 1 and "To sell several items at once, hold Ctrl and click them. Hold Shift and click to select everything in between, except equipped items and favourites."
  if not found then
    y = self:lines(#list > 0 and "Click an item to see its details." or "",x,y,self.right-x-14,dim)
    if hint then self:lines(hint,x,y+8,self.right-x-14,dim) end
    return
  end
  local t,def = found.t,found.def
  self:text(W.title(t),x,y,gold)
  local label,condition = I.condition(t)
  self:text((t.count and "" or string.format("%s %.0f%%   ",label,condition)) .. string.format("%.1f kg%s",def.weight,t.count and " each" or "")
    .. (def.hands == 2 and "   two-handed" or ""),x,y+18,dim)
  y = y+44
  y = self:lines(Craft.about(t.def) or "",x,y,self.right-x-14,pale)
  if hint then self:lines(hint,x,y+12,self.right-x-14,dim) end
  if self.page == "Buy" and def.slot then
    local slot = I.home(def,person.set)
    local now = love.timer.getTime()
    local key = id .. found.item
    if not self.seen or self.seen.key ~= key or now-self.seen.at > 0.5 then
      local changes,other = P.compare(world,id,found.item,slot)
      self.seen = {key=key,at=now,changes=changes,other=other}
    end
    self:text("Changes if " .. person.name .. " equips it",x,y,gold)
    y = y+18
    if not self.seen.changes then self:text(self.seen.other,x,y,bad)
    else
      local shown = 0
      for _,r in ipairs(self.seen.changes) do
        if r.better ~= 0 and shown < 12 then
          local function value(v) return v and string.format(r.style,v) or "none" end
          self:text(r.label,x,y)
          self:text(value(r.before) .. "  to  " .. value(r.after),x+180,y,r.better > 0 and good or bad)
          y,shown = y+17,shown+1
        end
      end
      if shown == 0 then self:text("No change in stats",x,y,dim) end
    end
  end
  y = self.bottom-60
  if self.page == "Repair" then
    self:button("Repair for " .. T.money(found.price),x,self.bottom-30,function()
      self.host.deal(id,function() return T.repair(world,id,self.with,found.item) end)
    end)
    return
  end
  local most = t.count or 1
  local n = math.min(self.amount == "all" and most or self.amount,most)
  if most > 1 then
    self:text("Amount",x,y+2,dim)
    self:choice({{1,"1"},{5,"5"},{10,"10"},{"all","All"}},self.amount,x+64,y,function(v) self.amount = v end)
  end
  local buying = self.page == "Buy"
  local price = T.price(world,trader,t,not buying,n)
  if not buying and t.lock then return self:text("Locked. Unlock it in the inventory before you sell it.",x,self.bottom-28,dim) end
  self:button((buying and "Buy " or "Sell ") .. (most > 1 and n .. " " or "") .. "for " .. T.money(price),x,self.bottom-30,function()
    self.host.deal(id,function() return (buying and T.buy or T.sell)(world,id,self.with,found.item,t.count and n or nil) end)
  end)
end

local function lasting(n) return n < 60 and "less than an hour" or n < 90 and "about an hour" or n < 2880 and string.format("about %d hours",math.floor(n/60+0.5)) or string.format("about %d days",math.floor(n/1440+0.5)) end
M.lasting = lasting
function M:treat(world,id,healer)
  local x,y,total = self.left+14,104,0
  self:text("Pay to heal someone's health, wounds, poison and broken bones right away, or click Stay here to let them recover for free.",x,y,dim)
  y = y+30
  local party,need = W.party(world),{}
  local beds = W.patients(world)
  local most = #beds > 0 and 8 or 13   -- of the party on one page
  self.scroll = math.max(0,math.min(self.scroll,#party-most))
  for i,member in ipairs(party) do
    local p = world.people[member]
    local cost,what = T.careCost(p)
    total = total+cost
    if cost > 0 then need[#need+1] = member end
    if i > self.scroll and i <= self.scroll+most then
      self:text(p.name,x,y+2,gold)
      self:text(cost > 0 and U.cut(table.concat(what,", "),430) or "healthy",x+110,y+2,cost > 0 and pale or dim)
      if cost > 0 then
        self:button("Treat " .. p.name .. " for " .. T.money(cost),x+690,y,function()
          self.host.deal(id,function() return T.treat(world,id,self.with,member) end)
        end)
        if #party > 1 and not p.guest then
          self:button("Stay here",x+590,y,function() self.host.part(member,id,self.with) end)
          self:tip(x+590,y,80,20,p.name .. " will recover for free in " .. lasting(T.recovery(p)) .. ". They keep their items and stay here until you pick them up.\nIf the rest of your party dies, you continue with the people who stayed here.")
        end
      end
      y = y+28
    end
  end
  if #party > most then self:text(string.format("%d to %d of %d, scroll for more",self.scroll+1,math.min(#party,self.scroll+most),#party),x,self.bottom-22,dim) end
  self:text(total > 0 and "Total cost: " .. T.money(total) or "Everyone is healthy",x,y+8,dim)
  if #need > 1 then
    self:button("Treat everyone for " .. T.money(total),x+690,y+6,function()
      self.host.deal(id,function()
        if T.purse(world) < total then error("That costs " .. T.money(total) .. ", but you only have " .. T.money(T.purse(world)),0) end
        local done,why = 0,nil
        for _,member in ipairs(need) do
          local ok,problem = pcall(T.treat,world,id,self.with,member)
          if ok then done = done+1 else why = tostring(problem) end
        end
        if done == 0 then error(why,0) end
        return healer.name .. " treated " .. done .. (done == 1 and " person" or " people") .. (why and ". " .. why or "")
      end)
    end)
  end
  if #beds > 0 then
    y = y+44
    self:text("Recovering here",x,y,gold)
    for i,member in ipairs(beds) do
      if i > 5 then self:text("and " .. #beds-5 .. " more. You can talk to them in the frontier camp.",x,y+22,dim) break end
      local p = world.people[member]
      y = y+26
      self:text(p.name,x,y+2,gold)
      self:text(self:mending(p),x+110,y+2,pale,560)
      self:button("Take " .. p.name .. " with you",x+690,y,function() self.host.fetch(id,member) end)
    end
  end
end
-- How a patient is doing.
function M:mending(p)
  local left,what = T.recovery(p),{}
  if p.health < P.maxHealth(p)-0.5 then what[1] = string.format("%d of %d health",math.ceil(p.health),P.maxHealth(p)) end
  for _,w in ipairs(p.wounds) do what[#what+1] = P.describe(w,p) end
  return #what == 0 and "Fully recovered" or U.cut(table.concat(what,", "),380) .. ". Fully recovered in " .. lasting(left)
end
--- Someone of the party who stayed at the camp.
function M:patient(world,id,p)
  local x,y = self.left+14,104
  self:text("\"" .. (T.recovery(p) == 0 and "I am all healed up. When do we leave?" or "I am getting better. Give me some time, or take me along as I am.") .. "\"",x,y)
  self:text("Here for " .. lasting(world.clock-p.patient.since) .. ". " .. self:mending(p),x,y+30,dim)
  self:text(Q.title(p) .. (p.coins > 0 and ", with " .. T.money(p.coins) or "") .. ". Equipment",x,y+64,gold)
  y = y+64
  for i,item in ipairs(I.carried(world,self.with)) do
    if i > 16 then break end
    self:text(W.title(world.items[item]),x+(i > 8 and 260 or 0),y+20*((i-1)%8+1))
  end
  self:text("They return at the end of the party list. Your current leader stays the leader.",x,self.bottom-54,dim)
  self:button("Take " .. p.name .. " with you",x,self.bottom-30,function() self.host.fetch(id,self.with) end)
end

function M:bed(world,id,host)
  local x,y,n = self.left+14,108,#W.party(world)
  self:text("Your party sleeps for eight hours and gets a meal. It is safe here, so nobody has to keep watch.",x,y)
  self:text("Sleeping here heals 50% more than sleeping in a camp.",x,y+20,dim)
  self:text(string.format("%s each, %s for %d",T.money(T.bed),T.money(T.bed*n),n),x,y+50,gold)
  y = y+84
  local party = W.party(world)
  self.scroll = math.max(0,math.min(self.scroll,#party-16))
  if #party > 16 then self:text("Scroll to see everyone",self.right-200,y-34,dim) end
  for i=self.scroll+1,math.min(#party,self.scroll+16) do
    local p = world.people[party[i]]
    self:text(string.format("%s   %d of %d health   %s",p.name,math.ceil(p.health),P.maxHealth(p),P.sleepiness(p)),x,y)
    y = y+20
  end
  self:button("Stay the night for " .. T.money(T.bed*n),x,y+14,function() self.host.lodge(id,self.with) end)
end

-- What this person needs done, and what can be settled now.
function M:work(world,id,trader)
  local x,y,wide = self.left+14,108,self.right-self.left-28
  for _,row in ipairs(J.offers(world,trader.trade)) do
    self:text(row.title,x,y,gold)
    self:text(row.state == "open" and "not accepted" or row.state == "taken" and "accepted" or "completed",x+300,y,row.state == "done" and good or dim)
    for i,line in ipairs(U.split("\"" .. row.text .. "\"",wide)) do
      if i > 1 then y = y+16 end
      self:text(line,x,y+22,pale)
    end
    if row.state ~= "done" then y = self:lines(J.terms(world,row.deed),x,y+46,wide,gold)-62 end
    self:text(row.status,x,y+66,row.state == "done" and good or pale,wide)
    local bx = x
    for _,o in ipairs(row.options) do
      bx = self:button(o.label,bx,y+88,function() self.host.settle(id,self.with,row.deed,o.key) end)
    end
    y = y+140
  end
end

function M:recruit(world,id,p)
  local with = self.with
  local x,y = self.left+14,104
  self:text(K.line(p),x,y-18,gold)
  self:text(string.format("Level %d   %s",Q.total(p),Q.title(p)),x,y)
  local callings = {}
  for i,c in ipairs(p.callings) do callings[i] = D.classes[c].title end
  self:text("Available classes: " .. (#callings > 0 and table.concat(callings,", ") or "none"),x,y+20)
  self:text("Magical aptitude  " .. D.aptitudes[p.aptitude],x,y+40)
  self:text(string.format("Health %d   Stamina %d%s",P.maxHealth(p),P.maxStamina(p),P.maxMana(p) > 0 and "   Mana " .. P.maxMana(p) or ""),x,y+60)
  y = y+92
  for i,name in ipairs(D.attributes) do
    local ax,ay = x+(i-1)%2*200,y+math.floor((i-1)/2)*20
    local v = p.attributes[name]
    self:text(names[name],ax,ay,dim) self:text(v,ax+110,ay,v >= 14 and good or v <= 7 and bad or pale,30,"right")
  end
  y = y+96
  local skills = {}
  for _,s in ipairs(D.skills) do
    local value = Q.skill(p,s[1])
    if value >= 8 then skills[#skills+1] = s[2] .. " " .. Q.rank(value):lower() end
  end
  self:text("Skills",x,y,gold) self:text(#skills > 0 and table.concat(skills,", ") or "none",x+60,y,pale,380)
  y = y+40
  if #p.wounds > 0 then
    local parts = {}
    for i,w in ipairs(p.wounds) do parts[i] = P.describe(w,p) end
    self:text("Injured",x,y,bad) self:text(table.concat(parts,", "),x+60,y,pale,380)
    y = y+20
  end
  if p.health < P.maxHealth(p)-1 then
    self:text(string.format("Currently has %d of %d health",math.ceil(p.health),P.maxHealth(p)),x,y,dim)
    y = y+20
  end
  for _,row in ipairs(K.about(p)) do y = self:entry(row.title,row.text,x,y,440,pale)+2 end
  y = y+8
  for _,a in ipairs(D.abilityOrder) do if p.known[a] then self:text(Q.ability(p,a).title,x,y) y = y+18 end end
  x,y = split,104
  self:text("Equipment",x,y,gold)
  for _,item in ipairs(I.carried(world,with)) do
    y = y+20
    local t = world.items[item]
    self:text(W.title(t),x,y)
    self:text(t.count and "" or (I.condition(t)),x+180,y,dim)
  end
  local fee = T.asks(world,with)
  self:text("You only pay once. There are no wages.",x,self.bottom-54,dim)
  self:button("Hire " .. p.name .. " for " .. T.money(fee),x,self.bottom-30,function() self.host.hire(id,with) end)
end

function M:paint(world,id,person)
  local other = world.people[self.with]
  local actor = self.host.current()
  if not other or other.side ~= "folk" or other.location ~= world.active or (actor.d.x-other.x)^2+(actor.d.y-other.y)^2 > 130^2 then return self:close() end
  self:text(other.name .. (other.trade and ", " .. D.folk[other.trade].title:lower() or other.patient and ", recovering" or ", for hire"),self.left+14,self.top+10,gold)
  self:text("Your money: " .. T.money(T.purse(world)) .. (other.trade and "     " .. other.name .. " has " .. T.money(other.coins) or ""),self.right-330,self.top+10,pale,316,"right")
  if other.hire then return self:recruit(world,id,other) end
  if other.patient then return self:patient(world,id,other) end
  local list = {}
  for i,page in ipairs(pages[other.trade]) do list[i] = {page,page} end
  if #J.offers(world,other.trade) > 0 then list[#list+1] = {"Work",J.asks(world,other.trade) and "Work !" or "Work"} end
  self:choice(list,self.page,self.left+190,self.top+8,function(page) self.page,self.item,self.scroll,self.amount,self.picked,self.anchor = page,nil,0,1,{},nil end)
  if self.page == "Treat" then return self:treat(world,id,other) end
  if self.page == "Bed" then return self:bed(world,id,other) end
  if self.page == "Work" then return self:work(world,id,other) end
  love.graphics.setColor(gold) love.graphics.setLineWidth(1) love.graphics.line(split-12,self.top+36,split-12,self.bottom-8)
  self:trade(world,id,person,other)
end
return M
