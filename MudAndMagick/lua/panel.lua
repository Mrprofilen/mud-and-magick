-- The party's belongings on one screen: a list with carriers, one adventurer's equipment, and a comparison.
-- It shows records and turns clicks into requests. Every change goes through the rules in gear and world.
local D = require("includes/mud_and_magick/content")
local I = require("includes/mud_and_magick/gear")
local P = require("includes/mud_and_magick/people")
local M = require("includes/mud_and_magick/craft")
local W = require("includes/mud_and_magick/world")
local T = require("includes/mud_and_magick/town")
local U = require("includes/mud_and_magick/window")
local Prefs = require("includes/mud_and_magick/prefs")
local V = U.class(330,58,1272,652)
local left,top,right,bottom = V.left,V.top,V.right,V.bottom
local listTop,rowHeight,rows = 120,22,20
local split = 822
local filters,sorts = Prefs.filters,Prefs.sorts
local gold,pale,dim,good,bad = U.gold,U.pale,U.dim,U.good,U.bad
local names = {head="Head",chest="Chest",cloak="Cloak",hands="Hands",legs="Legs",feet="Feet",belt="Belt",backpack="Pack",amulet="Neck",
  ring1="Ring 1",ring2="Ring 2",trinket1="Trinket 1",trinket2="Trinket 2",quick1="Quick 1",quick2="Quick 2",quick3="Quick 3",quick4="Quick 4",
  main1="Main 1",off1="Off 1",ammo1="Ammo 1",main2="Main 2",off2="Off 2",ammo2="Ammo 2"}
-- The equipment in use, in three columns: x from the middle line, width of the label, places from top to bottom.
local columns = {
  {0,42,{"head","chest","cloak","hands","legs","feet","belt"}},
  {146,56,{"amulet","ring1","ring2","trinket1","trinket2","backpack"}},
  {302,48,{"main1","off1","ammo1","main2","off2","ammo2"}},   -- the four quick slots are a line of their own,
}
-- A place for which nothing exists yet is left out. It appears by itself with the first thing that fits.
local fits
local function used(slot)
  if not fits then
    fits = {main=true,off=true,ammo=true}
    for _,def in pairs(D.items) do if def.slot then fits[def.slot] = true end end
  end
  return fits[slot:match("^%a+")] or false
end
local hands = {"quick1","quick2","quick3","quick4"}
local wearable = {"quick1","quick2","quick3","quick4","main1","off1","main2","off2","head","chest","cloak","hands","legs","feet","belt","backpack","amulet","ring1","ring2","trinket1","trinket2"}
-- What takes too long to put on or off with enemies about. Jewellery and shields are quick.
local slow = {head=true,chest=true,cloak=true,hands=true,legs=true,feet=true,belt=true,backpack=true}

--- host: world(), battle(), current() the adventurer in question, choose(id), act(id,change,armour), swap(id,set), say(text),
--- mouse().
function V.new(host) return setmetatable({host=host,filter="All",sort=1,scroll=0,hits={},amount=1,search="",spread={},hidden={}},V) end

function V:show(filter)
  self.open,self.filter,self.sort,self.scroll = true,filter or Prefs.data.list.filter,Prefs.data.list.sort,0
  self.preview,fits = nil,nil
  self.search,self.group = "",nil   -- what was looked for last time must not hide anything
end
function V:press(x,y,button)
  if button == 1 then self.preview = nil end
  return U.press(self,x,y,button)
end
function V:wheel(dy) if not self.popup then self.scroll = math.max(0,self.scroll-dy*3) end end
function V:write(text) self.search,self.scroll = text,0 end

local function worth(t)
  local _,condition = I.condition(t)
  return I.def(t).value*(t.count or 1)*(0.25+0.75*condition/100)
end
local function wanted(filter,def,row)
  if filter == "Weapons" then return def.slot == "weapon" or def.slot == "shield" end
  if filter == "Armour" then return def.slot and def.slot ~= "weapon" end
  if filter == "Supplies" then return def.stack end
  if filter == "Keys" then return def.key end
  if filter == "Loot" then return row.where ~= "party" end
  if filter == "Marked" then return row.t.mark or row.t.lock end
  return true
end
-- Every word has to be somewhere in the name, the kind, the condition, the carrier or the marks.
local function matches(search,world,row)
  local t,def = row.t,row.def
  local slot = def.slot or ""
  local text = table.concat({W.title(t),def.title,slot,def.family or "",t.grade or "",def.key and "key" or "",def.stack and "supplies" or "",
    slot ~= "" and slot ~= "weapon" and slot ~= "shield" and "armour" or "",t.count and "" or (I.condition(t)),
    row.holder and world.people[row.holder].name or "ground",row.where == "body" and "body loot" or row.where == "ground" and "loot" or t.slot and "equipped" or "",
    t.lock and "locked" or "",t.mark == "fav" and "favourite" or t.mark == "junk" and "junk" or ""}," "):lower()
  for word in search:lower():gmatch("%S+") do if not text:find(word,1,true) then return false end end
  return true
end

--- Every item that passes the filters, sorted. The two switches hide equipment in use and what others carry. Never what
--- lies around, nor a key. self.hidden: how much each of them hides now.
function V:rows()
  local world,list,pack,who = self.host.world(),{},Prefs.data.pack,self.host.current().id
  self.hidden = {used=0,others=0}
  for i,row in ipairs(W.stock(world,self.host.current().id)) do
    local t = world.items[row.item]
    row.t,row.def,row.order = t,I.def(t),i
    if wanted(self.filter,row.def,row) and (self.search == "" or matches(self.search,world,row)) then
      if pack.own and row.where == "party" and row.holder ~= who and self.filter ~= "Keys" then self.hidden.others = self.hidden.others+1
      elseif pack.unused and row.where == "party" and t.slot and not row.def.stack then self.hidden.used = self.hidden.used+1
      else list[#list+1] = row end
    end
  end
  local key = ({nil,function(r) return (r.def.plain or r.def.title) .. " " .. (r.t.grade and D.grades[r.t.grade].rank+1 or 1) end   -- the same things together, from crude to masterwork
   ,function(r) return select(2,I.condition(r.t)) end,
    function(r) return -I.weight(r.t) end,function(r) return -worth(r.t) end,
    function(r) return -worth(r.t)/math.max(0.01,I.weight(r.t)) end})[self.sort]
  if key then table.sort(list,function(a,b)
    local x,y = key(a),key(b)
    if x == y then return a.order < b.order end
    return x < y
  end) end
  return list
end
--- The lines of the list. Several of a kind share one that opens with a click. What someone is using stays on its own.
function V:lines()
  local list,lines,groups = self:rows(),{},{}
  if Prefs.data.pack.alike then
    for _,row in ipairs(list) do
      if row.where ~= "party" or not row.t.slot or row.def.stack then
        row.kind = row.t.def .. " " .. (row.t.grade or "") .. " " .. row.where
        local group = groups[row.kind] or {key=row.kind,def=row.def,where=row.where}
        groups[row.kind],group[#group+1] = group,row
      end
    end
  end
  local done = {}
  for _,row in ipairs(list) do
    local group = groups[row.kind]
    if not group or #group == 1 then lines[#lines+1] = {row=row}
    elseif not done[group] then
      done[group] = true
      lines[#lines+1] = {group=group}
      if self.spread[group.key] then for _,other in ipairs(group) do lines[#lines+1] = {row=other,inside=true} end end
    end
  end
  return lines,groups
end

local function marks(self,t,x,y)
  if t.lock then self:text("L",x-8,y,bad) end
  if t.mark == "fav" then self:text("*",x+2,y,gold) elseif t.mark == "junk" then self:text("J",x+2,y,dim) end
end
-- Three buttons for an item or a whole group. A group gets a mark unless all of it has it already.
function V:marking(world,list,y)
  local function all(test) for _,r in ipairs(list) do if not test(r.t) then return false end end return #list > 0 end
  local function put(what,on,targets) return function()
    for _,r in ipairs(targets or list) do
      local ok,why = pcall(I.mark,world,r.item,what,not on)
      if not ok then self.host.say(tostring(why)) end
    end
  end end
  local fav,lock = all(function(t) return t.mark == "fav" end),all(function(t) return t.lock end)
  local eligible,junk = {},true
  for _,r in ipairs(list) do
    local t = r.t
    if #list == 1 or not (t.lock or t.slot or t.mark == "fav") then
      eligible[#eligible+1] = r
      junk = junk and t.mark == "junk"
    end
  end
  local x = right-212
  local function mark(tip,...)
    local from = x
    x = self:button(...)
    self:tip(from,y,x-from-6,20,tip)
  end
  mark("A favourite is never sold as junk or taken apart.","Favourite",x,y,put("fav",fav),fav)
  mark("A locked item cannot be sold, dropped, shared out or taken apart.",lock and "Unlock" or "Lock",x,y,put("lock",lock),lock)
  mark("At a trader you can sell everything marked as junk with one click on Sell all junk.","Junk",x,y,#eligible > 0 and put("junk",junk,eligible) or nil,#eligible > 0 and junk)
end

function V:list(world,id,numbers)
  local x = left+12
  for _,name in ipairs(filters) do
    x = self:button(name,x,top+8,function() self.filter,self.scroll,Prefs.data.list.filter = name,0,name Prefs.save() end,self.filter == name)
  end
  local pack = Prefs.data.pack
  local function switch(label,key,name,tip)
    local from = x
    x = self:button(label,x,top+34,function() pack[key],self.scroll = not pack[key],0 Prefs.save() end,pack[key],name)
    self:tip(from,top+34,x-from-6,20,tip)
  end
  x = left+12
  switch("Group items","alike",nil,"Shows identical items as one row. Click the row to see each of them.")
  switch("Hide equipped","unused",nil,"Hides equipped items. You can still see them on the right and click them there.")
  switch("Only " .. U.cut(world.people[id].name,90),"own","Only one","Shows only what " .. world.people[id].name .. " is carrying. Items on the ground stay on the list.")
  self:field("Search",self.search,"Search ...",x,top+34,split-24-x-(self.search ~= "" and 26 or 0))
  if self.search ~= "" then self:button("x",split-44,top+34,function() self.search = "" end) end
  local low = bottom-68
  x = self:button("Take coins and supplies",left+12,low,function() self.host.act(id,function() return W.gather(world,id) end) end)
  self:tip(left+12,low,x-left-18,20,world.people[id].name .. " picks up all money, arrows and supplies within reach.")
  local shares = x
  x = self:button("Share out supplies",x,low,function() self.host.act(id,function() return W.share(world,id) end) end)
  self:tip(shares,low,x-shares-6,20,"Divides arrows, bandages, rations, splints, antidotes and potions evenly between everyone within reach. Only people with a bow get arrows, and nobody gets so much that it slows them down.")
  local party = W.party(world)
  self:button("Sort  " .. sorts[self.sort],x,low,function() self.sort = self.sort%#sorts+1 Prefs.data.list.sort = self.sort Prefs.save() end)
  local lines,groups = self:lines()
  self.groups = groups
  self.scroll = math.max(0,math.min(self.scroll,#lines-rows))
  if #lines == 0 then self:text(self.hidden.used+self.hidden.others > 0 and "All items are hidden. Turn off Hide equipped or Only " .. U.cut(world.people[id].name,90) .. " above" or self.search ~= "" and "Nothing matches" or self.filter == "Loot" and "There is no loot within reach" or "Nothing here",left+14,listTop+4,dim) end
  local g,wide = love.graphics,split-left-26
  for i=1,math.min(rows,#lines) do
    local at,y = lines[i+self.scroll],listTop+(i-1)*rowHeight
    if at.group then
      local group,n,weight,value,who,seen,shade = at.group,0,0,0,{},{},dim
      for _,r in ipairs(group) do
        n,weight,value = n+(r.t.count or 1),weight+I.weight(r.t),value+worth(r.t)
        if r.reach then shade = pale end
        if r.holder and not seen[r.holder] then seen[r.holder],who[#who+1] = true,r.holder end
      end
      if self.group == group.key then g.setColor(0.3,0.26,0.14) g.rectangle("fill",left+8,y-1,wide,rowHeight-1,2)
      elseif group.where ~= "party" then g.setColor(0.12,0.2,0.16) g.rectangle("fill",left+8,y-1,wide,rowHeight-1,2) end
      self:text((self.spread[group.key] and "- " or "+ ") .. U.cut(group.def.title,150),left+14,y+1,shade)
      self:text("x" .. n,left+190,y+1,shade)
      self:text(string.format("%.1f kg",weight),left+252,y+1,shade,56,"right")
      self:text(string.format("%.0f",value),left+312,y+1,shade,36,"right")
      self:text(U.cut(group.where == "ground" and "Ground" or #who == 1 and U.called(world,who[1],numbers) .. (group.where == "body" and ", body" or "")
        or #who .. (group.where == "body" and " bodies" or " people"),112),left+362,y+1,shade)
      self:area("group " .. group.def.title,left+8,y-1,wide,rowHeight-1,function()
        self.spread[group.key] = not self.spread[group.key] or nil
        self.group,self.item = group.key,nil
      end)
    else
      local row,t = at.row,at.row.t
      if self.item == row.item then g.setColor(0.3,0.26,0.14) g.rectangle("fill",left+8,y-1,wide,rowHeight-1,2)
      elseif row.where ~= "party" then g.setColor(0.12,0.2,0.16) g.rectangle("fill",left+8,y-1,wide,rowHeight-1,2) end
      local shade = row.reach and pale or dim
      local label,condition = I.condition(t)
      local inset = at.inside and 16 or 0
      self:text(U.cut(W.title(t),158-inset),left+14+inset,y+1,t.slot and row.where == "party" and gold or shade)
      marks(self,t,left+178,y+1)
      self:text(t.count and "" or label,left+190,y+1,condition < 40 and bad or shade)
      self:text(string.format("%.1f kg",I.weight(t)),left+252,y+1,shade,56,"right")
      self:text(string.format("%.0f",worth(t)),left+312,y+1,shade,36,"right")
      self:text(U.cut((row.where == "ground" and "Ground" or U.called(world,row.holder,numbers) .. (row.where == "body" and ", body" or ""))
        .. (t.slot and row.where == "party" and ", equipped" or ""),112),left+362,y+1,shade)
      self:area(row.item,left+8,y-1,wide,rowHeight-1,function() self.item,self.slot,self.group = row.item,nil,nil end)
    end
  end
  local arrows,bandages,coins,weight = 0,0,0,0
  for _,row in ipairs(W.stock(world,id)) do
    if row.where == "party" then
      local t = world.items[row.item]
      weight = weight+I.weight(t)
      if t.def == "mm:arrow" then arrows = arrows+t.count elseif t.def == "mm:bandage" then bandages = bandages+t.count end
    end
  end
  for _,member in ipairs(party) do coins = coins+world.people[member].coins end
  self:text(string.format("Party: %s   %d arrows   %d bandages   %.1f kg",T.money(coins),arrows,bandages,weight),left+14,bottom-42,gold)
  if self.filter == "Keys" then self:text("Anyone in the party can open a lock if one of you is carrying the key",left+14,bottom-22,dim)
  elseif #lines > rows then self:text(string.format("%d to %d of %d, scroll for more",self.scroll+1,math.min(#lines,self.scroll+rows),#lines),left+14,bottom-22,dim) end
  if M.carcasses(world,id)[1] then
    self:button("Harvest",split-92,bottom-45,function() self.host.show("rest","Harvest") end)
    self:tip(split-92,bottom-45,70,20,"A carcass nearby has a rare part you can harvest. Click to choose who does it. The part spoils after a while.")
  end
  local hidden = {}
  if self.hidden.used > 0 then hidden[1] = self.hidden.used .. " equipped" end
  if self.hidden.others > 0 then hidden[#hidden+1] = self.hidden.others .. " with others" end
  if #hidden > 0 then self:text("Hidden: " .. table.concat(hidden,", "),left+240,bottom-22,gold,split-left-262,"right") end
end

-- Whom something can be given to, and how much they carry already.
function V:give(world,id,not_to,fn)
  local others = {}
  for _,member in ipairs(W.party(world)) do if member ~= id and member ~= not_to then others[#others+1] = member end end
  if #others == 0 then return end
  self:people(others,nil,split,bottom-30,right-split-12,fn,"Give to ","Give to",function(who)
    return string.format("%.0f of %.0f kg",I.load(world,who),I.capacity(world.people[who]))
  end)
end

-- Several of a kind at once.
function V:several(world,id,person,group)
  local n,weight,value,near = 0,0,0,{}
  for _,r in ipairs(group) do
    n,weight,value = n+(r.t.count or 1),weight+I.weight(r.t),value+worth(r.t)
    if r.reach then near[#near+1] = r end
  end
  local y = top+209
  self:text(U.cut(group.def.title,220),split,y,gold)
  if group.where == "party" then self:marking(world,group,y-2) end
  self:text(string.format("%d items   %.1f kg   worth %.0f",n,weight,value),split,y+22,dim)
  y = y+48
  for i,r in ipairs(group) do
    if i > 14 then self:text("and " .. #group-14 .. " more",split,y,dim) break end
    local label,condition = I.condition(r.t)
    self:text(U.cut(r.holder and U.called(world,r.holder) or "On the ground",150),split,y,r.reach and pale or dim)
    self:text(r.t.count and "x" .. r.t.count or label,split+160,y,condition < 40 and bad or r.reach and pale or dim)
    self:text(r.reach and "" or "out of reach",split+240,y,dim)
    y = y+17
  end
  local function each(to,said)
    self.host.act(id,function()
      local done,why = 0,nil
      for _,r in ipairs(near) do
        local t = world.items[r.item]
        if t and t.holder ~= (to or false) then
          local ok,problem = pcall(W.transfer,world,id,r.item,to)
          if ok then done = done+1 else why = tostring(problem) end
        end
      end
      if done == 0 then error(why or "Nothing to move",0) end
      return said .. " " .. group.def.title:lower() .. (why and ", but not all. " .. why or "")
    end,near[1] and slow[group.def.slot] and near[1].t.slot ~= nil)
  end
  local mine = 0
  for _,r in ipairs(near) do if r.holder == id then mine = mine+1 end end
  local x,by = split,bottom-56
  if mine < #near then x = self:button("Take all",x,by,function() each(id,person.name .. " took") end) end
  if #near > 0 and group.where ~= "ground" then self:button("Drop all",x,by,function() each(nil,"Dropped") end) end
  if #near > 0 then self:give(world,id,nil,function(who) each(who,world.people[who].name .. " received") end) end
end

function V:paint(world,id,person)
  local g,font,numbers = love.graphics,daFont,U.numbers(world)
  g.line(split-10,top+8,split-10,bottom-8)
  self:list(world,id,numbers)

  -- ---------------------------------------------------------- one adventurer
  self:people(W.party(world,true),id,split,top+8,right-split-12,function(member) self.host.choose(member) end)
  local kit = P.kit(world,id)
  local band = I.band(person,kit.load)
  self:text(string.format("%s, %.1f of %d kg",band[2],kit.load,I.capacity(person)),split,top+36,band[3] < 1 and bad or pale)
  for i,all in ipairs(columns) do
    local column = {all[1],all[2],{}}
    for _,slot in ipairs(all[3]) do if used(slot) then column[3][#column[3]+1] = slot end end
    local across = column[2]   -- larger text needs more room for the names
    for _,slot in ipairs(column[3]) do across = math.max(across,font:getWidth(names[slot])+6) end
    local px,room = split+column[1],(columns[i+1] and columns[i+1][1] or 440)-column[1]-across-6
    for row,slot in ipairs(column[3]) do
      local item,py = kit.worn[slot],top+56+(row-1)*17
      self:text(names[slot],px,py,dim)
      self:text(U.cut(item and W.title(world.items[item]) or "empty",room),px+across,py,   -- the full name is one click away
        item and (select(2,I.condition(world.items[item])) < 40 and bad or pale) or dim)
      if item then self:area("worn " .. slot,px,py-1,across+room,16,function() self.item,self.slot,self.group = item,nil,nil end) end
    end
  end
  self:text("Quick",split+146,top+158,dim)
  self:tip(split+146,top+158,52,16,"Quick slots. Potions, bandages and antidotes in these slots can be used from the ability bar.")
  for n,slot in ipairs(hands) do
    local item,px = kit.worn[slot],split+202+(n-1)*60
    local t = item and world.items[item]
    self:text(t and I.def(t).short .. " " .. t.count or "-",px,top+158,t and pale or dim)
    if t then self:area("worn " .. slot,px-2,top+157,58,16,function() self.item,self.slot,self.group = item,nil,nil end) end
  end
  local x = split
  for set=1,2 do x = self:button("Use set " .. set,x,top+178,function() self.host.swap(id,set) end,person.set == set) end
  self:button("Automatic",x,top+178,function() self.host.swap(id,nil) end,person.pin == nil)

  -- ---------------------------------------------------------- the chosen item
  g.setColor(0.3,0.3,0.26) g.line(split,top+203,right-12,top+203)
  local group = self.group and self.groups[self.group]
  if group and #group > 1 then return self:several(world,id,person,group) end
  local t = self.item and world.items[self.item]
  if not t then self.item = nil return self:text("Click an item to compare it with " .. person.name .. "'s equipment",split,top+211,dim) end
  local def,item = I.def(t),self.item
  local y = top+209
  local ours = t.holder and world.people[t.holder].side == "party" and world.people[t.holder].state ~= "dead"
  self:text(U.cut(W.title(t),220),split,y,gold)
  if ours then self:marking(world,{{item=item,t=t}},y-2) end
  local label,condition = I.condition(t)
  self:text((t.count and "" or label .. string.format(" %.0f%%   ",condition)) .. string.format("%.1f kg   worth %.0f",I.weight(t),worth(t))
    .. (def.hands == 2 and "   two-handed" or ""),split,y+20,dim)
  local options = {}
  for _,slot in ipairs(wearable) do if I.fits(def,slot) then options[#options+1] = slot end end
  if self.slot and not I.fits(def,self.slot) then self.slot = nil end
  local home = I.home(def,person.set)
  if home and kit.worn[home] and (home == "ring1" or home == "trinket1") then   -- the free finger first
    local other = home:gsub("1","2")
    if not kit.worn[other] then home = other end
  end
  if home == "quick1" then for n=4,1,-1 do if not kit.worn["quick" .. n] then home = "quick" .. n end end end
  local slot = self.slot or #options > 0 and (t.holder == id and t.slot or home) or nil
  local using = t.holder == id and t.slot ~= nil
  y = y+42
  local about = not def.slot and M.about(t.def)
  for _,line in ipairs(U.split(about or "",right-split-14)) do self:text(line,split,y,pale) y = y+16 end
  if about then y = y+8 end
  if #options > 1 then
    x = split
    for _,option in ipairs(options) do x = self:button(names[option],x,y,function() self.slot = option end,option == slot) end
    y = y+26
  end
  if slot and not (using and t.slot == slot) then
    local now,key = love.timer.getTime(),id .. item .. slot
    if not self.preview or self.preview.key ~= key or now-self.preview.at > 0.25 then
      local changes,other = P.compare(world,id,item,slot)
      self.preview = {key=key,at=now,changes=changes,other=other}
    end
    local seen = self.preview
    if not seen.changes then self:text(seen.other,split,y,bad)
    else
      self:text(#seen.other > 0 and "Replaces " .. table.concat(seen.other," and ") or "This slot is empty",split,y,dim)
      y = y+19
      local shown = 0
      for _,r in ipairs(seen.changes) do
        if r.better ~= 0 and shown < 12 then
          local function value(v) return v and string.format(r.style,v) or "none" end
          self:text(r.label,split,y,pale)
          self:text(value(r.before) .. "  to  " .. value(r.after),split+170,y,r.better > 0 and good or bad)
          self:text(r.better > 0 and "better" or "worse",split+320,y,r.better > 0 and good or bad)
          y,shown = y+17,shown+1
        end
      end
      if shown == 0 and not about then self:text("No change in stats",split,y,dim) end
    end
  end
  -- What can be done with it.
  local armour = slow[def.slot] or false
  local many = t.count and t.count > 1
  local count = many and ({nil,math.ceil(t.count/2),1})[self.amount] or nil
  local function request(change,heavy) self.host.act(id,change,heavy) end
  x,y = split,bottom-56
  if slot and not (using and t.slot == slot) then
    x = self:button("Equip",x,y,function()
      request(function()
        local ok,why = P.compare(world,id,item,slot)
        if not ok then error(why,0) end
        if world.items[item].holder ~= id then W.transfer(world,id,item,id) end
        I.equip(world,id,item,slot)
        return person.name .. " equipped " .. def.title
      end,armour)
    end)
  end
  if using and not t.count then
    x = self:button("Unequip",x,y,function() request(function() I.unequip(world,id,item) return person.name .. " unequipped " .. def.title end,armour) end)
  end
  if t.holder ~= id then
    x = self:button("Take",x,y,function() request(function() return W.transfer(world,id,item,id,count) end,armour and t.slot and world.people[t.holder].state ~= "dead") end)
  end
  if ours then
    x = self:button("Drop",x,y,not t.lock and function() request(function() return W.transfer(world,id,item,nil,count) end,armour and using) end or nil)
  end
  if many then self:button("Amount  " .. ({"all","half","one"})[self.amount],x,y,function() self.amount = self.amount%3+1 end) end
  self:give(world,id,t.holder,function(member) request(function() return W.transfer(world,id,item,member,count) end,armour and using) end)
end
return V
